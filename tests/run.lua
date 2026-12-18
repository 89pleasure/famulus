-- Loads Famulus against the mock client and exercises every feature.
-- Run from the repository root:  luajit tests/run.lua

package.path = "tests/?.lua;" .. package.path

local passed, failed = 0, 0

local function check(condition, description)
    if condition then
        passed = passed + 1
    else
        failed = failed + 1
        print("  FAIL: " .. description)
    end
end

print("Two guild clients")
require("clients")(check)
local mock = require("wowmock")

local function section(title)
    print(title)
    mock.reset()
end

local function lastChat()
    return mock.chat[#mock.chat] or ""
end

local function setState(values)
    mock.state = values
end

---------------------------------------------------------------------------
section("Loading")
---------------------------------------------------------------------------

local framesBefore = #mock.frames
local ns, files = mock.LoadAddon("Famulus", "Famulus")
local listed = {}
for _, file in ipairs(files) do
    listed[file] = true
    local handle = io.open("Famulus/" .. file, "r")
    check(handle ~= nil, "TOC file exists: " .. file)
    if handle then
        handle:close()
    end
end
-- Lists the Lua files below a directory, relative to it and with forward slashes. io.popen runs
-- cmd.exe on Windows and sh elsewhere, so each gets its own command.
local function luaFilesIn(directory)
    local found = {}
    if package.config:sub(1, 1) == "\\" then
        -- "cd" prints the directory first; "dir /s /b" then prints absolute paths below it.
        local pipe = io.popen('cd "' .. directory .. '" && cd && dir /s /b /a-d *.lua')
        local root = pipe:read("*l")
        for line in pipe:lines() do
            if root and line:sub(1, #root + 1):lower() == (root .. "\\"):lower() then
                found[#found + 1] = line:sub(#root + 2):gsub("\\", "/")
            end
        end
        pipe:close()
    else
        local pipe = io.popen("cd '" .. directory .. "' && find . -name '*.lua'")
        for line in pipe:lines() do
            found[#found + 1] = line:gsub("^%./", "")
        end
        pipe:close()
    end
    table.sort(found)
    return found
end

local onDisk = luaFilesIn("Famulus")
check(#onDisk > 0, "the Lua files in the addon folder can be listed")
for _, file in ipairs(onDisk) do
    check(listed[file] or listed[file:gsub("/", "\\")], "Lua file is listed in the TOC: " .. file)
end
check(#mock.frames - framesBefore == 2, "loading creates only the event frame and the tween driver (got " .. (#mock.frames - framesBefore) .. ")")
check(ns:CountActiveFeatures() == 0, "no feature runs before login")

---------------------------------------------------------------------------
section("Localization")
---------------------------------------------------------------------------

local en, de = ns.locales.enUS, ns.locales.deDE
local function placeholders(text)
    local found = {}
    for spec in text:gmatch("%%[sd]") do
        found[#found + 1] = spec
    end
    -- And as many paths through the window ({Settings » Appearance}) as in English.
    local _, paths = text:gsub("{[^{}]+}", "")
    return table.concat(found, ",") .. (paths > 0 and (" paths " .. paths) or "")
end
do
-- The keys ns.Plural picks by a number, from the source: only they may have
-- forms of their own (<key>_one, <key>_few), in any language.
local pluralKeys = {}
for _, file in ipairs(files) do
    local handle = io.open("Famulus/" .. file:gsub("\\", "/"), "r")
    if handle then
        for key in handle:read("*a"):gmatch('Plural%("([%w_]+)"') do
            pluralKeys[key] = true
        end
        handle:close()
    end
end
check(pluralKeys.c_ch_events and pluralKeys.ui_fellow_bosses, "the keys ns.Plural picks are found in the source")
for key in pairs(pluralKeys) do
    check(en[key] ~= nil, "a key ns.Plural picks exists in enUS: " .. key)
end
local function pluralBase(key)
    local base = key:match("^(.+)_one$") or key:match("^(.+)_few$")
    return base and pluralKeys[base] and base or nil
end
local codes = ns:GetLocaleCodes(true)
check(#codes == 7 and codes[1] == "enUS", "seven languages ship, English first: " .. table.concat(codes, " "))
check(table.concat(ns:GetLocaleCodes(), " ") == "enUS deDE esES frFR itIT" and not ns:IsLocaleOffered("plPL")
    and not ns:IsLocaleOffered("ukUA") and ns:IsLocaleOffered("deDE"), "Polish and Ukrainian ship but are not offered yet")
for _, code in ipairs(codes) do
    local strings = ns.locales[code]
    check(type(strings.lang_name) == "string" and strings.lang_name ~= "" and (code == "enUS" or strings.lang_name ~= en.lang_name),
        code .. " names itself")
    for key, text in pairs(en) do
        if not pluralBase(key) then
            check(strings[key] ~= nil, code .. " has key " .. key)
        end
    end
    for key, text in pairs(strings) do
        local base = pluralBase(key)
        local reference = en[base or key]
        check(reference ~= nil, code .. " key also exists in enUS (or is a form of a key ns.Plural picks): " .. key)
        if reference then
            check(placeholders(text) == placeholders(reference), "same placeholders in " .. code .. " " .. key)
        end
    end
end

-- Every letter of every language is in the fonts the addon ships: a font
-- without it would show an empty box. Reads the fonts' character maps.
local function fontLetters(path)
    local handle = io.open(path, "rb")
    if not handle then
        return nil
    end
    local data = handle:read("*a")
    handle:close()
    local function u16(at)
        local a, b = data:byte(at + 1, at + 2)
        return a * 256 + b
    end
    local function u32(at)
        return u16(at) * 65536 + u16(at + 2)
    end
    local cmap
    for index = 0, u16(4) - 1 do
        local record = 12 + index * 16
        if data:sub(record + 1, record + 4) == "cmap" then
            cmap = u32(record + 8)
        end
    end
    if not cmap then
        return nil
    end
    for index = 0, u16(cmap + 2) - 1 do
        local record = cmap + 4 + index * 8
        local platform, encoding = u16(record), u16(record + 2)
        local sub = cmap + u32(record + 4)
        if (platform == 3 and encoding == 1 or platform == 0) and u16(sub) == 4 then
            local segments = u16(sub + 6) / 2
            local ends, starts = sub + 14, sub + 16 + segments * 2
            local deltas, offsets = starts + segments * 2, starts + segments * 4
            return function(letter)
                for segment = 0, segments - 1 do
                    if letter <= u16(ends + segment * 2) then
                        local first = u16(starts + segment * 2)
                        if letter < first then
                            return false
                        end
                        local delta, offset = u16(deltas + segment * 2), u16(offsets + segment * 2)
                        if offset == 0 then
                            return (letter + delta) % 65536 ~= 0
                        end
                        local glyph = u16(offsets + segment * 2 + offset + (letter - first) * 2)
                        return glyph ~= 0
                    end
                end
                return false
            end
        end
    end
    return nil
end
local function letters(text)
    local list = {}
    for char in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        local first = char:byte(1)
        local value = #char == 1 and first or first % (2 ^ (7 - #char))
        for index = 2, #char do
            value = value * 64 + char:byte(index) % 64
        end
        list[#list + 1] = value
    end
    return list
end
for _, family in ipairs({ "OpenSans", "Inter" }) do
    for _, weight in ipairs({ "Regular", "Medium", "SemiBold" }) do
        local has = fontLetters("Famulus/Media/Fonts/" .. family .. "-" .. weight .. ".ttf")
        check(has ~= nil and has(65) and has(0x416) and not has(0x4E00), "the character map of " .. family .. " " .. weight .. " can be read")
        if has then
            local missing = {}
            for _, code in ipairs(codes) do
                for key, text in pairs(ns.locales[code]) do
                    for _, letter in ipairs(letters(text)) do
                        if letter >= 32 and not has(letter) then
                            missing[#missing + 1] = string.format("U+%04X in %s %s", letter, code, key)
                        end
                    end
                end
            end
            table.sort(missing)
            check(#missing == 0, family .. " " .. weight .. " has every letter of every language: " .. table.concat(missing, ", ", 1, math.min(#missing, 5)))
        end
    end
end

-- Plural forms: each language's rule picks <key>_one, <key>_few or <key>.
do
    local cases = {
        enUS = { [0] = "", [1] = "one", [2] = "", [21] = "" },
        deDE = { [0] = "", [1] = "one", [2] = "" },
        frFR = { [0] = "one", [1] = "one", [2] = "", [21] = "" },
        plPL = { [0] = "", [1] = "one", [2] = "few", [4] = "few", [5] = "", [12] = "", [14] = "", [21] = "", [22] = "few", [112] = "" },
        ukUA = { [0] = "", [1] = "one", [2] = "few", [5] = "", [11] = "", [12] = "", [21] = "one", [22] = "few", [101] = "one", [111] = "" },
    }
    for code, numbers in pairs(cases) do
        for n, form in pairs(numbers) do
            check((ns.PluralForm(n, code) or "") == form, code .. ": " .. n .. " takes the form \"" .. form .. "\"")
        end
    end
    -- ns.Plural picks the key of that form in the language spoken.
    local french = ns.locales.frFR
    french.test_count, french.test_count_one = "other", "one"
    ns:SetLocale("frFR")
    check(ns.Plural("test_count", 0) == "one" and ns.Plural("test_count", 2) == "other", "French: 0 is one, 2 is other")
    french.test_count, french.test_count_one = nil, nil
    check(ns.Plural("ui_fellow_bosses", 3) == french.ui_fellow_bosses, "a language without a form of its own for a number uses the key")
    check(ns.Plural("no_such_key", 3) == "no_such_key", "an unknown key comes back as it is")
    ns:SetLocale("esMX")
    check(ns:GetLocaleCode() == "esES", "a Mexican Spanish client speaks Spanish")
    ns:SetLocale("ukUA")
    check(ns:GetLocaleCode() == "enUS", "a language not offered yet speaks the client's")
    ns:SetLocale("auto")
end

-- Upper and lower case beyond A-Z.
check(ns.Upper("tage äöü ß łódź żółć élan œuvre їжак ґанок є") == "TAGE ÄÖÜ ß ŁÓDŹ ŻÓŁĆ ÉLAN ŒUVRE ЇЖАК ҐАНОК Є",
    "upper case of German, Polish, French and Ukrainian letters")
check(ns.Lower("ÄÖÜ ŁÓDŹ ŻÓŁĆ ÉLAN ŒUVRE ЇЖАК ҐАНОК Є ABC") == "äöü łódź żółć élan œuvre їжак ґанок є abc", "and lower case")
check(ns.Capital("вчора") == "Вчора" and ns.Capital("élan") == "Élan" and ns.Capital("abc") == "Abc" and ns.Capital("") == "",
    "the first letter in upper case")
end
for _, category in ipairs(ns.categories) do
    check(en["cat_" .. category], "category string for " .. category)
end
for _, feature in ipairs(ns.featureList) do
    check(en["f_" .. feature.id] and en["f_" .. feature.id .. "_desc"], "feature strings for " .. feature.id)
    for _, option in ipairs(feature.options) do
        local key = "o_" .. feature.id .. "_" .. option.key
        check(en[key] and en[key .. "_desc"], "option strings for " .. key)
    end
    local known = feature.category == "general"
    for _, category in ipairs(ns.categories) do
        known = known or category == feature.category
    end
    check(known, "feature " .. feature.id .. " is in a known category")
end

---------------------------------------------------------------------------
section("File layout")
---------------------------------------------------------------------------
-- One feature per file: Modules/<Category>/<Id>.lua, both capitalized.

local function capitalize(text)
    return text:sub(1, 1):upper() .. text:sub(2)
end

local function readFile(path)
    local handle = io.open(path, "r")
    if not handle then
        return nil
    end
    local text = handle:read("*a")
    handle:close()
    return text
end

for _, feature in ipairs(ns.featureList) do
    local file = "Modules/" .. capitalize(feature.category) .. "/" .. capitalize(feature.id) .. ".lua"
    local source = readFile("Famulus/" .. file)
    check(listed[file] and source and source:find('id = "' .. feature.id .. '"', 1, true),
        "feature " .. feature.id .. " lives in " .. file)
end
-- Every other Lua file is a service: named <Name>Service.lua, it declares no
-- feature and publishes exactly the table ns.<Name>Service. Files under
-- Modules/<Category>/Data/ are data of that category's service, under Core/Data/
-- of a service in Core/: no feature, no service of their own, and nothing but
-- tables on it.
for _, file in ipairs(files) do
    local source = readFile("Famulus/" .. file)
    local _, declared = source:gsub("ns:NewFeature%(", "")
    local service = file:match("([%w]+Service)%.lua$")
    if service then
        check(declared == 0, "service declares no feature: " .. file)
        check(type(ns[service]) == "table", "service publishes ns." .. service)
    elseif file:match("^Modules/%u%a*/Data/") or file:match("^Core/Data/") then
        check(declared == 0 and not source:find("function%s*[%w_.:]*%s*%("), "a data file holds tables only: " .. file)
    elseif file:match("^Modules/") then
        check(declared == 1, "a module file is exactly one feature or a *Service.lua: " .. file .. " (declares " .. declared .. ")")
    end
end
-- A boolean test on a secret value is an error in the client, so ns.IsSecret
-- has to come first. The mock cannot catch "not x" at run time.
local secretTestedFirst = {}
for _, file in ipairs(files) do
    local source = readFile("Famulus/" .. file)
    for _, pattern in ipairs({ "not%s+([%w_%.]+)%s+or%s+ns%.IsSecret%(%1%)", "([%w_%.]+)%s+and%s+not%s+ns%.IsSecret%(%1%)" }) do
        for name in source:gmatch(pattern) do
            secretTestedFirst[#secretTestedFirst + 1] = file .. ": " .. name
        end
    end
end
check(#secretTestedFirst == 0, "ns.IsSecret comes before any test of the value (" .. table.concat(secretTestedFirst, ", ") .. ")")
-- Skins (UI/Skins/) must not need a change when the window does: the window's
-- parts are surfaces of a kind, never cards or borders in colours of their
-- own (a card that keeps its colours on purpose says so: "colours only"), and
-- no file outside UI/Skins/ knows a skin by name but the window's own.
do
local bypass, named = {}, {}
for _, file in ipairs(onDisk) do
    local source = readFile("Famulus/" .. file)
    local number = 0
    for line in (source .. "\n"):gmatch("(.-)\r?\n") do
        number = number + 1
        if file:match("^UI/Window/") and ((line:find("UI.Card(", 1, true) and not line:find("colours only", 1, true))
            or line:find("%.border:SetColor%(")) then
            bypass[#bypass + 1] = file .. ":" .. number
        end
    end
    if not file:match("^UI/Skins/") and not file:match("^Locales/") then
        for _, id in ipairs(ns.UI.SKINS) do
            if id ~= "modern" and source:find("%f[%w]" .. id .. "%f[%W]") then
                named[#named + 1] = file .. " (" .. id .. ")"
            end
        end
    end
end
check(#bypass == 0, "the window draws its parts as surfaces, so a skin needs no change for them (" .. table.concat(bypass, ", ") .. ")")
check(#named == 0, "no file outside UI/Skins/ names a skin (" .. table.concat(named, ", ") .. ")")
end

---------------------------------------------------------------------------
section("Login")
---------------------------------------------------------------------------

setState({})
mock.Fire("ADDON_LOADED", "SomeOtherAddon")
check(FamulusDB == nil, "other addons' ADDON_LOADED is ignored")
mock.Fire("ADDON_LOADED", "Famulus")
check(type(FamulusDB) == "table" and type(FamulusDB.profile) == "table", "database is created")

-- Data version: a new file starts at the current version, an old one runs every step in order.
check(ns.DATA_VERSION == #ns.MIGRATIONS and ns.DATA_VERSION >= 1, "the data version is the number of migration steps")
check(FamulusDB.dataVersion == ns.DATA_VERSION and FamulusCharDB.dataVersion == ns.DATA_VERSION,
    "a new install starts both saved files at the current data version")
for step, migration in ipairs(ns.MIGRATIONS) do
    local parts = 0
    for part, migrate in pairs(migration) do
        parts = parts + 1
        check((part == "account" or part == "character") and type(migrate) == "function",
            "migration step " .. step .. " has only an account and a character part (" .. tostring(part) .. ")")
    end
    check(parts > 0, "migration step " .. step .. " does something")
end
do
    local fresh = ns.MigrateSaved(nil, "account")
    local keys = 0
    for _ in pairs(fresh) do
        keys = keys + 1
    end
    check(fresh.dataVersion == ns.DATA_VERSION and keys == 1, "a new file skips every step and holds only its version")

    local old = { profile = { general = { accent = "ember" } }, journal = { "vendor" }, seen = true }
    check(ns.MigrateSaved(old, "account") == old, "an old file is migrated in place")
    check(old.dataVersion == ns.DATA_VERSION, "an old file without a version runs up to the current one")
    check(old.journal == nil, "step 1 drops the removed journal")
    local probe = ns.MigrateSaved({ dataVersion = 5, devLfg = { "sample" }, dev = true }, "account")
    check(probe.devLfg == nil and probe.dev, "retiring the catalogue probe keeps developer mode enabled")
    check(old.profile.general.accent == "ember" and old.seen == true, "migrating keeps the player's settings")

    for _, part in ipairs({ "account", "character" }) do
        local retired = ns.MigrateSaved({ dataVersion = 10, profile = {
            exchange = { professions = false, mail = true, enabled = false },
        } }, part).profile.exchange
        check(retired.professions == nil and retired.mail and retired.enabled == false,
            "retire only the rank preference in the " .. part .. " profile")
        check(ns.MigrateSaved({ dataVersion = 10, profile = {
            exchange = { professions = false },
        } }, part).profile.exchange == nil, "drop an empty Exchange override for " .. part)
        local migrated = ns.MigrateSaved({ dataVersion = 7, profile = {
            exchangeView = { list = true }, exchange = { enabled = true },
        }, exchange = { own = { { 4306 }, {} } } }, part)
        check(migrated.profile.exchangeView == nil and migrated.profile.exchange == nil and ns:GetDefault("exchange", "enabled")
            and migrated.exchange.own[1][1] == 4306, "retiring the list preserves exchange data in " .. part)
        local paused = ns.MigrateSaved({ dataVersion = 6, profile = {
            categories = { campfire = false }, readiness = { enabled = true },
        } }, part).profile
        check(paused.categories.readiness == false and paused.categories.exchange == false
            and paused.readiness == nil and ns:GetDefault("readiness", "enabled"),
            "splitting Campfire preserves paused choices in " .. part)
        local existing = ns.MigrateSaved({ dataVersion = 8, profile = {
            sharing = { enabled = true, reactions = false }, readiness = { enabled = false },
            exchange = { enabled = false }, categories = { chronicle = false },
        } }, part).profile
        check(existing.sharing.enabled == nil and existing.sharing.reactions == false
            and existing.categories.chronicle == false and existing.readiness.enabled == false
            and existing.exchange.enabled == false, "sharing defaults preserve stored opt-outs in " .. part)
    end
    local oldPlan = { kinds = { "quest" }, questOwner = "Player-1-SELF", zone = 103, leftAt = time() }
    local migratedPlan = ns.MigrateSaved({ dataVersion = 6, readiness = oldPlan }, "account").readiness
    check(migratedPlan and migratedPlan.owner == "Player-1-SELF" and migratedPlan.zone == 103
        and not migratedPlan.questOwner, "an older destination keeps its character and quest permissions")
    check(not ns.MigrateSaved({ dataVersion = 6, readiness = { kinds = { "chat" } } }, "account").readiness,
        "an older plan without a known character cannot transfer on upgrade")
    local newer = { dataVersion = ns.DATA_VERSION + 1, journal = { "kept" } }
    ns.MigrateSaved(newer, "account")
    check(newer.dataVersion == ns.DATA_VERSION + 1 and newer.journal ~= nil,
        "a file from a newer Famulus is left as it is")

    local character = { zones = { "Elwynn Forest" }, useCharacter = false }
    ns.MigrateSaved(character, "character")
    check(character.dataVersion == ns.DATA_VERSION and character.zones[1] == "Elwynn Forest",
        "a character's file carries its own version and keeps its journey")

    -- Step 2: the keys of names and BattleTags, in lower case beyond A-Z as well.
    local named = {
        dataVersion = 1,
        aliases = {
            ["Émile-dupont"] = { name = "Émile Dupont", alias = "Emil" },
            ["jaina-proudmoore"] = { name = "Jaina Proudmoore", alias = "Anna" },
            ["Örn-berg"] = { name = "Örn Berg", alias = "old" },
            ["örn-berg"] = { name = "Örn Berg", alias = "new" },
        },
        accountAliases = { ["Élise#1234"] = { tag = "Élise#1234", alias = "Lise", chars = { ["Östen-berg"] = "Östen Berg" } } },
        chronicle = { links = { ["Émile-dupont"] = { name = "Émile Dupont", t = 1 } } },
    }
    ns.MigrateSaved(named, "account")
    check(named.dataVersion == ns.DATA_VERSION and named.aliases["Émile-dupont"] == nil
        and named.aliases["émile-dupont"].alias == "Emil" and named.aliases["jaina-proudmoore"].alias == "Anna",
        "step 2 writes the keys of aliases in lower case beyond A-Z")
    check(named.aliases["örn-berg"].alias == "new" and named.aliases["Örn-berg"] == nil,
        "of two keys that become the same, the one in lower case stays")
    check(named.accountAliases["Élise#1234"] == nil and named.accountAliases["élise#1234"].alias == "Lise"
        and named.accountAliases["élise#1234"].chars["östen-berg"] == "Östen Berg"
        and named.chronicle.links["émile-dupont"].t == 1 and named.chronicle.links["Émile-dupont"] == nil,
        "and those of BattleTags, their characters and the chronicle's links")
    ns.MigrateSaved({ dataVersion = 1, aliases = "broken", accountAliases = { x = 1 }, chronicle = 5 }, "account")

    -- Step 3: the live feed's "keep" switch on is the choice "always".
    local kept = { dataVersion = 2, profile = { liveFeed = { keep = true, sound = false } } }
    local charKept = { dataVersion = 2, useCharacter = true, profile = { liveFeed = { keep = true } } }
    ns.MigrateSaved(kept, "account")
    ns.MigrateSaved(charKept, "character")
    ns.MigrateSaved({ dataVersion = 2, profile = "broken" }, "account")
    for _, part in ipairs({ "account", "character" }) do
        local saved = ns.MigrateSaved({ dataVersion = 11, profile = {
            liveFeed = { celebrate = false, celebratePaused = true },
        } }, part)
        check(saved.profile.liveFeed.celebrate == nil and saved.profile.liveFeed.celebratePaused,
            "step 12 keeps the pause exception for " .. part)
    end
    check(kept.profile.liveFeed.keep == "always" and kept.profile.liveFeed.sound == false
        and charKept.profile.liveFeed.keep == "always", "step 3 turns the live feed's kept cards into \"always\"")

    -- Step 4: Moonglade and Alterac Mountains, pre-marked for every character, are forgotten.
    local marked = { dataVersion = 3, zones = { ["Moonglade"] = true, ["m1450"] = true, ["Alterac Mountains"] = true,
        ["m1416"] = true, ["Westfall"] = true, ["m102"] = true } }
    ns.MigrateSaved(marked, "character")
    ns.MigrateSaved({ dataVersion = 3 }, "character")
    check(not marked.zones["Moonglade"] and not marked.zones["m1450"] and not marked.zones["Alterac Mountains"]
        and not marked.zones["m1416"] and marked.zones["Westfall"] and marked.zones["m102"],
        "step 4 forgets the two zones every character had pre-marked, by name and key, and keeps the rest")

    -- Step 5: the code took the window's names.
    local renamed = { dataVersion = 4,
        profile = { companions = { enabled = false }, rememberFellows = { raids = true }, categories = { fellows = false } },
        fellows = { ["Player-1"] = { name = "Mira" } }, fellowRuns = { { f = 1 } },
        chronicle = { profiles = { Mira = { level = 40, stats = { [60] = 14 } } } } }
    local charRenamed = { dataVersion = 4, profile = { companions = { enabled = true }, categories = { fellows = true } } }
    ns.MigrateSaved(renamed, "account")
    ns.MigrateSaved(charRenamed, "character")
    ns.MigrateSaved({ dataVersion = 4, profile = "broken", chronicle = { profiles = { x = 1 } } }, "account")
    local p = renamed.profile
    check(p.friends.enabled == false and p.companions == nil and p.rememberFellows.raids == true
        and p.categories.campfire == false and p.categories.fellows == nil,
        "step 5 moves the friends' settings and the campfire's master switch to their new names")
    check(renamed.fellows["Player-1"].name == "Mira" and renamed.groups[1].f == 1
        and renamed.fellowRuns == nil and renamed.chronicle.stats.Mira.numbers[60] == 14
        and renamed.chronicle.stats.Mira.stats == nil and renamed.chronicle.profiles == nil,
        "the fellows stay; their groups and the friends' stats move")
    check(charRenamed.profile.friends.enabled == true and charRenamed.profile.categories.campfire == true,
        "a character's own settings as well")
end
mock.Fire("PLAYER_LOGIN")
check(FamulusDB.newcomer == true, "Famulus new on the account is remembered at the first login")

-- New on the account, the window opens by itself on the welcome page.
check(FamulusOptionsFrame == nil, "the window is not built at login")
mock.Advance(3)
check(FamulusOptionsFrame ~= nil and FamulusOptionsFrame:IsShown() and ns.UI.Welcome.Wanted() and FamulusDB.welcome == nil,
    "a moment after the first login the window opens by itself on the welcome page")
for _, frame in ipairs(mock.frames) do
    if frame.setup and frame.step and frame.done then
        check(frame.chronicle.label:GetText() == ns.L.ui_setup_defaults
            and frame.notice:GetText() == ns.L.ui_setup_default_info
            and frame.areas[3].pill:IsShown() and frame.areas[4].pill:IsShown(),
            "a fresh account sees the sharing disclosure and the defaults shortcut")
        break
    end
end
FamulusOptionsFrame:Hide()
mock.Advance(70) -- the fade and the wait for the fonts end

do
    local active, total = ns:CountActiveFeatures()
    check(total == 14, "14 features registered (got " .. total .. ")")
    check(active == 11, "11 features on by default (got " .. active .. ")")
end
for _, feature in ipairs(ns.featureList) do
    -- The three sharing features start together on a fresh profile.
    local onByDefault = feature.id == "ownJourney" or feature.id == "liveFeed" or feature.id == "groupChat"
        or feature.category == "aliases" or feature.id == "sharing" or feature.id == "readiness" or feature.id == "exchange"
    check(feature.enabled == onByDefault, "expected startup state: " .. feature.id)
end
do
    local entries = ns.ChronicleService.Entries()
    check(not FamulusDB.newcomer and #entries == 1 and entries[1].k == "joined",
        "default sharing records a single newcomer entry on first login")
    wipe(entries) -- The journey scenarios below start with an empty book.
end
check(next(FamulusDB.profile) == nil, "nothing is saved while everything is on default")
check(mock.ActiveTimers() == 0 and mock.CountOnUpdateFrames() == 0, "default sharing settles without polling")
do
    local expected = { ENCOUNTER_END = true, BOSS_KILL = true }
    for _, id in ipairs({ "ownJourney", "sharing", "readiness", "exchange" }) do
        for event in pairs(ns.features[id].events) do expected[event] = true end
    end
    local count = 0
    for _ in pairs(expected) do count = count + 1 end
    check(ns:CountRegisteredEvents() == count, "default event budget with all sharing features")
end
-- Exercise the isolated features below with communication explicitly off.
for _, id in ipairs({ "sharing", "readiness", "exchange" }) do
    ns:SetOption(id, "enabled", false)
    check(FamulusDB.profile[id].enabled == false and not ns.features[id].enabled, id .. " opt-out is saved")
end
local journeyEvents = 2
for _ in pairs(ns.features.ownJourney.events) do
    journeyEvents = journeyEvents + 1
end
check(ns.features.ownJourney.events.ZONE_CHANGED_NEW_AREA and ns:CountRegisteredEvents() == journeyEvents,
    "after switching off sharing only the journey and its boss service listen to the game (got " .. ns:CountRegisteredEvents() .. ")")
check((mock.chat[#mock.chat - 1] or ""):find("/fam", 1, true) ~= nil, "first login prints the hint")
check(lastChat():find(ns.version, 1, true) and lastChat():find("famulus.camp", 1, true),
    "every login prints the version and the website")
check(mock.CountOnUpdateFrames() == 0, "no OnUpdate handler runs while idle (got " .. mock.CountOnUpdateFrames() .. ")")
check(mock.ActiveTimers() == 0, "no timer runs while idle")
check(mock.count("Settings.RegisterAddOnCategory") == 1, "entry in the game options is registered")
ns:Fire("LOGIN", false) -- a later login, as the listeners hear it
check(mock.ActiveTimers() == 0, "a later login does not open the window by itself")

local function enable(id, value)
    ns:SetOption(id, "enabled", value ~= false)
end

---------------------------------------------------------------------------
section("Aliases")
---------------------------------------------------------------------------

local Aliases = ns.AliasService
local aliasEvents = 0
ns:On("ALIASES_CHANGED", function()
    aliasEvents = aliasEvents + 1
end)
setState({})
check(Aliases.Count() == 0 and FamulusDB.aliases == nil, "a fresh install has no aliases and saves none")
check(mock.CountSenderFilters() == 1, "the chat filter is installed while the feature is on")
check(mock.SenderName("CHAT_MSG_SAY", "|cff3fc7ebJaina-Proudmoore|r", "Jaina-Proudmoore") == "|cff3fc7ebJaina-Proudmoore|r",
    "without an alias a sender keeps their name")
check(mock.SystemMessage("Jaina Proudmoore has gone offline.") == "Jaina Proudmoore has gone offline.",
    "and the notice that they went offline stays as it is")

check(Aliases.Set("Jaina Proudmoore", "  Anna ") and Aliases.Count() == 1 and aliasEvents == 1, "an alias can be set and is announced")
check(FamulusDB.aliases["jaina-proudmoore"].alias == "Anna" and FamulusDB.profile.aliases == nil,
    "it is saved account-wide, outside the profile, without surrounding blanks")
check(not Aliases.Set("Jaina Proudmoore", "Anna") and aliasEvents == 1, "setting the same alias again changes nothing")
check(Aliases.Get("Jaina", "Proudmoore") == "Anna", "found by first name and surname")
check(Aliases.Get("Jaina-Proudmoore") == "Anna" and Aliases.Get("jaina proudmoore") == "Anna", "and by the full name in any spelling")
check(Aliases.Get("Jaina") == nil and Aliases.Get(nil) == nil and Aliases.Get("") == nil, "other names have none")
check(Aliases.Key("émile dupont") == Aliases.Key("Émile", "Dupont") and ns.SocialService.Key("ÉMILE-Dupont") == "émile-dupont",
    "a name's key is in lower case beyond A-Z as well, so one typed by hand matches whatever its capitals are")
-- What several places share: a full name, a short one, a list of names, the zone.
check(ns.SocialService.FullName("Jaina", "Proudmoore") == "Jaina Proudmoore" and ns.SocialService.FullName("Jaina") == "Jaina"
    and ns.SocialService.FullName(mock.SECRET, "Proudmoore") == nil and Aliases.FullName == ns.SocialService.FullName,
    "first name and surname are one name; a secret one is none")
check(Aliases.Short("Jaina Proudmoore") == "Anna" and Aliases.Short("Mira Sturmfeder") == "Mira"
    and Aliases.Short("Mira-Sturmfeder") == "Mira" and Aliases.Short("Mira") == "Mira",
    "where room is short a person is their alias, else their first name, however the full name is written")
check(ns.NameList({}) == "" and ns.NameList({ "A" }) == "A" and ns.NameList({ "A", "B" }) == "A and B"
    and ns.NameList({ "A", "B", "C" }) == "A, B and C"
    and ns.NameList({ "A", "B", "C", "D" }, 3, function(more)
        return more .. " more"
    end) == "A, B and 2 more",
    "names are listed as a sentence does, the rest counted beyond the most it shows")
check(ns.Zone() == GetRealZoneText() and ns.SocialService.ClassFile("MAGE") == "MAGE" and ns.SocialService.ClassFile("Mage") == nil,
    "the zone as the game names it, and a class only as the game names it in code")

check(mock.SenderName("CHAT_MSG_SAY", "|cff3fc7ebJaina-Proudmoore|r", "Jaina-Proudmoore") == "|cff3fc7ebAnna|r",
    "chat shows the alias inside the class colour")
check(mock.SenderName("CHAT_MSG_SAY", "Jaina-Proudmoore", "Jaina-Proudmoore") == "Anna", "and without a colour")
check(mock.SenderName("CHAT_MSG_SAY", "Thrall", "Thrall") == "Thrall", "other senders are untouched")
ns:SetOption("chatAliases", "style", "both")
check(mock.SenderName("CHAT_MSG_SAY", "|cff3fc7ebJaina-Proudmoore|r", "Jaina-Proudmoore") == "|cff3fc7ebAnna (Jaina-Proudmoore)|r",
    "the alias can be shown with the name behind it")
ns:SetOption("chatAliases", "style", "alias")
Ambiguate = function(name)
    return (name:gsub("%-Proudmoore$", ""))
end
check(mock.SenderName("CHAT_MSG_GUILD", "|cff3fc7ebJaina|r", "Jaina-Proudmoore") == "|cff3fc7ebAnna|r",
    "a name the chat shortened is replaced as well")
Ambiguate = nil
check(mock.SenderName("CHAT_MSG_SAY", mock.SECRET, mock.SECRET) == mock.SECRET and Aliases.Get(mock.SECRET) == nil,
    "secret names are passed through untouched")
enable("chatAliases", false)
check(mock.CountSenderFilters() == 0, "switching off removes the chat filter")
check(mock.SenderName("CHAT_MSG_SAY", "Jaina-Proudmoore", "Jaina-Proudmoore") == "Jaina-Proudmoore", "and names are back")
enable("chatAliases")
check(mock.CountSenderFilters() == 1, "switching on again installs it once")

-- The notices that someone came online or went offline
local online = string.format(ERR_FRIEND_ONLINE_SS, "Jaina-Proudmoore", "Jaina-Proudmoore")
local shown, argCount = mock.SystemMessage(online)
check(mock.CountMessageFilters("CHAT_MSG_SYSTEM") == 1, "a filter for system lines is installed while the feature is on")
check(shown == "|Hplayer:Jaina-Proudmoore|h[Anna]|h has come online." and argCount == 14,
    "the online notice shows the alias, the link keeps the name: " .. tostring(shown))
check(mock.SystemMessage(string.format(ERR_FRIEND_ONLINE_SS, "Jaina Proudmoore", "Jaina Proudmoore"))
    == "|Hplayer:Jaina Proudmoore|h[Anna]|h has come online.", "also with a space in the name")
check(mock.SystemMessage("|Hplayer:Jaina-Proudmoore:12:GUILD|h[|cff3fc7ebJaina-Proudmoore|r]|h has come online.")
    == "|Hplayer:Jaina-Proudmoore:12:GUILD|h[|cff3fc7ebAnna|r]|h has come online.", "inside a class colour and with more link data")
check(mock.SystemMessage("Jaina Proudmoore has gone offline.") == "Anna has gone offline.", "the offline notice shows the alias")
ns:SetOption("chatAliases", "style", "both")
check(mock.SystemMessage(online) == "|Hplayer:Jaina-Proudmoore|h[Anna (Jaina-Proudmoore)]|h has come online."
    and mock.SystemMessage("Jaina Proudmoore has gone offline.") == "Anna (Jaina Proudmoore) has gone offline.",
    "both notices follow the display setting")
ns:SetOption("chatAliases", "style", "alias")
local strangerOnline = string.format(ERR_FRIEND_ONLINE_SS, "Arthas-Menethil", "Arthas-Menethil")
check(mock.SystemMessage(strangerOnline) == strangerOnline and mock.SystemMessage("Arthas Menethil has gone offline.") == "Arthas Menethil has gone offline."
    and mock.SystemMessage("You are now away.") == "You are now away.", "other names and other system lines are untouched")
check(mock.SystemMessage(online, { privateMessageList = { ["jaina-proudmoore"] = true } }) == online,
    "a whisper window of its own gets the line unchanged, so it still recognises it")
check(mock.SystemMessage(mock.SECRET) == mock.SECRET, "a secret line is passed through untouched")
local englishOffline = ERR_FRIEND_OFFLINE_S
ERR_FRIEND_OFFLINE_S = "%s ist jetzt offline."
check(mock.SystemMessage("Jaina Proudmoore ist jetzt offline.") == "Anna ist jetzt offline.", "the offline notice is found in the client's language")
ERR_FRIEND_OFFLINE_S = englishOffline
enable("chatAliases", false)
check(mock.CountMessageFilters("CHAT_MSG_SYSTEM") == 0 and mock.SystemMessage(online) == online, "switching off removes the filter for system lines")
enable("chatAliases")

check(Aliases.Set("Thrall", "|cffff0000Bo|r|Hx|hss") and Aliases.Get("Thrall") == "cffff0000BorHxhss", "an alias cannot carry colours or links")
check(Aliases.Set("Thrall", string.rep("ä", 40)) and #Aliases.Get("Thrall") == 48, "a long alias is cut at a whole character")
Aliases.Set("Thrall", "Boss")
check(Aliases.List()[1].alias == "Anna" and Aliases.List()[2].alias == "Boss" and #Aliases.List() == 2, "the list is sorted by alias")
check(not Aliases.Set("", "x") and not Aliases.Set("  ", "x") and not Aliases.Set(nil, "x"), "an alias needs a name")

-- Tooltip
local aliasLines = {}
GameTooltip.AddDoubleLine = function(_, left, right)
    aliasLines[#aliasLines + 1] = left .. "=" .. right
end
local unitHook
for _, hook in ipairs(TooltipDataProcessor.postCalls) do
    if hook.dataType == Enum.TooltipDataType.Unit then unitHook = hook end
end
check(#TooltipDataProcessor.postCalls == 2 and unitHook, "unit and exchange tooltip hooks coexist")
setState({ tooltipUnit = "mouseover", units = {
    mouseover = { name = "Jaina", surname = "Proudmoore", isPlayer = true },
    target = { name = "Thrall", isPlayer = false },
} })
unitHook.fn(GameTooltip, {})
check(#aliasLines == 1 and aliasLines[1] == "Alias=Anna", "a player's tooltip gets the alias line")
unitHook.fn(CreateFrame("GameTooltip"), {})
check(#aliasLines == 1, "other tooltips are left alone")
mock.state.tooltipUnit = "target"
unitHook.fn(GameTooltip, {})
check(#aliasLines == 1, "a creature with the same name as a player gets none")
mock.state.tooltipUnit = "mouseover"
enable("tooltipAliases", false)
unitHook.fn(GameTooltip, {})
check(#aliasLines == 1, "switched off, the tooltip hook is silent")
enable("tooltipAliases")
check(#TooltipDataProcessor.postCalls == 2, "switching on again does not hook twice")

-- Context menu
local function menuTexts(entries)
    local texts = {}
    for i, entry in ipairs(entries) do
        texts[i] = entry.text
    end
    return table.concat(texts, "|")
end
local entries = mock.OpenMenu("MENU_UNIT_FRIEND", { name = "Varian", surname = "Wrynn" })
check(menuTexts(entries) == "-|Set alias", "a player without alias gets one entry: " .. menuTexts(entries))
entries = mock.OpenMenu("MENU_UNIT_TARGET", { unit = "mouseover", name = "Jaina", surname = "Proudmoore" })
check(menuTexts(entries) == "-|Edit alias|" .. ns.UI.Colored("danger", "Remove alias"), "a player with alias can change or remove it: " .. menuTexts(entries))
check(#mock.OpenMenu("MENU_UNIT_TARGET", { unit = "target", name = "Thrall" }) == 0, "creatures get no entry")
check(#mock.OpenMenu("MENU_UNIT_FRIEND", { name = "Someone", bnetIDAccount = 7 }) == 0, "nor does a Battle.net friend whose BattleTag is unknown")
check(#mock.OpenMenu("MENU_UNIT_FRIEND", {}) == 0, "nor a menu without a name")
check(Menu.callbacks.MENU_UNIT_SELF == nil, "menus that are not about another player are not touched")
mock.reset()
entries[3].click()
check(Aliases.Get("Jaina Proudmoore") == nil and lastChat():find("Jaina Proudmoore", 1, true) ~= nil, "removing from the menu works and is reported in one line")
enable("aliasMenu", false)
check(#mock.OpenMenu("MENU_UNIT_FRIEND", { name = "Varian", surname = "Wrynn" }) == 0, "switched off, the menus stay as they are")
enable("aliasMenu")

-- Guildy: its name formatter shows the alias wherever Guildy draws a name.
local guildy = ns.features.guildyAliases
local Format = GuildyAPI.formatters.Famulus
check(guildy.enabled and type(Format) == "function", "with Guildy loaded, the formatter is registered at login")
check(Format("Thrall") == "Boss" and Format("Varian Wrynn") == nil, "Guildy shows the alias, other names stay")
local refreshes = GuildyAPI.refreshes
ns:SetOption("guildyAliases", "style", "both")
check(Format("Thrall") == "Boss (Thrall)" and GuildyAPI.refreshes == refreshes + 1, "the display option applies and redraws Guildy")
ns:SetOption("guildyAliases", "style", "alias")
refreshes = GuildyAPI.refreshes
Aliases.Set("Varian Wrynn", "King")
check(Format("Varian Wrynn") == "King" and GuildyAPI.refreshes == refreshes + 1, "a new alias redraws Guildy")
Aliases.Set("Varian Wrynn", nil)
enable("guildyAliases", false)
check(GuildyAPI.formatters.Famulus == nil, "switching off unregisters the formatter")
refreshes = GuildyAPI.refreshes
Aliases.Set("Varian Wrynn", "King")
Aliases.Set("Varian Wrynn", nil)
check(GuildyAPI.refreshes == refreshes, "switched off, alias changes leave Guildy alone")
enable("guildyAliases")
check(GuildyAPI.formatters.Famulus ~= nil, "switching on registers it again")
-- Without Guildy the feature stays off and the window does not list it.
mock.loadedAddons.Guildy = nil
guildy.available = nil
check(not guildy:IsShown() and not guildy:IsAvailable() and guildy.missing == "addon Guildy", "without Guildy the feature is not available")
ns:SyncFeature(guildy)
check(not guildy.enabled and GuildyAPI.formatters.Famulus == nil, "and does not run")
mock.loadedAddons.Guildy = true
guildy.available = nil
ns:SyncFeature(guildy)
check(guildy.enabled, "with Guildy back it runs again")

-- Battle.net: an alias for a BattleTag covers every character of the account.
local accountAliases = ns.features.accountAliases
check(accountAliases.enabled and ns:CountRegisteredEvents() == journeyEvents, "without an alias for an account the friends list is not watched")
check(Aliases.BattleTag(" Anna#1234 ") == "Anna#1234" and Aliases.BattleTag("Jaina Proudmoore") == nil
    and Aliases.BattleTag("Anna#") == nil and Aliases.BattleTag(mock.SECRET) == nil, "a BattleTag is told apart from a character name")
mock.state.bnFriends = {
    { battleTag = "Anna#1234", games = { { characterName = "Jaina Proudmoore" } } },
    { battleTag = "Bert#77", games = { { characterName = "Other Game", wowProjectID = 1 }, { characterName = "Varian Wrynn" } } },
    { battleTag = "Carl#5", games = {} },
}
check(Aliases.Set("anna#1234", "Anna") and Aliases.AccountCount() == 1 and Aliases.Count() == 2, "an alias can be set for a BattleTag")
check(FamulusDB.accountAliases["anna#1234"].alias == "Anna" and FamulusDB.aliases["anna#1234"] == nil and FamulusDB.profile.accountAliases == nil,
    "it is saved account-wide in a list of its own")
check(FamulusDB.accountAliases["anna#1234"].tag == "Anna#1234", "a BattleTag typed by hand takes the spelling of the friends list")
check(Aliases.Get("Jaina", "Proudmoore") == "Anna", "the character the friend is online on has the alias at once")
check(Aliases.Get("Varian Wrynn") == nil, "characters of other friends do not")
check(ns:CountRegisteredEvents() == journeyEvents + #accountAliases.EVENTS, "from now on the friends list is watched")
mock.state.bnFriends[1].games[1].characterName = "Sylvanas Windrunner"
mock.Fire("BN_FRIEND_INFO_CHANGED", 1)
check(Aliases.Get("Sylvanas-Windrunner") == "Anna" and Aliases.Get("Jaina Proudmoore") == "Anna", "a character the friend switches to is added, the first one is kept")
mock.state.bnFriends[1].games[2] = { characterName = "Tyrande" }
mock.Fire("BN_FRIEND_ACCOUNT_ONLINE", 4711)
check(Aliases.Get("Tyrande") == "Anna", "an event without a place in the list reads the whole list")
Aliases.Set("Bert#77", "Bert")
check(Aliases.Get("Varian Wrynn") == "Bert" and Aliases.Get("Other Game") == nil, "characters of other games are ignored")
Aliases.Set("Jaina Proudmoore", "Jay")
check(Aliases.Get("Jaina Proudmoore") == "Jay" and select(2, Aliases.Account("Jaina Proudmoore")) == "Anna", "an alias of the character itself wins over the account's")
Aliases.Set("Jaina Proudmoore", nil)
check(Aliases.Get("Jaina Proudmoore") == "Anna" and Aliases.GetOwn("Jaina Proudmoore") == nil and Aliases.GetOwn("Anna#1234") == "Anna",
    "without it the account's alias is back; GetOwn tells the two apart")
check(mock.SenderName("CHAT_MSG_SAY", "Sylvanas-Windrunner", "Sylvanas-Windrunner") == "Anna" and Format("Varian Wrynn") == "Bert",
    "chat and Guildy show the account's alias")
local accountList = Aliases.List()
check(#accountList == 3 and accountList[1].account and accountList[1].name == "Anna#1234"
    and table.concat(accountList[1].chars, ",") == "Jaina Proudmoore,Sylvanas Windrunner,Tyrande" and not accountList[3].account,
    "the list names an account by its BattleTag, with its characters")
entries = mock.OpenMenu("MENU_UNIT_BN_FRIEND", { bnetIDAccount = 3, accountInfo = { battleTag = "Carl#5" } })
check(menuTexts(entries) == "-|Set alias for all characters", "a Battle.net friend's menu offers an alias for the account: " .. menuTexts(entries))
entries = mock.OpenMenu("MENU_UNIT_BN_FRIEND_OFFLINE", { bnetIDAccount = 1, battleTag = "Anna#1234" })
check(menuTexts(entries) == "-|Edit alias for all characters|" .. ns.UI.Colored("danger", "Remove alias for all characters"), "with an alias it can be changed or removed: " .. menuTexts(entries))
entries = mock.OpenMenu("MENU_UNIT_FRIEND", { name = "Tyrande" })
check(menuTexts(entries) == "-|Set alias|Edit alias for all characters|" .. ns.UI.Colored("danger", "Remove alias for all characters"),
    "a character of such an account offers both: " .. menuTexts(entries))
mock.state.bnFriends[3].games[1] = { characterName = "Anduin Wrynn" }
entries = mock.OpenMenu("MENU_UNIT_PARTY", { name = "Anduin", surname = "Wrynn" })
check(menuTexts(entries) == "-|Set alias|Set alias for all characters", "so does a character a Battle.net friend is online on: " .. menuTexts(entries))
entries = mock.OpenMenu("MENU_UNIT_BN_FRIEND", { bnetIDAccount = 2, battleTag = "Bert#77" })
mock.reset()
entries[3].click()
check(Aliases.Get("Varian Wrynn") == nil and Aliases.AccountCount() == 1 and lastChat():find("Bert#77", 1, true) ~= nil,
    "removing an account's alias takes it from all its characters, reported in one line")
enable("accountAliases", false)
check(ns:CountRegisteredEvents() == journeyEvents and Aliases.Get("Tyrande") == "Anna", "switched off, the friends list is left alone and known characters keep the alias")
enable("accountAliases")
check(ns:CountRegisteredEvents() == journeyEvents + #accountAliases.EVENTS, "switched on, it is watched again")
FamulusDB.accountAliases.broken = "x"
FamulusDB.accountAliases["x#1"] = { tag = "Y#2", alias = "a", chars = {} }
ns:Fire("DATABASE_READY")
check(Aliases.AccountCount() == 1 and Aliases.Count() == 2 and Aliases.Get("Tyrande") == "Anna" and FamulusDB.accountAliases.broken == nil
    and FamulusDB.accountAliases["x#1"] == nil, "saved accounts and their characters are read, broken entries are dropped")
Aliases.Set("Anna#1234", nil)
check(Aliases.Get("Tyrande") == nil and FamulusDB.accountAliases == nil and ns:CountRegisteredEvents() == journeyEvents,
    "without the last account alias its characters are forgotten and the friends list is no longer watched")
mock.state.bnFriends = nil

-- The category switch stops all of them; the list itself stays.
ns:SetOption("categories", "aliases", false)
check(mock.CountSenderFilters() == 0 and #mock.OpenMenu("MENU_UNIT_FRIEND", { name = "Thrall" }) == 0, "the category switch stops the alias features")
check(GuildyAPI.formatters.Famulus == nil, "including the Guildy formatter")
check(Aliases.Count() == 1, "but keeps the list")
ns:SetOption("categories", "aliases", true)
check(mock.SenderName("CHAT_MSG_SAY", "Thrall", "Thrall") == "Boss", "and everything resumes")

-- Loading a saved list, including one that was edited by hand.
FamulusDB.aliases = { thrall = { name = "Thrall", alias = "Boss" }, broken = "x", [5] = { name = "a", alias = "b" } }
ns:Fire("DATABASE_READY")
check(Aliases.Count() == 1 and Aliases.Get("Thrall") == "Boss" and FamulusDB.aliases.broken == nil, "a saved list is read, broken entries are dropped")
Aliases.Set("Thrall", nil)
check(Aliases.Count() == 0 and FamulusDB.aliases == nil, "an empty list is not saved")
check(ns:CountRegisteredEvents() == journeyEvents and mock.ActiveTimers() == 0, "the alias features need no game event and no timer")
GameTooltip.AddDoubleLine = nil
setState({})

---------------------------------------------------------------------------
section("Settings window")
---------------------------------------------------------------------------

check(not FamulusOptionsFrame:IsShown(), "the window is closed (built only by the first login's welcome, see \"Login\")")
SlashCmdList.FAMULUS("")
local window = FamulusOptionsFrame
check(window ~= nil and window:IsShown(), "/fam opens the window")
mock.Advance(0.3)
check(window:GetAlpha() == 1, "fade-in finishes")
check(mock.CountOnUpdateFrames() == 0, "no animation keeps running afterwards (got " .. mock.CountOnUpdateFrames() .. ")")
do -- grain: one texel per screen pixel, not per UI unit rounded to pixels (3 x 3 blocks at 4K)
    check(window.grain and window.grain.Fit and ns.UI.ScreenPixel(window) == ns.UI.Pixel(window),
        "the window's grain can be fitted again; without the client's factor a screen pixel falls back to UI.Pixel")
    PixelUtil.GetPixelToUIUnitFactor = function()
        return 768 / 2160
    end
    check(math.abs(ns.UI.ScreenPixel(window) - 768 / 2160 / window:GetEffectiveScale()) < 1e-9,
        "at 4K a screen pixel is 768/2160 of a UI unit, whatever UI.Pixel says")
    PixelUtil.GetPixelToUIUnitFactor = nil
end

-- Collect the row buttons and navigation buttons that were created.
local function visibleRows()
    local list = {}
    for _, frame in ipairs(mock.frames) do
        if frame.item and frame:IsVisible() then
            list[#list + 1] = frame
        end
    end
    return list
end
local function navButton(text)
    for _, frame in ipairs(mock.frames) do
        if frame.navId and frame.label:GetText() == text then
            return frame
        end
    end
end

local function tabButton(text)
    for _, button in ipairs(window.tabs.buttons) do
        if button:IsShown() and button.label:GetText() == text then
            return button
        end
    end
end

-- A feature's right-aligned settings tab.
local function openSettings(label)
    mock.Click(navButton(label))
    mock.Click(tabButton(ns.L.cat_general))
    mock.Advance(0.1)
end

-- A tab in the bar of a page without sidebar.
local function pageTab(text)
    for _, button in ipairs(window.tabs.buttons) do
        if button:IsShown() and button.label:GetText() == text then
            return button
        end
    end
end

-- The welcome page (UI/Window/Welcome.lua), or with news the news page on the
-- same splash frame (UI/Window/NewsPage.lua), once it has been built. (One
-- function for both: the main chunk is near Lua's 200 locals.)
local function welcomePage(news)
    for _, frame in ipairs(mock.frames) do
        if (news and frame.newsRows) or (not news and frame.setup and frame.step and frame.done) then
            return frame
        end
    end
end

-- With the defaults the window opens on the welcome page, over sidebar and
-- content, until the player chooses.
do
    local page = welcomePage()
    check(page ~= nil and page:IsShown() and page.start:IsShown() and not page.step:IsShown()
        and page.title:GetText() == ns.L.ui_welcome_title and page.eyebrow:GetText() == "FAMULUS SETUP",
        "with the defaults the window opens on the welcome page, in the website's words; the head keeps only logo, name and close")
    check(#page.areas == 5 and page.areas[4].name:GetText() == ns.L.area_exchange
        and page.areas[5].name:GetText() == ns.L.area_aliases, "setup introduces all five areas in sidebar order")
    check(page.stage:IsShown() and page.stage.current == "book" and page.stage.lit and page.areas[1].mark:IsShown()
        and not page.areas[2].mark:IsShown(), "beside them the chronicle's picture, its row chosen")
    mock.Click(page.areas[3])
    check(page.stage.current == "setupPlans" and page.areas[3].mark:IsShown() and not page.areas[1].mark:IsShown(),
        "pointing at another part shows its picture")
    mock.Click(page.areas[1])
    check(page.setup.label:GetText() == ns.L.ui_welcome_setup and page.chronicle.label:GetText() == ns.L.ui_setup_keep
        and page.channels:GetText() == "Chronicle sharing: Off\nParty chat announcements: On",
        "opening the book and setting up are separate; both channels give their actual state")
    ns:SetOption("groupChat", "enabled", false)
    mock.Advance(0.1)
    check(page.channels:GetText() == "Chronicle sharing: Off\nParty chat announcements: Off", "the open start follows a party chat change alone")
    ns:SetOption("sharing", "enabled", true)
    mock.Advance(0.1)
    check(page.channels:GetText() == "Chronicle sharing: On\nParty chat announcements: Off", "the two channels are independent")
    ns:SetOption("sharing", "enabled", false)
    ns:SetOption("groupChat", "enabled", true)
    page:Refresh()
    check(page.embers.playing, "the page's own sparks rise")
    local dots = page.scheme.swatches.dots
    check(page.scheme:IsShown() and page.scheme.label:GetText() == "Colour scheme" and #dots == #ns.UI.accents
        and dots[1].selected, "the colour scheme can be chosen on the page, the default marked")
    mock.Click(dots[2])
    mock.Advance(0.1)
    check(ns:GetOption("general", "accent") == ns.UI.accents[2] and page.scheme.swatches.dots[2].selected
        and not page.scheme.swatches.dots[1].selected and page.start:IsShown(), "a click changes it at once; the page stays")
    for i, dot in ipairs(dots) do
        dot.scripts.OnEnter(dot)
        check(ns.UI.tip.text:GetText() == ns.L["g_accent_" .. ns.UI.accents[i]], "the swatch names its colour")
        dot.scripts.OnLeave(dot)
    end
    ns:SetOption("general", "accent", ns.UI.accents[1])
    mock.Advance(0.1)
    local lookChips = page.looks.chips
    check(page.looks:IsShown() and page.looks.label:GetText() == "Look" and lookChips[1]:IsShown() and lookChips[2]:IsShown()
        and lookChips[1].label:GetText() == ns.L.g_skin_modern and lookChips[1].on and not lookChips[2].on,
        "the look can be chosen on the page too, beside the colour scheme; the window's own is lit")
    mock.Click(lookChips[2])
    mock.Advance(0.1)
    check(ns.UI.skin == "bronze" and ns:GetOption("general", "skin") == "bronze" and page.looks.chips[2].on
        and not page.scheme:IsShown() and not page.embers.playing and page.start:IsShown(),
        "Forever bronze at a click: the window follows, no colour scheme to choose, the page's sparks stop")
    mock.Click(lookChips[1])
    mock.Advance(0.1)
    check(ns.UI.skin == "modern" and page.scheme:IsShown() and page.embers.playing and lookChips[1].on,
        "back to the window's own look: the scheme is offered again, the sparks rise")
    mock.Click(page.setup)
    check(page.step:IsShown() and not page.start:IsShown() and page.count:GetText() == "STEP 1 OF 5  ·  CHRONICLE"
        and page.name:GetText() == ns.L.ui_setup_chronicle and page.audience:GetText() == ns.L.ui_welcome_shares
        and page.stage.current == "book" and not ns.features.sharing.enabled,
        "setup explains what will be shared before it switches anything on")
    SlashCmdList.FAMULUS("")
    check(not window:IsShown() and FamulusDB.welcome == nil and not page.embers.playing, "closing the window is no choice")
    SlashCmdList.FAMULUS("")
    check(page:IsShown() and page.start:IsShown(), "so the next opening shows the page again, from the start")
    mock.Click(page.chronicle)
    local off = true
    for _, id in ipairs(ns.UI.Welcome.FEATURES) do
        off = off and not ns:GetOption(id, "enabled")
    end
    check(FamulusDB.welcome == true and not page:IsShown() and off and not page.embers.playing,
        "opening the chronicle accepts the existing choices")
end

for index, id in ipairs({ "chronicle", "campfire", "readiness", "exchange", "aliases" }) do
    check(ns.areas[index].id == id and ns.categories[index] == id, "sidebar and settings order for " .. id)
end
check(tabButton("Everyone") and tabButton("Everyone").selected
    and navButton("Chronicle").selected and window.area:IsShown() and window.area.icon:IsShown()
    and window.area.name:GetText() == "Chronicle" and window.area.desc:GetText() == ns.L.area_chronicle_desc
    and window.area.tile:GetWidth() == 44 and window.area.name.fontSize == 20 and window.area.desc.fontSize == 12,
    "the first page introduces the Chronicle above its tabs")
check(navButton("Chronicle") and navButton("Campfire") and navButton("Aliases") and navButton("Settings") and navButton("About"),
    "the head lists the main features and the addon's own pages")
check(not navButton("Chronicle").icon:IsDesaturated() and navButton("Campfire").icon:IsDesaturated()
    and navButton("Aliases").icon:IsDesaturated() and ns.UI.gameIcons.area_campfire ~= nil,
    "each area has an icon of the game on its tile, in colour while chosen, grey otherwise")
mock.Click(navButton("Aliases"))
check(navButton("Aliases"):GetHeight() == 48 and navButton("Aliases").icon:GetParent():GetWidth() == 26
    and window.search:GetHeight() == 28 and navButton("Chronicle").mockPoint[3] - navButton("Campfire").mockPoint[3] == 48 + ns.UI.space.action
    and window.area.tile:GetWidth() == 44, "the compact sidebar leaves the page icon at full size")
check(navButton("Aliases").label.fontSize == 13 and navButton("Aliases").label.font == ns.UI.fonts.regular
    and navButton("Chronicle").label.font == ns.UI.fonts.regular
    and navButton("Aliases").ground:Look().border.token == "navEdge"
    and navButton("Chronicle").ground:Look().border.token == "navBorder",
    "the selected feature keeps the regular face and gains an accent outline")
check(tabButton("Aliases").selected and tabButton("Settings").gear:IsShown() and navButton("Aliases").selected
    and window.area.name:GetText() == "Aliases", "aliases opens the list with its own heading and settings tab")
check(not navButton("Quality of Life") and not navButton("Journal"), "and nothing else")
check(window.search:GetParent() == window.sidebar and window.search:IsShown(), "the search sits at the top of the sidebar")
check(navButton("Aliases"):GetParent() == window.sidebar and navButton("Settings"):GetParent() == window.sidebar
    and navButton("About"):GetParent() == window.sidebar, "the main features and the addon's own pages are entries in the sidebar")
check(navButton("Aliases").selected and navButton("Aliases"):GetHeight() > navButton("Settings"):GetHeight()
    and navButton("Aliases").count:GetText() == "0" and not navButton("Aliases").pill:IsShown(),
    "the main feature is a selected card that counts its aliases: " .. tostring(navButton("Aliases").count:GetText()))
mock.Click(navButton("Chronicle"))
mock.Click(tabButton("My journey"))
check(tabButton("My journey").label.fontSize == 12 and tabButton("My journey").label.font == ns.UI.fonts.regular
    and tabButton("Everyone").label.font == ns.UI.fonts.regular,
    "active and inactive tabs use the same regular face")
check(tabButton("My journey").selected and not tabButton("Everyone").selected, "a click on a tab chooses it")
do
    local mine, everyone = tabButton("My journey"), tabButton("Everyone")
    check(mine:GetParent() == window.tabs and everyone.mockPoint[1] == "BOTTOMLEFT"
        and mine.mockPoint[4] > everyone.mockPoint[4] and navButton("Chronicle"):GetHeight() == navButton("Aliases"):GetHeight(),
        "the chosen area's tabs stand side by side at the top of the content; its sidebar entry stays a plain card")
    check(tabButton("Settings").gear:IsShown() and mine.bar:Look().bar:IsShown() and not everyone.bar:Look().bar:IsShown(),
        "the settings tab has a gear and the chosen content tab is underlined")
    check(window.resetButton.mockPoint[2] == tabButton("Settings") and tabButton("Settings").mockPoint[1] == "BOTTOMRIGHT",
        "the settings tab stays at the right edge beside reset")
    mock.Click(tabButton("Settings"))
    local underline = tabButton("Settings").bar:Look().bar
    check(underline.mockPoint[2] < -10 and underline:IsShown(), "the settings underline starts from the previous tab")
    mock.Advance(0.06)
    check(underline.mockPoint[2] < -10, "the underline moves across the gap")
    local edge = window.tabs.motion.right
    mock.Click(navButton("Chronicle"))
    check(math.abs(window.tabs.motion.right - edge) < 0.001, "a rapid tab reversal starts at the visible edge")
    mock.Advance(0.2)
    check(mine.bar:Look().bar.mockPoint[2] == -10 and not underline:IsShown(),
        "a second tab change settles at the new label")
    check(tabButton("My journey").selected and not window.resetButton:IsShown(),
        "the sidebar restores the last content tab after opening local settings")
    mock.Click(tabButton("Everyone"))
    mock.Click(navButton("Settings"))
    local labels = {}
    for _, button in ipairs(window.tabs.buttons) do
        if button:IsShown() then
            labels[#labels + 1] = button.label:GetText()
        end
    end
    check(table.concat(labels, ", ") == "General, Widget, Appearance, Language & time",
        "only global settings remain: " .. table.concat(labels, ", "))
    openSettings("Aliases")
end
-- A settings tab: its features as entries on the left, the chosen one in
-- full on the right.
local function visibleEntries()
    local list = {}
    for _, frame in ipairs(mock.frames) do
        if frame.entry and frame.switch and frame:IsVisible() then
            list[#list + 1] = frame
        end
    end
    return list
end
local detail = window.detail
local entries = visibleEntries()
local master = entries[1]
check(#entries == 6 and master.entry.item.section == "categories" and master.entry.item.key == "aliases" and master.chosen
    and detail.title:GetText() == ns.L.area_aliases and entries[2].label:GetText() == ns.L.f_chatAliases,
    "Aliases › Settings starts with the master switch, chosen, then the five features (got " .. #entries .. ")")
table.remove(entries, 1) -- the features, as the checks below count them
mock.Click(entries[1])
check(entries[1].chosen and not entries[2].chosen and not master.chosen, "a click chooses the first feature")
check(not window.scroll:IsShown() and window.list:GetWidth() == 296 and detail:IsVisible() and detail.title:GetText() == ns.L.f_chatAliases
    and detail.desc:GetText() == ns.L.f_chatAliases_desc, "on the right the chosen feature in full: its name and what it does")
check(detail.crumb:GetText() == "Aliases", "above the name the page it belongs to")
check(entries[1].entry.item.icon == "chat" and entries[1].icon:IsShown() and entries[1].tile.token == "accentSoft"
    and entries[5].entry.item.icon == "shield", "every entry has its feature's icon, on a lit tile while it runs")
local iconsKnown = true
for _, feature in ipairs(ns.featureList) do
    iconsKnown = iconsKnown and feature.icon ~= nil and ns.UI.media[feature.icon] ~= nil
end
check(iconsKnown, "every feature names an icon the window has")
check(entries[1].mark:IsShown() and not entries[2].mark:IsShown() and entries[1].ground:Look().fill.parts[1]:IsShown()
    and entries[1].ground:Look().fill.token == "settingSelected" and entries[1].ground:Look().border == nil
    and not entries[2].ground:Look().fill.parts[1]:IsShown() and entries[2].divider:IsShown(),
    "only the chosen setting has a tint, with an accent mark and no frame")
check(entries[1].sub:GetText() == "On  ·  1 option" and entries[3].sub:GetText() == "On" and entries[1].toggle.on,
    "below each name whether it is on and how many options it has; its switch at the right")
check(detail.pills[1].text:GetText() == "On" and detail.pills[2].text:GetText() == "Default: on" and detail.toggle.on,
    "the detail says whether it is on and what its default is")
local rows = visibleRows()
check(#rows == 1 and rows[1].item.id == "chatAliases.style" and rows[1].dropdown:IsShown() and rows[1].desc:IsShown()
    and detail.optionsTitle:GetText() == "Options" and not detail.chipsTitle:IsShown(),
    "its option is a row with its help text below \"Options\"; no chips (got " .. #rows .. ")")
-- Its picture: a few lines of chat, drawn live, one friend there under an alias.
local previewsKnown = true
for _, feature in ipairs(ns.featureList) do
    previewsKnown = previewsKnown and (feature.preview == nil or ns.UI.Previews.Has(feature.preview))
end
check(previewsKnown, "every feature's picture names a scene the window has")
local chatScene = detail.stage.scenes.chat
local function chatLine(index)
    local line = chatScene.lines[index]
    return line[1]:GetText() .. line[2]:GetText() .. line[3]:GetText(), line.outline:IsShown()
end
check(detail.stage:IsShown() and detail.stage.current == "chat" and chatScene:IsVisible() and detail.crumb.mockPoint[5] < -200,
    "above the name a picture of what it does")
check(chatLine(1) == "[Guild] [Mira Stormfeather]: I'll bring torches." and not select(2, chatLine(1))
    and chatLine(2) == "[Guild] [Dad]: Who's coming to Uldaman?" and select(2, chatLine(2))
    and chatLine(3) == "[Party] [Lysa Morningdew]: I'm in, give me five minutes."
    and chatLine(4) == "Dad has come online." and select(2, chatLine(4)),
    "the chronicle's sample people chat; one of them under an alias, marked, also in the online notice: " .. chatLine(2))
local nameAnchor = chatScene.lines[4][2].mockPoint
check(nameAnchor[1] == "TOPLEFT" and nameAnchor[2] == chatScene.lines[4][1] and nameAnchor[3] == "TOPRIGHT",
    "the parts of a line meet top to top, so a name at its start stays in its line")
local twinkling = 0
for _, group in ipairs(chatScene.animations) do
    twinkling = twinkling + (group:IsPlaying() and 1 or 0)
end
check(twinkling > 0 and twinkling == #chatScene.animations, "behind it a night sky whose stars twinkle while it shows")
ns:SetOption("chatAliases", "style", "both")
mock.Advance(0.1)
check(chatLine(2) == "[Guild] [Dad (Borin Ironbeard)]: Who's coming to Uldaman?" and chatLine(4) == "Dad (Borin Ironbeard) has come online.",
    "the picture follows the option: " .. chatLine(2))
ns:SetOption("chatAliases", "style", "alias")
mock.Advance(0.1)
check(chatLine(2) == "[Guild] [Dad]: Who's coming to Uldaman?", "and back")
ns:SetOption("general", "language", "deDE")
mock.Advance(0.1)
check(chatLine(2) == "[Gilde] [Papa]: Wer kommt mit nach Uldaman?" and chatLine(1) == "[Gilde] [Mira Sturmfeder]: Ich bring Fackeln mit.",
    "and the language: " .. chatLine(2))
ns:SetOption("general", "language", "auto")
mock.Advance(0.1)
check(chatLine(2) == "[Guild] [Dad]: Who's coming to Uldaman?", "and back to English")
check(window.resetButton:IsShown() and window.resetButton.disabled, "reset is greyed out while the tab is on its defaults")
window.resetButton.scripts.OnEnter(window.resetButton)
mock.Advance(0.20)
check(ns.UI.tip:IsShown() and ns.UI.tip.note:GetText() == ns.L.ui_tip_defaults, "disabled reset explains the defaults")
window.resetButton.scripts.OnLeave(window.resetButton)
mock.Click(window.resetButton)
check(window.resetButton.label:GetText() == "Reset", "and a click on it does nothing")
check(window.master == nil, "the pages carry no master switch any more")
-- The master switch is the first entry on Aliases › Settings; tests flip it directly too.
local function flipAliases()
    ns:SetOption("categories", "aliases", not ns:IsCategoryEnabled("aliases"))
end

-- The entry's own switch.
local optionRow = rows[1]
check(not optionRow.disabled and not detail.off:IsShown(), "the option of a running feature can be changed")
mock.Click(entries[1].switch)
check(not ns.features.chatAliases.enabled, "the switch in the entry turns the feature off")
mock.Advance(0.3)
check(entries[1].chosen and detail.title:GetText() == ns.L.f_chatAliases, "without choosing another entry")
check(optionRow:IsVisible() and optionRow.disabled and optionRow.dropdown:IsShown() and optionRow.desc:IsShown(),
    "its option stays in full, greyed out")
check(detail.off:IsShown() and detail.off:GetText() == "Switch on \"Aliases in chat\" to change its options.",
    "and the detail says why: " .. tostring(detail.off:GetText()))
check(entries[1].sub:GetText() == "Off  ·  1 option" and not entries[1].toggle.on and detail.pills[1].text:GetText() == "Off"
    and not detail.toggle.on and entries[1].tile.token == "control", "entry and detail show that it is off")
check(not window.resetButton.disabled, "reset becomes available once something differs from the defaults")
check(chatLine(2) == "[Guild] [Borin Ironbeard]: Who's coming to Uldaman?" and not select(2, chatLine(2))
    and chatLine(4) == "Borin Ironbeard has come online.", "switched off, the picture's chat shows the name: " .. chatLine(2))
check(tostring(ns.AliasService.Count()) == navButton("Aliases").count:GetText(), "the sidebar card counts the aliases: " .. tostring(navButton("Aliases").count:GetText()))
ns:SetOption("chatAliases", "style", "both")
mock.Advance(0.3)
check(optionRow.dropdown.text:GetText() == ns.L.o_chatAliases_style_both, "a chosen value shows while greyed out as well")
mock.Click(optionRow)
mock.Advance(0.05)
local menuOpen = false
for _, frame in ipairs(mock.frames) do
    menuOpen = menuOpen or (frame.value == "alias" and frame.check ~= nil and frame:IsVisible())
end
check(not menuOpen and ns:GetOption("chatAliases", "style") == "both", "and clicks on it do nothing")
ns:SetOption("chatAliases", "style", "alias")

-- Master switch: everything on the tab stops, the choices stay.
mock.Click(master.switch)
mock.Advance(0.3)
check(not ns:IsCategoryEnabled("aliases") and not ns.features.tooltipAliases.enabled, "the master switch stops the features of its category")
check(mock.CountSenderFilters() == 0, "nothing of a switched-off category reacts to the game")
check(ns:GetOption("tooltipAliases", "enabled") == true and ns:GetOption("chatAliases", "enabled") == false, "the features' own settings are kept")
check(not window.offNotice:IsShown() and #visibleEntries() == 6 and detail:IsVisible() and not master.toggle.on
    and tabButton("Settings").label:GetAlpha() == 1, "its tab in the settings stays whole, so it can be switched on again there")
check(FamulusDB.profile.categories.aliases == false, "the switch is saved")
mock.Click(entries[2])
check(entries[2].sub:GetText() == ns.L.ui_paused_category:format(ns.L.area_aliases)
    and detail.desc:GetText() == entries[2].sub:GetText() and detail.pills[1].text:GetText() == ns.L.ui_saved_on,
    "a saved-on feature tells why it is paused in the list and the detail")
check(entries[1].sub:GetText() == "Off  ·  1 option", "a feature switched off by choice stays off")
mock.Click(entries[1])
enable("chatAliases")
check(not ns.features.chatAliases.enabled, "a feature cannot be started while its category is off")
enable("chatAliases", false)
check(ns.features.liveFeed.enabled, "other categories keep running")
flipAliases()
mock.Advance(0.3)
check(ns.features.tooltipAliases.enabled and FamulusDB.profile.categories == nil, "switching the category on again resumes the features")
check(master.toggle.on and #visibleEntries() == 6 and detail:IsVisible(), "and the tab shows it on again")

mock.Click(detail.switch)
check(ns.features.chatAliases.enabled, "the switch beside the feature's name turns it on again")
mock.Advance(0.3)
check(not optionRow.disabled and not detail.off:IsShown() and entries[1].toggle.on, "which frees its option")
check(window.resetButton.disabled, "back on defaults, reset is greyed out again")

-- Choosing another entry.
mock.Click(entries[2])
check(entries[2].chosen and not entries[1].chosen and entries[2].mark:IsShown() and not entries[1].mark:IsShown()
    and detail.title:GetText() == ns.L.f_tooltipAliases and #visibleRows() == 0 and not detail.optionsTitle:IsShown(),
    "a click on an entry shows that feature; one without options shows none")
mock.Click(entries[2].switch)
mock.Advance(0.3)
check(not ns.features.tooltipAliases.enabled and entries[2].sub:GetText() == "Off" and not detail.toggle.on and entries[2].chosen,
    "its switch turns it off and both sides follow")
mock.Click(detail.switch)
mock.Advance(0.3)
check(ns.features.tooltipAliases.enabled and entries[2].toggle.on, "and on again")

do -- Surfaces: the window's parts name their kind, and the skin in use draws them.
    local UI = ns.UI
    local complete = true
    for _, drawers in pairs(UI.skins) do
        for _, kind in ipairs(UI.SURFACE_KINDS) do
            complete = complete and drawers[kind] ~= nil and drawers[kind].Draw ~= nil
        end
    end
    check(complete, "every skin draws every kind of surface")
    check(not pcall(UI.Surface, CreateFrame("Frame"), "plate"), "a surface of a kind no skin knows is refused")
    -- A skin that draws every kind as one plain texture.
    local plain = {}
    for _, kind in ipairs(UI.SURFACE_KINDS) do
        plain[kind] = {
            Draw = function(frame)
                return { parts = { frame:CreateTexture(nil, "BACKGROUND") } }
            end,
        }
    end
    UI.skins.test = plain
    local switch, chosen, other = entries[2].toggle.surface, entries[2].ground, entries[1].ground
    UI.SetSkin("test")
    check(switch:Look().parts[1]:IsShown() and not switch.looks.modern.knob:IsShown()
        and chosen:Look().parts[1]:IsShown() and not chosen.looks.modern.fill.parts[1]:IsShown(),
        "another skin draws its own look at once and hides the old one, without /reload")
    UI.SetSkin("modern")
    check(not switch.looks.test.parts[1]:IsShown() and switch.looks.modern.knob:IsShown()
        and switch.looks.modern.edge:IsShown() and switch.looks.modern.track.parts[1]:IsShown() and chosen.looks.modern.fill.parts[1]:IsShown()
        and not other.looks.modern.fill.parts[1]:IsShown(),
        "back in the first skin, each surface is as it was: the switch on, only the chosen entry on a card")
    UI.skins.test = nil
end

-- Pages and tabs.
check(navButton("Aliases").bar:IsShown(), "the chosen icon carries the accent stroke")
mock.Click(navButton("Aliases"))
check(#visibleEntries() == 0 and not detail:IsVisible() and window.scroll:IsShown(), "a page without settings shows cards of rows")
mock.Advance(0.3)
check(mock.CountOnUpdateFrames() == 0, "the sliding tab bar comes to rest")
do
    local UI = ns.UI
    local filter = UI.Chip(window, function() end)
    local toggle = UI.Toggle(window)
    filter:Set("Filter", "search", false)
    toggle:Set(false)
    local switch = toggle.surface:Look()
    check(toggle:GetWidth() == 34 and toggle:GetHeight() == 20 and switch.knob:GetWidth() == 13
        and switch.track.parts[1]:GetHeight() == 17 and not switch.glow and switch.edge:GetWidth() == 15
        and switch.edge.mockPoint[2] == switch.knob and #switch.parts == 4,
        "the switch keeps its hit area and a one-unit edge follows the knob without a glow")
    local status = UI.Status(window)
    local function noop() end
    status:Show()
    UI.SetStatus(status, 460, "search", ns.L.ui_state_items, ns.L.ui_state_searching, nil, nil, true)
    for _, code in ipairs(ns:GetLocaleCodes(true)) do
        local strings = ns.locales[code]
        for _, caption in ipairs({ strings.ui_state_post, strings.ui_state_reset, strings.ui_state_clear,
            strings.ui_alias_new, strings.ui_off_enable }) do
            UI.SetStatus(status, 460, "chest", strings.ui_exchange_empty, strings.ui_state_offer, caption, noop)
            check(status.button:GetWidth() < status:GetWidth() - 32 and status.button.action == noop,
                code .. " fits the empty-state action " .. caption)
        end
    end
    local frames = #mock.frames
    for _, accent in ipairs(UI.accents) do
        ns:SetOption("general", "accent", accent)
        UI.SetStatus(status, 460, "search", ns.L.ui_state_items, ns.L.ui_state_searching, nil, nil, true)
        check(status.strip.animation:IsPlaying() and not status.button:IsShown() and not status.button.action
            and not status.statusIcon:IsShown(), accent .. " replaces the action with a loading strip")
        UI.SetStatus(status, 460, "search", ns.L.ui_state_no_hits, ns.L.ui_state_try_search, ns.L.ui_state_clear, noop)
        check(not status.strip.animation:IsPlaying() and status.button:IsVisible() and status.statusIcon:IsShown(),
            accent .. " stops the strip on completion")
        filter:Set("Filter", "search", true)
        toggle:Set(true, true)
        mock.Advance(0.04)
        local track = toggle.surface:Look().track
        check(filter.lit.level > 0 and filter.lit.level < 1 and track.level > 0 and track.level < 1
            and track.parts[1]:GetAlpha() == track.level
            and mock.CountOnUpdateFrames() == 1, accent .. " shares one driver for filters and switches")
        filter:Set("Filter", "search", false)
        toggle:Set(false, true)
        mock.Advance(0.2)
        check(filter.lit.level == 0 and track.level == 0 and mock.CountOnUpdateFrames() == 0
            and #mock.frames == frames, accent .. " reverses and rests without allocating any frames")
    end
    ns:SetOption("general", "accent", UI.accents[1])
    filter:Hide()
    status:Hide()
    toggle:Hide()
end
do
    local UI = ns.UI
    local chat = #mock.chat
    UI.Feedback("success", "ui_feedback_reset")
    local bar = window.feedback
    for _, accent in ipairs(UI.accents) do
        ns:SetOption("general", "accent", accent)
        UI.Feedback("info", "ui_feedback_unchanged")
        check(window.feedback == bar and bar:IsVisible() and bar.text:GetText() == ns.L.ui_feedback_unchanged,
            accent .. " reuses the visible feedback panel")
    end
    ns:SetOption("general", "accent", UI.accents[1])
    local language = ns:GetOption("general", "language")
    for _, code in ipairs({ "deDE", "esES", "frFR", "itIT", "enUS" }) do
        ns:SetOption("general", "language", code)
        check(bar.text:GetText() == ns.L.ui_feedback_unchanged and bar:GetWidth() > bar.text:GetWidth(),
            code .. " refreshes visible feedback when the language changes")
    end
    ns:SetOption("general", "language", language)
    local created, active = #mock.frames, mock.ActiveTimers()
    check(bar.mockPoint[4] == UI.Options.SIDEBAR / 2 and bar.mockPoint[5] == 24 and bar:GetAlpha() == 0,
        "feedback starts transparent above the bottom of the content")
    for _, kind in ipairs({ "success", "info", "warning", "error" }) do
        local previous = bar.timer
        UI.Feedback(kind, "ui_feedback_save_failed")
        check(bar.timer ~= previous and previous.cancelled and mock.ActiveTimers() == active and #mock.frames == created,
            kind .. " replaces the last message without stacking timers or frames")
    end
    mock.Advance(0.25)
    check(bar:GetAlpha() == 1 and mock.CountOnUpdateFrames() == 0 and #mock.chat == chat,
        "feedback holds without frame updates or chat output")
    mock.Advance(5.8)
    check(bar:IsShown() and bar:GetAlpha() < 1 and bar:GetAlpha() > 0, "the error fades after six seconds")
    UI.Feedback("success", "ui_feedback_reset")
    mock.Advance(0.2)
    check(bar:IsShown() and bar:GetAlpha() == 1, "a message can replace an outgoing fade")
    mock.Advance(3.1)
    check(not bar:IsShown() and not bar.timer and mock.CountOnUpdateFrames() == 0, "success fades and rests")
    UI.Feedback("info", "ui_feedback_unchanged")
    local timer = bar.timer
    window:Hide()
    check(not bar:IsShown() and timer.cancelled, "closing the window cancels the message")
    window:Show()
    mock.Advance(0.3)
end
mock.Click(tabButton("Settings"))
check(tabButton("Settings").selected, "the settings tab opens on its own page")
check(entries[2].chosen and detail.title:GetText() == ns.L.f_tooltipAliases, "and the tab its chosen entry")
mock.Click(entries[1])

-- Every page and tab renders, in every language; German last, for what follows.
for _, language in ipairs({ "enUS", "esES", "frFR", "itIT", "deDE" }) do
    ns:SetOption("general", "language", language)
    mock.Advance(0.1)
    for _, page in ipairs({ "area_aliases", "area_chronicle", "cat_general", "cat_about" }) do
        local button = navButton(ns.L[page])
        check(button ~= nil, "navigation entry for " .. page .. " in " .. language)
        if button then
            mock.Click(button)
            check(navButton(ns.L[page]).selected, "page title for " .. page)
            local id = ns.UI.Options.currentPage
            local title = id == "about" and ns.L.ui_about_title or ns.L[page]
            local cell = ({ chronicle = 0, aliases = 4, general = 5, about = 6 })[id]
            check(window.area.artCell == cell and window.area.art:IsShown()
                and window.area.art:GetHeight() == (ns.UI.Options.ART_SIZE),
                "the header engraving fits " .. page .. " in " .. language)
            check(window.area.name:GetText() == title and window.area.desc:GetText() == ns.L["area_" .. id .. "_desc"]
                and window.area.symbol:IsShown() == (id == "about" or id == "general"),
                "localized heading and icon for " .. page .. " in " .. language)
            local tabs = {}
            for _, tab in ipairs(window.tabs.buttons) do
                if tab:IsShown() and window.tabs:IsShown() then
                    tabs[#tabs + 1] = tab
                end
            end
            if page == "cat_general" then
                check(#tabs == 4 and tabs[2].label:GetText() == ns.L.ui_tab_widget and not tabButton(ns.L.cat_general), "four global tabs in " .. language)
            elseif page ~= "cat_about" then
                local gear = tabs[#tabs]
                check(gear.gear:IsShown() and gear.label:GetText() == ns.L.cat_general
                    and gear.mockPoint[1] == "BOTTOMRIGHT", "settings gear on the right in " .. language)
                mock.Click(gear)
                local left = tabs[#tabs-1]
                check(left.mockPoint[4] + left:GetWidth() + gear:GetWidth() + 16
                    + window.resetButton:GetWidth() <= 892,
                    "content tabs fit beside Reset and the gear in " .. language)
            end
            if #tabs == 0 then
                check(#visibleRows() > 0, "page " .. page .. " has rows")
            end
            for _, tab in ipairs(tabs) do
                mock.Click(tab)
                check(#visibleRows() > 0 or (#visibleEntries() > 0 and detail.title:GetText() ~= ""),
                    "tab " .. tab.label:GetText() .. " of " .. page .. " has rows or entries")
            end
        end
    end
end
check(navButton("Über").selected, "language switch applies immediately, without reload")
check(navButton("Über").selected and not tabButton("Über"), "the about page is chosen in the sidebar; with a single tab it shows none")
for _, area in ipairs(ns.areas) do
    for _, category in ipairs(area.categories) do
        local owners = 0
        for _, other in ipairs(ns.areas) do
            for _, c in ipairs(other.categories) do
                owners = owners + (c == category and 1 or 0)
            end
        end
        check(owners == 1, "category " .. category .. " belongs to exactly one area")
    end
end
for _, category in ipairs(ns.categories) do
    local found = false
    for _, area in ipairs(ns.areas) do
        for _, c in ipairs(area.categories) do
            found = found or c == category
        end
    end
    check(found, "category " .. category .. " is shown in an area")
end

-- Search across pages.
do
    local UI, search = ns.UI, window.search
    local function typeQuery(text)
        search.edit.text = text
        search.edit.scripts.OnTextChanged(search.edit, true)
    end
    typeQuery("k")
    typeQuery("kon")
    typeQuery("kontext")
    mock.Advance(0.04)
    check(UI.Options.searchText == "" and search.clear:IsShown(), "fast typing updates controls before building results")
    mock.Advance(0.05)
    check(UI.Options.searchText == "kontext", "only the latest typed query takes effect")
    typeQuery("  nächste  ")
    search.edit.scripts.OnEnterPressed(search.edit)
    check(UI.Options.searchText == "nächste", "Enter applies a trimmed query immediately")
    typeQuery("later")
    search.edit.scripts.OnEscapePressed(search.edit)
    mock.Advance(0.12)
    check(UI.Options.searchText == "" and not search.clear:IsShown(), "Escape cancels rather than reviving a queued query")
    typeQuery("delayed")
    mock.Click(navButton("Über"))
    mock.Advance(0.1)
    check(UI.Options.searchText == "" and search.edit:GetText() == "", "navigation cancels a pending first keystroke")
    local colored = UI.Colored("classMAGE", "Mage")
    check(UI.Highlight(colored, "ma") == colored, "class colour markup stays intact")
    check(UI.Highlight("Öl Öl", "öl") == UI.Colored("accent", "Öl") .. " " .. UI.Colored("accent", "Öl")
        and UI.Highlight("50%+", "%+") == "50" .. UI.Colored("accent", "%+"), "search marks literal and repeated Unicode hits")
end
window.search.edit:SetText("kontextm")
window.search.clear.scripts.OnEnter(window.search.clear)
check(ns.UI.tip.text:GetText() == ns.L.ui_state_clear, "the search clear button names its action")
window.search.clear.scripts.OnLeave(window.search.clear)
check(window.area.artCell == 7 and window.area.art:GetHeight() == 68,
    "search replaces the page engraving with the compact lens")
check(window.area.name:GetText() == "Suche" and window.area.symbol:IsShown() and not window.area.icon:IsShown()
    and #visibleRows() >= 1, "search shows its own heading and finds the context menu feature in German")
check(window.search.clear:IsShown(), "the search field offers a clear button while it has text")
local tabsShown = false
for _, button in ipairs(window.tabs.buttons) do
    tabsShown = tabsShown or button:IsShown()
end
check(not navButton("Über").selected and not tabsShown and window.area.desc:GetText():find("^%d"),
    "search results belong to no page: no entry chosen, no tabs, the head names the hits")
local firstCard
for _, frame in ipairs(mock.frames) do
    if frame.title and frame.note and frame:IsVisible() then
        firstCard = firstCard or frame
    end
end
check(firstCard and firstCard.title:GetText() == "Aliase  ·  Einstellungen", "hits are grouped by where they live: " .. tostring(firstCard and firstCard.title:GetText()))
window.search.edit:SetText("zzzz")
check(#visibleRows() == 0 and window.offNotice:IsVisible() and window.offNotice.button.label:GetText() == ns.L.ui_state_clear,
    "search with no hit offers to clear the query in the current language")
mock.Click(window.offNotice.button)
check(window.search.edit:GetText() == "" and not window.offNotice:IsShown(), "the search action restores the previous page")
window.search.edit:SetText("zzzz")
mock.Click(window.search.clear)
check(window.search.edit:GetText() == "" and navButton("Über").selected, "the clear button empties the field and returns to the page")
check(not window.search.clear:IsShown(), "and disappears again")

-- Reset.
ns:SetOption("general", "language", "enUS")
mock.Advance(0.1)
openSettings("Aliases")
check(tabButton("Settings").selected, "back on Aliases › Settings")
enable("chatAliases", false)
enable("tooltipAliases", false)
enable("liveFeed", false)
mock.Advance(0.1)
mock.Click(window.resetButton)
mock.Advance(0.1)
check(ns:GetOption("tooltipAliases", "enabled") == false, "the first click on reset changes nothing")
check(window.prompt:IsVisible() and window.prompt.titleKey == "ui_reset_confirm", "reset asks before changing settings")
mock.Advance(4.1)
check(window.prompt:IsVisible(), "confirmation waits for a decision")
mock.Click(window.prompt.keep)
mock.Click(tabButton("Aliases"))
mock.Click(tabButton("Settings"))
check(not window.prompt:IsShown(), "cancel closes the dialog")
mock.Click(window.resetButton)
mock.Click(window.prompt.discard)
mock.Advance(4.1)
check(ns.features.chatAliases.enabled and ns.features.tooltipAliases.enabled, "the second click puts the tab back to defaults")
check(window.resetButton.disabled and window.resetButton.label:GetText() == "Reset", "after which reset is greyed out")
check(ns:GetOption("liveFeed", "enabled") == false, "other pages are left alone")
enable("liveFeed")

-- Aliases page: only the list; where aliases show is in Aliases › Settings.
mock.Click(navButton("Aliases"))
check(navButton("Aliases").selected and tabButton("Aliases").selected, "the aliases sidebar entry returns to the list")
check(not window.resetButton:IsShown(), "the list has no reset: aliases are data")
local aliasRows = visibleRows()
check(#aliasRows == 2, "the list tab shows the input row and an empty hint (got " .. #aliasRows .. ")")
local editor = aliasRows[1].editor
mock.Click(aliasRows[2].button)
check(editor.name.edit:HasFocus(), "the empty list leads to the first alias field")
editor.name.edit:ClearFocus()
check(editor ~= nil and editor:IsVisible() and aliasRows[2].item.kind == "info", "the input row comes before the hint")
check(editor.name.placeholder:GetText() == "Character or BattleTag#1234" and editor.save.label:GetText() == "Save", "the input row is labelled")
do
    local search = window.search
    check(search:GetHeight() == 28 and editor.name:GetHeight() == 28 and editor.save:GetHeight() == 28,
        "search, editor and action share a 28 pixel height")
    local reaction = ns.UI.ReactionButton(window, 24, 14)
    reaction:Set("cheer", true)
    reaction.scripts.OnMouseDown(reaction)
    check(reaction.hover.token == "pressed", "reactions darken while pressed")
    reaction.scripts.OnMouseUp(reaction)
    check(reaction.hover.token == "hover" and reaction.hover.level == 0 and reaction.lit,
        "release outside a reaction clears the press and keeps the reaction")
    reaction:Hide()
    local action = ns.UI.Button(window, function() end)
    local border = action.ground:Look().border
    action.ground:Set("chosen")
    action.scripts.OnEnter(action)
    check(border.token == "buttonHover", "a selected action has an accent edge on hover")
    action.scripts.OnMouseDown(action)
    action:SetDisabled(true)
    check(border.token == "accentLine", "disabling a pressed button restores its selection")
    action.scripts.OnEnter(action)
    check(border.token == "accentLine" and action:GetAlpha() == ns.UI.disabledAlpha, "disabled buttons ignore hover and stay legible")
    action:SetDisabled(false)
    action:SetTone("danger")
    action.scripts.OnEnter(action)
    check(border.token == "danger", "danger actions keep their own edge on hover")
    action.scripts.OnLeave(action)
    check(border.token == "accentLine", "a destructive action restores its selection on leave")
    action:SetTone("danger", true)
    check(border.token == "danger", "confirmation stays red when the pointer leaves")
    action:Hide()
    check(search.ground:Look().fill.token == "input" and editor.name.ground:Look().fill.token == "input"
        and editor.alias.ground:Look().border.token == "inputBorder"
        and editor.name:GetWidth() + editor.alias:GetWidth() + editor.save:GetWidth() + 2 * ns.UI.space.action == aliasRows[1]:GetWidth()
        and aliasRows[1]:GetHeight() == editor:GetHeight() + 16
        and ns.UI.Options.cards[1].formDivider:IsVisible() and ns.UI.Options.cards[1].shape.state == "none",
        "the alias form spans the window ground with room above the bottom rule")
    search.edit.scripts.OnEnter(search.edit)
    check(search.ground:Look().border.token == "inputHover" and search.ground:Look().tint.token == "hover",
        "hover lights both the field and the edge")
    search.edit:SetFocus()
    search.edit.scripts.OnLeave(search.edit)
    check(search.ground:Look().border.token == "accent" and search.ground:Look().tint.token == "accent",
        "the focused field keeps its tint after the mouse leaves")
    search.edit:ClearFocus()
    check(search.ground:Look().border.token == "inputBorder" and search.ground:Look().tint.token == "clear",
        "losing focus restores the window field")
end
check(navButton("Aliases").count:GetText() ~= "" and not navButton("Aliases").pill:IsShown(), "the sidebar card shows its count, not OFF")
-- The master switches, each first on its main feature's tab in the settings.
do
mock.Click(navButton("Settings"))
mock.Click(tabButton("General"))
local function itemOf(entry)
    return entry.entry.item
end
local generalItems = visibleEntries()
local switchOnGeneral = false
for _, entry in ipairs(generalItems) do
    switchOnGeneral = switchOnGeneral or itemOf(entry).section == "categories"
end
check(#generalItems == 3 and not switchOnGeneral, "settings › general keeps the addon's own settings, no master switches")
-- Each main feature's tab starts with its switch (checked for Chronicle › Settings and
-- Campfire with their own tests: the latter would ask for the friends list here).
openSettings("Aliases")
local switch = visibleEntries()[1]
mock.Click(switch.switch)
mock.Advance(0.1)
check(not ns:IsCategoryEnabled("aliases") and navButton("Aliases").pill:IsShown() and navButton("Aliases").pill.text:GetText() == "OFF" and navButton("Aliases").count:GetText() == ""
    and navButton("Aliases").label:GetAlpha() < 1,
    "switching one off greys it in the head")
check(not window.resetButton.disabled, "and makes its tab resettable")
mock.Click(navButton("Aliases"))
check(window.offNotice:IsShown() and #visibleRows() == 0 and #visibleEntries() == 0 and window.offNotice.text:GetText():find("Aliases", 1, true),
    "its page shows only the notice")
check(window.offNotice.label:GetText() == "Aliases are switched off."
    and window.offNotice.desc:GetText() == ns.L.ui_off_aliases_desc and window.offNotice.mockPoint[3] < -80,
    "the disabled heading includes the state, explains the feature and sits lower")
window.search.edit:SetText("chat")
do
    local cards = ns.UI.Options.cards
    check(not cards[1].searchDivider and cards[2].searchDivider:IsVisible()
        and cards[2].searchDivider:GetAlpha() == 0.15, "search separates adjacent groups with a subtle accent rule")
end
window.search.edit:SetText("context m")
check(not ns.UI.Options.cards[2].searchDivider:IsVisible(), "a single group has no trailing divider")
check(#visibleRows() == 1 and visibleRows()[1].disabled, "search still finds a switched-off feature in the settings, greyed out")
window.search.edit:SetText("aliases")
check(visibleRows()[1] and visibleRows()[1].item.section == "categories", "and its master switch")
window.search.edit:SetText("")
mock.Click(window.offNotice.button)
check(navButton(ns.L.area_aliases).selected and tabButton(ns.L.cat_general).selected and not window.offNotice:IsShown(),
    "the notice's button opens settings › aliases, where its master switch is")
mock.Click(window.resetButton)
mock.Click(window.prompt.discard)
mock.Advance(0.1)
check(ns:IsCategoryEnabled("aliases") and ns:GetOption("general", "language") == "enUS",
    "reset there switches the main feature back on; the language, on a tab of its own, stays")
check(window.feedback.key == "ui_feedback_reset", "only a confirmed reset reports success")
end
mock.Click(navButton("Aliases"))
mock.Click(editor.save)
check(ns.AliasService.Count() == 0 and mock.focus == editor.name.edit, "saving without a name asks for the name")
check(editor.name.ground:Look().border.token == "danger" and editor.name.errorText:IsShown()
    and editor.errorHeight > 0 and ns.UI.Options.cards[1]:GetHeight() == editor:GetHeight() + editor.errorHeight + 16,
    "validation pushes the alias divider below the error even while focused")
editor.name.edit:SetText("Jaina Proudmoore")
editor.name.edit.scripts.OnEnterPressed(editor.name.edit)
check(mock.focus == editor.alias.edit, "Enter in the name field moves on to the alias")
editor.alias.edit.scripts.OnEnterPressed(editor.alias.edit)
check(ns.AliasService.Count() == 0, "saving without an alias does nothing")
editor.alias.edit:SetText("Anna")
editor.alias.edit.scripts.OnEnterPressed(editor.alias.edit)
mock.Advance(0.1)
check(ns.AliasService.Get("Jaina Proudmoore") == "Anna", "Enter in the alias field saves")
check(editor.errorHeight == 0 and not editor.alias.errorText:IsShown() and not editor.name.errorText:IsShown(),
    "correcting the inputs removes both errors and their space")
check(editor.name.edit:GetText() == "" and editor.alias.edit:GetText() == "", "and empties the input row")
aliasRows = visibleRows()
check(#aliasRows == 2 and aliasRows[2].item.kind == "alias" and aliasRows[2].label:GetText() == "Anna" and aliasRows[2].desc:GetText() == "Jaina Proudmoore",
    "the alias appears in the list with the character below it")
check(aliasRows[2].initial:GetText() == "A" and aliasRows[2].avatar:IsShown(), "with its initial as an avatar")
ns.AliasService.Set("Thrall", "Boss")
mock.Advance(0.1)
check(#visibleRows() == 3, "an alias set elsewhere shows up while the window is open")
do
    local remove = aliasRows[2].remove
    local edge = remove.ground:Look().border
    check(edge.token == "buttonBorder", "alias removal has a neutral resting edge")
    remove.scripts.OnEnter(remove)
    check(edge.token == "danger", "alias removal turns red on hover")
    remove.scripts.OnLeave(remove)
    check(edge.token == "buttonBorder", "alias removal returns to neutral on leave")
end
mock.Click(aliasRows[2])
check(editor.name.edit:GetText() == "Jaina Proudmoore" and editor.alias.edit:GetText() == "Anna" and mock.focus == editor.alias.edit,
    "clicking an alias loads it into the input row")
check(window.feedback.key == "ui_feedback_alias_saved", "the first save shows the alias confirmation")
do
    check(editor.alias.edit.highlighted and not editor:Changed(), "editing selects the saved alias without dirtying it")
    editor.alias.edit.scripts.OnTabPressed(editor.alias.edit)
    check(mock.focus == editor.name.edit, "Tab wraps to the name")
    mock.state.shift = true
    editor.name.edit.scripts.OnTabPressed(editor.name.edit)
    mock.state.shift = nil
    check(mock.focus == editor.alias.edit, "Shift-Tab goes back to the alias")
    editor.alias.edit:SetText("Draft")
    mock.Click(tabButton("Settings"))
    mock.Click(navButton("Chronicle"))
    window.search.edit:SetText("Jaina")
    check(ns.UI.Options.cards[1].title:GetText() == "Aliases", "matching page and tab labels appear once")
    mock.Click(window.search.clear)
    mock.Click(navButton("Aliases"))
    check(editor.alias.edit:GetText() == "Draft" and editor:Changed(), "alias draft survives settings, navigation and search")
    ns:EditAlias("Thrall")
    local prompt = window.prompt
    check(prompt:IsVisible() and prompt.areas:GetText() == "Aliases" and editor.alias.edit:GetText() == "Draft",
        "opening a different alias protects the first draft")
    prompt.scripts.OnKeyDown(prompt, "ESCAPE")
    check(not prompt:IsShown() and editor:Changed(), "Escape dismisses the draft prompt safely")
    mock.Click(window.close)
    check(prompt:IsVisible() and prompt.closing and not editor.alias.edit:HasFocus(), "closing asks before dropping edits")
    local oldLanguage, oldAccent = ns:GetOption("general", "language"), ns:GetOption("general", "accent")
    for i, language in ipairs(ns:GetLocaleCodes()) do
        ns:SetOption("general", "language", language)
        ns:SetOption("general", "accent", ns.UI.accents[i])
        mock.Advance(0.1)
        check(prompt:IsVisible() and prompt.areas:GetText() == ns.L.area_aliases
            and prompt.keep.label:GetText() == ns.L.ui_draft_keep and prompt.discard.label:GetText() == ns.L.ui_draft_close
            and prompt.keep:GetParent():GetWidth() <= window:GetWidth()
            and prompt.keep:GetParent():GetHeight() <= window:GetHeight()
            and prompt.keep:GetWidth() + prompt.discard:GetWidth() + 10 <= prompt.keep:GetParent():GetWidth() - 44,
            language .. " redraws the open draft prompt with enough room for both actions")
    end
    ns:SetOption("general", "language", oldLanguage)
    ns:SetOption("general", "accent", oldAccent)
    mock.Advance(0.1)
    prompt.scripts.OnKeyDown(prompt, "ENTER")
    check(prompt:IsVisible() and editor:Changed(), "Enter cannot confirm discard")
    mock.Click(prompt.keep)
    check(window:IsVisible() and editor.alias.edit:GetText() == "Draft", "keep editing retains the original input")
    mock.Click(editor.cancel)
    check(not editor:Changed() and editor.alias.edit:GetText() == "" and ns.AliasService.Get("Jaina Proudmoore") == "Anna",
        "cancelling an alias leaves the saved value intact")
    ns:EditAlias("Jaina Proudmoore")
end
editor.alias.edit:SetText("|||")
mock.Click(editor.save)
check(editor.alias.problem and editor.alias.edit:GetText() == "|||" and ns.AliasService.Get("Jaina Proudmoore") == "Anna",
    "an alias that cleans to nothing cannot delete the old alias")
editor.alias.edit:SetText("Anna")
mock.Click(editor.save)
check(window.feedback.key == "ui_feedback_unchanged" and editor.alias.edit:GetText() == "Anna",
    "an unchanged alias stays available for editing")
editor.alias.edit:SetText("Annie")
mock.Click(editor.save)
check(window.feedback.key == "ui_feedback_alias_changed", "edits have a distinct confirmation")
mock.Advance(0.1)
check(ns.AliasService.Get("Jaina Proudmoore") == "Annie" and ns.AliasService.Count() == 2, "saving then changes that alias")
window.search.edit:SetText("annie")
do
    local saved = ns:GetOption("general", "accent")
    window.search.edit:SetText("nNi")
    for _, accent in ipairs(ns.UI.accents) do
        ns:SetOption("general", "accent", accent)
        mock.Advance(0.1)
        check(visibleRows()[1].label:GetText() == "A" .. ns.UI.Colored("accent", "nni") .. "e",
            accent .. " repaints a partial alias hit without changing the spelling")
    end
    ns:SetOption("general", "accent", saved)
    window.search.edit:SetText("annie")
end
check(#visibleRows() == 1 and visibleRows()[1].item.kind == "alias", "search finds an alias")
window.search.edit:SetText("proudm")
check(#visibleRows() == 1, "and a character name")
mock.Click(navButton("Chronicle"))
window.search.edit:SetText("proudm")
mock.Click(visibleRows()[1])
check(window.search.edit:GetText() == "" and navButton("Aliases").selected and tabButton("Aliases").selected and editor.alias.edit:GetText() == "Annie",
    "clicking the hit opens it on the aliases page")
local annieRow
for _, row in ipairs(visibleRows()) do
    if row.item.kind == "alias" and row.label:GetText() == "Annie" then
        annieRow = row
    end
end
mock.Click(annieRow.remove)
check(window.feedback.key == "ui_feedback_alias_removed", "removing an alias reports the change")
mock.Advance(0.1)
check(ns.AliasService.Get("Jaina Proudmoore") == nil and #visibleRows() == 2, "the remove button deletes the alias")
check(window.feedback.text:GetText():find("Annie", 1, true), "undo names the removed alias")
mock.Click(window.feedback.button)
mock.Advance(0.1)
check(ns.AliasService.GetOwn("Jaina Proudmoore") == "Annie" and not window.feedback.button:IsShown(), "undo restores the alias once")
for _, row in ipairs(visibleRows()) do
    if row.item.kind == "alias" and row.item.entry.alias == "Annie" then mock.Click(row.remove) end
end
mock.Advance(9)
check(window.feedback:IsVisible() and window.feedback.undo, "undo outlasts ordinary feedback")
mock.Advance(1.5)
check(not window.feedback:IsShown() and not window.feedback.undo and not ns.AliasService.GetOwn("Jaina Proudmoore"),
    "expiry releases the undo callback and leaves the alias removed")
editor:Load("", "")
-- A BattleTag in the name field makes it an alias for the whole account.
mock.state.bnFriends = { { battleTag = "Anna#1234", games = {} } }
editor.name.edit:SetText("Anna#1234")
editor.alias.edit:SetText("Anna")
mock.Click(editor.save)
mock.Advance(0.1)
local accountRow = visibleRows()[2]
check(ns.AliasService.AccountCount() == 1 and accountRow.label:GetText() == "Anna"
    and accountRow.desc:GetText() == "Battle.net  ·  Anna#1234  ·  no character seen yet",
    "a BattleTag in the name field sets an alias for the account: " .. tostring(accountRow.desc:GetText()))
mock.state.bnFriends[1].games[1] = { characterName = "Jaina Proudmoore" }
mock.Fire("BN_FRIEND_INFO_CHANGED", 1)
mock.Advance(0.1)
accountRow = visibleRows()[2]
check(accountRow.desc:GetText() == "Battle.net  ·  Anna#1234  ·  Jaina Proudmoore", "the open list shows a character as soon as it is seen")
window.search.edit:SetText("proudm")
check(#visibleRows() == 1 and visibleRows()[1].item.entry.account, "search finds the account by one of its characters")
window.search.edit:SetText("")
mock.Click(visibleRows()[2])
check(editor.name.edit:GetText() == "Anna#1234" and editor.alias.edit:GetText() == "Anna", "clicking the account loads its BattleTag into the input row")
mock.Click(visibleRows()[2].remove)
mock.Advance(0.1)
check(ns.AliasService.Count() == 1 and FamulusDB.accountAliases == nil and ns:CountRegisteredEvents() == journeyEvents, "the remove button deletes the account's alias")
mock.state.bnFriends = nil
mock.Click(window.feedback.button)
check(ns.AliasService.Get("Jaina Proudmoore") == "Anna", "undo restores offline account links")
ns.AliasService.Set("Anna#1234", nil)
editor:Load("", "")
-- From the context menu: the window opens on the list with the name filled in.
mock.Click(navButton("Chronicle"))
SlashCmdList.FAMULUS("")
check(not window:IsShown(), "window closed for the menu test")
mock.OpenMenu("MENU_UNIT_PLAYER", { name = "Varian", surname = "Wrynn" })[2].click()
mock.Advance(0.3)
check(window:IsShown() and navButton("Aliases").selected and editor:IsVisible(), "\"Set alias\" in a context menu opens the alias list")
check(editor.name.edit:GetText() == "Varian Wrynn" and editor.alias.edit:GetText() == "" and mock.focus == editor.alias.edit,
    "with the character filled in and the cursor in the alias field")
mock.OpenMenu("MENU_UNIT_PLAYER", { name = "Thrall" })[2].click()
check(editor.name.edit:GetText() == "Thrall" and editor.alias.edit:GetText() == "Boss", "\"Edit alias\" brings the current alias along")
editor:Load("", "")
editor:ClearFocus()
ns.AliasService.Set("Thrall", nil)
mock.Advance(0.1)
check(FamulusDB.aliases == nil, "the tests leave no alias behind")

-- Settings: general tab.
mock.Click(navButton("Settings"))
mock.Click(tabButton("General"))
check(tabButton("General").selected and tabButton("Widget") and tabButton("Appearance") and tabButton("Language & time"),
    "the settings page has General, Widget, Appearance and Language & time tabs")
check(tabButton("General").label:IsShown() and window.resetButton.mockPoint[2] == window.tabs,
    "the settings page's own tabs keep their names, and reset stands at the right end")
local generalRows = visibleEntries()
check(#generalRows == 3, "chat feedback, minimap button and character profile (got " .. #generalRows .. ")")
local generalIcons = {}
for index, entry in ipairs(generalRows) do
    generalIcons[index] = entry.entry.item.icon
end
check(table.concat(generalIcons, " ") == "chat compass person",
    "the addon's own settings have icons as well: " .. table.concat(generalIcons, " "))

-- Character profile.
enable("tooltipAliases", false)
mock.Click(generalRows[3].switch)
mock.Advance(0.1)
check(ns:UsesCharacterProfile() and not ns.features.tooltipAliases.enabled, "character profile starts as a copy")
enable("tooltipAliases")
mock.Click(generalRows[3].switch)
mock.Advance(0.1)
check(not ns:UsesCharacterProfile() and not ns.features.tooltipAliases.enabled, "switching back restores the account settings")
enable("tooltipAliases")

-- Settings: language & time tab.
ns:SetOption("general", "language", "auto")
mock.Advance(0.1)
mock.Click(tabButton("Language & time"))
local languageRows = visibleEntries()
check(languageRows[1].sub:GetText() == ns.L.g_language_short
    and languageRows[2].sub:GetText() == ns.L.g_timeFormat_short
    and languageRows[3].sub:GetText() == ns.L.g_dateFormat_short,
    "language and time entries resolve their own summaries")
local languageIcons = {}
for index, entry in ipairs(languageRows) do
    languageIcons[index] = entry.entry.item.icon
end
check(#languageRows == 3 and table.concat(languageIcons, " ") == "globe clock calendar",
    "language, time format and date format, with their icons: " .. table.concat(languageIcons, " "))
check(languageRows[1].value:IsShown() and languageRows[1].value:GetText() == ns.L.lang_auto and not languageRows[1].toggle:IsShown()
    and languageRows[1].tile.token == "control", "a choice shows its value in the entry instead of a switch; only a running switch lights its tile")
mock.Click(languageRows[1]) -- language
check(detail.title:GetText() == "Language" and detail.dropdown:IsShown() and not detail.toggle:IsShown()
    and detail.pills[1].text:GetText() == "Default: " .. ns.L.lang_auto and not detail.pills[2]:IsShown(),
    "chosen, the detail offers the dropdown and names the default")
mock.Click(detail.dropdown.open)
mock.Advance(0.05)
check(detail.dropdown:GetHeight() == 28 and detail.dropdown.ground.state == "focus",
    "the open dropdown keeps the field focused")
local picked = false
for _, frame in ipairs(mock.frames) do
    if frame.value == "enUS" and frame.check and frame:IsVisible() then
        local popup = ns.UI.menu
        check(popup.rows[1].icon:IsShown() and popup.rows[2].divider:IsShown(),
            "automatic language choice is separate from the named languages")
        check(popup:GetAlpha() > 0 and popup:GetAlpha() < 1, "the menu fades in")
        local current = popup.rows[1]
        check(current.check:IsShown() and current.selected.level == 1 and frame.selected.level == 0,
            "only the current choice has a check and a tinted row")
        mock.Click(frame)
        check(detail.dropdown.ground.state ~= "focus" and popup:GetAlpha() == 1 and not popup:IsShown(),
            "choosing a value during the fade releases the field and resets the shared menu")
        picked = true
        break
    end
end
check(picked and ns:GetOption("general", "language") == "enUS", "dropdown changes the language")
mock.Advance(0.1)
check(not window.resetButton.disabled, "a changed setting makes the tab resettable")
ns:SetOption("general", "language", "auto")

-- Floating controls use the scaled owner's space and reuse rows across schemes.
do
    local UI, menu = ns.UI, ns.UI.menu
    local owner = UI.Dropdown(window)
    local y = 25
    function owner:GetCenter() return 500, y end
    function owner:GetEffectiveScale() return 0.8 end
    local values = {}
    for i = 1, 60 do
        values[i] = { value = i, text = i == 60 and string.rep("Long ", 24) or tostring(i) }
    end
    local picked, accent = false, ns:GetOption("general", "accent")
    local function choose() picked = true end
    local frames
    for _, scheme in ipairs(UI.accents) do
        ns:SetOption("general", "accent", scheme)
        UI.OpenMenu(owner, values, 60, choose)
        check(menu.mockPoint[1] == "BOTTOMRIGHT" and menu.scale == 0.8 and menu:GetWidth() == 420
            and menu.scroll.track:IsShown() and menu.scroll:GetVerticalScroll() > 0
            and menu.rows[60].check:IsShown(), scheme .. " opens upward with the current long choice in view")
        local row = menu.rows[60]
        row.text.mockTruncated = true
        row.scripts.OnEnter(row)
        mock.Advance(0.20)
        check(UI.tip:IsVisible() and UI.tip.text:GetText() == values[60].text and UI.tip.text:GetWidth() <= 294,
            scheme .. " wraps the entire clipped label")
        row.text.mockTruncated = nil
        menu.scripts.OnKeyDown(menu, "W")
        check(menu.mockPropagate and menu:IsShown(), "other keys reach the game")
        menu.scripts.OnKeyDown(menu, "ESCAPE")
        check(not menu:IsShown() and not menu.catcher:IsShown() and not menu.scripts.OnKeyDown
            and not menu.mockPropagate and not picked and not UI.tip:IsShown() and window:IsShown(),
            scheme .. " Escape dismisses just the popup")
        frames = frames or #mock.frames
        check(frames == #mock.frames, "reopening the menu reuses its rows and tooltip")
    end
    ns:SetOption("general", "accent", accent)
    y = 1340
    mock.state.inCombat = true
    UI.OpenMenu(owner, { values[1] }, 1, choose)
    check(menu.mockPoint[1] == "TOPRIGHT" and not menu.scroll.track:IsShown()
        and not menu.scripts.OnKeyDown and not menu.rows[2]:IsShown(), "combat menu leaves the keyboard alone")
    menu.scroll:SetContentHeight(menu.scroll:GetHeight() + 0.001)
    check(not menu.scroll.track:IsShown(), "a rounded single-row menu stays free of a scrollbar")
    mock.Click(menu.catcher, "RightButton")
    mock.state.inCombat = false
    check(not picked and not menu:IsShown(), "outside click dismisses without selecting")
    mock.Advance(0.3)
    local active = mock.ActiveTimers()
    owner.tip = "Example"
    UI.ShowTip(owner, "Short visit")
    mock.Advance(0.08)
    check(not UI.tip:IsShown(), "passing over a control does not flash its explanation")
    UI.HideTip(owner)
    check(mock.ActiveTimers() == active, "leaving cancels the explanation timer")
    UI.ShowTip(owner, "Longer visit")
    mock.Advance(0.2)
    check(UI.tip:IsVisible() and UI.tip.mockPoint[1] == "TOP" and UI.tip.scale == 0.8
        and UI.tip.note:GetText() == "Longer visit", "near the top, the explanation opens below its owner")
    UI.HideTip(owner)
    owner:Hide()
end

-- Time and date format: the clock and the order of a date, each shown by an example.
do
    local function at(hour, minute)
        return ns.FormatTime(time({ year = 2026, month = 11, day = 19, hour = hour, min = minute }))
    end
    local function pickValue(value)
        mock.Click(detail.dropdown.open)
        mock.Advance(0.05)
        for _, frame in ipairs(mock.frames) do
            if frame.value == value and frame.check and frame:IsVisible() then
                mock.Click(frame)
                mock.Advance(0.1)
                return true
            end
        end
        return false
    end
    check(languageRows[2].value:GetText() == "21:40" and languageRows[3].value:GetText() == ns.L.g_dateFormat_auto,
        "the time format shows its example, the date format follows the language")
    check(at(21, 40) == "21:40" and at(0, 5) == "00:05" and ns.FormatDate("2026", "11", "19") == "2026-11-19",
        "by default the 24-hour clock and the language's order")
    mock.Click(languageRows[2])
    check(detail.title:GetText() == "Time format" and detail.dropdown:IsShown() and detail.pills[1].text:GetText() == "Default: 21:40",
        "chosen, the time format offers its clocks and names the default by its example")
    check(pickValue("12h") and ns:GetOption("general", "timeFormat") == "12h", "the dropdown switches to the 12-hour clock")
    check(at(21, 40) == "9:40 PM" and at(9, 7) == "9:07 AM" and at(0, 5) == "12:05 AM" and at(12, 0) == "12:00 PM"
        and at(23, 59) == "11:59 PM", "on the 12-hour clock, with AM and PM; midnight is 12 AM, noon 12 PM")
    check(visibleEntries()[2].value:GetText() == "9:40 PM" and not window.resetButton.disabled, "the entry shows the new example")
    mock.Click(visibleEntries()[3])
    check(detail.title:GetText() == "Date format" and detail.pills[1].text:GetText() == "Default: " .. ns.L.g_dateFormat_auto,
        "the date format names its default")
    do -- what changes while the player chooses does not close the menu
        local function menuOpen()
            for _, frame in ipairs(mock.frames) do
                if frame.value == "{m}/{d}/{y}" and frame.check and frame:IsVisible() then
                    return true
                end
            end
            return false
        end
        mock.Click(detail.dropdown.open)
        mock.Advance(0.05)
        local opened = menuOpen()
        ns:Fire("CHRONICLE_CHANGED")
        ns:Fire("FELLOWS_CHANGED")
        mock.Advance(0.1)
        check(opened and menuOpen(), "news that comes in leaves an open dropdown of the settings open")
        ns:Fire("LOCALE_CHANGED")
        mock.Advance(0.1)
        check(menuOpen(), "and so does the same settings tab drawn again")
        mock.Click(detail.dropdown.open)
        mock.Advance(0.05)
        check(not menuOpen(), "(a second click closes it)")
    end
    ns:SetOption("general", "language", "deDE")
    check(ns.FormatDate("2026", "11", "19") == "19.11.2026" and at(21, 40) == "9:40 PM",
        "as the language, the date follows it; the clock stays as chosen")
    ns:SetOption("general", "language", "auto")
    mock.Advance(0.1) -- the window speaks anew before the dropdown opens
    check(pickValue("{m}/{d}/{y}") and ns.FormatDate("2026", "11", "19") == "11/19/2026", "a chosen order of the date")
    ns:SetOption("general", "language", "deDE")
    check(ns.FormatDate("2026", "11", "19") == "11/19/2026", "holds in every language")
    ns:SetOption("general", "language", "auto")
    ns:SetOption("general", "dateFormat", "%d nonsense")
    check(ns.FormatDate("2026", "11", "19") == "2026-11-19", "an order the addon does not know falls back to the language's")
    local orders = {}
    for _, pattern in ipairs(ns.DATE_FORMATS) do
        orders[#orders + 1] = ns.FormatDate("2026", "11", "19", pattern)
    end
    check(table.concat(orders, " ") == "2026-11-19 19.11.2026 11/19/2026 19/11/2026", "four orders to choose from: " .. table.concat(orders, " "))
    mock.Click(window.resetButton)
    mock.Click(window.prompt.discard)
    mock.Advance(4.1)
    check(ns:GetOption("general", "timeFormat") == "24h" and ns:GetOption("general", "dateFormat") == "auto", "reset brings back 24 hours and the language's order")
    mock.Click(visibleEntries()[1])
end

-- Settings: appearance tab.
mock.Click(tabButton("Appearance"))
local looks = visibleEntries()
check(#looks == 5 and looks[1].value:IsShown() and looks[2].dot:IsShown() and looks[4].toggle:IsShown() and looks[5].value:IsShown(),
    "look, colour scheme, font, sparks and window size")
do
    local entry = looks[1]
    check(entry.sub:GetText() == ns.L.g_skin_short and detail.desc:GetText() == ns.L.g_skin_desc
        and looks[2].sub:GetText() == ns.L.g_accent_short and looks[5].sub:GetText() == ns.L.g_windowScale_short,
        "appearance entries use short summaries without changing the full description")
    local original = entry.entry.item.summaryKey
    entry.entry.item.summaryKey = "g_skin"
    ns.UI.Options.RefreshSplit(false)
    local top = looks[2].mockPoint[5]
    entry.entry.item.summaryKey = "g_skin_desc"
    ns.UI.Options.RefreshSplit(false)
    check(entry.sub:GetStringHeight() == 28 and entry:GetHeight() > 56 and looks[2].mockPoint[5] < top
        and entry.switch:GetHeight() == entry:GetHeight(), "a two-line summary moves the next entry and grows the hit area")
    entry.entry.item.summaryKey = original
    ns.UI.Options.RefreshSplit(false)
end
mock.Click(looks[2])
check(looks[2].chosen and detail.swatches:IsShown() and not detail.pills[1]:IsShown(), "the colour scheme shows its swatches in the detail")
check(window.themeButton == nil and ns.UI.colors.card[1] < 0.3, "the window is dark and has no light version")

do
    mock.Click(looks[3])
    check(looks[3].label:GetText() == ns.L.g_font and detail.dropdown.text:GetText() == "Open Sans"
        and ns.UI.fonts.regular:find("OpenSans-Regular.ttf", 1, true), "Open Sans is the default family")
    mock.Click(detail.dropdown.open)
    mock.Click(ns.UI.menu.rows[2])
    mock.Advance(0.1)
    check(ns:GetOption("general", "font") == "inter" and looks[3].value:GetText() == "Inter"
        and looks[1].label.font:find("Inter-Medium.ttf", 1, true)
        and window.search.edit.font:find("Inter-", 1, true), "the font menu updates labels and inputs in place")
    mock.Click(detail.dropdown.open)
    mock.Click(ns.UI.menu.rows[1])
    mock.Advance(0.1)
    check(not (FamulusDB.profile.general or {}).font and looks[1].label.font:find("OpenSans-Medium.ttf", 1, true),
        "returning to Open Sans clears the profile override")
    mock.Click(looks[2])
end

-- Fonts load lazily: a string waits on the game's font, then switches and is redrawn.
local defaultFont = ns.UI.fonts.regular
mock.unloadedFonts[defaultFont] = true
ns.UI.fontLoaded[defaultFont] = nil -- as on a fresh login
local timersBeforeFont = mock.ActiveTimers()
local lazy = ns.UI.Text(window, 13)
check(lazy.font == STANDARD_TEXT_FONT and mock.ActiveTimers() == timersBeforeFont + 1, "a font not loaded yet shows the game's font and asks again")
check(ns.UI.fontLoaded[defaultFont] == false, "the self-test learns that the window waits for the font")
mock.unloadedFonts[defaultFont] = nil
local setsBefore = lazy.fontSets
mock.Advance(0.6)
check(lazy.font == defaultFont and lazy.fontSize == 13 and lazy.fontSets == setsBefore + 3, "once loaded, the string switches and is redrawn")
mock.Advance(1)
check(ns.UI.fontLoaded[defaultFont] == true and lazy.fontSets == setsBefore + 3, "and the retries stop")
local lilac
for _, dot in ipairs(detail.swatches.dots) do
    if dot.value == "lilac" then
        lilac = dot
    end
end
local lemon, lemonWindow = ns.UI.colors.accent[3], ns.UI.colors.window[2]
mock.Click(lilac)
mock.Advance(0.1)
check(ns:GetOption("general", "accent") == "lilac" and ns.UI.colors.accent[3] ~= lemon, "a swatch picks the colour scheme")
check(ns.UI.colors.window[2] ~= lemonWindow, "a scheme tints the grounds as well, not just the accent")
-- Every scheme is complete.
local function channelsValid(color)
    for i = 1, 4 do
        if type(color[i]) ~= "number" or color[i] < 0 or color[i] > 1 then
            return false
        end
    end
    return true
end
local schemesComplete = true
do
    local function linear(c)
        return c <= 0.04045 and c / 12.92 or ((c + 0.055) / 1.055) ^ 2.4
    end
    local function luminance(rgb)
        return 0.2126 * linear(rgb[1]) + 0.7152 * linear(rgb[2]) + 0.0722 * linear(rgb[3])
    end
    for _, accent in ipairs(ns.UI.accents) do
        ns:SetOption("general", "accent", accent)
        local colors = ns.UI.colors
        for _, token in ipairs({ "window", "sidebar", "card", "text", "textMuted", "accent", "accent2", "onAccent", "accentGlow", "accentEdge", "sunken", "sheen" }) do
            schemesComplete = schemesComplete and colors[token] ~= nil and channelsValid(colors[token])
        end
        -- Composite translucent layers in drawing order before converting to linear light.
        local function over(fg, bg, opacity)
            local a = (fg[4] or 1) * (opacity or 1)
            local result = {}
            for i = 1, 3 do result[i] = fg[i] * a + bg[i] * (1 - a) end
            return result
        end
        local function contrast(token, bg, state, minimum, opacity)
            local a, b = luminance(over(colors[token], bg, opacity)), luminance(bg)
            local ratio = (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05)
            check(ratio >= minimum, ("%s %s on %s: %.2f (target %.1f)"):format(accent, token, state, ratio, minimum))
        end
        local selected = over(colors.rowSelected, colors.card)
        local chip = over(colors.accentSoft, colors.control)
        for state, bg in pairs({ window = colors.window, sidebar = colors.sidebar, card = colors.card,
            control = colors.control, selected = selected, hover = over(colors.hover, colors.control) }) do
            for _, token in ipairs({ "text", "textDim", "textMuted", "accent", "success", "warning", "danger" }) do
                contrast(token, bg, state, 4.5)
            end
            contrast("title", bg, state, 3)
        end
        for _, name in ipairs({ "input", "inputCard" }) do contrast("inputHint", colors[name], name, 4.5) end
        contrast("accent", over(colors.accentSoft, over(colors.cardHover, colors.board)), "matched stock", 4.5)
        check(colors.panoramaBottom[4] == 0.89, "roles share the dark title band across palettes")
        contrast("textMuted", colors.board, "out of reach", 4.5, ns.UI.disabledAlpha)
        contrast("listHeading", colors.window, "list header", 4.5)
        contrast("text", over(colors.hover, chip), "hovered chip", 4.5)
        contrast("accent", over(colors.hover, chip), "chip icon", 3)
        contrast("secondaryInk", over(colors.hover, colors.control), "secondary action", 4.5)
        for _, token in ipairs({ "textDim", "textMuted", "secondaryInk" }) do
            contrast(token, colors.control, "disabled control", 3, ns.UI.disabledAlpha)
        end
        for _, face in ipairs({ "primaryFace", "primaryEnd" }) do
            local disabled = over(colors[face], colors.card, ns.UI.disabledAlpha)
            contrast("primaryInk", disabled, "disabled " .. face, 3, ns.UI.disabledAlpha)
        end
        local card = luminance(colors.card)
        local ink = luminance(colors.primaryInk)
        check((math.min(luminance(colors.primaryFace), luminance(colors.primaryEnd)) + 0.05) / (ink + 0.05) >= 4.5
            and luminance(colors.primaryEnd) < luminance(colors.accent2),
            accent .. " softens the primary gradient with readable labels at both ends")
        check(luminance(colors.secondaryInk) > luminance(colors.text)
            and luminance(colors.secondaryEdge) > luminance(colors.buttonBorder)
            and colors.knobEdge[4] == 0.55 and luminance(colors.knobEdge) < luminance(colors.track) and colors.settingSelected[4] < colors.rowSelected[4],
            accent .. " lifts secondary controls and quiets switches and settings")
        check(colors.cardHover[1] == colors.accent[1] and colors.cardHover[2] == colors.accent[2]
            and colors.cardHover[3] == colors.accent[3] and colors.cardHover[4] < colors.rowSelected[4],
            accent .. " keeps actionable cards quieter on hover than a selection")
        check(luminance(colors.inputCard) < luminance(colors.infoPanel)
            and luminance(colors.infoPanel) < luminance(colors.window)
            and luminance(colors.window) < luminance(colors.board) and luminance(colors.board) < card
            and luminance(colors.board) < luminance(colors.boardBorder)
            and luminance(colors.boardBorder) < luminance(colors.cardBorder)
            and colors.rowSelected[1] == colors.accent[1] and colors.rowSelected[4] < colors.accentSoft[4],
            accent .. " separates recessed information, board posts and unchanged chronicle cards")
        check(luminance(colors.listHeading) > luminance(colors.textDim)
            and luminance(colors.listHeading) < luminance(colors.text),
            accent .. " gives list headings a small contrast lift")
        check(colors.headerLight[4] > 0 and colors.headerGlow[4] > 0 and colors.headerArt[4] > 0
            and colors.mainDivider[1] > colors.divider[1] and colors.ember[4] == 1,
            accent .. " lights the header, tints structural dividers and preserves animated ember opacity")
        check(colors.headerFade[4] == 0 and colors.headerLight[4] == 0.22
            and colors.headerFade[1] == colors.headerLight[1] and colors.headerFade[2] == colors.headerLight[2]
            and colors.headerFade[3] == colors.headerLight[3],
            accent .. " fades the header without darkening its hue")
        check(colors.windowShadow[4] == 0.40 and colors.accentGlow[4] == 0.25
            and luminance(colors.cardBorder) > card and luminance(colors.cardBorder) < luminance(colors.controlBorder),
            accent .. " keeps shadows soft and card borders quieter than controls")
        check(luminance(colors.sidebar) < luminance(colors.window) and luminance(colors.window) < card
            and card < luminance(colors.control) and luminance(colors.control) < luminance(colors.buttonBorder)
            and luminance(colors.buttonBorder) < luminance(colors.controlBorder)
            and luminance(colors.input) < luminance(colors.sidebar) and luminance(colors.inputCard) < card,
            accent .. " keeps the sidebar, window, cards and controls distinct")
        check((luminance(colors.textMuted) + 0.05) / (card + 0.05) >= 4.5
            and luminance(colors.textMuted) < luminance(colors.textDim)
            and luminance(colors.textDim) < luminance(colors.text),
            accent .. " keeps even muted text legible on cards")
        schemesComplete = schemesComplete and (colors.accent[1] ~= colors.accent2[1] or colors.accent[2] ~= colors.accent2[2])
    end
end
check(schemesComplete, "every scheme has all its colours")
ns:SetOption("general", "accent", "lilac")
mock.Advance(0.1)
check(lilac.selected and lilac.ring:IsShown(), "the chosen swatch wears a ring")
mock.Click(looks[2])
check(ns:GetOption("general", "accent") == "lilac", "a click on its entry changes nothing")
check(not window.resetButton.disabled, "a changed look makes the tab resettable")
mock.Click(window.resetButton)
mock.Click(window.prompt.discard)
mock.Advance(4.1)
check(ns:GetOption("general", "accent") == "lemon", "reset brings the default look back")
check(ns:GetOption("general", "language") == "auto" and ns:GetOption("general", "minimapAngle") == 215, "and touches nothing else")

-- Window size.
check(looks[5].label:GetText() == "Window size" and looks[5].value:GetText() == "90%", "the appearance tab offers the window size, 90 % by default")
ns:SetOption("general", "windowScale", 120)
check(window.scale == 1.2, "changing it rescales the window at once")
do
    check(window:GetWidth() == 1180 and window:GetHeight() == 800 and window.area:GetHeight() == 76
        and window.tabs.mockPoint[5] == -64 - ns.UI.Pixel(window) and ns.UI.Options.HEADER == 132,
        "tabs move up 12 units while the introduction and window retain their size")
    local function resize(width, height)
        UIParent:SetSize(width, height)
        -- The mock does not propagate SetAllPoints to the viewport.
        window.viewport:SetSize(width, height)
    end
    local horizontal, vertical = ns.UI.Line(window), ns.UI.VLine(window)
    local nearest = PixelUtil.GetNearestPixelSize
    PixelUtil.GetNearestPixelSize = function() return 1 / window.scale end
    for percent = 80, 140, 10 do
        ns:SetOption("general", "windowScale", percent)
        for _, size in ipairs({ {1280,720}, {1366,768}, {1920,1080}, {2560,1440}, {3840,2160} }) do
            for _, factor in ipairs({ 0.65, 1, 1.2 }) do
                local w, h = size[1] / factor, size[2] / factor
                resize(w, h)
                local scale = window.scale
                check(scale <= percent / 100 and window:GetWidth() * scale <= w - 23.999
                    and window:GetHeight() * scale <= h - 23.999
                    and ns:GetOption("general", "windowScale") == percent,
                    ("window fits %dx%d at UI %.2f and %d%%"):format(size[1], size[2], factor, percent))
                check(horizontal:GetHeight() == 1 / scale and vertical:GetWidth() == 1 / scale,
                    "both divider directions follow pixel rounding after rescaling")
            end
        end
    end
    PixelUtil.GetNearestPixelSize = nearest
    ns:SetOption("general", "windowScale", 120)
    resize(1280, 720)
    check(window.scale == (720 - 24) / 800 and ns:GetOption("general", "windowScale") == 120,
        "a short screen limits the effective scale without overwriting the preference")
    resize(1024, 768)
    check(window.scale == (1024 - 24) / 1180, "a narrow screen limits the width too")
    resize(1920, 1080)
    check(window.scale == 1.2, "the preferred scale returns automatically when there is room")
end
ns:SetOption("general", "windowScale", 90)
check(window.scale == 0.9 and (FamulusDB.profile.general or {}).windowScale == nil, "and the default size is not saved")

-- Sparks in the background: animated by the client, only while the window
-- is open and the option is on.
local function sparkGroups()
    local playing, total = 0, 0
    for _, frame in ipairs({ window, window.sidebar }) do
        for _, region in ipairs(frame.regions or {}) do
            if region.group then
                total = total + 1
                if region.group:IsPlaying() and region:IsShown() then
                    playing = playing + 1
                end
            end
        end
    end
    return playing, total
end
local sparksPlaying, sparksTotal = sparkGroups()
check(window.area.sparks:IsShown() and #window.area.sparks.regions == 13,
    "the header lights remain visible between animated sparks")
check(sparksTotal > 10 and sparksPlaying == sparksTotal, "the sparks rise while the window is open (" .. sparksPlaying .. " of " .. sparksTotal .. ")")
check(looks[4].label:GetText() == "Sparks in the background" and looks[4].toggle.on, "and have a switch on the appearance tab")
mock.Click(looks[4].switch)
mock.Advance(0.1)
check(ns:GetOption("general", "embers") == false and sparkGroups() == 0 and not window.area.sparks:IsShown(),
    "switching sparks off stops the animations and hides the still lights")
mock.Click(looks[4].switch)
mock.Advance(0.1)
check(sparkGroups() == sparksTotal and window.area.sparks:IsShown(), "switching sparks on restores both layers")

do -- The bronze look: the game's art, its colours and font, no effects; back without /reload.
    local UI = ns.UI
    local label, accent = looks[1].label, ns:GetOption("general", "accent")
    check(label.font == UI.fonts.medium and UI.colors.title[1] > UI.colors.text[1] and UI.colors.text[1] > UI.colors.text[3] and UI.skin == "modern",
        "by default the window's own look: Open Sans with warm text and brighter headings")
    local closeButton, trim
    for _, surface in ipairs(UI.surfaces) do
        if surface.kind == "window" and surface.frame == window then
            trim = surface:Look().parts[4]
        end
        if surface.kind == "close" and surface.frame:GetParent() == window then
            closeButton = surface.frame
        end
    end
    check(trim and trim:IsShown() and tabButton("Appearance").labelSize == 12,
        "the modern window has its metal trim and full-size tabs")
    function closeButton:SetFrameLevel(level) -- the mock keeps no levels
        self.level = level
    end
    ns:SetOption("general", "skin", "bronze")
    mock.Advance(0.1)
    check(not trim:IsShown(), "the modern trim hides under the game skin")
    check(UI.skin == "bronze" and label.font == STANDARD_TEXT_FONT and window.area.name.font == STANDARD_TEXT_FONT,
        "Forever bronze sets every text in the game's font at once")
    check(UI.colors.title[1] == 1 and UI.colors.title[3] == 0 and UI.colors.grain[4] == 0 and UI.colors.accentGlow[4] == 0
        and ns:GetOption("general", "accent") == accent, "its own colours: headings in gold, no grain or glow; the scheme stays saved")
    check(mock.atlases["Options_Tab_Active_Left"] and mock.atlases["checkbox-minimal"] and mock.atlases["RedButton-Exit"]
        and mock.atlases["ButtonFrameTemplateNoPortrait-TopLeftCorner"] and mock.atlases["TooltipDefaultLayout-Center"],
        "it draws the client's tabs, check boxes, close button, metal frame and tooltip border")
    local shownLooks = visibleEntries()
    check(#shownLooks == 2 and shownLooks[1] == looks[1] and shownLooks[2].label:GetText() == looks[5].label:GetText(),
        "colour scheme and sparks are hidden in this look (" .. #shownLooks .. " entries)")
    local tab = tabButton("Appearance")
    local point = tab.caption.mockPoint
    check(point[1] == "CENTER" and point[2] == tab and point[3] == "BOTTOM" and point[5] == 16,
        "a tab's label sits in the middle of the client's tab art")
    check(mock.atlases["RedButton-Highlight"], "the close button lights up under the mouse")
    local function closeAt(x, y, size)
        local at = closeButton.mockPoint
        return at[1] == "TOPRIGHT" and at[2] == window and at[4] == x and at[5] == y and closeButton:GetWidth() == size
    end
    check(closeAt(3, 21, 24) and closeButton.level > window:GetFrameLevel() + 300,
        "the close button sits in the metal's top right corner, over the metal, as in the client's windows")
    check(sparkGroups() == 0 and not window.area.sparks:IsShown()
        and UI.colors.headerLight[4] == 0 and UI.colors.headerGlow[4] == 0
        and UI.colors.headerArt[4] == 0,
        "the game skin hides the engraving, light and sparks")

    ns:SetOption("general", "skin", "modern")
    mock.Advance(0.1)
    check(UI.skin == "modern" and label.font == UI.fonts.medium and UI.colors.title[1] > UI.colors.text[1] and UI.colors.text[1] > UI.colors.text[3]
        and UI.colors.grain[4] > 0 and #visibleEntries() == 5 and tabButton("Appearance").caption.mockPoint[1] == "CENTER"
        and tabButton("Appearance").caption.mockPoint[2] == nil,
        "back to the window's own look: its fonts, its colours, the scheme and sparks offered, labels in the middle")
    check(trim:IsShown(), "the modern trim returns with its skin")
    check(#closeButton.ground:Look().parts == 0, "the modern close icon has no surrounding frame")
    check(closeAt(-24, -(ns.UI.Options.TABS - 28) / 2, 28), "the close button clears the modern corner bracket")
end

-- The welcome page again: opt in, skip and reopen in every language.
do
    local Welcome = ns.UI.Welcome
    local page = welcomePage()
    for _, id in ipairs(Welcome.FEATURES) do
        enable(id, false)
    end
    FamulusDB.welcome = nil
    SlashCmdList.FAMULUS("")
    SlashCmdList.FAMULUS("")
    check(window:IsShown() and page:IsShown() and sparkGroups() == 0 and page.embers.playing,
        "without a choice the window opens on the welcome page; only its own sparks move")
    enable("rememberFellows")
    check(not Welcome.Wanted(), "whoever has one of the three on does not get it")
    enable("rememberFellows", false)

    -- An alias asked for from a player's menu wins; the page comes again later.
    SlashCmdList.FAMULUS("")
    ns:EditAlias("Thrall")
    check(window:IsShown() and not page:IsShown() and navButton("Aliases").selected and FamulusDB.welcome == nil,
        "an alias asked for opens the aliases page instead, without choosing")
    SlashCmdList.FAMULUS("")
    SlashCmdList.FAMULUS("")
    check(page:IsShown(), "the next opening shows the welcome page again")

    -- The news page asked for wins as well; the welcome page comes again later.
    SlashCmdList.FAMULUS("")
    ns:ShowNews()
    check(window:IsShown() and welcomePage(true) and welcomePage(true):IsShown() and not page:IsShown() and FamulusDB.welcome == nil
        and welcomePage(true).embers.playing and not page.embers.playing and sparkGroups() == 0,
        "the news page asked for wins over the welcome page; only its own sparks move")
    SlashCmdList.FAMULUS("")
    SlashCmdList.FAMULUS("")
    check(page:IsShown() and not welcomePage(true):IsShown(), "and the welcome page comes again at the next opening")

    -- Navigation and local previews leave the current choices alone.
    mock.reset()
    local function openAgain()
        mock.Click(navButton(ns.L.cat_about))
        for _, row in ipairs(visibleRows()) do
            if row.item.id == "welcome" then
                mock.Click(row.action)
                return row
            end
        end
    end
    local expected = { "book", "fellows", "setupPlans", "guildBoard", "chat" }
    local function walk(locale)
        local bottom = page.height - ns.UI.Splash.FOOT_H
        local left = ns.UI.Splash.START_TOP + ns.UI.Splash.LOGO + 16 + page.title:GetStringHeight() + 10
            + page.lede:GetStringHeight() + ns.UI.space.section + 16
        for _, row in ipairs(page.areas) do left = left + row:GetHeight() end
        check(left < bottom and page.channels:GetStringHeight() < ns.UI.Splash.FOOT_H
            and page.channels:GetWidth() > 0 and page.choice:GetWidth() <= page.stage.width
            and page.stageTop + page.stage.height + 38 + page.choice:GetHeight()
                + page.notice:GetStringHeight() < bottom, locale .. " fits setup introduction, colours and disclosure")
        mock.Click(page.setup)
        for i, key in ipairs(ns.categories) do
            check(page.view == i and page.progress[i].mark.level == 1 and page.stage.current == expected[i]
                and page.count:GetText() == ns.Upper(ns.L.ui_welcome_step:format(i, 5) .. "  ·  " .. ns.L["area_" .. key])
                and page.controls[1].label:GetText() == ns.L["area_" .. key], locale .. " visits " .. key)
            local y = page.stageTop + page.count:GetStringHeight() + 9 + page.name:GetStringHeight() + 12 + page.body:GetStringHeight() + 22
            for _, row in ipairs(page.controls) do
                if row:IsShown() then y = y + row:GetHeight() end
            end
            if page.guide:IsShown() then
                y = y + 22 + page.guide:GetHeight()
                check(page.guide.points[2].text:GetText() == ns.L["ui_setup_" .. key .. "_example"]
                    and page.note:GetText() == ns.L["ui_setup_" .. key .. "_off"], locale .. " shows both examples and the off notice")
            end
            if page.reason:IsShown() then y = y + 16 + page.reason:GetStringHeight() end
            if page.dependency:IsShown() then y = y + 12 + page.dependency:GetHeight() end
            local tip = page.stageTop + page.stage.height + (page.change:IsShown() and 68 or 24)
                + page.detail.kind:GetStringHeight() + 4 + page.audience:GetStringHeight()
                + ns.UI.space.panel + page.privacy:GetStringHeight()
            check(y < bottom and tip < bottom and page.privacy:GetText() ~= ""
                and page.detail.kind:GetText() == ns.Upper(ns.L.ui_setup_visibility)
                and ns.UI.TextWidth(page.count) < ns.UI.Splash.TEXT_W,
                locale .. " fits " .. key .. " controls and audience " .. y .. "/" .. tip)
            if page.change:IsShown() then
                check(page.primary.on and not page.change.on and ns.UI.TextWidth(page.primary.label) + 44 <= page.primary:GetWidth()
                    and ns.UI.TextWidth(page.change.label) + 44 <= page.change:GetWidth(), locale .. " fits both preview choices")
                mock.Click(page.change)
                check(page.stage.current ~= expected[i] and page.stage:IsVisible() and page.change.on
                    and not page.primary.on, locale .. " alternate preview for " .. key)
                mock.Click(page.primary)
                check(page.stage.current == expected[i], locale .. " returns to the main example")
            else
                local cards = page.stage.scenes.setupPlans.cards
                for _, card in ipairs(cards) do
                    mock.Click(card.action)
                    check(card.action:GetWidth() < card:GetWidth() - 20 and card.action.on
                        and ns.UI.TextWidth(card.action.label) + 48 <= card.action:GetWidth()
                        and card.first:GetStringHeight() <= 36 and card.second:GetStringHeight() <= 36,
                        locale .. " local interest and sample quests fit")
                    mock.Click(card.action)
                end
            end
            mock.Click(page.on)
        end
        check(page.done:IsShown() and not page.stage:IsShown() and #page.rows == 5
            and -page.thanks.mockPoint[5] + page.thanks:GetStringHeight() < page.height
            and page.thanks:GetText() == ns.L.ui_news_thanks and not page.sparks.playing
            and page.logoSparks.playing == page.embers.playing, locale .. " fits the final overview and its logo effects")
        check(page.sharing.note:GetText() == (ns.features.sharing.enabled and ns.L.ui_state_on or ns.L.ui_state_off)
            and page.party.note:GetText() == (ns.features.groupChat.enabled and ns.L.ui_state_on or ns.L.ui_state_off),
            locale .. " summary separates sharing from party chat")
        for i, row in ipairs(page.rows) do
            check(row.name:GetText() == ns.L["area_" .. ns.categories[i]]
                and row.name:GetStringWidth() + row.badge:GetWidth() + 100 <= row:GetWidth(),
                locale .. " fits summary row " .. i)
        end
    end
    local sent = #mock.sent
    walk("enUS")
    check(#mock.sent == sent and not ns.features.sharing.enabled and not ns.features.exchange.enabled
        and not ns.features.readiness.enabled and not ns.features.rememberFellows.enabled,
        "walking setup and trying example actions cannot send messages or change opt-outs")
    check(page.sky.artCell == 6 and page.sky.art:GetHeight() == ns.UI.Options.ART_SIZE
        and page.logoSparks.playing and not page.sparks.playing, "setup shares the news compass and moves sparks to the logo")
    ns:SetOption("general", "embers", false)
    check(not page.logoSparks.playing and not page.sparks.playing and not page.embers.playing,
        "the particle switch stops every setup layer")
    ns:SetOption("general", "embers", true)
    check(page.logoSparks.playing and not page.sparks.playing, "only the active logo resumes")
    mock.Click(page.party)
    check(page.view == 1 and page.sparks.playing and not page.logoSparks.playing,
        "the party chat status opens Chronicle and restores the header effects")
    mock.Click(page.controls[7])
    mock.Click(page.progress[5])
    mock.Click(page.on)
    check(page.party.note:GetText() == ns.L.ui_state_off and not ns.features.groupChat.enabled,
        "the party chat badge reflects a change in setup")
    mock.Click(page.sharing)
    mock.Click(page.controls[7])
    mock.Click(page.progress[5])
    mock.Click(page.on)
    check(page.party.note:GetText() == ns.L.ui_state_on and page.sharing.note:GetText() == ns.L.ui_state_off,
        "the party chat badge can be on while Chronicle sharing is off")
    mock.Click(page.again)
    check(page.view == 5, "back from the summary returns to aliases")
    mock.Click(page.on)
    mock.Click(page.rows[3])
    check(page.dependency:IsVisible(), "readiness explains its dependency without enabling sharing")
    mock.Click(page.controls[1])
    check(ns.features.readiness.enabled and not ns.features.sharing.enabled, "readiness leaves sharing off")
    mock.Click(page.dependency)
    local controls = page.controls
    check(page.view == 1 and controls[6].locked, "reactions wait for an explicit sharing choice")
    mock.Click(controls[2])
    check(ns.features.sharing.enabled and not controls[6].locked, "sharing is switched on by explicit choice")
    mock.Click(controls[6])
    check(not ns.features.sharing:Get("reactions"), "reactions have their own switch")
    mock.Click(controls[6])
    mock.Click(controls[1])
    check(not ns:IsCategoryEnabled("chronicle") and not ns.features.sharing.enabled
        and ns:GetOption("sharing", "enabled") and controls[2].locked, "pausing the area preserves sharing preferences")
    mock.Click(page.on)
    mock.Click(page.back)
    check(not ns.features.sharing.enabled and not ns:IsCategoryEnabled("chronicle"), "back never resumes sharing")
    mock.Click(controls[1])
    mock.Click(controls[2])
    mock.Click(page.on)
    mock.Click(controls[2])
    mock.Click(controls[4])
    check(ns.features.rememberFellows.enabled and ns.features.nearbyFriends.enabled, "both campfire features are editable")
    mock.Click(controls[2])
    mock.Click(controls[4])
    mock.Click(page.progress[3])
    mock.Click(controls[1])
    mock.Click(page.on)
    mock.Click(controls[1])
    check(ns.features.exchange.enabled and not ns.features.sharing.enabled, "guild board works independently")
    mock.Click(controls[1])
    mock.Click(page.on)
    mock.Click(controls[1])
    check(not ns:IsCategoryEnabled("aliases") and controls[2].locked, "alias master pauses individual settings")
    mock.Click(controls[1])
    mock.Click(page.on)
    check(page.rows[4].note:GetText() == ns.L.ui_state_off and page.rows[5].note:GetText() == ns.L.ui_state_on,
        "summary displays actual status")
    mock.Click(page.open)
    check(FamulusDB.welcome and not page:IsShown() and navButton("Chronicle").selected, "finishing opens the chronicle")
    local again = openAgain()
    check(again and page.start:IsVisible() and page.chronicle.label:GetText() == ns.L.ui_setup_keep,
        "About reopens Setup with existing preferences")
    mock.Click(page.setup)
    mock.Click(page.progress[4])
    check(page.visited[1] and not page.visited[2] and not page.visited[3] and page.visited[4]
        and page.progress[4].mark.level == 1 and page.progress[1].mark.level == 0,
        "skipping to Exchange marks only visited pages on a fresh setup run")
    mock.Click(page.progress[1])
    mock.Click(page.back)
    mock.Click(page.chronicle)
    check(not ns.features.sharing.enabled and not ns.features.exchange.enabled, "skip keeps explicit opt-outs")
    local font = ns:GetOption("general", "font")
    local accent = ns:GetOption("general", "accent")
    for _, family in ipairs({ "openSans", "inter" }) do
        ns:SetOption("general", "font", family)
        for _, language in ipairs(ns:GetLocaleCodes()) do
            ns:SetOption("general", "language", language)
            for _, scheme in ipairs(ns.UI.accents) do
                ns:SetOption("general", "accent", scheme)
                mock.Advance(0.1)
                openAgain()
                walk(language .. " " .. family .. " " .. scheme)
                mock.Click(page.open)
            end
        end
    end
    ns:SetOption("general", "font", font)
    ns:SetOption("general", "accent", accent)
    ns:SetOption("general", "language", "auto")
    mock.Advance(0.1)
    ns:SetOption("general", "skin", "bronze")
    mock.Advance(0.1)
    openAgain()
    walk("bronze")
    mock.Click(page.open)
    ns:SetOption("general", "skin", "modern")
    mock.Advance(0.1)
    openAgain()
    walk("warm")
    mock.Click(page.open)
    mock.Advance(0.3)
    local widgets = mock.widgetCount
    openAgain()
    walk("repeat")
    mock.Click(page.open)
    mock.Advance(0.3)
    check(mock.widgetCount == widgets and not page.stage:IsVisible() and not page.embers.playing
        and not page.logoSparks.playing and not page.sparks.playing,
        "reopening the full setup reuses widgets and stops effects when closed")
    check(ns:CountRegisteredEvents() == journeyEvents, "setup leaves no listeners after restoring choices")
end

-- Minimap button.
check(FamulusMinimapButton ~= nil and FamulusMinimapButton:IsShown(), "minimap button exists")
ns:SetOption("general", "minimapButton", false)
check(not FamulusMinimapButton:IsShown(), "and can be hidden")
ns:SetOption("general", "minimapButton", true)

SlashCmdList.FAMULUS("")
check(not window:IsShown(), "/fam closes the window again")
do
    mock.Advance(0.5)
    local key = {}
    local old, latest = 0, 0
    ns.UI.Tween(key, 0.1, function() old = old + 1 end)
    ns.UI.Tween(key, 0.1, function() latest = latest + 1 end)
    mock.Advance(0.02)
    check(old == 0 and latest == 1, "reversing a tween replaces the callback in place")
    ns.UI.CancelTween(key)
    check(mock.CountOnUpdateFrames() == 0, "cancelling the last tween stops the driver immediately")
    local hidden = ns.UI.Rect(window, "hover")
    hidden:Hide()
    hidden:Fade(true)
    check(hidden.level == 1 and mock.CountOnUpdateFrames() == 0,
        "an invisible parent applies the final highlight without starting the animation driver")
    hidden:Hide()
    local timers = mock.ActiveTimers()
    ns:Fire("EXCHANGE_CHANGED")
    ns:Fire("NEARBY_CHANGED")
    ns:Fire("FELLOWS_CHANGED")
    check(mock.ActiveTimers() == timers, "hidden pages do not schedule redraws")
end
check(sparkGroups() == 0 and not window.area.sparks:IsShown(), "a closed window shows no sparks")
mock.reset()
SlashCmdList.FAMULUS("status")
check(not lastChat():find("of 10", 1, true), "/fam status is gone; it counted features")
SlashCmdList.FAMULUS("status") -- it opened the window; close it again

---------------------------------------------------------------------------
section("Chronicle")
---------------------------------------------------------------------------

local Chronicle = ns.ChronicleService
local stateBeforeChronicle = mock.state
check(ns.features.ownJourney.enabled and not ns.features.friends.enabled and #Chronicle.Entries() == 0,
    "the journey runs from the start; nothing has happened yet")
enable("ownJourney", false)
local eventsBeforeChronicle = ns:CountRegisteredEvents()
check(eventsBeforeChronicle == 0, "switched off, the journey listens to nothing")
setState({ zone = "Elwynn Forest", level = 12, explored = { "Duskwood" } })
enable("ownJourney")
check(ns:CountRegisteredEvents() > eventsBeforeChronicle, "switched on, it listens for milestones")
mock.Fire("PLAYER_LEVEL_UP", 13)
local levelEntry = Chronicle.Entries()[1]
check(levelEntry and levelEntry.k == "level" and levelEntry.level == 13 and levelEntry.zone == "Elwynn Forest" and Chronicle.IsOwn(levelEntry),
    "a level-up is written down with level and place")
check(Chronicle.Text(levelEntry) == "Reached level 13" and select(2, Chronicle.Text(levelEntry)) == "in Elwynn Forest", "and reads as a sentence")
mock.Fire("ZONE_CHANGED_NEW_AREA")
check(#Chronicle.Entries() == 1, "the zone the character already stood in is no arrival")
setState({ zone = "Duskwood", level = 13 })
mock.Fire("ZONE_CHANGED_NEW_AREA")
check(#Chronicle.Entries() == 1, "a zone the character explored before the chronicle began is no arrival")
check(FamulusCharDB.zones["Duskwood"] and FamulusCharDB.zones["m103"],
    "the map marks an explored zone by its name and by its map ID, which no change of language touches")
setState({ zone = "Redridge Mountains", level = 13, onTaxi = true })
mock.Fire("ZONE_CHANGED_NEW_AREA")
check(#Chronicle.Entries() == 1 and not FamulusCharDB.zones["Redridge Mountains"],
    "a zone passed on a flight path is no arrival and stays undiscovered")
setState({ zone = "Westfall", level = 13, onTaxi = true })
mock.Fire("ZONE_CHANGED_NEW_AREA")
setState({ zone = "Westfall", level = 13 })
mock.Fire("PLAYER_CONTROL_GAINED")
check(#Chronicle.Entries() == 1, "the landing waits a moment")
mock.Advance(1.1)
check(#Chronicle.Entries() == 2 and Chronicle.Text(Chronicle.Entries()[2]) == "Discovered Westfall",
    "landing in a new zone is an arrival")
Chronicle.Entries()[2] = nil
FamulusCharDB.zones["Westfall"] = nil
mock.Fire("ZONE_CHANGED_NEW_AREA")
mock.Fire("ZONE_CHANGED_NEW_AREA")
check(#Chronicle.Entries() == 2 and Chronicle.Text(Chronicle.Entries()[2]) == "Discovered Westfall", "a new zone is an arrival, once")
do -- an inn has a name of its own for GetRealZoneText; the map names the zone around it
    setState({ zone = "Lakeshire Inn", mapZone = "Redridge Mountains", level = 13 })
    check(ns.Zone() == "Redridge Mountains", "the player's zone is the map's zone, not the inn: " .. tostring(ns.Zone()))
    local known = FamulusCharDB.zones["Redridge Mountains"]
    FamulusCharDB.zones["Redridge Mountains"] = nil
    local westfall = Chronicle.Entries()[2]
    westfall.t = westfall.t - 5 -- two zones in one second would count as one entry
    mock.Fire("ZONE_CHANGED_NEW_AREA")
    check(#Chronicle.Entries() == 3 and Chronicle.Entries()[3].zone == "Redridge Mountains" and not FamulusCharDB.zones["Lakeshire Inn"],
        "entering an inn in a new zone discovers the zone, not the inn")
    setState({ zone = "The Deadmines", mapZone = "Westfall", instanceType = "party", level = 13 })
    check(ns.Zone() == "The Deadmines", "inside an instance the zone is the instance's name")
    Chronicle.Entries()[3] = nil
    FamulusCharDB.zones["Redridge Mountains"] = known
    westfall.t = westfall.t + 5
    setState({ zone = "Westfall", level = 13 })
end
mock.Fire("PLAYER_DEAD")
mock.Fire("PLAYER_DEAD")
check(#Chronicle.Entries() == 3 and Chronicle.Text(Chronicle.Entries()[3]) == "Fallen in Westfall", "a death is written once, with the place")
mock.Fire("BOSS_KILL", 77, "Edwin VanCleef")
mock.Fire("ACHIEVEMENT_EARNED", 501, false)
mock.Fire("ACHIEVEMENT_EARNED", 501, true)
check(#Chronicle.Entries() == 5 and Chronicle.Text(Chronicle.Entries()[4]) == "Edwin VanCleef defeated for the first time"
    and Chronicle.Text(Chronicle.Entries()[5]) == "Challenge completed: Challenge 501", "bosses and challenges follow; one already earned does not")
do -- a boss again is no first; the last boss of an instance clears it
    local count, realTime = #Chronicle.Entries(), time
    time = function()
        return realTime() + 5
    end
    mock.Fire("BOSS_KILL", 77, "Edwin VanCleef")
    check(#Chronicle.Entries() == count, "the same boss again within seconds is one kill")
    -- Forever's dungeons send no BOSS_KILL, only ENCOUNTER_END (in game, 2026-11-29).
    time = function()
        return realTime() + 40
    end
    mock.Fire("ENCOUNTER_END", 77, "Edwin VanCleef", 1, 5, 0)
    check(#Chronicle.Entries() == count, "a lost encounter is no kill")
    mock.Fire("ENCOUNTER_END", 77, "Edwin VanCleef", 1, 5, 1)
    mock.Fire("BOSS_KILL", 77, "Edwin VanCleef")
    local again = Chronicle.Entries()[count + 1]
    check(#Chronicle.Entries() == count + 1, "a won encounter is a kill, and BOSS_KILL after it is the same one")
    check(again and again.first == nil and Chronicle.Text(again) == "Edwin VanCleef defeated", "a boss defeated before is no first")
    Chronicle.finalBosses[77] = true
    time = function()
        return realTime() + 80
    end
    mock.Fire("BOSS_KILL", 77, "Edwin VanCleef")
    local cleared = Chronicle.Entries()[count + 2]
    check(cleared and cleared.instance == "Westfall" and Chronicle.Text(cleared) == "Westfall cleared"
        and Chronicle.Text({ k = "boss", instance = "Westfall", who = "Jaina Proudmoore" }) == "Jaina Proudmoore clears Westfall"
        and Chronicle.Text({ k = "boss", name = "Hogger", first = 1, who = "Jaina Proudmoore" }) == "Jaina Proudmoore defeats Hogger for the first time",
        "the last boss clears the instance: " .. tostring(cleared and Chronicle.Text(cleared)))
    Chronicle.finalBosses[77] = nil
    FamulusCharDB.bosses = nil
    check(Chronicle.SeeBoss(77) == false and Chronicle.SeeBoss(76) == true, "bosses already in the chronicle count as known")
    time = realTime
    table.remove(Chronicle.Entries(), count + 2)
    table.remove(Chronicle.Entries(), count + 1)
end
do -- bosses no encounter event tells: by the dead unit's GUID, by looting it
    -- One NPC per encounter: else the first of a fight of several would end it.
    local owner, shared = {}, {}
    for npc, row in pairs(ns.BossService.creatures) do
        if type(row.name) ~= "string" or #row == 0 then
            shared[#shared + 1] = "row " .. npc
        end
        for _, id in ipairs(row) do
            if owner[id] then
                shared[#shared + 1] = id
            end
            owner[id] = npc
        end
    end
    check(#shared == 0, "every boss row has a name and encounters, none of them another boss's (" .. table.concat(shared, ", ") .. ")")
    local realTime, eventsOutside = time, ns:CountRegisteredEvents()
    local start = realTime() + 200
    local clock = start
    time = function()
        return clock
    end
    local function Bosses()
        local list = {}
        for _, entry in ipairs(Chronicle.Entries()) do
            if entry.k == "boss" and entry.t >= start then
                list[#list + 1] = entry
            end
        end
        return list
    end
    local vanCleef, sneed = "Creature-0-1-36-1-639-0000000001", "Creature-0-1-36-1-643-0000000002"
    mock.Fire("UNIT_DIED", vanCleef)
    check(#Bosses() == 0, "outside an instance a dead unit is not looked at")
    setState({ zone = "The Deadmines", instanceType = "party", level = 13 })
    mock.Fire("ZONE_CHANGED_NEW_AREA")
    check(ns:CountRegisteredEvents() == eventsOutside + 3, "inside a dungeon the service listens for dead units and loot")
    mock.Fire("UNIT_DIED", vanCleef)
    mock.Fire("PARTY_KILL", "Player-1-SELF", vanCleef)
    check(#Bosses() == 0, "a dead boss waits a moment for the encounter's own name")
    -- The server's kill counts (issue #146): VanCleef once, Thermaplugg many times before Famulus.
    mock.state.statistics = { [Chronicle.finalBosses[2747]] = "1", [Chronicle.finalBosses[2940]] = "1,234" }
    mock.Fire("ENCOUNTER_END", 2747, "Edwin van Cleef", 1, 5, 1)
    mock.Advance(1)
    check(#Bosses() == 0, "a last boss waits a moment for its kill count")
    mock.Advance(1.1)
    local bosses = Bosses()
    check(#bosses == 1 and bosses[1].id == 2747 and bosses[1].name == "Edwin van Cleef" and bosses[1].instance == "The Deadmines",
        "a boss told once though three ways tell it, under the name the encounter gives")
    check(bosses[1].firstEver == 1 and Chronicle.Text(bosses[1]) == "The Deadmines cleared for the first time",
        "a kill count of one is a true first clear")
    clock = clock + 60
    local gilnid = "Creature-0-1-36-1-1763-0000000004"
    mock.Fire("UNIT_DIED", gilnid)
    mock.Advance(2)
    bosses = Bosses()
    check(#bosses == 2 and bosses[2].id == 2743 and bosses[2].name == "Gilnid",
        "without an encounter the boss comes by its GUID, under the name from the data")
    table.remove(Chronicle.Entries())
    clock = clock + 60
    mock.Fire("UNIT_DIED", "Creature-0-1-36-1-1234-0000000003")
    mock.Fire("UNIT_DIED", mock.SECRET)
    mock.Advance(2)
    check(#Bosses() == 1, "a creature that is no boss, or a secret GUID, is nothing")
    mock.state.units = { target = { name = "Sneedi", guid = sneed } }
    mock.state.loot = { { "Creature-0-1-36-1-1234-0000000003", sneed } }
    mock.Fire("LOOT_OPENED")
    mock.Fire("LOOT_OPENED")
    bosses = Bosses()
    check(#bosses == 2 and bosses[2].id == 2742 and bosses[2].name == "Sneedi",
        "a boss looted counts once, as the second corpse of a slot too, under the name the client gives the unit in sight")
    clock = clock + 60
    mock.state.loot = { vanCleef }
    mock.Fire("LOOT_OPENED")
    mock.Fire("ENCOUNTER_END", 2772, "Mekgineer Thermaplugg", 1, 5, 1)
    mock.Advance(2.1) -- (a last boss waits for its kill count)
    bosses = Bosses()
    check(#bosses == 3 and bosses[3].id == 2940, "a boss told already is no new one when looted; a boss with two rows is named by its last")
    -- (the test kills him in the Deadmines' zone, so the instance is named after it)
    check(bosses[3].first == nil and bosses[3].firstEver == nil and Chronicle.Text(bosses[3]) == "The Deadmines cleared",
        "first since Famulus, but the server counted earlier kills: no first, no first clear")
    mock.state.statistics = { [Chronicle.finalBosses[2747]] = "--" }
    check(Chronicle.BossKills(Chronicle.finalBosses[2747]) == 0 and Chronicle.BossKills(Chronicle.finalBosses[2940]) == nil,
        "a count the game prints as -- is none; one the client does not list is unknown")
    mock.state.units, mock.state.loot = nil, nil
    setState({ zone = "Westfall", level = 13 })
    mock.Fire("ZONE_CHANGED_NEW_AREA")
    check(ns:CountRegisteredEvents() == eventsOutside, "outside again, it stops listening for them")
    local entries = Chronicle.Entries()
    for i = #entries, 1, -1 do
        if entries[i].t >= start then
            table.remove(entries, i)
        end
    end
    FamulusCharDB.zones["The Deadmines"] = nil
    time = realTime
end
do -- who was there when a boss fell
    local count, realTime = #Chronicle.Entries(), time
    local _, alone = Chronicle.Text(Chronicle.Entries()[4])
    check(alone == "in Westfall" and Chronicle.Entries()[4].with == nil, "a boss defeated alone names nobody")
    mock.state.group = { members = {
        { name = "Mira", surname = "Sturmfeder", guid = "Player-1-MIRA", level = 20, class = "MAGE" },
        { name = "Tom", surname = "Hartwig", guid = "Player-1-TOM", level = 21, class = "PRIEST" },
    } }
    -- Two entries of a kind in one second are one event; these lie apart.
    time = function()
        return realTime() + 10
    end
    mock.Fire("BOSS_KILL", 78, "Mr. Smite")
    local boss = Chronicle.Entries()[count + 1]
    local _, detail = Chronicle.Text(boss)
    check(boss and type(boss.with) == "table" and boss.with[1] == "Mira Sturmfeder" and detail == "in Westfall  ·  with Mira and Tom",
        "a boss defeated in a party names who was there: " .. tostring(detail))
    ns.AliasService.Set("Tom Hartwig", "Tommy")
    _, detail = Chronicle.Text(boss)
    check(detail == "in Westfall  ·  with Mira and Tommy", "under their alias: " .. tostring(detail))
    ns.AliasService.Set("Tom Hartwig", nil)
    mock.state.group.raid = true
    time = function()
        return realTime() + 20
    end
    mock.Fire("BOSS_KILL", 79, "Ragnaros")
    boss = Chronicle.Entries()[count + 2]
    _, detail = Chronicle.Text(boss)
    check(boss and boss.with == nil and boss.others == 2 and detail == "in Westfall  ·  with 2 others",
        "in a raid only how many: " .. tostring(detail))
    time = realTime
    mock.state.group = nil
    table.remove(Chronicle.Entries(), count + 2)
    table.remove(Chronicle.Entries(), count + 1)
end
do -- who was there when the player died
    local count, realTime = #Chronicle.Entries(), time
    mock.state.group = { members = { { name = "Ori", surname = "Nachtwind", guid = "Player-1-ORI", level = 20, class = "ROGUE" } } }
    -- Two entries of a kind in one second are one event; the first death lies apart.
    time = function()
        return realTime() + 30
    end
    mock.Advance(10)
    mock.Fire("PLAYER_DEAD")
    local death = Chronicle.Entries()[count + 1]
    local _, detail = Chronicle.Text(death or {})
    check(death and death.k == "death" and death.with[1] == "Ori Nachtwind" and detail and detail:find("  ·  with Ori$"),
        "a death in a party names who was there: " .. tostring(detail))
    local _, runDetail = Chronicle.TextRun({ death, { k = "death", zone = death.zone, level = death.level } })
    check(runDetail and runDetail:find("  ·  with Ori$"), "a wipe names who was there: " .. tostring(runDetail))
    local zonesTitle, zonesDetail = Chronicle.TextRun({ { k = "zone", zone = "Duskwood" }, { k = "zone", zone = "Westfall" } }, true)
    check(zonesTitle == "Discovered 2 new zones" and zonesDetail == "Westfall and Duskwood",
        "zones found one after another are one card, naming them in the order found: " .. tostring(zonesTitle) .. " / " .. tostring(zonesDetail))
    local _, manyDetail = Chronicle.TextRun({ { k = "zone", zone = "D" }, { k = "zone", zone = "C" }, { k = "zone", zone = "B" }, { k = "zone", zone = "A" } }, true)
    check(manyDetail == "A, B and 2 more zones", "a long run of zones names two and counts the rest: " .. tostring(manyDetail))
    mock.state.group.members[1].dead = true
    mock.Advance(15)
    _, detail = Chronicle.Text(death)
    check(death.fell and death.fell[1] == "Ori Nachtwind" and detail:find("  ·  fell together with Ori$"),
        "who dies a moment later fell together with the player: " .. tostring(detail))
    table.remove(Chronicle.Entries(), count + 1)
    -- Who already lies dead when the player falls counts at once, once.
    mock.Advance(10)
    time = function()
        return realTime() + 60
    end
    mock.Fire("PLAYER_DEAD")
    death = Chronicle.Entries()[count + 1]
    check(death and death.fell and #death.fell == 1, "who lies dead already fell together with the player")
    mock.Advance(15)
    check(#death.fell == 1, "and is named once")
    time = realTime
    mock.state.group = nil
    table.remove(Chronicle.Entries(), count + 1)
    -- A death inside an instance says so: friends offer no help there.
    for _, kind in ipairs({ "party", "pvp", "arena" }) do
        mock.state.instanceType = kind
        mock.Advance(10)
        time = function()
            return realTime() + 90
        end
        mock.Fire("PLAYER_DEAD")
        death = Chronicle.Entries()[count + 1]
        check(death and death.k == "death" and death.inside == 1, "a death inside (" .. kind .. ") is marked")
        table.remove(Chronicle.Entries(), count + 1)
    end
    mock.state.instanceType = nil
    mock.Advance(10)
    mock.Fire("PLAYER_DEAD")
    death = Chronicle.Entries()[count + 1]
    check(death and death.inside == nil, "a death in the open world is not")
    table.remove(Chronicle.Entries(), count + 1)
    time = realTime
end
do -- the first time in a dungeon or a raid
    local count, zone = #Chronicle.Entries(), mock.state.zone
    mock.state.zone, mock.state.instanceType, mock.state.instanceMap = "The Deadmines", "party", 36
    mock.state.group = { members = { { name = "Mira", surname = "Sturmfeder", guid = "Player-1-MIRA", level = 20, class = "MAGE" } } }
    mock.Fire("ZONE_CHANGED_NEW_AREA")
    local first = Chronicle.Entries()[count + 1]
    local title, detail = Chronicle.Text(first or {})
    check(first and first.k == "instance" and #Chronicle.Entries() == count + 1 and title == "First time in The Deadmines"
        and detail == "with Mira", "the first time in a dungeon, with who came along: " .. tostring(title) .. " / " .. tostring(detail))
    check(first.map == 36 and ns.UI.FeedStory(first).texture == "Interface\\Icons\\Achievement_Boss_EdwinVancleef"
        and ns.UI.FeedStory({ k = "instance", instance = "Gnomeregan", map = 90, t = time() }).texture == 236424
        and ns.UI.FeedStory({ k = "instance", instance = "The Shaper's Terrace", map = 3001, t = time() }).texture == ns.UI.gameIcons.instance
        and ns.UI.FeedStory({ k = "boss", id = 2747, name = "Edwin VanCleef", instance = "The Deadmines", map = 36, t = time() }).texture
            == "Interface\\Icons\\Achievement_Boss_EdwinVancleef"
        and ns.UI.FeedStory({ k = "boss", id = 1, name = "Mr. Smite", map = 36, t = time() }).texture == ns.UI.gameIcons.boss
        and ns.SharingCodecService.EncodeEntry(first):find("map=36", 1, true) ~= nil,
        "the first time in a dungeon and clearing it show its own icon, by its map ID; it travels to friends")
    mock.state.instanceMap = nil
    check(Chronicle.Text({ k = "instance", instance = "Molten Core", who = "Jaina Proudmoore" }) == "Jaina Proudmoore enters Molten Core for the first time",
        "a friend's first time in a raid")
    mock.Fire("ZONE_CHANGED_NEW_AREA")
    check(#Chronicle.Entries() == count + 1, "the second time is no news")
    FamulusCharDB.zones["The Deadmines"] = nil
    table.remove(Chronicle.Entries(), count + 1)
    local statistics = mock.state.statistics
    mock.state.instanceMap, mock.state.statistics = 36, { [63570] = "3" }
    mock.Fire("ZONE_CHANGED_NEW_AREA")
    check(#Chronicle.Entries() == count and FamulusCharDB.zones["The Deadmines"],
        "a dungeon whose last boss the server counts a kill of was visited before Famulus: no first time")
    local finals = {}
    for _, statistic in pairs(Chronicle.finalBosses) do
        finals[statistic] = true
    end
    local known = true
    for _, list in pairs(Chronicle.instanceKills) do
        for _, statistic in ipairs(list) do
            known = known and finals[statistic] == true
        end
    end
    check(known, "every instance's kill statistic is a last boss's")
    mock.state.zone, mock.state.instanceType, mock.state.group = zone, nil, nil
    mock.state.instanceMap, mock.state.statistics = nil, statistics
    FamulusCharDB.zones["The Deadmines"] = nil
end
do -- after the character's saved data was lost, its entries in the chronicle tell where it was
    -- (features enable before LOGIN names the character; the chronicle reads the name itself)
    local units = mock.state.units
    mock.state.units = { player = { name = "Selma", surname = "Bluetensturm" } }
    local zones, entries, me = FamulusCharDB.zones, Chronicle.Entries(), Chronicle.Character() or "Selma Bluetensturm"
    local count = #entries
    FamulusCharDB.zones = nil
    entries[count + 1] = { k = "death", t = time(), c = me, zone = "Stranglethorn Vale" }
    entries[count + 2] = { k = "instance", t = time(), c = me, instance = "Uldaman" }
    entries[count + 3] = { k = "death", t = time(), who = "Mira Sturmfeder", zone = "Tanaris" }
    entries[count + 4] = { k = "death", t = time(), c = "Kip Bluetensturm", zone = "Darkshore" }
    entries[count + 5] = { k = "instance", t = time(), c = me, instance = "Maraudon", map = 349 }
    check(me ~= nil and not Chronicle.SeeZone("Stranglethorn Vale") and not Chronicle.SeeZone("Uldaman")
        and Chronicle.SeeZone("Tanaris") and Chronicle.SeeZone("Darkshore"),
        "places of the character's own entries are known again; a friend's or another character's are not")
    check(not Chronicle.SeeZone("Maraudon (another language)", "i349"),
        "an instance of the character's entries is known by its map ID too")
    for i = count + 5, count + 1, -1 do
        entries[i] = nil
    end
    FamulusCharDB.zones, mock.state.units = zones, units
end
do -- a zone is known by its map ID too, whatever the client's language calls it
    local zones, count = FamulusCharDB.zones, #Chronicle.Entries()
    local zone, mapZone = mock.state.zone, mock.state.mapZone
    FamulusCharDB.zones = {}
    mock.state.zone, mock.state.mapZone = "Lakeshire Inn", "Redridge Mountains"
    check(ns.ZoneKey() == "m2" and Chronicle.SeeZone(ns.Zone(), ns.ZoneKey()),
        "outside, the zone's key is its world map's ID: " .. tostring(ns.ZoneKey()))
    mock.state.zone, mock.state.mapZone = "Gasthaus von Seenhain", "Rotkammgebirge"
    mock.Fire("ZONE_CHANGED_NEW_AREA")
    check(#Chronicle.Entries() == count and FamulusCharDB.zones["Rotkammgebirge"],
        "after a change of the client's language a zone known by its map ID is no arrival")
    mock.state.zone, mock.state.mapZone, mock.state.instanceType, mock.state.instanceMap = "Uldaman", nil, "party", 70
    check(ns.ZoneKey() == "i70", "inside an instance, its map ID: " .. tostring(ns.ZoneKey()))
    mock.state.zone, mock.state.mapZone, mock.state.instanceType, mock.state.instanceMap = zone, mapZone, nil, nil
    FamulusCharDB.zones = zones
end
do -- the map's pre-marking: only uncovered parts count, and a zone known by name gets its key
    local zones, count = FamulusCharDB.zones, #Chronicle.Entries()
    local explored, mouseOver = mock.state.explored, mock.state.mouseOver
    FamulusCharDB.zones = { ["Westfall"] = true }
    mock.state.explored, mock.state.mouseOver = { "Duskwood" }, { "Redridge Mountains" }
    enable("ownJourney", false)
    enable("ownJourney")
    local marked = FamulusCharDB.zones
    check(marked["m103"] and not marked["Redridge Mountains"] and not marked["m104"],
        "a zone with parts shown only under the mouse is not explored")
    check(marked["m102"], "a zone known by its name only gets its map ID, so a change of language keeps it known")
    check(#Chronicle.Entries() == count, "switching on again writes nothing")
    -- Forever uncovers a part of some zones for every character (Moonglade, Alterac Mountains).
    Chronicle.mapBaseline[103] = 1
    FamulusCharDB.zones = {}
    enable("ownJourney", false)
    enable("ownJourney")
    check(not FamulusCharDB.zones["m103"] and not FamulusCharDB.zones["Duskwood"],
        "a zone with no more parts uncovered than every character has is not explored")
    Chronicle.mapBaseline[103] = nil
    enable("ownJourney", false)
    enable("ownJourney")
    check(FamulusCharDB.zones["m103"], "without such a part, one uncovered part is enough")
    mock.state.explored, mock.state.mouseOver = explored, mouseOver
    FamulusCharDB.zones = zones
end
do -- a new mount; a class mount is an ability already
    local count = #Chronicle.Entries()
    local mounts = { [6] = { "Brown Horse", 458, 132261 }, [41] = { "Warhorse", 13819, 132261 } }
    C_MountJournal = { GetMountInfoByID = function(id)
        return unpack(mounts[id] or {})
    end }
    mock.Fire("NEW_MOUNT_ADDED", 6)
    local horse = Chronicle.Entries()[count + 1]
    check(horse and horse.k == "mount" and horse.mount == 6 and horse.icon == 132261 and Chronicle.Text(horse) == "New mount: Brown Horse"
        and Chronicle.Text({ k = "mount", mount = 99, name = "Pinto", who = "Jaina Proudmoore" }) == "Jaina Proudmoore gets a new mount: Pinto",
        "a new mount, named as this client names it: " .. tostring(horse and Chronicle.Text(horse)))
    mock.Fire("NEW_MOUNT_ADDED", 41)
    check(#Chronicle.Entries() == count + 1, "a class mount is not told again as a mount")
    C_MountJournal = nil
    table.remove(Chronicle.Entries(), count + 1)
end
do -- a new PvP rank, the renown track 2800, with its title
    local count = #Chronicle.Entries()
    Enum.PvPRanks, UnitSex = { Rank_1 = 5 }, function()
        return 2
    end
    GetText = function(key)
        return key == "PVP_RANK_10_1" and "Knight" or nil
    end
    mock.Fire("MAJOR_FACTION_RENOWN_LEVEL_CHANGED", 2600, 7, 6)
    mock.Fire("MAJOR_FACTION_RENOWN_LEVEL_CHANGED", 2800, 5, 6)
    check(#Chronicle.Entries() == count, "another renown track, or a rank lost, is no news")
    mock.Fire("MAJOR_FACTION_RENOWN_LEVEL_CHANGED", 2800, 6, 5)
    local rank = Chronicle.Entries()[count + 1]
    local title, detail = Chronicle.Text(rank or {})
    check(rank and rank.k == "pvpRank" and rank.rank == 6 and title == "PvP rank 6 reached" and detail == "Knight"
        and Chronicle.Text({ k = "pvpRank", rank = 9, who = "Jaina Proudmoore" }) == "Jaina Proudmoore reaches PvP rank 9",
        "a new PvP rank with its title: " .. tostring(title) .. " / " .. tostring(detail))
    Enum.PvPRanks, UnitSex, GetText = nil, nil, nil
    table.remove(Chronicle.Entries(), count + 1)
end
do -- every tenth level has an icon of its own with the number in it
    local round, plain = ns.UI.ChronicleEvent({ k = "level", level = 30, t = time() }), ns.UI.ChronicleEvent({ k = "level", level = 31, t = time() })
    check(round.texture == ns.UI.gameIcons.level30 and round.number == nil
        and plain.texture == ns.UI.gameIcons.level and plain.number == 31,
        "level 30 shows its own icon without a number on it; level 31 the number on the level icon")
end
do -- milestones from the game's statistics; the first look only takes note
    local count, statistics = #Chronicle.Entries(), mock.state.statistics
    check(Chronicle.StatisticValue("--") == nil and Chronicle.StatisticValue("1.234") == 1234
        and Chronicle.StatisticValue("12g 3s") == 120300 and Chronicle.StatisticValue("2 Äpfel") == nil,
        "a statistic's text as a number, money with the coin letters in copper")
    GOLD_AMOUNT_SYMBOL, SILVER_AMOUNT_SYMBOL, COPPER_AMOUNT_SYMBOL = "G", "S", "K"
    check(Chronicle.StatisticValue("16G 49K") == 160049 and Chronicle.StatisticValue("13G 39S 58K") == 133958,
        "money as a German client writes it (seen in game)")
    GOLD_AMOUNT_SYMBOL, SILVER_AMOUNT_SYMBOL, COPPER_AMOUNT_SYMBOL = nil, nil, nil
    mock.state.statistics = { [60] = "120", [1042] = "8", [334] = "99g 50s", [594] = "--" }
    mock.Fire("PLAYER_MONEY")
    mock.Advance(6)
    local seen = FamulusCharDB.milestones or {}
    check(#Chronicle.Entries() == count and seen.deaths == 100 and seen.hugs == 0 and seen.goldOwned == 0 and seen.hogger == 0,
        "marks passed before the chronicle looked are only taken note of; one never counted (\"--\") is 0")
    mock.state.statistics[1042], mock.state.statistics[334] = "10", "1,234g"
    mock.Fire("CHAT_MSG_TEXT_EMOTE", "Jaina hugs you.", "Jaina", "", "", "", "", 0, 0, "", 0, 1, "Player-1-JAINA")
    mock.Advance(6)
    check(#Chronicle.Entries() == count, "someone else's emote does not read the statistics")
    mock.Fire("CHAT_MSG_TEXT_EMOTE", "You hug Jaina.", "Me", "", "", "", "", 0, 0, "", 0, 2, "Player-1-SELF")
    mock.Fire("PLAYER_MONEY")
    mock.Advance(6)
    local hugs, gold1000 = Chronicle.Entries()[count + 1], Chronicle.Entries()[count + 2]
    check(#Chronicle.Entries() == count + 2 and hugs.k == "milestone" and Chronicle.Text(hugs) == "Hugs given: 10"
        and gold1000.milestone == "goldOwned" and gold1000.count == 1000 and Chronicle.Text(gold1000) == "Most gold at once: 1000",
        "an own emote and money read the statistics once; each mark passed is an entry")
    mock.Fire("PLAYER_MONEY")
    mock.Advance(6)
    check(#Chronicle.Entries() == count + 2, "a mark is told once")
    check(Chronicle.Text({ k = "milestone", milestone = "hogger", count = 1, who = "Jaina Proudmoore" }) == "Jaina Proudmoore – Done in by Hogger: 1"
        and Chronicle.Text({ k = "milestone", milestone = "newer", count = 5 }) == "Milestone: 5",
        "a friend's milestone names them; one this version does not know tells its number")
    check(ns.UI.FeedStory(hugs).texture == ns.UI.gameIcons.milestone
        and ns.UI.FeedStory({ k = "milestone", milestone = "deaths", count = 100, t = time() }).texture == ns.UI.gameIcons.death
        and ns.UI.FeedStory(gold1000).texture == ns.UI.gameIcons.gold,
        "a milestone's picture is the game icon its row names")
    local sent = ns.SharingCodecService.EncodeEntry(hugs)
    check(sent:find("milestone=hugs", 1, true) ~= nil and sent:find("count=10", 1, true) ~= nil, "a milestone travels to friends: " .. sent)
    mock.state.statistics[594] = "1"
    mock.Fire("PLAYER_MONEY")
    mock.Advance(6)
    local hogger = Chronicle.Entries()[count + 3]
    check(#Chronicle.Entries() == count + 3 and hogger.milestone == "hogger" and hogger.count == 1,
        "the first count of a statistic never counted before is news: Done in by Hogger: 1")
    table.remove(Chronicle.Entries(), count + 3)
    table.remove(Chronicle.Entries(), count + 2)
    table.remove(Chronicle.Entries(), count + 1)
    mock.state.statistics, FamulusCharDB.milestones = statistics, nil
end
do -- professions
    local count = #Chronicle.Entries()
    mock.state.professions = { { name = "Mining", rank = 140, id = 186 } }
    mock.Fire("SKILL_LINES_CHANGED")
    check(#Chronicle.Entries() == count, "a profession from before the chronicle is only taken note of")
    mock.state.professions[2] = { name = "Tailoring", rank = 1, id = 197 }
    mock.Fire("SKILL_LINES_CHANGED")
    mock.Fire("SKILL_LINES_CHANGED")
    local learned = Chronicle.Entries()[count + 1]
    check(learned and learned.icon == 136197 and ns.UI.FeedStory(learned).texture == 136197,
        "a profession brings its own icon into the entry and the picture")
    check(#Chronicle.Entries() == count + 1 and learned.k == "profession" and Chronicle.Text(learned) == "Learned Tailoring",
        "a profession learned is written down, once")
    mock.state.professions[2].rank = 74
    mock.Fire("SKILL_LINES_CHANGED")
    check(#Chronicle.Entries() == count + 1, "points of skill alone are no news")
    mock.state.professions[2].rank = 76
    mock.state.professions[1].rank = 152
    mock.Fire("SKILL_LINES_CHANGED")
    local a, b = Chronicle.Entries()[count + 2], Chronicle.Entries()[count + 3]
    check(#Chronicle.Entries() == count + 3 and a.k == "skill" and a.rank == 150 and Chronicle.Text(a) == "Mining raised to 150"
        and Chronicle.Text(b) == "Tailoring raised to 75", "every 75 points of skill are a milestone: " .. #Chronicle.Entries() - count .. " " .. tostring(a and Chronicle.Text(a)) .. " / " .. tostring(b and Chronicle.Text(b)))
    for index = #Chronicle.Entries(), count + 1, -1 do
        Chronicle.Entries()[index] = nil
    end
    mock.state.professions = nil
end
do -- abilities, recognised by their spell
    local count = #Chronicle.Entries()
    local CLASSES = { WARRIOR = true, PALADIN = true, HUNTER = true, ROGUE = true, PRIEST = true,
        SHAMAN = true, MAGE = true, WARLOCK = true, DRUID = true }
    local ids = {}
    for _, ability in ipairs(Chronicle.abilities) do
        local also = ability.also == nil or type(ability.also) == "table"
        for _, spell in ipairs(ability.also or {}) do
            also = also and type(spell) == "number"
        end
        -- Its own sentences, or none at all: then the game names the spell.
        local own = ns.L["c_ability_" .. ability.id] ~= "c_ability_" .. ability.id
        local their = ns.L["c_their_ability_" .. ability.id] ~= "c_their_ability_" .. ability.id
        local sentences
        if ability.sentences then
            sentences = own and their and ns.L["c_their_ability_" .. ability.id]:find("%s", 1, true) ~= nil
        else
            sentences = not own and not their
        end
        check(type(ability.id) == "string" and not ids[ability.id] and type(ability.spell) == "number" and also
            and (ability.class == nil or CLASSES[ability.class]) and sentences
            and (ability.picture == nil or ns.UI.media[ability.picture] ~= nil),
            "ability " .. tostring(ability.id) .. " has a spell, a class there is, sentences where it says so and a picture that exists")
        ids[ability.id] = true
    end
    mock.Fire("SPELLS_CHANGED")
    check(#Chronicle.Entries() == count, "a character on foot has nothing to tell")
    mock.state.spells = { [33388] = true }
    mock.Fire("SPELLS_CHANGED")
    mock.Fire("SPELLS_CHANGED")
    local riding = Chronicle.Entries()[count + 1]
    check(#Chronicle.Entries() == count + 1 and riding.k == "ability" and riding.ability == "riding"
        and Chronicle.Text(riding) == "Learned to ride" and select(2, Chronicle.Text(riding)) == "at level 13",
        "learning an ability is written down, once")
    mock.state.spells = nil
    mock.state.riding = 150
    mock.Fire("SKILL_LINES_CHANGED")
    check(#Chronicle.Entries() == count + 2 and Chronicle.Text(Chronicle.Entries()[count + 2]) == "Learned to ride fast",
        "without the spell, the skill line tells")
    -- A class's ability: only that class asks for it, and the game names it.
    local spellNames = { [5487] = "Bear Form", [24858] = "Moonkin Form", [13819] = "Summon Warhorse",
        [1279399] = "Summon Forsaken Warhorse" }
    C_Spell = { GetSpellName = function(id) return spellNames[id] end }
    mock.state.spells = { [5487] = true }
    mock.Fire("SPELLS_CHANGED")
    check(#Chronicle.Entries() == count + 2 and not Chronicle.HasAbility("bearForm"), "a warrior never asks for a druid's form")
    mock.state.playerClass = "DRUID"
    mock.Fire("SPELLS_CHANGED")
    local bear = Chronicle.Entries()[count + 3]
    check(#Chronicle.Entries() == count + 3 and bear.ability == "bearForm" and bear.name == "Bear Form"
        and Chronicle.Text(bear) == "Learned Bear Form" and select(2, Chronicle.Text(bear)) == "at level 13"
        and Chronicle.Text({ k = "ability", ability = "moonkinForm", name = "Mondkingestalt", who = "Jaina Proudmoore" })
            == "Jaina Proudmoore learns Moonkin Form",
        "the spellbook API detects a new druid form, named as this client names the spell")
    spellNames[5487] = nil
    check(Chronicle.Text(bear) == "Learned Bear Form" and Chronicle.Text({ k = "ability", ability = "bearForm" }) == "Learned an ability",
        "where this client cannot name it, the name the entry brought stands")
    spellNames[5487] = "Bear Form"
    -- Another race's version of the same ability counts as it.
    mock.state.playerClass = "PALADIN"
    mock.state.spells = { [1279399] = true }
    mock.Fire("SPELLS_CHANGED")
    local steed = Chronicle.Entries()[count + 4]
    check(#Chronicle.Entries() == count + 4 and steed.ability == "warhorse" and steed.name == "Summon Forsaken Warhorse",
        "a spell another race learns instead counts as the same ability")
    check(Chronicle.Text({ k = "ability", ability = "riding", who = "Jaina Proudmoore" }) == "Jaina Proudmoore learns to ride"
        and Chronicle.Text({ k = "ability", ability = "fromLater", name = "Swimming", who = "Jaina Proudmoore" }) == "Jaina Proudmoore learns Swimming",
        "a friend's ability reads as a sentence, even one this version does not know")
    -- A character that can do it already when the chronicle begins tells nothing.
    mock.state.playerClass = "DRUID"
    mock.state.spells = { [5487] = true }
    enable("ownJourney", false)
    FamulusCharDB.abilities = nil
    enable("ownJourney")
    mock.Fire("SPELLS_CHANGED")
    check(#Chronicle.Entries() == count + 4 and FamulusCharDB.abilities.riding and FamulusCharDB.abilities.ridingFast
        and FamulusCharDB.abilities.bearForm and not FamulusCharDB.abilities.catForm,
        "abilities from before the chronicle are only taken note of")
    for index = #Chronicle.Entries(), count + 1, -1 do
        Chronicle.Entries()[index] = nil
    end
    C_Spell = nil
    mock.state.riding = nil
    mock.state.spells = nil
    mock.state.playerClass = nil
end
do -- special items, recognised by their ID
    local count = #Chronicle.Entries()
    for _, item in ipairs(Chronicle.items) do
        check(type(item.item) == "number" and (item.picture == nil or ns.UI.media[item.picture] ~= nil),
            "item " .. tostring(item.item) .. " has an ID and a picture that exists")
    end
    mock.Fire("BAG_UPDATE_DELAYED")
    check(#Chronicle.Entries() == count, "bags without anything special tell nothing")
    mock.state.owned = { [211527] = 1 }
    mock.state.itemNames = { [211527] = "Cozy Sleeping Bag" }
    mock.Fire("BAG_UPDATE_DELAYED")
    mock.Fire("BAG_UPDATE_DELAYED")
    local bag = Chronicle.Entries()[count + 1]
    check(#Chronicle.Entries() == count + 1 and bag.k == "item" and bag.item == 211527
        and Chronicle.Text(bag) == "Received: Cozy Sleeping Bag" and select(2, Chronicle.Text(bag)) == "in Westfall",
        "a special item is written down the first time it is in the bags")
    mock.state.itemNames = nil
    check(Chronicle.Text({ k = "item", item = 211527, name = "Kuscheliger Schlafsack", who = "Jaina Proudmoore" })
        == "Jaina Proudmoore receives Kuscheliger Schlafsack", "a friend's item is named as they named it, if this client cannot")
    -- What the character owns when the chronicle begins tells nothing.
    enable("ownJourney", false)
    FamulusCharDB.items = nil
    enable("ownJourney")
    mock.Fire("BAG_UPDATE_DELAYED")
    check(#Chronicle.Entries() == count + 1 and FamulusCharDB.items[211527], "items from before the chronicle are only taken note of")
    -- A class's item: only that class asks for it.
    mock.state.owned = { [211527] = 1, [5176] = 1 }
    mock.Fire("BAG_UPDATE_DELAYED")
    check(#Chronicle.Entries() == count + 1 and not Chronicle.HasItem(5176), "a warrior never asks for a shaman's totem")
    mock.state.playerClass = "SHAMAN"
    mock.Fire("BAG_UPDATE_DELAYED")
    check(#Chronicle.Entries() == count + 2 and Chronicle.Entries()[count + 2].item == 5176, "a shaman's totem is written down")
    Chronicle.Entries()[count + 2] = nil
    mock.state.playerClass = nil
    Chronicle.Entries()[count + 1] = nil
    mock.state.owned = nil
end
-- The live feed's and the group chat's probes carry times of their own, so they are found by a mark.
local function forgetProbes()
    local entries = Chronicle.Entries()
    for index = #entries, 1, -1 do
        if entries[index].probe then
            table.remove(entries, index)
        end
    end
end
do -- the live feed: what was just written down appears on screen for a while
    local Feed = ns.UI.Feed
    -- The sounds played so far, and the last one.
    local function sounds()
        local last
        for _, call in ipairs(mock.calls) do
            if call[1] == "PlaySoundFile" then
                last = call
            end
        end
        return mock.count("PlaySoundFile"), last
    end
    Feed.Clear()
    check(ns.features.liveFeed.enabled and ns:GetOption("liveFeed", "zone") == false and ns:GetOption("liveFeed", "level") == true
        and ns:GetOption("liveFeed", "own") == false and ns:GetOption("liveFeed", "sound") == true,
        "the feed is on from the start, with its sound; arrivals in a zone and the player's own events are not shown")
    mock.Advance(3) -- (a sound shortly before would hold back the next)
    local heard = sounds()
    -- (Two events of a kind within a second count as one; hence the times.)
    Chronicle.Add("ability", { ability = "riding", level = 14, t = time() - 18, probe = true })
    check(#Feed.Shown() == 0, "from the start the feed is about friends: the player's own events stay off screen")
    ns:SetOption("liveFeed", "own", true)
    Chronicle.Add("level", { level = 14, t = time() - 19, probe = true })
    check(#Feed.Shown() == 0, "the player's own level-up is not shown: the game announces it itself")
    check(sounds() == heard, "no card, no sound")
    Chronicle.Add("ability", { ability = "riding", level = 14, t = time() - 20, probe = true })
    local card = Feed.Shown()[1]
    check(#Feed.Shown() == 1 and card:IsShown() and card.title:GetText() == "Learned to ride"
        and card.photo:IsShown() and not card.icon:IsShown() and not card.number:IsShown(),
        "asked for, an event of the player's own appears as a card with an icon of the game")
    local count, sound = sounds()
    check(count == heard + 1 and sound[2] == ns.UI.Feed.SOUND and sound[3] == "SFX",
        "a card comes with a sound, on the game's sound effects channel")
    local file = io.open("Famulus/" .. ns.UI.Feed.SOUND:match("\\Famulus\\(.+)$"):gsub("\\", "/"), "rb")
    check(file ~= nil and file:read(4) == "OggS", "the sound is an Ogg file in the addon folder")
    if file then
        file:close()
    end
    check(card.crest:GetHeight() < card:GetHeight() and card.crest:GetWidth() < card:GetWidth()
        and card:GetWidth() == 340 and card.shape.border.token == "cardActive" and card.mark == nil and card.grain ~= nil,
        "the picture is a crest inside its band; a milestone has the accent border, no mark at its left")
    check(card.bar:IsShown() and card.barGroup:IsPlaying(), "a line along its foot runs out while it stays")
    Chronicle.Add("zone", { zone = "Nowhere", t = time() - 21, probe = true })
    Chronicle.Add("death", { zone = "Nowhere", who = "Jaina Proudmoore", t = time() - 3600, probe = true })
    check(#Feed.Shown() == 1, "a kind that is switched off and old news stay off screen")
    ns:SetOption("liveFeed", "own", false)
    Chronicle.Add("boss", { name = "Hogger", first = 1, t = time() - 22, probe = true })
    check(#Feed.Shown() == 1 and #Feed.Waiting() == 0, "switched off again, the player's own events stay off screen")
    ns:SetOption("liveFeed", "own", true)
    Chronicle.Add("item", { item = 211527, name = "Cozy Sleeping Bag", who = "Jaina Proudmoore", probe = true })
    check(#Feed.Shown() == 1 and #Feed.Waiting() == 1 and Feed.deck.count:IsShown() and Feed.deck.count.text:GetText() == "+1",
        "a card right after another waits its turn behind it: the newest stays on top a moment")
    mock.Advance(1.7)
    check(#Feed.Shown() == 2 and #Feed.Waiting() == 0 and not Feed.deck.count:IsShown()
        and Feed.Shown()[1].head:GetText() == "Jaina Proudmoore" and Feed.Shown()[1].head:IsShown()
        and Feed.Shown()[1].title:GetText() == "Received: Cozy Sleeping Bag" and Feed.Shown()[1].photo:IsShown(),
        "a friend's event appears above the older card, whose it is in its head: "
        .. Feed.Shown()[1].head:GetText() .. " / " .. Feed.Shown()[1].title:GetText())
    check(not Feed.Shown()[2].head:IsShown() and not Feed.Shown()[2].headDot:IsShown() and not Feed.Shown()[2].headDot.glow:IsShown()
        and Feed.Shown()[1].headDot:IsShown(),
        "the player's own event has no head: the card is theirs")
    check(not Feed.Shown()[1].react:IsShown() and not Feed.Shown()[2].react:IsShown() and Feed.Shown()[1].mouseEnabled,
        "cards without reaction buttons still accept dismissal")
    check(Feed.Shown()[1]:GetWidth() == 340 and Feed.Shown()[2]:GetWidth() == 340 and Feed.Shown()[1].shape.border.token == "cardBorder",
        "both bands share the full width and the friend's event has the regular border")
    check(sounds() == heard + 1, "cards that come together bring one sound")
    for skill = 1, 3 do
        Chronicle.Add("skill", { skill = skill, name = "Craft " .. skill, rank = 75, probe = true })
    end
    check(Feed.deck.count.mockPoint[1] == "TOPRIGHT" and Feed.deck.count.mockPoint[5] < 0
        and Feed.deck.count:GetHeight() == 14
        and Feed.deck.edges[2].mockPoint[5] < 6, "queued cards and their count clear the toolbar")
    check(#Feed.Shown() == 2 and #Feed.Waiting() == 3 and Feed.deck.count.text:GetText() == "+3"
        and Feed.deck.edges[1]:IsShown() and Feed.deck.edges[2]:IsShown(),
        "many at once wait as a stack behind the top card, with their number")
    mock.Advance(1.3)
    check(#Feed.Shown() == 3 and #Feed.Waiting() == 2 and Feed.Shown()[1].title:GetText() == "Craft 1 raised to 75",
        "the next comes in once the newest has had its moment, the sooner the more wait")
    mock.Advance(2.9)
    check(#Feed.Shown() == 3 and #Feed.Waiting() == 0 and Feed.Shown()[3].title:GetText() == "Craft 1 raised to 75"
        and not Feed.deck.count:IsShown() and not Feed.deck.edges[1]:IsShown(),
        "one after another they come in; at most three cards, the oldest is pushed out, and nothing waits any more")
    local newest, older = Feed.Shown()[1], Feed.Shown()[2]
    for i, band in ipairs(Feed.Shown()) do
        local previous = Feed.Shown()[i - 1]
        local bottom = previous and previous.slideTo - previous:GetHeight() or -Feed.widget:GetHeight()
        check(band:GetWidth() == Feed.widget:GetWidth() and bottom - band.slideTo == 6,
            "all feed rows align with the toolbar and leave a six-unit gap")
        local shadow = false
        for _, texture in ipairs(band.regions) do
            if texture.sublevel == -8 then shadow = true end
        end
        check(not shadow, "feed cards have no outer shadow")
    end
    check(newest.bar:GetAlpha() == 1 and older.bar:GetAlpha() == 0.60, "only slim progress lines are subdued")
    check(newest.title.fontSize == 12 and newest.detail.fontSize == 11 and newest.head.fontSize == 11
        and newest.crest:GetWidth() == 42 and older.head.fontSize == 11 and older.title.fontSize == 11
        and older.sep.fontSize == 11, "the event title leads on large cards and slim rows use caption text")
    check(not newest.slim and newest:GetHeight() == 60 and older.slim and older:GetHeight() == 34 and Feed.Shown()[3].slim
        and older.title:IsShown() and not older.detail:IsShown() and not older.sep:IsShown() and older.crest:GetWidth() == 24,
        "only the newest card is large; the older ones are slim rows: a small crest and what happened")
    ns:SetOption("liveFeed", "own", false)
    mock.Advance(3)
    check(#Feed.Shown() == 3, "a card stays for its time")
    mock.Advance(3.8)
    check(#Feed.Shown() == 0 and not newest:IsShown() and not newest.barGroup:IsPlaying(), "then it fades out and is gone")
    Chronicle.Add("level", { level = 15, who = "Jaina Proudmoore", t = time() - 23, probe = true })
    check(#Feed.Shown() == 1 and Feed.Shown()[1].number:IsShown() and Feed.Shown()[1].number:GetText() == "15",
        "a friend's level-up appears with its number")
    check(sounds() == heard + 2, "a card some time later brings its own sound")
    Feed.Clear()
    mock.Advance(3)
    ns:SetOption("liveFeed", "sound", false)
    Chronicle.Add("death", { zone = "Nowhere", who = "Jaina Proudmoore", t = time() - 26, probe = true })
    check(#Feed.Shown() == 1 and sounds() == heard + 2, "with the sound switched off, the card comes silently")
    ns:SetOption("liveFeed", "sound", true)
    Feed.Clear()
    ns:SetOption("liveFeed", "level", false)
    Chronicle.Add("level", { level = 16, who = "Jaina Proudmoore", t = time() - 24, probe = true })
    check(#Feed.Shown() == 0, "each kind of event has its own switch")
    ns:SetOption("liveFeed", "level", true)
    -- A group member's event the player most likely saw brings no card.
    mock.state.group = { members = { { name = "Jaina", surname = "Proudmoore", guid = "Player-1-JAINA", level = 16 } } }
    check(ns:GetOption("liveFeed", "group") == "away", "from the start group members' cards come only from other zones")
    Chronicle.Add("death", { zone = ns.Zone(), who = "Jaina Proudmoore", t = time() - 27, probe = true })
    check(#Feed.Shown() == 0, "a group member's event in the player's zone brings no card")
    Chronicle.Add("death", { zone = "Faraway", who = "Jaina Proudmoore", t = time() - 28, probe = true })
    check(#Feed.Shown() == 1, "in another zone it does")
    Feed.Clear()
    ns:SetOption("liveFeed", "group", "hide")
    Chronicle.Add("death", { zone = "Faraway", who = "Jaina Proudmoore", t = time() - 29, probe = true })
    check(#Feed.Shown() == 0, "\"never show\": no card for the group wherever they are")
    ns:SetOption("liveFeed", "group", "show")
    Chronicle.Add("death", { zone = ns.Zone(), who = "Jaina Proudmoore", t = time() - 30, probe = true })
    check(#Feed.Shown() == 1, "\"always show\": the group's events come as any other")
    Feed.Clear()
    ns:SetOption("liveFeed", "group", "away")
    mock.state.group = nil
    enable("liveFeed", false)
    Chronicle.Add("level", { level = 17, who = "Jaina Proudmoore", t = time() - 25, probe = true })
    check(#Feed.Shown() == 0, "switched off, nothing appears")
    enable("liveFeed")
    -- The place: shown and dragged in the game's Edit Mode or with /fam feed.
    EditModeManagerFrame.scripts.OnShow(EditModeManagerFrame)
    check(Feed.IsMoving() and Feed.mover:IsShown() and Feed.mover.label:GetText() == ns.L.ui_feed_mover,
        "in the game's Edit Mode the feed shows where it appears")
    Feed.mover.scripts.OnDragStart(Feed.mover)
    Feed.mover.scripts.OnDragStop(Feed.mover)
    check(type(FamulusDB.feed) == "table" and FamulusDB.feed.point ~= nil, "dragging it keeps the place")
    EditModeManagerFrame.scripts.OnHide(EditModeManagerFrame)
    check(not Feed.IsMoving() and not Feed.mover:IsShown(), "leaving Edit Mode fixes it")
    SlashCmdList.FAMULUS("feed")
    check(Feed.IsMoving(), "/fam feed shows the place as well")
    SlashCmdList.FAMULUS("feed")
    SlashCmdList.FAMULUS("feed reset")
    check(not Feed.IsMoving() and FamulusDB.feed == nil, "/fam feed fixes it again, /fam feed reset puts it back")
    Feed.Clear()
    mock.Advance(3)
    heard = sounds()
    local unitsBefore = mock.state.units
    mock.state.units = { player = { name = "Ilsa" } }
    SlashCmdList.FAMULUS("feed test")
    mock.state.units = unitsBefore
    check(#Feed.Shown() == 1 and Feed.Shown()[1].number:GetText() == "13" and sounds() == heard + 1,
        "/fam feed test shows a sample card, with its sound")
    local mira, borin = ns.ChronicleService.SamplePeople()
    local waiting = Feed.Waiting()
    check(#waiting == 8 and waiting[1].count == 2 and waiting[1].chip.text == borin:match("^%S+") .. " and " .. mira:match("^%S+")
        and waiting[4].title == "Offers help" and waiting[4].actions[1].icon == "invite" and waiting[4].actions[2].icon == "chat"
        and waiting[5].actions[1].icon == "wave" and waiting[5].actions[2].icon == "chat" and waiting[5].reaction == nil
        and waiting[6].title == "Up for a group" and waiting[7].title == "Up for The Deadmines, Questing"
        and waiting[7].detail == nil and waiting[7].actions[1].icon == "wave"
        and waiting[8].title == "Would come along" and waiting[8].actions[1].icon == "invite"
        and Feed.deck.count.text:GetText() == "+8",
        "and at once the samples' friends: a boss two of them share, a death, an item, help offered "
        .. "to the player, a friend nearby with the offer of a group, an offer, a readiness and an interest, "
        .. "waiting behind it: " .. tostring(waiting[7] and waiting[7].title))
    local sample = Feed.Shown()[1]
    check(sample.head:IsShown() and sample.head:GetText() == (ns.ChronicleService.Character() or "Ilsa")
        and sample.detail:GetText() == GetRealZoneText() and sample:GetHeight() == 68,
        "the sample card has all three rows: the player's own name, the level, the zone: "
        .. tostring(sample.head:GetText()) .. " / " .. tostring(sample.detail:GetText()))
    -- A long text is cut at the widest band instead of stretching it.
    Feed.Fill(sample, { kind = "boss", chip = { text = "Papa (Borin Ironbeard)" }, title = string.rep("Edwin VanCleef ", 6),
        detail = "The Deadmines" })
    check(sample:GetWidth() == 340 and sample.title:GetWidth() < 340, "the band is at most 340 wide: " .. sample:GetWidth())
    Feed.Fill(sample, { kind = "zone", title = "Arrived" })
    check(sample:GetHeight() == 60 and sample:GetWidth() == 340 and not sample.head:IsShown() and not sample.detail:IsShown(),
        "a short title keeps the 340 by 60 band")
    Feed.Clear()
    forgetProbes()
end
do -- telling the group: challenges and first boss victories go to party chat
    local groupChat = ns.features.groupChat
    mock.Advance(3) -- (lines of earlier tests are out)
    mock.said = {}
    FamulusDB.groupChatTold = nil
    check(groupChat.enabled and mock.CountMessageFilters("CHAT_MSG_PARTY") == 1, "telling the group is on from the start")
    mock.state.group = nil
    Chronicle.Add("achievement", { id = 7, name = "Wanderer", t = time() - 40, probe = true })
    check(#mock.said == 0, "solo, nothing goes to chat")
    mock.state.group = { members = {} }
    mock.state.instanceType = "arena"
    Chronicle.Add("achievement", { id = 7, name = "Wanderer", t = time() - 39, probe = true })
    check(#mock.said == 0, "in an arena nothing goes to chat: the group is strangers")
    mock.state.instanceType = nil
    ns:SetOption("general", "chatOutput", false)
    Chronicle.Add("achievement", { id = 7, name = "Wanderer", t = time() - 41, probe = true })
    ns:SetOption("general", "chatOutput", true)
    check(#mock.said == 1 and mock.said[1].chatType == "PARTY" and mock.said[1].text == "{rt2} Famulus: Challenge completed: Wanderer",
        "in a party a challenge goes to party chat with the marker: " .. tostring(mock.said[1] and mock.said[1].text))
    check(FamulusDB.groupChatTold == true and lastChat():find(ns.L.msg_group_chat_told:format(ns.L.f_groupChat, ns.L.area_chronicle .. " » " .. ns.L.cat_general), 1, true) ~= nil
        and lastChat():find(ns.UI.Colored("accent", "Chronicle » Settings"), 1, true) ~= nil,
        "the first line tells the player once where to switch it off, even with Famulus's chat feedback off")
    local told = #mock.chat
    Chronicle.Add("boss", { name = "Hogger", first = 1, t = time() - 42, probe = true })
    Chronicle.Add("death", { zone = "Nowhere", t = time() - 43, probe = true })
    Chronicle.Add("zone", { zone = "Nowhere", t = time() - 44, probe = true })
    Chronicle.Add("level", { level = 33, who = "Jaina Proudmoore", t = time() - 45, probe = true })
    Chronicle.Add("achievement", { id = 8, name = "Old", t = time() - 3600, probe = true })
    Chronicle.Add("level", { level = 34, t = time() - 50, probe = true })
    mock.Advance(2)
    check(#mock.said == 1, "a boss that clears nothing (a first victory too), a death, a zone, a friend's news, old news and a level-up stay out of chat")
    ns.AliasService.Set("Mira Sturmfeder", "Mimi") -- (aliases are the player's own and never go to chat)
    Chronicle.Add("boss", { name = "Archaedas", instance = "Uldaman", t = time() - 46, probe = true })
    Chronicle.Add("boss", { name = "Mutanus", instance = "Wailing Caverns", with = { "Mira Sturmfeder", "Tom-Realm", "Lysa" }, t = time() - 47, probe = true })
    check(#mock.said == 2 and mock.said[2].text == "{rt2} Famulus: Uldaman cleared. Thanks, everyone!",
        "the last boss clears the instance on every run and thanks the group: " .. tostring(mock.said[2] and mock.said[2].text))
    mock.Advance(1)
    check(#mock.said == 2, "lines go out some time apart")
    mock.Advance(0.6)
    check(#mock.said == 3 and mock.said[3].text == "{rt2} Famulus: Wailing Caverns cleared. Thanks, Mira, Tom and Lysa!",
        "then the next one, thanking the group by first name: " .. tostring(mock.said[3] and mock.said[3].text))
    ns.AliasService.Set("Mira Sturmfeder", nil)
    mock.state.lockdown = true
    Chronicle.Add("achievement", { id = 42, name = "Explorer", t = time() - 48, probe = true })
    mock.Advance(3)
    check(#mock.said == 3, "during chat lockdown the line waits")
    mock.state.lockdown = nil
    mock.Advance(2.1)
    check(#mock.said == 4 and mock.said[4].text == "{rt2} Famulus: Challenge completed: Explorer", "after it, it goes")
    check(#mock.chat == told, "the notice comes only once")
    mock.state.group = { members = { { guid = "Player-1-A", name = "Mira" } } }
    mock.state.lockdown = true
    Chronicle.Add("boss", { name = "Archaedas", instance = "Uldaman", with = { "Mira" }, t = time() - 51, probe = true })
    mock.state.group = { members = { { guid = "Player-1-B", name = "Borin" } } }
    mock.state.lockdown = nil
    mock.Advance(2.1)
    check(#mock.said == 4, "a delayed thank-you never reaches a replacement party of the same size")
    mock.state.group.members[2] = { guid = "Player-1-A", name = "Mira" }
    local recipients = ns.GroupService.PartyKey()
    local members = mock.state.group.members
    members[1], members[2] = members[2], members[1]
    check(recipients and ns.GroupService.PartyKey() == recipients, "reordering the same party preserves its audience")
    members[1].guid = mock.SECRET
    check(not ns.GroupService.PartyKey(), "unreadable party identities cannot authorize a delayed message")
    mock.state.group = { raid = true, members = {} }
    Chronicle.Add("achievement", { id = 9, name = "Raider", t = time() - 49, probe = true })
    mock.Advance(2)
    check(#mock.said == 4, "in a raid nothing goes to chat")
    -- Famulus users see the flame in place of the raid icon; other lines stay as they are.
    check(mock.ChatMessage("CHAT_MSG_PARTY", "{rt2} Famulus: Uldaman cleared") == groupChat.LOGO .. " Famulus: Uldaman cleared"
        and mock.ChatMessage("CHAT_MSG_PARTY", "{rt2} pull now") == "{rt2} pull now",
        "the chat filter puts the flame on Famulus lines only")
    mock.state.group = { members = {} }
    enable("groupChat", false)
    Chronicle.Add("achievement", { id = 10, name = "Quiet", t = time() - 50, probe = true })
    mock.Advance(2)
    check(#mock.said == 4 and mock.CountMessageFilters("CHAT_MSG_PARTY") == 0, "switched off, nothing goes and the filter is gone")
    enable("groupChat")
    mock.state.group = nil
    forgetProbes()
end
do -- the live feed keeps the last three if asked; the same event of several friends shares a card
    local Feed = ns.UI.Feed
    -- Resting: a row, its content faint, its band opaque, its line gone.
    local function rests(card)
        return card.resting and card.slim and card:GetHeight() == 34 and card:GetAlpha() == 1
            and math.abs(card.body:GetAlpha() - Feed.REST) < 0.01 and not card.bar:IsShown()
    end
    Feed.Clear()
    mock.Advance(3)
    check(ns:GetOption("liveFeed", "keep") == "hide" and not Feed.IsKeeping(), "from the start the cards fade out after their time")
    do
        local card = Feed.Show({ kind = "zone", title = "Arrived" }, 2)
        card.scripts.OnEnter(card)
        mock.Advance(0.25)
        check(ns.UI.tip.owner ~= card, "a complete feed title needs no tooltip")
        card.scripts.OnLeave(card)
        card.title.mockTruncated = true
        card.scripts.OnEnter(card)
        mock.Advance(0.25)
        check(ns.UI.tip.owner == card and ns.UI.tip.text:GetText() == "Arrived", "the client decides when to show overflow")
        card.scripts.OnLeave(card)
        card.title.mockTruncated = nil
        check(not ns.UI.tip:IsShown(), "leaving the feed hides its overflow tip")
        check(card.mouseEnabled and not card.react:IsShown(),
            "a live card without actions still accepts right clicks")
        Feed.Show({ kind = "zone", title = "Next" }, 2)
        card.scripts.OnEnter(card)
        mock.Advance(4)
        check(card.held and card.due and card:IsShown() and #Feed.Waiting() == 1,
            "hovering the body holds an expired card even with a pending arrival")
        card.scripts.OnLeave(card)
        mock.Advance(0.5)
        check(card:IsShown() and #Feed.Waiting() == 0 and Feed.Shown()[1].title:GetText() == "Next",
            "leaving resumes the queue and gives the reader a moment")
        mock.Advance(1.7)
        check(not card:IsShown(), "the expired card fades after leaving")
        Feed.Clear()
        card = Feed.Show({ kind = "zone", title = "Returning" }, 2)
        mock.Advance(2.2)
        card.scripts.OnEnter(card)
        mock.Advance(2)
        check(card:IsShown() and card:GetAlpha() == 1, "hovering a fading card restores full opacity")
        Feed.Clear()
        card = Feed.Show({ kind = "zone", title = "Reused" }, 2)
        mock.Advance(3)
        check(not card:IsShown(), "clearing a held card leaves no hover state in the pool")
    end
    do
        local bottom = Feed.Show({ kind = "zone", title = "Oldest" }, 30)
        mock.Advance(2)
        local acted = false
        local middle = Feed.Show({ kind = "level", title = "Reached level 35", chip = { text = "Mira" },
            detail = "Duskwood", number = 35, actions = {
                { icon = "chat", given = function() return false end, give = function() acted = true end },
            } }, 30)
        mock.Advance(2)
        local newest = Feed.Show({ kind = "zone", title = "Newest" }, 30)
        mock.Advance(1)
        local y, below = middle.y, bottom.y
        check(newest.mouseEnabled and middle.mouseEnabled and middle.slim and not middle.detail:IsShown(),
            "both full and compact cards take clicks")
        mock.Click(newest)
        check(not newest.expanded and not newest.slim, "left click leaves a fresh full card alone")
        middle.title.mockTruncated = true
        middle.scripts.OnEnter(middle)
        mock.Advance(0.25)
        middle.title.mockTruncated = nil
        mock.Click(middle)
        mock.Advance(0.2)
        check(bottom.y < below and bottom.y > below - 34 and middle.y == y and middle:GetHeight() > 34,
            "expanding a middle card slides the following row without moving the card")
        mock.Advance(0.3)
        check(Feed.Shown()[2] == middle and middle.detail:IsShown() and middle.detail:GetText() == "Duskwood"
            and middle:GetHeight() == 68 and bottom.y == below - 34 and not ns.UI.tip:IsShown(),
            "the full story replaces the clipped row in place and clears the old tooltip")
        mock.Click(middle.actionButtons[1])
        check(acted and middle.expanded, "the action button acts without collapsing the card")
        mock.Click(bottom)
        mock.Advance(0.5)
        check(bottom.expanded and middle.expanded, "two cards can be open at once")
        mock.Click(middle)
        mock.Advance(0.5)
        check(middle.slim and middle:GetHeight() == 34 and bottom.y == below and bottom.expanded,
            "another click restores the row and its neighbours independently")
        mock.Click(middle, "RightButton")
        mock.Advance(0.5)
        check(not middle:IsShown() and #Feed.Shown() == 2 and Feed.Shown()[1] == newest
            and Feed.Shown()[2] == bottom and bottom.y == y and bottom.expanded,
            "right click removes just the held row and slides its neighbour up")
        mock.Click(bottom, "RightButton")
        check(not bottom:IsShown() and #Feed.Shown() == 1, "expanded rows can be dismissed too")
        newest.scripts.OnEnter(newest)
        Feed.Show({ kind = "zone", title = "Queued" }, 10)
        check(#Feed.Waiting() == 1, "another story waits during hover")
        mock.state.shift = true
        mock.Click(newest, "RightButton")
        mock.state.shift = nil
        mock.Advance(2)
        check(#Feed.Shown() == 0 and #Feed.Waiting() == 0 and not Feed.deck.count:IsShown()
            and Feed.widget:IsShown(), "shift-right-click clears all cards and the queue but keeps the bar")
        local found = false
        for i = 1, 3 do
            local reused = Feed.Show({ kind = "zone", title = "Fresh" }, 10)
            if reused == bottom then
                found = true
                check(not reused.expanded and reused.mouseEnabled and not reused.slim,
                    "the previously expanded card starts fresh when reused")
            end
            mock.Advance(2)
        end
        check(found, "the feed reused the expanded card")
        Feed.Show({ kind = "zone", title = "Fourth" }, 10)
        Feed.Show({ kind = "zone", title = "Waiting" }, 10)
        check(#Feed.Shown() == 3 and #Feed.Waiting() == 1, "the next arrival already has a timer")
        mock.state.shift = true
        mock.Click(Feed.Shown()[2], "RightButton")
        mock.state.shift = nil
        mock.Advance(2)
        check(#Feed.Shown() == 0 and #Feed.Waiting() == 0, "clearing from a compact row cancels scheduled arrivals")
    end
    ns:SetOption("liveFeed", "keep", "always")
    check(Feed.IsKeeping() == 3, "asked for, the last three stay")
    Chronicle.Add("level", { level = 30, who = "Jaina Proudmoore", t = time() - 40, probe = true })
    local first = Feed.Shown()[1]
    mock.Advance(7.6)
    check(#Feed.Shown() == 1 and first:IsShown() and rests(first),
        "past its time a kept card rests as a row: its content fainter, its band opaque, without its line")
    first.detail.mockTruncated = true
    first.scripts.OnEnter(first)
    mock.Advance(0.25)
    check(ns.UI.tip.owner ~= first, "a hidden detail never triggers a tooltip on a slim row")
    first.scripts.OnLeave(first)
    first.detail.mockTruncated = nil
    first.title.mockTruncated = true
    first.scripts.OnEnter(first)
    mock.Advance(0.25)
    check(ns.UI.tip.owner == first and ns.UI.tip.text:GetText() == first.title:GetText(), "read a clipped slim title on hover")
    first.title.mockTruncated = nil
    mock.Click(first)
    mock.Advance(0.5)
    check(first.resting and first.expanded and not first.slim and not first.bar:IsShown(),
        "opening the first resting row does not restart its timer")
    mock.Click(first)
    mock.Advance(0.5)
    local fullTitleWidth = first.title:GetWidth()
    for level = 31, 34 do
        Chronicle.Add("level", { level = level, who = "Jaina Proudmoore", t = time() - 10 - level, probe = true })
    end
    check(Feed.deck.count.mockPoint[1] == "RIGHT" and first.title:GetWidth() < fullTitleWidth,
        "queue count reserves space before the actions of a held row")
    first.scripts.OnLeave(first)
    mock.Advance(4.3)
    check(#Feed.Shown() == 3 and #Feed.Waiting() == 0 and Feed.Shown()[1].number:GetText() == "34"
        and Feed.Shown()[3].number:GetText() == "32", "kept or not, a fourth card pushes the oldest out")
    local row = Feed.Shown()[2]
    check(row.slim and row.head:IsShown() and row.head:GetText() == "Jaina Proudmoore" and row.sep:IsShown()
        and not row.headDot:IsShown() and row.number:IsShown() and not row.badge:IsShown(),
        "a friend's row names them, a dot, then what happened")
    mock.Advance(8)
    local resting = 0
    for _, card in ipairs(Feed.Shown()) do
        resting = resting + (card:IsShown() and rests(card) and 1 or 0)
    end
    check(#Feed.Shown() == 3 and resting == 3, "and the three stay on screen, resting")
    local given = false
    Feed.Show({ kind = "level", chip = { text = "Jaina Proudmoore" }, title = "Reached level 35", number = 35,
        reaction = { icon = "cheer", given = function() return given end, give = function() given = true end } }, 4)
    local reacted = Feed.Shown()[1]
    reacted.react.scripts.OnClick(reacted.react)
    mock.Advance(2)
    check(given and Feed.Shown()[1] == reacted and reacted:IsShown() and reacted:GetAlpha() == 1,
        "kept, a card stays after a reaction, its button lit")
    mock.Advance(3)
    check(rests(reacted), "(it rests once its time is up)")
    reacted.react.scripts.OnEnter(reacted.react)
    check(reacted.body:GetAlpha() == 1 and reacted.react:GetWidth() == 24, "the mouse on its button brings a resting row up")
    reacted.react.scripts.OnLeave(reacted.react)
    mock.Advance(0.6)
    check(rests(reacted) and #Feed.Shown() == 3, "and it rests again once the mouse has left")
    SlashCmdList.FAMULUS("feed")
    check(Feed.IsMoving() and Feed.mover:GetHeight() >= 68 + 2 * 34, "the mark to move the feed shows the room three cards take")
    local three = Feed.mover:GetHeight()
    local anchor = Feed.mover:GetParent()
    local function clampedBelow()
        return anchor.mockClamp and anchor:GetHeight() - anchor.mockClamp[4]
    end
    check(clampedBelow() == three, "the screen keeps the room the kept cards take, not just the anchor")
    ns:SetOption("liveFeed", "count", 2)
    check(Feed.IsKeeping() == 2 and Feed.mover:GetHeight() == three - 34 - 6 and clampedBelow() == three - 34 - 6,
        "with two to keep, the mark and the room kept on screen shrink to what two cards take")
    mock.Advance(0.6)
    check(#Feed.Shown() == 2 and Feed.Shown()[1] == reacted, "and the oldest kept card goes")
    SlashCmdList.FAMULUS("feed")
    ns:SetOption("liveFeed", "keep", "delayed")
    mock.Advance(29)
    check(#Feed.Shown() == 2 and rests(Feed.Shown()[1]), "delayed, the resting rows stay a while longer")
    reacted.scripts.OnEnter(reacted)
    check(reacted.body:GetAlpha() == 1, "the whole resting row brightens on hover")
    reacted.react.scripts.OnEnter(reacted.react)
    reacted.scripts.OnLeave(reacted)
    mock.Advance(1.6)
    check(#Feed.Shown() == 1 and Feed.Shown()[1] == reacted, "then they fade, but not while the mouse is on one")
    reacted.react.scripts.OnLeave(reacted.react)
    reacted.scripts.OnEnter(reacted)
    mock.Advance(2.2)
    check(reacted:IsShown() and reacted.body:GetAlpha() == 1, "moving back from an action keeps the expired row bright")
    reacted.scripts.OnLeave(reacted)
    mock.Advance(2.2)
    check(#Feed.Shown() == 0, "which goes once the mouse has left")
    ns:SetOption("liveFeed", "count", 3)
    ns:SetOption("liveFeed", "keep", "hide")
    mock.Advance(0.6)
    check(#Feed.Shown() == 0 and not Feed.IsKeeping() and Feed.mover:GetHeight() == 60
        and Feed.mover:GetParent().mockClamp[4] == -36, "the anchor keeps room for the toolbar when resting cards go")

    -- The same event of several friends at once shares a card.
    local friends = { "Jaina Proudmoore", "Thrall Doomhammer", "Varian Wrynn", "Tyrande Whisperwind", "Malfurion Stormrage" }
    for index, who in ipairs(friends) do
        Chronicle.Add("boss", { id = 7, name = "Hogger", first = 1, zone = "Elwynn Forest", who = who, t = time() - 50 - index, probe = true })
    end
    local bundle = Feed.Shown()[1]
    check(#Feed.Shown() == 1 and #Feed.Waiting() == 0 and bundle.badge:IsShown() and bundle.badgeText:GetText() == "5"
        and bundle.head:GetText() == "Jaina, Thrall and 3 more" and bundle.detail:GetText() == "Elwynn Forest"
        and not bundle.react:IsShown(),
        "the same boss of several friends at once shares one card: who in its head, how many in the crest's corner, "
        .. "the place below: " .. tostring(bundle.head:GetText()) .. " / " .. tostring(bundle.detail:GetText()))
    mock.Advance(0.5)
    Chronicle.Add("level", { level = 36, who = "Jaina Proudmoore", t = time() - 60, probe = true })
    Chronicle.Add("death", { zone = "Duskwood", who = "Thrall Doomhammer", t = time() - 61, probe = true })
    Chronicle.Add("death", { zone = "Duskwood", who = "Varian Wrynn", t = time() - 62, probe = true })
    Chronicle.Add("death", { zone = "Westfall", who = "Tyrande Whisperwind", t = time() - 63, probe = true })
    check(#Feed.Waiting() == 3 and Feed.Waiting()[2].count == 2 and Feed.Waiting()[2].chip.text == "Thrall and Varian",
        "a story that waits takes in the same event of others too; another place is another event")
    ns:SetOption("liveFeed", "own", true)
    Chronicle.Add("death", { zone = "Duskwood", t = time() - 64, probe = true })
    check(#Feed.Waiting() == 4, "the player's own events keep a card of their own")
    ns:SetOption("liveFeed", "own", false)
    Feed.Clear()
    mock.Advance(3)
    Chronicle.Add("boss", { id = 8, name = "Edwin VanCleef", first = 1, who = "Jaina Proudmoore", t = time() - 70, probe = true })
    mock.Advance(6.2)
    Chronicle.Add("boss", { id = 8, name = "Edwin VanCleef", first = 1, who = "Thrall Doomhammer", t = time() - 71, probe = true })
    check(#Feed.Shown() == 2 and not Feed.Shown()[1].badge:IsShown(), "seconds later, the same event is news of its own")
    Feed.Clear()
    Chronicle.Add("boss", { id = 8, name = "Edwin VanCleef", instance = "The Deadmines", who = "Varian Wrynn", t = time() - 72, probe = true })
    Chronicle.Add("boss", { id = 9, name = "Mr. Smite", who = "Varian Wrynn", t = time() - 73, probe = true })
    check(#Feed.Shown() == 0 and #Feed.Waiting() == 0, "a boss defeated again, a clear too, stays in the book and off screen")
    ns:SetOption("liveFeed", "own", true)
    Chronicle.Add("boss", { id = 8, name = "Edwin VanCleef", instance = "The Deadmines", firstEver = 1, t = time() - 75, probe = true })
    ns:SetOption("liveFeed", "own", false)
    check(#Feed.Shown() == 1, "a first clear the server counted comes")
    Feed.Clear()
    ns:SetOption("liveFeed", "bosses", "cleared")
    Chronicle.Add("boss", { id = 9, name = "Mr. Smite", first = 1, who = "Varian Wrynn", t = time() - 76, probe = true })
    Chronicle.Add("boss", { id = 8, name = "Edwin VanCleef", instance = "The Deadmines", who = "Thrall Doomhammer", t = time() - 77, probe = true })
    check(#Feed.Shown() == 1 and #Feed.Waiting() == 0, "set to clears, only the last boss of an instance comes, a first or not")
    Feed.Clear()
    ns:SetOption("liveFeed", "bosses", "all")
    Chronicle.Add("boss", { id = 9, name = "Mr. Smite", who = "Varian Wrynn", t = time() - 78, probe = true })
    check(#Feed.Shown() == 1, "set to every kill, a boss defeated again comes too")
    ns:SetOption("liveFeed", "bosses", "first")
    Feed.Clear()
    forgetProbes()
end
do -- sample entries for looking at the book
    local count = #Chronicle.Entries()
    SlashCmdList.FAMULUS("chronicle demo")
    SlashCmdList.FAMULUS("chronicle demo")
    local entries, sorted, texts = Chronicle.Entries(), true, true
    for index, entry in ipairs(entries) do
        sorted = sorted and (index == 1 or entries[index - 1].t <= entry.t)
        local title = Chronicle.Text(entry)
        texts = texts and type(title) == "string" and title ~= "" and not title:find("c_", 1, true)
    end
    check(#entries > count + 10 and sorted and texts, "/fam chronicle demo writes sample entries, once, in order, each a sentence")
    check(#Chronicle.OwnSince(0, 100) == #Chronicle.OwnSince(0, 100) and (function()
        for _, entry in ipairs(Chronicle.OwnSince(0, 100)) do
            if entry.demo then
                return false
            end
        end
        return true
    end)(), "sample entries are not passed on to friends")
    Chronicle.Stats("Real Friend", { level = 12, numbers = { [60] = 1 } })
    local profiles = Chronicle.StatsNames()
    local mira = Chronicle.Stats("Mira Stormfeather")
    check(#profiles >= 4 and mira and mira.demo and mira.level == 40 and mira.numbers[60] ~= nil,
        "the friends have sample stats with their numbers")
    local lysa = 0
    for _, entry in ipairs(Chronicle.Entries()) do
        lysa = lysa + (entry.who == "Lysa Morningdew" and 1 or 0)
    end
    check(lysa >= 3, "and a third friend tells some of the story")
    check(Chronicle.Class("Mira Stormfeather") == "MAGE" and Chronicle.Class("Borin Ironbeard") == "WARRIOR"
        and Chronicle.Class("Lysa Morningdew") == "PRIEST", "the sample friends come with their classes")
    local received, given = 0, nil
    for _, entry in ipairs(Chronicle.Entries()) do
        received = received + #Chronicle.Reactions(entry)
        given = given or (entry.mine and entry)
    end
    check(received >= 3 and given and given.who == "Borin Ironbeard" and not Chronicle.ReactionUntold(given),
        "friends reacted to some sample events, and the player to one of Borin's, which is never sent")
    SlashCmdList.FAMULUS("chronicle demo clear")
    check(#Chronicle.Entries() == count, "/fam chronicle demo clear removes them and nothing else")
    check(Chronicle.Class("Mira Stormfeather") == nil, "and their classes")
    check(#Chronicle.StatsNames() == 1 and Chronicle.Stats("Real Friend"), "and only the sample stats")
    FamulusDB.chronicle.stats = nil
end
enable("ownJourney", false)
mock.Fire("PLAYER_LEVEL_UP", 14)
check(#Chronicle.Entries() == 5 and ns:CountRegisteredEvents() == eventsBeforeChronicle, "switched off, it hears nothing")

-- Friends: level-ups seen on the friends list.
local friend = { name = "Jaina Proudmoore", level = 19, area = "Duskwood", guid = "Player-1-FRIEND", connected = true, className = "Mage" }
setState({ friends = { friend } })
enable("friends")
mock.Fire("FRIENDLIST_UPDATE")
check(#Chronicle.Entries() == 5 and Chronicle.FriendLevel("Player-1-FRIEND") == 19, "a friend seen for the first time is only remembered")
friend.level = 20
mock.Fire("FRIENDLIST_UPDATE")
mock.Fire("FRIENDLIST_UPDATE")
local friendEntry = Chronicle.Entries()[6]
check(#Chronicle.Entries() == 6 and friendEntry.who == "Jaina Proudmoore" and not Chronicle.IsOwn(friendEntry)
    and Chronicle.Text(friendEntry) == "Jaina Proudmoore reaches level 20", "their level-up is written once")
check(Chronicle.Class("Jaina Proudmoore") == "MAGE" and ns.SocialService.ClassFromName("Warrior") == "WARRIOR"
    and ns.SocialService.ClassFromName("Nobody") == nil, "the friends list tells their class along with it, in the client's language")
friend.connected, friend.level = false, 0
mock.Fire("FRIENDLIST_UPDATE")
check(#Chronicle.Entries() == 6 and Chronicle.FriendLevel("Player-1-FRIEND") == 20, "a friend going offline changes nothing")
ns.AliasService.Set("Jaina Proudmoore", "Anna")
check(Chronicle.Text(friendEntry) == "Anna (Jaina Proudmoore) reaches level 20" and select(2, Chronicle.Text(friendEntry)) == "in Duskwood"
    and Chronicle.Label(friendEntry) == "Anna (Jaina Proudmoore)",
    "a friend appears under the alias, the character name in brackets behind it")
ns:SetOption("general", "chronicleNames", false)
check(Chronicle.Text(friendEntry) == "Anna reaches level 20" and select(2, Chronicle.Text(friendEntry)) == "in Duskwood"
    and Chronicle.Label(friendEntry) == "Anna", "switched off, the alias stands alone")
ns:SetOption("general", "chronicleNames", true)
ns.AliasService.Set("Jaina Proudmoore", "jaina")
check(Chronicle.Label(friendEntry) == "Jaina Proudmoore", "an alias that is the first name does not stand twice: " .. Chronicle.Label(friendEntry))
ns.AliasService.Set("Jaina Proudmoore", nil)
check(Chronicle.Label(friendEntry) == "Jaina Proudmoore", "without an alias, the name alone")
enable("friends", false)
local chronicleBeforeSharing = {}
for i, entry in ipairs(Chronicle.Entries()) do
    chronicleBeforeSharing[i] = entry
end
FamulusDB.chronicle.entries = {}
-- Sharing: friends who use the addon exchange milestones and statistics.
local sharing = ns.features.sharing
local jaina = { name = "Jaina Proudmoore", level = 20, area = "Duskwood", guid = "Player-1-FRIEND", connected = true }
setState({ friends = { jaina }, zone = "Westfall", level = 13, units = { player = { name = "Boris", surname = "Bloom" } },
    statistics = { [60] = "12", [107] = "3,456", [98] = "210", [932] = "7", [999] = "5" } })
mock.sent = {}
local eventsBeforeSharing = ns:CountRegisteredEvents()
enable("ownJourney")
enable("sharing")
mock.Advance(1)
check(#mock.sent == 1 and mock.sent[1].text == "1~H~0" and mock.sent[1].chatType == "WHISPER" and mock.sent[1].target == "Jaina Proudmoore",
    "switched on, it greets the friends who are online, by whisper")
mock.Advance(3)
check(sharing.ticker == nil, "the queue's ticker stops when nothing waits")
local sharedNow = time()
mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~E~" .. sharedNow .. "~level~level=40", "WHISPER", "Some Stranger")
mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~E~" .. sharedNow .. "~level~level=40", "GUILD", "Jaina Proudmoore")
mock.Fire("CHAT_MSG_ADDON", "OtherAddon", "1~E~" .. sharedNow .. "~level~level=40", "WHISPER", "Jaina Proudmoore")
check(#Chronicle.Entries() == 0, "nothing is accepted from strangers, other channels or other addons")
mock.sent = {}
mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~E~" .. sharedNow .. "~death~level=20;zone=Dusk|cffwood;gold=9", "WHISPER", "Jaina-Proudmoore")
local theirs = Chronicle.Entries()[1]
check(theirs and theirs.who == "Jaina Proudmoore" and theirs.k == "death" and theirs.level == 20 and theirs.gold == nil
    and not theirs.zone:find("|", 1, true), "a friend's entry is taken in: known fields only, escape codes removed")
check(Chronicle.Text(theirs):find("Jaina Proudmoore has fallen in", 1, true) ~= nil, "and names the friend")
do
    local card = ns.UI.Feed.Shown()[1]
    check(card and card:IsShown() and card.head:GetText() == "Jaina Proudmoore" and card.title:GetText() == "Fallen"
        and card.detail:GetText() == theirs.zone .. "  ·  at level 20" and card:GetHeight() == 68,
        "fresh news of a friend appears as a card on screen: who above, what, and where below, in a band of three rows: "
        .. tostring(card and card.title:GetText()) .. " / " .. tostring(card and card.detail:GetText()))
end
mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~E~" .. sharedNow .. "~death~level=20;zone=Duskwood", "WHISPER", "Jaina Proudmoore")
check(#Chronicle.Entries() == 1, "the same news twice is written once")
mock.Advance(1)
check(#mock.sent == 1 and mock.sent[1].text == "1~H~" .. sharedNow, "a first contact is greeted back, with how far their news reaches")
mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~S~20~60=12;107=3456;bad=1~PRIEST", "WHISPER", "Jaina Proudmoore")
local told = Chronicle.Stats("Jaina Proudmoore")
check(told and told.level == 20 and told.numbers[60] == 12 and told.numbers[107] == 3456, "their statistics become their stats")
check(Chronicle.Class("Jaina Proudmoore") == "PRIEST", "and their class is remembered")
mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~S~20~60=12~Mage|cff", "WHISPER", "Jaina Proudmoore")
mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~S~20~60=12", "WHISPER", "Jaina Proudmoore")
check(Chronicle.Class("Jaina Proudmoore") == "PRIEST" and Chronicle.Stats("Jaina Proudmoore").level == 20,
    "a class that is none, or none at all from an older version, changes nothing")

-- Own milestones go out to linked friends; a greeting is answered.
mock.sent = {}
mock.Fire("PLAYER_LEVEL_UP", 14)
mock.Advance(1)
check(#mock.sent == 1 and mock.sent[1].text:find("^1~E~%d+~level~level=14;zone=Westfall$") ~= nil, "an own milestone is sent to linked friends: " .. tostring(mock.sent[1] and mock.sent[1].text))
mock.Advance(3)
check(#mock.sent == 1, "the statistics wait until the game has counted the event")
mock.Advance(2)
check(#mock.sent == 2 and mock.sent[2].text == "1~S~13~107=3456;60=12;932=7;98=210~WARRIOR",
    "a moment later the own statistics follow it: " .. tostring(mock.sent[2] and mock.sent[2].text))
mock.sent = {}
mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~H~0", "WHISPER", "Jaina Proudmoore")
mock.Advance(2)
check(#mock.sent == 2 and mock.sent[1].text:find("~level~", 1, true) and mock.sent[2].text == "1~S~13~107=3456;60=12;932=7;98=210~WARRIOR",
    "a greeting is answered with what they missed and the own statistics: " .. tostring(mock.sent[2] and mock.sent[2].text))
mock.sent = {}
setState({ friends = { jaina }, zone = "Westfall", level = 13, lockdown = true })
mock.Fire("PLAYER_DEAD")
mock.Advance(2)
check(#mock.sent == 0, "during a boss fight nothing is sent")
-- The game has counted the death by the time the statistics follow.
setState({ friends = { jaina }, zone = "Westfall", level = 13, statistics = { [60] = "13", [107] = "3,456", [98] = "210", [932] = "7" } })
mock.Advance(1)
check(#mock.sent == 1 and mock.sent[1].text:find("~death~", 1, true) ~= nil, "it goes out afterwards")
mock.sent = {}
mock.state.zone = "Redridge Mountains"
mock.Fire("ZONE_CHANGED_NEW_AREA")
mock.Advance(5)
check(#mock.sent == 2 and mock.sent[1].text:find("~zone~", 1, true) ~= nil and mock.sent[2].text == "1~S~13~107=3456;60=13;932=7;98=210~WARRIOR",
    "the statistics follow the death with the new count, once for events in a row: " .. tostring(mock.sent[2] and mock.sent[2].text))
mock.state.zone = "Westfall"
mock.sent = {}
jaina.connected = false
mock.Fire("FRIENDLIST_UPDATE")
mock.Fire("BOSS_KILL", 5, "Hogger")
mock.Advance(1)
check(#mock.sent == 0, "a friend who went offline gets no whisper")

-- Reactions: a click on a friend's card gives one, which goes to them while
-- they are online; one to someone offline waits for their next hello.
check(sharing:Get("reactions") == true, "reactions are on with sharing")
check(Chronicle.Reaction(theirs) == "sad" and Chronicle.REACTIONS.level == "cheer" and Chronicle.REACTIONS.boss == "strong"
    and Chronicle.REACTIONS.skill == "clap" and Chronicle.REACTIONS.item == "cheer" and Chronicle.REACTIONS.zone == nil,
    "each kind has its reaction; arriving in a zone has none")
do -- the sets to choose from: the default first, every picture there, no cheering at a death
    local ok = true
    for kind, set in pairs(Chronicle.REACTION_SETS) do
        ok = ok and set[1] == Chronicle.REACTIONS[kind] and #set >= 2 and #set <= 4
        for _, reaction in ipairs(set) do
            ok = ok and ns.UI.media[reaction] ~= nil and Chronicle.IsReaction(reaction, kind)
                and ns.L["c_reaction_" .. reaction] ~= nil and ns.L["c_reacted_" .. reaction] ~= nil
        end
    end
    check(ok, "every kind's set starts with its default, has two to four, and each has a picture and its texts")
    local death = Chronicle.REACTION_SETS.death
    local cheering = false
    for _, reaction in ipairs(death) do
        cheering = cheering or reaction == "cheer" or reaction == "clap" or reaction == "fire"
    end
    check(not cheering and Chronicle.IsReaction("heart", "death") and not Chronicle.IsReaction("cheer", "death")
        and Chronicle.ReactionChoices(theirs) == death, "a death gets comfort and courage, no cheering or applause")
    -- Received to own entries: each person once (their newest), the most given
    -- first, a tie in the order of the set, an unknown reaction as the default.
    local groups = Chronicle.ReactionGroups({ { k = "level", r = { Ann = "clap", Bob = "cheer" } } })
    check(#groups == 2 and groups[1].reaction == "cheer" and groups[2].reaction == "clap",
        "a tie goes in the order of the kind's set")
    groups = Chronicle.ReactionGroups({
        { k = "level", r = { Ann = "clap", Bob = "clap" } },
        { k = "level", r = { Ann = "cheer", Cid = "fireworks", Dan = "cheer" } },
    })
    check(#groups == 2 and groups[1].reaction == "cheer" and table.concat(groups[1].names, ",") == "Cid,Dan"
        and groups[2].reaction == "clap" and table.concat(groups[2].names, ",") == "Ann,Bob",
        "counted once per person, their newest; one this version does not know counts as the default")
end
check(Chronicle.Reaction({ k = "friendLevel", who = "Jaina Proudmoore", t = 1 }) == nil and Chronicle.Reaction({ k = "level", t = 1 }) == nil,
    "neither a level seen on the friends list nor one of the player's own can be reacted to")
Chronicle.React(theirs, true)
mock.Advance(3)
check(theirs.mine == "sad" and Chronicle.ReactionUntold(theirs) and #mock.sent == 0,
    "a reaction to a friend who is offline is kept, untold")
jaina.connected = true -- she comes back
mock.Fire("FRIENDLIST_UPDATE")
mock.Advance(1)
mock.sent = {}
mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~H~" .. time(), "WHISPER", "Jaina Proudmoore")
mock.Advance(2)
do
    local told
    for _, message in ipairs(mock.sent) do
        told = told or (message.target == "Jaina Proudmoore" and message.text == "1~X~" .. sharedNow .. "~death~sad~")
    end
    check(told and theirs.told == "sad" and not Chronicle.ReactionUntold(theirs),
        "at her hello it goes out, and counts as told")
end
mock.sent = {}
Chronicle.React(theirs, false)
mock.Advance(1)
Chronicle.React(theirs, true)
mock.Advance(3)
check(#mock.sent == 0, "taken back and given again within two seconds, nothing goes out")
Chronicle.React(theirs, "heart")
mock.Advance(3)
check(theirs.mine == "heart" and #mock.sent == 1 and mock.sent[1].text == "1~X~" .. sharedNow .. "~death~heart~",
    "another of the set replaces the one given, and goes out: " .. tostring(mock.sent[1] and mock.sent[1].text))
mock.sent = {}
Chronicle.React(theirs, "cheer")
check(theirs.mine == "heart", "one not of the kind's set is not given")
Chronicle.React(theirs, true)
mock.Advance(3)
check(theirs.mine == "sad" and #mock.sent == 1, "the default again replaces it as well")
mock.sent = {}
Chronicle.React(theirs, false)
mock.Advance(1)
check(#mock.sent == 0, "a click goes out two seconds later")
mock.Advance(2)
check(#mock.sent == 1 and mock.sent[1].text == "1~X~" .. sharedNow .. "~death~~" and theirs.told == nil and theirs.mine == nil,
    "taking it back tells her so, at once while she is online: " .. tostring(mock.sent[1] and mock.sent[1].text))
do -- two entries of one second are told apart
    mock.sent = {}
    local mining = { who = "Jaina Proudmoore", skill = 186, name = "Mining", rank = 150, t = sharedNow - 5 }
    Chronicle.Add("skill", mining)
    Chronicle.React(mining, true)
    mock.Advance(3)
    check(#mock.sent == 1 and mock.sent[1].text == "1~X~" .. (sharedNow - 5) .. "~skill~clap~rank=150;skill=186",
        "a reaction names what tells the entry apart: " .. tostring(mock.sent[1] and mock.sent[1].text))
end

-- Received: a friend's reaction to one of the player's own entries.
do
    local ownLevel
    for _, entry in ipairs(Chronicle.Entries()) do
        if entry.k == "level" and not entry.who and entry.level == 14 then
            ownLevel = entry
        end
    end
    local function react(text, sender)
        mock.Fire("CHAT_MSG_ADDON", "Famulus", text, "WHISPER", sender or "Jaina Proudmoore")
    end
    local at = ownLevel and ownLevel.t or 0
    ns.UI.Feed.Clear()
    react("1~X~" .. at .. "~level~cheer~")
    check(ownLevel and ownLevel.r and ownLevel.r["Jaina Proudmoore"] == "cheer" and Chronicle.Reactions(ownLevel)[1] == "Jaina Proudmoore",
        "a friend's reaction to an own entry is kept with it, by name")
    local card = ns.UI.Feed.Shown()[1]
    check(card and card.head:GetText() == "Jaina Proudmoore" and card.title:GetText() == "Celebrates with you"
        and card.detail:GetText():find("Reached level 14", 1, true) == 1
        and card.icon:IsShown() and not card.react:IsShown(), "and appears on screen: who, and to what; a reaction cannot be reacted to")
    react("1~X~" .. at .. "~level~cheer~", "Some Stranger")
    react("1~X~" .. (at + 1) .. "~level~cheer~")
    react("1~X~" .. at .. "~zone~cheer~")
    check(#Chronicle.Reactions(ownLevel) == 1, "not from strangers, not to an entry that is not there, not to a kind without reactions")
    react("1~X~" .. at .. "~level~fireworks~")
    check(ownLevel.r["Jaina Proudmoore"] == "cheer", "a reaction this version does not know counts as the kind's own")
    react("1~X~" .. at .. "~level~clap~")
    check(ownLevel.r["Jaina Proudmoore"] == "clap", "another of the kind's set is kept as it is")
    react("1~X~" .. at .. "~level~sad~")
    check(ownLevel.r["Jaina Proudmoore"] == "cheer", "one not of the kind's set counts as the kind's own")
    react("1~X~" .. at .. "~level~help~")
    check(ownLevel.r["Jaina Proudmoore"] == "cheer", "help offered to a level-up counts as the kind's own: help is for a death")
    check(#ns.UI.Feed.Shown() == 1 and ownLevel.heard and ownLevel.heard["Jaina Proudmoore"],
        "a reaction changed to another is not news again: one card on screen for her")
    react("1~X~" .. at .. "~level~~")
    check(ownLevel.r == nil, "taken back, it is gone")
    react("1~X~" .. at .. "~level~clap~")
    check(ownLevel.r["Jaina Proudmoore"] == "clap" and #ns.UI.Feed.Shown() == 1,
        "taken back and given again, it is kept but not shown again")
    Chronicle.Receive(at, "level", {}, "Mira Stormfeather", "cheer") -- (not online here: straight in)
    card = ns.UI.Feed.Shown()[1]
    check(#ns.UI.Feed.Shown() == 1 and card.head:GetText() == "Jaina and Mira" and card.title:GetText() == "Celebrate with you"
        and card.detail:GetText():find("Reached level 14", 1, true) == 1,
        "another friend's same reaction to it joins the card, in the plural: " .. card.head:GetText() .. " / " .. card.title:GetText())
    Chronicle.Receive(at, "level", {}, "Lysa Morningdew", "strong")
    mock.Advance(1.5) -- (the new card waits its turn behind the one on top)
    check(#ns.UI.Feed.Shown() == 2, "another reaction to it is a card of its own: " .. #ns.UI.Feed.Shown())
    react("1~X~" .. at .. "~level~~")
    Chronicle.Receive(at, "level", {}, "Mira Stormfeather", nil)
    Chronicle.Receive(at, "level", {}, "Lysa Morningdew", nil)
    ns:SetOption("sharing", "reactions", false)
    react("1~X~" .. at .. "~level~cheer~")
    check(ownLevel.r == nil, "with reactions switched off, none is taken")
    ns:SetOption("sharing", "reactions", true)
    -- Two own entries of one second: the reaction finds the one it names.
    local tailoring = { skill = 197, name = "Tailoring", rank = 75, t = at - 2 }
    local mining = { skill = 186, name = "Mining", rank = 75, t = at - 2 }
    Chronicle.Add("skill", tailoring)
    Chronicle.Add("skill", mining)
    react("1~X~" .. (at - 2) .. "~skill~clap~rank=75;skill=186")
    check(mining.r and mining.r["Jaina Proudmoore"] == "clap" and tailoring.r == nil, "of two entries in one second, the one named")
    mock.Advance(10)
    -- Help offered after an own death: its card has a button that opens a
    -- whisper to answer, and stays after the click.
    ns.UI.Feed.Clear()
    local stale = { zone = "Westfall", level = 14, t = time() - 3600 }
    Chronicle.Add("death", stale)
    react("1~X~" .. stale.t .. "~death~help~")
    check(stale.r and stale.r["Jaina Proudmoore"] == "help" and #ns.UI.Feed.Shown() == 0,
        "help offered to a death an hour ago is kept, but brings no card: it is no offer any more")
    local death = { zone = "Duskwood", level = 14, t = time() - 5 }
    Chronicle.Add("death", death)
    react("1~X~" .. death.t .. "~death~help~")
    card = ns.UI.Feed.Shown()[1]
    check(death.r and death.r["Jaina Proudmoore"] == "help" and card and card.title:GetText() == "Offers help"
        and card.actionButtons[1].reactionIcon == "invite" and card.actionButtons[2].reactionIcon == "chat"
        and card.actionButtons[2]:IsShown() and not card.react:IsShown(),
        "help offered after an own death is kept and shown, with two answers: invite her, or whisper")
    react("1~X~" .. death.t .. "~death~help~")
    check(#ns.UI.Feed.Shown() == 1 and ns.UI.Feed.Shown()[1] == card,
        "a repeated help message does not announce the same offer again")
    local whispers = mock.count("ChatFrameUtil.SendTell")
    card.actionButtons[2].scripts.OnClick(card.actionButtons[2])
    check(mock.count("ChatFrameUtil.SendTell") == whispers + 1 and mock.calls[#mock.calls][2] == "Jaina Proudmoore"
        and not card.closing, "the whisper opens, and the card stays")
    card.actionButtons[1].scripts.OnEnter(card.actionButtons[1])
    check(ns.UI.tip:IsShown() and ns.UI.tip.text:GetText() == "Invite to group", "the invite names itself under the mouse")
    card.actionButtons[1].scripts.OnClick(card.actionButtons[1])
    check(mock.count("C_PartyInfo.InviteUnit") == 1 and mock.calls[#mock.calls][2] == "Jaina Proudmoore"
        and card.closing and card.actionButtons[1].ground.fill.token == "accentDeep",
        "an invite goes to her, the button lights up and the card goes")
    ns.UI.Feed.Clear()
    mock.state.group = { members = {} }
    local again = { zone = "Duskwood", level = 14, t = time() - 6 }
    Chronicle.Add("death", again)
    react("1~X~" .. again.t .. "~death~help~")
    card = ns.UI.Feed.Shown()[1]
    check(card and card.actionButtons[1].reactionIcon == "chat" and not card.actionButtons[2]:IsShown(),
        "in a group the player does not lead, no invite: only the whisper")
    mock.state.group.leader = true
    check(ns.GroupService.CanInvite(), "leading it, the player may invite")
    mock.state.group = nil
    local groups = Chronicle.ReactionGroups({ death })
    check(#groups == 1 and groups[1].reaction == "help", "the death's card in the book shows the help offered")
    ns.UI.Feed.Clear()
    mock.Advance(10)
    mock.sent = {}
end
jaina.connected = true

-- What comes in is checked: an entry keeps the time its friend wrote, one from
-- the future is not taken, a number is digits only, and a level-up is told once.
do
    local Feed = ns.UI.Feed
    local entriesBefore, statsBefore = FamulusDB.chronicle.entries, Chronicle.Stats("Jaina Proudmoore")
    FamulusDB.chronicle.entries = {}
    Feed.Clear()
    local function tell(text)
        mock.Fire("CHAT_MSG_ADDON", "Famulus", text, "WHISPER", "Jaina Proudmoore")
    end
    local function cards()
        return #Feed.Shown() + #Feed.Waiting()
    end

    -- A new friend's history: older than any limit, and not news.
    local now = time()
    local old = now - 100 * 86400
    tell("1~E~" .. old .. "~level~level=5;zone=Elwynn Forest")
    tell("1~E~" .. (old + 3600) .. "~level~level=6;zone=Elwynn Forest")
    local entries = Chronicle.Entries()
    check(#entries == 2 and entries[1].t == old and entries[1].level == 5 and entries[2].t == old + 3600 and entries[2].level == 6,
        "old news of a friend keeps its own time, every entry of it")
    check(cards() == 0, "and is not announced as new")
    tell("1~E~" .. old .. "~level~level=5;zone=Elwynn Forest")
    check(#Chronicle.Entries() == 2, "arriving again, it is known")

    -- Her clock runs an hour ahead of this one.
    local ahead = now + 3600
    tell("1~E~" .. ahead .. "~death~level=20;zone=Duskwood")
    check(#Chronicle.Entries() == 2 and Chronicle.NewestFrom("Jaina Proudmoore") == old + 3600,
        "an entry from the future is not taken, and the mark her next hello answers to stays")
    local realTime = time
    time = function(when)
        return when and realTime(when) or ahead
    end
    tell("1~E~" .. ahead .. "~death~level=20;zone=Duskwood")
    tell("1~E~" .. ahead .. "~death~level=20;zone=Duskwood")
    time = realTime
    entries = Chronicle.Entries()
    check(#entries == 3 and entries[3].t == ahead, "once its time has come it is taken, once, with its own time")

    -- Numbers are digits only: tonumber would read these as well.
    for _, bad in ipairs({ "nan", "inf", "1e9", "0x6B0D3D00", "-5", "12345678901", "" }) do
        tell("1~E~" .. bad .. "~death~level=20;zone=Westfall")
    end
    check(#Chronicle.Entries() == 3, "an entry whose time is not plain digits is not taken")
    tell("1~E~" .. (now - 60) .. "~zone~level=1e999;zone=Westfall")
    entries = Chronicle.Entries()
    check(#entries == 4 and entries[3].t == now - 60 and entries[3].zone == "Westfall" and entries[3].level == nil,
        "a field that is not plain digits is left out")
    tell("1~S~1e999~60=12;107=99999999999")
    local told = Chronicle.Stats("Jaina Proudmoore")
    check(told.level == 0 and told.numbers[60] == 12 and told.numbers[107] == nil, "and so it is in the statistics")
    tell("1~S~20~60=12.5;107=3456;98=3,5;932=0")
    told = Chronicle.Stats("Jaina Proudmoore")
    check(told.numbers[60] == nil and told.numbers[98] == nil and told.numbers[107] == 3456 and told.numbers[932] == 0,
        "statistics drop decimal values and keep the whole numbers beside them")
    FamulusDB.chronicle.stats["Jaina Proudmoore"] = statsBefore

    -- "Follow my friends" and sharing both on: the friends list shows the
    -- level-up she tells of herself.
    FamulusDB.chronicle.entries = {}
    enable("friends")
    local at = time() - 30
    tell("1~E~" .. at .. "~level~level=21;zone=Duskwood")
    jaina.level = 21
    mock.Fire("FRIENDLIST_UPDATE")
    entries = Chronicle.Entries()
    check(#entries == 1 and entries[1].k == "level" and Chronicle.FriendLevel("Player-1-FRIEND") == 21,
        "a level-up a friend told of is not written again when the friends list shows it")
    jaina.level = 22
    mock.Fire("FRIENDLIST_UPDATE")
    entries = Chronicle.Entries()
    check(#entries == 2 and entries[2].k == "friendLevel" and entries[2].level == 22
        and Chronicle.NewestFrom("Jaina Proudmoore") == at,
        "one only the friends list shows is written, and does not move the mark her hello answers to")
    Feed.Clear()
    tell("1~E~" .. (at + 10) .. "~level~level=22;zone=Duskwood")
    entries = Chronicle.Entries()
    check(#entries == 2 and entries[2].k == "level" and entries[2].t == at + 10 and cards() == 0,
        "her own account of it then takes its place, and is no news a second time")
    enable("friends", false)
    jaina.level = 20
    Chronicle.FriendLevel("Player-1-FRIEND", 20)

    FamulusDB.chronicle.entries = entriesBefore
    Feed.Clear()
end

-- A lost entry is asked for again (an entry names the time of the one before
-- it), someone the player ignores is not heard, and of fresh entries only a
-- few at once are taken from one sender.
do
    local entriesBefore = FamulusDB.chronicle.entries
    FamulusDB.chronicle.entries = {}
    mock.Advance(10)
    mock.sent = {}
    local function tell(text)
        mock.Fire("CHAT_MSG_ADDON", "Famulus", text, "WHISPER", "Jaina Proudmoore")
    end
    local at = time() - 600
    tell("1~E~" .. at .. "~level~level=30;zone=Duskwood")
    tell("1~E~" .. (at + 60) .. "~death~level=30;zone=Duskwood;p=" .. at)
    check(#Chronicle.Entries() == 2, "an entry that names the one before it is taken while we have that one")
    tell("1~E~" .. (at + 180) .. "~zone~level=30;zone=Westfall;p=" .. (at + 120))
    mock.Advance(1)
    check(#Chronicle.Entries() == 2 and #mock.sent == 1 and mock.sent[1].text == "1~H~" .. (at + 60),
        "one that names an entry we lack is not taken, and a hello asks again from where we are: "
        .. tostring(mock.sent[1] and mock.sent[1].text))
    tell("1~E~" .. (at + 120) .. "~level~level=31;zone=Duskwood;p=" .. (at + 60))
    tell("1~E~" .. (at + 180) .. "~zone~level=31;zone=Westfall;p=" .. (at + 120))
    check(#Chronicle.Entries() == 4 and Chronicle.NewestFrom("Jaina Proudmoore") == at + 180,
        "what she sends then closes the gap")
    -- What she names may be something this version cannot keep: asked once.
    mock.sent = {}
    tell("1~E~" .. (at + 300) .. "~zone~level=31;zone=Tanaris;p=" .. (at + 240))
    check(#Chronicle.Entries() == 4, "a gap that stays is asked about")
    tell("1~E~" .. (at + 300) .. "~zone~level=31;zone=Tanaris;p=" .. (at + 240))
    mock.Advance(1)
    check(#Chronicle.Entries() == 5 and #mock.sent == 1, "once: the second time the entry is taken as it comes")
    -- The hello may have reached her during a boss fight: a minute later it goes once more.
    mock.sent = {}
    local lost = "1~E~" .. (at + 500) .. "~zone~level=31;zone=Feralas;p=" .. (at + 400)
    tell(lost)
    mock.Advance(61)
    tell(lost)
    mock.Advance(1)
    check(#Chronicle.Entries() == 5 and #mock.sent == 2, "a gap still there a minute later is asked about a second time (sent " .. #mock.sent .. ")")
    tell(lost)
    mock.Advance(1)
    check(#Chronicle.Entries() == 6 and #mock.sent == 2, "and no third time: then the entry is taken")

    -- What was passed on first and then comes from her counts as hers.
    FamulusDB.chronicle.entries = {}
    tell("1~E~" .. at .. "~level~level=30;zone=Duskwood")
    Chronicle.Add("death", { who = "Jaina Proudmoore", via = "Thrall Hellscream", t = at + 60, level = 30, zone = "Duskwood" })
    Chronicle.Add("level", { who = "Jaina Proudmoore", via = "Thrall Hellscream", t = at + 120, level = 31 })
    mock.Advance(1)
    mock.sent = {}
    tell("1~E~" .. (at + 60) .. "~death~level=30;zone=Duskwood;p=" .. at)
    tell("1~E~" .. (at + 120) .. "~level~level=31;p=" .. (at + 60))
    mock.Advance(1)
    do
        local entries = Chronicle.Entries()
        check(#entries == 3 and entries[2].via == nil and entries[3].via == nil
            and Chronicle.NewestFrom("Jaina Proudmoore") == at + 120 and #mock.sent == 0,
            "an entry passed on before and now told by her is hers: the mark moves with it, and nothing is asked again")
        Chronicle.Add("zone", { who = "Jaina Proudmoore", via = "Thrall Hellscream", t = at + 120, zone = "Tanaris" })
        Chronicle.Add("friendLevel", { who = "Jaina Proudmoore", level = 31 })
        check(Chronicle.Entries()[3].via == nil and Chronicle.Entries()[4].via == "Thrall Hellscream",
            "what is only passed on, or only seen on the friends list, makes nothing hers")
    end

    -- The player's own entries say what came before them.
    FamulusDB.chronicle.entries = {}
    mock.sent = {}
    Chronicle.Add("skill", { skill = 186, name = "Mining", rank = 75 })
    Chronicle.Add("skill", { skill = 186, name = "Mining", rank = 150 })
    mock.Advance(1)
    local own = Chronicle.Entries()
    check(#mock.sent == 2 and not mock.sent[1].text:find("p=", 1, true)
        and mock.sent[2].text == "1~E~" .. own[2].t .. "~skill~name=Mining;rank=150;skill=186;p=" .. own[1].t,
        "an own entry goes out with the time of the one before it, the first without: " .. tostring(mock.sent[2] and mock.sent[2].text))
    check(sharing.EncodeEntry({ k = "boss", t = 1, name = string.rep("n", 60), zone = string.rep("z", 60),
        instance = string.rep("i", 60), id = 12345, first = 1 }, nil, 1795000000):find("p=", 1, true) ~= nil
        and #sharing.EncodeEntry({ k = "boss", t = 1795000000, name = string.rep("n", 60), zone = string.rep("z", 60),
            instance = string.rep("i", 60), id = 1234567890, first = 1234567890 }, nil, 1795000000) <= 255,
        "and never grows past what a message holds")
    mock.Advance(10)
    mock.sent = {}

    -- Someone the player ignores is not heard.
    FamulusDB.chronicle.entries = {}
    mock.state.ignored = { ["Jaina Proudmoore"] = true }
    tell("1~E~" .. at .. "~level~level=30;zone=Duskwood")
    check(#Chronicle.Entries() == 0, "nothing is taken from someone on the player's ignore list")
    mock.state.ignored = nil

    -- Fresh entries: a few at once from one sender, old ones however many.
    mock.Advance(61) -- (past what she sent before)
    local fresh = time() - 20
    for index = 1, 12 do
        tell("1~E~" .. (fresh + index) .. "~zone~level=30;zone=Fresh " .. index)
    end
    check(#Chronicle.Entries() == 8, "of fresh entries only eight at once are taken from one sender (got " .. #Chronicle.Entries() .. ")")
    for index = 1, 12 do
        tell("1~E~" .. (at + index) .. "~zone~level=30;zone=Old " .. index)
    end
    check(#Chronicle.Entries() == 20, "what is not fresh is taken, however much")
    mock.Advance(61)
    tell("1~E~" .. (fresh + 12) .. "~zone~level=30;zone=Fresh 12")
    check(#Chronicle.Entries() == 21, "a minute later fresh ones are taken again")
    mock.Advance(61)

    FamulusDB.chronicle.entries = entriesBefore
    ns.UI.Feed.Clear()
    mock.sent = {}
end

-- The live feed: a friend's card on screen has a button that reacts to it
-- right there, as a click on their card in the chronicle does.
do
    local Feed = ns.UI.Feed
    Feed.Clear()
    mock.Advance(3)
    mock.sent = {}
    local function sent()
        local texts = {}
        for _, message in ipairs(mock.sent) do
            texts[#texts + 1] = tostring(message.text)
        end
        return table.concat(texts, " | ")
    end
    local function find(kind, at)
        for _, entry in ipairs(Chronicle.Entries()) do
            if entry.k == kind and entry.who == "Jaina Proudmoore" and entry.t == at then
                return entry
            end
        end
    end
    local at = time() - 1
    mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~E~" .. at .. "~boss~id=7;name=Hogger;first=1;zone=Elwynn Forest", "WHISPER", "Jaina Proudmoore")
    local boss = find("boss", at)
    local card = Feed.Shown()[1]
    local button = card and card.react
    check(boss and button and button:IsShown() and button.mouseEnabled and card.mouseEnabled
        and button.ground.fill.token == "control",
        "a friend's card has an independent reaction button")
    check(button:GetWidth() == 28 and button.icon:GetWidth() == 16 and card.title:GetWidth() == 340 - 70 - 16 - 28 - 12,
        "the text keeps clear of the standard action button")
    button.scripts.OnEnter(button)
    local tip = ns.UI.tip
    mock.Advance(0.19)
    check(tip:IsShown() and tip.text:GetText() == "Strong" and tip.note:IsShown()
        and tip.note:GetText() == ns.L.c_react_more and tip.mockPoint[1] == "BOTTOM" and tip.mockPoint[2] == button
        and tip.mockPoint[3] == "TOP" and tip.mockPoint[5] > 0,
        "pointed at, the button names its reaction above it, and that holding it brings the others: " .. tostring(tip.text:GetText()))
    button.scripts.OnClick(button)
    check(boss.mine == "strong" and button.ground.fill.token == "accentDeep",
        "a click reacts with the kind's reaction and lights the button up")
    check(not tip:IsShown(), "and the tooltip goes")
    button.scripts.OnClick(button)
    check(boss.mine == "strong", "a second click takes nothing back: that is the chronicle's")
    mock.Advance(0.8)
    check(Feed.Shown()[1] == card and card:IsShown() and card:GetAlpha() == 1, "the card stays a moment, to see the reaction")
    mock.Advance(1)
    check(#Feed.Shown() == 0 and not card:IsShown(), "then it closes, though the mouse is still on it")
    mock.Advance(1.5)
    check(#mock.sent == 1 and mock.sent[1].text == "1~X~" .. at .. "~boss~strong~" and boss.told == "strong",
        "and the reaction goes to the friend as from the chronicle: " .. sent())
    mock.sent = {}
    Chronicle.React(boss, false) -- as a second click on the card in the chronicle
    mock.Advance(3)
    check(#mock.sent == 1 and mock.sent[1].text == "1~X~" .. at .. "~boss~~", "taken back in the chronicle, she is told so: " .. sent())

    -- While the mouse is on the button the card stays.
    mock.sent = {}
    at = time() - 1
    mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~E~" .. at .. "~level~level=21;zone=Duskwood", "WHISPER", "Jaina Proudmoore")
    card = Feed.Shown()[1]
    button = card.react
    check(button:IsShown() and find("level", at) ~= nil, "a friend's level-up has the button as well")
    button.scripts.OnEnter(button)
    mock.Advance(8)
    check(Feed.Shown()[1] == card and card:IsShown() and card:GetAlpha() == 1,
        "while the mouse is on the button, the card stays beyond its time")
    button.scripts.OnLeave(button)
    mock.Advance(1)
    check(card:IsShown(), "and a moment longer once the mouse has left")
    mock.Advance(1.2)
    check(#Feed.Shown() == 0 and not card:IsShown() and not button.over, "then it goes")

    -- A card that is already fading comes back under the mouse. (Another
    -- second: two level-ups of one person in one second count as one. One
    -- before the last, not by the clock: time() is the real one, and a new
    -- second between the two could make both the same.)
    at = at - 1
    mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~E~" .. at .. "~level~level=22;zone=Duskwood", "WHISPER", "Jaina Proudmoore")
    card = Feed.Shown()[1]
    button = card.react
    mock.Advance(7.2)
    check(card:IsShown() and card:GetAlpha() < 1, "(the card is fading)")
    button.scripts.OnEnter(button)
    mock.Advance(4)
    check(card:IsShown() and card:GetAlpha() == 1, "a fading card comes back when the mouse is on its button")
    button.scripts.OnLeave(button)
    mock.Advance(2.1)
    check(#Feed.Shown() == 0, "and goes once the mouse has left")
    check(find("level", at).mine == nil and #mock.sent == 0, "pointing alone reacts to nothing: " .. sent())

    -- A right-click (or holding it) opens the bar; the card stays while it is open.
    do
        local Picker = ns.UI.ReactionPicker
        at = at - 1
        mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~E~" .. at .. "~level~level=23;zone=Duskwood", "WHISPER", "Jaina Proudmoore")
        card = Feed.Shown()[1]
        button = card.react
        button.scripts.OnEnter(button)
        button.scripts.OnClick(button, "RightButton")
        local options, bar = Picker.Shown()
        check(Picker.IsOpenFor(button) and #options == 3 and options[1].reaction == "cheer" and options[3].reaction == "strong"
            and find("level", at).mine == nil, "a right-click opens the level-up's set and gives nothing")
        button.scripts.OnLeave(button)
        bar.mouseOver, options[3].mouseOver = true, true -- (the mouse goes over to the bar)
        options[3].scripts.OnEnter(options[3])
        mock.Advance(9)
        check(card:IsShown() and card:GetAlpha() == 1 and Picker.IsOpenFor(button), "while the bar is open, the card stays")
        local unread = Chronicle.UnreadCount()
        check(find("level", at).unread, "opening the reaction picker leaves the level unread")
        mock.Click(options[3])
        check(not find("level", at).unread and Chronicle.UnreadCount() == unread - 1
            and Feed.widget.chronicle.count:GetText() == tostring(unread - 1),
            "a feed reaction immediately removes only that level from the widget count")
        bar.mouseOver, options[3].mouseOver = nil, nil
        check(find("level", at).mine == "strong" and button.ground.fill.token == "accentDeep" and button.reactionIcon == "strong"
            and not Picker.IsOpenFor(button), "a choice gives it, the button shows it lit")
        mock.Advance(1.8)
        check(not card:IsShown(), "and the card goes as after a click")
        mock.Advance(3)
        check(#mock.sent == 1 and mock.sent[1].text == "1~X~" .. at .. "~level~strong~", "it goes to her: " .. sent())
        mock.sent = {}
        -- Closed without a choice, a card past its time goes a moment later.
        at = at - 1
        mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~E~" .. at .. "~level~level=24;zone=Duskwood", "WHISPER", "Jaina Proudmoore")
        card = Feed.Shown()[1]
        button = card.react
        button.scripts.OnEnter(button)
        button.scripts.OnMouseDown(button, "LeftButton")
        mock.Advance(0.5)
        button.scripts.OnMouseUp(button, "LeftButton")
        check(not Picker.IsOpenFor(button), "pressed and dragged off the button, no bar opens with the mouse elsewhere")
        button.mouseOver = true
        button.scripts.OnMouseDown(button, "LeftButton")
        mock.Advance(0.5)
        button.scripts.OnMouseUp(button, "LeftButton")
        button.scripts.OnClick(button, "LeftButton")
        check(Picker.IsOpenFor(button) and find("level", at).mine == nil, "held, the bar opens and the click gives nothing")
        button.mouseOver = nil
        button.scripts.OnLeave(button)
        mock.Advance(9)
        check(not Picker.IsOpenFor(button) and not card:IsShown() and find("level", at).mine == nil,
            "left alone, the bar closes and the card goes")
        Feed.Clear()
    end

    -- With reactions switched off there is no button. (A second before her
    -- death above, not one by the clock: one death of one person in one
    -- second counts as one, and time() - 1 is that second once a real
    -- second has passed since.)
    ns:SetOption("sharing", "reactions", false)
    at = sharedNow - 1
    mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~E~" .. at .. "~death~level=21;zone=Duskwood", "WHISPER", "Jaina Proudmoore")
    check(#Feed.Shown() == 1 and not Feed.Shown()[1].react:IsShown() and not Feed.Shown()[1].actionButtons[1]:IsShown(),
        "with reactions switched off, a friend's card has no button")
    ns:SetOption("sharing", "reactions", true)
    Feed.Clear()

    -- A friend's death: beside the reaction a button to offer help. One or
    -- the other, not both.
    mock.Advance(61) -- (only so many fresh entries from one sender a minute)
    mock.sent = {}
    at = time() - 20
    mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~E~" .. at .. "~death~level=21;zone=Duskwood", "WHISPER", "Jaina Proudmoore")
    card = Feed.Shown()[1]
    local helper = card.actionButtons[1]
    button = card.react
    check(helper:IsShown() and helper.mouseEnabled and button:IsShown() and helper.reactionIcon == "help"
        and button.reactionIcon == "sad" and helper.mockPoint[1] == "RIGHT" and helper.mockPoint[2] == button
        and helper.mockPoint[3] == "LEFT",
        "a friend's death has a button to offer help, left of the reaction")
    check(card.title:GetWidth() == 340 - 70 - 16 - 28 - 4 - 28 - 12, "the text keeps clear of both")
    helper.scripts.OnEnter(helper)
    check(ns.UI.tip:IsShown() and ns.UI.tip.text:GetText() == "Offer help" and not ns.UI.tip.note:IsShown(),
        "pointed at, it says what it does")
    helper.scripts.OnLeave(helper)
    check(not ns.UI.tip:IsShown(), "and the tooltip goes with the mouse")
    helper.scripts.OnEnter(helper)
    helper.scripts.OnClick(helper)
    local death = find("death", at)
    check(death.mine == "help" and helper.ground.fill.token == "accentDeep" and button.ground.fill.token == "control"
        and button.reactionIcon == "sad", "a click offers help: that button lit, the reaction's not")
    button.scripts.OnClick(button)
    check(death.mine == "help", "then the reaction gives nothing: one or the other")
    mock.Advance(2)
    check(not card:IsShown(), "and the card closes as after a reaction")
    mock.Advance(1)
    check(#mock.sent == 1 and mock.sent[1].text == "1~X~" .. at .. "~death~help~", "the offer goes to her as a reaction: " .. sent())
    mock.sent = {}
    at = time() - 21
    mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~E~" .. at .. "~death~level=21;zone=Westfall", "WHISPER", "Jaina Proudmoore")
    card = Feed.Shown()[1]
    card.react.scripts.OnClick(card.react)
    card.actionButtons[1].scripts.OnClick(card.actionButtons[1])
    check(find("death", at).mine == "sad" and card.actionButtons[1].ground.fill.token == "control",
        "reacted first, help cannot be offered as well")
    Feed.Clear()
    mock.Advance(3)
    mock.sent = {}
    Feed.SetKeep(3)
    at = time() - 22
    mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~E~" .. at .. "~death~level=21;zone=Redridge Mountains", "WHISPER", "Jaina Proudmoore")
    card = Feed.Shown()[1]
    mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~E~" .. at .. "~level~level=41;zone=Redridge Mountains", "WHISPER", "Jaina Proudmoore")
    mock.Advance(1.5)
    check(Feed.Shown()[2] == card and card.slim and card.react:IsShown() and card.actionButtons[1]:IsShown()
        and card.actionButtons[1]:GetWidth() == 24 and card.react:GetWidth() == 24,
        "a slim row keeps both buttons, smaller: a card shrinks before one could click")
    check(card.title:GetWidth() <= card:GetWidth() - 24 - 24 - 4, "and its line keeps clear of them")
    helper = card.actionButtons[1]
    check(not helper.disabled, "a reused help button starts active for a new death")
    mock.Click(helper)
    check(find("death", at).mine == "help", "help is offered from the slim row too")
    mock.Advance(3)
    helper.scripts.OnEnter(helper)
    helper.scripts.OnMouseDown(helper, "LeftButton")
    check(card:IsShown() and helper.lit and helper.disabled and card.react.disabled
        and helper.hover.level == 0 and not ns.UI.tip:IsShown(),
        "a kept offer stays lit without a press effect or another offer tooltip")
    helper.scripts.OnMouseUp(helper, "LeftButton")
    mock.Click(helper)
    mock.Click(helper)
    helper.scripts.OnLeave(helper)
    mock.Advance(3)
    check(#mock.sent == 1 and mock.sent[1].text == "1~X~" .. at .. "~death~help~",
        "repeated clicks on a kept card send only one offer: " .. sent())
    Feed.Clear()
    Feed.SetKeep(false)
    mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~E~" .. (at - 1) .. "~level~level=60;zone=Redridge Mountains", "WHISPER", "Jaina Proudmoore")
    mock.Advance(0.6)
    check(Feed.celebration.react:IsVisible(), "shared milestones offer a real reaction")
    mock.Click(Feed.celebration.react)
    check(not find("level", at - 1).unread, "a celebration reaction acknowledges the level too")
    check(find("level", at - 1).mine == "cheer" and Feed.celebration.react.lit,
        "congratulations on a celebration use the chronicle reaction")
    Feed.Clear()
    at = time() - 23
    mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~E~" .. at .. "~death~level=21;zone=The Deadmines;inside=1", "WHISPER", "Jaina Proudmoore")
    card = Feed.Shown()[1]
    check(find("death", at).inside == 1 and card.react:IsShown() and not card.actionButtons[1]:IsShown(),
        "a death inside an instance, battleground or arena gets no offer of help, only the reaction")
    Feed.Clear()

    do -- who uses Famulus, and which release (the logo in "Nearby")
        mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~H~" .. time() .. "~0.7.0", "WHISPER", "Jaina Proudmoore")
        local uses, release = ns.features.sharing.Famulus("Jaina Proudmoore")
        check(uses and release == "0.7.0" and not ns.features.sharing.Famulus("Kael Dornhain-Realm"),
            "her hello names her release; nobody else counts: " .. tostring(release))
        mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~H~" .. time() .. "~0.7.0-alpha.1|cff", "WHISPER", "Jaina Proudmoore")
        uses, release = ns.features.sharing.Famulus("Jaina Proudmoore")
        check(uses and release == nil, "an alpha or anything else is no release, she still uses Famulus")
    end
    mock.Advance(3)
    mock.sent = {}

    -- Up for a group: a card of who is nearby offers it to a friend whose
    -- Famulus answered, the whisper beside it; she sees it in her feed.
    local sharing = ns.features.sharing
    local jainaHere = { name = "Jaina Proudmoore", level = 30, class = "MAGE", from = "friends" }
    local stranger = { name = "Kael Dornhain", full = "Kael Dornhain-Realm", level = 30, class = "MAGE", from = "guild" }
    check(sharing.CanOffer("Jaina Proudmoore") and not sharing.CanOffer("Kael Dornhain-Realm"),
        "a group can be offered to whose Famulus answered, to nobody else")
    local nearbyStory = ns.features.nearbyFriends.Story({ jainaHere }, "Elwynn Forest", true)
    check(nearbyStory.reaction == nil and nearbyStory.actions[1].icon == "wave" and nearbyStory.actions[2].icon == "chat",
        "her card nearby has two actions: the offer of a group, the whisper beside it")
    local alone = ns.features.nearbyFriends.Story({ stranger }, "Elwynn Forest", true)
    check(alone.actions[1].icon == "chat" and alone.actions[2] == nil, "without Famulus on the other side, only the whisper")
    Feed.Show(ns.features.nearbyFriends.Story({ jainaHere }, "Elwynn Forest", true), 7)
    local two = Feed.Shown()[1]
    local offer, whisperButton = two.actionButtons[1], two.actionButtons[2]
    offer.scripts.OnEnter(offer)
    local offerTip = ns.UI.tip.text:GetText()
    offer.scripts.OnLeave(offer)
    whisperButton.scripts.OnEnter(whisperButton)
    check(offerTip == "Offer a group" and ns.UI.tip.text:GetText() == "Whisper",
        "each action names itself under the mouse: " .. tostring(offerTip) .. " / " .. tostring(ns.UI.tip.text:GetText()))
    whisperButton.scripts.OnLeave(whisperButton)
    check(not two.react:IsShown() and offer:IsShown() and offer.reactionIcon == "wave" and whisperButton:IsShown()
        and whisperButton.reactionIcon == "chat" and offer.mockPoint[2] == two and whisperButton.mockPoint[2] == offer
        and two.title:GetWidth() == two:GetWidth() - 70 - 16 - offer:GetWidth() - 4 - whisperButton:GetWidth() - 12,
        "on the card the offer stands at the end, the whisper left of it, the text clear of both")
    Feed.Clear()
    nearbyStory.actions[1].give()
    mock.Advance(1)
    check(nearbyStory.actions[1].given() and #mock.sent == 1 and mock.sent[1].text == "1~G"
        and mock.sent[1].target == "Jaina Proudmoore", "a click offers her a group at once: " .. sent())
    mock.sent = {}
    ns:SetOption("sharing", "reactions", false)
    check(not sharing.CanOffer("Jaina Proudmoore") and not sharing.OfferGroup("Jaina Proudmoore"),
        "with reactions switched off, no offer")
    mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~G", "WHISPER", "Jaina Proudmoore")
    check(#Feed.Shown() == 0, "nor is one taken")
    ns:SetOption("sharing", "reactions", true)
    mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~G", "WHISPER", "Jaina Proudmoore")
    card = Feed.Shown()[1]
    check(card and card.title:GetText() == "Up for a group" and card.head:GetText() == "Jaina Proudmoore"
        and card.actionButtons[1].reactionIcon == "invite" and card.actionButtons[2].reactionIcon == "chat"
        and not card.react:IsShown(), "hers comes as a card: who, the offer, and the answers: invite her, or whisper")
    local whispers = mock.count("ChatFrameUtil.SendTell")
    card.actionButtons[2].scripts.OnClick(card.actionButtons[2])
    check(mock.count("ChatFrameUtil.SendTell") == whispers + 1 and mock.calls[#mock.calls][2] == "Jaina Proudmoore"
        and not card.closing, "it opens a whisper to her, and the card stays")
    Feed.Clear()
    mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~G", "WHISPER", "Jaina Proudmoore")
    check(#Feed.Shown() == 0, "another within a minute brings no second card")
    mock.Advance(61)
    mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~G", "WHISPER", "Jaina Proudmoore")
    check(#Feed.Shown() == 1, "a minute later it does")
    Feed.Clear()
    mock.Advance(3)
    mock.sent = {}

    do -- readiness: told to whoever answered, a friend's heard, an interest both ways
        local readiness = ns.features.readiness
        enable("readiness")
        mock.sent = {}
        local published = GetServerTime()
        sharing.TellAll("1~B~quest~~~103:101,56:")
        check(readiness.Set({ "dungeon", "chat", "pvp", "level" }, 36), "a readiness is set")
        mock.Advance(1)
        local own = readiness.Own()
        check(#own.kinds == 3 and FamulusDB.readiness == own and mock.sent[1] and mock.sent[1].target == "Jaina Proudmoore"
            and own.updatedAt == published and mock.sent[1].text == "1~B~dungeon,chat,pvp~36~" .. published,
            "at most three kinds, kept account-wide, told to her at once: " .. sent())
        -- The same character still has the full hour without a character switch.
        mock.Fire("PLAYER_LOGOUT")
        check(type(own.leftAt) == "number" and readiness.Own() == nil, "a logout marks when the player left")
        own.leftAt = time() - 30 * 60
        readiness:OnEnable()
        check(readiness.Own() == own and own.leftAt == nil and own.updatedAt == published,
            "back after half an hour, the plan and its age survive")
        mock.Fire("PLAYER_LOGOUT")
        own.leftAt = time() - readiness.AWAY - 1
        readiness:OnEnable()
        check(readiness.Own() == nil and FamulusDB.readiness == nil, "back after more than an hour, it ended")
        do
            readiness.Set({ "chat" })
            local plan = readiness.Own()
            mock.Fire("PLAYER_LOGOUT")
            readiness:OnEnable()
            check(readiness.Own() == plan, "reload keeps a plan without a destination")
            mock.Fire("PLAYER_LOGOUT")
            local left = time() - 300
            plan.leftAt = left
            mock.state.playerGUID = "Player-1-BANK"
            readiness:OnEnable()
            check(not readiness.Own(), "a bank character never takes over the plan")
            mock.Fire("PLAYER_LOGOUT")
            readiness:OnEnable()
            check(not readiness.Own() and plan.leftAt == left, "a bank reload does not extend the return window")
            mock.state.playerGUID = nil
            plan.leftAt = time() - 600
            readiness:OnEnable()
            check(readiness.Own() == plan and not plan.leftAt, "return at exactly ten minutes restores the original plan")
            mock.Fire("PLAYER_LOGOUT")
            mock.state.playerGUID = "Player-1-BANK"
            readiness:OnEnable()
            mock.Fire("PLAYER_LOGOUT")
            mock.state.playerGUID = nil
            plan.leftAt = time() - 601
            readiness:OnEnable()
            check(not readiness.Own() and not FamulusDB.readiness, "return after ten minutes expires the parked plan")
        end
        readiness.Set({ "dungeon", "chat", "pvp" }, 36)
        mock.Advance(1)
        published = readiness.Own().updatedAt
        mock.sent = {}
        mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~H~" .. time() .. "~0.7.0", "WHISPER", "Jaina Proudmoore")
        mock.Advance(3)
        local again = false
        for _, message in ipairs(mock.sent) do
            again = again or message.text == "1~B~dungeon,chat,pvp~36~" .. published
        end
        check(again, "her hello brings the original timestamp again: " .. sent())
        mock.sent = {}
        Feed.Clear()
        mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~B~dungeon,quest,future~36", "WHISPER", "Jaina Proudmoore")
        local theirs, card = readiness.Of("Jaina Proudmoore"), Feed.Shown()[1]
        check(theirs and #theirs.kinds == 2 and not theirs.updatedAt and card and card.title:GetText() == "Up for The Deadmines, Questing"
            and card.actionButtons[1].reactionIcon == "wave",
            "hers comes as a card, a kind this version does not know left out: " .. tostring(card and card.title:GetText()))
        card.actionButtons[1].scripts.OnClick(card.actionButtons[1])
        mock.Advance(1)
        check(readiness.Interested("Jaina Proudmoore") and mock.sent[#mock.sent] and mock.sent[#mock.sent].text == "1~I",
            "a click tells her the player would come along: " .. sent())
        Feed.Clear()
        mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~B~dungeon,quest~36~" .. published, "WHISPER", "Jaina Proudmoore")
        check(#Feed.Shown() == 0 and readiness.Interested("Jaina Proudmoore")
            and readiness.Of("Jaina Proudmoore").updatedAt == published,
            "a timestamp alone does not repeat the card or clear interest")
        mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~B~dungeon,quest~36~" .. published .. "~::386,386,0,387",
            "WHISPER", "Jaina Proudmoore")
        check(table.concat(readiness.Of("Jaina Proudmoore").instance, ",") == "386,387"
            and #Feed.Shown() == 0 and readiness.Interested("Jaina Proudmoore"),
            "quest changes preserve interest and carry distinct dungeon IDs through sharing")
        mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~B~dungeon,quest~36~" .. published .. "~::386~th",
            "WHISPER", "Jaina Proudmoore")
        check(readiness.Of("Jaina Proudmoore").roles == "th" and not readiness.Interested("Jaina Proudmoore")
            and readiness.Of("Jaina Proudmoore").instance[1] == 386, "a role change updates the plan and retires old interest")
        for _, invalid in ipairs({ "0", "7", "-10", "1e9", "NaN", "99999999999", tostring(GetServerTime() + 3600) }) do
            mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~B~dungeon,quest~36~" .. invalid, "WHISPER", "Jaina Proudmoore")
            local plan = readiness.Of("Jaina Proudmoore")
            check(plan and plan.dungeon == 36 and not plan.updatedAt, "unusable time leaves a valid plan intact: " .. invalid)
        end
        mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~I", "WHISPER", "Jaina Proudmoore")
        card = Feed.Shown()[1]
        check(card and card.title:GetText() == "Would come along" and card.head:GetText() == "Jaina Proudmoore"
            and #readiness.Fans() == 1 and card.actionButtons[1].reactionIcon == "invite",
            "she would come along with the player's: a card to invite her")
        Feed.Clear()
        mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~I", "WHISPER", "Jaina Proudmoore")
        check(#Feed.Shown() == 0, "once per readiness")
        mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~B~DUNGEON~x", "WHISPER", "Jaina Proudmoore")
        check(readiness.Of("Jaina Proudmoore") == nil, "what is no readiness ends hers")
        mock.sent = {}
        readiness.End()
        mock.Advance(1)
        check(readiness.Own() == nil and #readiness.Fans() == 0 and mock.sent[1] and mock.sent[1].text == "1~B~~",
            "ended, she is told: " .. sent())
        mock.sent = {}
        mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~H~" .. time() .. "~0.7.0", "WHISPER", "Jaina Proudmoore")
        mock.Advance(3)
        local ended = false
        for _, message in ipairs(mock.sent) do
            ended = ended or message.text == "1~B~~"
        end
        check(ended, "her hello hears it ended too, in case the end was lost in the queue: " .. sent())
        mock.sent = {}
        local function queueInterest()
            mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~B~quest~", "WHISPER", "Jaina Proudmoore")
            check(readiness.Interest("Jaina Proudmoore"), "interest queues for the current plan")
        end
        local function sentInterest()
            mock.Advance(3)
            for _, message in ipairs(mock.sent) do
                if message.text == "1~I" then return true end
            end
        end
        queueInterest()
        mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~B~~", "WHISPER", "Jaina Proudmoore")
        check(not sentInterest(), "queued interest expires when the plan ends")
        mock.sent = {}
        queueInterest()
        enable("readiness", false)
        Feed.Clear()
        check(not sentInterest(), "disabling readiness cancels unsent interest")
        mock.sent = {}
    end

    -- The sample cards show the button too; it lights up and sends nothing.
    SlashCmdList.FAMULUS("feed test")
    card = Feed.Shown()[1]
    button = card.react
    check(button:IsShown(), "/fam feed test shows the button to react")
    button.scripts.OnClick(button)
    check(button.ground.fill.token == "accentDeep", "on the sample card it lights up")
    mock.Advance(1.6)
    check(not card:IsShown(), "and the card closes")
    -- The samples' friends come one after another: the boss two of them
    -- defeated (one card, no button: whose would it be?), then a death.
    mock.Advance(0.6)
    local friend = Feed.Shown()[1]
    check(friend.react:IsShown() and not Feed.Shown()[2].react:IsShown(), "a sample friend's card has the button as well")
    check(friend.actionButtons[1]:IsShown(), "the sample death has the button to offer help beside it")
    friend.react.scripts.OnClick(friend.react)
    check(friend.react.ground.fill.token == "accentDeep", "it lights up")
    mock.Advance(3)
    check(#mock.sent == 0, "and nothing is sent: " .. sent())
    Feed.Clear()
    mock.Advance(10)
    mock.sent = {}
end

-- A newcomer: Famulus new on the account, the chronicle says the player
-- joined the first time sharing is on, once, and it goes out like any own
-- entry; a friend's is told of on screen and can be welcomed with a reaction.
do
    local chronicle = FamulusDB.chronicle
    local entries = chronicle.entries
    chronicle.entries = {}
    enable("sharing", false)
    jaina.connected = true
    setState({ friends = { jaina }, zone = "Westfall", level = 13, units = { player = { name = "Boris", surname = "Bloom" } } })
    enable("sharing")
    mock.Advance(2)
    check(#Chronicle.Entries() == 0, "whoever had Famulus before is never announced")
    enable("sharing", false)
    FamulusDB.newcomer = true
    enable("sharing")
    enable("sharing", false)
    mock.Advance(2)
    check(#Chronicle.Entries() == 0 and FamulusDB.newcomer == true, "switched off again at once, it waits for the next time")
    enable("sharing")
    mock.Advance(2)
    check(#Chronicle.Entries() == 1 and Chronicle.Entries()[1].c == Chronicle.Character() and FamulusDB.newcomer == nil,
        "new on the account: said a moment after sharing is on, as the character's")
    mock.Advance(2)
    mock.sent = {}
    mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~H~0", "WHISPER", "Jaina Proudmoore")
    mock.Advance(2)
    local joined = Chronicle.Entries()[1]
    local told = 0
    for _, message in ipairs(mock.sent) do
        if joined and message.target == "Jaina Proudmoore" and message.text == "1~E~" .. joined.t .. "~joined~level=13" then
            told = told + 1
        end
    end
    check(#Chronicle.Entries() == 1 and joined.k == "joined" and joined.level == 13 and Chronicle.IsOwn(joined)
        and Chronicle.Text(joined) == "Joined Famulus" and select(2, Chronicle.Text(joined)) == "at level 13",
        "the chronicle says the player joined")
    check(told == 1, "and the friend is told once, like any own entry (" .. told .. " times)")
    enable("sharing", false)
    enable("sharing")
    mock.Advance(2)
    check(#Chronicle.Entries() == 1, "switched on again, it is not said again")
    ns.UI.Feed.Clear()
    mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~E~" .. time() .. "~joined~level=7", "WHISPER", "Jaina Proudmoore")
    local theirs = Chronicle.Entries()[2]
    local card = ns.UI.Feed.Shown()[1]
    check(theirs and theirs.k == "joined" and theirs.who == "Jaina Proudmoore" and Chronicle.Text(theirs) == "Jaina Proudmoore joins Famulus"
        and Chronicle.Reaction(theirs) == "cheer", "a friend who joined is told of and can be welcomed with a reaction")
    check(card and card.head:GetText() == "Jaina Proudmoore" and card.title:GetText() == "Joined Famulus"
        and card.detail:GetText() == "at level 7" and card.react:IsShown(), "and appears on screen, with the button to react")
    ns.UI.Feed.Clear()
    chronicle.entries = entries
    mock.Advance(10)
    mock.sent = {}
end

-- Passing on: news of someone offline comes from a friend who has it, only
-- about guild members or people whose addon answered directly.
check(sharing.Key("Jaina Proudmoore-Realm") == sharing.Key("Jaina-Proudmoore"), "a name with the client's realm suffix is the same person")
enable("sharing", false)
mock.sent = {}
setState({ friends = { jaina }, zone = "Westfall", level = 13, units = { player = { name = "Boris", surname = "Bloom" } },
    guild = { { name = "Thrall Hellscream-Forever", online = true }, { name = "Varian Wrynn-Forever" }, { name = "Boris Bloom-Forever", online = true } } })
enable("sharing")
mock.Advance(2)
local function sentTo(target, text)
    for _, message in ipairs(mock.sent) do
        if message.target == target and (not text or message.text == text) then
            return message
        end
    end
end
check(sentTo(nil, "1~P") and sentTo(nil, "1~P").chatType == "GUILD" and sentTo("Jaina Proudmoore") and not sentTo("Thrall Hellscream"),
    "switched on, it greets the guild once on its channel and whispers to friends only")
mock.sent = {}
mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~P", "GUILD", "Boris Bloom-Forever")
mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~P", "GUILD", "Thrall Hellscream-Forever")
mock.Advance(2)
check(#mock.sent == 1 and sentTo("Thrall Hellscream", "1~H~0"), "a guild member's greeting is answered by whisper; its own echo is not")
local relayedAt = time() - 600
mock.sent = {}
mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~O~Varian Wrynn~" .. relayedAt, "WHISPER", "Thrall Hellscream")
mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~O~Some Stranger~" .. relayedAt, "WHISPER", "Thrall Hellscream")
mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~O~Boris Bloom~" .. relayedAt, "WHISPER", "Thrall Hellscream")
mock.Advance(3)
check(sentTo("Thrall Hellscream", "1~W~Varian Wrynn~0") and #mock.sent == 2 and sentTo("Thrall Hellscream", "1~H~0"),
    "news of an offline guild member is asked for; of strangers and of oneself not")
mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~R~Some Stranger~" .. relayedAt .. "~level~level=30", "WHISPER", "Thrall Hellscream")
mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~R~Varian Wrynn~" .. relayedAt .. "~death~level=30;zone=Duskwood", "WHISPER", "Thrall Hellscream")
local relayed
for _, entry in ipairs(Chronicle.Entries()) do
    if entry.via or entry.who == "Some Stranger" then
        check(relayed == nil, "only one passed-on entry is written")
        relayed = entry
    end
end
check(relayed and relayed.who == "Varian Wrynn" and relayed.via == "Thrall Hellscream" and relayed.k == "death"
    and select(2, Chronicle.Text(relayed)) == "at level 30",
    "a passed-on entry keeps who passed it on, but the card does not say so; one about a stranger is dropped")
check(Chronicle.NewestFrom("Varian Wrynn") == 0 and Chronicle.NewestFrom("Varian Wrynn", true) == relayedAt,
    "a passed-on entry does not move the mark the person answers to")
local before = #Chronicle.Entries()
mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~R~Varian Wrynn~" .. (relayedAt + 1) .. "~level~level=31", "WHISPER", "Jaina Proudmoore")
check(#Chronicle.Entries() == before, "passed-on news is taken only from the friend asked")
mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~E~" .. relayedAt .. "~death~level=30;zone=Duskwood", "WHISPER", "Varian Wrynn-Forever")
check(#Chronicle.Entries() == before, "the same news told later by the person themselves is written once")
-- Jaina answered directly earlier: she is vouched for while she is offline.
mock.Advance(2)
mock.sent = {}
jaina.connected = false
mock.Fire("FRIENDLIST_UPDATE")
check(Chronicle.Link(sharing.Key("Jaina Proudmoore")) ~= nil, "a direct answer is remembered")
mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~O~Jaina Proudmoore~" .. (time() + 1), "WHISPER", "Thrall Hellscream")
mock.Advance(1)
check(#mock.sent == 1 and mock.sent[1].text:find("^1~W~Jaina Proudmoore~%d+$") ~= nil, "news of a friend whose addon answered before is asked for")
-- Asked by a friend: what is known of someone else goes out, passed on.
mock.sent = {}
mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~W~Varian Wrynn~0", "WHISPER", "Thrall Hellscream")
mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~W~Thrall Hellscream~0", "WHISPER", "Thrall Hellscream")
mock.Advance(2)
check(#mock.sent == 1 and mock.sent[1].text == "1~R~Varian Wrynn~" .. relayedAt .. "~death~level=30;zone=Duskwood",
    "asked for someone's news, it passes on what it has; nobody gets their own back")
do -- what is passed on goes oldest first and in rounds, as the own entries do
    local entriesBefore = FamulusDB.chronicle.entries
    FamulusDB.chronicle.entries = {}
    local base = time() - 9000
    for index = 1, 25 do
        Chronicle.Add("zone", { who = "Varian Wrynn", t = base + index, zone = "Zone " .. index })
    end
    mock.Advance(2)
    mock.sent = {}
    mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~W~Varian Wrynn~0", "WHISPER", "Thrall Hellscream")
    mock.Advance(20)
    local passed = {}
    for _, message in ipairs(mock.sent) do
        if message.text:find("^1~R~Varian Wrynn~") then
            passed[#passed + 1] = message.text
        end
    end
    check(#passed == 25 and passed[1]:find("zone=Zone 1$") ~= nil and passed[20]:find("zone=Zone 20$") ~= nil
        and passed[21]:find("zone=Zone 21$") ~= nil and passed[25]:find("zone=Zone 25$") ~= nil,
        "more than a round of someone's news is passed on in full, oldest first (got " .. #passed .. ")")

    -- Hellos in a row share one reading of the statistics; an own event reads them anew.
    FamulusDB.chronicle.entries = {}
    mock.Advance(31)
    local scans, list = 0, GetStatisticsCategoryList
    GetStatisticsCategoryList = function(...)
        scans = scans + 1
        return list(...)
    end
    mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~H~" .. time(), "WHISPER", "Thrall Hellscream")
    mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~H~" .. time(), "WHISPER", "Thrall Hellscream")
    check(scans == 1, "two hellos in a row are answered from one reading of the statistics (got " .. scans .. ")")
    Chronicle.Add("zone", { zone = "Somewhere New", level = 13 })
    mock.Advance(6)
    check(scans == 2, "after an own event they are read anew, so its count is in them (got " .. scans .. ")")
    GetStatisticsCategoryList = list
    mock.Advance(5)
    mock.sent = {}
    FamulusDB.chronicle.entries = entriesBefore
end
jaina.connected = true

-- The queue keeps to the client's allowance, lets what happens now go first,
-- sends again what the client refused and stops whispering to someone the
-- client calls offline.
enable("sharing", false)
local mira = { name = "Mira Stormfeather", level = 30, area = "Westfall", guid = "Player-1-MIRA", connected = true }
local tom = { name = "Tom Greywind", level = 30, area = "Westfall", guid = "Player-1-TOM", connected = true }
local queuedAt = time()
for i = 1, 25 do
    Chronicle.Add("zone", { t = queuedAt - 3000 + i, zone = "Place " .. i, level = 13 })
end
Chronicle.Add("death", { t = queuedAt - 100, who = "Tom Greywind", level = 30, zone = "Duskwood" })
setState({ friends = { mira, tom }, zone = "Westfall", level = 13, units = { player = { name = "Boris", surname = "Bloom" } },
    guild = { { name = "Boris Bloom-Forever", online = true }, { name = "Thrall Hellscream-Forever", online = true } },
    statistics = { [60] = "13" } })
mock.Advance(10) -- the client's allowance is full again
mock.sent, mock.attempts, mock.addonThrottle = {}, {}, true
enable("sharing")
mock.Advance(1)
check(#mock.sent == 3, "switched on, it greets the guild and both friends")
local function kindsTo(target, messages)
    local kinds = {}
    for _, message in ipairs(messages or mock.sent) do
        if message.target == target then
            local kind = message.text:match("^1~(%a)")
            kinds[kind] = (kinds[kind] or 0) + 1
        end
    end
    return kinds
end
local function refused()
    local count = 0
    for _, message in ipairs(mock.attempts) do
        if message.result ~= 0 then
            count = count + 1
        end
    end
    return count
end
mock.sent = {}
mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~H~0", "WHISPER", "Mira Stormfeather")
mock.Advance(0.5)
do
    local cost = 0
    for _, message in ipairs(mock.sent) do
        cost = cost + #message.text + 40
    end
    check(#mock.sent > 10 and cost <= 4000,
        "whispers are not held to the client's ten at once, only to the bandwidth budget (" .. #mock.sent .. " messages, " .. cost .. " bytes)")
end
-- Her own hello back carries the newest of the entries that reached her.
local miraHas = 0
for _, message in ipairs(mock.sent) do
    miraHas = math.max(miraHas, tonumber(message.text:match("^1~E~(%d+)")) or 0)
end
mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~H~" .. miraHas, "WHISPER", "Mira Stormfeather")
mock.Advance(1)
Chronicle.Add("item", { item = 4242, name = "Lucky Coin", level = 13 }) -- an own event, as it happens
mock.Advance(60)
do
    local last, inOrder, liveAt, lastOffer = 0, true, nil, nil
    for i, message in ipairs(mock.sent) do
        local entryTime = tonumber(message.text:match("^1~E~(%d+)"))
        if entryTime then
            inOrder = inOrder and entryTime >= last
            last = entryTime
            if message.text:find("~item~item=4242", 1, true) then
                liveAt = i
            end
        elseif message.text:find("^1~O~") then
            lastOffer = i
        end
    end
    check(inOrder and liveAt and lastOffer,
        "the own entries arrive in order, the live one after those caught up")
end
local toMira = kindsTo("Mira Stormfeather")
check(toMira.E == #Chronicle.OwnSince(0, math.huge) and toMira.H == 1,
    "more than 20 missed arrive in rounds, all of them, and a second hello sends nothing twice (" .. tostring(toMira.E) .. " entries)")
check(toMira.S == 3, "the statistics go with each answer and once after the live entry")
check(toMira.O == 2 and not sentTo("Mira Stormfeather", "1~O~Tom Greywind~" .. (queuedAt - 100)),
    "offers do not go twice in a row, and not about someone who is online")
check(refused() == 0 and sharing.ticker == nil, "the client refused nothing, and the queue is empty")
mock.sent = {}
mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~H~" .. time(), "WHISPER", "Mira Stormfeather")
mock.Advance(10)
check(kindsTo("Mira Stormfeather").O == 2, "a hello after the offers went out, as after a reload, gets them again")
-- A client that throttles whispers after all: one refusal, then whispers
-- keep to its count as well.
mock.whisperThrottle = true
mock.Advance(20)
mock.sent, mock.attempts = {}, {}
mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~H~0", "WHISPER", "Mira Stormfeather")
mock.Advance(60)
check(refused() == 1 and (kindsTo("Mira Stormfeather").E or 0) == #Chronicle.OwnSince(0, math.huge),
    "if the client refuses a whisper, whispers count against its allowance from then on (" .. refused() .. " refused)")
mock.whisperThrottle = false

local refusedOnce = false
mock.addonResult = function()
    if not refusedOnce then
        refusedOnce = true
        return Enum.SendAddonMessageResult.AddonMessageThrottle
    end
end
mock.sent, mock.attempts = {}, {}
mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~W~Varian Wrynn~0", "WHISPER", "Mira Stormfeather")
mock.Advance(3)
check(#mock.attempts == 2 and #mock.sent == 1 and mock.sent[1].text:find("^1~R~Varian Wrynn~") ~= nil,
    "a message the client refuses waits and goes again")
local falseOnce = false
mock.addonResult = function()
    if not falseOnce then
        falseOnce = true
        return false
    end
end
mock.sent, mock.attempts = {}, {}
mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~W~Varian Wrynn~0", "WHISPER", "Mira Stormfeather")
mock.Advance(3)
check(#mock.attempts == 2 and #mock.sent == 1, "an older client's bare false counts as refused too")
mock.addonResult = function()
    return false
end
mock.sent, mock.attempts = {}, {}
mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~W~Varian Wrynn~0", "WHISPER", "Mira Stormfeather")
mock.Advance(20)
check(#mock.attempts == 5 and sharing.ticker == nil, "but a message refused with false five times is given up (" .. #mock.attempts .. " tries)")

mock.addonResult = function(message)
    if message.target == "Tom Greywind" then
        return Enum.SendAddonMessageResult.TargetOffline
    end
end
mock.sent, mock.attempts = {}, {}
mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~H~0", "WHISPER", "Tom Greywind")
mock.Advance(30)
check(#mock.attempts == 1 and mock.attempts[1].target == "Tom Greywind",
    "after the client says someone is offline, nothing more is whispered to them")
mock.addonResult = nil
mock.sent, mock.attempts = {}, {}
mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~H~" .. queuedAt, "WHISPER", "Tom Greywind")
mock.Advance(10)
check(kindsTo("Tom Greywind").S == 1, "until they speak again")

local ena = { name = "Ena Silverbrook", level = 20, area = "Westfall", guid = "Player-1-ENA", connected = true }
mock.state.friends = { mira, tom, ena }
mock.sent = {}
mock.Fire("FRIENDLIST_UPDATE")
mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~E~" .. (queuedAt - 5) .. "~death~level=20;zone=Westfall", "WHISPER", "Ena Silverbrook")
mock.Advance(1)
check(kindsTo("Ena Silverbrook").H == 1 and sentTo("Ena Silverbrook").text == "1~H~" .. (queuedAt - 5),
    "one hello waits per friend, and its mark is read when it goes out")
mock.sent = {}
Chronicle.Add("item", { item = 4243, name = "Lucky Charm", level = 13 }) -- live, to everyone linked
mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~H~" .. (queuedAt - 2000), "WHISPER", "Ena Silverbrook")
mock.Advance(30)
do
    local last, inOrder, count, newest = 0, true, 0, nil
    for _, message in ipairs(mock.sent) do
        local entryTime = message.target == "Ena Silverbrook" and tonumber(message.text:match("^1~E~(%d+)"))
        if entryTime then
            inOrder, last, count, newest = inOrder and entryTime >= last, entryTime, count + 1, message.text
        end
    end
    check(count > 1 and inOrder and newest:find("~item~item=4243", 1, true) ~= nil,
        "a hello that comes after a live entry gets what it missed before it, and before the live one")
end

mock.sent = {}
mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~P", "GUILD", "Thrall Hellscream-Forever")
mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~S~40~60=1", "WHISPER", "Thrall Hellscream")
mock.Advance(3)
mock.sent = {}
mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~P", "GUILD", "Thrall Hellscream-Forever")
mock.Advance(1)
check(sentTo("Thrall Hellscream") and sentTo("Thrall Hellscream").text:find("^1~H~") ~= nil,
    "a guild member who reloads and greets again is answered, though still linked")
-- Six friends catching up at once: their entries fill the first lane, and
-- the hellos back still get in.
local crowd = { mira, tom, ena }
for i = 1, 6 do
    crowd[#crowd + 1] = { name = "Friend" .. i .. " Test", level = 20, area = "Westfall", guid = "Player-1-CROWD" .. i, connected = true }
end
mock.state.friends = crowd
mock.Fire("FRIENDLIST_UPDATE")
mock.Advance(10)
mock.sent = {}
for i = 1, 6 do
    mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~H~0", "WHISPER", "Friend" .. i .. " Test")
end
mock.Advance(300)
do
    local greeted, own = 0, #Chronicle.OwnSince(0, math.huge)
    for i = 1, 6 do
        local kinds = kindsTo("Friend" .. i .. " Test")
        if kinds.H == 1 and kinds.E == own then
            greeted = greeted + 1
        end
    end
    check(greeted == 6, "with many entries waiting, every friend still gets the entries and a hello back (" .. greeted .. " of 6)")
end
-- After a loading screen the budget starts empty and refills slowly.
mock.Advance(10)
mock.Fire("PLAYER_ENTERING_WORLD")
mock.sent = {}
mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~H~0", "WHISPER", "Mira Stormfeather")
mock.Advance(1)
check(#mock.sent <= 1, "after a loading screen it starts slowly (" .. #mock.sent .. " in the first second)")
mock.Advance(10)
check(#mock.sent > 10, "and is back to full speed a few seconds later (" .. #mock.sent .. ")")
mock.Advance(60)
-- A question that never went out does not keep the person from being asked
-- of someone else.
mock.state.lockdown = true
mock.sent = {}
mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~O~Jaina Proudmoore~" .. (time() + 5), "WHISPER", "Tom Greywind")
mock.state.friends = { mira, ena }
mock.Fire("FRIENDLIST_UPDATE")
mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~O~Jaina Proudmoore~" .. (time() + 5), "WHISPER", "Mira Stormfeather")
mock.state.lockdown = false
mock.Advance(5)
check(sentTo("Mira Stormfeather") and sentTo("Mira Stormfeather").text:find("^1~W~Jaina Proudmoore~") ~= nil and not sentTo("Tom Greywind"),
    "a question to a friend who went offline before it went out is asked of the next one")
-- A full first lane does not turn away the hello back to a first contact.
local many = {}
for i = 1, 110 do
    many[i] = { name = "Many" .. i .. " Test", level = 20, area = "Westfall", guid = "Player-1-MANY" .. i, connected = true }
end
mock.state.lockdown = true
mock.state.friends = many
mock.Fire("FRIENDLIST_UPDATE")
mock.state.guild = { { name = "Boris Bloom-Forever", online = true }, { name = "Thrall Hellscream-Forever", online = true },
    { name = "Garrosh Hellscream-Forever", online = true } }
mock.Fire("GUILD_ROSTER_UPDATE")
mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~S~40~60=1", "WHISPER", "Garrosh Hellscream")
mock.state.lockdown = false
mock.sent = {}
mock.Advance(150)
check(sentTo("Garrosh Hellscream") and sentTo("Garrosh Hellscream").text:find("^1~H~") ~= nil and kindsTo("Many110 Test").H == 1,
    "with the first lane full, hellos still get in, the one back to a first contact too")

-- In developer mode every step of the exchange goes into the trace, a
-- person as a tag, never by name.
enable("sharing", false)
check(FamulusDB.devTrace == nil, "without developer mode nothing is traced")
ns:SetDevMode(true)
-- A new session: out of a guild for a moment, so no roster from the tests before is kept.
setState({})
ns.SocialService.EachGuildMember(function() end)
setState({ friends = {}, zone = "Westfall", level = 13, units = { player = { name = "Boris", surname = "Bloom" } },
    guild = {}, statistics = { [60] = "13" } })
enable("sharing")
mock.state.guild = { { name = "Boris Bloom-Forever", online = true }, { name = "Arisa Werkatz-Forever", online = true } }
mock.Fire("GUILD_ROSTER_UPDATE")
mock.Advance(2)
mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~P", "GUILD", "Boris Bloom-Forever")
mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~P", "GUILD", "Arisa Werkatz-Forever")
mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~H~0", "WHISPER", "Some Stranger")
mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~E~1~level", "GUILD", "Arisa Werkatz-Forever")
mock.Fire("CHAT_MSG_ADDON", "Famulus", "2~H~0", "WHISPER", "Arisa Werkatz")
mock.Advance(2)
mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~H~0", "WHISPER", "Arisa Werkatz")
mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~S~14~60=29~DRUID", "WHISPER", "Arisa Werkatz")
mock.Advance(30)
do
    local arisa, stranger = sharing.Tag(sharing.Key("Arisa Werkatz")), sharing.Tag(sharing.Key("Some Stranger"))
    local lines, named = {}, false
    for _, line in ipairs(FamulusDB.devTrace or {}) do
        lines[#lines + 1] = line
        named = named or line.text:find("Arisa", 1, true) or line.text:find("Werkatz", 1, true)
            or line.text:find("Stranger", 1, true) or line.text:find("Bloom", 1, true)
    end
    local function traced(text, minimum)
        for _, line in ipairs(lines) do
            if line.text == text and (line.n or 1) >= (minimum or 1) then
                return true
            end
        end
        return false
    end
    check(arisa:find("^AW%-%x%x%x$") ~= nil and arisa == sharing.Tag(sharing.Key("Arisa Werkatz-Forever")),
        "a person is traced as initials and a number from their name, the same in any spelling: " .. arisa)
    check(lines[1] and lines[1].kind == "SESSION" and traced("switched on"), "the trace begins with the session")
    check(traced("guild roster: 0 members, 0 online (empty, though in a guild)") and traced("guild roster: 2 members, 2 online"),
        "it notes the guild roster when it changes, an empty one too")
    check(traced("guild greeting queued") and traced("sent P to guild") and traced("own guild greeting came back from the guild channel"),
        "the guild greeting is traced from the queue to its echo")
    check(traced("got P from " .. arisa) and traced("hello to " .. arisa .. " queued: their guild greeting") and traced("sent H to " .. arisa),
        "a guild greeting received is traced with the hello it is answered with")
    check(traced("ignored H from " .. stranger .. ": neither a friend online nor in the guild")
        and traced("ignored E from " .. arisa .. ": came by GUILD") and traced("ignored H from " .. arisa .. ": version 2"),
        "what is ignored is traced with the reason")
    check(traced("first contact with " .. arisa .. ": linked") and traced("got S from " .. arisa),
        "the first contact and what arrives are traced")
    check(traced("sent E to " .. arisa, 2) and traced("catching up " .. arisa .. " after the start: 20 own entries, more follow"),
        "the same line in a row counts up instead of repeating, and catching up says how far")
    check(not named, "no name of a player is stored in the trace")
end
-- The client may hand over an empty guild roster for a moment (issue #51). The last one stands
-- in for it, so a guild member who greets the guild then is still taken and answered.
do
    mock.state.guild = { { name = "Boris Bloom-Forever", online = true }, { name = "Arisa Werkatz-Forever", online = true },
        { name = "Mel Sternlicht-Forever", online = true, guid = "Player-1-MEL" } }
    mock.Fire("GUILD_ROSTER_UPDATE")
    mock.state.guild = {}
    mock.Fire("GUILD_ROSTER_UPDATE")
    local mel = sharing.Tag(sharing.Key("Mel Sternlicht"))
    mock.sent = {}
    mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~P", "GUILD", "Mel Sternlicht-Forever")
    mock.Advance(2)
    local function traced(text)
        for _, line in ipairs(FamulusDB.devTrace or {}) do
            if line.text == text then
                return true
            end
        end
        return false
    end
    check(traced("guild roster came empty, keeping the last one: 3 members, 3 online"),
        "an empty guild roster keeps the last one, and the trace says so")
    check(traced("hello to " .. mel .. " queued: their guild greeting") and sentTo("Mel Sternlicht") ~= nil
        and not traced("ignored P from " .. mel .. ": neither a friend online nor in the guild"),
        "a guild member who greets the guild while the roster is empty is answered, not taken for a stranger")
    check(ns.SocialService.Online()("Arisa Werkatz") ~= nil, "who was online stays online while the roster is kept")
    -- A roster whose names cannot be read keeps the last one as well.
    mock.state.guild = { { name = mock.SECRET, online = true } }
    local names = {}
    check(ns.SocialService.EachGuildMember(function(name) names[#names + 1] = name end) == true and #names == 3,
        "a roster that names nobody keeps the last one too")
    -- A roster that names somebody again takes over; out of the guild, nothing is kept.
    mock.state.guild = { { name = "Boris Bloom-Forever", online = true } }
    mock.Fire("GUILD_ROSTER_UPDATE")
    check(traced("guild roster: 1 members, 1 online") and ns.SocialService.Online()("Arisa Werkatz") == nil,
        "a roster that names somebody replaces the kept one")
    mock.state.guild = nil
    ns.SocialService.EachGuildMember(function() end)
    mock.state.guild = {}
    local seen = 0
    check(ns.SocialService.EachGuildMember(function() seen = seen + 1 end) == false and seen == 0,
        "after leaving the guild nothing is kept for the next one")
    mock.state.guild = { { name = "Boris Bloom-Forever", online = true }, { name = "Arisa Werkatz-Forever", online = true } }
    mock.Fire("GUILD_ROSTER_UPDATE")
    -- Someone joins the guild while the player is online, and the roster does not name
    -- them yet: their greeting on the guild channel proves them a member.
    local nova = sharing.Tag(sharing.Key("Nova Newcomer"))
    local rosterAsked = mock.count("C_GuildInfo.GuildRoster")
    mock.sent = {}
    mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~P", "GUILD", "Nova Newcomer-Forever")
    mock.Advance(2)
    check(sentTo("Nova Newcomer", "1~H~0") ~= nil and traced(nova .. " greets the guild, though the roster does not name them yet")
        and mock.count("C_GuildInfo.GuildRoster") == rosterAsked + 1,
        "a new member who greets the guild before the roster names them is answered, and a fresh roster is asked for")
    mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~H~0", "WHISPER", "Nova Newcomer-Forever")
    mock.Fire("GUILD_ROSTER_UPDATE") -- still without them
    check(sharing.Famulus("Nova Newcomer") == true, "their hello links them, and a roster without them yet does not drop them")
    mock.state.guild[#mock.state.guild + 1] = { name = "Nova Newcomer-Forever", online = false }
    mock.Fire("GUILD_ROSTER_UPDATE")
    check(sharing.Famulus("Nova Newcomer") == false, "once the roster names them, it says whether they are online")
    mock.state.guild[#mock.state.guild] = nil
    mock.Fire("GUILD_ROSTER_UPDATE")
    -- Out of the guild, who was taken by their greeting alone is not kept.
    mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~P", "GUILD", "Nova Newcomer-Forever")
    mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~H~0", "WHISPER", "Nova Newcomer-Forever")
    check(sharing.Famulus("Nova Newcomer") == true, "greeting the guild again links them again")
    local roster = mock.state.guild
    mock.sent = {}
    sharing.Tell("Nova Newcomer", "1~B~quest~")
    mock.state.ignored = { ["Nova Newcomer"] = true }
    mock.Advance(3)
    check(not sentTo("Nova Newcomer"), "ignoring a contact also blocks already queued whispers")
    mock.state.ignored = nil
    mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~H~0", "WHISPER", "Arisa Werkatz-Forever")
    check(sharing.Famulus("Arisa Werkatz"), "a roster member is linked before switching guilds")
    mock.sent = {}
    sharing.Tell("Arisa Werkatz", "1~B~quest~")
    mock.state.guild, mock.state.guildName = {}, "Second Guild"
    mock.Fire("PLAYER_GUILD_UPDATE", "player")
    mock.Advance(3)
    check(not sharing.Famulus("Nova Newcomer") and not sharing.Famulus("Arisa Werkatz")
        and not sentTo("Arisa Werkatz"), "a guild change immediately retires old contacts and queued whispers")
    mock.Fire("GUILD_ROSTER_UPDATE")
    check(not ns.SocialService.Online()("Arisa Werkatz"), "an empty roster cannot reuse another guild's members")
    mock.state.guild = { { name = "Boris Bloom-Forever", online = true } }
    mock.Fire("GUILD_ROSTER_UPDATE")
    mock.Advance(3)
    local greeted
    for _, m in ipairs(mock.sent) do
        if m.chatType == "GUILD" and m.text:match("^1~P") then greeted = true end
    end
    check(greeted, "a new guild receives its own greeting")
    mock.state.guildName = nil
    mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~P", "GUILD", "Nova Newcomer-Forever")
    mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~H~0", "WHISPER", "Nova Newcomer-Forever")
    mock.state.guild = nil -- the player left the guild
    mock.Fire("GUILD_ROSTER_UPDATE")
    check(sharing.Famulus("Nova Newcomer") == false, "out of the guild, a new member known by their greeting alone goes")
    mock.state.guild = roster
    mock.Fire("GUILD_ROSTER_UPDATE")
end
ns:SetDevMode(false)
check(FamulusDB.devTrace == nil, "switching developer mode off clears the trace")
mock.addonThrottle = false
enable("sharing", false)
enable("ownJourney", false)
check(ns:CountRegisteredEvents() == eventsBeforeSharing and sharing.ticker == nil, "switched off, it neither listens nor sends")
FamulusDB.chronicle = nil
ns:Fire("CHRONICLE_CHANGED")
FamulusDB.chronicle = { entries = chronicleBeforeSharing, friends = {} }
setState(stateBeforeChronicle)

do -- a full chronicle keeps the player's own journey
    local saved, now = FamulusDB.chronicle, time()
    local entries = { { k = "level", t = now - 5000, level = 2 } }
    for i = 2, 1001 do
        entries[i] = { k = "death", t = now - 5000 + i, who = "Mira Sturmfeder" }
    end
    FamulusDB.chronicle = { entries = entries, friends = {} }
    Chronicle.Add("death", { who = "Borin Eisenbart" })
    check(#Chronicle.Entries() == 1001 and Chronicle.Entries()[1].k == "level" and Chronicle.Entries()[2].t == now - 4997,
        "news of others keeps to half the chronicle; then their oldest goes, not the player's own oldest entry")
    entries = {}
    for i = 1, 2000 do
        entries[i] = { k = "death", t = now - 5000 + i }
    end
    FamulusDB.chronicle = { entries = entries, friends = {} }
    Chronicle.Add("death", { who = "Borin Eisenbart" })
    check(#Chronicle.Entries() == 2000 and Chronicle.Entries()[1].t == now - 4998 and Chronicle.Entries()[2000].who == "Borin Eisenbart",
        "a chronicle full of the player's own entries still takes news of others; their oldest entry goes")
    FamulusDB.chronicle = saved
end

-- The page.
if not window:IsShown() then
    SlashCmdList.FAMULUS("")
end
mock.Click(navButton("Chronicle"))
mock.Click(tabButton("Everyone")) -- the page remembers the tab the window tests left it on
mock.Advance(0.1)
check(navButton("Chronicle").selected and tabButton("Everyone").selected and tabButton("Everyone") and tabButton("My journey") and tabButton("Friends") and tabButton("Settings").gear:IsShown(),
    "the chronicle has its own page: everyone, my journey, friends; its settings are on the Settings page")
check(navButton("Chronicle").count:GetText() == (ns.ChronicleService.UnreadCount() > 0 and tostring(ns.ChronicleService.UnreadCount()) or ""),
    "the chronicle's card counts only new events")
-- The entries are told as a picture book: chapters, and events on a line.
-- A card's content is a frame of its own (event.content); the tests read
-- the card and its content as one.
-- The pictures of the settings draw a book of their own; it is not the page's.
local function inPicture(frame)
    local stage = window.detail and window.detail.stage
    while frame do
        if frame == stage then
            return true
        end
        frame = frame.parent
    end
    return false
end
local function bookFrames(field)
    local list = {}
    for _, frame in ipairs(mock.frames) do
        if frame[field] and frame:IsVisible() and not inPicture(frame) then
            if field == "story" then
                local event = frame
                frame = setmetatable({}, { __index = function(_, key)
                    local value = event.content and rawget(event.content, key)
                    if value ~= nil then
                        return value
                    end
                    return event[key]
                end })
            end
            list[#list + 1] = frame
        end
    end
    return list
end
;(function()
    local service = ns.ChronicleService
    local saved = FamulusDB.chronicle
    local shortcut = navButton("Chronicle").shortcut
    local who, now = "Mira Sturmfeder", time()
    FamulusDB.chronicle = { entries = { { t = now - 60, k = "level", who = who, level = 30 } } }
    service.Add("level", { level = 42 })
    service.Add("zone", { who = who, zone = "Tanaris", demo = true, t = now - 50 })
    mock.Advance(0.1)
    check(not shortcut:IsShown(), "legacy, own and sample entries do not light the Chronicle shortcut")
    service.Add("friendLevel", { who = who, level = 31, t = now - 20 })
    service.Add("level", { who = who, level = 31, t = now - 21 })
    service.Add("zone", { who = who, zone = "Desolace", t = now - 86400 })
    service.Add("zone", { who = who, zone = "Desolace", t = now - 86400 })
    mock.Advance(0.1)
    local widget = ns.UI.Feed.widget.chronicle
    check(widget.count:GetText() == "2", "widget tracks unread events")
    check(shortcut:IsShown() and shortcut.count:GetText() == "2" and shortcut.tip == ns.L.c_unread:format(2),
        "late arrivals count once, including a level reported twice")
    mock.Click(shortcut)
    local stories = bookFrames("story")
    check(tabButton("Friends").selected and window.kindFilter.dropdown.text:GetText() == ns.L.c_kind_new
        and #stories == 2 and stories[1].spark:IsShown() and stories[2].spark:IsShown(),
        "the shortcut opens new events and highlights cards and light lines")
    window.kindFilter.choose("progress")
    service.Add("death", { who = who, t = now - 10 })
    mock.Advance(0.1)
    check(shortcut.count:GetText() == "3" and #bookFrames("story") == 1, "filters do not reset new events")
    mock.Click(tabButton("Everyone"))
    check(shortcut.count:GetText() == "1" and service.UnreadCount() == 1,
        "leaving Friends only acknowledges entries loaded during that visit")
    check(widget.count:GetText() == "1", "widget keeps only unseen events when leaving Friends")
    mock.Click(widget)
    window:Hide()
    check(service.UnreadCount() == 0, "closing the window acknowledges the Friends book")
    check(widget.count:GetText() == "0", "widget clears its count when the Friends window closes")
    window:Show()
    check(not shortcut:IsShown() and not bookFrames("story")[1].spark:IsShown(),
        "the next visit restores all events without stale highlights")
    mock.Click(tabButton("Everyone"))
    for i = 1, 51 do
        service.Add("zone", { who = who, t = now - 1000 - i, zone = "Zone " .. i })
    end
    mock.Advance(0.1)
    mock.Click(shortcut)
    check(shortcut.count:GetText() == "51" and bookFrames("story")[1].story.count == 50,
        "each new event in a bundle counts and the first page still has its limit")
    mock.Click(tabButton("Everyone"))
    check(shortcut.count:GetText() == "1", "unloaded entries stay new")
    mock.Click(shortcut)
    check(#bookFrames("story") == 1, "the shortcut finds the remaining event after newer events were read")
    mock.Click(tabButton("Everyone"))
    FamulusDB.chronicle = saved
    mock.Click(tabButton("Everyone"))
end)()
local events, heads = bookFrames("story"), bookFrames("chapter")
check(#visibleRows() == 0 and #events == 6 and events[1].story.title == "Reached level 20"
    and events[1].story.chip.text == "Jaina Proudmoore",
    "everyone: all entries as events of a book, newest first (got " .. #events .. ")")
-- The part of the day a session that began at `timestamp` is named after.
local function partOfDay(timestamp)
    local hour = tonumber(date("%H", timestamp))
    return hour < 5 and "night" or hour < 11 and "morning" or hour < 14 and "midday"
        or hour < 18 and "afternoon" or hour < 23 and "evening" or "night"
end
local oldestEntry = math.huge
for _, entry in ipairs(Chronicle.Entries()) do
    oldestEntry = math.min(oldestEntry, entry.t)
end
check(#heads == 1 and heads[1].chapter.title == ns.L["c_when_today_" .. partOfDay(oldestEntry)]
    and heads[1].title:GetText() == heads[1].chapter.title and heads[1].chapter.small:find("^%d%d:%d%d") ~= nil
    and heads[1].chapter.sub:find("6 events", 1, true) ~= nil,
    "a session of play is a chapter, named after the part of the day it began in, with its time: "
        .. tostring(heads[1] and heads[1].chapter.title) .. " / " .. tostring(heads[1] and heads[1].chapter.small))
check(table.concat(heads[1].chapter.route or {}, ", ") == "Elwynn Forest, Westfall" and heads[1].routeShown == 2
    and heads[1].plates[1].text:GetText() == "Elwynn Forest" and heads[1].plates[2].text:GetText() == "Westfall"
    and heads[1].arrows[2]:IsShown(),
    "below the heading, the route through the player's zones: " .. table.concat(heads[1].chapter.route or {}, ", "))
check(events[1].onLeft and not events[2].onLeft and events[3].onLeft, "the cards alternate left and right of the line")
check(events[2].top > events[1].top and events[2].top < events[1].top + events[1].cardHeight
    and events[3].top >= events[1].top + events[1].cardHeight
    and events[2].top + events[2].cardHeight / 2 >= events[1].top + events[1].cardHeight / 2 + 30,
    "each side runs on by itself: a card reaches into the height of the one across, the dots keep apart")
check(events[1].story.chip and events[1].story.chip.text == "Jaina Proudmoore" and events[1].story.chip.class == nil
    and events[1].chipText:GetText() == "Jaina Proudmoore" and events[1].foot == nil
    and events[2].chipText:IsShown() and events[2].chipText:GetText() == (Chronicle.Character() or ""),
    "every card names whose event it is above it, not in the headline; the player's own name their character")
check(not events[1].number:IsShown() and not events[1].icon:IsShown()
    and events[1].photo:IsShown() and not events[1].dim:IsShown() and events[1].story.texture == ns.UI.gameIcons.level20
    and events[1].story.weight == "high" and events[1].bar:IsShown()
    and events[1].bar:GetHeight() == 22 and events[1].bar.mockPoint[1] == "TOPLEFT" and events[1].bar.mockPoint[5] < -6,
    "level 20 shows its own icon of the game, the number in it; a friend's weighs high too, its mark short at the top")
check(events[6].story.weight == "high" and events[6].bar:IsShown() and events[6].number:GetText() == "13"
    and events[3].story.kind == "boss" and events[3].story.weight == "high" and events[3].bar:IsShown()
    and events[2].story.weight == "medium" and not events[2].bar:IsShown()
    and events[6].card:GetHeight() > events[2].card:GetHeight() and events[6].picture:GetWidth() > events[2].picture:GetWidth(),
    "level-ups and bosses weigh high: a larger card with the mark of an active card")
check(events[4].story.kind == "death" and events[4].story.weight == "medium"
    and events[4].picture:GetWidth() == events[2].picture:GetWidth() and events[2].picture:GetWidth() < events[6].picture:GetWidth()
    and events[4].picture.mockPoint[4] == events[6].picture.mockPoint[4],
    "a death weighs medium, as friends react to it; the picture grows with the weight and stands at the left")
check(events[5].story.kind == "zone" and events[5].story.weight == "low" and events[5].story.line
    and not events[5].shape.border.parts[1]:IsShown() and events[5].shape.fill.parts[1]:IsShown() and events[5].sheen == nil
    and events[5].lineWhen.mockPoint[1] == "TOPRIGHT"
    and events[5].lineWho.mockPoint[1] == "TOPLEFT" and events[5].lineWho.mockPoint[5] == 0
    and events[5].picture.mockPoint[5] < -(8 + 7)
    and events[5].lineRows[1]:IsShown() and events[5].lineRows[1]:GetText() == "Discovered Westfall" and not events[5].lineRows[2]
    and events[5].picture:IsShown() and events[5].picture:GetWidth() == 28 and events[5].photo:IsShown()
    and events[5].story.texture == ns.UI.gameIcons.zone
    and events[5].lineWhen:GetText():match("^%d%d:%d%d$") ~= nil and events[5].lineWho:GetText() == (Chronicle.Character() or "")
    and events[5].lineRows[1].mockPoint[5] < 0 and events[5].cardHeight < events[2].cardHeight
    and events[5].card:GetWidth() == events[2].card:GetWidth() and events[5].story.whose == Chronicle.Character()
    and events[5].card.mockPoint[1] == (events[5].onLeft and "TOPRIGHT" or "TOPLEFT"),
    "a zone discovered is no card: like one with its head outside, whose and when above a ground with the small picture and what happened, without the level, as wide as a medium card")
do -- several zones in a row: one line each, the picture as small as for one
    local part = CreateFrame("Frame")
    local one = ns.UI.ChronicleLine(part, { kind = "zone", whose = "Mira", when = "20:02", title = "Discovered A" }, 278)
    local height = ns.UI.ChronicleLine(part, { kind = "zone", whose = "Mira", when = "20:02 – 21:14", count = 3,
        lines = { "Discovered A", "Discovered B", "Discovered C" } }, 278)
    check(part.lineRows[3]:IsShown() and part.lineRows[3]:GetText() == "Discovered C" and part.lineRows[2].mockPoint[5] < part.lineRows[1].mockPoint[5]
        and part.picture:GetHeight() == 28 and part.picture.mockPoint[1] == "TOPLEFT" and height > one,
        "a bundle of zones names each on a line of its own; the picture keeps its size at the top")
    ns.UI.ChronicleLine(part, { kind = "zone", whose = "Mira", when = "20:02", title = "Discovered A" }, 278)
    check(not part.lineRows[2]:IsShown(), "a line used again hides the rows it no longer needs")
end
do
    local same = true
    for index = 1, 6 do
        local picture, title = events[index].picture, events[index].title
        same = same and (index == 5 or title.mockPoint[4] - picture.mockPoint[4] - picture:GetWidth()
            == events[1].title.mockPoint[4] - events[1].picture.mockPoint[4] - events[1].picture:GetWidth())
    end
    check(same, "the text keeps the same distance from the picture on every card")
end
check(events[4].card:GetWidth() == events[2].card:GetWidth() and events[2].card:GetWidth() == events[6].card:GetWidth()
    and events[5].card:GetWidth() == events[6].card:GetWidth()
    and events[6].card:GetWidth() == (window.book:GetWidth() - 44) / 2
    and events[2].card.mockPoint[1] == (events[2].onLeft and "TOPRIGHT" or "TOPLEFT"),
    "every card is as wide as its side of the book, whatever its weight, and keeps to the line")
check(events[1].chipText:IsShown() and events[1].picture.mockPoint[5] <= -(8 + ns.UI.BookPad) and events[1].strip == nil
    and events[1].time:IsShown() and events[1].time.mockPoint[1] == "TOPRIGHT" and events[1].mark == nil
    and events[1].kindIcon == nil and events[1].chipText.mockPoint[1] == "RIGHT"
    and events[1].sheen == nil and events[1].bar.mockPoint[5] < -8
    and events[1].dot:IsShown() and events[1].dot.glow:IsShown()
    and events[5].dot:GetWidth() < events[2].dot:GetWidth() and events[2].dot:GetWidth() < events[1].dot:GetWidth()
    and events[1].dot.glow:GetWidth() == events[1].dot:GetWidth() * 3
    and events[2].dot:IsShown() and not events[2].dot.glow:IsShown() and events[4].dot:IsShown() and not events[4].dot.glow:IsShown(),
    "whose and when stand above the card, the time at the right, and the card's look begins below them; on the line a dot, larger with the weight, glowing only for a heavy event")
do
    local top = math.floor(math.max(events[2].chipText:GetStringHeight(), events[2].time:GetStringHeight()) + 8 + 0.5)
    check(events[1].story.weight == "high" and events[1].cardHeight == top + 2 * ns.UI.BookPad + 56
        and events[1].picture.mockPoint[4] == ns.UI.BookPad and events[1].picture.mockPoint[5] == -(top + ns.UI.BookPad)
        and events[1].place == nil and events[1].detail:GetText() == "Duskwood",
        "a heavy card has no foot either: as high as its picture and the room around it, the place below the title ("
            .. events[1].cardHeight .. ")")
    check(events[2].story.weight == "medium" and events[2].cardHeight == top + 2 * ns.UI.BookPad + 36
        and events[2].picture.mockPoint[5] == -(top + ns.UI.BookPad),
        "a medium card as high as its smaller picture and the room around it (" .. events[2].cardHeight .. ")")
    do
        local UI = ns.UI
        local part = CreateFrame("Frame", nil, window)
        local long = { kind = "death", title = string.rep("Stormwind ", 8), detail = string.rep("Duskwood ", 6),
            reaction = { icon = "sad", count = 12 } }
        local short = { kind = "death", title = "Fallen", reaction = long.reaction }
        local oldFont, oldAccent = ns:GetOption("general", "font"), ns:GetOption("general", "accent")
        for _, font in ipairs({ "inter", "openSans" }) do
            ns:SetOption("general", "font", font)
            for _, accent in ipairs(UI.accents) do
                ns:SetOption("general", "accent", accent)
                local tall = UI.ChronicleCard(part, long, 260)
                local wide = part.title:GetWidth()
                check(part.react.mockPoint[1] == "TOP" and part.react.mockPoint[2] == part.picture
                    and part.detail:GetWidth() == wide and part.title.font == UI.fonts.medium,
                    font .. " / " .. accent .. " gives wrapped stories the reaction column")
                local small = UI.ChronicleCard(part, short, 260)
                check(small < tall and part.title:GetWidth() < wide and part.react.mockPoint[1] == "RIGHT",
                    "a reused short story keeps its compact reaction")
            end
        end
        ns:SetOption("general", "font", oldFont)
        ns:SetOption("general", "accent", oldAccent)
    end
    check(events[4].react.mockPoint[1] == "RIGHT"
        and events[4].react.mockPoint[5] == -(top + ns.UI.BookPad + (events[4].cardHeight - top - 2 * ns.UI.BookPad) / 2),
        "its reaction button stands at the right in the middle")
end
check(events[4].photo:IsShown() and not events[4].icon:IsShown() and not events[4].number:IsShown()
    and events[4].story.texture == ns.UI.gameIcons.death and events[4].story.title == "Fallen"
    and events[4].detail:GetText() == "Westfall" and events[4].story.detail == "Westfall" and events[4].story.place == nil and events[4].time:GetText():match("^%d%d:%d%d$") ~= nil
    and events[5].story.title == "Discovered Westfall" and events[1].detail:GetText() == "Duskwood"
    and events[2].time:GetText():match("^%d%d:%d%d$") ~= nil and not events[2].react:IsShown(),
    "other events show an icon of the game; the time stands above the card, the place quiet below the title")
do -- more than a page: a button below the book shows the next one
    local saved = FamulusDB.chronicle
    local entries = {}
    for i = 1, 260 do
        entries[i] = { k = "level", t = time() - 6000 + i * 10, level = i }
    end
    FamulusDB.chronicle = { entries = entries, friends = {} }
    mock.Click(tabButton("My journey"))
    mock.Click(tabButton("Everyone"))
    local function Shown()
        local count = 0
        for _, event in ipairs(window.book.events) do
            count = count + (event:IsShown() and 1 or 0)
        end
        return count
    end
    local more = window.book.more
    check(Shown() == 50 and more and more:IsShown() and more.label:GetText() == "Show older events",
        "a book of more than 50 events shows 50 and a button for older ones: " .. Shown())
    mock.Click(more)
    check(Shown() == 100 and more:IsShown(), "the button shows the next 50: " .. Shown())
    mock.Click(more)
    mock.Click(more)
    check(Shown() == 200 and not more:IsShown() and window.book.footer:IsShown()
        and window.book.footer:GetText() == "Older events are kept, but not shown here.",
        "after four pages the button gives way to a closing line: " .. Shown())
    mock.Click(tabButton("My journey"))
    mock.Click(tabButton("Everyone"))
    check(Shown() == 50, "another tab starts again at one page")
    FamulusDB.chronicle = saved
    mock.Click(tabButton("My journey"))
    mock.Click(tabButton("Everyone"))
end
do -- My journey with other characters: the one playing, another chosen in the rail, or all
    local saved, Character = FamulusDB.chronicle, ns.ChronicleService.Character
    local me = "Kip Hollow"
    ns.ChronicleService.Character = function()
        return me
    end
    FamulusDB.chronicle = { entries = { { k = "level", t = time() - 200, level = 20, c = me, zone = "Westfall" } }, friends = {} }
    local oldProfessions = mock.state.professions
    mock.state.professions = { { name = "Mining", rank = 140, id = 186 } }
    mock.Click(tabButton("My journey"))
    check(window.rail.cards[1].spec.kind ~= "select" and not (window.journeyFilter and window.journeyFilter:IsVisible()),
        "one character: no choice of characters")
    table.insert(FamulusDB.chronicle.entries, 1, { k = "death", t = time() - 300, level = 41, c = "Twink Alt", zone = "Tanaris" })
    mock.Click(tabButton("Everyone"))
    local chapter = bookFrames("chapter")[1].chapter
    check(chapter.route == nil and chapter.sub == ns.Plural("c_ch_events", 2):format(2),
        "two characters in the same session have no shared route or level range")
    mock.Click(tabButton("My journey"))
    local choice = window.rail.cards[1]
    check(choice.shape:Look().fill.token == "infoPanel" and choice.shape:Look().fill.level == 1,
        "a character choice uses a recessed panel in the shared rail")
    check(choice.spec.kind == "select" and choice.select.dropdown.text:GetText() == me
        and choice.spec.values[1].value == me and choice.spec.values[2].value == "Twink Alt"
        and #bookFrames("story") == 1 and window.journeyFilter:IsVisible()
        and window.journeyFilter.only.label:GetText() == "Only " .. me
        and window.journeyFilter.all.label:GetText() == "All characters",
        "two characters: the one playing chosen and first, its events alone, the filter above the book")
    mock.Click(window.journeyFilter.all)
    local cards = window.rail.cards
    local week = cards[2].spec
    check(#bookFrames("story") == 2 and choice.select.dropdown.text:GetText() == ns.L.c_all_characters
        and week.note == ns.L.c_all_characters and week.stats[1].label == ns.L.o_liveFeed_level
        and week.stats[1].value == "1" and week.stats[2].value == "1" and not cards[3]:IsVisible(),
        "All characters counts both characters' recorded events without a current level or professions")
    -- An own entry from before characters were noted.
    table.insert(FamulusDB.chronicle.entries, { k = "level", t = time() - 100, level = 21 })
    choice.spec.onSelect("Twink Alt")
    check(#bookFrames("story") == 1 and choice.select.dropdown.text:GetText() == "Twink Alt"
        and window.journeyFilter.only.label:GetText() == "Only Twink Alt",
        "another character chosen in the rail: its events alone")
    week, chapter = cards[2].spec, bookFrames("chapter")[1].chapter
    check(week.note == "Twink" and week.stats[1].value == "0" and week.stats[2].value == "1"
        and not cards[3]:IsVisible() and table.concat(chapter.route or {}, ",") == "Tanaris"
        and chapter.sub:find(ns.L.c_ch_level:format(41), 1, true), "the alt's week, level and route tell only its own story")
    choice.spec.onSelect(me)
    week = cards[2].spec
    check(#bookFrames("story") == 2 and week.stats[1].plus == "+2" and week.stats[2].value == "0"
        and cards[3]:IsVisible() and cards[3].spec.bars[1].label == "Mining",
        "legacy entries count for the current character in both book and rail, with their live professions")
    mock.Click(tabButton("Everyone"))
    mock.Click(tabButton("My journey"))
    check(window.rail.cards[1].select.dropdown.text:GetText() == me, "another tab forgets the choice")
    me = nil
    mock.Click(tabButton("Everyone"))
    mock.Click(tabButton("My journey"))
    check(cards[1].spec.current == "Kip Hollow" and #bookFrames("story") == 1
        and cards[2].spec.stats[1].label == ns.L.o_liveFeed_level and not cards[3]:IsVisible(),
        "without a player name, the picker and book agree on the latest named character and omit live values")
    FamulusDB.chronicle, ns.ChronicleService.Character = saved, Character
    mock.state.professions = oldProfessions
    mock.Click(tabButton("Everyone"))
end
do -- a text taller than the picture makes the card taller; a place adds a line below the title
    local part = CreateFrame("Frame")
    local story = { kind = "boss", weight = "high", title = string.rep("Fallen ", 14), when = "21:14" }
    local without = ns.UI.ChronicleCard(part, story, 222)
    story.place = "Duskwood"
    local with = ns.UI.ChronicleCard(part, story, 222)
    check(with > without and part.detail:IsShown() and part.detail:GetText() == "Duskwood" and part.time:GetText() == "21:14",
        "a long text makes a card taller, and the place stands on a line of its own (" .. without .. " / " .. with .. ")")
end
do
    ns:SetOption("general", "timeFormat", "12h")
    mock.Advance(0.1)
    local twelve, head = bookFrames("story"), bookFrames("chapter")[1]
    check(twelve[4].time:GetText():match("^%d%d?:%d%d [AP]M$") ~= nil and twelve[4].detail:GetText():find("Westfall", 1, true) ~= nil
        and head.chapter.small:find("^%d%d?:%d%d [AP]M") ~= nil,
        "on the 12-hour clock the book writes its times with AM and PM: " .. twelve[4].time:GetText() .. " / " .. head.chapter.small)
    ns:SetOption("general", "timeFormat", "24h")
    mock.Advance(0.1)
    check(bookFrames("story")[4].time:GetText():match("^%d%d:%d%d$") ~= nil, "and back on 24 hours")
end
check(window.scroll.content:GetHeight() >= window.book:GetHeight() and window.book:GetHeight() > 6 * 40,
    "the page is as long as its book")
check(heads[1].small:IsShown() and heads[1].sub:IsShown() and heads[1].left:IsShown() and heads[1].right:IsShown()
    and heads[1].height < 80, "a chapter's heading is one line between two lines, and the route below it")
-- Beside the book a rail that stays put: the week in numbers and the friends.
local rail = window.rail
local function railCard(kind)
    for _, card in ipairs(rail.cards) do
        if card:IsVisible() and card.spec.kind == kind then
            return card
        end
    end
end
check(window.book.width == 600 and window.railScroll:IsShown() and window.railDivider:IsShown() and railCard("stats") and railCard("people"),
    "the book leaves room for a rail with the week and the friends")
local week = railCard("stats").spec.stats
check(week[1].plus == "+1" and week[2].value == "1" and week[3].value == "1" and week[4].value == "0",
    "the week in numbers: a level gained, a death, a new zone, no profession")
local people = railCard("people")
check(#people.spec.people == 1 and people.spec.people[1].name == "Jaina Proudmoore" and people.spec.people[1].level == "Level 20"
    and people.spec.people[1].line:find("^%d%d:%d%d  ·  Reached level 20") ~= nil and not people.spec.people[1].online,
    "a friend with their level and latest event, the time first, offline")
do -- a click on a friend narrows the book to them, a second one widens it again
    mock.Click(people.rows[1])
    check(#bookFrames("story") == 1 and bookFrames("story")[1].story.chip and window.bookFilter:IsVisible()
        and window.bookFilter.text:GetText() == "Only events of Jaina Proudmoore" and railCard("people").rows[1].selected
        and not railCard("stats"),
        "a click on a friend shows only their events, and says so above the book")
    local only = window.book.events[1]
    local cardFrames = #window.book.events
    check(only.card:GetWidth() == 400 and only.onLeft == nil
        and only.card.mockPoint[4] == (window.book:GetWidth() - 400) / 2 and not only.dot:IsShown() and not only.tick:IsShown(),
        "one person's book is one column: every card 400 px wide, centred on the line; the first has no dot above it")
    mock.Click(window.bookFilter.clear)
    check(#bookFrames("story") == 6 and not window.bookFilter:IsVisible() and #window.book.events == cardFrames
        and not window.book.events[2].onLeft and window.book.events[3].onLeft
        and window.book.events[1].dot:IsShown() and window.book.events[1].tick:IsShown(),
        "show all brings the whole book back, cards on both sides again, each dot beside its card, in the same card frames")
    do -- the dropdown narrows the book to a kind of event; "All events" lifts it
        local box = window.kindFilter
        check(box:IsVisible() and box.dropdown.text:GetText() == "All events", "every book of events offers a choice of kinds")
        box.choose("deaths")
        check(box.reset:IsVisible() and box.dropdown.filterTint.level == 1, "a filtered book offers a local reset")
        mock.Click(box.reset)
        check(not box.reset:IsVisible() and box.dropdown.filterTint.level == 0, "reset restores a neutral dropdown")
        box.choose("deaths")
        local stories = bookFrames("story")
        local onlyDeaths = #stories > 0 and #stories < 6
        for _, frame in ipairs(stories) do
            onlyDeaths = onlyDeaths and frame.story.kind == "death"
        end
        check(onlyDeaths and box.dropdown.text:GetText() == "Deaths", "narrowed to deaths, the book shows deaths alone and says so")
        box.choose("items")
        check(#bookFrames("story") == 0 and not window.book:IsVisible() and window.kindFilter:IsVisible(),
            "a kind not in the book leaves it empty, with the dropdown still there to widen it")
        mock.Click(visibleRows()[1].button)
        check(#bookFrames("story") == 6 and box.dropdown.text:GetText() == "All events",
            "the empty chronicle restores all events without changing tabs")
        box.choose("items")
        mock.Click(tabButton("My journey"))
        check(window.kindFilter.dropdown.text:GetText() == "All events", "another tab forgets the choice")
        mock.Click(tabButton("Everyone"))
        box.choose("all")
        check(#bookFrames("story") == 6, "all events bring the whole book back")
    end
    local host = CreateFrame("Frame")
    host:Hide() -- out of sight, so bookFrames does not count it
    local single = ns.UI.SingleRowBook(host, 600)
    local mine = {}
    for _, entry in ipairs(Chronicle.Entries()) do
        if not entry.who and #mine < 2 then
            mine[#mine + 1] = entry
        end
    end
    single:SetChapters({ ns.UI.ChronicleChapter(mine) })
    local a, b = single.events[1], single.events[2]
    local trail, line = single.trails[1], single.segments[1]
    local lineMiddle = line.mockPoint[4] + line:GetWidth() / 2
    -- 26 between two lines, 44 where a card (medium or high) stands on either side
    local gap = (a.story.weight == "low" and b.story.weight == "low") and 26 or 44
    check(b.dot:IsShown() and b.dot.mockPoint[4] == lineMiddle and line.mockPoint[4] == math.floor(line.mockPoint[4])
        and b.dot.mockPoint[5] == gap / 2 and b.dot:GetWidth() == 5 and b.top == a.top + a.cardHeight + gap,
        "in one column the dot sits in the gap between two cards, on the middle of the line, which keeps to whole pixels")
    check(trail.above:IsShown() and trail.below:IsShown() and trail.above:GetHeight() == 14
        and trail.above.mockPoint[1] == "BOTTOMLEFT" and trail.below.mockPoint[1] == "TOPLEFT",
        "the line reaches out above the first card and below the last, fading out")
    local zigzag = ns.UI.ZigzagBook(host, 600)
    zigzag:SetChapters({ ns.UI.ChronicleChapter(mine) })
    local zigzagTrail = zigzag.trails[1]
    check(not zigzagTrail.above:IsShown() and not zigzagTrail.below:IsShown() and zigzag.events[1].dot.mockPoint[4] == lineMiddle,
        "in the zigzag the line ends at its cards, and each dot sits on its middle too")
    for _, book in ipairs({ single, zigzag }) do -- a full hour between two cards
        local chapter = ns.UI.ChronicleChapter(mine)
        chapter.events[2].mark = "21:00"
        book:SetChapters({ chapter })
        local mark, upper, lower = book.marks[1], book.segments[1], book.segments[2]
        local first, second = book.events[1], book.events[2]
        check(mark:IsShown() and mark.text:GetText() == "21:00" and book.marksUsed == 1
            and mark.top >= first.top + first.cardHeight + 20 and second.top >= mark.top + 16 + 20
            and -upper.mockPoint[5] + upper:GetHeight() == mark.top - 16 and lower.mockPoint[5] == -(mark.top + 16 + 16),
            "a full hour stands across the book between two cards, the line broken around its time")
        book:SetChapters({ ns.UI.ChronicleChapter(mine) })
        check(not mark:IsShown() and not book.segments[2]:IsShown(), "without it the hour and the second piece of line go")
    end
    do -- the chronicle marks each full hour between two cards (the newest first)
        local function At(hour, min)
            local clock = date("*t")
            clock.hour, clock.min, clock.sec = hour, min, 0
            return time(clock)
        end
        local saved = Chronicle.Entries
        local fake = {
            { kind = "level", level = 20, t = At(19, 50) }, -- the player's own levels stay single cards
            { kind = "level", level = 21, t = At(20, 10) },
            { kind = "level", level = 22, t = At(20, 40) },
            { kind = "level", level = 23, t = At(22, 5) },
        }
        Chronicle.Entries = function() return fake end
        local chapters = ns.UI.ChronicleBook(function() return true end)
        Chronicle.Entries = saved
        local marks = {}
        for _, event in ipairs(chapters[1].events) do
            marks[#marks + 1] = event.mark or "-"
        end
        check(#chapters == 1 and table.concat(marks, " ") == "- " .. ns.FormatTime(At(22, 0)) .. " - " .. ns.FormatTime(At(20, 0)),
            "a mark names the full hour the card above began in, once per gap")
    end
    mock.Click(railCard("people").rows[1])
    mock.Click(tabButton("My journey"))
    check(window.book:IsShown() and window.book.events[1].card:GetWidth() == 400 and not window.book.events[1].tick:IsShown(),
        "my journey is one person's book as well: one column")
    mock.Click(tabButton("Everyone"))
    check(#bookFrames("story") == 6, "another tab forgets the choice")
end
do -- the class beside a friend's name in the rail, and the character name behind an alias
    local first = bookFrames("story")[1]
    check(first.chipClass == nil and first.chipText:IsShown()
        and people.rows[1].initial:IsShown() and not people.rows[1].class:IsShown(),
        "above the book's card the person's name alone, without a class icon; while the class is not known the rail shows the initial")
    Chronicle.Class("Jaina Proudmoore", "MAGE")
    ns.AliasService.Set("Jaina Proudmoore", "Anna")
    mock.Advance(0.1)
    first = bookFrames("story")[1]
    local row = railCard("people").rows[1]
    check(first.chipText:IsShown()
        and row.class:IsShown() and not row.initial:IsShown() and not row.avatar:IsShown(),
        "a known class shows its icon in the rail; above the book's card the name alone")
    check(first.chipText:GetText() == "Anna (Jaina Proudmoore)" and row.name:GetText() == "Anna (Jaina Proudmoore)"
        and (first.story.detail == nil or not first.story.detail:find("Proudmoore", 1, true)),
        "under an alias, the character name stands in brackets behind it")
    mock.Click(row)
    check(window.bookFilter.text:GetText() == "Only events of Anna (Jaina Proudmoore)", "above the narrowed book as well")
    mock.Click(window.bookFilter.clear)
    ns:SetOption("general", "chronicleNames", false)
    mock.Advance(0.1)
    first = bookFrames("story")[1]
    check(first.chipText:GetText() == "Anna" and railCard("people").rows[1].name:GetText() == "Anna",
        "switched off, the alias stands alone")
    ns:SetOption("general", "chronicleNames", true)
    ns.AliasService.Set("Jaina Proudmoore", nil)
    FamulusDB.chronicle.classes = nil
    mock.Advance(0.1)
end
do -- the guild roster and the friends list tell classes; shown, the chronicle remembers them
    local guildBefore, friendsBefore = mock.state.guild, mock.state.friends
    mock.state.guild = { { name = "Jaina Proudmoore-Forever", class = "PRIEST" }, { name = "Thrall Hellscream-Forever", class = "SHAMAN" } }
    mock.Click(tabButton("My journey"))
    check(Chronicle.Class("Jaina Proudmoore") == nil, "a tab without friends does not look at the lists")
    mock.Click(tabButton("Everyone"))
    check(Chronicle.Class("Jaina Proudmoore") == "PRIEST"
        and railCard("people").rows[1].class:IsShown(),
        "the guild roster tells the class of a member who is offline, shown at once in the rail")
    check(Chronicle.Class("Thrall Hellscream") == nil, "only of people the chronicle tells of")
    mock.state.guild = nil
    mock.state.friends = { { name = "Jaina Proudmoore", guid = "Player-1-JAINA", connected = true, level = 20, className = "Mage" } }
    mock.Click(tabButton("Friends"))
    check(Chronicle.Class("Jaina Proudmoore") == "MAGE",
        "the friends list tells it of a friend who is online")
    mock.state.friends = {}
    mock.Click(tabButton("Everyone"))
    check(Chronicle.Class("Jaina Proudmoore") == "MAGE" and railCard("people").rows[1].class:IsShown(),
        "gone from the lists, the class stays")
    mock.state.guild, mock.state.friends = guildBefore, friendsBefore
    FamulusDB.chronicle.classes = nil
    mock.Click(tabButton("My journey"))
    mock.Click(tabButton("Everyone"))
end
do -- what repeats right away shares a card
    local now = time()
    Chronicle.Add("death", { zone = "Duskwood", level = 13, t = now - 50 })
    Chronicle.Add("death", { zone = "Duskwood", level = 13, t = now - 51 })
    Chronicle.Add("death", { zone = "Duskwood", level = 12, t = now - 52 })
    Chronicle.Add("level", { level = 22, who = "Jaina Proudmoore", t = now - 53 })
    Chronicle.Add("level", { level = 21, who = "Jaina Proudmoore", t = now - 700 })
    mock.Advance(0.1)
    local deaths, levels
    for _, event in ipairs(bookFrames("story")) do
        if event.story.count and event.story.kind == "death" then
            deaths = event
        elseif event.story.count then
            levels = event
        end
    end
    check(#bookFrames("story") == 8 and bookFrames("chapter")[1].chapter.sub:find("11 events", 1, true) ~= nil,
        "five entries, two cards; the chapter still counts every event")
    check(deaths and deaths.story.title == "Fallen 3 times" and deaths.story.detail == "Duskwood"
        and deaths.badge:IsShown() and deaths.badgeText:GetText() == "3"
        and deaths.time:GetText() == date("%H:%M", now - 52)
        and deaths.detail:GetText() == "Duskwood",
        "deaths in one place: one card, how often in the corner, below only where; seconds apart, only the first time")
    check(levels and levels.story.title == "Reached levels 21 to 22" and levels.number:GetText() == "22"
        and not levels.badge:IsShown() and levels.story.chip.text == "Jaina Proudmoore"
        and levels.time:GetText() == date("%H:%M", now - 700) .. " – " .. date("%H:%M", now - 53),
        "a friend's levels in a row: one card, from the first time to the last when they lie apart")
    Chronicle.Add("death", { zone = "Elwynn Forest", level = 9, with = { "Mira Sturmfeder" }, t = now - 60 })
    mock.Advance(0.1)
    deaths = nil
    for _, event in ipairs(bookFrames("story")) do
        if event.story.kind == "death" and not event.story.count then
            deaths = event
        end
    end
    check(deaths and deaths.story.title == "Fallen" and deaths.story.detail == "Elwynn Forest\nwith Mira",
        "a death in a group: below the place a line of its own for who was there: " .. tostring(deaths and deaths.story.detail))
    local entries = Chronicle.Entries()
    for index = #entries, 1, -1 do
        if entries[index].t <= now - 50 and entries[index].t >= now - 700 then
            table.remove(entries, index)
        end
    end
    mock.Click(tabButton("My journey"))
    mock.Click(tabButton("Everyone"))
end
do -- a pause of two hours begins a new chapter; a night past midnight stays one
    local base = os.date("*t", time() - 5 * 3600) -- the day the night belongs to
    local function at(daysBack, hour, minute)
        return os.time({ year = base.year, month = base.month, day = base.day - daysBack, hour = hour, min = minute, sec = 0 })
    end
    local function add(kind, entry, t)
        entry.t, entry.sessionTest = t, true
        Chronicle.Add(kind, entry)
    end
    -- Yesterday evening, through three zones; a friend somewhere else.
    add("death", { zone = "Duskwood", level = 14 }, at(1, 20, 0))
    add("level", { zone = "Duskwood", level = 15 }, at(1, 20, 10))
    add("level", { who = "Jaina Proudmoore", zone = "Ashenvale", level = 22 }, at(1, 20, 20))
    add("zone", { zone = "Redridge Mountains", level = 15 }, at(1, 20, 40))
    add("death", { zone = "Duskwood", level = 15 }, at(1, 21, 0))
    -- A night two days ago that ran past midnight.
    add("death", { zone = "Westfall", level = 13 }, at(2, 23, 15))
    add("zone", { zone = "Duskwood", level = 13 }, at(1, 0, 40))
    -- A long afternoon three days ago through many zones.
    for index = 1, 14 do
        add("zone", { zone = string.format("Zone Number %02d", index), level = 12 }, at(3, 12, index * 5))
    end
    mock.Click(tabButton("My journey"))
    mock.Click(tabButton("Everyone"))
    local chapters = bookFrames("chapter")
    check(#chapters == 4, "four sessions of play, four chapters (got " .. #chapters .. ")")
    local evening, night, long = chapters[2] and chapters[2].chapter, chapters[3] and chapters[3].chapter, chapters[4]
    check(evening and evening.title == "Yesterday evening" and evening.small == "20:00 – 21:00"
        and evening.sub == "Level 14 to 15  ·  5 events",
        "yesterday's session: its part of the day, from when to when, levels and events: "
            .. tostring(evening and evening.title) .. " / " .. tostring(evening and evening.small) .. " / " .. tostring(evening and evening.sub))
    check(evening and table.concat(evening.route, ", ") == "Duskwood, Redridge Mountains, Duskwood",
        "the route follows the player in the order of time, a zone again where they went back; a friend's zone is not part of it")
    local nightDay = at(2, 23, 15) - 5 * 3600
    check(night and night.title == ns.L.c_when_day_night:format(ns.L["c_weekday_" .. date("%w", nightDay)])
        and night.small == date("%Y-%m-%d", nightDay) and night.sub:find("2 events", 1, true) ~= nil,
        "a night past midnight is one chapter, named after the evening it began: "
            .. tostring(night and night.title) .. " / " .. tostring(night and night.small))
    check(long and long.routeShown < 15 and long.plates[1].text:GetText() == "…"
        and long.plates[long.routeShown].text:GetText() == "Zone Number 14" and long.arrows[2]:IsShown()
        and not long.plates[long.routeShown + 1]:IsShown(),
        "a route too long for the book gives up its oldest zones: " .. tostring(long and long.routeShown))
    local entries = Chronicle.Entries()
    for index = #entries, 1, -1 do
        if entries[index].sessionTest then
            table.remove(entries, index)
        end
    end
    mock.Click(tabButton("My journey"))
    mock.Click(tabButton("Everyone"))
    check(#bookFrames("chapter") == 1 and not chapters[2]:IsVisible(), "the chapters no longer needed are hidden")
    do -- (the arrows start at index 2: the client's Lua counts no length for two or three of them)
        local stale = false
        for _, head in ipairs(chapters) do
            for index, arrow in pairs(head.arrows) do
                stale = stale or (head:IsVisible() and arrow:IsShown() and index > head.routeShown)
            end
        end
        check(not stale, "a chapter heading used again shows no arrows of its last route")
    end
    do -- a tween that ends may cancel one that began before it
        ns.UI.Tween("test-slide", 10, function() end)
        ns.UI.Tween("test-fade", 0.01, function(progress)
            if progress >= 1 then
                ns.UI.CancelTween("test-slide")
            end
        end)
        check(pcall(mock.Advance, 0.1), "a tween that ends and cancels an older one does not break the others")
    end
    do -- the reaction bar's buttons are sized for the button that opens it, never built anew
        local Picker = ns.UI.ReactionPicker
        local function owner(size, iconSize)
            local button = ns.UI.ReactionButton(UIParent, size, iconSize)
            Picker.Attach(button, function()
                return { choices = { "cheer", "clap", "fire" }, pick = function() end }
            end)
            return button
        end
        local function hold(button)
            button.mouseOver = true
            button.scripts.OnMouseDown(button, "LeftButton")
            mock.Advance(0.5)
            button.scripts.OnMouseUp(button, "LeftButton")
            button.mouseOver = nil
        end
        local big, small = owner(32, 18), owner(24, 14)
        hold(big)
        hold(small)
        local frames = #mock.frames
        hold(big)
        local options = Picker.Shown()
        local bigOpen = Picker.IsOpenFor(big) and options[1]:GetHeight() == 32 and options[1].icon:GetHeight() == 18
        hold(small)
        options = Picker.Shown()
        check(bigOpen and Picker.IsOpenFor(small) and options[1]:GetHeight() == 24 and options[1].icon:GetHeight() == 14
            and #mock.frames == frames,
            "opened from buttons of different sizes, the bar's own are sized anew and no frame is made (made "
            .. (#mock.frames - frames) .. ")")
        Picker.Close()
        big:Hide()
        small:Hide()
    end
end
do -- my journey: the week and the professions
    mock.state.professions = { { name = "Tailoring", rank = 92, id = 197 } }
    mock.Click(tabButton("My journey"))
    local bars = railCard("bars")
    check(railCard("stats") and bars and bars.spec.bars[1].label == "Tailoring" and bars.spec.bars[1].value == 92
        and bars.spec.bars[1].max == 300 and bars.bars[1].value:GetText() == "92 / 300",
        "my journey: the week, and the character's professions with their points")
    mock.state.professions = nil
end
do -- friends: their stats each; who is online stands in the sidebar only
    Chronicle.Stats("Jaina Proudmoore", { level = 21, numbers = { [60] = 12, [107] = 3456 } })
    mock.state.friends = { { name = "Jaina Proudmoore", guid = "Player-1-JAINA", connected = true, level = 21 } }
    mock.Click(tabButton("Friends"))
    local brief = railCard("brief")
    check(brief and brief.spec.level == "Level 21" and brief.spec.online == nil and brief.spec.stats[1].value == "12"
        and brief.spec.stats[1].label == "Deaths" and brief.spec.stats[3].value == "-",
        "friends: their stats with their numbers, without online or offline")
    mock.Click(brief.rows[1])
    check(#bookFrames("story") == 1 and window.bookFilter:IsVisible(), "their stats narrow the book as well")
    FamulusDB.chronicle.stats = nil
    mock.state.friends = {}
    mock.Click(tabButton("Everyone"))
end
mock.Click(tabButton("My journey"))
mock.Advance(0.1)
events = bookFrames("story")
check(#events == 5 and events[1].story.title == "Challenge completed: Challenge 501"
    and events[1].story.chip.text == Chronicle.Character() and events[1].chipText:IsShown(),
    "my journey: only my own")
mock.Click(tabButton("Friends"))
mock.Advance(0.1)
check(#bookFrames("story") == 1 and #visibleRows() == 0, "friends: only theirs")
do -- an item is shown with the game's icon of it, in its own colours
    Chronicle.Add("item", { item = 211527, name = "Cozy Sleeping Bag", who = "Jaina Proudmoore" })
    local function itemEvent()
        mock.Click(tabButton("My journey"))
        mock.Advance(0.1)
        mock.Click(tabButton("Friends"))
        mock.Advance(0.1)
        for _, event in ipairs(bookFrames("story")) do
            if event.story.kind == "item" then
                return event
            end
        end
    end
    local event = itemEvent()
    check(event and event.story.texture == ns.UI.gameIcons.item and event.photo:IsShown() and not event.icon:IsShown(),
        "an item the client has no icon for shows the icon of its kind")
    check(event and event.story.kicker == "Item received" and event.kicker:GetText() == "Item received"
        and event.story.title == "Cozy Sleeping Bag"
        and event.story.detail == nil and event.story.place == nil and not event.detail:IsShown()
        and event.card:GetWidth() == math.floor((window.book:GetWidth() - 44) / 2 + 0.5),
        "a special item's card: quiet above, \"Item received\"; the item is the title; no place; as wide as a heavy card: " .. tostring(event and event.story.title))
    mock.state.itemIcons = { [211527] = 134400 }
    event = itemEvent()
    check(event and event.story.texture == 134400 and event.photo:IsShown() and not event.icon:IsShown()
        and not event.number:IsShown() and event.photo:GetWidth() < event.picture:GetWidth(),
        "an item shows its own icon inside the frame")
    -- The picture of an item or an ability shows the game's tooltip of it.
    local shownItem, shownSpell, hidden = nil, nil, 0
    GameTooltip.SetItemByID = function(_, id)
        shownItem = id
    end
    GameTooltip.SetSpellByID = function(_, id)
        shownSpell = id
    end
    local hide = GameTooltip.Hide
    GameTooltip.Hide = function(self)
        hidden = hidden + 1
        return hide(self)
    end
    event.picture.scripts.OnEnter(event.picture)
    event.picture.scripts.OnLeave(event.picture)
    check(shownItem == 211527 and shownSpell == nil and hidden == 1 and event.picture.mouseEnabled ~= false,
        "hovering an item's picture shows the item's tooltip, leaving hides it")
    Chronicle.Add("ability", { ability = "riding", who = "Jaina Proudmoore", t = time() - 60 })
    itemEvent()
    local plain
    for _, each in ipairs(bookFrames("story")) do
        if each.story.kind == "ability" then
            check(each.story.kicker == "Ability learned" and each.kicker:IsShown() and each.kicker:GetText() == "Ability learned"
                and each.story.title ~= nil and each.story.title == Chronicle.AbilityName({ ability = "riding" })
                and each.story.detail == nil and each.title.mockPoint[5] < each.kicker.mockPoint[5],
                "an ability's card: quiet above, \"Ability learned\"; the ability is the title; no level: " .. tostring(each.story.title))
            each.picture.scripts.OnEnter(each.picture)
        elseif each.story.kind == "level" then
            plain = each
        end
    end
    shownItem = nil
    plain.picture.scripts.OnEnter(plain.picture)
    check(shownSpell == 33388 and shownItem == nil and plain.story.item == nil and plain.story.spell == nil,
        "an ability's picture shows its spell; other pictures show nothing")
    GameTooltip.SetItemByID, GameTooltip.SetSpellByID, GameTooltip.Hide = nil, nil, hide
    -- A click on one of the player's own professions opens it.
    Chronicle.Add("skill", { skill = 197, name = "Tailoring", rank = 75, t = time() - 120 })
    Chronicle.Add("skill", { skill = 186, name = "Mining", rank = 150, who = "Jaina Proudmoore", t = time() - 180 })
    Chronicle.Add("profession", { skill = 165, name = "Leatherworking", t = time() - 240 })
    mock.Click(tabButton("Everyone"))
    mock.Advance(0.1)
    local mine, theirs
    for _, each in ipairs(bookFrames("story")) do
        if each.story.kind == "profession" then
            check(each.story.kicker == "Profession learned" and each.story.title == "Leatherworking" and each.story.detail == nil,
                "a profession's card: quiet above, \"Profession learned\"; the profession is the title: " .. tostring(each.story.title))
        end
        if each.story.kind == "skill" then
            if each.story.chip.text == "Jaina Proudmoore" then
                theirs = each
            else
                mine = each
            end
        end
    end
    mock.opened = nil
    mine.card.scripts.OnMouseUp(mine.card, "RightButton")
    mine.card.scripts.OnMouseUp(mine.card, "LeftButton")
    check(mock.opened and #mock.opened == 1 and mock.opened[1] == 197 and mine.card.mouseEnabled
        and plain.card.mouseEnabled == false, "a click on an own profession opens it; other cards do nothing")
    -- A friend's recipe book opens from a link built for them, while they are online.
    local friendsBefore, guildBefore = mock.state.friends, mock.state.guild
    mock.state.friends, mock.state.guild, mock.links = {}, nil, nil
    theirs.card.scripts.OnMouseUp(theirs.card, "LeftButton")
    check(theirs.card.mouseEnabled and mock.links == nil, "a friend who is not online has no recipe book to show")
    mock.state.friends = { { name = "Jaina Proudmoore", guid = "Player-1-JAINA", connected = true, level = 20 } }
    theirs.card.scripts.OnMouseUp(theirs.card, "LeftButton")
    mock.state.friends = {}
    mock.state.guild = { { name = "Jaina Proudmoore-Forever", online = true, guid = "Player-1-GJAINA" } }
    theirs.card.scripts.OnMouseUp(theirs.card, "LeftButton")
    check(mock.links and #mock.links == 2 and mock.links[1] == "trade:Player-1-JAINA:2656:186"
        and mock.links[2] == "trade:Player-1-GJAINA:2656:186" and #mock.opened == 1,
        "online, as a friend or in the guild, the book opens from a link built for them")
    -- With reactions (sharing on): a friend's card has a button to react, as
    -- on the live feed's cards, and the card still opens the recipe book; the
    -- player's own cards show on their button who reacted.
    enable("sharing")
    local ownLevel = { level = 15, t = time() - 30 }
    Chronicle.Add("level", ownLevel)
    Chronicle.Receive(ownLevel.t, "level", {}, "Jaina Proudmoore", "cheer")
    Chronicle.Receive(ownLevel.t, "level", {}, "Mira Stormfeather", "cheer")
    mock.Advance(0.1)
    local function storyOf(test)
        for _, each in ipairs(bookFrames("story")) do
            if test(each.story) then
                return each
            end
        end
    end
    local function theirSkill()
        return storyOf(function(story) return story.kind == "skill" and story.chip.text == "Jaina Proudmoore" end)
    end
    local function mySkill()
        return storyOf(function(story) return story.kind == "skill" and story.chip.text ~= "Jaina Proudmoore" end)
    end
    local function myLevel()
        return storyOf(function(story) return story.kind == "level" and story.number == 15 end)
    end
    local theirEntry
    for _, entry in ipairs(Chronicle.Entries()) do
        if entry.k == "skill" and entry.who == "Jaina Proudmoore" then
            theirEntry = entry
        end
    end
    local said, lines
    local function reactionTip(button)
        local previous = GameTooltip.mockOwner
        button.scripts.OnEnter(button)
        mock.Advance(0.19)
        local tip = ns.UI.tip
        check(tip:IsVisible() and tip.owner == button and GameTooltip.mockOwner == previous,
            "chronicle reaction help uses Famulus without claiming the native tooltip")
        said, lines = tip.text:GetText(), {}
        if tip.note:IsShown() then
            for line in tip.note:GetText():gmatch("[^\n]+") do lines[#lines + 1] = line end
        end
    end
    theirs = theirSkill()
    check(theirs.react:IsShown() and not theirs.react.count:IsShown() and theirs.story.reaction.icon == "clap"
        and not theirs.story.reaction.lit and theirs.react.mouseEnabled and theirs.react.ground.fill.token == "control"
        and theirs.react:GetWidth() == 26 and theirs.card.mouseEnabled and not theirs.picture.mouseEnabled,
        "a friend's card shows a button to react, muted, as on the live feed; the card can still be clicked")
    reactionTip(theirs.react)
    check(said == "Click to react" and theirs.react.over, "the button says what a click does")
    theirs.react.scripts.OnLeave(theirs.react)
    said = nil
    theirs.card.scripts.OnEnter(theirs.card)
    theirs.card.scripts.OnMouseUp(theirs.card, "LeftButton")
    mock.Advance(0.1)
    check(said == nil and #mock.links == 3 and theirEntry.mine == nil,
        "a click on the card opens the recipe book again and reacts to nothing; the card has no tooltip of its own")
    mock.Click(theirSkill().react)
    mock.Advance(0.1)
    theirs = theirSkill()
    check(theirEntry.mine == "clap" and theirs.story.reaction.lit and theirs.react.ground.fill.token == "accentDeep"
        and #mock.links == 3, "a click on the button reacts, and the button lights up")
    reactionTip(theirs.react)
    check(said == "You reacted. Click again to take it back." and lines[1] == "Jaina Proudmoore will see it as soon as you are both online.",
        "until she is told, the button says she will be")
    mock.Click(theirs.react)
    mock.Advance(0.1)
    check(theirEntry.mine == nil and not theirSkill().story.reaction.lit, "a second click takes it back")
    local own = mySkill()
    own.card.scripts.OnMouseUp(own.card, "LeftButton")
    check(not own.react:IsShown() and #mock.opened == 2, "the player's own profession has no reaction and still opens on a click")
    local level = myLevel()
    check(level and level.react:IsShown() and level.react.count:IsShown() and level.react.count:GetText() == "2"
        and level.react:GetWidth() > 26 and level.story.reaction.icon == "cheer" and level.story.reaction.lit
        and level.react.ground.fill.token == "accentDeep" and level.react.mouseEnabled and not level.card.mouseEnabled,
        "the player's own event shows on its button how many reacted; the card itself catches no mouse")
    reactionTip(level.react)
    check(said == "Reactions from" and lines[1]:find("cheer.tga:14:14", 1, true) and lines[1]:find("Jaina Proudmoore, Mira Stormfeather", 1, true) and lines[2] == nil,
        "and who, on the mouse, after the icon of their reaction")
    mock.Click(level.react)
    check(level.story.reaction.lit and level.react.count:GetText() == "2", "a click on it does nothing")
    check(level.react.second == nil and not ns.UI.ReactionPicker.IsOpenFor(level.react), "one kind of reaction, one icon, and no textures for a second")
    mock.Click(level.react, "RightButton")
    check(not ns.UI.ReactionPicker.IsOpenFor(level.react), "the player's own card opens no bar")

    -- Holding the button or a right-click opens the bar with the kind's set.
    local Picker = ns.UI.ReactionPicker
    theirs = theirSkill()
    reactionTip(theirs.react)
    check(lines[#lines] == "Hold or right-click to choose another reaction.", "the tooltip says how to choose another")
    mock.Click(theirs.react, "RightButton")
    local options, bar = Picker.Shown()
    check(Picker.IsOpenFor(theirs.react) and #options == 2 and options[1].reaction == "clap" and options[2].reaction == "cheer"
        and not options[1].lit and theirEntry.mine == nil and bar:GetWidth() == 4 * 2 + 26 * 2 + 4,
        "a right-click opens the bar with the profession's set, the default first, and gives nothing")
    options[2].scripts.OnEnter(options[2])
    check(ns.UI.tip:IsShown() and ns.UI.tip.text:GetText() == "Celebrate", "a choice names itself on the mouse")
    mock.Click(options[2])
    mock.Advance(0.1)
    theirs = theirSkill()
    check(theirEntry.mine == "cheer" and not Picker.IsOpenFor(theirs.react) and theirs.story.reaction.icon == "cheer"
        and theirs.story.reaction.lit, "a click on a choice gives it and closes the bar; the button shows it")
    mock.Click(theirs.react, "RightButton")
    options = Picker.Shown()
    check(options[2].lit and not options[1].lit, "the one given is lit in the bar")
    mock.Click(options[1])
    mock.Advance(0.1)
    check(theirEntry.mine == "clap", "another replaces it")
    theirs = theirSkill()
    mock.Click(theirs.react, "RightButton")
    mock.Click(Picker.Shown()[1])
    mock.Advance(0.1)
    check(theirEntry.mine == nil, "the one given, picked again, takes it back")
    theirs = theirSkill()
    mock.Click(theirs.react, "RightButton")
    mock.Click(theirs.react)
    mock.Advance(0.1)
    check(theirEntry.mine == "clap" and not Picker.IsOpenFor(theirSkill().react),
        "a plain click while the bar is open reacts and closes the bar, which would show what was")
    Chronicle.React(theirEntry, false)
    mock.Advance(0.1)
    -- Held: the bar opens after a moment, and the click that ends the hold does nothing else.
    theirs = theirSkill()
    theirs.react.mouseOver = true
    theirs.react.scripts.OnMouseDown(theirs.react, "LeftButton")
    mock.Advance(0.1)
    check(not Picker.IsOpenFor(theirs.react), "not at once")
    mock.Advance(0.4)
    check(Picker.IsOpenFor(theirs.react), "held for a moment, the bar opens")
    theirs.react.scripts.OnMouseUp(theirs.react, "LeftButton")
    mock.Click(theirs.react)
    check(theirEntry.mine == nil and Picker.IsOpenFor(theirs.react), "letting go gives nothing, the bar stays")
    options = Picker.Shown()
    theirs.react.mouseOver = nil
    theirs.react.scripts.OnLeave(theirs.react)
    mock.Advance(0.6)
    check(not Picker.IsOpenFor(theirs.react), "away from bar and button for a moment, it closes")
    theirs.react.scripts.OnMouseDown(theirs.react, "LeftButton")
    mock.Advance(0.1)
    theirs.react.scripts.OnMouseUp(theirs.react, "LeftButton")
    mock.Click(theirs.react)
    mock.Advance(0.5)
    check(theirEntry.mine == "clap" and not Picker.IsOpenFor(theirSkill().react), "a short click gives the default, no bar follows")
    theirs = theirSkill()
    theirs.react.mouseOver = true
    theirs.react.scripts.OnMouseDown(theirs.react, "LeftButton")
    mock.Advance(0.5)
    theirs.react.mouseOver = nil
    Picker.Shown()[2].mouseOver = true
    theirs.react.scripts.OnMouseUp(theirs.react, "LeftButton")
    Picker.Shown() -- (closed by then)
    mock.Advance(0.1)
    check(theirEntry.mine == "cheer" and not Picker.IsOpenFor(theirSkill().react), "let go over a choice, that one is given")
    Chronicle.React(theirEntry, false)
    mock.Advance(0.1)

    -- The player's own card: the two most given, the first in front, and all in the count.
    Chronicle.Receive(ownLevel.t, "level", {}, "Borin Ironhand", "clap")
    mock.Advance(0.1)
    level = myLevel()
    check(level.react.count:GetText() == "3" and level.story.reaction.icon == "cheer" and level.story.reaction.second == "clap"
        and level.react.second:IsShown() and level.react.disc:IsShown() and level.react:GetWidth() > 26 + 10,
        "two kinds received: the most given in front, the next half behind it, and the count of all")
    reactionTip(level.react)
    check(#lines == 2 and lines[1]:find("cheer.tga", 1, true) and lines[2]:find("clap.tga", 1, true)
        and lines[2]:find("Borin Ironhand", 1, true), "the tooltip names them by reaction, the most given first")
    Chronicle.Receive(ownLevel.t, "level", {}, "Borin Ironhand", nil)
    mock.Advance(0.1)
    ns:SetOption("sharing", "reactions", false)
    mock.Advance(0.1)
    check(not theirSkill().react:IsShown() and theirSkill().picture.mouseEnabled == false
        and not myLevel().react:IsShown() and myLevel().card.mouseEnabled == false,
        "with reactions switched off, the cards are as before")
    ns:SetOption("sharing", "reactions", true)
    enable("sharing", false)
    check(not Chronicle.HasBook(182) and Chronicle.BookLink("Jaina Proudmoore", 182) == nil, "a gathering profession has no book")
    mock.state.friends, mock.state.guild = friendsBefore, guildBefore
    mock.state.itemIcons = nil
    local entries = Chronicle.Entries()
    for index = #entries, 1, -1 do
        if entries[index].k == "item" or entries[index].k == "ability" or entries[index].k == "skill" then
            table.remove(entries, index)
        end
    end
    mock.Click(tabButton("My journey"))
    mock.Advance(0.1)
    mock.Click(tabButton("Friends"))
    mock.Advance(0.1)
    local story = #bookFrames("story") == 1 and bookFrames("story")[1].story or {}
    check(story.kind == "level" and story.texture ~= nil and story.texture ~= ns.UI.gameIcons.item
        and story.item == nil, "a frame used again shows the picture of its new event")
end
openSettings("Chronicle")
do
    local recording = visibleEntries()
    check(recording[1].entry.item.section == "categories" and recording[1].entry.item.key == "chronicle",
        "Chronicle › Settings starts with its master switch")
    table.remove(recording, 1)
    check(#recording == 5 and recording[1].toggle:IsShown() and #bookFrames("story") == 0 and not window.railScroll:IsShown() and not window.railDivider:IsShown()
        and window.list:IsShown() and window.detail:IsShown(),
        "recording: the four switches and how people are named, as entries; no book, no rail (got " .. #recording .. ")")
    check(recording[5].entry.item.key == "chronicleNames" and recording[5].toggle.on and recording[5].entry.title == "Display",
        "the character name behind an alias is a switch of its own under a heading, on from the start")
    check(recording[3].entry.item.section == "friends", "friend tracking follows sharing")
    mock.Click(navButton("Settings"))
    mock.Click(tabButton("Widget"))
    local detail = window.detail
    do
        local chat = ns:GetOption("general", "chatOutput")
        ns:SetOption("general", "chatOutput", not ns:GetDefault("general", "chatOutput"))
        ns:SetOption("liveFeed", "duration", "long")
        mock.Advance(0.1)
        mock.Click(tabButton("General"))
        check(window.list:IsShown() and detail.stage.mockPoint[2] == 24, "General restores the entry list and preview")
        mock.Click(window.resetButton)
        mock.Click(window.prompt.discard)
        mock.Advance(0.1)
        check(ns:GetOption("liveFeed", "duration") == "long" and ns:GetOption("general", "chatOutput") == ns:GetDefault("general", "chatOutput"),
            "resetting General leaves widget settings alone")
        ns:SetOption("general", "chatOutput", not ns:GetDefault("general", "chatOutput"))
        mock.Click(tabButton("Widget"))
        mock.Advance(0.1)
        mock.Click(window.resetButton)
        mock.Click(window.prompt.discard)
        mock.Advance(0.1)
        check(ns:GetOption("liveFeed", "duration") == "normal" and ns:GetOption("general", "chatOutput") ~= ns:GetDefault("general", "chatOutput"),
            "resetting Widget leaves General alone")
        ns:SetOption("general", "chatOutput", chat)
    end
    for _, key in ipairs({ "sound", "duration", "bosses", "death" }) do
        window.search.edit:SetText(ns.L["o_liveFeed_" .. key])
        local found = false
        for _, row in ipairs(visibleRows()) do
            if row.item.id == "liveFeed." .. key then found = true end
        end
        check(found, "search finds the widget setting " .. key)
        window.search.edit:SetText("")
    end
    local rows = visibleEntries()
    local n = #ns.features.liveFeed.KINDS
    local function optionKeys()
        local keys = {}
        for _, box in ipairs(detail.boxes) do
            if box.frame:IsShown() then
                for _, row in ipairs(box.rows) do
                    if row:IsShown() then keys[#keys + 1] = row.item.optionKey end
                end
            end
        end
        return table.concat(keys, ",")
    end
    check(window.list:IsShown() and #rows == 4 and detail.current.id == "liveFeed"
        and detail.desc:GetText() == ns.L.f_liveFeed_desc and optionKeys() == "quiet,sound",
        "Widget opens with instructions, instance pause and sound")
    local controls = detail.controls
    check(controls:IsVisible() and controls.title:GetText() == ns.L.ui_widget_controls
        and controls.rows[1].key.text:GetText() == ns.L.ui_widget_expand
        and controls.rows[2].action:GetText() == ns.L.ui_widget_dismiss_desc
        and controls.rows[3].key.text:GetText() == ns.L.ui_widget_dismissAll
        and controls.rows[1].action.mockPoint[4] > controls.rows[3].key:GetWidth(),
        "mouse gestures have their own labels and an aligned action column")
    mock.Click(rows[2])
    check(not controls:IsVisible(), "card controls only appear on the widget overview")
    check(detail.title:GetText() == "Display" and optionKeys() == "display,duration,keep,count"
        and detail.stage.current == "feed", "Display groups the four layout options")
    mock.Click(rows[3])
    check(detail.title:GetText() == "Events" and optionKeys() == "celebratePaused,own,group,bosses",
        "Events groups sources and boss fights")
    do
        local scene = detail.stage.scenes.feed
        local row = detail.boxes[1].rows[1]
        row.scripts.OnEnter(row)
        check(not scene.celebration and scene.toolbar:IsVisible(), "pause exception keeps milestones a surprise")
        row.scripts.OnLeave(row)
    end
    mock.Click(rows[4])
    local chips = detail.chips
    check(detail.title:GetText() == "Event cards" and optionKeys() == "" and #chips == n
        and chips[2].option.optionKey == "death" and detail.chipsCount:GetText() == (n - 1) .. " of " .. n .. " on",
        "Event cards shows the event chips and active count")
    mock.Click(rows[1].switch)
    mock.Advance(0.1)
    mock.Click(chips[2])
    check(not ns.features.liveFeed.enabled and chips[2].disabled and ns:GetOption("liveFeed", "death"),
        "the master switch disables event chips")
    for _, index in ipairs({ 4, 1, 2, 3 }) do
        if index ~= 4 then mock.Click(rows[index]) end
        check(detail.off:IsVisible() and detail.off:GetText() == ns.L.ui_options_off:format(ns.L.f_liveFeed),
            "disabled widget explains how to enable options in " .. detail.title:GetText())
    end
    mock.Click(rows[1].switch)
    mock.Advance(0.1)
    check(not detail.off:IsShown(), "enabling the widget removes the notice on the selected section")
    mock.Click(rows[1])
    -- Its picture: the feed's own cards with the chronicle's sample people.
    local Sample = Chronicle.Sample
    local feed = detail.stage.scenes.feed
    local cards = feed.cards
    check(detail.stage.current == "feed" and feed:IsVisible() and detail.title.mockPoint[5] < -196
        and detail.stage.mockPoint[2] == 24
        and cards[1]:IsShown() and cards[2]:IsShown() and cards[1]:GetParent() == feed
        and cards[1].title:GetText() == ns.UI.FeedStory(Sample("level")).title and cards[1].head:GetText():find("Mira Stormfeather", 1, true)
        and cards[2].title:GetText() == ns.UI.FeedStory(Sample("boss")).title and not cards[1].number:IsShown(),
        "above the widget instructions its cards, as the feed draws them: Mira's level, Borin's boss: "
        .. cards[1].head:GetText() .. " / " .. cards[1].title:GetText())
    check(feed.caption.text:GetText() == "Visible for 7 seconds" and cards[1].bar:IsShown() and feed.animations[1]:IsPlaying()
        and cards[1]:GetAlpha() == 1, "how long a card stays, with a line that runs out")
    local toolbar = feed.toolbar
    check(toolbar:IsVisible() and toolbar ~= ns.UI.Feed.widget and toolbar:GetWidth() == cards[1]:GetWidth()
        and toolbar.mockPoint[5] - toolbar:GetHeight() - cards[1].mockPoint[5] == ns.UI.Feed.GAP
        and not toolbar.logo.mouseEnabled and not toolbar.settings.mouseEnabled and not toolbar.pause.mouseEnabled
        and not toolbar.chronicle.mouseEnabled and not toolbar.settings.scripts.OnClick
        and math.abs(feed.height + feed.caption.mockPoint[5] - feed.caption:GetHeight() + toolbar.mockPoint[5]) <= 1,
        "the inert toolbar fits above both cards and the caption with the live spacing")
    ns:SetOption("liveFeed", "display", "bar")
    mock.Advance(0.1)
    check(toolbar:IsVisible() and not toolbar.pause:IsShown() and not cards[1]:IsShown()
        and not cards[2]:IsShown() and not feed.caption:IsShown(), "bar-only preview hides cards and caption")
    ns:SetOption("liveFeed", "display", "cards")
    mock.Advance(0.1)
    check(not toolbar:IsShown() and cards[1]:IsVisible() and cards[2]:IsVisible()
        and feed.caption:IsVisible(), "cards-only preview hides the toolbar")
    ns:SetOption("liveFeed", "display", "both")
    mock.Advance(0.1)
    check(toolbar:IsVisible() and toolbar.pause:IsShown() and cards[1]:IsVisible(), "combined mode restores the toolbar")
    check(#ns.UI.Feed.Shown() == 0, "the picture puts no card on the screen")
    ns:SetOption("liveFeed", "duration", "long")
    mock.Advance(0.1)
    check(feed.caption.text:GetText() == "Visible for 12 seconds", "the picture follows the duration")
    ns:SetOption("liveFeed", "duration", "normal")
    mock.Advance(0.1)
    mock.Click(rows[4])
    chips[2].scripts.OnEnter(chips[2])
    check(toolbar:IsVisible() and detail.hint:GetText() == ns.L.o_liveFeed_death_desc, "hover keeps the toolbar above the event")
    check(cards[1].title:GetText() == ns.UI.FeedStory(Sample("death")).title and not cards[2]:IsShown()
        and feed.caption.text:GetText() == "Shown" and cards[1]:GetAlpha() == 1, "hovering over an event shows its kind's card")
    mock.Click(chips[2])
    mock.Advance(0.1)
    check(cards[1]:GetAlpha() < 0.5 and not cards[1].bar:IsShown() and feed.caption.text:GetText() == "Not shown",
        "a kind switched off is faint")
    mock.Click(chips[2])
    mock.Advance(0.1)
    chips[2].scripts.OnLeave(chips[2])
    chips[n].scripts.OnEnter(chips[n])
    check(cards[1].title:GetText() == ns.L.c_reacted_cheer:format("Mira Stormfeather"), "a reaction as the feed shows it")
    chips[n].scripts.OnLeave(chips[n])
    check(detail.hint:GetText() == ns.L.o_liveFeed_kinds_desc and cards[2]:IsShown() and feed.caption.text:GetText() == "Visible for 7 seconds", "and back to the two cards")
    mock.Click(rows[1])
    mock.Click(detail.switch)
    mock.Advance(0.1)
    check(cards[1]:GetAlpha() < 0.5 and feed.caption.text:GetText() == "No cards while this is off", "switched off, the cards are faint")
    mock.Click(detail.switch)
    mock.Advance(0.1)
    feed:Hide()
    check(not feed.animations[1]:IsPlaying(), "what moves stops when the picture is hidden")
    feed:Show()
    check(feed.animations[1]:IsPlaying(), "and goes on when it is back")
    openSettings("Chronicle")
    local item = recording[1].entry.item
    item.preview = nil
    mock.Click(recording[1])
    check(not detail.stage:IsShown() and detail.title.mockPoint[5] > -100, "an entry without a picture starts with its name")
    item.preview = "book"
    mock.Click(recording[1])
    check(detail.stage:IsShown() and detail.stage.current == "book", "every entry has one, though")
end
FamulusDB.chronicle = nil
ns:Fire("CHRONICLE_CHANGED")
mock.Advance(0.1)
mock.Click(navButton("Chronicle"))
mock.Click(tabButton("Everyone"))
mock.Advance(0.1)
check(#visibleRows() == 1 and visibleRows()[1].label:GetText() == "Nothing recorded yet" and #bookFrames("story") == 0,
    "an empty chronicle says how to begin")
mock.Click(navButton("Aliases"))
SlashCmdList.FAMULUS("")

---------------------------------------------------------------------------
section("Widgets: scrollbars")
---------------------------------------------------------------------------

do
    local scroll = ns.UI.Scroll(UIParent)
    local track = scroll.track
    scroll:SetSize(300, 200)
    check(not track:IsShown(), "a page that fits has no mouse target in the gutter")
    do
        local factor, scale = PixelUtil.GetPixelToUIUnitFactor, scroll.GetEffectiveScale
        PixelUtil.GetPixelToUIUnitFactor = function() return 0.5 end
        for _, zoom in ipairs({ 0.5, 1, 2 }) do
            scroll.GetEffectiveScale = function() return zoom end
            local pixel = 0.5 / zoom
            scroll:SetContentHeight(200 + pixel)
            scroll:ScrollTo(48)
            check(track:IsShown() and scroll:GetVerticalScroll() == pixel, "one full pixel is reachable at scale " .. zoom)
            scroll:SetContentHeight(200 + pixel * 0.75)
            scroll.scripts.OnMouseWheel(scroll, -1)
            check(not track:IsShown() and scroll:GetVerticalScroll() == 0,
                "fractional overflow leaves no track or wheel movement at scale " .. zoom)
        end
        PixelUtil.GetPixelToUIUnitFactor, scroll.GetEffectiveScale = factor, scale
        scroll:ScrollToTop()
    end
    scroll:SetContentHeight(800)
    check(track:IsShown() and track.mouseEnabled and track:GetWidth() == 16, "wide target for the slim thumb")
    local thumb = track.thumb:Look().parts[1]
    track.scripts.OnEnter(track)
    check(thumb.token == "accent", "hover highlights the thumb in the current accent")
    track.scripts.OnLeave(track)
    check(thumb.token == "thumb", "leaving restores the idle thumb")
    ns.UI.SetSkin("bronze")
    local parts = track.thumb:Look().parts
    for _, part in ipairs(parts) do
        part.SetVertexColor = function(self, ...) self.tint = { ... } end
    end
    local function tinted(token)
        local r, g, b = ns.UI.Color(token)
        for _, part in ipairs(parts) do
            if not part.tint or part.tint[1] ~= r or part.tint[2] ~= g or part.tint[3] ~= b then return false end
        end
        return true
    end
    track.scripts.OnEnter(track)
    check(tinted("accent"), "all bronze thumb pieces use the accent on hover")
    track.scripts.OnLeave(track)
    check(tinted("gameArt"), "bronze restores the original artwork on leave")
    ns.UI.SetSkin("modern")
    track.GetEffectiveScale = function() return 0.75 end
    local function cursor(y)
        local _, center = track:GetCenter()
        mock.state.cursorY = (center + track:GetHeight() / 2 - y) * track:GetEffectiveScale()
    end
    cursor(125)
    track.scripts.OnMouseDown(track, "RightButton")
    check(scroll:GetVerticalScroll() == 0, "right clicks leave the scroll position alone")
    track.scripts.OnMouseDown(track, "LeftButton")
    track.scripts.OnMouseUp(track, "LeftButton")
    check(scroll:GetVerticalScroll() == 400 and not track.scripts.OnUpdate, "track clicks centre the thumb at the scaled cursor")
    cursor(110)
    track.scripts.OnMouseDown(track, "LeftButton")
    track.scripts.OnDragStart(track)
    check(scroll:GetVerticalScroll() == 400, "grabbing the thumb near the edge does not jump")
    track.scripts.OnLeave(track)
    check(thumb.token == "accent", "the thumb stays highlighted while dragging outside the track")
    cursor(40)
    track.scripts.OnUpdate(track)
    check(scroll:GetVerticalScroll() == 120, "dragging keeps the grab offset outside the gutter")
    cursor(250)
    track.scripts.OnUpdate(track)
    check(scroll:GetVerticalScroll() == 600, "dragging past the bottom stops at the last page")
    cursor(-20)
    track.scripts.OnUpdate(track)
    track.scripts.OnDragStop(track)
    check(thumb.token == "thumb", "releasing outside the track restores the idle colour")
    check(scroll:GetVerticalScroll() == 0 and not track.scripts.OnUpdate, "dragging above the top clamps and releasing stops updates")
    track.scripts.OnMouseWheel(track, -1)
    check(scroll:GetVerticalScroll() == 48, "the mouse wheel works over the scrollbar too")
    cursor(20)
    track.scripts.OnMouseDown(track, "LeftButton")
    track.scripts.OnDragStart(track)
    scroll:Hide()
    check(not track:IsShown() and not track.scripts.OnUpdate and thumb.token == "thumb",
        "hiding the page cancels an active drag and clears its highlight")
    scroll:Show()
    check(track:IsShown(), "the track returns with its scroll area")
    scroll:SetContentHeight(100)
    check(not track:IsShown() and scroll:GetVerticalScroll() == 0, "shorter content clears the track and position")
    mock.state.cursorY = nil
    scroll:Hide()
end

---------------------------------------------------------------------------
section("Widgets: painting")
---------------------------------------------------------------------------

do -- colours by token: they follow the scheme, fading and gradients; shapes of one size share their spans
    local UI = ns.UI
    local frame = CreateFrame("Frame", nil, UIParent)
    local function Recorded(texture)
        texture.SetColorTexture = function(self, r, g, b, a)
            self.fill = { r, g, b, a }
        end
        texture.SetGradient = function(self, orientation, from, to)
            self.gradient = { orientation, from, to }
        end
        return texture
    end
    local function Same(x, y)
        return math.abs(x - y) < 1e-9
    end
    local texture = Recorded(frame:CreateTexture())
    UI.Paint(texture, "card", 0.5)
    local card = UI.colors.card
    check(texture.fill[1] == card[1] and Same(texture.fill[4], card[4] * 0.5), "a painted texture takes its token's colour and the alpha on top")
    UI.SetLevel(texture, 0.5)
    check(Same(texture.fill[4], card[4] * 0.25), "a level fades it on top of that")
    UI.Paint(texture, "accent")
    check(texture.fill[1] == UI.colors.accent[1] and Same(texture.fill[4], UI.colors.accent[4] * 0.5), "painted again, it keeps its level")
    UI.SetLevel(texture, 1)
    check(Same(texture.fill[4], UI.colors.accent[4]), "back at level 1 it is whole")
    local other = Recorded(frame:CreateTexture())
    UI.Paint(other, "accent")
    local scheme = ns:GetOption("general", "accent")
    ns:SetOption("general", "accent", scheme == "mint" and "rose" or "mint")
    check(texture.fill[1] == UI.colors.accent[1] and other.fill[1] == UI.colors.accent[1] and Same(other.fill[4], UI.colors.accent[4]),
        "another scheme repaints every region with the same token")
    ns:SetOption("general", "accent", scheme)
    UI.Shade(texture, "HORIZONTAL", "accent", "accent2")
    UI.SetLevel(texture, 0.25)
    check(texture.gradient[1] == "HORIZONTAL" and Same(texture.gradient[2].a, UI.colors.accent[4] * 0.25), "a gradient fades by its own level")
    UI.Paint(texture, "card")
    check(Same(texture.fill[4], card[4]), "painted after a gradient, it starts at level 1 again")

    local shape = UI.Rect(frame, "card")
    for _, part in ipairs(shape.parts) do
        Recorded(part)
    end
    shape:SetGradient("HORIZONTAL", "accent", "accent2")
    local accent, accent2 = UI.colors.accent, UI.colors.accent2
    local gradient = shape.parts[1].gradient
    check(#shape.parts == 1 and Same(gradient[2].r, accent[1]) and Same(gradient[3].r, accent2[1]),
        "a shape is one texture, and its gradient runs from edge to edge")
end

---------------------------------------------------------------------------
section("Widgets: crest")
---------------------------------------------------------------------------

do -- the glowing dot: the book's line, the head of a live feed card
    local dot = ns.UI.GlowDot(UIParent, 8, "OVERLAY")
    check(dot:GetWidth() == 8 and dot.glow:GetWidth() == 24 and dot.layer == "OVERLAY" and dot.glow.layer == "ARTWORK"
        and dot.glow.mockPoint[2] == dot, "a glowing dot: the dot, and its glow three times as large a layer below, on it")
    ns.UI.SetDot(dot, 5)
    check(dot:GetWidth() == 5 and dot.glow:GetWidth() == 15 and dot:IsShown(), "a new size changes both")
    ns.UI.SetDot(dot, nil, false)
    check(not dot:IsShown() and not dot.glow:IsShown() and dot:GetWidth() == 5, "hidden with its glow, the size kept")
end

do
    local crest = ns.UI.Crest(UIParent, 40)
    crest:SetPerson("Mira", "MAGE")
    check(crest.icon:IsShown() and not crest.initial:IsShown(), "a known class shows its icon")
    crest:SetPerson("Mira", nil)
    check(crest.initial:GetText() == "M" and crest.initial:IsShown() and not crest.icon:IsShown(), "without a class, the initial")
    crest:SetPerson("Ena", "NOSUCHCLASS")
    check(crest.initial:GetText() == "E" and not crest.icon:IsShown(), "a class the client has no icon for shows the initial too")
    crest:SetProgress(0.7)
    check(crest.ringShown and crest.swipe.paused and crest.swipe.progress == 0.7, "the ring stands still at the progress")
    crest:SetProgress(1)
    check(crest.swipe.paused and crest.swipe.cooldown[1] > GetTime() - 100, "at the top tier the ring is full, not a finished cooldown")
    check(crest.swipe.noCooldownCount == true, "cooldown-count addons leave the ring alone")
    local badge = ns.UI.TierBadge(UIParent)
    badge:SetTier(3)
    check(badge.text:GetText() == "Trusted" and badge:GetWidth() > 0, "the badge names the tier")
    local bar = ns.UI.TierBar(UIParent, 300)
    bar:SetTier(2, 0.5)
    check(bar.current:GetText() == "Acquainted" and bar.next:GetText() == "Trusted" and #bar.segments == 3
        and bar.segments[1].share == 1 and bar.segments[2].share == 0.5 and bar.segments[3].share == 0
        and bar.segments[2].fill:IsShown() and not bar.segments[3].fill:IsShown()
        and bar.segments[2].fill:GetWidth() == bar.segments[2]:GetWidth() / 2,
        "the bar names where you stand and the next tier; three segments, filled as far as you have come")
    bar:SetTier(2, 0.001)
    check(bar.segments[2].fill:GetWidth() == 6, "a sliver keeps its round ends")
    bar:SetTier(4, 1)
    check(bar.next:GetText() == "" and bar.segments[3].share == 1, "at the top all three are full and nothing is next")
end

---------------------------------------------------------------------------
section("Fellows")
---------------------------------------------------------------------------

local Fellows = ns.FellowService
local remember = ns.features.rememberFellows
local stateBeforeFellows, eventsBeforeFellows, realTime = mock.state, ns:CountRegisteredEvents(), time
local timersBeforeFellows = mock.ActiveTimers()
local clock = 1800000000
time = function(when)
    return when and realTime(when) or clock
end
local mira = { name = "Mira", surname = "Sturmfeder", guid = "Player-1-MIRA", level = 20, class = "MAGE" }
local tom = { name = "Tom", surname = "Hartwig", guid = "Player-1-TOM", level = 21, class = "PRIEST" }

check(Fellows.Tier(0) == 1 and select(2, Fellows.Tier(1800)) == 0.5, "under an hour: encounter, halfway at 30 min")
check(Fellows.Tier(3600) == 2 and Fellows.Tier(36000) == 3 and Fellows.Tier(144000) == 4, "tiers start at 1, 10 and 40 hours")
check(select(2, Fellows.Tier(200000)) == 1 and select(3, Fellows.Tier(200000)) == nil, "the top tier is full and has no next step")
check(select(3, Fellows.Tier(3000)) == 600, "and below it, the time to the next tier")

check(not remember.enabled and FamulusDB.fellows == nil, "nobody is remembered until the feature is switched on")
setState({ zone = "Westfall", level = 18 })
enable("rememberFellows")
check(remember.enabled and remember.events.GROUP_ROSTER_UPDATE and remember.events.PLAYER_LOGOUT and remember.OnBoss,
    "switched on, it listens to the group, and to the bosses through the boss service")
check(FamulusDB.fellows == nil, "outside a group nothing is written")

-- A party forms in a dungeon.
mock.state.group = { members = { mira, tom } }
mock.state.zone, mock.state.instanceType = "The Deadmines", "party"
mock.Fire("GROUP_ROSTER_UPDATE")
local miraData = FamulusDB.fellows and FamulusDB.fellows["Player-1-MIRA"]
check(Fellows.Count() == 2 and miraData and miraData.name == "Mira Sturmfeder" and miraData.level == 20
    and miraData.class == "MAGE" and miraData.times == 1 and miraData.firstZone == "The Deadmines"
    and Fellows.IsTogether("Player-1-MIRA"), "a party member is remembered: name, level, class, where you met")
check(FamulusDB.fellows["Player-1-SELF"] == nil, "the player is not their own fellow")
local groups = FamulusDB.groups
check(groups and #groups == 1 and groups[1].z[1] == "The Deadmines" and groups[1].who["Player-1-MIRA"]
    and groups[1].who["Player-1-TOM"] and select(2, Fellows.Groups()) == groups[1],
    "the group itself is written down too: where, and who is in it")
check(groups[1].i and #groups[1].i == 1 and groups[1].i[1] == "The Deadmines", "and that the place is a dungeon")
check(mock.ActiveTimers() == timersBeforeFellows, "counting the time together needs no timer")

-- An hour later a boss falls, then Tom leaves.
clock = clock + 3600
mock.Fire("ENCOUNTER_END", 1, "Edwin VanCleef", 1, 5, 1)
mock.Fire("BOSS_KILL", 1, "Edwin VanCleef")
local tomData = FamulusDB.fellows["Player-1-TOM"]
check(miraData.bosses == 1 and tomData.bosses == 1, "a boss counts for everyone in the group, once from both events")
mock.state.group = { members = { mira } }
mock.Fire("GROUP_ROSTER_UPDATE")
check(not Fellows.IsTogether("Player-1-TOM") and tomData.seconds == 3600 and tomData.zone == "The Deadmines",
    "whoever leaves has their time together counted")
check(groups[1].b == 1 and groups[1].who["Player-1-TOM"].l == clock and groups[1].who["Player-1-TOM"].f == clock - 3600
    and groups[1].l == clock, "the group counts its bosses, and from when to when each one was in it")
local tomDay = tomData.days and tomData.days[Fellows.DayKey(clock)]
check(tomDay and tomDay.s == 3600 and tomDay.z == "The Deadmines" and tomDay.b == 1 and tomDay.f == clock - 3600 and tomDay.l == clock,
    "a day records time, zone, bosses, first and last moment")
check(tomDay.k and #tomDay.k == 1 and tomDay.k[1].n == "Edwin VanCleef" and tomDay.k[1].z == "The Deadmines" and tomDay.k[1].t == clock,
    "in a party the day names the boss itself, without the chronicle")
check(tomData.firstLevel == 18 and #Fellows.Days(tomData) == 1 and Fellows.Days(tomData)[1].key == Fellows.DayKey(clock),
    "the player's level when you met is kept, and the days can be listed")

-- A /reload: logging out ends the stretch, the group goes on.
clock = clock + 600
mock.Fire("PLAYER_LOGOUT")
check(miraData.seconds == 4200 and not Fellows.IsTogether("Player-1-MIRA"), "logging out counts the time so far")
clock = clock + 60
mock.Fire("PLAYER_ENTERING_WORLD")
check(Fellows.IsTogether("Player-1-MIRA") and miraData.times == 1, "the same group right after a reload is no new time together")
check(#groups == 1 and select(2, Fellows.Groups()) == groups[1], "and its run goes on")

-- Offline members, unknown names and battlegrounds do not count.
mira.offline = true
mock.Fire("GROUP_ROSTER_UPDATE")
check(not Fellows.IsTogether("Player-1-MIRA"), "a member who went offline is not counted")
mira.offline = nil
mock.state.group.members[2] = { name = "Unknown", guid = "Player-1-UNKNOWN" }
mock.Fire("GROUP_ROSTER_UPDATE")
check(FamulusDB.fellows["Player-1-UNKNOWN"] == nil and Fellows.IsTogether("Player-1-MIRA"),
    "a member whose name the client does not know yet is skipped")
mock.state.group.members[2] = nil
mock.state.instanceType = "pvp"
mock.Fire("PLAYER_ENTERING_WORLD")
check(not Fellows.IsTogether("Player-1-MIRA"), "battlegrounds do not count")
check(select(2, Fellows.Groups()) == nil, "with nobody counted, the group's run is over")
mock.state.instanceType = nil

-- Hours later they meet again.
clock = clock + 3 * 3600
-- (Out in the world the group keeps only what the world map names; mapZone makes the mock's map name it.)
mock.state.zone, mock.state.mapZone = "Westfall", "Westfall"
mock.Fire("GROUP_ROSTER_UPDATE")
check(miraData.times == 2 and Fellows.IsTogether("Player-1-MIRA"), "after a while apart, the next group is a new time together")
check(#groups == 2 and groups[2].z[1] == "Westfall" and groups[2].who["Player-1-TOM"] == nil,
    "and a new run, with only who is in it now")
mock.state.zone, mock.state.mapZone = "Elwynn Forest", "Elwynn Forest"
mock.Fire("ZONE_CHANGED_NEW_AREA")
mock.state.zone, mock.state.mapZone = "Westfall", "Westfall"
mock.Fire("ZONE_CHANGED_NEW_AREA")
check(table.concat(groups[2].z, ", ") == "Westfall, Elwynn Forest, Westfall", "the run keeps where it went, also coming back")
check(groups[2].i == nil, "out in the world, no dungeon is noted")
-- Around a loading screen the map cannot tell, and the client's own name may be another language's.
mock.state.zone, mock.state.mapZone = "Wald von Elwynn", nil
mock.Fire("ZONE_CHANGED_NEW_AREA")
check(#groups[2].z == 3, "while the map cannot name the zone, nothing is written down")
mock.state.zone, mock.state.mapZone = "Elwynn Forest", "Elwynn Forest"
mock.Advance(2)
check(#groups[2].z == 4 and groups[2].z[4] == "Elwynn Forest", "a moment later the map's name counts, so a place is never kept twice")
mock.state.zone, mock.state.mapZone = "Westfall", "Westfall"
mock.Fire("ZONE_CHANGED_NEW_AREA")
mock.state.mapZone = nil

-- Raids count unless switched off.
mock.state.group = { raid = true, members = { mira, tom } }
mock.Fire("GROUP_ROSTER_UPDATE")
check(Fellows.IsTogether("Player-1-TOM") and tomData.times == 2, "raid members count by default")
check(groups[2].raid and groups[2].n == 2 and groups[2].who["Player-1-TOM"] == nil,
    "a raid's run keeps only how many were in it")
ns:SetOption("rememberFellows", "raids", false)
check(not Fellows.IsTogether("Player-1-TOM") and not Fellows.IsTogether("Player-1-MIRA"),
    "without raids, being in a raid ends the stretch at once")
ns:SetOption("rememberFellows", "raids", true)

-- Only friends and guild: strangers from the group are left out.
local ena = { name = "Ena", surname = "Fremd", guid = "Player-1-ENA", level = 22, class = "DRUID" }
local kael = { name = "Kael", surname = "Dorn", guid = "Player-1-KAEL", level = 25, class = "HUNTER" }
mock.state.friends = { { name = "Mira Sturmfeder", guid = "Player-1-MIRA", connected = true } }
mock.state.guild = { { name = "Tom Hartwig", guid = "Player-1-TOM", online = true } }
mock.state.bnFriends = { { battleTag = "Kael#1234", games = { { characterName = "Kael Dorn", playerGuid = "Player-1-KAEL" } } } }
mock.state.group = { members = { tom, mira, ena, kael } }
mock.reset()
mock.Fire("GROUP_ROSTER_UPDATE")
check(Fellows.IsTogether("Player-1-ENA") and FamulusDB.fellows["Player-1-KAEL"].tag == "Kael#1234"
    and FamulusDB.fellows["Player-1-MIRA"].tag == nil, "by default everyone counts; a Battle.net friend's BattleTag is kept")
check(mock.count("C_FriendList.IsFriend") == 0, "without the option it asks only for BattleTags, not who is a friend")
mock.state.group = { members = { tom, mira } }
mock.Fire("GROUP_ROSTER_UPDATE")
FamulusDB.fellows["Player-1-ENA"], FamulusDB.fellows["Player-1-KAEL"] = nil, nil
check(not remember.events.FRIENDLIST_UPDATE, "the friends list does not matter while everyone counts")
ns:SetOption("rememberFellows", "friendsOnly", true)
check(remember.events.FRIENDLIST_UPDATE and remember.events.PLAYER_GUILD_UPDATE and remember.events.BN_FRIEND_LIST_SIZE_CHANGED
    and remember.events.BN_CONNECTED and not remember.events.BN_FRIEND_INFO_CHANGED,
    "only friends: it listens to the friends list, the guild and Battle.net as well, but not to every status change")
mock.state.group = { members = { tom, mira, ena, kael } }
mock.Fire("GROUP_ROSTER_UPDATE")
check(Fellows.IsTogether("Player-1-MIRA") and Fellows.IsTogether("Player-1-TOM") and Fellows.IsTogether("Player-1-KAEL")
    and FamulusDB.fellows["Player-1-ENA"] == nil, "only friends: friends, guild members and Battle.net friends count, a stranger not")
mock.state.friends[2] = { name = "Ena Fremd", guid = "Player-1-ENA", connected = true }
mock.Fire("FRIENDLIST_UPDATE")
check(Fellows.IsTogether("Player-1-ENA"), "who becomes a friend in the group counts from then on")
mock.state.friends[2] = nil
mock.Fire("FRIENDLIST_UPDATE")
check(not Fellows.IsTogether("Player-1-ENA") and FamulusDB.fellows["Player-1-ENA"] ~= nil,
    "who is no friend any more stops counting, but stays on the list")
mock.state.bnFriends[2] = { battleTag = "Ena#2222", games = { { characterName = "Ena Fremd", playerGuid = "Player-1-ENA" } } }
mock.Fire("BN_FRIEND_LIST_SIZE_CHANGED")
check(Fellows.IsTogether("Player-1-ENA") and FamulusDB.fellows["Player-1-ENA"].tag == "Ena#2222",
    "who becomes a Battle.net friend in the group counts from then on")
mock.state.bnFriends[2] = { battleTag = "Ena#2222", stranger = true, games = { { characterName = "Ena Fremd", playerGuid = "Player-1-ENA" } } }
check(ns.SocialService.BattleTag("Player-1-ENA") == nil and not ns.SocialService.Unit(nil, "Player-1-ENA"),
    "an account the client does not plainly call a friend's is no friend")
mock.state.bnFriends[2] = nil
mock.Fire("BN_FRIEND_LIST_SIZE_CHANGED")
check(not Fellows.IsTogether("Player-1-ENA"), "and who is no Battle.net friend any more stops counting")

-- The circle at one look, for tidying up: by GUID, by name in any spelling,
-- by BattleTag while the Battle.net friend is offline.
mock.state.group = { members = { tom } }
mock.Fire("GROUP_ROSTER_UPDATE")
-- A missing list must not make friends look like strangers: a friends list
-- that has not come since the login, or Battle.net away.
do
    local friendsBefore = mock.state.friends
    mock.state.friends = nil
    local eventsBefore = ns:CountRegisteredEvents()
    mock.reset()
    local _, ready, waiting = ns.SocialService.Circle()
    check(not ready and waiting == "friends" and mock.count("C_FriendList.ShowFriends") == 1,
        "an empty friends list is not trusted before the client has sent it; it is asked for")
    ns.SocialService.Circle()
    check(mock.count("C_FriendList.ShowFriends") == 1, "and asked for once, not on every look")
    mock.Fire("FRIENDLIST_UPDATE")
    _, ready = ns.SocialService.Circle()
    check(ready and ns:CountRegisteredEvents() == eventsBefore, "once it has come, an empty friends list counts, and nobody waits any more")
    mock.state.bnOffline = true
    _, ready, waiting = ns.SocialService.Circle()
    check(not ready and waiting == "battlenet", "without Battle.net its friends cannot be told")
    mock.state.bnOffline = nil
    mock.Fire("BN_CONNECTED")
    _, ready = ns.SocialService.Circle()
    check(ready and ns:CountRegisteredEvents() == eventsBefore, "once Battle.net is back, it counts again")
    mock.state.friends = friendsBefore
end
mock.state.friends = { { name = "Mira Sturmfeder", guid = "Player-1-MIRA", connected = false } }
mock.state.guild = { { name = "Ena Fremd-Realm" } }
mock.state.bnFriends = { { battleTag = "Kael#1234", games = {} } }
local inCircle, circleReady = ns.SocialService.Circle()
check(circleReady and inCircle("Player-1-MIRA") and inCircle("Player-1-X", "Ena-Fremd") and inCircle("Player-1-X", nil, "kael#1234")
    and not inCircle("Player-1-KAEL", "Kael Dorn") and not inCircle(mock.SECRET, mock.SECRET, mock.SECRET),
    "the circle knows friends by GUID, guild members by name, Battle.net friends by BattleTag")
local function onlyMira(guid)
    return guid == "Player-1-MIRA"
end
mock.state.group = { members = { tom, ena } }
mock.Fire("GROUP_ROSTER_UPDATE")
local inGroup = Fellows.Outsiders(onlyMira)
check(not Fellows.IsTogether("Player-1-ENA") and #inGroup == 1 and inGroup[1].guid == "Player-1-KAEL",
    "with only friends, a stranger in the group is not counted, nor tidied away while there")
mock.state.group = { members = { tom } }
mock.Fire("GROUP_ROSTER_UPDATE")
local outsiders = Fellows.Outsiders(onlyMira)
check(#outsiders == 2 and outsiders[1].guid == "Player-1-ENA" and outsiders[2].guid == "Player-1-KAEL",
    "outsiders: whoever the circle does not know, by name; Tom is in the group and stays")
check(Fellows.RemoveOutsiders(inCircle) == 0 and FamulusDB.fellows["Player-1-ENA"] and FamulusDB.fellows["Player-1-KAEL"],
    "nobody goes while the circle knows them all")
mock.state.bnFriends = nil
check(Fellows.RemoveOutsiders((ns.SocialService.Circle())) == 1 and FamulusDB.fellows["Player-1-KAEL"] == nil
    and FamulusDB.fellows["Player-1-ENA"] and FamulusDB.fellows["Player-1-MIRA"], "a former Battle.net friend goes")
FamulusDB.fellows["Player-1-ENA"] = nil
mock.state.friends, mock.state.guild = nil, nil
ns:SetOption("rememberFellows", "friendsOnly", false)
check(not remember.events.FRIENDLIST_UPDATE and not remember.events.PLAYER_GUILD_UPDATE and not remember.events.BN_FRIEND_LIST_SIZE_CHANGED
    and not remember.events.BN_CONNECTED, "back to everyone, it stops listening to the friends list, the guild and Battle.net")

-- The page.
SlashCmdList.FAMULUS("")
mock.Click(navButton("Campfire"))
check(window.area.artCell == 1, "Campfire shows the fire engraving")
mock.Advance(0.1)
check(window.sidebar:IsShown() and navButton("Campfire").selected and window.area.name:GetText() == "Campfire"
    and pageTab("Nearby") and pageTab("Nearby").selected and not pageTab("Readiness") and not pageTab("Exchange") and pageTab("Fellows")
    and pageTab("Settings").gear:IsShown() and not pageTab("Most often"),
    "Campfire opens on Nearby with its heading and settings tab")
check(window.tabs.buttons[1].label:GetText() == "Nearby" and window.tabs.buttons[2].label:GetText() == "Fellows"
    and not window.online and navButton("Readiness") and navButton("Exchange")
    and navButton("Campfire").mockPoint[3] > navButton("Readiness").mockPoint[3]
    and navButton("Readiness").mockPoint[3] > navButton("Exchange").mockPoint[3]
    and navButton("Exchange").mockPoint[3] > navButton("Aliases").mockPoint[3],
    "standalone cards follow Campfire and precede Aliases, replacing the online list")
do
    local function TestExchange()
        local feature, service = ns.features.exchange, ns.ExchangeService
        local units = mock.state.units
        mock.state.units = { player = { name = "Test", surname = "Player" } }
        local guild, names, professions = mock.state.guild, mock.state.itemNames, mock.state.professions
        local icons = mock.state.itemIcons
        mock.state.itemIcons = { [2592] = 132911, [4306] = 132905, [3575] = 133232 }
        mock.state.guild = { { name = "Mira Dawn", online = true }, { name = "Borin Iron" } }
        mock.state.itemNames = { [2592] = "Wool Cloth", [4306] = "Silk Cloth", [3575] = "Iron Bar" }
        mock.state.professions = { { name = "Tailoring", id = 197, rank = 112 }, { name = "Cooking", id = 185, rank = 12 } }
        check(service.PrimarySkills() == "197:112", "secondary professions are excluded from guild posts")
        local function click(button)
            mock.Click(button)
            mock.Advance(0.1)
        end
        click(navButton("Exchange"))
        check(window.area.artCell == 3, "Exchange shows the balance engraving")
        local view = window.exchange
        local function previewItem(id)
            for _, row in ipairs(mock.frames) do
                if row.parent == view and row.id == id and row.actionCard and row.actionCard.preview
                    and row:IsVisible() then return row end
            end
        end
        local function button(text)
            for _, frame in ipairs(mock.frames) do
                if frame.parent == view and frame:IsShown() and frame.label and frame.label.GetText
                    and not (frame.actionCard and frame.actionCard.preview)
                    and (frame.filterLabel or frame.label:GetText()) == text then return frame end
            end
            error("missing exchange button " .. text)
        end
        check(view:IsShown() and not feature.enabled and not feature.Data(), "the exchange respects an explicit opt-out")
        click(view.status.button)
        check(detail.current.id == "exchange" and not feature.enabled, "the notice selects the exchange switch without enabling it")
        do
            local mail = visibleEntries()[3]
            check(mail and mail.label:GetText() == ns.L.o_exchange_mail and mail.switch:IsVisible()
                and mail.entry.item.disabled(), "mail has its own visible settings entry even when Exchange is off")
        end
        click(navButton("Exchange"))
        SlashCmdList.FAMULUS("exchange demo")
        check(not feature.View() and not feature.enabled, "demo does not enable guild communication")
        local eventsAPI = C_EventUtils
        C_EventUtils = { IsEventValid = function(event) return event == "NEW_RECIPE_LEARNED" end }
        enable("exchange")
        C_EventUtils = eventsAPI
        mock.Advance(0.1)
        do
            click(pageTab("Settings"))
            click(visibleEntries()[2])
            local tips, filter, mail = visibleRows()[1], visibleRows()[2], visibleEntries()[3]
            check(tips.label:GetText() == ns.L.o_exchange_tooltips and tips.toggle.on, "item tooltips default on")
            check(filter.label:GetText() == ns.L.o_exchange_offersOnly and feature:Get("offersOnly"), "offer filter defaults on")
            click(filter)
            check(not feature:Get("offersOnly"), "offer filter can be disabled")
            click(tips)
            check(filter.disabled and filter.item.reason() == ns.L.ui_tip_enable:format(ns.L.o_exchange_tooltips)
                and not mail.entry.item.disabled(), "only the offer filter depends on item tooltips")
            click(filter)
            click(tips)
            check(not filter.disabled and not feature:Get("offersOnly"), "disabled filter preserves the saved choice")
            click(filter)
            click(mail)
            check(detail.title:GetText() == ns.L.o_exchange_mail and detail.desc:GetText() == ns.L.o_exchange_mail_desc,
                "selecting the mail entry explains the assistant")
            click(mail.switch)
            check(feature.events.MAIL_SHOW and mail.toggle.on, "mail switch activates the mailbox listener")
            click(mail.switch)
            check(not feature.events.MAIL_SHOW and not mail.toggle.on, "mail switch releases the mailbox listener")
            click(navButton("Exchange"))
        end
        local data = feature.Data()
        check(button("All"):GetHeight() == view.search:GetHeight() and view.search:GetWidth() > 250
            and view.search.mockPoint[4] + view.search:GetWidth() == view:GetWidth(),
            "the board uses the former view controls' space for a wider right-aligned search")
        check(view.status:IsVisible() and view.status.label:GetText() == ns.L.ui_exchange_empty
            and view.empty:GetText() == ns.L.ui_state_offer and view.empty.mockJustifyH == "CENTER"
            and view.status.button.label:GetText() == ns.L.ui_state_post, "a quiet guild gets a centered introduction")
        check(view.inputs[1].parent.formDivider:IsVisible()
            and -view.search.mockPoint[5] == view.inputs[1].parent:GetHeight() + 16,
            "the saved exchange post keeps the same divider and filter gap")
        check(button("All").mockPoint[5] == view.search.mockPoint[5]
            and button("I can help").mockPoint[4] + button("I can help"):GetWidth() < view.search.mockPoint[4],
            "filters and view controls fit one row at normal width")
        click(button("For me"))
        check(view.empty:GetText() == ns.L.ui_exchange_no_mine, "no matching offers")
        click(button("I can help"))
        check(view.empty:GetText() == ns.L.ui_exchange_no_help, "no matching requests")
        click(view.status.button)
        check(button("All").on and view.status.button.label:GetText() == ns.L.ui_state_post,
            "resetting the board filter restores the first-post action")
        click(view.status.button)
        check(view.inputs[1]:IsVisible() and not view.status.button:IsVisible() and #data.own[1] == 0,
            "starting a first post opens the editor without publishing")
        do
            local first, second = view.inputs[1].edit, view.inputs[2].edit
            check(mock.focus == first and not view:Changed(), "opening a post focuses the first item without changing it")
            first.scripts.OnTabPressed(first)
            check(mock.focus == second, "Tab advances from requests to offers")
            mock.state.shift = true
            second.scripts.OnTabPressed(second)
            check(mock.focus == first, "Shift-Tab goes from offers to requests")
            first.scripts.OnTabPressed(first)
            mock.state.shift = nil
            check(mock.focus == second and not view.search:IsVisible(), "reverse order stays inside the editor")
            second.scripts.OnTabPressed(second)
            first:SetText("2592")
            first.scripts.OnEnterPressed(first)
            mock.Advance(0.1)
            check(first:GetText() == "" and view:Changed() and #data.own[1] == 0, "Enter accepts an item before saving")
            check(previewItem(2592) and not previewItem(2592).actionCard.divider:IsShown()
                and previewItem(2592).mockPoint[4] > view.inputs[1]:GetWidth(),
                "draft requests appear in the right preview without a contact footer")
            second:SetText("unfinished")
            click(navButton("Aliases"))
            editor.name.edit:SetText("Draft name")
            click(navButton("Exchange"))
            check(second:GetText() == "unfinished" and button("Wool Cloth").mark:GetText() == "×"
                and not first:HasFocus(), "returning preserves chips and raw text without stealing focus")
            window.search.edit:SetText("unrelated")
            ns:ToggleOptions()
            local prompt = window.prompt
            check(window:IsShown() and prompt:IsVisible() and prompt.areas:GetText() == "Exchange  ·  Aliases",
                "a close request lists all drafts while searching")
            prompt.scripts.OnKeyDown(prompt, "ESCAPE")
            check(not prompt:IsShown() and view:Changed() and editor:Changed(), "Escape retains both drafts")
            local playing = sparkGroups()
            window:Hide()
            check(sparkGroups() == playing, "Escape restores the current page's particle state")
            check(window:IsShown() and window.search.edit:GetText() == "" and not prompt:IsShown(),
                "Escape exits search before closing the editor")
            check(second:GetText() == "unfinished" and view:Changed(), "search cannot discard an exchange draft")
            ns:ToggleOptions()
            mock.Click(prompt.discard)
            check(not window:IsShown() and not editor:Changed() and not view:IsEditing() and #data.own[1] == 0,
                "confirmed close clears all transient inputs without publishing")
            ns:ToggleOptions()
            mock.Advance(0.2)
            check(not first:HasFocus() and not second:HasFocus(), "opening the window leaves the keyboard alone")
            click(view.status.button)
        end
        local hints = service.Suggestions(data.own)
        check(view.inputs[1].parent ~= view and not view.inputs[1].parent.surface
            and not view.inputs[1].parent.formDivider:IsVisible()
            and view.inputs[1].ground:Look().fill.token == "input" and view.search.ground:Look().fill.token == "input"
            and view.inputs[1].mockPoint[4] == 0
            and view.inputs[2].mockPoint[4] == 0 and view.inputs[2].mockPoint[5] < view.inputs[1].mockPoint[5]
            and view.inputs[2]:GetWidth() == math.floor(view:GetWidth() * 0.7) - ns.UI.space.card
            and not view.search:IsVisible() and not view.status:IsVisible() and not view.reset:IsVisible(),
            "exchange fields span the editor without the board toolbar, status or divider")
        check(hints[1].profession.name == "Tailoring" and hints[1].profession.rank == 112
            and table.concat(hints[1].ids, ",") == "-197,2592,4306" and hints[2].profession.name == "Cooking"
            and hints[2].ids[1] == -185 and hints[2].ids[2] == 6291, "private suggestions grouped by profession and rank")
        check(button("Wool Cloth"):GetWidth() < 200, "suggestions use content-sized chips")
        do
            local suggestion = button("Wool Cloth")
            local cancel = button("Cancel")
            local height = ns.UI.Options.HEIGHT - ns.UI.Options.HEADER - 18
            check(suggestion.mockPoint[5] < view.inputs[1].mockPoint[5]
                and suggestion.mockPoint[5] - suggestion:GetHeight() > view.inputs[2].mockPoint[5],
                "profession suggestions stay between requests and offers")
            check(view:GetHeight() == height and cancel:GetHeight() - cancel.mockPoint[5] == height,
                "a short editor fills the viewport with actions at the bottom")
            local viewport = window.scroll
            local previousHeight = viewport:GetHeight()
            viewport:SetHeight(height - 0.001)
            viewport.scripts.OnSizeChanged(viewport, view:GetWidth())
            check(not viewport.track:IsShown(), "a rounded exchange viewport has no full-height scrollbar")
            viewport:SetHeight(previousHeight)
            viewport.scripts.OnSizeChanged(viewport, view:GetWidth())
            local split
            for _, line in ipairs(view.regions or {}) do
                if line:IsVisible() and line.mockPoint and line.mockPoint[1] == "BOTTOMLEFT"
                    and line.mockPoint[2] == view.inputs[1].parent then split = line end
            end
            check(split and split.mockPoint[5] == 0, "the vertical rule reaches the bottom of the editor")
            local tall = view:Layout(view:GetWidth(), false, 100)
            check(tall > 100 and cancel:GetHeight() - cancel.mockPoint[5] == tall
                and button("Publish post").mockPoint[5] < 0, "the editor grows when the viewport is too short")
            view:Layout(view:GetWidth(), false, height)
        end
        local function loading(id)
            for _, frame in ipairs(mock.frames) do
                if frame.parent == view and frame.id == id and frame.loading and frame:IsVisible() then
                    return frame
                end
            end
        end
        local fish = loading(6291)
        check(fish and not fish.iconEdge:IsShown() and fish.strip.animation:IsPlaying() and not fish.icon:IsShown() and not fish.label:IsShown()
            and not fish.action and fish.strip:GetWidth() > 100, "uncached suggestions reserve a long, noninteractive loading strip")
        local timerCount = mock.ActiveTimers()
        for id = 100001, 100050 do
            feature.waiting[id] = {}
            feature.WatchItem(id)
        end
        check(mock.ActiveTimers() == timerCount, "fifty further item requests share the existing deadline timer")
        for id = 100001, 100050 do feature.waiting[id] = nil end
        local requests = mock.count("C_Item.RequestLoadItemDataByID")
        ns:Fire("EXCHANGE_CHANGED")
        mock.Advance(0.1)
        check(requests > 0 and mock.count("C_Item.RequestLoadItemDataByID") == requests, "one request per pending item across layouts")
        mock.state.itemNames[6291] = "Raw Brilliant Smallfish"
        mock.state.itemIcons[6291] = 133894
        mock.Fire("GET_ITEM_INFO_RECEIVED", 6291, true)
        mock.Advance(0.1)
        check(not fish.strip.animation:IsPlaying() and button("Raw Brilliant Smallfish").action
            and not feature.waiting[6291], "the localized item replaces its strip after a cache notification")
        mock.state.professions[2] = { name = "Blacksmithing", id = 164, rank = 96 }
        ns:Fire("EXCHANGE_CHANGED")
        mock.Advance(0.1)
        local bronze = loading(2841)
        mock.Fire("ITEM_DATA_LOAD_RESULT", 2841, false)
        mock.Advance(0.1)
        check(bronze and not bronze.strip.animation:IsPlaying() and not loading(2841), "failed suggestions stop and disappear")
        mock.state.itemNames[2841], mock.state.itemIcons[2841] = "Bronze Bar", 133227
        mock.Fire("ITEM_DATA_LOAD_RESULT", 2841, true)
        mock.Advance(0.1)
        check(button("Bronze Bar").action ~= nil, "a later successful load restores the material")
        mock.Advance(8.1)
        check(not loading(2840) and feature.waiting[2840].failed, "a missing load event cannot leave the strip running")
        do
            local search, field = ns.ItemSearchService, view.inputs[1]
            local slots, item, index = C_Container.GetContainerNumSlots, C_Container.GetContainerItemID, Enum.BagIndex
            local scans, bankOpen = 0, true
            Enum.BagIndex = { CharacterBankTab_1 = 6, CharacterBankTab_9 = 14, AccountBankTab_1 = 15 }
            C_Container.GetContainerNumSlots = function(bag)
                scans = scans + 1
                assert(bag < 15)
                return (bag == 0 or (bankOpen and bag == 14)) and 2 or 0
            end
            C_Container.GetContainerItemID = function(bag, slot)
                if slot == 2 then return mock.SECRET end
                return bag == 0 and 900001 or 900002
            end
            mock.state.itemNames[900001], mock.state.itemNames[900002] = "Étoffe privée", "Bankstück"
            mock.state.itemNames[2771], mock.state.itemIcons[2771] = "Zinnerz", 134579
            search.Stop(true)
            mock.Fire("BANKFRAME_OPENED")
            bankOpen = false
            mock.Fire("BAG_UPDATE_DELAYED")
            field.edit:SetText("ZiNn")
            mock.Advance(0.1)
            check(button("Zinnerz").id == 2771 and not service.InventoryIDs()[2771],
                "partial localized ore search needs no stock, mining skill or guild post")
            field.edit:SetText(" ZINNERZ ")
            field.onEnter()
            mock.Advance(0.1)
            check(button("Zinnerz").mark:GetText() == "×" and field.edit:GetText() == "",
                "Enter accepts a local exact match before the next render")
            mock.state.itemNames[3576], mock.state.itemIcons[3576] = "Zinnbarren", 133219
            field.edit:SetText("Zinn")
            mock.Advance(0.1)
            local divider
            for _, region in ipairs(view.regions or {}) do
                if region:IsShown() and region:GetWidth() == field:GetWidth() then divider = region end
            end
            local tin = button("Zinnbarren")
            check(tin.mark:GetText() == "+" and button("Zinnerz").mark:GetText() == "×"
                and divider and divider.mockPoint[5] < tin.mockPoint[5]
                and divider.mockPoint[5] > button("Zinnerz").mockPoint[5],
                "a column rule separates results from selected items")
            check(button("Zinnerz").ground.state == "chosen" and not tin.ground.state and not field.notice,
                "mixed results highlight only the matching selection and keep the add chip neutral")
            click(tin)
            field.edit:SetText("Zinn")
            mock.Advance(20)
            check(field.notice == "ui_exchange_duplicates" and not field.problem and field.ground.state ~= "error"
                and button("Zinnerz").ground.state == "chosen" and button("Zinnbarren").ground.state == "chosen",
                "two selected matches share a plural notice and have accent borders without a field error")
            field.edit:SetText("2771")
            mock.Advance(0.1)
            check(field.notice == "ui_exchange_duplicate" and button("Zinnerz").ground.state == "chosen"
                and not button("Zinnbarren").ground.state, "exact ID highlights just one selected item")
            check(divider and not divider:IsShown() and button("Zinnerz").mark:GetText() == "×",
                "an already selected item ID shows no add chip or divider")
            field.edit:SetText("")
            mock.Advance(0.1)
            check(not field.notice and not button("Zinnerz").ground.state and not button("Zinnbarren").ground.state,
                "clearing the query retires the notice and resets both pooled chips")
            click(button("Zinnbarren"))
            mock.state.itemNames[3576], mock.state.itemIcons[3576] = nil, nil
            click(button("Zinnerz"))
            local before = scans
            local bag = search.Find(data, "étoffe", 1)
            local bank = search.Find(data, "STÜCK", 2)
            check(bag[1] == 900001 and bank[1] == 900002 and before == scans,
                "search includes personal bags and previously seen bank tabs without scanning per field")
            local count = mock.count("C_Item.RequestLoadItemDataByID")
            mock.Advance(0.17)
            local sent = mock.count("C_Item.RequestLoadItemDataByID") - count
            check(sent > 0 and sent <= 12, "two fields share one bounded batch of cold requests")
            mock.state.itemNames[2770] = "Kupfererz"
            mock.Fire("ITEM_DATA_LOAD_RESULT", 2770, true)
            check(search.Find(data, "kupfer", 1)[1] == 2770, "a late item name is available to the active search")
            search.Clear(1)
            search.Clear(2)
            mock.Advance(0.3)
            check(mock.count("C_Item.RequestLoadItemDataByID") == count + sent, "clearing both fields stops indexing")
            service.InventoryChanged()
            local demoHits = search.Find({ demo = true, posts = {} }, "bankstück", 1)
            check(#demoHits == 0 and scans == before, "demo search never scans or suggests personal inventory")
            view:Hide()
            mock.Advance(0.3)
            check(mock.count("C_Item.RequestLoadItemDataByID") == count + sent, "hiding the board cancels pending search work")
            view:Show()
            C_Container.GetContainerNumSlots, C_Container.GetContainerItemID, Enum.BagIndex = slots, item, index
            service.InventoryChanged(true)
            search.Stop(true)
            local read, reads = C_Item.GetItemNameByID, 0
            local sample = next(ns.RecipeService.spells[164])
            C_Item.GetItemNameByID = function(id)
                reads = reads + 1
                if id == sample then return "Plans: Test Pattern" end
                return "Material " .. id
            end
            field.edit:SetText("test pattern")
            mock.Advance(1.6)
            local firstReads = reads
            local results, _, busy = search.Find(data, "test pattern", 1)
            check(not busy and results[1] == sample and reads >= 1495, "search indexes the teaching items across professions")
            check(#search.Find(data, "material", 2) == 8 and reads == firstReads,
                "cached names serve both fields and only eight results reach the UI")
            local first = search.Find(data, "material", 1)
            local remaining = search.Find(data, "material", 1, { first[1], first[2] })
            check(#remaining == 8 and remaining[1] == first[3] and not service.Contains(remaining, first[1])
                and not service.Contains(remaining, first[2]) and search.Find(data, "material", 2)[1] == first[1],
                "selected items free up result slots and remain available on the opposite side")
            field.edit:SetText("")
            C_Item.GetItemNameByID = read
            search.Stop(true)
            mock.state.itemNames[2770], mock.state.itemNames[2771], mock.state.itemIcons[2771] = nil, nil, nil
            mock.state.itemNames[900001], mock.state.itemNames[900002] = nil, nil
        end
        click(button("Wool Cloth"))
        view.inputs[1].edit:SetText("Wool Cloth")
        view.inputs[1].onEnter()
        mock.Advance(0.1)
        check(view.inputs[1].notice == "ui_exchange_duplicate" and not view.inputs[1].problem
            and view.inputs[1].ground.state ~= "error" and view.inputs[1].edit:GetText() == "Wool Cloth",
            "duplicates stay in the field and explain the conflict")
        click(button("Publish post"))
        check(view.inputs[1]:IsVisible() and #data.own[1] == 0, "an invalid field cannot publish a partial draft")
        view.inputs[1].edit:SetText("")
        view.inputs[2].edit:SetText("unknown")
        view.inputs[2].onEnter()
        mock.Advance(0.1)
        check(not view.inputs[2].problem and view.inputs[2].submitted, "Enter waits for pending item names before reporting a miss")
        mock.Advance(20)
        check(view.inputs[2].problem == "ui_exchange_invalid" and not view.inputs[1].problem, "error stays on the offer side")
        check(view.inputs[2].ground.state == "error" and view.inputs[2].errorText:GetText() == ns.L.ui_exchange_invalid,
            "the invalid offer has its own error border and message")
        view.inputs[2].edit:SetText("irOn")
        mock.Advance(0.1)
        check(not view.inputs[2].problem and button("Iron Bar").mark:GetText() == "+", "typing a partial name suggests an item")
        click(button("Iron Bar"))
        check(#data.own[1] == 0 and #data.own[2] == 0, "editing does not publish")
        view.inputs[1].edit.scripts.OnEnterPressed(view.inputs[1].edit)
        mock.Advance(2)
        check(not view:IsEditing() and not view.inputs[1].edit:HasFocus(), "Enter in an empty field saves the complete post and releases focus")
        local sent = mock.sent[#mock.sent - 1]
        check(sent and sent.prefix == "FamulusTrade" and sent.chatType == "GUILD" and sent.text:match("^1[HD]~2592~3575$"),
            "item snapshots still contain only item IDs")
        check(mock.sent[#mock.sent].text == "1P~164:96,197:112" and ns:GetDefault("exchange", "professions") == nil,
            "an active post includes primary ranks without a separate preference")
        check(window.feedback.key == "ui_feedback_post_saved", "the board confirms the local save")
        for _, name in ipairs({ "Wool Cloth", "Iron Bar" }) do
            local chip = button(name)
            check(chip:GetWidth() == chip:GetHeight() and chip.icon:IsVisible() and not chip.label:IsShown()
                and not chip.action and not chip.ground and chip.iconEdge:IsShown()
                and chip.icon:GetWidth() == ns.UI.iconSize.item,
                "saved entries keep only the item edge on read-only icons for " .. name)
        end
        click(button("Edit"))
        do
            local original = data.own
            check(button("Wool Cloth").label:IsVisible() and button("Iron Bar").label:IsVisible()
                and button("Wool Cloth").ground and button("Iron Bar").ground,
                "editing restores names and control surfaces on both sides")
            click(button("Wool Cloth"))
            click(button("Iron Bar"))
            check(not window.prompt:IsShown() and data.own == original, "removing chips only changes the draft")
            click(button("Save"))
            check(window.prompt:IsVisible() and window.prompt.titleKey == "ui_post_remove_title", "withdrawing the post requires confirmation")
            window.prompt.scripts.OnKeyDown(window.prompt, "ENTER")
            check(window.prompt:IsShown() and data.own == original, "Enter never confirms removal")
            window.prompt.scripts.OnKeyDown(window.prompt, "ESCAPE")
            check(not window.prompt:IsShown() and view:Changed() and data.own == original, "Escape preserves both draft and post")
            click(button("Save"))
            click(window.prompt.discard)
            check(not view:IsEditing() and #data.own[1] + #data.own[2] == 0
                and window.feedback.key == "ui_feedback_post_removed", "confirmation withdraws both sides")
            feature.Save(original, data)
            mock.Advance(2)
            click(button("Edit"))
        end
        local target = view.inputs[2]
        target.edit.scripts.OnEnter(target.edit)
        mock.state.cursorKind, mock.state.cursorID = "item", 4306
        mock.Fire("CURSOR_CHANGED")
        check(target.ground.state == "drop" and view.inputs[1].ground.state ~= "drop"
            and target.ground:Look().border.token == "accent", "only the hovered item target lights up")
        view.inputs[2].edit.scripts.OnReceiveDrag()
        check(target.ground.state == "hover", "dropping restores the normal hover state")
        target.edit.scripts.OnLeave(target.edit)
        mock.Advance(0.1)
        check(mock.state.cursorID == nil and button("Silk Cloth").mark:GetText() == "×", "drop a bag item into offers")
        click(button("Silk Cloth"))
        view.inputs[1].edit:SetFocus()
        mock.state.shift = true
        HandleModifiedItemClick("|cff00ff00|Hitem:4306:0|h[Silk Cloth]|h|r")
        mock.state.shift = nil
        mock.Advance(0.1)
        check(button("Silk Cloth").mark:GetText() == "×", "a link adds an item to the focused side")
        click(button("Cancel"))
        check(#data.own[1] == 1, "cancel discards draft additions")
        local function message(text, name, channel)
            mock.Fire("CHAT_MSG_ADDON", "FamulusTrade", text, channel or "GUILD", name or "Mira Dawn")
        end
        message("1D~3575~2592", nil, "WHISPER")
        message("1D~3575~2592", "Test Player")
        message("1D~3575~2592", "Stranger")
        message("1D~0~")
        message("1D~1,1~")
        message("1D~1~1")
        message("1D~1,2,3,4,5,6,7,8,9,10,11~")
        message(mock.SECRET)
        check(not next(data.posts), "ignore whispers, malformed posts, duplicates, oversized lists and secrets")
        local before = #mock.sent
        mock.state.lockdown = true
        message("1H~3575~2592")
        message("1H~3575~2592")
        mock.Advance(2)
        check(#mock.sent == before, "guild greetings wait through chat lockdown")
        mock.state.lockdown = nil
        mock.Advance(5)
        check(#mock.sent == before + 2 and mock.sent[#mock.sent - 1].text == "1D~2592~3575"
            and mock.sent[#mock.sent].text == "1P~164:96,197:112", "greetings get one item and one rank snapshot")
        message("1D~4306~2592", "Borin Iron")
        do
            local key = ns.SocialService.Key("Mira Dawn")
            for _, value in ipairs({ "185:30", "164:0", "164:20,164:21", "197:2,164:4", "182:10,", "164:2,171:3,182:4" }) do
                message("1P~" .. value)
                check(not data.posts[key].professions, "ignore invalid profession snapshot " .. value)
            end
            message("1P~164:120,186:205", nil, "WHISPER")
            check(not data.posts[key].professions, "ranks cannot arrive by whisper")
            message("1P~164:120,186:205")
            message("1D~2592,3575,4306,11001,11002~11003,11004,11005,11006")
            local ranks = data.posts[key].professions
            check(service.ProfessionText(ranks) == "Blacksmithing 120 · Mining 205",
                "profession ranks survive a new item snapshot")
            local jobs = ns.UI.Text(view, ns.UI.fontSize.caption, "textMuted")
            ns.UI.SetExchangeJobs(jobs, service.ProfessionText(ranks), 130)
            check(jobs:GetText() == "Blacksmithing 120\nMining 205", "break before the second profession")
            ns.UI.SetExchangeJobs(jobs, service.ProfessionText(ranks), 300)
            check(jobs:GetText() == service.ProfessionText(ranks), "wide cards restore the separator")
            jobs:Hide()
            local owned, bank = mock.state.owned, mock.state.bank
            for id = 11001, 11006 do
                mock.state.itemNames[id], mock.state.itemIcons[id] = "Zinc " .. id, 132905
            end
            mock.state.owned, mock.state.bank = { [11001] = 4, [2592] = 15, [4306] = 1 }, { [11002] = 9 }
            mock.Fire("BAG_UPDATE_DELAYED")
            mock.Advance(0.1)
            local function section(side)
                for _, frame in ipairs(mock.frames) do
                    if frame.parent == view and frame.key == key and frame.side == side and frame:IsVisible() then
                        return frame
                    end
                end
            end
            local wanted, offered = section(1), section(2)
            local ranked = service.Model({
                own = { { 11006 }, { 11005 } },
                posts = { [key] = { { 11003, 11002, 11001, 11005 }, { 11004, 11006 } } },
            }, feature.Members(), 1)
            local requests, offers = ranked[1][1], ranked[1][2]
            check(requests[1].id == 11005 and requests[2].id == 11001 and requests[3].id == 11002
                and requests[4].id == 11003 and offers[1].id == 11006,
                "personal matches precede alphabetical stock and remaining items on the board")
            check(wanted.label:GetText() == "2 more items" and offered.label:GetText() == "1 more item",
                "each fold control names the number of hidden items")
            check(wanted and offered and wanted.bag and wanted.bag.count:GetText() == "13x"
                and wanted.bag.tip:find("Zinc 11001", 1, true) and wanted.bag.tip:find("Zinc 11002", 1, true),
                "folded requests sum only hidden bag and bank items and explain the total")
            local card = wanted.actionCard
            local height = card:GetHeight()
            click(wanted)
            check(card:GetHeight() > height and not wanted.bag:IsShown() and section(2).tip == ns.L.ui_exchange_expand,
                "each section expands separately and restores item badges")
            click(wanted)
            check(card:GetHeight() == height, "folding restores the card height")
            view.search.edit:SetText("Zinc")
            mock.Advance(0.2)
            check(not section(2) and button("Zinc 11006"):IsVisible(), "search never hides matching items")
            view.search.edit:SetText("")
            message("1P~")
            check(not data.posts[key].professions, "withdrawn profession data disappears from an active post")
            message("1D~3575~2592")
            mock.state.owned, mock.state.bank = owned, bank
            for id = 11001, 11006 do mock.state.itemNames[id], mock.state.itemIcons[id] = nil, nil end
            mock.Fire("BAG_UPDATE_DELAYED")
            mock.Advance(0.2)
            local quantity = { bags = 2, bank = 1, total = 3 }
            local recipe = { id = 2881, name = "Plans", stock = quantity }
            local category = { skill = 164, name = "Smithing", stock = { total = 3, bags = 2, bank = 1, items = { [2881] = quantity } } }
            check(service.HiddenStock({ recipe, category }, 0).total == 3
                and not service.HiddenStock({ recipe, category }, 1)
                and not service.HiddenStock({ category, recipe }, 1), "explicit and category recipe matches count once")
        end
        local function bagLine(id, bag, getter)
            local original, lines = GameTooltip.AddLine, {}
            local colors = {}
            GameTooltip.AddLine = function(_, line, r, g, b)
                local bullet = ns.UI.exchangeBullet
                if line:sub(1, #bullet) == bullet then line = "• " .. line:sub(#bullet + 1) end
                lines[#lines + 1] = line
                colors[line] = { r, g, b }
            end
            mock.state.bagItem = id
            mock.state.tooltipInfo = { getterName = getter or "GetBagItem", getterArgs = { bag or 0, 1 } }
            for _, hook in ipairs(TooltipDataProcessor.postCalls) do
                if hook.dataType == Enum.TooltipDataType.Item then hook.fn(GameTooltip, { id = id }) end
            end
            GameTooltip.AddLine = original
            mock.state.bagItem, mock.state.tooltipInfo = nil, nil
            return table.concat(lines, "\n"), colors
        end
        local loginPacket
        local function TestRecipePosts()
            local available = service.AvailableRecipes(data.own, {
                { skill = 186, rank = 100 }, { skill = 164, rank = 1 },
                { skill = 164, rank = 1 }, { skill = 185, rank = 0 },
            })
            check(#available == 1 and available[1] == 164, "only supported learned professions appear once")
            local instant, slots = C_Item.GetItemInfoInstant, C_Container.GetContainerNumSlots
            local scanned, cold = 0, true
            C_Item.GetItemInfoInstant = function(id)
                if id == 2881 and cold then return id, nil, nil, nil, nil, 9, mock.SECRET end
                if id == 2881 or id == 2882 then return id, nil, nil, nil, nil, 9, 4 end
                if id == 2406 then return id, nil, nil, nil, nil, 9, 0 end
                return instant(id)
            end
            C_Container.GetContainerNumSlots = function(bag)
                scanned = scanned + 1
                return bag == 0 and 1 or 0
            end
            service.InventoryChanged(true)
            message("1R~164", nil, "WHISPER")
            message("1R~164", "Stranger")
            for _, invalid in ipairs({ "1R~186", "1R~164,164", "1R~0164", "1R~197,164", "1R~164,", "1R~164~" }) do
                message(invalid)
            end
            check(bagLine(2881) == "", "reject invalid or non-guild recipe snapshots")
            message("1R~164")
            message("1D~2881~2592")
            message("1R~164", "Borin Iron")
            check(bagLine(2881) == "Wanted by:\n• Mira Dawn", "unknown recipe metadata preserves the explicit request")
            cold = false
            mock.Fire("ITEM_DATA_LOAD_RESULT", 2881, true)
            check(bagLine(2881) == "Wanted by:\n• Mira Dawn\n• Borin Iron" and bagLine(2406) == "" and scanned == 0,
                "merge recipe and item requests once per person, without enumerating bags on hover")
            local info = C_Container.GetContainerItemInfo
            do
                local owned, bank, index = mock.state.owned, mock.state.bank, Enum.BagIndex
                local previousSlots = C_Container.GetContainerNumSlots
                local mixed, atBank = false, true
                local bound = true
                Enum.BagIndex = { ReagentBag = 5, CharacterBankTab_1 = 12, CharacterBankTab_9 = 12 }
                C_Container.GetContainerNumSlots = function(bag)
                    if bag == 0 then return mixed and 2 or 1 end
                    return bag == 12 and atBank and 1 or 0
                end
                C_Container.GetContainerItemInfo = function(bag, slot)
                    return { itemID = 2881, isLocked = false, isBound = slot == 1 and bound, stackCount = 1 }
                end
                mock.state.owned, mock.state.bank = { [2881] = 1 }, { [2881] = 1 }
                mock.Fire("BAG_UPDATE_DELAYED")
                check(bagLine(2881) == "" and not feature.MailRows() and service.HelpCount() == 0
                    and #service.Model(data, feature.Members(), 5) == 0,
                    "soulbound plans never satisfy exact or profession requests in bags or the bank")
                bound = mock.SECRET
                check(bagLine(2881) == "", "restricted binding data cannot disclose a request")
                bound, mixed, atBank = true, true, false
                mock.state.owned[2881] = 2
                mock.Fire("BAG_UPDATE_DELAYED")
                local matches = service.Model(data, feature.Members(), 5)
                check(#matches == 2 and matches[1][1][1].stock.total == 1 and matches[2][1][1].stock.bags == 1
                    and bagLine(2881) == "" and feature.MailRows()[2].count == 1,
                    "only the unbound copy counts and a closed bank retains its observed bindings")
                bound = false
                check(bagLine(2881):find("Mira Dawn", 1, true), "tooltip reads the current copy on every hover")
                C_Container.GetContainerNumSlots = previousSlots
                mock.state.owned, mock.state.bank, Enum.BagIndex = owned, bank, index
                service.InventoryChanged(true)
            end
            C_Container.GetContainerItemInfo = function()
                return { itemID = mock.state.bagItem or 2881, isLocked = false, isBound = false, stackCount = 1 }
            end
            local mail = feature.MailRows()
            check(#mail == 4 and mail[2] == mail[4] and mail[2].id == 2881,
                "mail combines category and exact requests and resolves each recipe once")
            do
                local function plans(id)
                    local lines = bagLine(id)
                    return (lines:gsub("|T[^|]+|t", "*"))
                end
                local offline = "Wanted by:\n* Borin Iron · Blacksmithing 55\n• Mira Dawn · Blacksmithing 185"
                local online = "Wanted by:\n* Mira Dawn · Blacksmithing 185\n• Borin Iron · Blacksmithing 55"
                check(not mail[2].recommended, "missing ranks never imply a recommendation")
                message("1P~164:185")
                message("1P~164:55,186:205", "Borin Iron")
                check(plans(2881) == offline and feature.MailRows()[2].recommended.name == "Borin Iron",
                    "the lowest sufficient rank wins even offline, including the exact minimum")
                local lang, accent, font = ns:GetOption("general", "language"), ns:GetOption("general", "accent"), ns:GetOption("general", "font")
                for i, code in ipairs(ns:GetLocaleCodes()) do
                    ns:SetOption("general", "language", code)
                    ns:SetOption("general", "accent", ns.UI.accents[i])
                    for family in pairs(ns.UI.fontFamilies) do
                        ns:SetOption("general", "font", family)
                        local lines, colors = bagLine(2881)
                        local r, g, b = ns.UI.Color("accent")
                        local tint = string.format(":%d:%d:%d|t ", math.floor(r*255+0.5), math.floor(g*255+0.5), math.floor(b*255+0.5))
                        local first = lines:match("\n([^\n]+)")
                        local second = "• Mira Dawn · " .. ns.L.ui_exchange_job_164 .. " 185"
                        check(lines:find(ns.L.tt_exchange_wanted .. "\n|T" .. ns.UI.media.star, 1, true) == 1
                            and lines:find(tint .. "Borin Iron · " .. ns.L.ui_exchange_job_164 .. " 55\n" .. second, 1, true)
                            and colors[first][1] == ns.UI.Color("tooltipOffline") and colors[second][1] == ns.UI.Color("tooltipGuild"),
                            code .. " " .. family .. " localizes recipe ranks and tints only the recommendation star")
                    end
                end
                ns:SetOption("general", "language", lang)
                ns:SetOption("general", "accent", accent)
                ns:SetOption("general", "font", font)
                ns.AliasService.Set("Borin Iron", "Max")
                check(plans(2881) == offline:gsub("Borin Iron", "Borin Iron (Max)"),
                    "the alias stays next to the recipe recipient before the profession")
                ns.AliasService.Set("Borin Iron", nil)
                mock.state.ignored = { ["Borin Iron"] = true }
                check(plans(2881) == "Wanted by:\n* Mira Dawn · Blacksmithing 185" and feature.MailRows()[2].recommended.name == "Mira Dawn",
                    "ignoring the best match immediately promotes the next eligible recipient")
                mock.state.ignored = nil
                message("1D~~")
                check(plans(2881) == offline and plans(2882) == online and plans(2881) == offline,
                    "two plans sharing a category use independent minimum ranks")
                message("1P~164:55")
                check(plans(2881) == online:gsub("185", "55"), "equal ranks prefer the online character")
                message("1P~164:30")
                check(plans(2882) == "Wanted by:\n• Borin Iron · Blacksmithing 55\n• Mira Dawn · Blacksmithing 30"
                    and plans(2881) == offline:gsub("185", "30") and feature.MailRows()[2].recommended.name == "Borin Iron",
                    "rank updates reorder cached recipients and put the closest insufficient rank first")
                message("1P~164:54", "Borin Iron")
                check(not feature.MailRows()[2].recommended, "nobody is recommended below the minimum")
                message("1P~186:300", "Borin Iron")
                check(plans(2881) == "Wanted by:\n• Borin Iron\n• Mira Dawn · Blacksmithing 30" and not feature.MailRows()[2].recommended,
                    "an unrelated profession is unknown and precedes insufficient ranks without a recommendation")
                message("1P~164:55")
                check(plans(2881) == "Wanted by:\n* Mira Dawn · Blacksmithing 55\n• Borin Iron" and feature.MailRows()[2].recommended.name == "Mira Dawn",
                    "a sufficient rank precedes an unknown rank")
                message("1P~")
                message("1P~", "Borin Iron")
                message("1D~2881~2592")
            end
            C_Container.GetContainerItemInfo = info
            message("1D~~")
            check(bagLine(2881) == "Wanted by:\n• Mira Dawn\n• Borin Iron", "independent snapshots work in either order")
            local owned, bank = mock.state.owned, mock.state.bank
            mock.state.bagItem, mock.state.owned, mock.state.bank = 2881, { [2881] = 1 }, { [2881] = 2 }
            mock.Fire("BAG_UPDATE_DELAYED")
            local cards = service.Model(data, feature.Members(), 5, "Blacksmith")
            local item = cards[1] and cards[1][1][1]
            check(#cards == 2 and item and item.stock.total == 3 and not item.offeredByMe and service.HelpCount() == 2,
                "recipe stock qualifies each requester once without suggesting a saved offer")
            local first = scanned
            do
                message("1P~164:185")
                message("1P~164:55", "Borin Iron")
                local slots = C_Container.GetContainerNumSlots
                C_Container.GetContainerNumSlots = function(bag) return bag == 0 and 2 or 0 end
                C_Container.GetContainerItemInfo = function(_, slot)
                    return { itemID = 2880 + slot, isBound = false, stackCount = 1 }
                end
                mock.state.itemNames[2881], mock.state.itemIcons[2881] = "Copper plan", 132905
                mock.state.itemNames[2882], mock.state.itemIcons[2882] = "Iron plan", 132905
                mock.state.owned[2882] = 1
                mock.Fire("BAG_UPDATE_DELAYED")
                local ranked = service.Model(data, feature.Members(), 5)
                check(ranked[1][1][1].recommendedRecipes[1] == 2881 and ranked[2][1][1].recommendedRecipes[1] == 2882,
                    "the same profession request can recommend different plans to different people")
                mock.Advance(0.2)
                local recommendations = 0
                for _, row in ipairs(mock.frames) do
                    if row.parent == view and row.skill == 164 and row:IsVisible() and row.recommendation then
                        recommendations = recommendations + 1
                        check(not row.star and row.icon.mockPoint[2] == 0
                            and row.bag.mockPoint[1] == "RIGHT", "recommended rows align the icon left and stock right")
                        row.scripts.OnEnter(row)
                        mock.Advance(0.2)
                        local note = ns.UI.tip.note:GetText()
                        check(note:find(mock.state.itemNames[row.recommendation[1]], 1, true) and #row.recommendation == 1,
                            "hover lists just the plan recommended on this card")
                        row.scripts.OnLeave(row)
                        local heading = ns.UI.RecommendationStar() .. ns.UI.Colored("accent", ns.L.ui_exchange_recommended_for)
                        check(note:find(heading .. "\n" .. ns.UI.exchangeBullet .. mock.state.itemNames[row.recommendation[1]], 1, true),
                            "only the recommendation heading and star use the accent, leaving recipe names plain")
                    end
                end
                check(recommendations == 2 and #view.legend.entries == 4, "recommendations appear only in board tooltips")
                message("1D~2881~")
                message("1D~2881~", "Borin Iron")
                ranked = service.Model(data, feature.Members(), 1)
                check(ranked[1][1][1].id == 2881 and ranked[1][1][1].recommendedRecipes
                    and not ranked[1][1][2].recommendedRecipes and not ranked[2][1][2].recommendedRecipes,
                    "an exact request owns its star without duplicating it or leaking it to another card")
                message("1D~~")
                message("1D~4306~2592", "Borin Iron")
                message("1P~")
                message("1P~", "Borin Iron")
                C_Container.GetContainerNumSlots, C_Container.GetContainerItemInfo = slots, info
                mock.state.owned[2882] = nil
                mock.state.itemNames[2881], mock.state.itemIcons[2881] = nil, nil
                mock.state.itemNames[2882], mock.state.itemIcons[2882] = nil, nil
                mock.Fire("BAG_UPDATE_DELAYED")
                mock.Advance(0.2)
                check(not service.Model(data, feature.Members(), 5)[1][1][1].recommendedRecipes,
                    "withdrawing ranks clears the recommendation")
                first = scanned
            end
            local sample = { own = { {}, { 2881 } }, posts = data.posts }
            cards = service.Model(sample, feature.Members(), 5, "plans")
            check(scanned == first and first > 0 and cards[1][1][1].offeredByMe, "saved plans mark category requests without rescanning")
            sample.own = { {}, {}, recipes = { 164 } }
            message("1D~~2881")
            cards = service.Model(sample, feature.Members(), 4)
            check(#cards == 1 and cards[1][2][1].requestedByMe, "a category highlights a specific offer")
            message("1R~")
            message("1R~", "Borin Iron")
            check(bagLine(2881) == "" and bagLine(4306) ~= "", "category withdrawal retains exact items")
            message("1D~3575~2592")
            C_Item.GetItemInfoInstant, C_Container.GetContainerNumSlots = instant, slots
            mock.state.bagItem, mock.state.owned, mock.state.bank = nil, owned, bank
            service.InventoryChanged(true)
            mock.Advance(0.2)
            local original = data.own
            click(button("Edit"))
            click(button("Tailoring patterns"))
            check(previewItem(-197) and previewItem(2592) and previewItem(3575) and data.own == original,
                "the local preview combines recipe categories, requests and offers without publishing")
            check(button("Wool Cloth").mockPoint[5] == button("Tailoring patterns").mockPoint[5],
                "selected recipes share a row with short item requests")
            click(button("Wool Cloth"))
            click(button("Iron Bar"))
            check(not previewItem(2592) and not previewItem(3575) and previewItem(-197),
                "removal updates the preview and keeps the remaining recipe request")
            click(button("Save"))
            mock.Advance(2)
            check(data.own.recipes[1] == 197 and mock.sent[#mock.sent - 2].text == "1R~197"
                and mock.sent[#mock.sent - 1].text == "1P~164:96,197:112"
                and mock.sent[#mock.sent].text:match("^1K~197~"),
                "category-only posts survive the editor and send skill IDs")
            local previous, attempts = mock.addonResult, 0
            mock.addonResult = function(msg)
                if msg.prefix == "FamulusTrade" then
                    attempts = attempts + 1
                    if attempts == 2 then return Enum.SendAddonMessageResult.ChannelThrottle end
                end
            end
            message("1H~3575~2592")
            mock.Advance(2)
            mock.Advance(5)
            mock.addonResult = previous
            check(attempts == 5 and mock.sent[#mock.sent - 2].text == "1R~197"
                and mock.sent[#mock.sent - 1].text == "1P~164:96,197:112"
                and mock.sent[#mock.sent].text:match("^1K~197~"),
                "a category-only post retries the throttled part before sharing knowledge")
            local sync, key = ns.RecipeSyncService, ns.SocialService.Key("Mira Dawn")
            local emptyBook, book = mock.sent[#mock.sent].text, C_SpellBook
            local reads, learned, unrelated = 0, true, false
            C_SpellBook = { IsSpellKnown = function(spell)
                reads = reads + 1
                if spell == 21143 then unrelated = true end
                return learned and (spell == 2389 or spell == 1257013)
            end }
            local start = #mock.sent
            for i = 1, 10 do mock.Fire("SPELLS_CHANGED") end
            mock.Advance(2.2)
            local packet = mock.sent[#mock.sent]
            check(#mock.sent == start + 1 and reads == 300 and not unrelated and packet.chatType == "GUILD"
                and packet.prefix == "FamulusTrade" and #packet.text < 100 and packet.text:match("^1K~197~"),
                "burst updates read only the requested profession once and send one bounded packet")
            message(packet.text)
            check(not data.posts[key].knowledge, "unsolicited knowledge does not create a request")
            message("1R~197")
            local post = data.posts[key]
            message(packet.text, nil, "WHISPER")
            message(packet.text:sub(1, -2))
            message(packet.text .. "A")
            message((packet.text:gsub("~%d+~%d+~", "~1800000000000~0~")))
            message((packet.text:gsub("^1K", "2K")))
            message((packet.text:gsub("~%d%d%d%d%d%d%d%d%d%d%d%d%d~", "~1000000000000~")))
            message(packet.text:sub(1, -2) .. "!")
            check(not post.knowledge, "reject private, expired, malformed, incompatible and partial masks")
            message(packet.text)
            message(emptyBook)
            check(sync.Known(post, 197, 2598) and sync.Known(post, 197, 253665)
                and not sync.Known(post, 197, 2881) and not sync.Known(post, 164, 2881),
                "only positive bits survive the wire and older revisions cannot replace them")
            local function CheckRecipeLoad()
                local now, validate, contains = GetServerTime, sync.Record, sync.Contains
                local instant, count = C_Item.GetItemInfoInstant, C_Item.GetItemCount
                local slots, get = C_Container.GetContainerNumSlots, C_Container.GetContainerItemID
                local clockReads, validations, bitReads, slotReads = 0, 0, 0, 0
                local ids = { 2598 }
                for id in pairs(ns.RecipeService.spells[197]) do
                    if id ~= 2598 and id ~= 253665 then ids[#ids + 1] = id end
                    if #ids == 40 then break end
                end
                local roster, sample = {}, { own = { {}, {} }, posts = {} }
                for i = 1, 1000 do
                    local name = "Mock" .. i
                    roster[name] = { name = name }
                    local entry = { {}, {}, recipes = { 197 } }
                    assert(sync.Receive(entry, packet.text))
                    sample.posts[name] = entry
                end
                service.InventoryChanged(true)
                C_Item.GetItemInfoInstant = function(id) return id, nil, nil, nil, nil, 9, 2 end
                C_Item.GetItemCount = function() return 1 end
                C_Container.GetContainerNumSlots = function(bag) return bag == 0 and #ids or 0 end
                C_Container.GetContainerItemID = function(_, slot) slotReads = slotReads + 1 return ids[slot] end
                GetServerTime = function() clockReads = clockReads + 1 return now() end
                sync.Record = function(...) validations = validations + 1 return validate(...) end
                sync.Contains = function(...) bitReads = bitReads + 1 return contains(...) end
                local cards = service.Model(sample, roster, 5)
                check(#cards == 1000 and cards[1][1][1].stock.total == 39 and slotReads == 40 and clockReads == 1
                    and validations == 1000 and bitReads == 40000, "large recipe board validates once per member and reads time once")
                cards = service.Model(sample, roster, 5, "tail")
                check(#cards == 1000 and slotReads == 40 and clockReads == 2 and bitReads == 40000,
                    "search reuses the filtered stock of each active mask")
                local new = emptyBook:gsub("^1K~197~%d+~", "1K~197~" .. (data.recipeRevision + 1) .. "~")
                assert(sync.Receive(sample.posts.Mock1, new))
                cards = service.Model(sample, roster, 5)
                check(cards[1][1][1].stock.total == 40 and bitReads == 40040 and slotReads == 40,
                    "replacing one mask invalidates only its stock calculation")
                service.InventoryChanged()
                service.Model(sample, roster, 5)
                check(slotReads == 80 and bitReads == 80040, "inventory changes invalidate all affected stock calculations")
                GetServerTime, sync.Record, sync.Contains = now, validate, contains
                C_Item.GetItemInfoInstant, C_Item.GetItemCount = instant, count
                C_Container.GetContainerNumSlots, C_Container.GetContainerItemID = slots, get
                service.InventoryChanged(true)
            end
            CheckRecipeLoad()
            local function CheckRecipeMatches()
                local clock, current = mock.state.serverTime, C_Item.GetItemInfoInstant
                local get, slots = C_Container.GetContainerItemID, C_Container.GetContainerNumSlots
                local owned, bank = mock.state.owned, mock.state.bank
                local scans, size = 0, 1
                C_Item.GetItemInfoInstant = function(id)
                    if id == 2598 or id == 253665 or id == 999001 then return id, nil, nil, nil, nil, 9, 2 end
                    return current(id)
                end
                C_Container.GetContainerNumSlots = function(bag)
                    scans = scans + 1
                    return bag == 0 and size or 0
                end
                C_Container.GetContainerItemID = function(bag, slot)
                    if mock.state.bagItem then return get(bag, slot) end
                    return slot == 1 and 2598 or 999001
                end
                service.InventoryChanged(true)
                mock.state.owned, mock.state.bank = { [2598] = 2, [999001] = 1 }, { [2598] = 3, [999001] = 2 }
                message("1R~197", "Borin Iron")
                check(bagLine(2598) == "Wanted by:\n• Borin Iron" and scans == 0,
                    "only the member who still needs this pattern appears, with no inventory scan")
                local sample = { own = { {}, { 2598 } }, posts = data.posts }
                local cards, _, _, _, counts = service.Model(sample, feature.Members(), 1, "patterns")
                local borin, mira = cards[1][1][1], cards[2][1][1]
                check(borin.stock.total == 5 and borin.offeredByMe and not mira.stock and not mira.offeredByMe
                    and counts[5] == 1 and service.HelpCount() == 1,
                    "shared category names retain separate member stock, arrows and help counts")
                local first = scans
                cards = service.Model(sample, feature.Members(), 5)
                check(#cards == 1 and cards[1].member.name == "Borin Iron" and scans == first,
                    "help filter excludes known patterns without rescanning")
                mock.state.serverTime = GetServerTime() + 86401
                check(service.HelpCount() == 2, "cached sidebar help count expires with the earliest positive record")
                mock.state.serverTime = clock
                size = 2
                mock.Fire("BAG_UPDATE_DELAYED")
                cards = service.Model(sample, feature.Members(), 5, "patterns")
                mira = cards[2][1][1]
                check(mira.stock.bags == 1 and mira.stock.bank == 2 and mira.stock.total == 3
                    and not mira.offeredByMe and cards[1][1][1].stock.total == 8,
                    "subtract only confirmed patterns and keep uncatalogued ones across bags and bank")
                mock.state.serverTime = GetServerTime() + 86401
                check(not sync.Known(post, 197, 2598) and bagLine(2598) == "Wanted by:\n• Mira Dawn\n• Borin Iron",
                    "expired records no longer suppress a cached tooltip")
                mock.state.serverTime = clock
                message("1D~2598~")
                check(bagLine(2598) == "Wanted by:\n• Borin Iron\n• Mira Dawn", "explicit requests retain known recipes once, after other candidates")
                cards = service.Model(sample, feature.Members(), 5)
                local found
                for _, item in ipairs(cards[2][1]) do
                    if item.id == 2598 then found = item.offeredByMe and item.stock.total == 5 end
                end
                check(found, "an explicit request retains its own stock and offer arrow")
                message("1D~~2598,999001")
                check(not bagLine(2598):find("Offered by:", 1, true)
                    and bagLine(999001):find("Offered by:\n• Mira Dawn", 1, true),
                    "category offers exclude learned patterns and keep unknown patterns")
                local previous = data.own
                data.own = { { 2598 }, {} }
                check(bagLine(2598):find("Wanted by:", 1, true) and bagLine(2598):find("Offered by:\n• Mira Dawn", 1, true)
                    and not bagLine(999001):find("Offered by:", 1, true),
                    "a new exact request overrides learned status without rebuilding the guild index")
                data.own = previous
                local mine = { own = { {}, {}, recipes = { 197 } }, posts = data.posts }
                cards = service.Model(mine, feature.Members(), 4)
                check(#cards == 1 and #cards[1][2] == 1 and cards[1][2][1].id == 999001
                    and cards[1][2][1].requestedByMe, "For me uses my spell book and retains unknown offers")
                mine.own[1][1] = 2598
                cards = service.Model(mine, feature.Members(), 4)
                check(#cards[1][2] == 2, "my explicit request overrides my own spell book")
                message("1R~", "Borin Iron")
                message("1D~3575~2592")
                mock.state.owned, mock.state.bank = owned, bank
                C_Item.GetItemInfoInstant = current
                C_Container.GetContainerItemID, C_Container.GetContainerNumSlots = get, slots
                service.InventoryChanged(true)
            end
            CheckRecipeMatches()
            message("1D~3575~4306")
            check(sync.Known(data.posts[key], 197, 2598), "independent exact item updates preserve the active book")
            message("1D~3575~2592")
            local initialReads = reads
            local tailor = mock.state.professions[1]
            local oldRank = tailor.rank
            for i = 1, 20 do
                tailor.rank = oldRank + i
                mock.Fire("SKILL_LINES_CHANGED")
                mock.Advance(2.2)
            end
            tailor.rank = oldRank
            mock.Fire("SKILL_LINES_CHANGED")
            mock.Advance(5.1)
            local updates = #mock.sent - start - 1
            check(updates > 0 and updates <= 9 and reads == initialReads and mock.sent[#mock.sent].text == "1P~164:96,197:112",
                "twenty rank increases coalesce without rescanning the spell book")
            for i = start + 2, #mock.sent do
                check(mock.sent[i].text:match("^1P~164:96,197:%d+$"), "rank changes never retransmit the recipe mask")
            end
            start = start + updates
            learned = false
            mock.state.lockdown = true
            mock.Fire("SPELLS_CHANGED")
            mock.Advance(2.2)
            check(#mock.sent == start + 1, "chat lockdown delays a changed mask")
            mock.state.lockdown = nil
            mock.Advance(5.2)
            message(mock.sent[#mock.sent].text)
            check(#mock.sent == start + 2 and not sync.Known(data.posts[key], 197, 2598),
                "a fresh empty mask removes stale knowledge")
            message("1R~")
            message(packet.text)
            check(not data.posts[key].knowledge, "withdrawn categories discard their stored masks")
            message("1R~197")
            message(packet.text)
            check(not sync.Known(data.posts[key], 197, 2598), "relisting rejects the previous positive after an empty revision")
            learned, reads = true, 0
            mock.Fire("NEW_RECIPE_LEARNED", 2389)
            mock.Fire("NEW_RECIPE_LEARNED", 2389)
            mock.Advance(2.2)
            local newer = mock.sent[#mock.sent].text
            loginPacket = newer
            message(newer)
            check(reads == 1 and sync.Known(data.posts[key], 197, 2598) and not sync.Known(data.posts[key], 197, 253665),
                "a specific learned spell reads once and sets only its own bit")
            local incompatible = newer:gsub("^1K~197~%d+~%d+~", "1K~197~" .. (data.recipeRevision + 1) .. "~1~")
            message(incompatible)
            message(newer)
            check(not sync.Known(data.posts[key], 197, 2598),
                "a newer incompatible catalog retires older positives even after replay")
            tailor.rank = 0
            mock.Fire("SKILL_LINES_CHANGED")
            mock.Advance(2.2)
            message(mock.sent[#mock.sent].text)
            check(reads == 1 and not sync.Known(data.posts[key], 197, 2598), "losing a profession publishes no positives")
            tailor.rank = oldRank
            mock.Fire("SKILL_LINES_CHANGED")
            mock.Advance(2.2)
            message(mock.sent[#mock.sent].text)
            check(reads == 301 and sync.Known(data.posts[key], 197, 2598), "learning a profession refreshes its requested book")
            message("1R~")
            C_SpellBook = book
            mock.Fire("SPELLS_CHANGED")
            click(button("Edit"))
            click(button("Tailoring patterns"))
            click(button("Cancel"))
            check(data.own.recipes[1] == 197, "discarding recipe edits leaves the saved list intact")
            mock.Advance(3)
            local beforeReplies = #mock.sent
            for i = 1, 4 do
                message("1H~3575~2592")
                mock.Advance(2)
            end
            mock.Advance(2)
            check(#mock.sent == beforeReplies + 8 and mock.sent[#mock.sent].text:match("^1K~197~"),
                "staggered arrivals get one initial and one trailing reply including knowledge")
            message("1H~3575~2592")
            feature.Save(original, data)
            mock.Advance(2)
            check(mock.sent[#mock.sent - 1].text == "1R~", "an edit bypasses a delayed reply")
            local afterEdit = #mock.sent
            mock.Advance(7)
            check(#mock.sent == afterEdit, "the delayed reply cannot resend a superseded post")
            check(mock.sent[#mock.sent - 1].text == "1R~" and mock.sent[#mock.sent].text == "1P~164:96,197:112",
                "removing the last category withdraws it and keeps ranks for the active post")
        end
        TestRecipePosts()
        local borin = "Wanted by:\n• Borin Iron"
        local woolOffers = "Offered by:\n• Mira Dawn\n• Borin Iron"
        check(bagLine(4306) == borin and bagLine(2592) == woolOffers,
            "show only guild offers for my own wool request, online first")
        do
            local indices, original = Enum.BagIndex, C_Container.GetContainerItemInfo
            Enum.BagIndex = { ReagentBag = 5, CharacterBankTab_1 = 6, CharacterBankTab_9 = 14, AccountBankTab_1 = 15 }
            local reads, bound = 0, false
            C_Container.GetContainerItemInfo = function(bag, slot)
                reads = reads + 1
                return { itemID = mock.state.bagItem, isBound = bound }
            end
            for _, bag in ipairs({ 0, 1, 5, 6, 14 }) do
                check(bagLine(2592, bag) == woolOffers and bagLine(4306, bag) == borin,
                    "shared request and offer lists for bag or character bank tab " .. bag)
            end
            check(bagLine(2592, -2) == "" and bagLine(2592, 15) == "" and bagLine(2592, 23) == ""
                and bagLine(2592, 6.5) == "" and reads == 10, "only read the hovered slot of an allowed container")
            bound = true
            check(bagLine(2592, 6) == "" and bagLine(4306, 14) == "", "bound bank copies suppress both sections")
            bound = mock.SECRET
            check(bagLine(2592, 6) == "", "restricted bank binding suppresses offers")
            bound = false
            ns.AliasService.Set("Borin Iron", "Max")
            mock.state.ignored = { ["Mira Dawn"] = true }
            check(bagLine(2592, 6) == "Offered by:\n• Borin Iron (Max)", "bank offers respect aliases and ignores")
            ns.AliasService.Set("Borin Iron", nil)
            mock.state.ignored = nil
            message("1D~2592~4306", "Borin Iron")
            check(bagLine(2592, 6) == "Offered by:\n• Mira Dawn" and bagLine(2592) == bagLine(2592, 6),
                "saved requests hide competing requests in bags and personal bank")
            ns:SetOption("exchange", "tooltips", false)
            local before = reads
            check(bagLine(2592) == "" and bagLine(2592, 6) == "" and reads == before,
                "disabled tooltips skip all bag and bank reads")
            ns:SetOption("exchange", "tooltips", true)
            check(bagLine(2592) == "Offered by:\n• Mira Dawn", "tooltips resume once without a reload")
            message("1D~~")
            check(bagLine(2592) == "", "no heading when nobody offers the requested item")
            message("1D~3575~2592")
            ns:SetOption("exchange", "offersOnly", false)
            local both, ink = bagLine(2592, 6)
            check(both == borin .. "\nOffered by:\n• Mira Dawn" and bagLine(4306, 6) == "",
                "combine both sections and hide offers I did not request")
            check(ink["Wanted by:"][1] == ns.UI.Color("success") and ink["Offered by:"][1] == ns.UI.Color("accent"),
                "the bank uses the board heading colours")
            ns:SetOption("exchange", "offersOnly", true)
            message("1D~4306~2592", "Borin Iron")
            Enum.BagIndex, C_Container.GetContainerItemInfo = indices, original
        end
        ns.AliasService.Set("Borin Iron", "Max")
        check(bagLine(4306) == borin .. " (Max)", "bag tooltips append the current alias without a roster update")
        ns.AliasService.Set("Borin Iron", nil)
        message("1D~3575,4306~2592")
        local mira = "Wanted by:\n• Mira Dawn"
        local listing, colors = bagLine(4306)
        check(listing == mira .. "\n• Borin Iron", "bag tooltip puts online requesters first")
        local online, offline = colors["• Mira Dawn"], colors["• Borin Iron"]
        check(online[2] > online[1] and online[2] > online[3]
            and offline[1] == offline[2] and offline[2] == offline[3] and offline[1] < 1,
            "bag tooltip shows online names in green and offline names in grey")
        mock.state.guild[3], mock.state.guild[4] = { name = "Zara Sun" }, { name = "Ari Moon" }
        mock.Fire("GUILD_ROSTER_UPDATE")
        message("1D~4306~", "Zara Sun")
        check(bagLine(4306) == mira .. "\n• Borin Iron\n• Zara Sun", "three names need no overflow hint")
        message("1D~4306~2592", "Ari Moon")
        message("1D~4306~2592", "Zara Sun")
        check(bagLine(2592) == "Offered by:\n• Mira Dawn\n• Ari Moon\n• Borin Iron\nSee the Exchange for the full list.",
            "cap offers at three with one overflow hint")
        do
            local names = { "Ava Stone", "Bea Stone", "Cai Stone", "Dan Stone" }
            for i, name in ipairs(names) do mock.state.guild[4 + i] = { name = name } end
            mock.Fire("GUILD_ROSTER_UPDATE")
            for _, name in ipairs(names) do message("1D~2592~", name) end
            ns:SetOption("exchange", "offersOnly", false)
            check(bagLine(2592) == "Wanted by:\n• Ava Stone\n• Bea Stone\n• Cai Stone\nOffered by:\n• Mira Dawn\n• Ari Moon\n• Borin Iron\nSee the Exchange for the full list.",
                "each section stops at three and shares one hint below both lists")
            ns:SetOption("exchange", "offersOnly", true)
            for i, name in ipairs(names) do
                message("1D~~", name)
                mock.state.guild[4 + i] = nil
            end
            mock.Fire("GUILD_ROSTER_UPDATE")
        end
        message("1D~4306~", "Ari Moon")
        message("1D~4306~", "Zara Sun")
        check(bagLine(4306) == mira .. "\n• Ari Moon\n• Borin Iron\nSee the Exchange for the full list.",
            "a fourth requester adds a hint below the first three names")
        mock.state.guild[3].online = true
        mock.Fire("GUILD_ROSTER_UPDATE")
        check(bagLine(4306) == mira .. "\n• Zara Sun\n• Ari Moon\nSee the Exchange for the full list.",
            "a newly online requester moves into the top three without reposting")
        ;(function()
            local slots, info = C_Container.GetContainerNumSlots, C_Container.GetContainerItemInfo
            local reads, left, right = 0, 30, 430
            MailFrame = CreateFrame("Frame", nil, UIParent)
            MailFrame.GetLeft = function() return left end
            MailFrame.GetRight = function() return right end
            OpenMailFrame = CreateFrame("Frame", nil, UIParent)
            OpenMailFrame:Hide()
            local stacks = {
                { itemID = 4306, isLocked = false, isBound = false, stackCount = 3 },
                { itemID = 4306, isLocked = true, isBound = false, stackCount = 8 },
                { itemID = 4306, isLocked = false, isBound = true, stackCount = 9 },
                { itemID = 4306, isLocked = false, isBound = false, stackCount = mock.SECRET },
                { itemID = 2592, isLocked = false, isBound = false, stackCount = 6 },
                mock.SECRET,
            }
            C_Container.GetContainerNumSlots = function(bag)
                if bag == 0 then return #stacks end
                return (bag == service.LastBag() or bag == 12) and 1 or 0
            end
            C_Container.GetContainerItemInfo = function(bag, slot)
                reads = reads + 1
                return stacks[slot]
            end
            check(not feature.events.MAIL_SHOW, "mail assistant is opt-in")
            ns:SetOption("exchange", "mail", true)
            mock.Fire("MAIL_SHOW")
            for i = 1, 25 do mock.Fire("MAIL_SEND_INFO_UPDATE") end
            mock.Advance(0.1)
            local panel
            for _, frame in ipairs(mock.frames) do
                if frame.mockPoint and frame.mockPoint[2] == MailFrame then panel = frame end
            end
            check(panel and panel:IsVisible() and panel.mockPoint[1] == "TOPLEFT" and reads == #stacks + 1,
                "mail coalesces updates into one carried bag scan")
            check(#panel.rows == 8 and panel.rows[1].name == "Mira Dawn" and panel.rows[2].count == 6
                and panel.rows[8].id == 4306, "all four requesters see eligible stock without bank or offers")
            panel.scroll:SetContentHeight(panel.scroll:GetHeight() + 0.001)
            check(not panel.scroll.track:IsShown(), "rounding does not add a scrollbar to a short mail list")
            panel.scroll:SetContentHeight(panel.scroll:GetHeight())
            dofile("tests/mail.lua")(ns, mock, check, panel, stacks, message)
            local bound, calls = C_Item.IsItemBindToAccountUntilEquip, 0
            C_Item.IsItemBindToAccountUntilEquip = function(id)
                calls = calls + 1
                return id == 4306
            end
            mock.Fire("BAG_UPDATE_DELAYED")
            mock.Advance(0.1)
            check(not panel:IsShown() and calls == 1, "check account restrictions once per matched item")
            C_Item.IsItemBindToAccountUntilEquip = bound
            mock.Fire("BAG_UPDATE_DELAYED")
            mock.Advance(0.1)
            check(panel:IsShown(), "new stock restores matches during the same visit")
            OpenMailFrame:Show()
            check(not panel:IsShown(), "reading a letter hides the assistant")
            left, right = 1500, 1900
            OpenMailFrame:Hide()
            mock.Advance(0.1)
            check(panel:IsVisible() and panel.mockPoint[1] == "TOPRIGHT", "assistant reopens on the free side")
            left = 20
            MailFrame.scripts.OnDragStop(MailFrame)
            mock.Advance(0.1)
            check(not panel:IsShown(), "avoid covering a mailbox with no space on either side")
            left = 1500
            MailFrame.scripts.OnDragStop(MailFrame)
            mock.Advance(0.1)
            check(panel:IsShown(), "dragging the mailbox back into space restores the panel")
            click(panel.close)
            local before = reads
            mock.Fire("MAIL_SEND_INFO_UPDATE")
            mock.Advance(0.1)
            check(not panel:IsShown() and reads == before, "dismissal lasts for the visit")
            mock.Fire("MAIL_CLOSED")
            mock.Fire("MAIL_SHOW")
            mock.Fire("MAIL_CLOSED")
            mock.Advance(0.1)
            check(not panel:IsShown() and reads == before, "quick close cancels pending scans")
            feature.Demo()
            -- The open board refreshes independently of the mailbox.
            mock.Advance(0.1)
            before = reads
            mock.Fire("MAIL_SHOW")
            mock.Advance(0.1)
            check(panel:IsVisible() and panel.title:GetText() == ns.L.ui_mail_demo and reads == before
                and #panel.rows == 23 and panel.scroll.track:IsShown(), "demo mail uses sample stock only")
            for _, row in ipairs(mock.frames) do
                if row.parent == panel.scroll.content and row.index and row:IsVisible() then
                    check(not row.member and not row.item.action, "demo rows cannot address or attach")
                end
            end
            panel.scroll:ScrollTo(300)
            feature.ClearDemo()
            stacks = {}
            mock.Advance(0.1)
            check(not panel:IsShown(), "empty bags hide the panel after demo exit")
            mock.Fire("MAIL_SEND_INFO_UPDATE")
            ns:SetOption("exchange", "mail", false)
            before = reads
            mock.Advance(0.1)
            check(not panel:IsShown() and reads == before and not feature.events.MAIL_SHOW,
                "turning mail off releases events and cancels pending work")
            MailFrame, OpenMailFrame = nil, nil
            C_Container.GetContainerNumSlots, C_Container.GetContainerItemInfo = slots, info
        end)()
        mock.state.guild[3], mock.state.guild[4] = nil, nil
        mock.Fire("GUILD_ROSTER_UPDATE")
        message("1D~3575~2592")
        check(bagLine(4306) == borin and bagLine(mock.SECRET) == ""
            and bagLine(4306, mock.SECRET) == "" and bagLine(4306, 0, "GetHyperlink") == "",
            "edits drop old requests and restricted or unrelated tooltips stay unchanged")
        mock.Advance(0.1)
        local function model(filter, search) return service.Model(data, feature.Members(), filter, search) end
        local cards, resolve, _, _, counts = model(1)
        for filter = 1, 5 do
            check(counts[filter] == #model(filter), "exchange count agrees with visible cards for filter " .. filter)
        end
        check(#cards == 2 and cards[1][2][1] == resolve(2592) and cards[2][2][1] == resolve(2592)
            and cards[1].sort < cards[2].sort,
            "alphabetical board cards share resolved items across online and offline posts")
        check(#model(4) == 2 and #model(5) == 1 and #model(2, "SILK") == 1 and #model(3, "silk") == 0,
            "matches use the opposite side and localized, case-insensitive search")
        check(button("Whisper").icon and button("Whisper").tip == ns.L.ui_near_whisper_to:format("Mira Dawn"),
            "board contact uses a labelled chat button for the online character")
        local function badge(id)
            for _, frame in ipairs(mock.frames) do
                if frame.parent == view and frame.id == id and frame.bag and frame.bag:IsVisible() then
                    return frame.bag
                end
            end
        end
        local sentBefore = #mock.sent
        local carried = mock.state.owned
        mock.state.owned = { [3575] = 2, [2592] = 8 }
        mock.state.bank = { [4306] = 3 }
        mock.Fire("BAG_UPDATE_DELAYED")
        mock.Advance(0.1)
        check(badge(3575) and badge(3575).count:GetText() == "2x" and badge(3575).tip == "Bags  2x\nBank  0x" and not badge(2592),
            "only a request gets the bag icon, even when an offered item is in the bags")
        check(badge(4306) and badge(4306).count:GetText() == "3x" and badge(4306).tip == "Bags  0x\nBank  3x",
            "offline requests include bank stock and show zero in bags")
        ;(function()
            local layouts, reads = 0, 0
            local layout, count = view.Layout, C_Item.GetItemCount
            view.Layout = function(...)
                layouts = layouts + 1
                return layout(...)
            end
            C_Item.GetItemCount = function(id, bank, ...)
                if id == 4306 and bank then reads = reads + 1 end
                return count(id, bank, ...)
            end
            for i = 1, 25 do mock.Fire("BAG_UPDATE_DELAYED") end
            mock.Advance(0.1)
            check(layouts == 1 and reads == 1, ("25 bag updates: %d layouts, %d bank reads for Silk Cloth"):format(layouts, reads))
            C_Item.GetItemCount = count
            layouts = 0
            ns:Fire("CHRONICLE_CHANGED")
            ns:Fire("FELLOWS_CHANGED")
            mock.Advance(0.1)
            check(layouts == 0, ("unrelated updates cause %d extra board layouts"):format(layouts))
            view.Layout = layout
            local guild = mock.state.guild
            for i = 3, 1000 do guild[i] = { name = "Player" .. i, online = true } end
            mock.Fire("GUILD_ROSTER_UPDATE")
            local members = feature.Members()
            guild[500].online = false
            mock.Fire("GUILD_ROSTER_UPDATE")
            local current, reused = feature.Members(), 0
            for key, person in pairs(members) do
                if current[key] == person then reused = reused + 1 end
            end
            check(reused == 999 and not current[ns.SocialService.Key("Player500")].online,
                "a single presence change reuses 999 of 1,000 roster entries")
            for i = 1000, 3, -1 do guild[i] = nil end
            mock.Fire("GUILD_ROSTER_UPDATE")
            mock.Fire("GUILD_ROSTER_UPDATE")
            check(not feature.Members()[ns.SocialService.Key("Player500")], "a smaller roster drops stale members")
            local model = ns.ExchangeService.Model
            local large, people = { own = { {}, {} }, posts = {} }, {}
            for i = 1, 1000 do
                large.posts[i] = { { 4306, 3575 }, { 2592 } }
                people[i] = { name = "Member " .. i, online = i % 2 == 0 }
            end
            reads = 0
            C_Item.GetItemCount = function(...)
                reads = reads + 1
                return count(...)
            end
            local cards, _, _, _, totals = model(large, people, 5, "")
            C_Item.GetItemCount = count
            check(#cards == 1000 and totals[5] == 1000 and reads == 4,
                "1,000 guild posts share two stock lookups across all cards and counts")
        end)()
        local shortcut = navButton("Exchange").shortcut
        check(ns.UI.Feed.widget.exchange.count:GetText() == "2", "widget shows the same bank matches as Exchange")
        check(shortcut:IsShown() and shortcut.count:GetText() == "2", "exchange badge counts guildmates including bank matches")
        click(navButton("Readiness"))
        check(window.area.artCell == 2, "Readiness shows the crossed standards")
        mock.state.bank[4306] = nil
        mock.Fire("BAG_UPDATE_DELAYED")
        mock.Advance(0.1)
        check(shortcut.count:GetText() == "1" and shortcut.tip == "You can help 1 guild member.",
            "the exchange badge updates on other pages and counts overlapping matches once")
        mock.state.bank[4306] = 3
        mock.Fire("BANKFRAME_OPENED")
        mock.Advance(0.1)
        click(shortcut)
        check(navButton("Exchange").selected and button("I can help").on, "the badge opens the help filter")
        local helpers = model(5)
        check(#helpers == 2 and #helpers[1][1] == 1 and #helpers[2][1] == 1 and badge(4306) and #model(5, "wool") == 0,
            "help includes bank-only items, keeps overlapping offers once and excludes guildmates' offers")
        mock.state.bank[4306], mock.state.owned[4306] = nil, 1
        mock.Fire("BAG_UPDATE_DELAYED")
        mock.Advance(0.1)
        check(#model(5, "silk") == 1 and badge(4306).count:GetText() == "1x" and badge(4306).tip == "Bags  1x\nBank  0x",
            "an unlisted item in the bags matches help and the item search")
        mock.state.bank[4306], mock.state.owned[4306] = 3, nil
        mock.Fire("PLAYERBANKSLOTS_CHANGED", 2)
        mock.Advance(0.1)
        local bag = badge(4306)
        bag.scripts.OnEnter(bag)
        check(ns.UI.tip.text:GetText() == "Bags  0x\nBank  3x", "hovering the backpack shows both counts")
        check(bag.parent.iconEdge:IsVisible() and bag.parent.icon:GetWidth() == ns.UI.iconSize.boardItem,
            "a resolved request has a trimmed item icon")
        local previousWidth = bag:GetWidth()
        mock.state.owned[4306] = 123
        mock.Fire("BAG_UPDATE_DELAYED")
        mock.Advance(0.1)
        check(bag.count:GetText() == "126x" and bag:GetWidth() > previousWidth
            and ns.UI.tip.text:GetText() == "Bags  123x\nBank  3x", "width and open tooltip update with the total")
        bag.scripts.OnLeave(bag)
        do
            local card = bag.actionCard
            check(card.header:GetHeight() + ns.UI.Pixel(card) >= ns.UI.iconSize.boardCrest + 2 * ns.UI.space.action
                and bag:GetHeight() == ns.UI.controlHeight and bag.parent:GetHeight() >= bag:GetHeight(),
                "exchange headers and inventory targets use board and control metrics")
            card.scripts.OnEnter(card)
            mock.Advance(0.16)
            check(card.actionWash.level == 1 and card.actionWash.token == "cardHover",
                "the exchange card has a theme-aware hover wash")
            card.scripts.OnLeave(card)
            local iconPaint, countPaint = bag.icon.SetVertexColor, bag.count.SetTextColor
            local iconColor, countColor
            bag.icon.SetVertexColor = function(_, ...) iconColor = { ... } end
            bag.count.SetTextColor = function(_, ...) countColor = { ... } end
            local function StockColor(token)
                local r, g, b = ns.UI.Color(token)
                return iconColor and countColor and iconColor[1] == r and iconColor[2] == g and iconColor[3] == b
                    and countColor[1] == r and countColor[2] == g and countColor[3] == b
            end
            bag.scripts.OnEnter(bag)
            check(StockColor("accent"), "hover accents both the backpack and the total")
            mock.Advance(0.16)
            check(card.actionWash.level == 1 and ns.UI.tip.owner == bag,
                "moving directly to stock preserves the card highlight and tooltip")
            bag.scripts.OnLeave(bag)
            check(StockColor("textMuted"), "leaving stock restores neutral ink")
            bag.icon.SetVertexColor, bag.count.SetTextColor = iconPaint, countPaint
            mock.Advance(0.16)
            check(card.actionWash.level == 0, "leaving the card clears its wash")
        end
        view.search.edit:SetText("SiLk")
        mock.Advance(0.1)
        do
            local stock = badge(4306)
            check(view.legend:IsVisible() and view.legend.parent == window and view.legend.entries[4]:IsVisible()
                and view.legend.entries[4].marker and not stock.parent.searchIcon, "search uses only a line on the item and legend")
            check(stock and stock.parent.match and stock.parent.match:IsVisible() and not badge(3575)
                and stock.count:GetText() == "126x" and button("I can help").on,
                "a case-insensitive board search highlights the matching request and keeps its stock")
            local match, original = stock.parent.match, ns:GetOption("general", "accent")
            local paint = match.SetColorTexture
            local tint
            match.SetColorTexture = function(_, ...) tint = { ... } end
            -- Start on the last scheme so the first iteration is a real change too.
            ns:SetOption("general", "accent", ns.UI.accents[#ns.UI.accents])
            for _, accent in ipairs(ns.UI.accents) do
                tint = nil
                ns:SetOption("general", "accent", accent)
                local expected = ns.UI.colors.textMuted
                check(match:IsVisible() and tint and tint[1] == expected[1] and tint[2] == expected[2]
                    and tint[3] == expected[3] and tint[4] == expected[4],
                    accent .. " keeps a neutral search hit across accent changes")
            end
            match.SetColorTexture = paint
            ns:SetOption("general", "accent", original)
            view.search.edit:SetText("")
            mock.Advance(0.1)
            check(not stock.parent.searchIcon and not view.legend.entries[4]:IsShown()
                and not stock.parent.match:IsShown() and badge(3575) and badge(4306),
                "clearing search removes the pooled highlight and restores the filtered board")
        end
        mock.state.bank[3575] = 1
        mock.Fire("PLAYERBANKSLOTS_CHANGED", 1)
        mock.Advance(0.1)
        check(badge(3575) and badge(3575).count:GetText() == "3x" and badge(3575).tip == "Bags  2x\nBank  1x" and badge(4306),
            "the board updates when an item is held in both places")
        do
            local short = badge(3575)
            local initial = short:GetWidth()
            check(initial == badge(4306):GetWidth() and view.legend:GetHeight() == 38
                and window.scroll.mockPoint[5] == 38 + 4 + ns.UI.space.action,
                "the fixed legend clears the scroll area and stock aligns across cards")
            mock.state.owned[4306] = 1234
            mock.Fire("BAG_UPDATE_DELAYED")
            mock.Advance(0.1)
            check(short:GetWidth() == badge(4306):GetWidth() and short:GetWidth() > initial
                and short.count:GetText() == "3x" and badge(4306).count:GetText() == "1237x",
                "a four-digit stock total widens every visible backpack column")
            mock.state.owned[4306] = 14
            mock.Fire("BAG_UPDATE_DELAYED")
            mock.Advance(0.1)
            check(short:GetWidth() == badge(4306):GetWidth() and short:GetWidth() < initial
                and badge(4306).count:GetText() == "17x", "3x and 17x keep aligned backpacks as totals shrink")
            mock.state.owned[4306] = 123
        end
        mock.state.owned, mock.state.bank = { [3575] = mock.SECRET }, nil
        mock.state.accountBank = { [4306] = 1 }
        mock.Fire("BANKFRAME_OPENED")
        mock.Advance(0.1)
        check(not badge(3575) and not badge(4306), "secret and account-only counts leave no stale badge")
        check(button("I can help").on and #model(5) == 1 and #model(5, "iron") == 1 and #model(5, "silk") == 0,
            "help keeps explicit offers when counts are secret and removes unavailable inventory matches")
        mock.state.owned, mock.state.accountBank = carried, nil
        mock.state.reagentBank = { [4306] = 1 }
        mock.Fire("BAG_UPDATE_DELAYED")
        mock.Advance(0.1)
        check(badge(4306) and badge(4306).tip == "Bags  0x\nBank  1x" and #model(5) == 2
            and #mock.sent == sentBefore and table.concat(data.own[2], ",") == "3575",
            "the personal reagent bank counts without publishing or changing offers")
        mock.state.reagentBank = nil
        check(not button("Whisper").iconOnly and not button("Whisper").disabled,
            "board contact keeps the labelled whisper action")
        click(navButton("Readiness"))
        click(navButton("Exchange"))
        click(button("I can help"))
        view.search.edit:SetText("wool")
        mock.Advance(0.1)
        check(button("I can help").on and view.empty:GetText() == ns.L.ui_exchange_filtered:format("wool")
            and view.status.button.label:GetText() == ns.L.ui_state_reset and view.reset:IsVisible(),
            "a filter hiding search results offers to lift only that filter")
        click(view.status.button)
        check(view.search.edit:GetText() == "wool" and button("All").on and not view.reset:IsShown()
            and button("All").count == 2 and button("I can help").count == 0, "reset preserves the query and counts")
        click(button("I can help"))
        view.search.edit:SetText("unlisted")
        mock.Advance(0.1)
        check(view.empty:GetText() == ns.L.ui_exchange_no_results:format("unlisted")
            and view.status.button.label:GetText() == ns.L.ui_state_clear, "a missing item offers to clear only the query")
        click(view.status.button)
        check(view.search.edit:GetText() == "" and button("I can help").on, "clear search preserves the board filter")
        view.search.edit:SetText("wool")
        mock.Advance(0.1)
        click(shortcut)
        check(view.search.edit:GetText() == "" and button("I can help").on,
            "the shortcut clears an active search and restores the help filter")
        click(button("All"))
        message("1D~~")
        mock.Advance(0.1)
        check(not shortcut:IsShown(), "withdrawing the last matching request hides the exchange badge")
        check(#model(1) == 1, "withdrawing a post removes its board card")
        check(bagLine(4306) == borin, "Silk Cloth shows the live request before demo mode")
        before = #mock.sent
        SlashCmdList.FAMULUS("exchange demo")
        mock.Advance(0.1)
        local sample, people = feature.View()
        do
            local plans = bagLine(2881)
            check(plans:find("|T" .. ns.UI.media.star, 1, true)
                and plans:find(people[6].name .. " · Blacksmithing 55", 1, true)
                and plans:find("• " .. people[1].name .. " · Blacksmithing 145", 1, true),
                "the offline apprentice wins the entry-level demo plan")
            check(not bagLine(3873):find("|T", 1, true) and bagLine(3873):find(people[1].name, 1, true),
                "the advanced plan keeps the requesters but has no recommendation")
            local stock = sample.stock[-165]
            check(stock.bags == 2 and stock.bank == 1 and stock.total == 3 and stock.items[4301].bags == 0,
                "the short demo builds category totals from the same sample stock as mail")
        end
        ;(function()
            local sent = #mock.sent
            ns:ShowNews()
            local page = welcomePage(true)
            local mailEnabled = feature:Get("mail")
            mock.Click(page.rows[2])
            click(page.open)
            check(detail.current.id == "exchange.mail" and feature:Get("mail") == mailEnabled and #mock.sent == sent,
                "mail news opens the assistant setting without toggling it or publishing")
            ns:ShowNews()
            mock.Click(page.rows[4])
            check(page.open.label:GetText() == ns.L.ui_news_open_exchange and not page.hint:IsShown(),
                "enabled exchange offers a direct route to the board")
            click(page.open)
            check(view:IsVisible() and feature.View() == sample, "opening the board keeps its data")
            click(button("For me"))
            view.search.edit:SetText("wool")
            mock.Advance(0.1)
            for _, action in ipairs({ "Cancel", "Save" }) do
                window.scroll:ScrollTo(32)
                local model, calls = service.Model, 0
                service.Model = function(...)
                    calls = calls + 1
                    return model(...)
                end
                click(button("Edit"))
                ns:Fire("EXCHANGE_CHANGED", "view")
                mock.Advance(0.1)
                service.Model = model
                check(calls == 0 and not view.hasCards and not view.legend:IsVisible()
                    and not view.search:IsVisible() and not view.reset:IsVisible()
                    and not view.status:IsVisible() and window.scroll:GetVerticalScroll() == 0,
                    "the editor starts at the top and skips the guild board on refresh")
                local wool = previewItem(2592)
                check(wool and previewItem(3575) and not wool.actionCard.divider:IsShown()
                    and not (wool.match and wool.match:IsShown()) and not (wool.bag and wool.bag:IsShown())
                    and not (wool.searchIcon and wool.searchIcon:IsShown()),
                    "the demo preview ignores the board filter, stock, matches and search markers")
                click(button(action))
                check(view.search:IsVisible() and view.search.edit:GetText() == "wool" and button("For me").on
                    and view.legend:IsVisible() and window.scroll:GetVerticalScroll() == 32,
                    action .. " restores the previous board, search, filter and scroll position")
            end
            view.search.edit:SetText("")
            click(view.reset)
            click(button("Edit"))
            view.inputs[1].edit:SetText("unfinished")
            ns:ShowNews()
            click(page.done)
            check(view:IsEditing() and view.inputs[1].edit:GetText() == "unfinished",
                "dismissing release notes preserves an unsaved exchange draft")
            click(navButton(ns.L.cat_about))
            for _, row in ipairs(visibleRows()) do
                if row.item.id == "welcome" then click(row.action) break end
            end
            local setup = welcomePage()
            click(setup.setup)
            click(setup.progress[4])
            click(setup.change)
            click(setup.on)
            click(setup.on)
            click(setup.open)
            click(navButton("Exchange"))
            check(view:IsEditing() and view.inputs[1].edit:GetText() == "unfinished" and #mock.sent == sent,
                "reviewing setup from About preserves unpublished exchange drafts")
            click(button("Cancel"))
            ns:ShowNews()
            mock.Click(page.rows[3])
            check(page.open.label:GetText() == ns.L.ui_news_open_help, "the stock story offers the help filter")
            click(page.open)
            check(view:IsVisible() and button(ns.L.ui_exchange_help).on and #mock.sent == sent,
                "the stock story opens matching requests without publishing")
            click(view.reset)
        end)()
        local sampleSilk = "Offered by:\n• " .. people[3].name
        check(bagLine(4306) == sampleSilk, "sample silk shows just the offer without a request overflow hint")
        ns:SetOption("exchange", "offersOnly", false)
        local allSilk = "Wanted by:\n• " .. people[2].name .. "\n• " .. people[1].name
            .. "\n• " .. people[6].name .. "\nOffered by:\n• " .. people[3].name .. "\nSee the Exchange for the full list."
        ns.AliasService.Set(people[1].name, "Lisa")
        check(bagLine(4306) == allSilk, "sample characters never inherit real aliases")
        ns.AliasService.Set(people[1].name, nil)
        check(bagLine(4306) == allSilk and people[2].online and people[1].online
            and not people[6].online and not people[4].online,
            "Silk Cloth demonstrates two online names, one offline name and the overflow hint")
        ns:SetOption("exchange", "offersOnly", true)
        local function highlighted(id, token)
            local count = 0
            for _, row in ipairs(mock.frames) do
                if row.parent == view and row.id == id and row.match and row.match:IsVisible()
                    and (not token or row.matchToken == token) then
                    check(row.match:GetWidth() == 2 and row.match:GetHeight() == 18 and row.icon:GetWidth() == 18
                        and not row.label:GetText():find("|c", 1, true), "compact board icons and neutral names beside narrow markers")
                    check(not row.incoming and not row.outgoing and not row.searchIcon
                        and row.icon.mockPoint[2] == 0 and not row.star,
                        "every row aligns left without extra icons")
                    count = count + 1
                end
            end
            return count
        end
        mock.Advance(0.1)
        check(highlighted(2592, "accent") == 3, "Borin, Lysa and Ena offer requested Wool Cloth, Mira only requests it")
        check(highlighted(3575, "success") == 1 and highlighted(2450, "success") == 2,
            "only requests for the player's offered items receive the green highlight")
        check(highlighted(4306, "success") == 0 and highlighted(4306, "accent") == 1,
            "a request and an offer of the same item keep separate highlights")
        local function SectionRules()
            local count = 0
            for _, panel in ipairs(mock.frames) do
                if panel.parent == view and panel.sectionRule and panel.sectionRule:IsVisible() then
                    check(panel.sectionRule:GetHeight() == ns.UI.Pixel(panel), "exchange section rules use one physical pixel")
                    count = count + 1
                end
            end
            return count
        end
        check(SectionRules() == 4, "only mixed demo cards separate wanted from offered items")
        view.search.edit:SetText("Iron Bar")
        mock.Advance(0.1)
        check(SectionRules() == 0, "search recycles cards without leaving section lines behind")
        check(highlighted(3575, "success") == 1 and highlighted(3575, "textMuted") == 1,
            "search preserves the offer match and separates the neutral result")
        view.search.edit:SetText("")
        mock.Advance(0.1)
        check(highlighted(3575) == 1, "clearing search retains only the matching request")
        local function checkRecipeHeading(context)
            for _, row in ipairs(mock.frames) do
                if row.parent == view and row.skill and row.recommendation and row:IsVisible() then
                    row.scripts.OnEnter(row)
                    mock.Advance(0.2)
                    local heading = ns.UI.RecommendationStar() .. ns.UI.Colored("accent", ns.L.ui_exchange_recommended_for)
                    check(ns.UI.tip.owner == row and ns.UI.tip.note:GetText():find(heading, 1, true) and not row.star,
                        context .. " shows the current recommendation heading only on hover")
                    row.scripts.OnLeave(row)
                    return
                end
            end
            check(false, context .. " has a visible recommended recipe category")
        end
        local board = service.Model(sample, people, 1)
        check(sample.demo and #board == 6 and people[1].demo and not people[4].online
            and button("Whisper").disabled, "the demo shows six sample cards with disabled whispers and grouped items")
        check(#service.Model(sample, people, 4) == 3 and #service.Model(sample, people, 5) == 5,
            "both exchange match filters have sample results")
        do
            local language = ns:GetOption("general", "language")
            local font = ns:GetOption("general", "font")
            for _, family in ipairs({ "openSans", "inter" }) do
                ns:SetOption("general", "font", family)
                for _, code in ipairs(ns:GetLocaleCodes()) do
                    ns:SetOption("general", "language", code)
                    mock.Advance(0.1)
                    local _, localized = feature.View()
                    check(localized == select(2, feature.View())
                        and localized[1].name == ns.FellowService.SamplePerson(1).name,
                        family .. " reuses demo members in " .. code)
                    checkRecipeHeading(family .. " " .. code)
                    local legend = view.legend
                    legend:Layout(view:GetWidth(), true)
                    local edge = 0
                    for i, entry in ipairs(legend.entries) do
                        local left = entry.mockPoint[4]
                        check(entry:IsVisible() and entry.label:GetText() == ns.L[entry.key] and left >= edge
                            and left + entry:GetWidth() <= view:GetWidth(), family .. " fits legend " .. i .. " in " .. code)
                        edge = left + entry:GetWidth() + 4
                    end
                    local first = legend.entries[1]
                    check(first.marker and legend.entries[2].marker and not legend.entries[3].marker
                        and legend.entries[4].marker, "legend mirrors direction and search markers, leaving stock neutral")
                    first.scripts.OnEnter(first)
                    mock.Advance(0.2)
                    check(ns.UI.tip.owner == first, "legend hover explains a personal request in " .. code)
                    first.scripts.OnLeave(first)
                    legend:Layout(view:GetWidth(), false)
                    local last = button(ns.L.ui_exchange_help)
                    local search = view.search
                    local x, y = search.mockPoint[4], search.mockPoint[5]
                    check(button(ns.L.ui_exchange_all).count == 6 and last.count == 5
                        and search:GetWidth() >= 200 and (last.mockPoint[5] ~= y
                            or last.mockPoint[4] + last:GetWidth() < x), code .. " fits counted filters and search")
                    click(last)
                    check(view.reset:IsVisible() and search.mockPoint[4] == x and search.mockPoint[5] == y
                        and (view.reset.mockPoint[5] ~= y or view.reset.mockPoint[4] + view.reset:GetWidth() < x),
                        code .. " keeps the query field stable when the reset appears")
                    click(button(ns.L.ui_action_edit))
                    local cancel, save = button(ns.L.ui_action_cancel), button(ns.L.ui_action_save)
                    check(view:IsEditing() and not legend:IsVisible() and not search:IsVisible()
                        and cancel.mockPoint[4] == save.mockPoint[4] and cancel.mockPoint[5] < save.mockPoint[5]
                        and save.mockPoint[4] + save:GetWidth() == view:GetWidth()
                        and cancel:GetHeight() - cancel.mockPoint[5] == view:GetHeight()
                        and view.inputs[1]:GetWidth() < save.mockPoint[4] and view.inputs[2].mockPoint[4] == 0,
                        family .. " separates the editor actions and fields in " .. code)
                    click(cancel)
                    check(last.on and view.reset:IsVisible() and legend:IsVisible(),
                        family .. " restores the filtered demo in " .. code)
                    click(view.reset)
                end
            end
            ns:SetOption("general", "font", font)
            ns:SetOption("general", "language", language)
            mock.Advance(0.1)
        end
        ;(function()
            local accent = ns:GetOption("general", "accent")
            local function cycle()
                for _, page in ipairs({ "Chronicle", "Campfire", "Aliases", "Settings", "About" }) do
                    click(navButton(page))
                end
                click(navButton("Readiness"))
                check(not view.legend:IsShown(), "the exchange legend stays off other pages")
                local before = window.drawn
                before.testMarker = true
                ns:Fire("FELLOWS_CHANGED")
                mock.Advance(0.1)
                check(window.drawn == before and not before.testMarker,
                    "readiness refreshes bond data in the shared drawing cache")
                click(navButton("Exchange"))
                click(button(ns.L.ui_exchange_help))
                click(view.reset)
            end
            cycle()
            local widgets, frames = mock.widgetCount, #mock.frames
            for _, scheme in ipairs(ns.UI.accents) do
                ns:SetOption("general", "accent", scheme)
                cycle()
                mock.Advance(0.1)
                checkRecipeHeading(scheme)
                check(highlighted(3575, "success") == 1 and highlighted(2592, "accent") == 3,
                    scheme .. " keeps both match directions distinct after reusing the rows")
                check(mock.widgetCount == widgets and #mock.frames == frames,
                    ("%s: %d new widgets after visiting all pages once"):format(scheme, mock.widgetCount - widgets))
            end
            ns:SetOption("general", "accent", accent)
            mock.Advance(0.2)
        end)()
        local pending = loading(1529)
        check(pending and pending.strip.animation:IsPlaying(), "unloaded board items use the same strip")
        view.search.edit:SetText("nonexistent")
        mock.Advance(0.1)
        check(view.status:IsVisible() and view.status.strip.animation:IsPlaying()
            and view.status.label:GetText() == ns.L.ui_state_items, "waiting for item names is not a negative search result")
        mock.Advance(9)
        mock.Advance(0.1)
        check(not view.status.strip.animation:IsPlaying() and view.empty:GetText() == ns.L.ui_state_partial,
            "an incomplete search stops loading and explains missing items")
        mock.Fire("ITEM_DATA_LOAD_RESULT", 1529, true)
        mock.Advance(0.1)
        check(feature.waiting[1529].failed and not view.status.strip.animation:IsPlaying(),
            "a late notification without data cannot restart an expired placeholder")
        click(navButton("Readiness"))
        check(not pending.strip.animation:IsPlaying() and not next(feature.waiting), "leaving the exchange stops loading strips")
        click(navButton("Exchange"))
        click(button("Edit"))
        click(button("Wool Cloth"))
        click(button("Save"))
        mock.Advance(2)
        check(highlighted(2592) == 0, "removing the saved request clears the offer highlights")
        check(#sample.own[1] == 1 and data.own[1][1] == 2592 and #mock.sent == before,
            "editing the demo board never writes or sends a real post")
        message("1D~3575~2592")
        check(bagLine(4306) == sampleSilk, "guild updates leave demo bag tooltips on sample data")
        SlashCmdList.FAMULUS("exchange demo clear")
        check(bagLine(4306) == borin, "clearing the demo immediately restores live bag tooltips")
        mock.Advance(0.1)
        check(feature.View() == data and #model(1) == 2 and #mock.sent == before,
            "clear restores the current live posts including updates received during the demo")
        message("1D~~")
        enable("exchange", false)
        check(mock.sent[#mock.sent].text == "1D~~", "disabling withdraws an active post")
        check(bagLine(4306) == "", "disabled exchange leaves bag tooltips alone")
        enable("exchange")
        check(bagLine(4306) == borin, "re-enabling adds the tooltip list only once")
        check(feature.Data().own[1][1] == 2592 and #model(1) == 1, "same guild keeps saved lists and offline posts")
        local currentMembers = feature.Members()
        mock.Fire("PLAYER_GUILD_UPDATE", "party1")
        check(feature.Members() == currentMembers, "another unit's guild update skips the exchange roster scan")
        do
            local prior, book = mock.state.professions, C_SpellBook
            mock.state.professions = { { id = 165, name = "Leatherworking", rank = 1 } }
            C_SpellBook = { IsSpellKnown = function() return true end }
            feature.Save({ {}, {}, recipes = { 165 } }, data)
            mock.Advance(2)
            local packet, sync = mock.sent[#mock.sent].text, ns.RecipeSyncService
            local receiver = { {}, {}, recipes = { 165 } }
            check(#packet <= 95 and not sync.Receive(receiver, packet:sub(1, -2) .. "_")
                and sync.Receive(receiver, packet), "largest catalog fits one message and rejects nonzero padding")
            local matched = 0
            for id in pairs(ns.RecipeService.spells[165]) do
                if sync.Known(receiver, 165, id) then matched = matched + 1 end
            end
            check(matched == 356, "all bit positions round trip for the largest profession")
            mock.state.professions, C_SpellBook = prior, book
        end
        feature.Save({ {}, {}, recipes = { 185, 197 } }, data)
        mock.Advance(3)
        check(mock.sent[#mock.sent - 1].text:match("^1K~185~") and mock.sent[#mock.sent].text:match("^1K~197~"),
            "two active requests publish separate profession snapshots")
        mock.Fire("SPELLS_CHANGED")
        local lastGuildSend = #mock.sent
        mock.state.guildName = "Other"
        mock.Fire("PLAYER_GUILD_UPDATE", "player")
        mock.Advance(3)
        check(#mock.sent == lastGuildSend + 1 and mock.sent[#mock.sent].text == "1H~~",
            "a guild switch cancels queued knowledge and sends only a new greeting")
        check(not next(feature.Data().posts) and #feature.Data().own[1] == 0, "guild changes never republish old lists")
        mock.state.guild = nil
        mock.Fire("PLAYER_GUILD_UPDATE", "player")
        mock.Advance(0.1)
        check(view.status:IsVisible() and view.empty:GetText() == ns.L.ui_exchange_guild and not view.status.button:IsShown(),
            "a player without a guild sees the prerequisite")
        mock.state.guild = {}
        mock.Fire("PLAYER_GUILD_UPDATE", "player")
        mock.Advance(0.1)
        local wait = view.status.playerWait
        local beforeRoster = #mock.sent
        check(wait and view.status.strip.animation:IsPlaying(), "a missing initial roster is still loading")
        mock.Advance(4)
        ns.UI.Options.Render()
        check(view.status.playerWait == wait, "redrawing reuses the roster deadline")
        mock.Advance(5)
        check(view.status.label:GetText() == ns.L.ui_state_unavailable and not view.status.strip.animation:IsPlaying(),
            "roster timeout stops the placeholder")
        check(#mock.sent == beforeRoster, "no initial exchange greeting before the roster is ready")
        local miraKey = ns.SocialService.Key("Mira Dawn")
        message("1R~197")
        message(loginPacket)
        check(not feature.Data().posts[miraKey].knowledge, "pre-roster knowledge cannot bypass the membership check")
        message("1R~")
        mock.state.guild = { { name = "Mira Dawn" } }
        mock.Fire("GUILD_ROSTER_UPDATE")
        mock.Fire("GUILD_ROSTER_UPDATE")
        mock.Advance(2)
        check(#mock.sent == beforeRoster + 1 and mock.sent[#mock.sent].text == "1H~~",
            "the first real roster starts exactly one postponed guild exchange")
        check(view.status.label:GetText() == ns.L.ui_exchange_empty and not view.status.playerWait,
            "the first valid roster restores the board even without posts")
        message("1R~197")
        message(loginPacket)
        check(ns.RecipeSyncService.Known(feature.Data().posts[miraKey], 197, 2598),
            "the postponed greeting can recover knowledge lost before roster confirmation")
        message("1R~")
        check(not feature.Data().posts[miraKey] and feature.Data().recipeHistory[miraKey][197],
            "the revision survives complete post removal")
        message("1R~197")
        message(loginPacket)
        check(not feature.Data().posts[miraKey].knowledge, "replaying a withdrawn post cannot restore its old mask")
        message("1R~")
        local serverClock = mock.state.serverTime
        mock.state.serverTime = GetServerTime() + 86401
        mock.Fire("GUILD_ROSTER_UPDATE")
        mock.state.serverTime = serverClock
        check(not next(feature.Data().recipeHistory), "expired withdrawn revisions are pruned on roster refresh")
        mock.state.guild = nil
        mock.Fire("PLAYER_GUILD_UPDATE", "player")
        SlashCmdList.FAMULUS("exchange demo")
        mock.Advance(0.1)
        check(not feature.Data() and #feature.View().own[1] == 2, "fresh sample lists work without a guild")
        check(bagLine(4306) == sampleSilk, "demo bag tooltips work without a guild")
        enable("exchange", false)
        check(not feature.View(), "disabling clears the demo")
        mock.state.units = units
        mock.state.guildName, mock.state.guild, mock.state.itemNames, mock.state.professions = nil, guild, names, professions
        mock.state.itemIcons = icons
        mock.Advance(0.1)
        check(not next(feature.events) and not feature.Data(), "exchange stops listening when disabled")
    end
    TestExchange()
    do
        ns:SetOption("categories", "campfire", false)
        enable("readiness")
        enable("exchange")
        mock.Advance(0.1)
        for _, id in ipairs({ "readiness", "exchange" }) do
            local label = ns.L["area_" .. id]
            local other = id == "exchange" and "readiness" or "exchange"
            openSettings(label)
            local switches = visibleEntries()
            check(#switches == (id == "exchange" and 3 or 2)
                and switches[1].entry.item.key == id and switches[2].entry.item.section == id
                and not window.exchange:IsShown() and ns.features[id].enabled and ns.features[other].enabled,
                label .. " has its own settings and runs with Campfire off")
            mock.Click(switches[1].switch)
            mock.Advance(0.1)
            check(not ns.features[id].enabled and ns.features[other].enabled and ns:GetOption(id, "enabled")
                and navButton(label).pill:IsShown(), label .. " pauses independently and keeps the saved choice")
            mock.Click(navButton(label))
            check(window.offNotice:IsShown() and tabButton("Settings").gear:IsShown()
                and tabButton("Settings").label:GetAlpha() == 1, "disabled areas keep the gear accessible")
            mock.Click(window.offNotice.button)
            mock.Advance(0.1)
            check(tabButton("Settings").selected and navButton(label).selected, label .. " links back to the correct settings tab")
            mock.Click(visibleEntries()[1].switch)
            mock.Advance(0.1)
            check(ns.features[id].enabled and not ns:IsCategoryEnabled("campfire"), label .. " resumes independently")
        end
        enable("exchange", false)
        enable("readiness", false)
        ns:SetOption("categories", "campfire", true)
        mock.Advance(0.1)
    end
end
mock.Click(navButton("Campfire"))
mock.Click(pageTab("Fellows"))
mock.Advance(0.1)
check(window.fellows:GetHeight() > 200, "the overview has a height, so the client can place what is in it")
check(window.fellows:GetWidth() == 1180 - 224 - 2 * 28 and not window.fellows.card:IsShown(),
    "the overview takes the content's width; no card beside it")
check(navButton("Campfire").count:GetText() == "", "the sidebar omits the fellow total")
local overview = window.fellows
check(overview and overview:IsShown() and overview.tiles[1].guid == "Player-1-MIRA" and overview.tiles[2].guid == "Player-1-TOM"
    and not (overview.tiles[3] and overview.tiles[3]:IsShown()) and not overview.list:IsShown(),
    "up to three people are tiles, the most time together first; no list below")
check(overview.tiles[1].numeral:GetText() == "I" and overview.tiles[1].name:GetText() == "Mira Sturmfeder"
    and overview.tiles[1].sub:GetText() == "Level 20 " .. ns.UI.Colored("classMAGE", "Mage") .. "" and overview.tiles[1].badge.text:GetText() == "Acquainted"
    and overview.tiles[1].stats:GetText() == "1 h 10 min  ·  2×  ·  1 boss" and overview.tiles[1].crest.icon:IsShown(),
    "a tile: rank, name, level and class, bond, numbers: " .. overview.tiles[1].stats:GetText())
check(overview.tiles[2].footText:GetText() == "In your group now" and overview.tiles[1].footText:GetText() == "Last together today in Westfall",
    "the foot says whether they are here or when you last were together")
check(overview.tiles[1].name:GetWidth() > 0 and overview.tiles[1].name:GetWidth() < 300, "names are cut to their tile")
do -- under the mouse a tile lights up, like a clickable card in the book
    local tile = overview.tiles[1]
    check(not tile.hover.parts[1]:IsShown(), "a tile is plain until the mouse is over it")
    tile.scripts.OnEnter(tile)
    mock.Advance(0.5)
    check(tile.hover.parts[1]:IsShown() and tile.hover.level == 1, "under the mouse it lights up")
    tile.scripts.OnLeave(tile)
    mock.Advance(0.5)
    check(tile.hover.level == 0, "and fades when the mouse leaves")
end
-- Whom the last whisper the window opened went to.
local function lastWhisper()
    for index = #mock.calls, 1, -1 do
        if mock.calls[index][1] == "ChatFrameUtil.SendTell" then
            return mock.calls[index][2]
        end
    end
end
do -- opposite the rank, a speech bubble opens a whisper to them
    local tile = overview.tiles[1]
    local before = mock.count("ChatFrameUtil.SendTell")
    check(tile.whisper:IsShown() and tile.whisper.mockPoint[1] == "TOPRIGHT", "a tile has a whisper button opposite its rank")
    tile.whisper.scripts.OnEnter(tile.whisper)
    check(ns.UI.tip:IsShown() and ns.UI.tip.text:GetText() == "Whisper", "under the mouse a tooltip names it, in the addon's own")
    tile.whisper.scripts.OnLeave(tile.whisper)
    mock.Click(tile.whisper)
    mock.Advance(0.1)
    check(mock.count("ChatFrameUtil.SendTell") == before + 1 and lastWhisper() == "Mira Sturmfeder"
        and overview:IsShown() and not overview.card:IsShown(), "it opens a whisper to them; the overview stays, no story opens")
end

-- A click on a tile opens the person's story: their card on the left.
mock.Click(overview.tiles[2])
mock.Advance(0.1)
check(overview.card:IsShown() and overview.card.name:GetText() == "Tom Hartwig" and overview.card.status:GetText() == "In your group now"
    and not overview:IsShown() and window.tabs.back:IsShown() and not pageTab("Fellows"),
    "a click on a tile opens the story, the way back instead of the tabs")
mock.Click(window.tabs.back)
mock.Click(overview.tiles[1])
mock.Advance(0.1)
check(overview.card.name:GetWidth() == 320 - 40 and overview.card.bond.current:GetText() == "Acquainted"
    and overview.card.bond.next:GetText() == "Trusted" and overview.card.remaining:GetText() == "8 h 50 min more together",
    "the card: the bond above the numbers, and the time left to the next tier: " .. overview.card.remaining:GetText())
do
    local time = overview.card.cells[1]
    check(time.hours:GetText() == "1" and time.hoursUnit:GetText() == "h" and time.minutes:GetText() == "10"
        and time.minutesUnit:GetText() == "min" and time.label:GetText() == "Together"
        and overview.card.cells[2].value:GetText() == "2" and overview.card.cells[3].value:GetText() == "1",
        "the numbers in one strip: the time in large digits and small units, then times and bosses")
    check(overview.card.first:GetText() == "Met today in The Deadmines" and overview.card.firstLevel:GetText() == "at level 18",
        "when you met, and on a line of its own the player's level then: " .. tostring(overview.card.first:GetText()))
end
do -- the card: its buttons as icons in one row, each named by a tooltip
    local card = overview.card
    local function at(button, point, x)
        local anchor = button.mockPoint
        return anchor[1] == point and anchor[2] == card and anchor[3] == "BOTTOM" and anchor[4] == x and anchor[5] == 36
    end
    local icons = not (card.whisper.label:IsShown() or card.alias.label:IsShown() or card.forget.label:IsShown())
    check(icons and card.whisper:GetWidth() == 40 and card.whisper:GetHeight() == 40 and card.whisper.variant == "primary"
        and card.alias:GetWidth() == 34 and card.forget:GetWidth() == 34 and card.forget:GetHeight() == 34
        and card.alias.variant == "secondary" and card.forget.variant == "secondary",
        "the card's buttons are icons: the whisper a little larger and in the accent, alias and forget alike")
    check(at(card.whisper, "CENTER", 0) and at(card.alias, "RIGHT", -28) and at(card.forget, "LEFT", 28),
        "the whisper on the card's middle axis, the alias to its left, forget to its right, all on one line")
    check(card.whisper.tip == "Whisper" and card.alias.tip == "Set alias" and card.forget.tip == "Forget"
        and card.whisper.label:GetText() == "Whisper", "each named by its tooltip")
    card.alias.scripts.OnEnter(card.alias)
    local named = ns.UI.tip:IsShown() and ns.UI.tip.text:GetText() == "Set alias"
    card.alias.scripts.OnLeave(card.alias)
    check(named and not ns.UI.tip:IsShown(), "under the mouse the tooltip names the button; it goes with the mouse")
    mock.Click(card.whisper)
    mock.Advance(0.1)
    check(lastWhisper() == "Mira Sturmfeder" and card:IsShown() and card.name:GetText() == "Mira Sturmfeder",
        "the card's button opens a whisper to them; the story stays")
    local SendTell = ChatFrameUtil.SendTell
    ChatFrameUtil.SendTell = nil
    ns:Fire("FELLOWS_CHANGED")
    mock.Advance(0.1)
    local alone = card.alias.mockPoint
    check(not card.whisper:IsShown() and card.alias:IsShown() and alone[1] == "LEFT" and alone[5] == 36
        and card.forget.mockPoint[4] == alone[4] + card.alias:GetWidth() + ns.UI.space.action, "a client that cannot open a whisper shows no button for it; the rest is centred")
    ChatFrameUtil.SendTell = SendTell
    ns:Fire("FELLOWS_CHANGED")
    mock.Advance(0.1)
end
mock.Click(window.tabs.back)
openSettings("Campfire")
local fellowEntries = visibleEntries()
check(fellowEntries[1].entry.item.section == "categories" and fellowEntries[1].entry.item.key == "campfire",
    "Campfire › Settings starts with its master switch")
table.remove(fellowEntries, 1)
mock.Click(fellowEntries[1])
check(#fellowEntries == 3 and fellowEntries[1].toggle:IsShown() and fellowEntries[1].sub:GetText():find("2 options", 1, true)
    and #visibleRows() == 2 and fellowEntries[2].label:GetText() == "Nearby" and fellowEntries[2].sub:GetText() == "Off  ·  3 options"
    and fellowEntries[3].entry.item.kind == "action" and fellowEntries[3].entry.title == "Tidy up"
    and fellowEntries[3].sub:GetText() == ns.L.ui_fellow_tidy_short
    and pageTab("Settings").selected and window.resetButton:IsShown() and not overview:IsShown() and not overview.card:IsShown(),
    "Campfire settings cover Fellows, Nearby and tidying up")
mock.Click(fellowEntries[3])
do -- tidying up: whoever is neither a friend nor in the guild goes, after asking
    -- The chosen entry in full: its name, what it would do, the button.
    local function tidy()
        mock.Advance(0.1)
        local detail = window.detail
        return { label = detail.title, desc = detail.desc, action = detail.action }
    end
    local row = tidy()
    check(#visibleRows() == 0 and not fellowEntries[3].toggle:IsShown() and not window.detail.toggle:IsShown(),
        "tidying up has a button instead of a switch")
    check(row.label:GetText() == "Remove everyone but friends and guild" and row.action:IsShown() and not row.action.disabled
        and row.desc:GetText() == "1 person is neither on your friends list nor in your guild: Mira Sturmfeder."
        and row.action.label:GetText() == "Remove", "tidy up names who would go; Tom is in the group and stays: " .. row.desc:GetText())
    mock.state.friends = { { name = "Mira Sturmfeder", guid = "Player-1-MIRA", connected = false } }
    ns:Fire("FELLOWS_CHANGED")
    row = tidy()
    check(row.desc:GetText() == "All your fellows are on your friends list or in your guild." and row.action.disabled,
        "with everyone a friend, there is nothing to tidy up")
    mock.state.friends = nil
    -- In a guild whose roster has not come yet, it waits rather than take members for strangers.
    -- A new session: out of a guild for a moment, so no roster from the tests before is kept.
    local eventsBefore = ns:CountRegisteredEvents()
    mock.reset()
    mock.state.guild = nil
    ns.SocialService.EachGuildMember(function() end)
    mock.state.guild = {}
    ns:Fire("FELLOWS_CHANGED")
    row = tidy()
    check(window.detail.strip.animation:IsPlaying(), "the cleanup preview waits for the roster")
    check(row.desc:GetText() == "Your guild roster is still loading." and row.action.disabled
        and mock.count("C_GuildInfo.GuildRoster") >= 1 and ns:CountRegisteredEvents() == eventsBefore + 1,
        "before the guild roster has come it waits, and asks for it")
    mock.state.guild = { { name = "Someone Else", guid = "Player-1-ELSE" } }
    mock.Fire("GUILD_ROSTER_UPDATE")
    row = tidy()
    check(not window.detail.strip.animation:IsPlaying(), "the restored roster stops the cleanup placeholder")
    check(row.desc:GetText():find("^1 person") ~= nil and not row.action.disabled and ns:CountRegisteredEvents() == eventsBefore,
        "once the roster is there it counts again, and stops listening")
    -- Later in the session the client hands over an empty roster for a moment: the last one counts.
    mock.state.guild = {}
    ns:Fire("FELLOWS_CHANGED")
    row = tidy()
    check(row.desc:GetText():find("^1 person") ~= nil and not row.action.disabled and ns:CountRegisteredEvents() == eventsBefore,
        "an empty roster later in the session keeps the last one; it neither waits nor takes members for strangers")
    mock.state.guild = { { name = "Someone Else", guid = "Player-1-ELSE" } }
    mock.Click(row.action)
    row = tidy()
    check(window.prompt:IsVisible() and window.prompt.titleKey == "ui_fellow_tidy_confirm" and FamulusDB.fellows["Player-1-MIRA"] ~= nil, "the first click asks")
    mock.Advance(5)
    mock.Click(window.prompt.keep)
    check(not window.prompt:IsShown(), "tidying can be cancelled")
    -- Battle.net gone between showing the names and the second click.
    mock.Click(row.action)
    mock.state.bnOffline = true
    mock.Click(window.prompt.discard)
    row = tidy()
    check(FamulusDB.fellows["Player-1-MIRA"] ~= nil and row.action.disabled
        and row.desc:GetText() == ns.L.ui_fellow_tidy_wait_battlenet,
        "if Battle.net went away before the second click, nobody goes, and the row says why: " .. row.desc:GetText())
    mock.state.bnOffline = nil
    mock.Fire("BN_CONNECTED")
    row = tidy()
    check(not row.action.disabled and row.desc:GetText():find("^1 person") ~= nil, "once Battle.net is back, it counts again")
    window.search.edit:SetText("everyone but")
    check(#visibleRows() == 1 and visibleRows()[1].item.kind == "action", "the search finds tidying up")
    window.search.edit:SetText("mira sturmfeder")
    local tidyHit = false
    for _, hit in ipairs(visibleRows()) do
        tidyHit = tidyHit or hit.item.kind == "action"
    end
    check(not tidyHit, "but not by the names it lists")
    window.search.edit:SetText("")
    row = tidy()
    mock.Click(row.action)
    -- Someone who comes onto the list after the row was read is not removed with the others.
    FamulusDB.fellows["Player-1-NEW"] = { name = "Neu Ling", first = time(), last = time(), times = 1, seconds = 60, bosses = 0 }
    mock.Click(window.prompt.discard)
    row = tidy()
    check(FamulusDB.fellows["Player-1-MIRA"] == nil and FamulusDB.fellows["Player-1-TOM"] ~= nil
        and FamulusDB.fellows["Player-1-NEW"] ~= nil and row.desc:GetText():find("Neu Ling", 1, true) ~= nil
        and lastChat():find("Removed 1 player from your fellows list.", 1, true),
        "the second click removes whom the row counted, says how many, and leaves who came later: " .. lastChat())
    FamulusDB.fellows["Player-1-NEW"] = nil
    FamulusDB.fellows["Player-1-MIRA"] = miraData
    mock.state.guild = nil
    ns:Fire("FELLOWS_CHANGED")
    mock.Advance(0.1)
end
mock.Click(navButton("Campfire"))
mock.Click(navButton("Readiness"))
mock.Click(navButton("Chronicle"))
check(navButton("Chronicle").selected and pageTab("Everyone"), "another page from the sidebar, with its own tabs")
mock.Click(navButton("Campfire"))
check(pageTab("Fellows").selected, "Campfire remembers its tab across standalone pages")

-- The card gives someone an alias; the overview then shows it.
mock.Click(pageTab("Fellows"))
mock.Advance(0.1)
mock.Click(overview.tiles[2])
mock.Click(overview.card.alias)
mock.Advance(0.1)
check(navButton("Aliases").selected and editor:IsVisible() and editor.name.edit:GetText() == "Tom Hartwig",
    "the alias button opens the alias input with the name")
ns.AliasService.Set("Tom Hartwig", "Tommy")
mock.Click(navButton("Campfire"))
mock.Advance(0.1)
check(overview.tiles[2].name:GetText() == "Tommy", "under an alias, the tile shows it")
mock.Click(overview.tiles[2])
check(overview.card.sub:GetText():find("^Tom Hartwig  ·  ") ~= nil, "and the card has the name in the line below")
mock.Click(window.tabs.back)
ns.AliasService.Set("Tom Hartwig", nil)

-- From the fourth on, a list; sixty rows, the search finds everyone, once.
for i = 1, 70 do
    FamulusDB.fellows["Player-1-P" .. i] = { name = "Person " .. i, first = clock - i * 600, last = clock - i * 600, times = 1, seconds = 0, bosses = 0 }
end
ns:Fire("FELLOWS_CHANGED")
mock.Advance(0.1)
local function shownRows()
    local count = 0
    for _, row in ipairs(overview.rows) do
        count = count + (row:IsShown() and 1 or 0)
    end
    return count
end
check(overview.tiles[3]:IsShown() and overview.tiles[3].guid == "Player-1-P10" and overview.list:IsShown()
    and overview.others:GetText() == "Everyone else  ·  69", "the third tile is filled, everyone else is in the list")
check(shownRows() == 60 and overview.more:IsShown() and overview.more:GetText():find("^9 more") ~= nil
    and overview.rows[1].guid == "Player-1-P1", "the list shows sixty, last seen first, and says how many more")
do -- at a row's end, a speech bubble; the last column ends before it
    local row, width = overview.rows[1], overview.list:GetWidth()
    check(row.whisper:IsShown() and row.whisper.mockPoint[1] == "RIGHT" and row.last.mockPoint[4] + row.last:GetWidth() <= width - 10 - 28
        and row.whisper.tip == "Whisper", "a row has a whisper button at its end, clear of the last column, named by its tooltip")
    mock.Click(row.whisper)
    mock.Advance(0.1)
    check(lastWhisper() == "Person 1" and overview:IsShown() and not overview.card:IsShown(),
        "it opens a whisper to them; the overview stays")
end
mock.Click(overview.sort)
mock.Advance(0.05)
for _, frame in ipairs(mock.frames) do
    if frame.value == "time" and frame.check and frame:IsVisible() then
        mock.Click(frame)
        break
    end
end
mock.Advance(0.1)
check(overview.rows[1].guid == "Player-1-P11" and overview.sortBox.text:GetText() == "Most time together"
    and overview.tiles[1].guid == "Player-1-MIRA", "the select sorts the list by time; the tiles stay")
mock.Click(overview.rows[1])
check(overview.card.name:GetText() == "Person 11" and window.tabs.back:IsShown(), "a click on a row opens the person's story")
check(not overview.card.cells[1].hours:IsShown() and overview.card.cells[1].minutes:IsShown()
    and overview.card.cells[1].minutes:GetText() == "0", "under an hour the strip shows only the minutes")
mock.Click(window.tabs.back)
window.search.edit:SetText("person 70")
check(#visibleRows() == 1 and visibleRows()[1].item.kind == "fellow" and not overview:IsShown(),
    "the search finds someone beyond the sixty, once")
window.search.edit:SetText("")
for i = 1, 70 do
    FamulusDB.fellows["Player-1-P" .. i] = nil
end
mock.Click(overview.sort)
mock.Advance(0.05)
for _, frame in ipairs(mock.frames) do
    if frame.value == "last" and frame.check and frame:IsVisible() then
        mock.Click(frame)
        break
    end
end

-- Forgetting someone, from the card.
mock.reset()
ns:Fire("FELLOWS_CHANGED")
mock.Advance(0.1)
mock.Click(overview.tiles[1])
mock.Click(overview.card.forget)
check(window.prompt:IsVisible() and window.prompt.areas:GetText():find("Mira Sturmfeder", 1, true)
    and Fellows.Count() == 2, "forget names the person and waits for confirmation")
mock.Click(window.prompt.keep)
mock.Click(overview.card.forget)
mock.Click(window.prompt.discard)
mock.Advance(0.1)
check(Fellows.Count() == 1 and FamulusDB.fellows["Player-1-MIRA"] == nil and lastChat():find("Mira Sturmfeder removed", 1, true)
    and overview:IsShown() and not overview.card:IsShown(), "forget removes the person, says so, and goes back to the overview")

-- The story of one fellow: what you did together, as a book.
local storyDay, olderDay = Fellows.DayKey(clock - 3600), Fellows.DayKey(clock - 2 * 86400)
FamulusDB.fellows["Player-1-STORY"] = {
    name = "Lysa Morgentau", class = "PRIEST", level = 30, first = clock - 5 * 86400, firstZone = "Westfall", firstLevel = 25,
    last = clock - 3600, zone = "Uldaman", times = 3, seconds = 11 * 3600, bosses = 4,
    days = {
        [storyDay] = { s = 2 * 3600, z = "Uldaman", b = 1, f = clock - 3 * 3600, l = clock - 3600,
            k = { { t = clock - 2 * 3600, n = "Archaedas", z = "Uldaman" } } },
        -- two bosses in a raid: counted, not named
        [olderDay] = { s = 3600, z = "Badlands", b = 2, f = clock - 2 * 86400 - 3600, l = clock - 2 * 86400 },
    },
}
-- The chronicle knows her too; that is the chronicle's to tell.
Chronicle.Add("level", { level = 31, who = "Lysa-Morgentau", zone = "Uldaman", t = clock - 2 * 3600 - 60 }) -- her name with a hyphen
Chronicle.Add("boss", { name = "Ironaya", zone = "Uldaman", with = { "Lysa Morgentau" }, t = clock - 2 * 3600 - 300 })
FamulusDB.fellows["Player-1-STORY"].days[Fellows.DayKey(clock - 3 * 86400)] = { s = 0, b = 1 } -- a boss, no time yet
ns:Fire("FELLOWS_CHANGED")
mock.Advance(0.1)
check(overview.tiles[1].guid == "Player-1-STORY", "the one with the most time together is first")
mock.Click(overview.tiles[1])
mock.Advance(0.1)
check(overview.card:IsShown() and overview.card.name:GetText() == "Lysa Morgentau"
    and overview.card.alias:IsShown() and window.tabs.back:IsShown() and not pageTab("Fellows") and not overview:IsShown(),
    "the story keeps the person's card on the left and a way back instead of the tabs")
check(window.fellowBook:IsShown() and window.fellowBook.width == 1180 - 224 - 2 * 28 - 320 - 20,
    "the book fills the rest of the width beside the card")
check(window.fellowBook.events[1].card:GetWidth() == 400 and not window.fellowBook.events[1].tick:IsShown()
    and window.fellowBook.trails[1].above:IsShown(),
    "one person's story reads in one column")
local storyChapters = bookFrames("chapter")
check(#storyChapters == 4 and storyChapters[1].chapter.small:match("^%d%d:%d%d – %d%d:%d%d$")
    and storyChapters[1].chapter.sub == "2 h 0 min together" and storyChapters[4].chapter.sub == nil,
    "a chapter per session of play, the newest first, down to the first meeting: "
        .. tostring(storyChapters[1] and storyChapters[1].chapter.small))
local sessionTitles = {}
for _, part in ipairs({ "morning", "midday", "afternoon", "evening", "night" }) do
    for _, when in ipairs({ "today", "yesterday" }) do
        sessionTitles[ns.L["c_when_" .. when .. "_" .. part]] = true
    end
end
check(sessionTitles[storyChapters[1].chapter.title] and storyChapters[2].chapter.small:match("^%d%d%d%d%-%d%d%-%d%d$"),
    "the chapters are named by the time of day, an older one with its date: "
        .. tostring(storyChapters[1].chapter.title) .. " / " .. tostring(storyChapters[2].chapter.small))
do
    local year, month, day = storyChapters[2].chapter.small:match("^(%d+)%-(%d+)%-(%d+)$")
    ns:SetOption("general", "dateFormat", "{d}/{m}/{y}")
    mock.Advance(0.1)
    local small = bookFrames("chapter")[2].chapter.small
    check(small == day .. "/" .. month .. "/" .. year, "an older day in the chosen order: " .. small)
    ns:SetOption("general", "dateFormat", "auto")
    mock.Advance(0.1)
end
local found = {}
for _, event in ipairs(bookFrames("story")) do
    found[event.story.title] = event.story
end
check(found["You are now trusted"] and found["You are now trusted"].big, "the day you crossed ten hours is a milestone")
local spans, raidLine, partyLine = 0, nil, nil
for _, event in ipairs(bookFrames("story")) do
    local detail = event.story.detail
    if event.story.kind == "fellow" and detail and detail:find(" to ", 1, true) then
        spans = spans + 1
        if detail:find("2 bosses$") then
            raidLine = detail
        elseif not detail:find("boss", 1, true) then
            partyLine = detail
        end
    end
end
check(spans == 2 and found["On the road in Uldaman"] and found["On the road in Badlands"],
    "a stretch together says where and when")
check(found["Archaedas defeated"] and found["Archaedas defeated"].kind == "boss" and found["Archaedas defeated"].detail == "in Uldaman"
    and not found["Archaedas defeated"].big and found["Archaedas defeated"].weight == nil
    and found["Archaedas defeated"].chip == nil, "bosses defeated together, from the fellows' own day log")
check(raidLine and partyLine, "bosses without a name (a raid) are counted on the day's line, named ones are not")
check(partyLine and partyLine:match("^%d%d:%d%d to %d%d:%d%d$") and raidLine:match("^%d%d:%d%d to %d%d:%d%d  ·  2 bosses$"),
    "the line says from when to when; how long, the chapter's heading says: " .. tostring(partyLine))
check(not found["Ironaya defeated"] and not found["Reached level 31"],
    "nothing from the chronicle: not her own entries, not its bosses")
check(found["Met"] and found["Met"].big and found["Met"].detail:find("at level 25", 1, true), "the first meeting, at the player's level then")
local bossCards, togetherCards = 0, 0
for _, event in ipairs(bookFrames("story")) do
    bossCards = bossCards + (event.story.kind == "boss" and 1 or 0)
    togetherCards = togetherCards + (event.story.kind == "fellow" and 1 or 0)
end
check(bossCards == 1 and togetherCards == 3 and found["Together on the road"] and found["Together on the road"].detail == "1 boss",
    "a day with only a boss and no times still tells that you were together")

-- Her own events are in the chronicle: the card leads there, and back.
check(overview.card.chronicle:IsShown() and overview.card.chronicleWho == "Lysa-Morgentau"
    and overview.card.chronicle.label:GetText() == "In the chronicle",
    "the card leads to her events in the chronicle, whatever the spelling of her name there")
do -- left of the alias; the tooltips speak the window's language
    local card = overview.card
    local anchor = card.chronicle.mockPoint
    check(anchor[1] == "RIGHT" and anchor[4] == -28 - card.alias:GetWidth() - ns.UI.space.action and anchor[5] == 36 and card.whisper.mockPoint[4] == 0
        and card.chronicle.tip == "In the chronicle", "the way to the chronicle stands left of the alias; the whisper stays in the middle")
    local wrong = {}
    for _, code in ipairs(ns:GetLocaleCodes()) do
        ns:SetOption("general", "language", code)
        mock.Advance(0.1)
        local L = ns.L
        if card.whisper.tip ~= L.ui_action_whisper or card.chronicle.tip ~= L.ui_fellow_chronicle
            or card.alias.tip ~= L.ui_fellow_alias or card.forget.tip ~= L.ui_fellow_forget then
            wrong[#wrong + 1] = code
        end
    end
    ns:SetOption("general", "language", "auto")
    mock.Advance(0.1)
    check(#wrong == 0, "the card's tooltips follow the language: " .. table.concat(wrong, ", "))
end
mock.Click(overview.card.chronicle)
mock.Advance(0.1)
check(navButton("Chronicle").selected and tabButton("Friends").selected and window.bookFilter:IsVisible()
    and window.bookFilter.text:GetText() == "Only events of Lysa-Morgentau" and #bookFrames("story") == 1
    and bookFrames("story")[1].story.title == "Reached level 31" and not overview.card:IsShown(),
    "the chronicle opens on friends, narrowed to her")
check(window.bookFilter.toStory:IsShown() and window.bookFilter.toStory.label:GetText() == "Your story",
    "above her events, the way to your story with her")
mock.Click(window.bookFilter.toStory)
mock.Advance(0.1)
check(navButton("Campfire").selected and overview.card:IsShown() and overview.card.name:GetText() == "Lysa Morgentau"
    and window.fellowBook:IsShown() and window.tabs.back:IsShown(), "and back to her story")
ns:SetOption("categories", "chronicle", false)
mock.Advance(0.1)
check(not overview.card.chronicle:IsShown(), "with the chronicle switched off, the card does not lead there")
ns:SetOption("categories", "chronicle", true)
mock.Advance(0.1)
mock.Click(window.tabs.back)
mock.Advance(0.1)
check(overview:IsShown() and not overview.card:IsShown() and pageTab("Fellows")
    and #bookFrames("chapter") == 0, "back leads to the overview")
mock.Click(overview.tiles[1])
local lysa = FamulusDB.fellows["Player-1-STORY"]
FamulusDB.fellows["Player-1-STORY"] = nil
ns:Fire("FELLOWS_CHANGED")
mock.Advance(0.1)
check(overview:IsShown() and pageTab("Fellows") and not window.tabs.back:IsShown(), "a story whose person is gone falls back to the overview")
FamulusDB.fellows["Player-1-STORY"] = lysa
ns:Fire("FELLOWS_CHANGED")
mock.Advance(0.1)
mock.Click(overview.tiles[1])
mock.Click(navButton("Aliases"))
mock.Click(navButton("Campfire"))
check(not window.fellowBook:IsShown() and overview:IsShown() and pageTab("Fellows"), "leaving the page closes the story")
-- Someone from before the day log: just the first meeting.
FamulusDB.fellows["Player-1-OLD"] = { name = "Old Friend", first = clock - 40 * 86400, firstZone = "Duskwood",
    last = clock - 39 * 86400, times = 1, seconds = 600, bosses = 0 }
ns:Fire("FELLOWS_CHANGED")
mock.Advance(0.1)
mock.Click(overview.tiles[3])
mock.Advance(0.1)
storyChapters = bookFrames("chapter")
check(#storyChapters == 1 and storyChapters[1].chapter.small:match("^%d%d%d%d%-%d%d%-%d%d$") and #bookFrames("story") == 1,
    "a person without a day log has only the chapter of the first meeting")
mock.Click(window.tabs.back)
-- A session over midnight is one stretch in one chapter, though the day log splits it.
local today = date("*t", clock)
local midnight = time({ year = today.year, month = today.month, day = today.day, hour = 0 })
FamulusDB.fellows["Player-1-OLD"].days = {
    [Fellows.DayKey(midnight - 60)] = { s = 3540, z = "Tanaris", b = 0, f = midnight - 3600, l = midnight - 60 },
    [Fellows.DayKey(midnight + 60)] = { s = 1740, z = "Tanaris", b = 0, f = midnight + 60, l = midnight + 1800 },
}
ns:Fire("FELLOWS_CHANGED")
mock.Advance(0.1)
mock.Click(overview.tiles[3])
mock.Advance(0.1)
storyChapters = bookFrames("chapter")
local stretches = {}
for _, event in ipairs(bookFrames("story")) do
    if event.story.kind == "fellow" then
        stretches[#stretches + 1] = event.story
    end
end
check(#stretches == 1 and stretches[1].detail == date("%H:%M", midnight - 3600) .. " to " .. date("%H:%M", midnight + 1800)
    and storyChapters[1].chapter.sub == "1 h 28 min together",
    "a session over midnight is one stretch: " .. tostring(stretches[1] and stretches[1].detail))
mock.Click(window.tabs.back)
FamulusDB.fellows["Player-1-STORY"], FamulusDB.fellows["Player-1-OLD"] = nil, nil
FamulusDB.chronicle = nil
ns:Fire("CHRONICLE_CHANGED")

-- Nobody at all: the empty hint instead of the overview.
local kept = FamulusDB.fellows
FamulusDB.fellows = {}
ns:Fire("FELLOWS_CHANGED")
mock.Advance(0.1)
check(#visibleRows() == 1 and visibleRows()[1].label:GetText() == "Nobody yet" and not overview:IsShown() and not overview.card:IsShown(),
    "without anyone, the page says how to begin")
FamulusDB.fellows = kept

-- The list has a limit; whoever was seen longest ago goes first.
for i = 1, 499 do
    FamulusDB.fellows["Player-1-Q" .. i] = { name = "Q " .. i, first = clock - i, last = clock - i, times = 1, seconds = 0, bosses = 0 }
end
mock.state.group = { members = { tom, mira } }
mock.Fire("GROUP_ROSTER_UPDATE")
check(Fellows.Count() == 500 and FamulusDB.fellows["Player-1-Q499"] == nil and FamulusDB.fellows["Player-1-MIRA"] ~= nil,
    "at 500 people the one seen longest ago makes room")

enable("rememberFellows", false)
check(ns:CountRegisteredEvents() == eventsBeforeFellows and not Fellows.IsTogether("Player-1-TOM"),
    "switched off, it neither listens nor counts")
check(FamulusDB.fellows["Player-1-TOM"].seconds == 3600, "and what it counted stays")

-- The day log keeps 30 days, newest first.
local daily = { name = "Dana", surname = "Tag", guid = "Player-1-DAYS", level = 30, class = "MAGE" }
local firstDay = clock
for i = 0, 30 do
    Fellows.Sync({ daily }, firstDay + i * 86400, "Westfall", 30)
    Fellows.Sync({}, firstDay + i * 86400 + 60, "Westfall", 30)
end
local dana = FamulusDB.fellows["Player-1-DAYS"]
local danaDays = Fellows.Days(dana)
check(#danaDays == 30 and dana.days[Fellows.DayKey(firstDay)] == nil and danaDays[1].key == Fellows.DayKey(firstDay + 30 * 86400)
    and danaDays[1].s == 60, "at most 30 days are kept, the oldest goes first")
FamulusDB.fellows["Player-1-DAYS"] = nil

-- Bosses: named in a party (a dozen a day at most), only counted in a raid.
local raider = { name = "Rai Der", guid = "Player-1-KILLS", level = 60, class = "WARRIOR" }
Fellows.Sync({ raider }, clock, "Molten Core", 60)
Fellows.Boss("Lucifron", "Molten Core", true)
Fellows.Boss(mock.SECRET, "Molten Core", false)
for i = 1, 14 do
    Fellows.Boss("Boss " .. i, "Uldaman", false)
end
Fellows.Sync({}, clock + 60, "Molten Core", 60)
local killDay = FamulusDB.fellows["Player-1-KILLS"].days[Fellows.DayKey(clock)]
check(killDay.b == 16 and #killDay.k == 12 and killDay.k[1].n == "Boss 1" and killDay.k[1].z == "Uldaman",
    "every boss counts; a raid's boss and a secret name are not written down, nor more than twelve a day")
check(Fellows.Find("rai der") == "Player-1-KILLS" and Fellows.Find("Rai-Der") == "Player-1-KILLS" and Fellows.Find("Nobody") == nil,
    "a person is found by name, in any spelling")
FamulusDB.fellows["Player-1-KILLS"] = nil

-- Tier-up days: counted from the time before the log.
local today = Fellows.DayKey(clock)
local oldPerson = { seconds = 41 * 3600, days = { [today] = { s = 3600 } } }
check(next(Fellows.Milestones("Player-1-OLD", oldPerson, clock)) == nil, "time from before the log does not invent milestones")
local newPerson = { seconds = 11 * 3600, days = { [today] = { s = 2 * 3600 } } }
check(Fellows.Milestones("Player-1-NEW", newPerson, clock)[today] == 3, "crossing 10 hours marks the day")
check(next(Fellows.Milestones("Player-1-NONE", { seconds = 120 }, clock)) == nil, "without a log there are no milestones")

-- A broken log from a hand-edited file is dropped.
FamulusDB.fellows["Player-1-BAD"] = { name = "Bad", last = clock, times = 1, firstLevel = "x",
    days = { x = { s = 5 }, [20261124] = "y", [20261123] = { s = -1 }, [20261122] = { s = 60 },
        [20261121] = { s = 60, f = "abc" }, [20261120] = { s = 60, z = {} }, [20261119] = { s = 60, b = "2" },
        [20261118] = { s = 60, k = { { t = 1, n = "Ok" }, { t = "x", n = "Bad time" }, { t = 2, n = {} }, "z", { t = 3, n = "Z", z = 4 } } },
        [20261117] = { s = 60, k = "no list" }, [20261116] = { s = 60, k = { { t = 1 } } } } }
local runsBefore = #FamulusDB.groups
table.insert(FamulusDB.groups, { f = "x", l = 2 })
table.insert(FamulusDB.groups, { f = 5, l = 3 })
table.insert(FamulusDB.groups, { f = 1, l = 2, z = { "Ok", 5 }, b = "3" })
table.insert(FamulusDB.groups, "no run")
table.insert(FamulusDB.groups, { f = 1, l = 2, z = { "Ok", 5 }, who = { ["Player-1-G"] = { f = 1, l = 2 }, ["Player-1-H"] = "bad" } })
-- (the same loading tidies the chronicle's links and stats, checked below)
mock.chronicleBeforeLoad = FamulusDB.chronicle
FamulusDB.chronicle = {
    entries = { { t = time() - 50, k = "level", who = "Mira Stormfeather", level = 30 } },
    friends = {},
    links = {
        ["old-friend"] = { name = "Old Friend", t = time() - 31 * 86400 },
        ["new-friend"] = { name = "New Friend", t = time() - 86400 },
        broken = "x",
    },
    stats = {
        ["Old Friend"] = { level = 20, numbers = {} },
        ["New Friend"] = { level = 21, numbers = {} },
        ["Mira Stormfeather"] = { level = 30, numbers = {} },
    },
}
ns:Fire("DATABASE_READY")
check(FamulusDB.chronicle.links["old-friend"] == nil and FamulusDB.chronicle.links.broken == nil
    and FamulusDB.chronicle.links["new-friend"] ~= nil,
    "a link older than thirty days, or a broken one, is dropped when the saved data loads")
check(FamulusDB.chronicle.stats["Old Friend"] == nil and FamulusDB.chronicle.stats["New Friend"] ~= nil
    and FamulusDB.chronicle.stats["Mira Stormfeather"] ~= nil,
    "stats are kept of the people the chronicle tells of or still hears from, and of nobody else")
FamulusDB.chronicle, mock.chronicleBeforeLoad = mock.chronicleBeforeLoad, nil
check(#FamulusDB.groups == runsBefore + 1 and FamulusDB.groups[1].f == 1 and FamulusDB.groups[1].b == 0
    and table.concat(FamulusDB.groups[1].z, ",") == "Ok" and FamulusDB.groups[1].who["Player-1-G"]
    and FamulusDB.groups[1].who["Player-1-H"] == nil, "broken runs are dropped, the good one keeps what is good in it, oldest first")
table.remove(FamulusDB.groups, 1)
local bad = FamulusDB.fellows["Player-1-BAD"]
check(#bad.days[20261118].k == 1 and bad.days[20261118].k[1].n == "Ok" and bad.days[20261117].k == nil
    and bad.days[20261116] and bad.days[20261116].k == nil, "broken bosses of a day are dropped, the day stays")
check(bad.days[20261122] and bad.days.x == nil and bad.days[20261124] == nil and bad.days[20261123] == nil and bad.firstLevel == nil,
    "broken days are dropped, good ones stay")
check(bad.days[20261121] == nil and bad.days[20261120] == nil and bad.days[20261119] == nil and bad.days[20261122].b == 0,
    "a day with odd times, zone or bosses is dropped; a missing boss count is zero")
FamulusDB.fellows["Player-1-BAD"] = nil

-- Sample people for a look at the list; clearing leaves the real ones.
local realFellows = Fellows.Count()
SlashCmdList.FAMULUS("fellows demo")
SlashCmdList.FAMULUS("fellows demo")
local added = Fellows.Count() - realFellows
check(added > 3 and lastChat():find("/fam fellows demo clear", 1, true), "/fam fellows demo adds sample people, once")
local demoMira = FamulusDB.fellows["Player-0-FAMDEMO01"]
local demoSum = 0
for _, day in ipairs(Fellows.Days(demoMira)) do
    demoSum = demoSum + day.s
end
check(demoMira.firstLevel and #Fellows.Days(demoMira) >= 3 and demoSum <= demoMira.seconds
    and next(Fellows.Milestones("Player-0-FAMDEMO01", demoMira, time())) ~= nil, "sample people have days to tell and a tier-up")
local demoKills, demoNames, demoRepeat = 0, {}, false
for _, day in ipairs(Fellows.Days(FamulusDB.fellows["Player-0-FAMDEMO02"])) do
    demoKills = demoKills + #day.k
    for _, kill in ipairs(day.k) do
        demoRepeat = demoRepeat or demoNames[kill.n] ~= nil
        demoNames[kill.n] = true
    end
end
check(demoKills > 1 and not demoRepeat, "and bosses with names, from the dungeons they were in, each visit going on from the last")
do -- the samples' days are told from their evenings, so both agree
    local demoGroups, miraTime = 0, 0
    for _, run in ipairs(FamulusDB.groups) do
        if run.demo then
            demoGroups = demoGroups + 1
            local seen = run.who["Player-0-FAMDEMO01"]
            miraTime = miraTime + (seen and seen.l - seen.f or 0)
        end
    end
    check(demoGroups == 11 and miraTime == demoMira.seconds and miraTime == demoSum, "the samples have their evenings, and the days add up to them")
end

do -- the search: a person by their own row, no more rows of people than the list shows, and no books
    for index = 1, 70 do
        FamulusDB.fellows["Player-9-PROBE" .. index] = { name = "Probe Person" .. index, last = time() - index,
            first = time() - 86400, times = 1, seconds = 60, bosses = 0 }
    end
    ns:Fire("FELLOWS_CHANGED")
    mock.Advance(0.1)
    local function people()
        local count = 0
        for _, row in ipairs(visibleRows()) do
            count = count + (row.item.kind == "fellow" and 1 or 0)
        end
        return count
    end
    window.search.edit:SetText("probe person")
    check(people() == 60 and window.area.desc:GetText():find("70", 1, true) ~= nil,
        "the search shows as many people as the list does and counts the rest: " .. people() .. " / " .. window.area.desc:GetText())
    window.search.edit:SetText("campfire")
    check(people() == 0, "a person is found by their own row, not by the name of the page (got " .. people() .. ")")
    local learned, learn = 0, ns.ChronicleService.LearnClasses
    ns.ChronicleService.LearnClasses = function(...)
        learned = learned + 1
        return learn(...)
    end
    window.search.edit:SetText("zzzz")
    ns.ChronicleService.LearnClasses = learn
    check(ns:IsCategoryEnabled("chronicle") and learned == 0, "the search builds none of the chronicle's books (got " .. learned .. ")")
    window.search.edit:SetText("")
    for index = 1, 70 do
        FamulusDB.fellows["Player-9-PROBE" .. index] = nil
    end
    ns:Fire("FELLOWS_CHANGED")
    mock.Advance(0.1)
end

-- The chronicle's tab "Groups": every group as a book, the week beside it.
mock.Click(navButton("Campfire"))
mock.Advance(0.1)
check(pageTab("Fellows") and not pageTab("Readiness") and pageTab("Nearby") and not pageTab("Groups") and pageTab("Settings").gear:IsShown(),
    "Campfire contains only Nearby and Fellows")
mock.Click(navButton("Chronicle"))
mock.Advance(0.1)
check(pageTab("Friends") and pageTab("Groups"), "the groups are the chronicle's, after its friends")
do -- (the cards, the book and the rail of one drawing share what they read)
    local read, readGroups = 0, Fellows.Groups
    Fellows.Groups = function(...)
        read = read + 1
        return readGroups(...)
    end
    mock.Click(pageTab("Groups"))
    Fellows.Groups = readGroups
    check(read == 1, "one drawing of the groups reads them once (got " .. read .. ")")
end
mock.Advance(0.1)
do
    local found = {}
    for _, event in ipairs(bookFrames("story")) do
        found[event.story.title] = event
    end
    local heads = {}
    for _, head in ipairs(bookFrames("chapter")) do
        heads[head.chapter.title] = head
    end
    local uldaman = heads["Uldaman and Tanaris"]
    local part = uldaman and uldaman.parts[ns.UI.GroupHead]
    check(uldaman and uldaman.chapter.small == "19:05 – 23:10" and uldaman.chapter.sub == "4 h 5 min  ·  3 bosses",
        "a chapter per group: when, where, how long, and the bosses as a number: "
            .. tostring(uldaman and uldaman.chapter.small) .. " / " .. tostring(uldaman and uldaman.chapter.sub))
    check(part and part:IsShown() and part.peopleCount == 3 and part.people[1].name:GetText() == "Mira"
        and part.people[2].name:GetText() == "Borin" and part.people[2].note:GetText() == "until 22:40"
        and not part.people[1].note:IsShown() and part.people[1]:IsShown(),
        "below the heading who was there, the earliest first; who left early says when")
    check(part and part.again:IsShown() and part.again:GetText() == "Again with Mira and Borin  ·  6 times in 30 days",
        "and whether the same people came together again: " .. tostring(part and part.again:GetText()))
    check(part and not part.note:IsShown(), "without the chronicle's bosses, no line of them")
    local first = heads["Westfall"]
    check(first and not first.parts[ns.UI.GroupHead].again:IsShown(), "the first time together says nothing of again")
    local met = found["Met Lysa"]
    check(met and met.crest and met.crest:IsShown() and not met.picture:IsShown() and met.story.detail == "in Uldaman, at level 31"
        and met.story.onClick, "a person met: their crest, where and at which level; a click leads to your story")
    check(found["You and Borin are now trusted"] and found["You and Borin are now trusted"].story.big
        and found["You and Lysa are now acquainted"] and not found["You and Lysa are now acquainted"].story.big,
        "a new bond tier is told, from Trusted on as a milestone")
    check(not found["Archaedas defeated"], "a boss without a clear is no card of its own")

    -- The chronicle's clear, bosses and deaths within the group's time.
    local from, finish
    for _, run in ipairs(FamulusDB.groups) do
        if run.demo and run.z[1] == "Uldaman" and run.z[2] == "Tanaris" then
            from, finish = run.f, run.l
        end
    end
    local added = {
        { "boss", { name = "Revelosh", zone = "Uldaman", t = from + 600 } },
        { "death", { zone = "Uldaman", t = from + 900 } },
        { "death", { zone = "Uldaman", t = from + 1200 } },
        { "boss", { name = "Archaedas", zone = "Uldaman", instance = "Uldaman", map = 70, firstEver = 1, t = from + 3600 } },
        { "boss", { name = "Revelosh", zone = "Uldaman", t = from + 5400 } }, -- a second run, not cleared
        { "boss", { name = "Gahz'rilla", zone = "Tanaris", t = from + 7200 } },
        { "boss", { name = "Hogger", zone = "Elwynn Forest", t = finish + 600 } }, -- after the group
        { "death", { zone = "Uldaman", who = "Mira", t = from + 1000 } }, -- a friend's own
    }
    for _, each in ipairs(added) do
        ns.ChronicleService.Add(each[1], each[2])
    end
    mock.Advance(0.1)
    found, heads = {}, {}
    for _, event in ipairs(bookFrames("story")) do
        found[event.story.title] = event
    end
    for _, head in ipairs(bookFrames("chapter")) do
        heads[head.chapter.title] = head
    end
    uldaman = heads["Uldaman and Tanaris"]
    part = uldaman and uldaman.parts[ns.UI.GroupHead]
    local clear = found["Uldaman cleared"]
    check(clear and clear.story.big and clear.story.texture == ns.UI.InstanceIcon(70) and clear.story.texture ~= nil
        and clear.photo:IsShown() and clear.story.when == nil
        and clear.story.detail == ns.FormatTime(from + 3600) .. "\nRevelosh  •  Archaedas",
        "a clear is a milestone card of its own, never \"for the first time\", with the instance's icon, its time, "
            .. "and the bosses of its own run: "
            .. tostring(clear and clear.story.detail))
    check(clear and clear.card:GetWidth() == 400 and clear.onLeft == nil and not clear.dot:IsShown() and not clear.tick:IsShown()
        and clear.card.mockPoint[4] == (window.book.width - 400) / 2, "it stands alone in the middle of the line")
    met = found["Met Lysa"]
    check(clear and met and met.onLeft ~= nil and (met.top >= clear.top + clear.cardHeight or met.top + met.cardHeight <= clear.top),
        "the other cards stay on their sides, above or below it, never beside it")
    check(uldaman and uldaman.chapter.sub == "4 h 5 min  ·  4 bosses  ·  2 deaths",
        "the head counts the bosses and the player's own deaths meanwhile: " .. tostring(uldaman and uldaman.chapter.sub))
    check(part and part.note:IsShown() and part.note:GetText() == "Uldaman: Revelosh\nTanaris: Gahz'rilla",
        "bosses outside a clear, a run without one included, are named below the heading: " .. tostring(part and part.note:GetText()))
    local entries = FamulusDB.chronicle.entries
    for _, each in ipairs(added) do
        for index = #entries, 1, -1 do
            if entries[index] == each[2] then
                table.remove(entries, index)
            end
        end
    end
    ns:Fire("CHRONICLE_CHANGED")
    mock.Advance(0.1)
end
check(window.book.width == 600 and window.railScroll:IsShown() and window.railDivider:IsShown() and railCard("stats") and railCard("group") and railCard("people"),
    "beside the book a rail: the week, the most frequent group, the most time together")
check(railCard("stats").spec.stats[1].wide and railCard("stats").spec.stats[1].label == "in groups"
    and railCard("stats").cells[2]:GetWidth() < railCard("stats").cells[1]:GetWidth(), "the time in groups stands alone in its row")
check(railCard("group").spec.names == "Mira and Borin" and railCard("group").spec.note == "4×" and railCard("group").crests[2]:IsShown()
    and railCard("group").names:GetText() == "Mira and Borin", "the group that came together most often this week, with their crests")
check(railCard("people").spec.people[1].name == "Mira Stormfeather" and railCard("people").spec.people[1].level == "12 h 50 min"
    and railCard("people").rows[1].level:IsShown(), "and with whom you spent the most time")
mock.Click(railCard("people").rows[1])
mock.Advance(0.1)
check(overview.card:IsShown() and overview.card.name:GetText() == "Mira Stormfeather" and window.tabs.back:IsShown(),
    "a click on a person leads to your story")
mock.Click(window.tabs.back)
mock.Advance(0.1)
Fellows.Forget("Player-0-FAMDEMO03")
local lysaLeft = false
for _, run in ipairs(FamulusDB.groups) do
    lysaLeft = lysaLeft or (run.who and run.who["Player-0-FAMDEMO03"] ~= nil)
end
check(not lysaLeft, "forgetting someone takes them out of the groups too")
SlashCmdList.FAMULUS("fellows demo clear")
check(Fellows.Count() == realFellows and FamulusDB.fellows["Player-1-TOM"] ~= nil, "/fam fellows demo clear removes only them")
local demoLeft = false
for _, run in ipairs(FamulusDB.groups) do
    demoLeft = demoLeft or run.demo == true
end
check(not demoLeft, "and their evenings")
do -- no group at all: the tab "Groups" says how to begin
    local keptGroups = FamulusDB.groups
    FamulusDB.groups = nil
    mock.Click(navButton("Chronicle"))
    mock.Click(pageTab("Groups"))
    mock.Advance(0.1)
    check(#visibleRows() == 1 and visibleRows()[1].label:GetText() == "No groups yet" and not window.railScroll:IsShown() and not window.railDivider:IsShown(),
        "without any group, the tab says how to begin, without a rail")
    FamulusDB.groups = keptGroups
    mock.Click(navButton("Campfire"))
    mock.Click(pageTab("Fellows"))
end
do -- the campfire's main switch off: the chronicle's groups say so and lead to its switch
    ns:SetOption("categories", "campfire", false)
    mock.Click(navButton("Chronicle"))
    mock.Click(pageTab("Groups"))
    mock.Advance(0.1)
    check(window.offNotice:IsShown() and window.offNotice.text:GetText() == "Campfire is switched off."
        and not window.railScroll:IsShown() and not window.railDivider:IsShown(), "with the campfire off, the groups name it, not the chronicle")
    mock.Click(window.offNotice.button)
    mock.Advance(0.1)
    check(navButton("Campfire").selected and pageTab("Settings").selected, "and the button opens the campfire's settings")
    mock.Click(navButton("Chronicle"))
    mock.Click(pageTab("Everyone"))
    mock.Advance(0.1)
    check(not window.offNotice:IsShown(), "the chronicle's own tabs stay on")
    ns:SetOption("categories", "campfire", true)
    mock.Click(navButton("Campfire"))
    mock.Click(pageTab("Fellows"))
end

-- The samples speak the addon's language, not the client's (a German client
-- set to English gets English samples, for screenshots of the English window),
-- and every set names the same people.
mock.state.locale = "deDE"
for _, code in ipairs(ns:GetLocaleCodes()) do
    ns:SetOption("general", "language", code)
    local mira = Chronicle.SamplePeople()
    local case = ({ enUS = { "Mira Stormfeather", "Badlands" }, deDE = { "Mira Sturmfeder", "Ödland" } })[code] or { mira }
    SlashCmdList.FAMULUS("chronicle demo")
    SlashCmdList.FAMULUS("fellows demo")
    local zoneSeen, sameFolk = case[2] == nil, true
    for _, entry in ipairs(Chronicle.Entries()) do
        zoneSeen = zoneSeen or (entry.demo and entry.zone == case[2])
        if entry.demo and entry.who then
            sameFolk = sameFolk and Fellows.Find(entry.who) ~= nil
        end
    end
    check(ns:GetLocaleCode() == code and mira == case[1] and (code == "enUS" or mira ~= "Mira Stormfeather")
        and Chronicle.SampleClass(mira) == "MAGE" and Chronicle.Stats(mira) ~= nil and zoneSeen and sameFolk
        and FamulusDB.fellows["Player-0-FAMDEMO01"].name == mira,
        "sample data in " .. code .. " on a German client, the chronicle's friends among the fellows: " .. mira)
    SlashCmdList.FAMULUS("chronicle demo clear")
    SlashCmdList.FAMULUS("fellows demo clear")
end
FamulusDB.chronicle.stats = nil
mock.state.locale = nil
ns:SetOption("general", "language", "auto")
check(ns:GetLocaleCode() == "enUS", "back to the client's language")
mock.Click(navButton("Aliases"))
SlashCmdList.FAMULUS("")
FamulusDB.fellows = nil
time = realTime
setState(stateBeforeFellows)

---------------------------------------------------------------------------
section("Nearby")
---------------------------------------------------------------------------

do
    local Nearby = ns.NearbyService
    local nearby = ns.features.nearbyFriends
    local Feed = ns.UI.Feed
    local stateBefore = mock.state
    local eventsBefore, timersBefore = ns:CountRegisteredEvents(), mock.ActiveTimers()
    Feed.Clear()
    setState({
        zone = "Tanaris",
        level = 40,
        friends = {
            { name = "Mira Sturmfeder", guid = "Player-1-MIRA", connected = true, level = 41, area = "Tanaris", className = "Mage" },
            { name = "Lysa Morgentau", guid = "Player-1-LYSA", connected = true, level = 38, area = "Feralas", className = "Priest" },
            { name = "Old Friend", guid = "Player-1-OLD", connected = false, level = 0 },
        },
        guild = {
            { name = "Kael Dornhain-Realm", guid = "Player-1-KAEL", online = true, level = 42, zone = "Tanaris", class = "ROGUE" },
            { name = "Mel Mobil", guid = "Player-1-MEL", online = true, mobile = true, level = 30, zone = "Tanaris" },
            { name = "Me Myself", guid = "Player-1-SELF", online = true, level = 40, zone = "Tanaris" },
            { name = "Hagen Steinfaust", guid = "Player-1-HAGEN", online = true, level = 60, zone = "Ironforge", class = "WARRIOR" },
            { name = "Ena Silberquell", guid = "Player-1-ENA", online = true, level = 36, zone = "Desolace", class = "MAGE" },
        },
        bnFriends = {
            { battleTag = "Bo#1", games = { { characterName = "Borin Eisenbart", playerGuid = "Player-1-BORIN", areaName = "Desolace",
                characterLevel = 39, className = "Warrior" } } },
            { battleTag = "Mi#2", games = { { characterName = "Mira Sturmfeder", playerGuid = "Player-1-MIRA", areaName = "Tanaris (DE)",
                characterLevel = 41, className = "Mage" } } },
            { battleTag = "Re#3", games = { { characterName = "Other Game", playerGuid = "Player-1-OTHER", areaName = "Tanaris", wowProjectID = 1 } } },
            { battleTag = "Pv#4", games = { { characterName = "Rhea Dunkelhain", playerGuid = "Player-2-RHEA", areaName = "Tanaris",
                characterLevel = 40, className = "Hunter", mode = "PvP" } } },
            { battleTag = "Ho#5", games = { { characterName = "Grosh Steinhauer", playerGuid = "Player-1-GROSH", areaName = "Tanaris",
                characterLevel = 40, className = "Shaman", factionName = "Horde" } } },
        },
    })

    local function find(people, name)
        for _, person in ipairs(people) do
            if person.name == name then
                return person
            end
        end
    end
    local people, here, level = Nearby.People(true)
    check(#people == 8 and here == "Tanaris" and level == 40,
        "online friends, guild and Battle.net friends in this game; the player's zone and level (got " .. #people .. ")")
    check(not find(people, "Old Friend") and not find(people, "Mel Mobil") and not find(people, "Me Myself") and not find(people, "Other Game"),
        "not: whoever is offline, on the mobile app, the player, someone in another game")
    local mira, kael, borin = find(people, "Mira Sturmfeder"), find(people, "Kael Dornhain"), find(people, "Borin Eisenbart")
    check(mira.from == "friend" and mira.zone == "Tanaris" and mira.level == 41 and mira.class == "MAGE",
        "someone on two lists counts once; the zone in the player's language beats Battle.net's")
    check(kael.from == "guild" and kael.full == "Kael Dornhain-Realm" and kael.class == "ROGUE" and kael.level == 42,
        "a guild member: the name without the realm, the full one kept for a whisper")
    check(borin.from == "battlenet" and borin.zone == "Desolace" and borin.class == "WARRIOR" and borin.level == 39,
        "a Battle.net friend in this game: zone, level and class from Battle.net")
    check(#Nearby.People(false) == 5 and not find(Nearby.People(false), "Kael Dornhain"), "without the guild only friends count")
    do -- (the roster may name no GUID; UnitName gives first name and surname apart)
        local own = mock.state.guild[3]
        own.guid = nil
        mock.state.units = { player = { name = "Me", surname = "Myself" } }
        check(own.name == "Me Myself" and #Nearby.People(true) == 8 and not find(Nearby.People(true), "Me Myself"),
            "the player is left out by their full name too, where the roster names no GUID")
        own.guid, mock.state.units = "Player-1-SELF", nil
    end
    check(find(people, "Rhea Dunkelhain").out == "Realm PvP" and find(people, "Rhea Dunkelhain").bnet == "|Kq4|k"
        and find(people, "Grosh Steinhauer").out == "Horde" and not mira.out and not borin.out and not kael.out,
        "a Battle.net friend in another mode or of the other faction is out of reach")
    check(find(people, "Rhea Dunkelhain").mode == "PvP" and not find(people, "Rhea Dunkelhain").faction
        and find(people, "Grosh Steinhauer").faction == "Horde" and not find(people, "Grosh Steinhauer").mode,
        "the mode from the rich presence against the player's own, the faction apart")
    check(borin.bnet == "|Kq1|k" and not mira.bnet and not kael.bnet,
        "the Battle.net account of whoever was met on Battle.net first, for the whisper")
    check(Nearby.Mode("Forever - RP-PvP - Stranglethorn Vale") == "RP-PvP" and Nearby.Mode("Forever - Normal - Hillsbrad - Foothills") == "Normal"
        and Nearby.Mode("Tanaris") == nil and Nearby.Mode("Forever - Tanaris") == nil and Nearby.Mode(nil) == nil,
        "the mode is the middle of at least three parts")
    mock.state.bnFriends[5].games[1].mode = "PvP"
    check(find(Nearby.People(true), "Grosh Steinhauer").out == "Realm PvP  ·  Horde", "another mode and the other faction: both")
    mock.state.bnFriends[5].games[1].mode = nil
    mock.state.noOwnGame = true
    check(find(Nearby.People(true), "Rhea Dunkelhain").out == "Realm PvP",
        "without the player's own game account the mode comes from a Battle.net friend also on the friends list")
    mock.state.bnFriends[2].games[1].mode = "PvP"
    check(find(Nearby.People(true), "Borin Eisenbart").out == "Realm Normal" and not find(Nearby.People(true), "Rhea Dunkelhain").out,
        "that friend's mode is the player's")
    mock.state.bnFriends[2].games[1].mode = nil
    mock.state.bnFriends[2].games[1].playerGuid = "Player-2-MIRA"
    check(not find(Nearby.People(true), "Rhea Dunkelhain").out and find(Nearby.People(true), "Grosh Steinhauer").out == "Horde",
        "the same name with another GUID is someone else; without the player's own mode only the faction counts")
    mock.state.bnFriends[2].games[1].playerGuid = "Player-1-MIRA"
    mock.state.noOwnGame = nil
    mock.state.instanceType = "party"
    check(Nearby.Quiet(true) == "instance", "in a dungeon nobody is told about")
    mock.state.instanceType, mock.state.resting = nil, true
    check(Nearby.Quiet(false) == "rest" and Nearby.Quiet(true) == nil, "nor in a city or an inn, unless asked for")
    mock.state.resting = nil

    -- Switched on: who is here already comes on one card.
    check(not nearby.enabled and ns:CountRegisteredEvents() == eventsBefore, "off from the start: it listens to the game")
    mock.reset()
    enable("nearbyFriends")
    check(nearby.enabled and nearby.events.FRIENDLIST_UPDATE and nearby.events.GUILD_ROSTER_UPDATE and nearby.events.BN_FRIEND_INFO_CHANGED
        and nearby.events.ZONE_CHANGED_NEW_AREA and mock.ActiveTimers() > timersBefore, "switched on, it listens to the lists and the zone")
    check(mock.count("C_FriendList.ShowFriends") == 1 and mock.count("C_GuildInfo.GuildRoster") == 1, "and asks for fresh lists")
    check(#Feed.Shown() == 0, "the card waits a moment for the lists")
    mock.Advance(3.5)
    local card = Feed.Shown()[1]
    check(#Feed.Shown() == 1 and card.head:GetText() == "Kael and Mira" and card.title:GetText() == "Also in Tanaris"
        and card.detail:GetText() == "Level 42 and 41" and card.headDot:IsShown() and card.headDot.glow:IsShown(),
        "whoever is here already comes on one card, not who is out of reach: " .. tostring(card and card.title:GetText()))
    check(card.pair and card.pair[1]:IsShown() and card.pair[2]:IsShown() and not card.crest:IsShown() and not (card.solo and card.solo:IsShown()),
        "two people, two crests instead of a picture")
    do -- The card's action opens a whisper; for two, a menu of their names.
        local whisper = card.actionButtons[1]
        check(whisper:IsShown() and whisper.reactionIcon == "chat" and not whisper.lit and not card.react:IsShown(),
            "a whisper as the card's action, at the end: neither has Famulus, so no offer of a group")
        whisper.scripts.OnClick(whisper, "LeftButton")
        local menu = ns.UI.menu
        check(menu:IsVisible() and menu.owner:GetParent() == UIParent and menu.title:GetText() == "Whisper"
            and menu.rows[1].text:GetText() == "Kael Dornhain" and menu.rows[2].text:GetText() == "Mira Sturmfeder"
            and mock.count("ChatFrameUtil.SendTell") == 0, "two names in a detached menu, no whisper yet")
        mock.Click(menu.rows[1])
        check(mock.count("ChatFrameUtil.SendTell") == 1 and mock.calls[#mock.calls][2] == "Kael Dornhain-Realm" and not card.closing,
            "a name picked opens the whisper, realm and all; the card stays")
    end
    check(mock.count("PlaySoundFile") == 1, "with the live feed's sound")
    mock.Advance(10)
    check(#Feed.Shown() == 0, "and it goes like the live feed's cards")

    -- Someone only flies over: gone again before they stayed.
    mock.state.friends[2].area = "Tanaris"
    mock.Fire("FRIENDLIST_UPDATE")
    mock.Advance(40)
    check(#Feed.Shown() == 0, "someone who came is not told at once: they may only be passing over")
    mock.state.friends[2].area = "Un'Goro Crater"
    mock.Fire("FRIENDLIST_UPDATE")
    mock.Advance(60)
    check(#Feed.Shown() == 0, "a flight over the player's zone brings no card")

    -- Someone arrives and stays.
    mock.state.friends[2].area = "Tanaris"
    mock.Fire("FRIENDLIST_UPDATE")
    mock.Advance(3.1)
    check(#Feed.Shown() == 0, "someone who arrives comes only once they stayed")
    mock.Advance(88)
    check(#Feed.Shown() == 0, "not before they stayed a while")
    mock.Advance(1 + 1.1 + 2)
    card = Feed.Shown()[1]
    check(card and card.head:GetText() == "Lysa" and card.title:GetText() == "Now in Tanaris too"
        and card.detail:GetText() == "Level 38  ·  " .. ns.UI.Colored("classPRIEST", "Priest") .. "  ·  Friends list"
        and card.solo:IsShown() and not card.pair[1]:IsShown() and not card.crest:IsShown(),
        "someone arrives: a card of their own with one crest: " .. tostring(card and card.title:GetText()))
    card.actionButtons[1].scripts.OnClick(card.actionButtons[1], "LeftButton")
    check(mock.count("ChatFrameUtil.SendTell") == 2 and mock.calls[#mock.calls][2] == "Lysa Morgentau", "one on the card: the action whispers them")
    mock.reset() -- (the tab's whisper below is counted from here)
    Feed.Clear()
    mock.state.friends[2].area = "Feralas"
    mock.Fire("FRIENDLIST_UPDATE")
    mock.Advance(1.1)
    mock.state.friends[2].area = "Tanaris"
    mock.Fire("FRIENDLIST_UPDATE")
    mock.Advance(3.5)
    check(#Feed.Shown() == 0, "back again soon after: no second card for the same person in the same zone")

    -- Cities and inns, and the group.
    mock.state.resting = true
    mock.state.bnFriends[1].games[1].areaName = "Tanaris"
    mock.Fire("BN_FRIEND_INFO_CHANGED", 1)
    mock.Advance(3.5)
    check(#Feed.Shown() == 0, "in a city or an inn no card comes")
    ns:SetOption("nearbyFriends", "cities", true)
    mock.state.guild[4].zone = "Tanaris"
    mock.Fire("GUILD_ROSTER_UPDATE")
    mock.Advance(93.5)
    card = Feed.Shown()[1]
    check(card and card.head:GetText() == "Hagen" and card.title:GetText() == "Now in Tanaris too"
        and card.detail:GetText() == "Level 60  ·  " .. ns.UI.Colored("classWARRIOR", "Warrior") .. "  ·  Guild",
        "asked for, cards come there too: " .. tostring(card and card.detail:GetText()))
    ns:SetOption("nearbyFriends", "cities", false)
    mock.state.resting = nil
    Feed.Clear()
    mock.state.group = { members = { { name = "Tom", surname = "Hartwig", guid = "Player-1-TOM", level = 40, class = "PRIEST" } } }
    mock.state.friends[4] = { name = "Tom Hartwig", guid = "Player-1-TOM", connected = true, level = 40, area = "Tanaris", className = "Priest" }
    mock.Fire("FRIENDLIST_UPDATE")
    mock.Advance(3.5)
    check(#Feed.Shown() == 0, "nobody in the player's group gets a card")
    mock.state.group = nil
    mock.Fire("FRIENDLIST_UPDATE")
    mock.Advance(3.5)
    check(#Feed.Shown() == 0, "nor when they leave it: they were here all along")
    mock.Fire("ZONE_CHANGED_NEW_AREA")
    mock.Advance(3.5)
    check(#Feed.Shown() == 0, "the zone event within the same zone is no arrival (a boat leaving the harbour)")

    -- The player moves on, by foot and by air.
    mock.state.zone = "Desolace"
    mock.Fire("ZONE_CHANGED_NEW_AREA")
    mock.Advance(3.5)
    card = Feed.Shown()[1]
    check(card and card.head:GetText() == "Ena" and card.title:GetText() == "Also in Desolace"
        and card.detail:GetText() == "Level 36  ·  " .. ns.UI.Colored("classMAGE", "Mage") .. "  ·  Guild" and card.solo:IsShown(),
        "the player arrives: whoever is there already: " .. tostring(card and card.title:GetText()))
    Feed.Clear()
    mock.state.friends[5] = { name = "Selina Abendrot", guid = "Player-1-SELINA", connected = true, level = 23, area = "Feralas", className = "Rogue" }
    mock.state.onTaxi, mock.state.zone = true, "Feralas"
    mock.Fire("ZONE_CHANGED_NEW_AREA")
    mock.Advance(3.5)
    check(#Feed.Shown() == 0, "in flight nothing is told")
    mock.state.onTaxi = nil
    mock.Fire("PLAYER_CONTROL_GAINED")
    mock.Advance(4.5)
    card = Feed.Shown()[1]
    check(card and card.head:GetText() == "Selina" and card.title:GetText() == "Also in Feralas",
        "landing is arriving: " .. tostring(card and card.title:GetText()))
    Feed.Clear()
    mock.Fire("PLAYER_CONTROL_GAINED")
    mock.Advance(4.5)
    check(#Feed.Shown() == 0, "control back after a stun is no landing")

    -- After a /reload the lists are only taken note of.
    mock.Fire("PLAYER_ENTERING_WORLD", false, true)
    mock.state.friends[6] = { name = "Jorek Tannwind", guid = "Player-1-JOREK", connected = true, level = 24, area = "Feralas", className = "Warrior" }
    mock.Fire("FRIENDLIST_UPDATE")
    mock.Advance(3.5)
    check(#Feed.Shown() == 0, "right after a /reload nobody is announced")

    -- The tab.
    setState({
        zone = "Tanaris",
        level = 40,
        friends = {
            { name = "Mira Sturmfeder", guid = "Player-1-MIRA", connected = true, level = 41, area = "Tanaris", className = "Mage" },
            { name = "Lysa Morgentau", guid = "Player-1-LYSA", connected = true, level = 38, area = "Feralas", className = "Priest" },
        },
        guild = {
            { name = "Kael Dornhain-Realm", guid = "Player-1-KAEL", online = true, level = 42, zone = "Tanaris", class = "ROGUE" },
            { name = "Hagen Steinfaust", guid = "Player-1-HAGEN", online = true, level = 60, zone = "Ironforge", class = "WARRIOR" },
        },
        bnFriends = {
            { battleTag = "Bo#1", games = { { characterName = "Borin Eisenbart", playerGuid = "Player-1-BORIN", areaName = "Desolace",
                characterLevel = 39, className = "Warrior" } } },
            { battleTag = "Pv#2", games = { { characterName = "Rhea Dunkelhain", playerGuid = "Player-2-RHEA", areaName = "Tanaris",
                characterLevel = 40, className = "Rogue", mode = "PvP" } } },
            { battleTag = "Ho#3", games = { { characterName = "Grosh Steinhauer", playerGuid = "Player-1-GROSH", areaName = "Tanaris",
                characterLevel = 40, className = "Warrior", factionName = "Horde" } } },
        },
    })
    FamulusDB.fellows = { ["Player-1-MIRA"] = { name = "Mira Sturmfeder", level = 41, class = "MAGE", first = time() - 86400, last = time() - 3600,
        times = 4, seconds = 40000, bosses = 2 } }
    Aliases.Set("Kael Dornhain", "Kiki")
    SlashCmdList.FAMULUS("")
    mock.Click(navButton("Campfire"))
    mock.Click(pageTab("Nearby"))
    mock.Advance(0.1)
    local list = window.nearby
    do
        local track = window.scroll.track
        local right = window:GetWidth() + window.scroll.mockPoint[4]
        local edge = window.railDivider
        check(edge:IsShown() and edge:GetWidth() == ns.UI.Pixel(window)
            and edge.mockPoint[4] > right + track.mockPoint[4] + track:GetWidth()
            and edge.mockPoint[4] < right + ns.UI.Options.RAIL_GAP,
            "the nearby hairline clears the main scroll target and stays inside the gap")
    end
    check(list and list:IsShown() and window.railScroll:IsShown() and list:GetWidth() == 600,
        "the tab: the list, the zones beside it")
    local sections = list.sections
    check(sections[1].title:GetText() == "Here in Tanaris  ·  2" and sections[2].title:GetText() == "Similar level  ·  2  ·  up to 5 levels apart"
        and sections[3].title:GetText() == "Also online  ·  1" and sections[4].title:GetText() == "Out of reach  ·  2  ·  other realm or faction",
        "here, then a similar level, then everyone else, and last who is out of reach: " .. sections[1].title:GetText())
    local rows = list.rows
    check(sections[1].title.mockPoint[5] == -(ns.UI.controlHeight - sections[1].title:GetStringHeight()) / 2
        and sections[1].title:GetWidth() + 2 * (ns.UI.controlHeight + ns.UI.space.action) == list:GetWidth(),
        "the first nearby heading is centered beside the view actions and reserves their width")
    ;(function()
        local model = list.model
        list:SetModel({ sections = { { title = "Nearby", people = { { name = "Mira Sturmfeder" } } } } }, list:GetWidth())
        check(rows[1].name.mockPoint[2] == rows[1].crest and rows[1].name.mockPoint[3] == "RIGHT"
            and rows[1].name.mockPoint[5] == rows[1].name:GetStringHeight() / 2,
            "a name without details is centred on the Nearby crest")
        local person = { name = "Mira Sturmfeder", sub = string.rep("Guild ", 14), place = string.rep("Stormwind ", 8) }
        local sample = { sections = { { title = "Nearby", people = { person } } } }
        list:SetModel(sample, list:GetWidth())
        local row, free = rows[1], rows[1].place:GetWidth()
        person.tier = 3
        list:SetModel(sample, list:GetWidth())
        check(row.place:GetWidth() + row.badge:GetWidth() + ns.UI.space.action == free and row:GetHeight() >= row.sub:GetStringHeight() + 14,
            "a nearby zone reclaims absent badges and long details stay inside the row")
        row.sub.mockTruncated, row.place.mockTruncated = true, true
        row.scripts.OnEnter(row)
        mock.Advance(0.2)
        check(ns.UI.tip.text:GetText() == person.sub and ns.UI.tip.note:GetText() == person.place,
            "one hover reveals both clipped labels in full")
        row.scripts.OnLeave(row)
        row.sub.mockTruncated, row.place.mockTruncated = nil, nil
        list:SetModel(model, list:GetWidth())
        for _, row in ipairs(rows) do
            check(row.name.mockPoint[2] == row.crest and row.name.mockPoint[3] == "RIGHT"
                and row.name.mockPoint[5] * 2 == row.name:GetStringHeight() - row.sub.mockPoint[5] + row.sub:GetStringHeight(),
                "the name and details are centred together in each Nearby section")
        end
    end)()
    check(rows[1].name:GetText() == "Mira Sturmfeder" and rows[1].sub:GetText() == ns.UI.Colored("classMAGE", "Mage") .. "  ·  Friends list" and rows[1].level:GetText() == "41"
        and rows[1].diff:GetText() == "+1" and rows[1].place:GetText() == "Tanaris" and rows[1].badge:IsShown()
        and rows[1].badge.text:GetText() == "Trusted", "a fellow first, with the bond")
    check(rows[2].name:GetText() == "Kiki" and rows[2].sub:GetText() == "Kael Dornhain  ·  " .. ns.UI.Colored("classROGUE", "Rogue") .. "  ·  Guild" and not rows[2].badge:IsShown(),
        "under an alias the name stands below it; no bond without a group together")
    check(rows[3].name:GetText() == "Borin Eisenbart" and rows[3].place:GetText() == "Desolace" and rows[4].name:GetText() == "Lysa Morgentau"
        and rows[4].diff:GetText() == "−2" and rows[5].name:GetText() == "Hagen Steinfaust", "the nearest level first")
    check(rows[7].name:GetText() == "Rhea Dunkelhain" and rows[7].sub:GetText() == ns.UI.Colored("classROGUE", "Rogue") .. "  ·  Realm PvP"
        and rows[7].place:GetText() == "Tanaris" and rows[7]:GetAlpha() < 1 and rows[1]:GetAlpha() == 1,
        "out of reach: the realm instead of the list, the zone not in the accent, faint: " .. tostring(rows[7].sub:GetText()))
    check(rows[6].name:GetText() == "Grosh Steinhauer" and rows[6].sub:GetText() == ns.UI.Colored("classWARRIOR", "Warrior") .. "  ·  "
        .. ns.UI.Colored("factionHorde", "Horde") and ns.UI.Colored("factionHorde", "Horde") == "|cffc7837fHorde|r",
        "the other faction in its colour: " .. tostring(rows[6].sub:GetText()))
    check(not rows[1].famulus:IsShown() and not rows[2].famulus:IsShown(), "without sharing nothing is known: no column")
    do -- with sharing, the logo before the whisper: lit for whose Famulus answered, grey for the rest
        local real = { ns.features.sharing.Famulus, ns.features.sharing.enabled } -- (one local: this function is at Lua's 200)
        ns.features.sharing.enabled = true
        ns.features.sharing.Famulus = function(name)
            if string.find(name, "^Kael") then
                return true, "0.6.0"
            elseif string.find(name, "^Lysa") then
                return true, nil
            end
            return false
        end
        mock.Click(pageTab("Nearby"))
        mock.Advance(0.1)
        rows[2].famulus.scripts.OnEnter(rows[2].famulus)
        check(rows[2].famulus:IsShown() and ns.UI.tip.text:GetText() == "Uses v0.6.0" and not ns.UI.tip.note:IsShown()
            and not rows[2].famulus.logo.desaturated and rows[4].famulus.tip == "Uses Famulus"
            and rows[2].famulus.mockPoint[2] == rows[2].whisper and rows[2].famulus.mockPoint[3] == "LEFT",
            "lit before the whisper, the release in its tooltip: " .. tostring(ns.UI.tip.text:GetText()))
        rows[2].famulus.scripts.OnLeave(rows[2].famulus)
        rows[1].famulus.scripts.OnEnter(rows[1].famulus)
        check(rows[1].famulus:IsShown() and rows[1].famulus.logo.desaturated and rows[1].famulus.logo:GetAlpha() < 1
            and ns.UI.tip.text:GetText() == "Not sharing, or doesn't use Famulus yet" and not ns.UI.tip.note:IsShown(),
            "grey for who did not answer, one honest line: " .. tostring(ns.UI.tip.text:GetText()))
        rows[1].famulus.scripts.OnLeave(rows[1].famulus)
        check(not rows[7].famulus:IsShown(), "nothing for someone out of reach: no message reaches them")
        ns.features.sharing.Famulus, ns.features.sharing.enabled = real[1], real[2]
        mock.Click(pageTab("Nearby"))
        mock.Advance(0.1)
    end
    local places = window.rail.cards[1].places
    check(rows[2].line.mockPoint[2] == -ns.UI.space.card and rows[2].whisper.mockPoint[2] == -ns.UI.space.card
        and not rows[1].line:IsShown() and rows[2].line:IsShown(),
        "nearby separators align with the action edge and skip the first row")
    check(not list.sections[1].card.shape and window.rail.cards[1].shape:Look().fill.level == 0
        and not places[1].divider:IsShown() and places[2].divider:IsShown(),
        "nearby people and places have transparent lists with separators between zones")
    check(window.rail.cards[1].note:GetText() == "5 online" and places[1].name:GetText() == "Tanaris" and places[1].count:GetText() == "2"
        and places[1].line:GetText() == "Level 41–42" and places[2].count:GetText() == "1", "where your people are: the player's zone first")
    ;(function() -- Nearby can also show tiles
        local views = list.views
        check(views[1]:IsShown() and views[1].lit and not views[2].lit and views[2].tip == "As tiles",
            "the list shows rows; two buttons at its top right switch the view")
        mock.Click(views[2])
        mock.Advance(0.1)
        local tiles = list.tiles
        check(views[2].lit and not rows[1]:IsShown() and tiles[1]:IsShown() and tiles[1].name:GetText() == "Mira Sturmfeder"
            and tiles[1].level:GetText() == "Level 41  +1" and tiles[1].place:GetText() == "Tanaris" and tiles[1].badge:IsShown()
            and tiles[2].name:GetText() == "Kiki" and tiles[2]:GetWidth() == math.floor((600 - 2 * 12) / 3)
            and tiles[3].mockPoint[4] == 0 and tiles[4].mockPoint[4] == 192 + 12 and tiles[7] and tiles[7]:GetAlpha() < 1
            and tiles[2].whisper:IsShown() and tiles[2].whisper.tip == "Whisper",
            "as tiles: each section from the left, name, level and zone, the bond, the whisper, faint who is out of reach")
        mock.Click(views[1])
        mock.Advance(0.1)
        check(rows[1]:IsShown() and not tiles[1]:IsShown(), "and back to rows")
    end)()
    mock.Click(rows[2].whisper)
    check(mock.count("ChatFrameUtil.SendTell") == 1 and mock.calls[#mock.calls][2] == "Kael Dornhain-Realm"
        and rows[2].whisper.tip == "Whisper", "the button opens a whisper, with the realm; its tooltip names it")
    mock.Click(rows[7].whisper)
    check(mock.count("ChatFrameUtil.SendBNetTell") == 1 and mock.calls[#mock.calls][2] == "|Kq2|k", "out of reach, the whisper goes by Battle.net")
    mock.Click(rows[3].whisper)
    check(mock.count("ChatFrameUtil.SendBNetTell") == 2 and mock.calls[#mock.calls][2] == "|Kq1|k" and mock.count("ChatFrameUtil.SendTell") == 1,
        "a Battle.net friend gets a Battle.net whisper, even on the player's realm")
    mock.Click(rows[1])
    mock.Advance(0.1)
    check(window.fellows.card:IsShown() and window.fellows.card.name:GetText() == "Mira Sturmfeder",
        "a click on a fellow opens your story")
    mock.Click(window.tabs.back)
    check(pageTab("Nearby").selected, "a story opened from Nearby goes back there")
    mock.Click(navButton("Readiness"))
    -- (a function of its own: the main chunk is at Lua's 200 locals)
    ;(function() -- Readiness: a plan with replies, filters and friends' cards
        local readiness, sharing = ns.features.readiness, ns.features.sharing
        local real, told = { sharing.enabled, sharing.Tell, sharing.TellAll }, {}
        sharing.enabled = true
        sharing.Tell = function(name, text)
            told[#told + 1] = name .. ":" .. text
            return true
        end
        sharing.TellAll = function(text)
            told[#told + 1] = "all:" .. text
        end
        enable("readiness")
        mock.Advance(0.1)
        local card = window.readiness
        check(card:IsShown() and card.title:GetText() == "What are you up for right now?" and card.primary:IsShown()
            and card.primary.label:GetText() == "Post plan", "switched on, the campfire asks what the player is up for")
        mock.Click(card.primary)
        mock.Advance(0.1)
        window:Hide()
        check(window:IsShown() and not window.prompt:IsShown() and not ns.UI.Options.readinessDraft,
            "Escape leaves an untouched plan without a warning")
        mock.Click(card.primary)
        mock.Advance(0.1)
        card.primary.scripts.OnEnter(card.primary)
        mock.Advance(0.2)
        check(ns.UI.tip:IsVisible() and ns.UI.tip.note:GetText() == ns.L.ui_ready_pick,
            "an incomplete plan explains which choice is missing")
        card.primary.scripts.OnLeave(card.primary)
        check(card.kindChips[6]:IsShown() and card.primary.disabled and not card.title:IsShown(),
            "a click opens the chips: six kinds, nothing to show yet")
        mock.Click(card.kindChips[1])
        mock.Advance(0.1)
        check(card.dungeonChips[1].on and card.dungeonChips[1].label:GetText() == "Any"
            and card.dungeonChips[2].label:GetText() == "Gnomeregan" and card.dungeonChips[2].detail:GetText() == "Level 29–38"
            and not card.dungeonChips[1].detail
            and card.dungeonChips[8]:IsShown() and card.dungeonChips[8].id == 70,
            "dungeon choices include all nearby levels even with the new Forever instances")
        local originalFont, originalAccent = ns:GetOption("general", "font"), ns:GetOption("general", "accent")
        for _, family in ipairs({ "inter", "openSans" }) do
            ns:SetOption("general", "font", family)
            for index, language in ipairs({ "deDE", "esES", "frFR", "itIT", "enUS", "auto" }) do
                ns:SetOption("general", "accent", ns.UI.accents[index] or originalAccent)
                ns:SetOption("general", "language", language)
                mock.Advance(0.1)
                local chip = card.dungeonChips[2]
                local detail = chip.detail
                check(chip.label.font == ns.UI.fonts.medium and detail.font == ns.UI.fonts.regular
                    and card.dungeonChips[1].label.mockPoint[3] == 0
                    and chip:GetHeight() >= chip.label:GetStringHeight() + detail:GetStringHeight() + ns.UI.space.text,
                    family .. " / " .. language .. " centers both single and double labels")
                check(detail:GetText() == ns.L.ui_near_range:format(29, 38) and detail.mockJustifyH == "LEFT"
                    and detail.mockPoint[2] == chip.label and detail.mockPoint[3] == "BOTTOMLEFT"
                    and detail.mockPoint[4] == 0 and detail.mockPoint[5] == -ns.UI.space.text
                    and chip.label.mockPoint[1] == "LEFT"
                    and chip.label.mockPoint[3] * 2 == detail:GetStringHeight() + ns.UI.space.text
                    and chip.icon.mockPoint[2] == chip.label and chip.icon.mockPoint[5] == 0
                    and ns.UI.TextWidth(detail) <= detail:GetWidth(),
                    language .. ": dungeon levels line up below the title without an empty quest count")
            end
        end
        ns:SetOption("general", "font", originalFont)
        ns:SetOption("general", "accent", originalAccent)
        mock.Advance(0.1)
        mock.Click(card.dungeonChips[2])
        mock.Click(card.kindChips[2])
        mock.Advance(0.1)
        check(card.summary[1].label:GetText() == "Gnomeregan" and card.summary[2].label:GetText() == "Questing"
            and card.summary[1].icon:IsShown() and card.summary[2].icon:IsShown() and not card.primary.disabled,
            "the preview lists the selected activities and their icons in order")
        local split = math.floor(card:GetWidth() * 0.7)
        check(card.split:IsShown() and not card.divider:IsShown()
            and card.kindChips[3].mockPoint[4] + card.kindChips[3]:GetWidth() <= split
            and card.summary[1].mockPoint[4] > split and card.noticeIcon.mockPoint[4] > split
            and card.primary:GetWidth() == card:GetWidth() - split - 16
            and card.formDivider:IsVisible() and not card.shape and card.kindChips[1].mockPoint[4] == 0
            and card.primary.mockPoint[4] == 0
            and card.second:GetWidth() == card.primary:GetWidth()
            and card.primary.label:GetText() == "Post plan"
            and card.second.mockPoint[1] == "BOTTOMRIGHT" and card.second.mockPoint[5] == 16
            and card.primary.mockPoint[1] == "BOTTOMRIGHT"
            and card.primary.mockPoint[5] == 16 + card.second:GetHeight() + 8
            and card:GetHeight() - card.primary.mockPoint[5] - card.primary:GetHeight()
                >= -card.noticeIcon.mockPoint[5] + card.notice:GetStringHeight() + 16,
            "choices stay left, while the summary, disclosure and stacked actions fit the right column")
        do
            local names = mock.state.instanceNames
            local normalHeight = card.dungeonChips[2]:GetHeight()
            mock.state.instanceNames = { [90] = "A very long localized dungeon name that needs several lines" }
            mock.Click(card.kindChips[3])
            mock.Advance(0.1)
            check(card.dungeonChips[2]:GetHeight() > normalHeight and card.dungeonChips[1]:GetHeight() == card.dungeonChips[2]:GetHeight()
                and card.summary[1]:GetHeight() > 18 and card.summary[3]:IsShown(),
                "long destinations grow the chip row and the preview independently")
            for _, chip in ipairs(card.dungeonChips) do
                if chip:IsShown() then
                    check(chip:GetHeight() == card.dungeonChips[2]:GetHeight(), "all dungeon rows use the same height")
                end
            end
            mock.state.instanceNames = names
            mock.Click(card.kindChips[3])
            mock.Advance(0.1)
            check(not card.summary[3]:IsShown() and card.dungeonChips[2]:GetHeight() == normalHeight,
                "shorter selections release the extra height and hide unused preview rows")
        end
        do
            local draft = ns.UI.Options.readinessDraft
            mock.Click(tabButton("Settings"))
            mock.Click(navButton("Aliases"))
            window.search.edit:SetText("example")
            mock.Click(window.search.clear)
            mock.Click(navButton("Readiness"))
            check(ns.UI.Options.readinessDraft == draft and card.dungeonChips[2].on and card.kindChips[2].on,
                "the plan survives navigation and search")
            window:Hide()
            check(window:IsShown() and window.prompt:IsVisible() and not window.prompt.closing,
                "Escape protects a changed plan before closing its editor")
            mock.Click(window.prompt.keep)
            check(ns.UI.Options.PlanChanged() and not readiness.Own(), "keeping a plan does not publish it")
        end
        mock.Click(card.primary)
        mock.Advance(0.1)
        local own = readiness.Own()
        check(window.feedback.key == "ui_feedback_plan_saved", "creating a plan has a confirmation")
        mock.Click(card.third)
        check(not ns.UI.Options.PlanChanged(), "loading an existing plan is clean")
        mock.Click(card.kindChips[3])
        check(ns.UI.Options.PlanChanged(), "a different activity marks the plan dirty")
        mock.Click(card.kindChips[3])
        check(not ns.UI.Options.PlanChanged(), "restoring the original selection removes the warning")
        mock.Click(card.second)
        check(own and own.dungeon == 90 and own.updatedAt and told[#told] == "all:1~B~dungeon,quest~90~" .. own.updatedAt,
            "shown: kept and told to everyone whose Famulus answered: " .. tostring(told[#told]))
        check(not card.split:IsShown() and not card.summary[1]:IsShown() and not card.headings[4]:IsShown()
            and card.title:GetText() == ns.L.ui_ready_title and card.text:GetText() == "Gnomeregan, Questing"
            and card.second.label:GetText() == "End" and card.third.label:GetText() == "Edit",
            "then the card says what, with end and change: " .. card.text:GetText())
        check(not window.nearby:IsShown() and visibleRows()[1] and visibleRows()[1].label:GetText() == ns.L.ui_ready_strip_none
            and not window.railScroll:IsShown() and not window.railDivider:IsShown() and not card.line:IsShown() and not card.divider:IsShown()
            and card:GetWidth() == 900 and card.formDivider:IsVisible() and card:GetHeight() == 28 + 16 and card.fire:IsShown() and not card.tile:IsShown(),
            "the compact plan uses one line until someone replies")
        check(not card.age and not card.clock and not readiness.ticker,
            "your own published plan needs no clock or timer")
        -- Simulate a saved plan from before timestamps were introduced.
        local published = own.updatedAt
        own.updatedAt = nil
        local function plan(name, kinds, dungeon, updatedAt, roles)
            ns:Fire("FRIEND_READINESS", name, kinds and ns.SharingCodecService.DecodeReadiness(
                kinds, dungeon or "", updatedAt and tostring(updatedAt), nil, roles))
            mock.Advance(0.1)
        end
        local readyPage = navButton("Readiness")
        local badge = readyPage.shortcut
        check(not badge:IsShown(), "the player's own plan never lights the Readiness badge")
        mock.Click(navButton("Campfire"))
        mock.Click(pageTab("Nearby"))
        mock.Click(navButton("Aliases"))
        plan("Kael Dornhain-Realm", "pvp")
        check(badge:IsShown() and badge.count:GetText() == "1" and readyPage.count == badge.count,
            "a new plan lights the shortcut on another page")
        check(badge:GetParent() == readyPage and badge.mockPoint[1] == "RIGHT"
            and readyPage.label.mockPoint[2] == badge and readyPage.label.mockPoint[5] == 0,
            "the shortcut sits to the right of the centred title")
        mock.Click(readyPage)
        check(readyPage.selected and card:IsShown(), "the Readiness card opens its page directly")
        mock.Click(navButton("Aliases"))
        badge.scripts.OnEnter(badge)
        mock.Advance(0.19)
        check(ns.UI.tip:IsShown() and ns.UI.tip.text:GetText() == "1 player is ready."
            and ns.UI.tip.note:GetText() == ns.L.ui_ready_open_tab, "the badge explains its count and shortcut")
        plan("Mira Sturmfeder", "quest")
        check(ns.UI.tip.text:GetText() == "2 players are ready.",
            "an open tooltip follows changes to the number of plans")
        plan("Mira Sturmfeder", nil)
        mock.Click(badge)
        check(not ns.UI.tip:IsShown() and readyPage.selected and card:IsShown(),
            "the badge goes directly to Readiness from another page")
        local grid = window.readyGrid
        local cards = grid.cards
        local first = cards[1]
        local function centredHeader(card)
            local crest, name = card.crest.mockPoint, card.name.mockPoint
            local height = card.name:GetStringHeight()
            if card.alias:IsShown() then
                height = math.max(height, card.alias:GetStringHeight() - card.alias.mockPoint[5])
            end
            if card.level:GetText() ~= "" then
                if -card.level.mockPoint[5] ~= height + 8 then return false end
                height = math.max(height, card.level:GetStringHeight() - card.level.mockPoint[5])
            end
            if card.details:GetText() ~= "" then
                height = math.max(height, card.details:GetStringHeight() - card.details.mockPoint[5])
            end
            return crest[1] == "LEFT" and crest[2] == card.header and crest[3] == "LEFT" and crest[5] == 0
                and name[1] == "TOPLEFT" and name[2] == card.crest and name[3] == "RIGHT" and name[5] == height / 2
        end
        check(grid:IsShown() and not window.nearby:IsShown() and first:GetWidth() == 292
            and first.name:GetText() == "Kael Dornhain" and first.alias:GetText() == "(Kiki)" and first.alias:IsShown()
            and first.activities[1].label:GetText() == "PvP" and first.interest:IsShown()
            and first.open:GetText() == ns.L.ui_ready_open and first.person.activities[1].icon == readiness.ICONS.pvp
            and first.level:GetText() == "Level 42" and first.diff.text:GetText() == "+2" and first.diff.ground.token == "levelClose" and first.diff.ground.alpha == 0.08
            and first.details:GetText():find("Tanaris") and not first.details:GetText():find("Kael")
            and not first.story:IsShown() and not first.crest.tip, "a full card, without a story or bond for a stranger")
        check(centredHeader(first), "the name and details share the vertical centre of the class crest")
        check(first.openDivider.mockPoint[3] == first.open.mockPoint[3] - first.open:GetStringHeight() - 8
            and first.activities[1].mockPoint[3] == first.openDivider.mockPoint[3] - 8,
            "the divider has equal space below Open to and above the first activity")
        check(#grid.model.filters == 0 and first.mockPoint[5] == -grid.title:GetStringHeight() - ns.UI.space.card,
            "a single plan needs neither filters nor a gap for them")
        check(first.interest.ground.state == "chosen" and not first.whisper.ground.state
            and first.whisper.iconOnly == 28 and first.whisper.tip == ns.L.ui_action_whisper,
            "only the interest action is accented and the square whisper button has a tooltip")
        check(first.whisper.mockPoint[1] == "BOTTOMRIGHT" and first.interest.mockPoint[2] == first.whisper
            and first.interest.mockPoint[3] == "LEFT", "without a story the footer ends at the whisper button")
        check(not first.age:IsShown() and not first.clock:IsShown() and not readiness.ticker
            and first.name:GetWidth() == first:GetWidth() - 54 - 24,
            "without a timestamp the name has the full width and no timer runs")
        local server = GetServerTime()
        mock.state.serverTime = server
        plan("Kael Dornhain-Realm", "pvp", nil, server - 3599)
        check(first.age:IsShown() and first.clock:IsShown() and first.age:GetText() == "< 1 h"
            and readiness.ticker and readiness.ticker.interval == 1, "the age wakes at the next complete hour")
        mock.state.serverTime = server + 1
        mock.Advance(1)
        check(first.age:GetText() == "1 h" and readiness.ticker.interval == 3600, "an open plan crosses the hour by itself")
        plan("Kael Dornhain-Realm", "pvp", nil, server - 27 * 3600)
        check(first.age:GetText() == "27 h", "whole hours continue past a day")
        local headerHeight, openY = first.header:GetHeight(), first.open.mockPoint[3]
        Aliases.Set("Kael Dornhain", "A long alias that needs more room in the header")
        mock.Advance(0.1)
        check(first.alias.mockPoint[4] + first.alias:GetWidth() == first:GetWidth() - 54 - 24
            and first.alias:GetStringHeight() > first.name:GetStringHeight()
            and first.age.mockPoint[3] == first.open.mockPoint[3] and first.age.mockPoint[1] == "TOPRIGHT",
            "a long alias wraps in the header and the clock stays beside the activity heading")
        check(centredHeader(first) and first.header:GetHeight() > headerHeight
            and first.header:GetHeight() - headerHeight == openY - first.open.mockPoint[3],
            "the header tint and divider follow wrapped text and keep the activity spacing")
        Aliases.Set("Kael Dornhain", "Kiki")
        mock.Click(navButton("Campfire"))
        mock.Click(pageTab("Nearby"))
        check(not readiness.ticker, "leaving Readiness stops its clock")
        mock.Click(navButton("Readiness"))
        check(first.age:GetText() == "27 h" and readiness.ticker, "returning resumes a visible age")
        check(centredHeader(first) and first.header:GetHeight() == headerHeight and first.open.mockPoint[3] == openY,
            "a shorter header restores the original activity position")
        local zone = mock.state.guild[1].zone
        mock.state.guild[1].zone = string.rep("Long zone name ", 6)
        plan("Kael Dornhain-Realm", "pvp")
        check(centredHeader(first) and first.header:GetHeight() > headerHeight and first.open.mockPoint[3] < openY,
            "a wrapped zone stays inside the tinted header")
        mock.state.guild[1].zone = zone
        plan("Kael Dornhain-Realm", "pvp")
        check(not first.age:IsShown() and not first.clock:IsShown() and first.age:GetText() == ""
            and first.name:GetWidth() == first:GetWidth() - 54 - 24 and not readiness.ticker,
            "a recycled card clears its age and restores the name width")
        mock.Click(card.third)
        mock.Click(card.primary)
        mock.Advance(0.1)
        own = readiness.Own()
        check(own.updatedAt == server + 1 and own.updatedAt > published and not card.clock and not readiness.ticker
            and told[#told] == "all:1~B~dungeon,quest~90~" .. own.updatedAt,
            "saving a legacy plan shares its age without starting a local clock")
        mock.state.serverTime = nil
        for _, case in ipairs({
            { 40, "±0", "levelClose" }, { 37, "−3", "levelClose" }, { 43, "+3", "levelClose" },
            { 36, "−4", "levelMedium" }, { 45, "+5", "levelMedium" }, { 34, "−6", "danger" },
            { 30, "−10", "danger" }, { 51, "+11", "danger" },
        }) do
            mock.state.guild[1].level = case[1]
            plan("Kael Dornhain-Realm", "pvp")
            check(first.diff:IsShown() and first.diff.text:GetText() == case[2] and first.diff.ground.token == case[3],
                "readiness colours the signed difference " .. case[2])
            first.diff.scripts.OnEnter(first.diff)
            mock.Advance(0.19)
            local hint = ({ levelClose = ns.L.ui_ready_close, levelMedium = ns.L.ui_ready_medium, danger = ns.L.ui_ready_far })[case[3]]
            check(ns.UI.tip:IsShown() and ns.UI.tip.text:GetText() == ns.L.ui_ready_your_level:format(40)
                and ns.UI.tip.note:GetText() == hint, "hover explains the gap " .. case[2])
            first.diff.scripts.OnLeave(first.diff)
            check(not ns.UI.tip:IsShown(), "leaving the difference hides the hint")
        end
        mock.state.guild[1].level = 42
        local changed = GetServerTime()
        plan("Mira Sturmfeder", "quest", nil, changed)
        plan("Kael Dornhain-Realm", "dungeon", "90", changed - 7200)
        check(first.name:GetText() == "Kael Dornhain", "a named dungeon in common beats a closer, newer quest plan")
        plan("Mira Sturmfeder", "pvp", nil, changed)
        plan("Kael Dornhain-Realm", "quest", nil, changed - 7200)
        check(first.name:GetText() == "Kael Dornhain", "any activity in common beats a closer unrelated plan")
        plan("Mira Sturmfeder", "quest", nil, changed - 7200)
        plan("Kael Dornhain-Realm", "quest", nil, changed)
        check(first.name:GetText() == "Mira Sturmfeder", "level proximity comes before age within a group")
        mock.state.guild[1].level = 41
        plan("Mira Sturmfeder", "quest", nil, changed - 1)
        check(first.name:GetText() == "Kael Dornhain", "the newer plan breaks a level tie")
        plan("Kael Dornhain-Realm", "quest")
        check(first.name:GetText() == "Mira Sturmfeder", "a missing timestamp sorts after a known one")
        mock.state.guild[1].level = 42
        plan("Kael Dornhain-Realm", "pvp")
        plan("Mira Sturmfeder", "quest,dungeon,quest", "90")
        check(first.name:GetText() == "Mira Sturmfeder" and not first.alias:IsShown() and first.story:IsShown()
            and first.story.mockPoint[1] == "BOTTOMRIGHT" and first.story.tip == ns.L.ui_fellow_story
            and first.whisper.mockPoint[2] == first.story and first.whisper.mockPoint[3] == "LEFT"
            and not first.details:GetText():find("Trusted") and first.crest.icon:IsShown()
            and first.activities[1].label:GetText() == "Questing"
            and first.activities[2].label:GetText() == "Gnomeregan"
            and first.activities[1].match:IsShown() and first.activities[2].match:IsShown()
            and first.activities[1].link:IsShown() and first.activities[2].link:IsShown()
            and not first.suggest:IsShown() and first:GetHeight() >= 180 and cards[2]:GetHeight() >= 180
            and cards[2].mockPoint[4] == 304 and cards[2].mockPoint[5] == first.mockPoint[5],
            "two plans keep their column widths and show the shared destination")
        local link = first.activities[2].link
        link.scripts.OnEnter(link)
        mock.Advance(0.19)
        check(ns.UI.tip:IsShown() and ns.UI.tip.text:GetText() == "Gnomeregan"
            and ns.UI.tip.note:GetText() == ns.L.ui_ready_shared, "hovering the rings explains the shared activity")
        link.scripts.OnLeave(link)
        check(not ns.UI.tip:IsShown(), "leaving the rings hides the explanation")
        first.crest.scripts.OnEnter(first.crest)
        mock.Advance(0.19)
        check(first.crest.swipe.progress > 0 and ns.UI.tip:IsShown() and ns.UI.tip.text:GetText() == "Trusted"
            and ns.UI.tip.note:IsShown(), "the crest shows progress and reveals the bond and time on hover")
        first.crest.scripts.OnLeave(first.crest)
        check(first.details:GetText():find(ns.UI.Colored("classMAGE", "Mage"), 1, true)
            and first.activities[1].icon:GetWidth() == 14, "class colour and compact activity icons")
        check(grid.filters[1].label:GetText() == "Everyone · 2" and grid.filters[2].kind == "dungeon"
            and grid.filters[3].label:GetText() == "Questing · 1", "count people once, even with repeated kinds")
        mock.Click(grid.filters[3])
        local last = grid.filters[#grid.model.filters]
        check(grid.reset:IsVisible() and grid.reset.mockPoint[4] == last.mockPoint[4] + last:GetWidth() + 8
            and grid.reset.mockPoint[5] == last.mockPoint[5], "activity reset follows the last chip")
        mock.Click(grid.reset)
        check(not grid.reset:IsShown() and grid.filters[1].on and cards[2]:IsShown(), "activity reset restores all plans")
        mock.Click(grid.filters[3])
        check(grid.filters[3].on and not cards[2]:IsShown() and navButton("Readiness").count:GetText() == "2",
            "filtering by activity keeps the overall count")
        mock.Click(card.third)
        window.scroll:SetVerticalScroll(54)
        mock.Click(first.story)
        check(window.fellows.card:IsShown() and window.tabs.back.label:GetText() == "Back to Readiness"
            and not grid:IsShown(), "only the separate story link leaves the grid")
        mock.Click(window.tabs.back)
        check(navButton("Readiness").selected and grid:IsShown() and grid.filters[3].on and window.scroll:GetVerticalScroll() == 54
            and card.kindChips[1]:IsShown() and card.dungeonChips[2].on, "back restores the filter, scroll and pending plan")
        mock.Click(card.second)
        -- A reply makes the plan taller while the grid is hidden.
        local before = grid.offsets["Player-1-MIRA"]
        window.scroll:SetVerticalScroll(36)
        mock.Click(first.story)
        ns:Fire("FRIEND_INTEREST", "Mira Sturmfeder")
        mock.Advance(0.1)
        mock.Click(window.tabs.back)
        check(grid.offsets["Player-1-MIRA"] > before
            and grid.offsets["Player-1-MIRA"] - window.scroll:GetVerticalScroll() == before - 36,
            "a new reply above the grid keeps the same person in view on return")
        local previous = first.activities[1].link
        previous.scripts.OnEnter(previous)
        plan("Mira Sturmfeder", "dungeon", "36")
        check(grid.filters[1].on and cards[2]:IsShown() and not first.person.activities[1].shared
            and not first.activities[1].match:IsShown() and not previous:IsShown()
            and not previous.tip and not previous.note and not ns.UI.tip:IsShown()
            and not first.activities[2]:IsShown() and not first.suggest:IsShown(),
            "a disappearing filter falls back to everyone and different dungeons do not match")
        plan("Mira Sturmfeder", "dungeon")
        check(not first.suggest:IsShown(), "level 41 is too high for Gnomeregan")
        check(readiness.FitsDungeon(43, 17) and readiness.FitsDungeon(43, 21) and readiness.FitsDungeon(43, 24)
            and not readiness.FitsDungeon(43, 16) and not readiness.FitsDungeon(43, 25) and not readiness.FitsDungeon(43, 36)
            and not readiness.FitsDungeon(43, nil) and not readiness.FitsDungeon(43, mock.SECRET)
            and not readiness.FitsDungeon(999999, 21), "dungeon suggestions require a known level inside the inclusive range")
        -- Two open dungeon choices, but only the closer player is in range.
        mock.state.level, mock.state.friends[1].level, mock.state.guild[1].level = 25, 36, 21
        readiness.Set({ "dungeon", "quest" }, 43)
        check(readiness.Own().updatedAt > own.updatedAt and readiness.Own().updatedAt == GetServerTime(),
            "saving a change starts the new age")
        plan("Kael Dornhain-Realm", "level,craft,dungeon")
        check(first.name:GetText() == "Kael Dornhain" and first.alias:GetText() == "(Kiki)" and first.suggest:IsShown()
            and first.diff.text:GetText() == "−4" and first.diff.ground.token == "levelMedium"
            and first.activities[3]:IsShown() and first.person.activities[3].icon == readiness.ICONS.dungeon
            and first.suggest.mockPoint[2] == first.activities[3] and not first.activities[3].link:IsShown()
            and not first.crest.tip and first.crest.swipe.progress == 0
            and cards[2].name:GetText() == "Mira Sturmfeder" and not cards[2].suggest:IsShown()
            and cards[2].diff.text:GetText() == "+11" and cards[2].diff.ground.token == "danger",
            "at level 25 the level 21 player comes first and can be offered Wailing Caverns, the level 36 fellow cannot")
        mock.Click(first.suggest)
        local draft = mock.calls[#mock.calls]
        check(draft[1] == "ChatFrameUtil.SendTellWithMessage" and draft[2] == "Kael Dornhain-Realm" and draft[3] == "Up for Wailing Caverns?",
            "suggestion opens a whisper draft addressed to the right player")
        local sendDraft = ChatFrameUtil.SendTellWithMessage
        ChatFrameUtil.SendTellWithMessage = nil
        plan("Kael Dornhain-Realm", "dungeon")
        check(not first.suggest:IsShown() and first.whisper:IsShown(), "draft support is optional")
        ChatFrameUtil.SendTellWithMessage = sendDraft
        check(#grid.model.filters == 0 and not grid.filters[1]:IsShown(), "identical activities need no filter")
        do
            local planWithRoles = ns.SharingCodecService.DecodeReadiness("dungeon", "", nil, nil, "thd")
            ns:Fire("FRIEND_READINESS", "Kael Dornhain-Realm", planWithRoles)
            mock.Advance(0.1)
            local activity = first.activities[1]
            check(activity.roleStrip and activity.roleStrip.mockPoint[1] == "TOPLEFT"
                and activity.roleStrip:GetWidth() == activity:GetWidth() and activity.roleStrip.tip == "Tank, Healer, Damage"
                and activity.roleStrip.mockPoint[5] <= activity.mockPoint[3] - activity:GetHeight(),
                "generic destinations keep the role strip clear of the suggestion")
            mock.Click(grid.roleFilters[2])
            check(#grid.model.rows == 1 and grid.roleFilters[2].on, "a dungeon-only board can narrow to healers")
            plan("Kael Dornhain-Realm", "dungeon")
            check(not ns.UI.Options.readyRoles and not grid.roleFilters[2]:IsVisible()
                and #grid.model.rows == 2 and not activity.roleStrip:IsVisible(),
                "an older client plan clears a stale role filter and the pooled strip")
        end
        do
            local scroll = window.scroll
            local origin = scroll:GetVerticalScroll()
            check(not first.activities[1].screen, "a generic dungeon plan stays compact")
            for _, destination in ipairs(ns.FellowService.dungeons) do
                plan("Kael Dornhain-Realm", "dungeon", tostring(destination.map))
                local row = first.activities[1]
                if row.screen then scroll:ScrollTo(row.screenTop) end
                check(type(destination.screen) == "number" and row.loaded == destination.screen
                    and row.label:GetText() == readiness.DungeonName(destination.map)
                    and row.wide == destination.wide, "readiness selects the client panorama for " .. destination.name)
            end
            plan("Kael Dornhain-Realm", "dungeon")
            check(not first.activities[1].screen and not first.activities[1].loaded and not first.activities[1].picture:IsShown(),
                "reusing the last dungeon row for an open plan removes its panorama")
            scroll:ScrollTo(origin)
        end
        plan("Kael Dornhain-Realm", "dungeon,quest,level")
        check(grid.filters[2].kind == "quest" and #grid.model.filters == 3 and grid.filters[1]:IsShown(),
            "skip a universal activity while keeping the other filters")
        check(first.activities[1].link:IsShown() and first.person.activities[1].kind == "quest"
            and first.suggest.mockPoint[2] == first.activities[2] and first.person.activities[3].kind == "level",
            "shared activities first, remaining choices in order, suggestion on the dungeon")
        local names = mock.state.instanceNames
        mock.state.instanceNames = { [43] = string.rep("Long dungeon name ", 6) }
        plan("Kael Dornhain-Realm", "dungeon,quest,level")
        check(first.suggest.label:GetText() == ns.L.ui_ready_suggest_short and first.suggest.mockPoint[3] == "BOTTOMLEFT"
            and first.activities[2].mockPoint[3] - first.activities[3].mockPoint[3] >= first.activities[2]:GetHeight() + first.suggest:GetHeight(),
            "long dungeon suggestions wrap below their activity without covering the next one")
        plan("Kael Dornhain-Realm", "dungeon,quest", "43", nil, "thd")
        local shared = first.activities[1]
        check(shared:GetHeight() > 18 and shared.link:IsShown() and shared.link.mockPoint[1] == "RIGHT"
            and shared.screen == 131882 and shared:GetHeight() >= shared.label:GetStringHeight() + 52
            and shared.icon:GetWidth() + 2 * ns.UI.iconGap + shared.label:GetWidth()
                + math.ceil(ns.UI.TextWidth(shared.range)) + 8 + shared.link:GetWidth()
                + 2 * ns.UI.space.action == shared:GetWidth()
            and first.shape.state == "chosen" and shared.roleStrip:GetWidth() == shared:GetWidth()
            and shared.link.mockPoint[4] == -ns.UI.space.action
            and shared.mockPoint[3] - first.activities[2].mockPoint[3] >= shared:GetHeight(),
            "long shared destinations wrap beside the rings without covering the next activity")
        mock.state.instanceNames = names
        plan("Kael Dornhain-Realm", "dungeon,quest,level")
        mock.Click(grid.filters[2])
        plan("Mira Sturmfeder", "quest,dungeon")
        check(grid.filters[1].on and grid.filters[2].kind == "level" and cards[2]:IsShown(),
            "a selected activity shared by everyone resets the filter")
        mock.state.level, mock.state.friends[1].level, mock.state.guild[1].level = 40, 41, 42
        plan("Kael Dornhain-Realm", "pvp")
        plan("Mira Sturmfeder", nil)
        check(not first.story:IsShown() and not first.suggest:IsShown() and not grid.filters[3]:IsShown(),
            "reused cards and chips clear old actions")
        mock.Click(navButton("Campfire"))
        mock.Click(pageTab("Nearby"))
        mock.Advance(0.1)
        check(window.nearby.sections[1].title:GetText() == "Here in Tanaris  ·  2" and rows[2].name:GetText() == "Kiki"
            and rows[2].sub:GetText() == "PvP" and rows[2].interest:IsShown() and not window.readiness:IsShown(),
            "Nearby keeps them in their place, their readiness on their row, without the player's card")
        enable("nearbyFriends", false)
        mock.Click(navButton("Readiness"))
        mock.Advance(0.1)
        check(grid:IsShown() and first.name:GetText() == "Kael Dornhain" and first.alias:GetText() == "(Kiki)"
            and first.activities[1].label:GetText() == "PvP" and not first.activities[1].link:IsShown()
            and not first.shape.state and not first.diff:IsShown() and first.level:GetText() == "" and not first.activities[3]:IsShown()
            and first.details:GetText() == "" and first.interest:IsShown(),
            "sharing works without Nearby and omits unavailable level and zone")
        check(centredHeader(first), "without a level, class or zone the title alone is centred on the crest")
        plan("Kael Dornhain-Realm", "dungeon")
        check(not first.suggest:IsShown() and first.diff:IsShown(), "dungeon levels work independently of Nearby actions")
        plan("Kael Dornhain-Realm", "pvp")
        mock.Click(first.whisper)
        check(mock.calls[#mock.calls][1] == "ChatFrameUtil.SendTell" and mock.calls[#mock.calls][2] == "Kael Dornhain-Realm",
            "and the whisper goes to them with their realm")
        enable("nearbyFriends")
        mock.Advance(0.1)
        mock.Click(first.interest)
        mock.Advance(0.1)
        check(told[#told] == "Kael Dornhain-Realm:1~I" and readiness.Interested("Kael Dornhain-Realm")
            and first.interest.tip == ns.L.ui_ready_interested and not first.interest.ground.state
            and first.interest.label:GetText() == ns.L.ui_ready_interest,
            "sent interest stays visible as a confirmation")
        local replies = #told
        mock.Click(first.interest)
        check(#told == replies, "interest is sent once")
        local fans = card
        check(fans.rows[1]:GetParent() == card and fans.rows[1].name:GetText() == "Mira Sturmfeder"
            and card.line:GetText() == ns.L.ui_ready_fans_title and card.line:IsShown() and card.divider:IsShown()
            and card.line.mockPoint[2] == fans.rows[1] and card:GetHeight() == 28 + 8 + fans.rows[1]:GetHeight() + 16,
            "the first reply shares a row with its heading")
        check(navButton("Readiness").count:IsShown() and navButton("Readiness").count:GetText() == "1"
            and not pageTab("Nearby"), "the Readiness card counts current plans")
        check(fans.rows[1].actions[1]:IsShown() and fans.rows[1].actions[1].tip == "Whisper"
            and fans.rows[1].actions[2]:IsShown() and fans.rows[1].actions[2].tip == "Invite to group",
            "each who would come along has a whisper and an invitation")
        check(fans.rows[1].class:IsShown() and fans.rows[1].line:GetText() == "Level 41  ·  Tanaris",
            "with their class icon, level and zone from the lists: " .. fans.rows[1].line:GetText())
        local calls = #mock.calls
        mock.Click(fans.rows[1].actions[1])
        check(#mock.calls == calls + 1 and mock.calls[#mock.calls][1] == "ChatFrameUtil.SendTell"
            and mock.calls[#mock.calls][2] == "Mira Sturmfeder", "the whisper writes to them")
        mock.Click(navButton("Campfire"))
        mock.Click(pageTab("Fellows"))
        mock.Advance(0.1)
        check(not window.strip and not window.readiness:IsShown() and window.fellows:IsShown(),
            "the tab \"Fellows\" is the fellows alone: readiness has a tab of its own")
        mock.Click(navButton("Readiness"))
        mock.Advance(0.1)
        -- Sample readiness: five of the samples' people, and one more who would come along.
        local sent = #told
        SlashCmdList.FAMULUS("readiness demo")
        mock.Advance(0.1)
        do
            local seen = {}
            for _, chip in ipairs(grid.filters) do
                if chip:IsShown() and chip.kind == "dungeon" then mock.Click(chip) break end
            end
            for i, person in ipairs(grid.model.rows) do
                if person.demo then
                    local row = cards[i].activities[1]
                    check(row.screen and cards[i].mockPoint[5] == cards[1].mockPoint[5],
                        "the dungeon filter puts all three sample panoramas side by side")
                    if row.screen then seen[row.screen] = true end
                    if row.screen ~= 131870 then
                        check(not row.more or not row.more:IsShown(),
                            "the new destinations never inherit fictional Stockade quests")
                    end
                end
            end
            check(seen[131870] and seen[131876] and seen[131833] and #told == sent,
                "the demo shows the Stockade, Uldaman and the Deadmines without sharing")
            local roles = grid.roleFilters
            local previousFont, previousLanguage = ns:GetOption("general", "font"), ns:GetOption("general", "language")
            for _, family in ipairs({ "openSans", "inter" }) do
                ns:SetOption("general", "font", family)
                for _, code in ipairs(ns:GetLocaleCodes()) do
                    ns:SetOption("general", "language", code)
                    mock.Advance(0.1)
                    for i, chip in ipairs(roles) do
                        check(chip:IsVisible() and chip.mockPoint[4] + chip:GetWidth() <= grid:GetWidth()
                            and chip.label:GetText():find(ns.L["ui_ready_role_" .. readiness.ROLES[i]], 1, true) == 1,
                            family .. " fits localized role filter " .. i .. " in " .. code)
                    end
                end
            end
            ns:SetOption("general", "font", previousFont)
            ns:SetOption("general", "language", previousLanguage)
            mock.Advance(0.1)
            check(roles and roles[1].label:GetText() == "Tank · 1" and roles[2].label:GetText() == "Healer · 1"
                and roles[3].label:GetText() == "Damage · 3", "role chips count each matching demo plan")
            mock.Click(roles[1])
            local strip = cards[1].activities[1].roleStrip
            check(strip.icons[1]:GetWidth() == ns.UI.iconSize.inline
                and strip.labels[1]:GetText() == "Tank" and strip.labels[2]:GetText() == "Damage"
                and strip.icons[2].mockPoint[4] > strip.icons[1].mockPoint[4] and strip:GetHeight() == 20,
                "the role line fits the labelled tank and damage icons")
            check(#grid.model.rows == 1 and strip.tip == "Tank, Damage" and strip.mockPoint[3] == "TOPLEFT",
                "a tank filter finds the multi-role plan and its panorama tooltip")
            mock.Click(roles[2])
            check(#grid.model.rows == 2 and roles[1].on and roles[2].on, "role filters match either choice")
            mock.Click(roles[3])
            check(#grid.model.rows == 3 and #told == sent, "multiple matches never duplicate a plan or send messages")
            mock.Click(grid.reset)
            check(not ns.UI.Options.readyRoles and not roles[1]:IsVisible(), "reset clears the role filter too")
        end
        local second = ns.FellowService.SamplePerson(2).name
        local demoRow, dungeonRow
        for _, row in ipairs(cards) do
            if row:IsShown() and row.name:GetText() == second then
                demoRow = row
            elseif row:IsShown() and row.name:GetText() == ns.FellowService.SamplePerson(1).name then
                dungeonRow = row
            end
        end
        check(lastChat():find("5 sample friends are up for something now.", 1, true) ~= nil
            and grid.filters[1].label:GetText() == "Everyone · 6"
            and demoRow and demoRow.activities[1].label:GetText() == "Questing · Duskwood"
            and not demoRow.activities[1].link:IsShown() and not demoRow.activities[1].match:IsShown()
            and not card.rows[1].divider:IsShown() and card.rows[2].divider:IsShown()
            and demoRow.age:GetText() == "1 h" and demoRow.clock:IsShown()
            and #readiness.Fans() == 2 and #told == sent,
            "/fam readiness demo: five sample friends up for something, one more interested, nothing sent")
        check(demoRow.level:GetText() == "Level " .. ns.FellowService.SamplePerson(2).level
            and dungeonRow.level:GetText() == "Level " .. ns.FellowService.SamplePerson(1).level
            and demoRow.diff:IsShown() and dungeonRow.diff:IsShown(),
            "sample cards compare their levels to the current player")
        for _, tile in ipairs({ demoRow, dungeonRow }) do
            local row = tile.activities[1]
            check(row.more:IsShown() and row.more.label:GetText() == "Quests in common (4)"
                and (not row.lines[1] or not row.lines[1]:IsShown()), "sample quests start collapsed")
            mock.Click(row.more)
        end
        check(dungeonRow and dungeonRow.activities[1].label:GetText() == "The Stockade"
            and dungeonRow.activities[1].lines[1].label:GetText():find("[25] The Jailer", 1, true)
            and dungeonRow.activities[1].more:IsShown() and demoRow.activities[1].more:IsShown()
            and demoRow.activities[1].lines[1].label:GetText():find("[24] Lanterns in the Mist", 1, true)
            and not demoRow.activities[1].lines[1].questID
            and (not demoRow.activities[2].lines or not demoRow.activities[2].lines[1]:IsShown()),
            "an empty log still previews both quest lists, only under their own activities")
        do
            local banner, scroll = dungeonRow.activities[1], window.scroll
            local origin = scroll:GetVerticalScroll()
            check(scroll.viewport == grid and banner.screen == 131870 and banner:GetHeight() == 72
                and not demoRow.activities[1].screen, "only named dungeons reserve a panorama")
            scroll:ScrollTo(banner.screenTop)
            check(banner.shade.mockPoint[3] == -20 and banner.shade:GetHeight() == 24
                and ns.UI.colors.panoramaTop[4] == 0 and ns.UI.colors.panoramaBottom[4] >= 0.89,
                "the delayed fade leaves the top clear and ends before the title")
            check(banner.loaded == 131870 and banner.picture:IsVisible() and banner.shade:IsVisible() and banner.base:IsVisible(),
                "scrolling to the Stockade loads its client picture under the title")
            local picture = banner.picture
            local set, bound, reads = picture.SetTexture, nil, 0
            picture.SetTexture = function(_, id) bound, reads = id, reads + 1 return true end
            scroll:ScrollTo(banner.screenTop + 1)
            check(reads == 0, "scrolling within the panorama keeps its texture")
            scroll:ScrollTo(banner.screenBottom)
            check(reads == 1 and not bound and not banner.loaded and not picture:IsShown(),
                "a panorama outside the viewport releases its client texture")
            scroll:ScrollTo(banner.screenTop)
            check(bound == 131870 and reads == 2 and banner.picture == picture, "scrolling back reuses the same texture")
            scroll:ScrollTo(banner.screenBottom)
            local file = banner.screen
            banner.screen = -1
            picture.SetTexture = function() return false end
            scroll:ScrollTo(banner.screenTop)
            check(not banner.loaded and not picture:IsShown() and not banner.shade:IsShown()
                and banner.label:GetText() == "The Stockade", "a failed texture leaves the localized destination readable")
            picture.SetTexture = set
            banner.screen = file
            scroll:ScrollTo(origin)
            mock.Advance(0.1)
        end
        for _, tile in ipairs({ demoRow, dungeonRow }) do
            local line = tile.activities[1].lines[1]
            if line.mouseEnabled then line.scripts.OnEnter(line) end
            local tip = ns.UI.questTip
            check(tip and tip:IsShown() and tip.owner == line and tip.used == 2
                and tip.rows[1].text:GetText() == line.label:GetText()
                and tip.rows[2].text:GetText() == ns.L.ui_quest_demo and not tip.divider:IsShown(),
                "fictional zone and dungeon quests explain the demo on hover")
            line.scripts.OnLeave(line)
            check(not tip or not tip:IsShown(), "leaving a demo quest closes the tooltip")
        end
        local function checkBoard()
            local quest, level = demoRow.activities[1], demoRow.activities[2]
            local gap = ns.UI.space.action
            local last = quest.lines[4]:IsShown() and quest.lines[4] or quest.more
            check(not quest.divider and level.divider:IsVisible() and level.divider.mockPoint[5] == gap
                and math.abs(last.mockPoint[5] - last:GetHeight() - level.mockPoint[3]
                    - 2 * gap - level.divider:GetHeight()) < 0.01,
                "only the following activity gets a divider with equal gaps after the quest toggle")
            local shortest, bottom = first, 0
            for i = 1, #grid.model.rows do
                local tile = cards[i]
                if i < 4 and tile:GetHeight() < shortest:GetHeight() then shortest = tile end
                bottom = math.max(bottom, -tile.mockPoint[5] + tile:GetHeight())
            end
            check(cards[3].mockPoint[4] == 608 and cards[3].mockPoint[4] + cards[3]:GetWidth() == grid:GetWidth()
                and cards[3].mockPoint[5] == first.mockPoint[5] and shortest:GetHeight() == 182
                and demoRow:GetHeight() > shortest:GetHeight() and cards[4].mockPoint[4] == shortest.mockPoint[4]
                and cards[4].mockPoint[5] == shortest.mockPoint[5] - shortest:GetHeight() - 12
                and cards[4]:GetWidth() == first:GetWidth() and grid:GetHeight() == bottom + 12,
                "short cards stay compact, the fourth fills the shortest column and the grid covers every footer")
        end
        checkBoard()
        check(navButton("Readiness").count:GetText() == "6", "the sidebar count includes sample plans")
        check(badge.count:GetText() == "6" and badge.tip == "6 players are ready.",
            "the badge includes sample plans and uses the plural")
        mock.Click(demoRow.activities[1].more)
        mock.Click(dungeonRow.activities[1].more)
        checkBoard()
        check(not demoRow.activities[1].lines[1]:IsShown() and not dungeonRow.activities[1].lines[1]:IsShown(),
            "collapsing hides every quest")
        mock.Click(demoRow.activities[1].more)
        mock.Click(dungeonRow.activities[1].more)
        check(demoRow.activities[1].lines[4].label:GetText():find("The Last Night Watch", 1, true)
            and dungeonRow.activities[1].lines[4].label:GetText():find("The Secret Passage", 1, true) and #told == sent,
            "both sample lists expand independently without sending anything")
        local sampleFan
        for _, row in ipairs(card.rows) do
            if row:IsShown() and row.name:GetText() == ns.FellowService.SamplePerson(4).name then
                sampleFan = row
            end
        end
        local sample = ns.FellowService.SamplePerson(4)
        check(sampleFan.class:IsShown() and sampleFan.line:GetText() == "Level " .. sample.level .. "  ·  " .. sample.zone,
            "the sample brings its class, level and zone: " .. sampleFan.line:GetText())
        local calls = #mock.calls
        mock.Click(sampleFan.actions[1])
        mock.Click(sampleFan.actions[2])
        check(#mock.calls == calls, "a sample's whisper and invitation do nothing")
        mock.Click(demoRow.interest)
        mock.Advance(0.1)
        check(readiness.Interested(second) and demoRow.person.interested and #told == sent,
            "the hand on a sample friend only lights up")
        do
            local font = ns:GetOption("general", "font")
            local probe = CreateFrame("Frame", nil, grid)
            for _, family in ipairs({ "openSans", "inter" }) do
                ns:SetOption("general", "font", family)
                for _, code in ipairs(ns:GetLocaleCodes()) do
                    ns:SetOption("general", "language", code)
                    mock.Advance(0.1)
                    local height = ns.UI.ReadinessRoleStrip(probe, "thd", 120)
                    local strip = probe.roleStrip
                    check(height > 20 and strip.labels[2]:GetText() == ns.L.ui_ready_role_h
                        and strip.icons[3].mockPoint[5] < strip.icons[1].mockPoint[5],
                        family .. " wraps whole roles in " .. code)
                    check(ns.UI.ReadinessRoleStrip(probe, "h", 120) == 20
                        and not strip.labels[2]:IsShown() and not strip.icons[3]:IsShown(),
                        "reused roles release their extra line and labels")
                    ns.UI.ReadinessRoleStrip(probe, nil, 120)
                    for _, tile in ipairs(cards) do
                        if tile:IsShown() and tile.person.demo then
                            local row = tile.activities[1]
                            if row.more and row.more:IsShown() then
                                check(row.more.icon.mockPoint[3] == "LEFT" and row.more:GetWidth() == row:GetWidth()
                                    and ns.UI.TextWidth(row.more.label) + row.more.icon:GetWidth() + ns.UI.iconGap <= row:GetWidth(),
                                    family .. " fits the left-aligned shared quest toggle in " .. code)
                            end
                            if row.screen then
                                local room = row:GetWidth() - 2 * ns.UI.space.action - row.icon:GetWidth()
                                    - 2 * ns.UI.iconGap - (row.link:IsShown() and row.link:GetWidth() + ns.UI.space.action or 0)
                                check(row.roleStrip.mockPoint[5] <= row.mockPoint[3] - row:GetHeight()
                                    and row.roleStrip:GetWidth() == row:GetWidth()
                                    and row.roleStrip.labels[1]:GetText() == ns.L["ui_ready_role_" .. row.roleStrip.roles:sub(1, 1)]
                                    and row.range:IsVisible() and row.range.mockPoint[2] == row.label
                                    and row.range.mockPoint[3] == "BOTTOMRIGHT"
                                    and row.label:GetWidth() + ns.UI.TextWidth(row.range) <= room
                                    and row.icon.mockPoint[5] == 5 + math.max(18, row.label:GetStringHeight()) / 2,
                                    family .. " fits the inline level and lowered shield in " .. code)
                            end
                        end
                    end
                end
            end
            ns:SetOption("general", "font", font)
        end
        plan("Lysa Morgentau", "chat,craft,level")
        for _, language in ipairs({ "deDE", "esES", "frFR", "itIT", "enUS" }) do
            ns:SetOption("general", "language", language)
            mock.Advance(0.1)
            check(grid.title:GetText() == ns.L.ui_ready_plans and grid.filters[7]:IsShown(),
                language .. ": all six activities and the overall filter")
            for _, tile in ipairs(cards) do
                if tile:IsShown() and tile.person.demo then
                    check(tile.age:IsShown() and tile.age:GetText():find(ns.L.ui_unit_hours, 1, true),
                        language .. ": sample age uses the active language")
                end
            end
            for _, chip in ipairs(grid.filters) do
                check(chip.mockPoint[4] + chip:GetWidth() <= grid:GetWidth()
                    and chip:GetWidth() >= ns.UI.TextWidth(chip.label) + 41, language .. ": filter fits its label and grid")
            end
            for _, tile in ipairs(cards) do
                check(tile.interest:GetWidth() + tile.whisper:GetWidth() + tile.story:GetWidth() + 48 <= tile:GetWidth(),
                    language .. ": all three actions fit in the footer")
            end
        end
        ns:SetOption("general", "language", "auto")
        plan("Lysa Morgentau", nil)
        SlashCmdList.FAMULUS("readiness demo clear")
        mock.Advance(0.1)
        check(lastChat():find("Removed the readiness of 5 sample friends.", 1, true) ~= nil
            and badge.count:GetText() == "1"
            and not grid.filters[1]:IsShown() and #readiness.Fans() == 1 and not card.rows[2]:IsShown(),
            "and clear takes them away again, the real ones stay")
        mock.Click(card.second)
        mock.Advance(0.1)
        check(readiness.Own() == nil and told[#told] == "all:1~B~~" and card.title:GetText() == "What are you up for right now?",
            "ended: told, and the card asks again")
        check(window.feedback.key == "ui_feedback_plan_ended", "ending a plan has a confirmation")
        do
            local before = #told
            mock.Click(card.primary)
            mock.Click(card.kindChips[1])
            local roles = card.roleChips
            check(roles[1]:IsVisible() and not roles[1].on and not roles[2].on and not roles[3].on,
                "a new dungeon plan has no role requirement")
            mock.Click(roles[3])
            mock.Click(roles[1])
            mock.Click(card.dungeonChips[2])
            mock.Click(card.dungeonChips[1])
            check(roles[1].on and roles[3].on and not roles[2].on and #told == before,
                "switching destination keeps the draft roles private")
            mock.Click(card.primary)
            mock.Advance(0.1)
            check(readiness.Own().roles == "td" and not readiness.Own().dungeon and told[#told]:match("~~td$")
                and card.roleStrip:GetWidth() == 42 and card.roleStrip.tip == "Tank, Damage" and not roles[1]:IsShown(),
                "roles alone work with any dungeon in one published message")
            mock.Click(card.third)
            check(roles[1].on and roles[3].on and not ns.UI.Options.PlanChanged(), "editing restores the saved roles")
            mock.Click(roles[2])
            check(ns.UI.Options.PlanChanged() and ns.UI.Options.readinessDraft.roles == "thd",
                "selecting all roles changes only the draft")
            mock.Click(card.kindChips[1])
            check(not roles[1]:IsVisible() and not ns.UI.Options.readinessDraft.roles, "removing dungeon clears the selection")
            mock.Click(card.second)
            check(readiness.Own().roles == "td", "cancel leaves the published roles intact")
            mock.Click(card.second)
            mock.Advance(0.1)
            check(not readiness.Own() and not card.roleStrip:IsVisible(), "ending the plan removes its roles")
        end
        local clock = GetServerTime
        GetServerTime = nil
        readiness.Set({ "quest" })
        mock.Advance(0.1)
        plan("Kael Dornhain-Realm", "pvp", nil, server)
        check(not first.age:IsShown() and not first.clock:IsShown() and not readiness.ticker,
            "unavailable server time leaves a friend's card without an age")
        check(not readiness.Own().updatedAt and told[#told] == "all:1~B~quest~", "without server time the old format still works")
        GetServerTime = clock
        ns:Fire("FRIEND_HELLO", "Mira Sturmfeder")
        check(told[#told] == "Mira Sturmfeder:1~B~quest~", "a hello does not invent an age for an older saved plan")
        mock.state.serverTime = mock.SECRET
        readiness.Set({ "pvp" })
        check(told[#told] == "all:1~B~pvp~", "a secret clock value is neither used nor sent")
        mock.state.serverTime = nil
        readiness.Set({ "pvp" })
        check(told[#told] == "all:1~B~pvp~~" .. GetServerTime(), "an empty dungeon field preserves the timestamp")
        badge.scripts.OnEnter(badge)
        plan("Kael Dornhain-Realm", nil)
        check(not badge:IsShown() and not ns.UI.tip:IsShown() and readyPage.label.mockPoint[5] == 0,
            "when the last plan ends the shortcut disappears and the title returns to the centre")
        do -- One zone and one instance, with collapsed headings and unrelated quests.
            local savedQuests, savedDone = mock.state.quests, mock.state.completed
            mock.state.quests = {
                { isHeader = true, title = "Duskwood", isCollapsed = true },
                { questID = 101, title = "First", level = 25 }, { questID = 56, title = "Second", level = mock.SECRET },
                { questID = 96139, title = "Third", level = -1 }, { questID = 173, title = "Fourth" },
                { questID = 67, title = "Finished" }, { questID = mock.SECRET },
                { isHeader = true, title = "Gnomeregan" }, { questID = 386, title = "Inside", level = 32 },
                { isHeader = true, title = "Crafting" }, { questID = 94242, title = "Craft" },
                { isHeader = true, title = "Westfall" }, { questID = 120, title = "Other" },
            }
            mock.state.completed = { [67] = true }
            local oldFinder, reads = C_LFGList, 0
            C_LFGList = {
                GetAvailableActivities = function(category, group)
                    reads = reads + 1
                    if category == 116 then return { 855, 876, 890, mock.SECRET } end
                    if category == 2 then return group and { 805, 828 } or { 805, 796, 803 } end
                end,
                GetAvailableActivityGroups = function(category) return category == 2 and { 285 } or {} end,
                GetActivityInfoTable = function(id)
                    return ({
                        [855] = { mapID = 0, shortName = "Duskwood", minLevel = 0, minLevelSuggestion = 18, maxLevelSuggestion = 34 },
                        [876] = { mapID = 1, shortName = "Brachland", minLevelSuggestion = 8, maxLevelSuggestion = 30 },
                        [890] = { mapID = 1, shortName = mock.SECRET, fullName = "Winterspring", minLevelSuggestion = 53, maxLevelSuggestion = 63 },
                        [805] = { mapID = 189, minLevelSuggestion = 30, maxLevelSuggestion = 38 },
                        [828] = { mapID = 189, minLevelSuggestion = 38, maxLevelSuggestion = 46 },
                        [796] = { mapID = 43, minLevelSuggestion = 15, maxLevelSuggestion = 24 },
                        [803] = { mapID = 90, minLevelSuggestion = mock.SECRET, maxLevelSuggestion = 38 },
                    })[id]
                end,
            }
            local levels = ns.ReadinessLevelService
            do
                local get, clock = C_LFGList.GetAvailableActivities, GetTime
                local now, attempts = clock(), 0
                GetTime = function() return now end
                C_LFGList.GetAvailableActivities = function()
                    attempts = attempts + 1
                    error("catalogue not loaded")
                end
                check(not levels.Zone(103, "Duskwood") and not levels.Zone(104, "Westfall") and attempts == 1,
                    "a failed catalogue read is safe and not repeated for each zone")
                C_LFGList.GetAvailableActivities = get
                now = now + 11
                check(levels.Zone(103, "Duskwood") == 18, "a later request recovers without a timer or reload")
                GetTime = clock
            end
            local low, high = levels.Zone(1452, "Winterspring")
            check(low == 53 and high == 60 and levels.Zone(1413, "Das Brachland") == 8,
                "zone suggestions use the game name or Barrens activity ID and stop at level 60")
            low, high = readiness.DungeonRange(189)
            check(low == 30 and high == 46 and readiness.FitsDungeon(43, 15) and readiness.FitsDungeon(389, 13)
                and readiness.FitsDungeon(2998, 26) and readiness.FitsDungeon(3001, 60),
                "combine wings and fall back for both classic and Forever instances")
            readiness.Set({ "quest", "dungeon" })
            mock.Advance(0.1)
            check(not told[#told]:find(":", 5, true), "open destinations share no IDs")
            mock.Click(card.third)
            mock.Advance(0.1)
            check(card.primary.label:GetText() == "Save", "editing uses the shared save action")
            check(card.noticeIcon:IsShown() and card.notice:IsShown() and card.noticeIcon:GetWidth() == 18
                and card.notice:GetWidth() + card.noticeIcon:GetWidth() < card:GetWidth() - 32,
                "the sharing notice leaves room for its information icon and gap")
            check(card.notice:GetText() == ns.L.ui_ready_quest_notice
                and card.noticeIcon.note == ns.L.ui_ready_quest_notice_desc,
                "the editor keeps the explanation of shared data on the info icon")
            check(card.zoneChips[1].on and card.zoneChips[2].label:GetText() == "Duskwood"
                and card.zoneChips[2].detail:GetText() == "Level 18–34 · 4 quests"
                and card.zoneChips[3].label:GetText() == "Westfall" and card.zoneChips[3].detail:GetText() == "1 open quest"
                and not card.zoneChips[4],
                "only zones with open quests appear, even under collapsed headings")
            mock.Click(card.zoneChips[2])
            mock.Click(card.dungeonChips[2])
            mock.Click(card.primary)
            mock.Advance(0.1)
            local stamp = readiness.Own().updatedAt
            check(card.dungeonChips[2].label:GetText() == "Gnomeregan" and card.dungeonChips[2].detail.fontSize == 11
                and card.dungeonChips[2].detail:GetText() == "Level 29–38 · 1 quest"
                and card.dungeonChips[2]:GetHeight() == card.zoneChips[2]:GetHeight(),
                "the level range and quest count share one muted line like the zone details")
            check(window.feedback.key == "ui_feedback_plan_updated", "updating a plan has a confirmation")
            check(not card.noticeIcon:IsShown() and not card.notice:IsShown(), "the notice and icon hide after saving")
            check(told[#told] == "all:1~B~quest,dungeon~90~" .. stamp .. "~103:101,56,96139,173:386",
                "the explicit save splits zone and dungeon IDs and omits unrelated quests: " .. told[#told])
            local sentBeforeDemo, publishedPlan = #told, readiness.Own()
            SlashCmdList.FAMULUS("readiness demo")
            mock.Advance(0.1)
            local dungeonDemo = readiness.Of(ns.FellowService.SamplePerson(1).name)
            local zoneDemo = readiness.Of(ns.FellowService.SamplePerson(2).name)
            check(dungeonDemo.dungeon == 90 and table.concat(dungeonDemo.instance, ",") == "386"
                and zoneDemo.zone == 103 and table.concat(zoneDemo.outdoor, ",") == "101,56,96139,173",
                "sample plans use the character's open quests for both selected destinations")
            SlashCmdList.FAMULUS("readiness demo clear")
            mock.Advance(0.1)
            check(#told == sentBeforeDemo and readiness.Own() == publishedPlan and not readiness.Of(second),
                "previewing quests and clearing samples leaves the published plan alone and sends nothing")
            local codec = ns.SharingCodecService
            local friend = codec.DecodeReadiness("quest,dungeon", "90", nil, "103:101,56,96139,173,67,999:386")
            local playerInfo, difficulty = C_PlayerInfo, GetDifficultyColor
            C_PlayerInfo = { GetContentDifficultyQuestForPlayer = function(id)
                return id == 101 and 2 or mock.SECRET
            end }
            GetDifficultyColor = function(value)
                assert(value == 2)
                return { r = 1, g = 1, b = 0 }
            end
            local oldLevels = C_Map.GetMapLevels
            C_Map.GetMapLevels = function(id)
                if id == 103 then return 18, 30, 1, 2 end
            end
            ns:Fire("FRIEND_READINESS", "Kael Dornhain-Realm", friend)
            mock.Advance(0.1)
            local rows = grid.cards[1].activities
            check(rows[1].range:GetText() == "(18–34)" and rows[2].range:GetText() == "(29–38)" and reads == 3,
                "cards and editor share cached Group Finder recommendations and ignore secret levels")
            C_LFGList = oldFinder
            levels.Clear()
            check(levels.Zone(103, "Duskwood") == 18, "map levels remain a fallback without Group Finder")
            C_Map.GetMapLevels = function() return 0, 0, 0, 0 end
            ns:Fire("FRIEND_READINESS", "Kael Dornhain-Realm", friend)
            mock.Advance(0.1)
            check(not rows[1].range:IsShown() and rows[2].range:IsShown(),
                "Forever's zero map levels never produce a level zero label")
            C_Map.GetMapLevels = function() return mock.SECRET, 30 end
            ns:Fire("FRIEND_READINESS", "Kael Dornhain-Realm", friend)
            mock.Advance(0.1)
            check(not rows[1].range:IsShown() and rows[2].range:IsShown(),
                "reused rows hide an unreadable zone range without losing the dungeon range")
            C_Map.GetMapLevels = oldLevels
            mock.Click(rows[1].more)
            check(not rows[2].lines[1] or not rows[2].lines[1]:IsShown(), "the second activity stays collapsed")
            mock.Click(rows[2].more)
            local lines = rows[1].lines
            local activity = rows[1]
            local inset = activity.icon:GetWidth() + activity.label.mockPoint[4]
            local toggle = activity.more
            toggle.scripts.OnMouseDown(toggle)
            check(toggle.icon.mockPoint[3] == "LEFT" and toggle.icon.mockPoint[4] == 0,
                "pressing the quest toggle keeps its arrow on the left")
            toggle.scripts.OnMouseUp(toggle)
            check(toggle.mockPoint[4] == activity.mockPoint[2] and toggle:GetWidth() == activity:GetWidth()
                and toggle.icon.mockPoint[3] == "LEFT" and toggle.icon.mockPoint[4] == 0
                and toggle.label.mockPoint[2] == toggle.icon and toggle.icon:GetWidth() + toggle.label.mockPoint[4] == inset
                and lines[1].mockPoint[4] == toggle.mockPoint[4] + inset
                and lines[1].label:GetWidth() == activity:GetWidth() - inset
                and lines[1]:GetWidth() == lines[1].label:GetWidth(),
                "quest headings and titles align with the activity text and use the full remaining width")
            check(rows[1].more.label:GetText() == "Quests in common (4)"
                and lines[1].label:GetText() == "|cffffff00[25]|r First" and lines[2].label:GetText() == "Second"
                and lines[3].label:GetText() == "Third" and rows[1].more:IsShown()
                and rows[2].more.label:GetText() == "Quests in common (1)" and rows[2].lines[1].label:GetText() == "[32] Inside",
                "only the level uses the quest difficulty colour, secret difficulty leaves a plain level")
            C_PlayerInfo, GetDifficultyColor = playerInfo, difficulty
            do
                local log, previousTip = C_QuestLog, GameTooltip.mockOwner
                local oldObjectives, oldIndex = log.GetQuestObjectives, log.GetLogIndexForQuestID
                log.GetLogIndexForQuestID = function(id) return id == 101 and 2 or nil end
                GetQuestLogQuestText = function(index)
                    assert(index == 2)
                    return "Long story", "Recover the missing supplies."
                end
                local supplies = { text = "Supplies: 2/5", numFulfilled = 2, numRequired = 5, finished = false }
                log.GetQuestObjectives = function(id)
                    if id == 101 then
                        return {
                            supplies,
                            { text = "1/1 Report back", numFulfilled = 1, numRequired = 1, finished = true },
                            { text = mock.SECRET },
                        }
                    end
                    return { { text = "Another objective", numFulfilled = mock.SECRET, numRequired = 3 } }
                end
                GetQuestLogRewardXP = function(id) return id == 101 and 4400 or 0 end
                GetQuestLogRewardMoney = function(id) return id == 101 and 1500 or mock.SECRET end
                GetMoneyString = function(money) return money .. " copper" end
                GetNumQuestLogRewards = function(id) return id == 101 and 2 or 0 end
                GetQuestLogRewardInfo = function(i, id) return "Item " .. i, 50, 2, 2 end
                GetNumQuestLogChoices = function(id) return id == 101 and 3 or id == 96139 and 2 or 0 end
                GetQuestLogChoiceInfo = function(i, id) return "Choice " .. i, 51, 1, 2 end
                ColorManager = { GetColorDataForItemQuality = function(quality)
                    assert(quality == 2)
                    return { r = 0, g = 1, b = 0 }
                end }
                local screenWidth = UIParent.GetWidth
                UIParent.GetWidth = function() return 1600 end
                lines[1].scripts.OnEnter(lines[1])
                local tip = ns.UI.questTip
                check(tip.mockPoint[1] == "LEFT" and tip.mockPoint[3] == "RIGHT", "the tooltip opens to the right when it fits")
                local parts = tip.rows
                check(tip:IsShown() and tip.owner == lines[1] and GameTooltip.mockOwner == previousTip
                    and parts[1].text:GetText() == lines[1].label:GetText()
                    and parts[2].text:GetText() == "Recover the missing supplies.",
                    "the Famulus tooltip shows the coloured title and brief without changing GameTooltip")
                check(parts[3].text:GetText() == "Objectives" and parts[4].text:GetText() == "Supplies"
                    and parts[4].count:GetText() == "2/5" and not parts[4].icon:IsShown()
                    and parts[5].text:GetText() == "Report back" and parts[5].icon:IsShown(),
                    "local progress appears once with a check for finished objectives")
                check(parts[8].iconEdge:IsShown() and parts[8].icon:GetWidth() == ns.UI.iconSize.item
                    and parts[5].icon:GetWidth() == ns.UI.iconSize.inline
                    and (not parts[5].iconEdge or not parts[5].iconEdge:IsShown()),
                    "reward items have a fine edge while completed objectives use a plain check")
                check(tip.divider:IsShown() and parts[6].text:GetText() == "Rewards"
                    and parts[7].text:GetText() == "4400 XP" and parts[7].count:GetText() == "1500 copper"
                    and parts[8].text:GetText() == "|cff00ff00Item 1|r" and parts[8].count:GetText() == "×2"
                    and parts[9].icon:IsShown() and parts[10].text:GetText() == "Choose one item"
                    and parts[13].text:GetText() == "|cff00ff00Choice 3|r" and not parts[13].count:IsShown(),
                    "the divider precedes XP, coins, guaranteed items and spaced quality-coloured choices")
                local UI, colors = ns.UI, {}
                local function record(region, r, g, b)
                    colors[region] = { r, g, b }
                end
                local function matches(region, token)
                    local c, expected = colors[region], UI.colors[token]
                    return c and c[1] == expected[1] and c[2] == expected[2] and c[3] == expected[3]
                end
                local title, partial, done = parts[1].text, parts[4].count, parts[5].count
                title.SetTextColor, partial.SetTextColor, done.SetTextColor = record, record, record
                for _, skin in ipairs({ "bronze", "modern" }) do
                    UI.SetSkin(skin)
                    supplies.text, supplies.numFulfilled = "Supplies: 0/5", 0
                    UI.ShowQuestTip(lines[1])
                    check(matches(partial, "textDim") and matches(done, "levelClose"),
                        skin .. " dims untouched counters and marks finished ones green")
                    supplies.text, supplies.numFulfilled = "Supplies: 2/5", 2
                    UI.ShowQuestTip(lines[1])
                    check(matches(partial, "accent") and matches(title, "title")
                        and title.font == (skin == "bronze" and STANDARD_TEXT_FONT or UI.fonts.medium),
                        skin .. " uses its title colour, font and progress accent")
                    local aligned = title.fontSize == 13
                    for i = 2, tip.used do
                        aligned = aligned and parts[i].text.fontSize == lines[1].label.fontSize
                            and parts[i].count.fontSize == lines[1].label.fontSize
                    end
                    check(aligned, skin .. " matches quest tooltip text sizes to the readiness card")
                end
                title.SetTextColor, partial.SetTextColor, done.SetTextColor = nil, nil, nil
                local height = tip:GetHeight()
                lines[2].scripts.OnEnter(lines[2])
                lines[1].scripts.OnLeave(lines[1])
                check(tip:IsShown() and tip.owner == lines[2] and tip:GetHeight() < height and not tip.divider:IsShown()
                    and parts[3].text:GetText() == "Another objective" and not parts[3].count:IsShown()
                    and not parts[4]:IsShown() and not parts[13]:IsShown(),
                    "moving to a shorter quest clears previous rewards and ignores a late leave")
                lines[2].scripts.OnHide(lines[2])
                check(not tip:IsShown() and not tip.owner, "hiding the active line closes the tooltip")
                UIParent.GetWidth = function() return 700 end
                lines[3].scripts.OnEnter(lines[3])
                check(tip.mockPoint[1] == "RIGHT" and tip.mockPoint[3] == "LEFT"
                    and tip.divider:IsShown() and parts[4].text:GetText() == "Choose one item" and tip.used == 6,
                    "near the right edge, choices appear on the left without an empty fixed rewards section")
                lines[3].scripts.OnLeave(lines[3])
                UIParent.GetWidth = screenWidth
                log.GetQuestObjectives, log.GetLogIndexForQuestID = oldObjectives, oldIndex
                GetQuestLogQuestText, GetQuestLogRewardXP, GetQuestLogRewardMoney, GetMoneyString, ColorManager = nil, nil, nil, nil, nil
                GetNumQuestLogRewards, GetQuestLogRewardInfo, GetNumQuestLogChoices, GetQuestLogChoiceInfo = nil, nil, nil, nil
            end
            local toggle, tone, arrowTop = rows[1].more
            mock.Click(toggle)
            local setTone = toggle.SetTone
            toggle.SetTone = function(self, token)
                tone = token
                setTone(self, token)
            end
            toggle.icon.SetTexCoord = function(_, left, right, top) arrowTop = top end
            toggle.scripts.OnEnter(toggle)
            check(tone == "accent" and not toggle.ground, "the quest toggle highlights on hover without a frame")
            mock.Click(toggle)
            check(arrowTop == 1 and toggle.label:GetText() == "Quests in common (4)", "expanded quests point up")
            toggle.scripts.OnLeave(toggle)
            mock.Click(toggle)
            check(tone == "textDim" and arrowTop == 0 and not lines[4]:IsShown(),
                "the collapsed toggle points down and returns to dim text on leave")
            mock.Click(toggle)
            toggle.SetTone, toggle.icon.SetTexCoord = setTone, nil
            check(lines[4]:IsShown() and lines[4].label:GetText() == "Fourth" and not lines[5],
                "expanding lists the remaining shared open quests")
            local before = #told
            mock.state.completed[101] = true
            mock.Fire("QUEST_LOG_UPDATE")
            mock.Fire("QUEST_LOG_UPDATE")
            mock.Advance(0.8)
            check(#told == before + 1 and told[#told] == "all:1~B~quest,dungeon~90~" .. stamp .. "~103:56,96139,173:386"
                and lines[1].questID == 56 and lines[1]:IsShown() and rows[1].more.label:GetText() == "Quests in common (3)",
                "completion updates both directions once without republishing the plan")
            mock.Fire("QUEST_LOG_UPDATE")
            mock.Advance(0.8)
            check(#told == before + 1, "unchanged quest sets stay silent")
            local originalPlan = readiness.Own()
            readiness:PLAYER_LOGOUT()
            mock.state.playerGUID = "Player-1-OTHER"
            readiness:OnEnable()
            ns:Fire("FRIEND_HELLO", "Mira")
            check(not readiness.Own() and told[#told] == "Mira:1~B~~",
                "another character shares neither the plan nor the owner's quest IDs")
            readiness:PLAYER_LOGOUT()
            mock.state.playerGUID = nil
            readiness:OnEnable()
            check(readiness.Own() == originalPlan and originalPlan.zone == 103 and originalPlan.dungeon == 90,
                "a short switch preserves the original character's destinations")
            local bad = codec.DecodeReadiness("quest", "", nil, "103:12e5:34")
            check(not bad.zone and not bad.outdoor and not bad.instance, "invalid IDs do not invalidate the base plan")
            local ids = {}
            for i = 1, 100 do ids[i] = 100000 + i end
            local wire = codec.EncodeReadiness({ "quest", "dungeon" }, 90, stamp, 103, ids, ids)
            check(#wire <= 255 and wire:match("%d%d%d%d%d%d:$"), "oversize messages end on whole IDs")
            for _, roles in ipairs({ "t", "h", "d", "th", "td", "hd", "thd" }) do
                local encoded = codec.EncodeReadiness({ "dungeon" }, nil, nil, nil, nil, nil, roles)
                local _, _, kinds, map, at, quests, suffix = codec.Decode(encoded)
                local decoded = codec.DecodeReadiness(kinds, map, at, quests, suffix)
                check(decoded.roles == roles and not decoded.updatedAt and not decoded.zone and not decoded.dungeon,
                    "roles round trip without a map, timestamp or quests: " .. roles)
            end
            wire = codec.EncodeReadiness({ "quest", "dungeon" }, 90, stamp, 103, ids, ids, "thd")
            check(#wire <= 255 and wire:match("%d%d%d%d%d%d:~thd$"), "large quest lists leave room for all roles")
            check(not codec.DecodeReadiness("quest", "", nil, nil, "t").roles, "ignore roles without a dungeon")
            for _, invalid in ipairs({ "", "tt", "dt", "T", "thdx", "1", "|c" }) do
                local plan = codec.DecodeReadiness("dungeon", "90", nil, "::386", invalid)
                check(not plan.roles and plan.instance[1] == 386, "bad role data leaves the rest intact")
            end
            local locale = mock.state.locale
            mock.state.locale = "deDE"
            mock.state.quests = { { isHeader = true, title = "Das Verlies" }, { questID = 387, title = "Inside" } }
            readiness.Set({ "dungeon" }, 34)
            check(told[#told]:find("~::387", 1, true), "the German Stockade header works with an English addon")
            mock.state.locale = locale
            mock.state.quests, mock.state.completed = savedQuests, savedDone
        end
        plan("Kael Dornhain-Realm", "pvp")
        enable("readiness", false)
        sharing.enabled, sharing.Tell, sharing.TellAll = real[1], real[2], real[3]
        mock.Advance(0.1)
        check(not badge:IsShown() and card:IsShown() and card.text:GetText() == "Turn on “Share plans” in " .. ns.UI.Colored("accent", "Readiness » Settings")
            .. " to let other players know what you’d like to do."
            and not card.primary:IsShown(), "switched off, the card says how to switch it on: " .. card.text:GetText())
        mock.Click(card.second)
        check(detail.current.id == "readiness" and not ns.features.readiness.enabled,
            "the readiness notice opens its sharing switch without enabling it")
        mock.Advance(65) -- the wait for the new texts' fonts ends
    end)()
    enable("nearbyFriends", false)
    mock.Click(navButton("Campfire"))
    mock.Click(pageTab("Nearby"))
    mock.Advance(0.1)
    check(not window.nearby:IsShown() and not window.railScroll:IsShown() and not window.railDivider:IsShown() and visibleRows()[1] and visibleRows()[1].item.kind == "info",
        "switched off, the tab says how to switch it on")
    ns:SetOption("categories", "campfire", false)
    mock.Advance(0.1)
    check(not navButton("Readiness").pill:IsShown() and not navButton("Exchange").pill:IsShown(),
        "the Campfire switch leaves Readiness and Exchange independent")
    ns:SetOption("categories", "campfire", true)
    check(ns:CountRegisteredEvents() == eventsBefore and mock.ActiveTimers() <= timersBefore + 1,
        "switched off, it listens to nothing and its ticker stops")

    SlashCmdList.FAMULUS("")
    Aliases.Set("Kael Dornhain", nil)
    FamulusDB.fellows = nil
    Feed.Clear()
    setState(stateBefore)
end

---------------------------------------------------------------------------
section("Pictures of the settings")
---------------------------------------------------------------------------

if not window:IsShown() then
    SlashCmdList.FAMULUS("")
end
mock.Advance(0.1)
-- A function of its own: the main chunk has no room for more locals.
;(function()
    local stage = window.detail.stage
    local PAGES = { "area_chronicle", "area_campfire", "area_readiness", "area_exchange", "area_aliases", "cat_general" }
    -- Every entry of every settings tab, in every language: its picture is
    -- drawn, and nothing goes wrong on the way.
    for _, language in ipairs(ns:GetLocaleCodes()) do
        ns:SetOption("general", "language", language)
        mock.Advance(0.1)
        local drawn, missing = 0, {}
        for _, page in ipairs(PAGES) do
            mock.Click(navButton(ns.L[page]))
            mock.Advance(0.1)
            local gear = tabButton(ns.L.cat_general)
            if page ~= "cat_general" then
                check(gear and gear.gear:IsShown() and gear.mockPoint[1] == "BOTTOMRIGHT"
                    and not gear.selected, "right-aligned settings for " .. page .. " in " .. language)
                check(window.area.icon:IsShown() and not window.area.symbol:IsShown()
                    and window.area.name:GetText() == ns.L[page] and window.area.desc:GetText() == ns.L[page .. "_desc"]
                    and window.area.desc:GetStringWidth() <= window.area.desc:GetWidth(),
                    "the feature header fits in " .. language .. " on " .. page)
                if page == "area_exchange" or page == "area_readiness" then
                    check(tabButton(ns.L.ui_tab_overview).selected, "sidebar opens the overview in " .. language)
                end
            end
            for _, button in ipairs(window.tabs.buttons) do
                if button:IsShown() then
                    mock.Click(button)
                    mock.Advance(0.1)
                    if window.list and window.list:IsShown() then
                        for _, entry in ipairs(visibleEntries()) do
                            mock.Click(entry)
                            mock.Advance(0.05)
                            local name = entry.entry.item.preview
                            if name == "mailAssistant" then
                                local preview = stage.scenes[name].panel
                                check(preview and preview.title:GetText() == ns.L.o_exchange_mail
                                    and preview.note:GetText() == ns.L.ui_mail_bags
                                    and not preview.close and not preview.scroll,
                                    "mail preview uses the localized panel without live controls in " .. language)
                            end
                            if name and stage:IsShown() and stage.current == name and stage.scenes[name]:IsVisible() then
                                drawn = drawn + 1
                            else
                                missing[#missing + 1] = entry.label:GetText()
                            end
                        end
                    end
                end
            end
        end
        check(#missing == 0 and drawn >= 20, "in " .. language .. " every entry of every settings tab has its picture (" .. drawn
            .. " drawn; without: " .. table.concat(missing, ", ") .. ")")
    end
    ns:SetOption("general", "language", "auto")
    mock.Advance(0.1)

    -- Chooses an entry by its name; returns the scene of its picture.
    local function choose(page, tab, label)
        mock.Click(navButton(ns.L[page]))
        mock.Advance(0.05)
        mock.Click(tabButton(ns.L[tab]))
        mock.Advance(0.05)
        for _, entry in ipairs(visibleEntries()) do
            if entry.label:GetText() == label then
                mock.Click(entry)
                mock.Advance(0.05)
                return stage.scenes[stage.current], entry
            end
        end
    end
    local function pictureStories()
        local list = {}
        for _, frame in ipairs(mock.frames) do
            if frame.story and frame:IsVisible() and inPicture(frame) then
                list[#list + 1] = frame.story
            end
        end
        return list
    end
    local function set(section, key, value)
        ns:SetOption(section, key, value)
        mock.Advance(0.1)
    end

    -- Chronicle: its own book with samples.
    choose("area_chronicle", "cat_general", ns.L.f_ownJourney)
    local stories = pictureStories()
    check(stage.current == "book" and #stories == 2 and stories[1].title == "Reached level 40" and stories[1].big
        and stories[1].content == ns.UI.ChronicleCard and stories[1].onClick == nil,
        "record my journey: the chronicle's own book, the player's level-up as its milestone, nothing to click")
    choose("area_chronicle", "cat_general", ns.L.f_friends)
    stories = pictureStories()
    check(stage.current == "friends" and #stories == 2 and stories[1].chip.text == "Mira Stormfeather"
        and stories[2].chip.text ~= nil, "follow my friends: their level-ups, each with the friend's name")
    choose("area_chronicle", "cat_general", ns.L.g_chronicleNames)
    check(stage.current == "names" and pictureStories()[1].chip.text == "Dad (Borin Ironbeard)",
        "a friend under an alias, the name behind it: " .. tostring(pictureStories()[1].chip.text))
    set("general", "chronicleNames", false)
    check(pictureStories()[1].chip.text == "Dad", "without the name")
    set("general", "chronicleNames", true)
    local share = choose("area_chronicle", "cat_general", ns.L.f_sharing)
    check(stage.current == "share" and not share.pills[1]:IsShown() and share.crests[1]:GetAlpha() < 1
        and share.names[2]:GetText() == "Mira Stormfeather", "share with friends, while it is off: faint, nothing travels")
    set("sharing", "enabled", true)
    check(share.pills[1]:IsShown() and share.pills[1].text:GetText() == "Level 40" and share.pills[2].text:GetText() == "Challenge"
        and share.caption.text:GetText() == "Only to friends and guild", "switched on, news goes both ways")
    -- The live feed's cards with their button to react, as in the feed, while reactions are on.
    mock.Click(navButton(ns.L.cat_general))
    mock.Click(tabButton(ns.L.ui_tab_widget))
    mock.Advance(0.05)
    local feed = stage.scenes.feed
    check(stage.current == "feed" and not feed.cards[1].mouseMotionEnabled and feed.cards[1].react:IsShown() and not feed.cards[1].react.mouseEnabled,
        "with reactions on, a friend's card shows its button, which catches no mouse here")
    ns.UI.Previews.Focus(stage, "death")
    check(feed.cards[1].actionButtons[1]:IsShown() and not feed.cards[1].actionButtons[1].mouseEnabled
        and feed.cards[1].actionButtons[1].reactionIcon == "help", "pointed at deaths, the card shows the button to offer help too")
    ns.UI.Previews.Focus(stage, nil)
    set("sharing", "enabled", false)
    check(not feed.cards[1].react:IsShown(), "without them, none")

    -- Fellows: the overview's tiles; their options as lists.
    local fellows = choose("area_campfire", "cat_general", ns.L.f_rememberFellows)
    check(stage.current == "fellows" and fellows.tiles[1].name:GetText() == "Mira Stormfeather" and fellows.tiles[3].numeral:GetText() == "III"
        and not fellows.list:IsShown(), "remember fellows: the three closest as the overview's tiles")
    local function optionRow(key)
        for _, row in ipairs(visibleRows()) do
            if row.item.optionKey == key then
                return row
            end
        end
    end
    local raids = optionRow("raids")
    raids.scripts.OnEnter(raids)
    check(fellows.list:IsShown() and not fellows.holder:IsShown() and not fellows.list.rows[1].out and not fellows.list.rows[2].out
        and fellows.list.rows[3].out, "pointed at, \"raids\" shows which groups count")
    raids.scripts.OnLeave(raids)
    check(fellows.holder:IsShown() and not fellows.list:IsShown(), "and the tiles come back")
    set("rememberFellows", "friendsOnly", true)
    local only = optionRow("friendsOnly")
    only.scripts.OnEnter(only)
    check(fellows.list.rows[4].out and fellows.list.rows[4].note:GetText() == "not remembered" and not fellows.list.rows[1].out,
        "\"friends and guild only\": a stranger from a random group is not remembered")
    only.scripts.OnLeave(only)
    set("rememberFellows", "friendsOnly", false)
    local tidy = choose("area_campfire", "cat_general", ns.L.ui_fellow_tidy)
    check(stage.current == "tidy" and not tidy.list.rows[1].out and tidy.list.rows[3].out and tidy.list.rows[4].out
        and tidy.list.rows[3].strike:IsShown(), "tidying up: who goes is struck out")
    -- Who is nearby: the feature's own cards on the feed's place.
    local near = choose("area_campfire", "cat_general", ns.L.f_nearbyFriends)
    check(stage.current == "nearby" and near.cards[1].head:GetText() == "Kael and Mira" and near.cards[1].title:GetText() == "Also in Tanaris"
        and near.cards[2].head:GetText() == "Borin" and near.cards[2].title:GetText() == ns.L.ui_near_came:format("Tanaris")
        and near.cards[1]:GetAlpha() < 1,
        "who is nearby, while it is off: its cards, faint: " .. near.cards[1].title:GetText())
    set("nearbyFriends", "enabled", true)
    set("nearbyFriends", "guild", false)
    check(near.cards[1]:GetAlpha() == 1 and near.cards[1].head:GetText() == "Mira" and near.cards[1].title:GetText() == "Also in Tanaris",
        "switched on, without the guild: only friends")
    local cities = optionRow("cities")
    cities.scripts.OnEnter(cities)
    check(near.cards[1].head:GetText() == "Mira" and near.cards[1].title:GetText() == ns.L.ui_near_came:format("Stormwind")
        and near.cards[1]:GetAlpha() < 1
        and near.caption.text:GetText() == "Not in cities and inns", "pointed at \"cities\": a card in a city, faint while it would not come")
    cities.scripts.OnLeave(cities)
    set("nearbyFriends", "guild", true)
    set("nearbyFriends", "enabled", false)

    -- Aliases: the game's own places, with the alias where the feature puts it.
    local tooltip = choose("area_aliases", "cat_general", ns.L.f_tooltipAliases)
    check(stage.current == "tooltip" and tooltip.tip.title:GetText() == "Borin Ironbeard" and tooltip.tip.alias:GetText() == "Dad"
        and tooltip.tip.label:GetText() == ns.L.tt_alias and tooltip.tip.outline:IsShown(), "the tooltip with the alias line")
    set("tooltipAliases", "enabled", false)
    check(not tooltip.tip.alias:IsShown(), "switched off, without it")
    set("tooltipAliases", "enabled", true)
    local menu = choose("area_aliases", "cat_general", ns.L.f_aliasMenu)
    check(stage.current == "menu" and menu.menu.entries[3]:GetText() == ns.L.menu_alias_set and menu.menu.outline:IsShown(),
        "the player menu with the feature's entry")
    local bnet = choose("area_aliases", "cat_general", ns.L.f_accountAliases)
    check(stage.current == "bnet" and bnet.card.name:GetText() == "Dad" and bnet.card.note:GetText() == ns.L.ui_preview_bnet_note,
        "a Battle.net friend under the alias")

    -- Settings.
    local areas = choose("area_campfire", "cat_general", ns.L.area_campfire)
    check(stage.current == "areas" and not areas.panel.rows[2].badge:IsShown(), "the main features in the sidebar")
    set("categories", "campfire", false)
    check(areas.panel.rows[2].badge:IsShown() and areas.panel.rows[2].badge.text:GetText() == "OFF", "a switched-off one marked OFF")
    set("categories", "campfire", true)
    local clock = choose("cat_general", "ui_tab_language", ns.L.g_timeFormat)
    check(stage.current == "time" and clock.cards[1].example:GetText() == "19:05 – 21:40" and clock.cards[2].example:GetText() == "7:05 PM – 9:40 PM"
        and clock.cards[1].shape.border.token == "accentLine" and clock.cards[2].shape.border.token == "cardBorder",
        "both clocks on an evening of play, the one chosen in the accent")
    set("general", "timeFormat", "12h")
    check(clock.cards[2].shape.border.token == "accentLine" and clock.cards[1].shape.border.token == "cardBorder", "the 12-hour clock chosen")
    set("general", "timeFormat", "24h")
    local dates = choose("cat_general", "ui_tab_language", ns.L.g_dateFormat)
    local today = date("%Y-%m-%d")
    check(stage.current == "date" and #dates.cards == 4 and dates.cards[1].example:GetText() == today
        and dates.cards[1].small:GetText() == "YYYY-MM-DD  ·  " .. ns.L.ui_preview_date_auto and dates.cards[1].shape.border.token == "accentLine"
        and dates.cards[3].small:GetText() == "MM/DD/YYYY",
        "every order with today's date, the language's one chosen: " .. dates.cards[1].small:GetText())
    set("general", "dateFormat", "{d}.{m}.{y}")
    check(dates.cards[2].shape.border.token == "accentLine" and dates.cards[2].small:GetText() == "DD.MM.YYYY"
        and dates.cards[1].shape.border.token == "cardBorder", "a chosen order in the accent, without the note")
    set("general", "language", "deDE")
    check(dates.cards[2].small:GetText() == "TT.MM.JJJJ", "the order in letters of the language")
    set("general", "language", "auto")
    set("general", "dateFormat", "auto")
    local lang = choose("cat_general", "ui_tab_language", ns.L.g_language)
    local function chosenPills()
        local chosen, names = {}, {}
        for _, pill in ipairs(lang.pills) do
            names[#names + 1] = pill.label:GetText()
            if pill.shape.border.token == "accentLine" then
                chosen[#chosen + 1] = pill.code
            end
        end
        return table.concat(chosen, " "), table.concat(names, " ")
    end
    local chosen, names = chosenPills()
    check(stage.current == "lang" and #lang.pills == #ns:GetLocaleCodes() and chosen == "enUS"
        and names == "English Deutsch Español Français Italiano"
        and lang.card.tagline:GetText() == "Together through Azeroth",
        "every language offered by its own name, the one shown chosen, the tagline in it: " .. names)
    set("general", "language", "frFR")
    chosen = chosenPills()
    check(chosen == "frFR" and lang.card.tagline:GetText() == ns.locales.frFR.ui_tagline
        and lang.card.small:GetText() == "Français", "chosen by hand, French: " .. lang.card.tagline:GetText())
    -- A language chosen before it was taken out of the list speaks the
    -- client's, and the dropdown says so.
    set("general", "language", "ukUA")
    local languageEntry
    for _, entry in ipairs(visibleEntries()) do
        if entry.label:GetText() == ns.L.g_language then
            languageEntry = entry
        end
    end
    check(ns:GetLocaleCode() == "enUS" and languageEntry and languageEntry.entry.item.get() == "auto",
        "a saved language that is not offered reads and speaks as the game client")
    set("general", "language", "auto")
    local chatfam = choose("cat_general", "ui_tab_general", ns.L.g_chatOutput)
    local function line(index)
        local parts = chatfam.lines[index]
        return parts[1]:GetText() .. parts[2]:GetText() .. parts[3]:GetText()
    end
    check(stage.current == "chatfam" and line(3) == "Famulus: Alias for Borin Ironbeard removed." and chatfam.lines[3].outline:IsShown(),
        "the addon's own line in the chat, as it writes it: " .. line(3))
    set("general", "chatOutput", false)
    check(line(3) == "[Guild] [Borin Ironbeard]: Who's coming to Uldaman?" and not chatfam.lines[4][1]:IsShown(), "switched off, without it")
    set("general", "chatOutput", true)
    local minimap = choose("cat_general", "ui_tab_general", ns.L.g_minimapButton)
    check(stage.current == "minimap" and minimap.button:IsShown() == (ns:GetOption("general", "minimapButton") == true),
        "the minimap, with the button while it is on")
    local profile = choose("cat_general", "ui_tab_general", ns.L.g_charProfile)
    check(stage.current == "profile" and profile.boxes[1].pills[1]:IsShown() and profile.boxes[2].empty:IsShown(),
        "settings for all characters, this one among them")
    local accent = choose("cat_general", "ui_tab_appearance", ns.L.g_accent)
    check(stage.current == "accent" and #accent.schemes == 5 and accent.schemes[1].shape.border.token == "schemeAccent_lemon"
        and accent.schemes[2].shape.border.token == "cardBorder", "every colour scheme in small, the chosen one in its accent")
    local embers = choose("cat_general", "ui_tab_appearance", ns.L.g_embers)
    check(stage.current == "embers" and embers.embers.wanted and embers.embers.playing and not embers.caption:IsShown(), "the sparks rise")
    set("general", "embers", false)
    check(not embers.embers.playing and embers.caption.text:GetText() == "Off: nothing moves", "and stop")
    set("general", "embers", true)
    local scale = choose("cat_general", "ui_tab_appearance", ns.L.g_windowScale)
    local chosen
    for _, frame in ipairs(scale.frames) do
        if frame:IsShown() and frame.outlineOn:IsShown() then
            chosen = frame.label:GetText()
        end
    end
    check(stage.current == "scale" and chosen == "90%", "the window at a few sizes, the chosen one marked")
    local known = true
    for _, token in ipairs({ "skyTop", "skyLow", "star", "moonRim", "moonBlue", "chatFamulus", "tooltipFill", "classWARRIOR",
        "minimapRim", "schemeWindow_mint", "schemeAccent2_amber", "bnetBlue" }) do
        known = known and ns.UI.colors[token] ~= nil
    end
    check(known, "the pictures' colours are in the theme")
end)()
mock.Click(navButton("Aliases"))

---------------------------------------------------------------------------
section("Self-test")
---------------------------------------------------------------------------

local function findCheck(result, group, name)
    for _, entry in ipairs(result.checks) do
        if entry.group == group and entry.name == name then
            return entry
        end
    end
end

check(FamulusDB.selfTest == nil and FamulusDB.dev == nil, "nothing is tested or logged unless asked for")
local eventsBefore, framesBeforeTest = ns:CountRegisteredEvents(), #mock.frames
setState({})
SlashCmdList.FAMULUS("test")
local result = FamulusDB.selfTest
check(type(result) == "table" and result.schema == 1, "/fam test stores a report")
check(result.client.toc == "16001" and result.client.version == "1.60.1", "report names the client build")
check(mock.chat[1]:find("Self-test", 1, true) ~= nil, "summary line in chat: " .. tostring(mock.chat[1]))
check(#mock.chat <= 9, "chat output is capped (got " .. #mock.chat .. " lines)")
check(result.summary.ok + result.summary.warn + result.summary.fail == #result.checks, "summary counts every check")
check(result.summary.fail == 0, "no check fails against the mock (got " .. result.summary.fail .. ")")
for _, feature in ipairs(ns.featureList) do
    check(findCheck(result, "feature", feature.id) ~= nil, "report covers feature " .. feature.id)
end
check(findCheck(result, "api", "C_Timer.After").status == "ok", "present API is reported ok")
check(findCheck(result, "skin", "bronze").status == "ok", "the bronze look's atlases and layouts are asked of the client")
check(findCheck(result, "api", "MenuUtil").status == "warn", "API missing from the client is a warning")
check(findCheck(result, "api", "GetItemInfo").status == "ok", "removed API is confirmed as removed")
check(findCheck(result, "api", "UnitIsInMyGuild").status == "ok" and findCheck(result, "names", "guild roster").detail == "not in a guild"
    and findCheck(result, "names", "friends list").detail == "0 friends, 0 with a GUID",
    "the report says how friends list and guild roster look, without names")
check(findCheck(result, "names", "online notices").status == "ok", "the report says whether the online and offline notices name the player as expected: "
    .. findCheck(result, "names", "online notices").detail)
setState({ guild = { { name = "Ena Fremd", guid = "Player-1-ENA", online = true }, { name = "Tom Hartwig" } } })
SlashCmdList.FAMULUS("test")
result = FamulusDB.selfTest
check(findCheck(result, "names", "guild roster").detail == "2 members (nil online), 1 listed as offline, 1 with a GUID",
    "for the guild: how many, how many offline, how many with a GUID: " .. findCheck(result, "names", "guild roster").detail)
setState({ bnFriends = {
    { battleTag = "Bo#1", games = { { characterName = "Borin Eisenbart" } } },
    { battleTag = "Pv#2", games = { { characterName = "Rhea Dunkelhain", mode = "PvP" } } },
    { battleTag = "Xx#3", games = { { characterName = "Odd Presence", richPresence = "Tanaris" } } },
} })
SlashCmdList.FAMULUS("test")
result = FamulusDB.selfTest
check(findCheck(result, "names", "Battle.net modes").status == "ok" and findCheck(result, "names", "Battle.net modes").detail
    == "own mode Normal; friends: Normal 1, PvP 1, 1 without; faction named for 3",
    "for Battle.net's modes: the player's own, the friends', the factions, without names: "
    .. findCheck(result, "names", "Battle.net modes").detail)
mock.state.noOwnGame = true
SlashCmdList.FAMULUS("test")
result = FamulusDB.selfTest
check(findCheck(result, "names", "Battle.net modes").status == "warn", "without the player's own mode the report warns")
mock.state.noOwnGame = nil
setState({})
C_Item.GetItemInfoInstant = nil
SlashCmdList.FAMULUS("test")
result = FamulusDB.selfTest
check(result.idle.events == eventsBefore and ns:CountRegisteredEvents() == eventsBefore, "the test registers no events")
check(#mock.frames - framesBeforeTest == 2, "the test creates one hidden probe frame, with a Cooldown in it")
SlashCmdList.FAMULUS("test")
check(#mock.frames - framesBeforeTest == 2, "and reuses them on the next run")
check(findCheck(result, "chronicle", "ability spells").status == "warn" and findCheck(result, "chronicle", "special items").status == "warn",
    "without the API to look them up, the chronicle's IDs stay unchecked, and the report says so")
;(function() -- Recipe knowledge belongs to the active character, independent of any open trade view.
    local service = ns.RecipeService
    local book, trade, professions = C_SpellBook, C_TradeSkillUI, mock.state.professions
    local seen, count, skills = {}, 0, 0
    for skill, catalog in pairs(service.spells) do
        skills = skills + 1
        check(ns.ExchangeService.Supported(skill), "recipe catalog has a supported skill line")
        for item, spell in pairs(catalog) do
            assert(type(item) == "number" and item > 0 and type(spell) == "number" and spell > 0 and not seen[item])
            local rank = service.RequiredRank(skill, item)
            assert(type(rank) == "number" and rank >= 1 and rank <= 300 and rank == math.floor(rank))
            seen[item], count = skill, count + 1
        end
    end
    check(count == 1495 and skills == 8, "catalog has unique corroborated teaching items across eight professions")
    for item in pairs(service.requiredRanks) do assert(seen[item], "rank without a teaching item") end
    check(service.RequiredRank(165, 2408) == 50 and service.RequiredRank(165, 4299) == 150
        and service.RequiredRank(185, 6325) == 1, "primary and secondary recipe learning ranks")
    check(service.RequiredRank(164, 2881) == 55 and service.RequiredRank(197, 254004) == 140
        and service.RequiredRank(197, 253886) == 50, "item requirements take precedence over recipe list values")
    check(service.RequiredRank(333, 6345) == 90 and service.RequiredRank(202, 7192) == 130,
        "reviewed requirements cover conflicting or missing scroll data")
    check(not service.RequiredRank(164, 2864) and not service.RequiredRank(197, 2881)
        and not service.RequiredRank(mock.SECRET, 2881) and not service.RequiredRank(164, mock.SECRET)
        and not service.RequiredRank(165, nil), "unknown or protected ranks never become zero")
    for _, sample in ipairs(ns.ProfessionService.recipeSamples) do
        check(service.Spell(sample[4], sample[1]) == sample[2]
            and ns.ExchangeService.recipeSkills[sample[3]] == sample[4], "diagnostic pair agrees with the catalog")
    end
    local sterling
    for _, sample in ipairs(ns.ProfessionService.recipeSamples) do
        if sample[1] == 251336 then sterling = sample[2] end
    end
    check(sterling == 1252233 and service.Spell(164, 10424) == 12259,
        "the live probe checks Sterling Silver Leggings separately from Silvered Bronze Leggings")
    check(not service.Spell(164, 2864) and not service.Spell(197, 2881)
        and not service.Spell(164, mock.SECRET) and not service.Spell(mock.SECRET, 2881),
        "ignore output items, other professions and secret values")
    mock.state.professions = { { id = 164, rank = 1, name = "Localized" } }
    local reads, known = 0, true
    C_SpellBook = { IsSpellKnown = function(spell)
        reads = reads + 1
        if spell == 2667 then return known end
        if spell == 2673 then return mock.SECRET end
        if spell == 12259 then error("not available") end
        return false
    end }
    C_TradeSkillUI = { IsTradeSkillLinked = function() return true end,
        GetRecipeInfo = function(id) return { learned = id ~= 2667 } end }
    check(service.Known(164, 2881) and not service.Known(197, 2598) and not service.Known(164, 0) and reads == 1,
        "a single mapped query reads only the player's own crafting spell, independent of a linked window")
    local items, checked, positives, unavailable = service.Snapshot(164)
    check(reads == 290 and checked == 289 and positives == 1 and unavailable == 2 and items[2881]
        and not items[5578] and not items[10424], "one skill only, with no manufactured knowledge after errors")
    known = false
    check(service.Known(164, 2881) == nil and not service.Snapshot(164)[2881], "relearning and character changes have no stale cache")
    known = true
    mock.state.professions[1].rank = 0
    check(not service.Known(164, 2881) and not service.Snapshot(164), "untrained professions do not confirm recipe knowledge")
    mock.state.professions[1].rank = 20
    C_SpellBook = nil
    check(not service.Known(164, 2881) and select(4, service.Snapshot(164)) == 289, "missing player data stays unknown")
    C_SpellBook, C_TradeSkillUI, mock.state.professions = book, trade, professions
end)()
;(function() -- The optional recipe diagnostic stays separate from ordinary self-tests.
    local previousReport = FamulusDB.selfTest
    local profession, modern = mock.state.professions, C_TradeSkillUI
    local instant, use = C_Item.GetItemInfoInstant, C_Item.GetItemSpell
    local count, link = GetNumTradeSkills, GetTradeSkillRecipeLink
    local sent, frames, events = #mock.sent, #mock.frames, ns:CountRegisteredEvents()
    check(not FamulusDB.recipeProbes, "ordinary checks never scan recipe data")
    SlashCmdList.FAMULUS("test recipes")
    local history = FamulusDB.recipeProbes
    check(history and history[1]:find("modern=?/0/0/0", 1, true), "missing profession APIs leave an unknown result")
    mock.state.professions = { { id = 197, rank = 25, name = "Localized name" } }
    C_Item.GetItemInfoInstant = function(id)
        if id == 2598 then return id, "ignored", "ignored", "", 0, 9, 2 end
        return id, nil, nil, nil, nil, mock.SECRET, mock.SECRET
    end
    C_Item.GetItemSpell = function(id)
        if id == 2598 then return "ignored", 483 end
        if id == 6325 then return "ignored", 7751 end
        return nil, mock.SECRET
    end
    local reads = 0
    GetNumTradeSkills = function() return 1000 end
    GetTradeSkillRecipeLink = function(i)
        reads = reads + 1
        if i == 1 then return "|Henchant:2389|h[Private]|h" end
        if i == 2 then return "|Hspell:7751|h[Private]|h" end
        if i == 3 then return mock.SECRET end
    end
    C_TradeSkillUI = {
        GetAllRecipeIDs = function() return { 2389, 7751, mock.SECRET, 123 } end,
        GetRecipeInfo = function(id)
            if id == 123 then error("unavailable") end
            if id == 2389 or id == 7751 then return { learned = id == 2389 } end
            return { learned = mock.SECRET }
        end,
    }
    SlashCmdList.FAMULUS("test recipes")
    local line = history[2]
    check(line:find("book197=0/300/0", 1, true) and not line:find("book164=", 1, true),
        "diagnostics separate spell book positives from potentially foreign learned flags")
    check(line:find("2598=9/2+/483?/+*", 1, true) and line:find("6325=?/??/7751+/-", 1, true),
        "numeric subclasses and use spells are independent of learned state: " .. line)
    check(reads == 64 and line:find("trade=1000/64/2/1", 1, true) and line:find("modern=4/4/1/1", 1, true)
        and line:find("errors=1", 1, true), "bounded reads separate missing, unlearned and learned data")
    for i = 1, 6 do SlashCmdList.FAMULUS("test recipes") end
    check(#history == 6 and not line:find("Private") and not line:find("Localized") and FamulusDB.selfTest == previousReport,
        "only six anonymous snapshots survive without replacing the self-test")
    check(#mock.frames == frames and #mock.sent == sent and ns:CountRegisteredEvents() == events,
        "the recipe probe creates no frames, subscriptions or outgoing messages")
    FamulusDB.recipeProbes = nil
    mock.state.professions, C_TradeSkillUI = profession, modern
    C_Item.GetItemInfoInstant, C_Item.GetItemSpell = instant, use
    GetNumTradeSkills, GetTradeSkillRecipeLink = count, link
end)()
do -- whether the client knows the chronicle's spells and items
    local unknownSpell, unknownItem = 2651, 5178
    C_Spell = { GetSpellName = function(id) return id ~= unknownSpell and "Spell" or nil end }
    C_Item.GetItemInfoInstant = function(id) return id ~= unknownItem and id or nil end
    result = ns:RunSelfTest(true)
    local spells, items = findCheck(result, "chronicle", "ability spells"), findCheck(result, "chronicle", "special items")
    check(spells.status == "warn" and spells.detail:find("2651 (elunesGrace)", 1, true) ~= nil and spells.detail:find("^1 of %d+ unknown")
        and items.status == "warn" and items.detail:find("5178", 1, true) ~= nil,
        "the report names the spells and items this client does not know: " .. spells.detail .. "; " .. items.detail)
    unknownSpell, unknownItem = nil, nil
    result = ns:RunSelfTest(true)
    check(findCheck(result, "chronicle", "ability spells").status == "ok" and findCheck(result, "chronicle", "special items").status == "ok",
        "and is content when it knows them all: " .. findCheck(result, "chronicle", "ability spells").detail)
    C_Spell, C_Item.GetItemInfoInstant = nil, function(id) return id end
end

-- A feature that needs API the client lacks is a failure in the report.
local needy = ns:NewFeature({ id = "fastLootProbe", category = "chronicle", requires = { "C_Nope.Missing" } })
mock.reset()
result = ns:RunSelfTest()
check(findCheck(result, "feature", "fastLootProbe").status == "fail" and result.summary.fail == 1, "missing required API fails the feature")
ns.features.fastLootProbe = nil
table.remove(ns.featureList)
check(needy.enabled == false, "the probe feature never ran")

-- Another addon in a version without what its feature needs (the regular Guildy, without the
-- fork's name API) is no failure: the feature is simply not offered.
do
    local api = GuildyAPI
    GuildyAPI = nil
    result = ns:RunSelfTest(true)
    local guildyCheck = findCheck(result, "feature", "guildyAliases")
    check(guildyCheck.status == "ok" and guildyCheck.detail:find("^addon Guildy lacks GuildyAPI%.RegisterNameFormatter") ~= nil
        and result.summary.fail == 0, "Guildy without its API is ok in the self-test, with the reason: " .. guildyCheck.detail)
    check(ns:BugReport():find("Cannot run: guildyAliases (Guildy without the API it needs)", 1, true) ~= nil,
        "the bug report says why it cannot run")
    GuildyAPI = api
    FamulusDB.selfTest = nil
end

-- Developer mode.
mock.reset()
SlashCmdList.FAMULUS("dev")
check(FamulusDB.dev == true and ns:CountRegisteredEvents() == eventsBefore + 8, "/fam dev starts listening for blocked actions and quests")
mock.Fire("ADDON_ACTION_BLOCKED", "OtherAddon", "UseAction()")
check(FamulusDB.devLog == nil, "other addons' blocked actions are ignored")
mock.Fire("ADDON_ACTION_BLOCKED", "Famulus", "StaticPopup_Hide()")
local warning = "Interface/AddOns/Famulus/Core/Init.lua:1: something"
mock.Fire("LUA_WARNING", warning)
mock.Fire("LUA_WARNING", "Interface/AddOns/Other/x.lua:1: something")
check(#FamulusDB.devLog == 2 and FamulusDB.devLog[1].text == "StaticPopup_Hide()"
    and FamulusDB.devLog[2].kind == "LUA_WARNING" and FamulusDB.devLog[2].text == warning,
    "own blocked actions and warnings are logged")
for i = 1, 150 do
    mock.Fire("ADDON_ACTION_FORBIDDEN", "Famulus", "call " .. i)
end
check(#FamulusDB.devLog == 100 and FamulusDB.devLog[100].text == "call 150", "the log keeps the newest 100 entries")
result = ns:RunSelfTest()
check(result.loggedProblems == 100, "the report says how many problems were logged")

-- The quest probe traces what the client tells about party members' quests, by unit and ID only.
do
    local mira = { name = "Mira", guid = "Player-1-MIRA", quests = { [101] = true } }
    setState({ quests = { 101, 102 }, group = { members = { mira, { name = "Borin", guid = "Player-1-BORIN" } } } })
    FamulusDB.devTrace = nil
    local function lastQuest()
        local trace = FamulusDB.devTrace or {}
        return trace[#trace] and trace[#trace].kind == "QUEST" and trace[#trace].text or nil
    end
    mock.Fire("UNIT_QUEST_LOG_CHANGED", "party1")
    check(lastQuest() == "party1 changed (visible yes, online yes) first look: +101", "first look at a member: " .. tostring(lastQuest()))
    mock.Fire("QUEST_TURNED_IN", 101, 0, 0)
    check(lastQuest() == "turned in 101, on it: party1", "a turn-in names who is still on it: " .. tostring(lastQuest()))
    mock.state.quests = { 102 }
    mira.quests, mira.far = { [102] = true }, true
    mock.Fire("UNIT_QUEST_LOG_CHANGED", "party1")
    check(lastQuest() == "party1 changed (visible no, online yes): -101 +102",
        "a quest the player turned in is still asked about: " .. tostring(lastQuest()))
    mock.Fire("UNIT_QUEST_LOG_CHANGED", "raid3")
    check(lastQuest() == "party1 changed (visible no, online yes): -101 +102", "only party members are traced")
    mock.Fire("QUEST_WATCH_UPDATE", 102)
    check(lastQuest() == "progress 102", "own progress is traced")
    local text = ""
    for _, entry in ipairs(FamulusDB.devTrace) do
        text = text .. entry.text
    end
    check(not text:find("Mira", 1, true) and not text:find("MIRA", 1, true), "the probe names nobody")
end
SlashCmdList.FAMULUS("dev")
check(FamulusDB.dev == nil and FamulusDB.devLog == nil and ns:CountRegisteredEvents() == eventsBefore, "/fam dev again stops and clears the log")
FamulusDB.selfTest = nil

-- With developer mode saved from the last session, login starts both.
mock.Advance(13) -- cards of the live feed from the tests above run out
FamulusDB.dev = true
mock.reset()
ns:Fire("LOGIN")
check(ns:CountRegisteredEvents() == eventsBefore + 8 and FamulusDB.selfTest == nil, "login in developer mode listens, test waits for the UI")
mock.Advance(3.1)
check(type(FamulusDB.selfTest) == "table" and mock.ActiveTimers() == 0, "the self-test runs once, three seconds after login")
SlashCmdList.FAMULUS("dev")
FamulusDB.selfTest = nil
check(ns:CountRegisteredEvents() == eventsBefore, "idle cost is back to normal afterwards")

-- Developer sound browser. Test the audition separately from game audio.
do
    local kits, play, stop = SOUNDKIT, PlaySound, StopSound
    local played, stopped = {}, {}
    SOUNDKIT = { TEST_FANFARE = 123456, TEST_ALIAS = 123456, OTHER = 54321 }
    PlaySound = function(id, channel)
        played[#played + 1] = id
        return id ~= 999 and channel == "SFX", 42
    end
    StopSound = function(handle) stopped[#stopped + 1] = handle end
    local browser = ns.UI.SoundBrowser
    check(not browser.Frame(), "sound browser is lazy")
    SlashCmdList.FAMULUS("sounds")
    check(not browser.Frame() and not ns:IsDevMode(), "sounds stays unavailable outside developer mode")
    SlashCmdList.FAMULUS("dev")
    SlashCmdList.FAMULUS("sounds")
    local f = browser.Frame()
    local row = f.rows[1]
    check(f:IsShown() and #played == 0, "opening sounds is silent")
    local first = row.id
    mock.Click(f.next)
    check(row.id ~= first, "next page reuses sound rows")
    f.search.edit:SetText("test fanfare")
    check(row.id == 123456 and not f.rows[2]:IsShown(), "search by sound alias")
    mock.Click(row.play)
    check(played[1] == 123456, "play the selected sound kit")
    mock.Click(row.click)
    check(stopped[1] == 42 and #played == 1, "preview replaces playback with a click")
    mock.Click(f.stop)
    mock.Advance(.4)
    check(#played == 1 and stopped[2] == 1, "stop cancels the queued sound")
    f.search.edit:SetText("987654")
    mock.Click(row.favorite)
    mock.Click(row.click)
    mock.Advance(.4)
    check(played[2] == 987654, "play a direct ID after the click")
    mock.Click(f.close)
    check(stopped[#stopped] == 42, "close stops the browser sound")
    SOUNDKIT = nil
    SlashCmdList.FAMULUS("sounds")
    mock.Click(f.filter)
    check(row.id == 987654 and not f.rows[2]:IsShown(), "saved ID without SOUNDKIT")
    mock.Click(row.favorite)
    check(f.empty:IsShown(), "removing the last favorite clears the list")
    mock.Click(f.filter)
    f.search.edit:SetText("999")
    mock.Click(row.play)
    check(f.status:GetText():find(ns.L.ui_sounds_failed, 1, true), "failed audition is visible")
    mock.Click(row.click)
    SlashCmdList.FAMULUS("sounds")
    mock.Advance(.4)
    check(not f:IsShown() and #played == 3, "toggle closes and cancels pending play")
    SOUNDKIT = { BUTTON_CLICK = 501, TEST_SHORT = 502, TEST_LONG = 503 }
    SlashCmdList.FAMULUS("sounds")
    mock.Click(f.short)
    f.search.edit:SetText("501")
    check(f.empty:IsShown(), "click names are filtered before playback")
    f.search.edit:SetText("502")
    mock.Click(row.click)
    mock.Advance(1.08)
    mock.Fire("SOUNDKIT_FINISHED", 43)
    check(row:IsShown(), "ignore other sounds")
    mock.Fire("SOUNDKIT_FINISHED", 42)
    check(f.empty:IsShown(), "measure the sound without the introductory click")
    f.search.edit:SetText("503")
    mock.Click(row.play)
    mock.Click(f.stop)
    mock.Fire("SOUNDKIT_FINISHED", 42)
    check(not ns.global.shortSounds[503], "stopping early does not classify the sound")
    mock.Click(row.play)
    mock.Advance(1.1)
    mock.Fire("SOUNDKIT_FINISHED", 42)
    check(row:IsShown(), "long sound stays visible")
    mock.Click(f.short)
    f.search.edit:SetText("502")
    check(row:IsShown() and row.id == 502, "turning off the filter restores short sounds")
    mock.Click(row.click)
    local before = #played
    SlashCmdList.FAMULUS("dev")
    mock.Advance(.4)
    check(not f:IsShown() and #played == before, "leaving developer mode closes the browser and cancels playback")
    SlashCmdList.FAMULUS("sounds")
    check(not f:IsShown(), "a previously built browser stays closed outside developer mode")
    SOUNDKIT, PlaySound, StopSound = kits, play, stop
end

-- The bug report: what helps to find a bug, as text to copy into an issue, without names.
do
    setState({ units = { player = { name = "Ilsa", surname = "Kerbholz" } },
        guild = { { name = "Mel Sternlicht", online = true, guid = "Player-1-MEL" } } })
    mock.reset()
    SlashCmdList.FAMULUS("report")
    local Report = ns.UI.Report
    local dialog = Report.Frame()
    ;(function()
        local w, h = UIParent:GetWidth(), UIParent:GetHeight()
        local percent = ns:GetOption("general", "windowScale")
        ns:SetOption("general", "windowScale", 140)
        UIParent:SetSize(1280 / 1.2, 720 / 1.2)
        dialog.viewport:SetSize(UIParent:GetWidth(), UIParent:GetHeight())
        check(dialog.scale == (600 - 24) / 500, "an open standalone report fits a short viewport")
        UIParent:SetSize(w, h)
        dialog.viewport:SetSize(w, h)
        check(dialog.scale == 1.4, "the report restores the requested scale on a larger display")
        ns:SetOption("general", "windowScale", percent)
        check(dialog.scale == percent / 100, "the report follows scale changes while open")
    end)()
    local edit = dialog.edit
    local text = edit:GetText()
    check(Report.IsShown() and dialog.title:GetText() == "Bug report", "/fam report opens the bug report")
    check(#mock.chat == 0 and type(FamulusDB.selfTest) == "table", "it runs the self-test quietly, without a line in the chat")
    check(text:find("Famulus " .. ns.version .. ", client 1.60.1", 1, true) ~= nil and text:find("Data version " .. ns.DATA_VERSION .. ",", 1, true) ~= nil
        and text:find("\nOn: ", 1, true) ~= nil and text:find("\nSelf-test: ", 1, true) ~= nil
        and text:find("\nRunning: ", 1, true) ~= nil, "it names version, client, data version, features and self-test:\n" .. text)
    check(text:find("Developer mode is off: no log, no trace.", 1, true) ~= nil
        and dialog.hint:GetText():find(ns.L.ui_report_dev, 1, true) ~= nil,
        "without developer mode it says so, and the hint tells how to turn it on")
    check(dialog.hint:GetText():find("github.com/89pleasure/famulus/issues", 1, true) ~= nil, "the hint says where to paste it")
    check(mock.focus == edit and edit.highlighted and edit.multiLine, "the text is selected, ready for Ctrl+C")
    check(dialog.scroll.parent.ground.state == "focus" and dialog.scroll.parent.ground:Look().fill.token == "input",
        "the read-only report uses window field styling and keeps selection on focus")
    check(not text:find("Ilsa", 1, true) and not text:find("Kerbholz", 1, true) and not text:find("Mel", 1, true),
        "the report names nobody")
    check(edit:GetHeight() > 300 and dialog.scroll.content:GetHeight() == edit:GetHeight(), "the field scrolls as far as the text reaches")
    local warnings = FamulusDB.selfTest.summary.warn
    check(select(2, text:gsub("\n%[warn%] ", "")) == math.min(warnings, 40)
        and (warnings <= 40 or text:find("\n... and " .. (warnings - 40) .. " more", 1, true) ~= nil),
        "it lists at most 40 checks that are not ok, and says how many more there are")

    -- Read only: what is typed goes; a click selects it all again.
    edit.text, edit.highlighted = "typed", false
    edit.scripts.OnTextChanged(edit, true)
    check(edit:GetText() == text and edit.highlighted, "typing changes nothing, and the text is selected again")
    edit.highlighted = false
    edit.scripts.OnMouseUp(edit)
    check(edit.highlighted, "a click into the text selects it all again")
    edit.scripts.OnEscapePressed(edit)
    check(not Report.IsShown() and mock.focus ~= edit, "Escape closes it")

    -- In developer mode the log and the newest lines of the trace come along; "|" never does.
    SlashCmdList.FAMULUS("dev")
    ns:DevLog("SHARE", "throttled | again")
    ns:DevTrace("SEND", "sent H to AW-799")
    local frames = #mock.frames
    mock.reset()
    SlashCmdList.FAMULUS("report")
    text = edit:GetText()
    check(text:find("Developer log (1):", 1, true) ~= nil and text:find("SHARE  throttled / again", 1, true) ~= nil
        and text:find("Trace (the last 2 of 2 lines):", 1, true) ~= nil and text:find("SEND  sent H to AW-799", 1, true) ~= nil
        and not text:find("|", 1, true), "in developer mode the log and the trace come along, without \"|\":\n" .. text)
    check(not dialog.hint:GetText():find(ns.L.ui_report_dev, 1, true), "the hint no longer asks for developer mode")
    check(#mock.frames == frames, "the window is built once and reused")

    -- While sharing runs, it counts who is linked and what waits, never by name.
    enable("sharing")
    SlashCmdList.FAMULUS("report")
    text = edit:GetText()
    check(text:find("\nSharing: %d+ linked, %d+ friends and guild members online, %d+ messages waiting") ~= nil
        and text:find("sharing", 1, true) ~= nil, "with sharing on, the report counts its state")
    enable("sharing", false)
    SlashCmdList.FAMULUS("dev")
    dialog:Hide()

    -- "About" has a button for it.
    if not window:IsShown() then
        SlashCmdList.FAMULUS("")
    end
    mock.Click(navButton("About"))
    local row
    for _, each in ipairs(visibleRows()) do
        if each.item.id == "report" then
            row = each
        end
    end
    check(row ~= nil and row.label:GetText() == "Bug report" and row.action.label:GetText() == "Copy bug report",
        "\"About\" offers the bug report")
    mock.Click(row.action)
    check(Report.IsShown() and mock.focus == edit, "its button opens the report")
    dialog:Hide()
    window:Hide()
    FamulusDB.selfTest = nil
    setState({})
    check(ns:CountRegisteredEvents() == eventsBefore, "the report leaves nothing listening")
end

---------------------------------------------------------------------------
section("Saved settings")
---------------------------------------------------------------------------

enable("friends")
check(FamulusDB.profile.friends and FamulusDB.profile.friends.enabled == true, "a changed option is saved")
enable("friends", false)
check(FamulusDB.profile.friends == nil, "an option back on default is removed from the saved file")

-- A character profile starts as a copy of the account profile and then goes
-- its own way; switching restarts the features with the other choices.
local idleEvents = ns:CountRegisteredEvents()
ns:SetUseCharacterProfile(true)
check(ns:UsesCharacterProfile(), "the character profile can be switched on")
enable("friends")
check(ns.features.friends.enabled and FamulusCharDB.profile.friends.enabled == true and FamulusDB.profile.friends == nil,
    "its changes stay out of the account profile")
ns:SetUseCharacterProfile(false)
check(not ns.features.friends.enabled and ns:CountRegisteredEvents() == idleEvents,
    "switching back stops what only the character profile ran")
ns:SetUseCharacterProfile(true)
check(ns.features.friends.enabled, "and switching again starts it with the kept choices")
ns:SetUseCharacterProfile(false)
FamulusCharDB.profile = nil

do
    local ready, trade = ns.features.readiness, ns.features.exchange
    local oldGuild, oldTrade = mock.state.guild, FamulusCharDB.exchange
    mock.state.guild = { { name = "Mira Dawn", online = true } }
    FamulusCharDB.exchange = nil
    enable("exchange")
    local store = trade.Data()
    check(trade.Save({ { 4306 }, {} }, store), "a guild post exists before the profile switch")
    local before = #mock.sent
    enable("readiness")
    check(ready.Set({ "quest" }), "a saved plan exists before the profile switch")
    local plan = ready.Own()
    ns:SetUseCharacterProfile(true)
    check(ready.enabled and ready.Own() == plan, "switching to an enabled profile preserves the active plan")
    ns:SetUseCharacterProfile(false)
    check(ready.Own() == plan, "returning to the enabled account profile preserves the plan")
    check(trade.Data() == store and #mock.sent == before, "restarting exchange does not withdraw the post")
    FamulusCharDB.profile.exchange = { enabled = false }
    FamulusCharDB.profile.readiness = { enabled = false }
    ns:SetUseCharacterProfile(true)
    check(not ready.enabled and not ready.Own(), "a disabled target profile ends the plan")
    check(not trade.enabled and #mock.sent == before + 1 and mock.sent[#mock.sent].text == "1D~~",
        "a disabled target profile withdraws the post")
    ns:SetUseCharacterProfile(false)
    enable("exchange", false)
    mock.state.guild, FamulusCharDB.exchange = oldGuild, oldTrade
    enable("readiness", false)
    FamulusCharDB.profile = nil
end

---------------------------------------------------------------------------
section("What is new")
---------------------------------------------------------------------------

do
    local News, Feed = ns.NewsService, ns.UI.Feed
    check(not News.Unread() and FamulusDB.news.read == News.RELEASE and not FamulusMinimapButton.dot:IsShown(),
        "a new install has seen the news: no card and no dot")
    for _, code in ipairs(ns:GetLocaleCodes(true)) do
        local strings = ns.locales[code]
        local widget = "{" .. strings.cat_general .. " » " .. strings.ui_tab_widget .. "}"
        check(strings.ui_news_1:find(widget, 1, true)
            and strings.ui_news_2:find("{" .. strings.area_exchange .. " » " .. strings.cat_general .. "}", 1, true)
            and strings.ui_news_4:find("{" .. strings.area_exchange .. "}", 1, true)
            and strings.ui_news_3:find("{" .. strings.ui_exchange_help .. "}", 1, true)
            and strings["ui_news_" .. (News.COUNT + 1)] == nil,
            code .. " uses the actual menu and filter labels in release news")
    end
    -- An update from a version whose news the player had seen.
    FamulusDB.news = { read = "1.0.0", card = "1.0.0" }
    ns:Fire("NEWS_READ") -- (only to draw the minimap button again)
    check(News.Unread() and FamulusMinimapButton.dot:IsShown(), "after an update the minimap button has a dot")
    enable("liveFeed")
    Feed.Clear()
    News.Check()
    check(#Feed.Shown() == 0, "no card right at login")
    mock.Advance(10)
    local card = Feed.Shown()[1]
    check(card and card.title:GetText() == ns.Plural("ui_news_card", News.COUNT):format(News.COUNT)
        and card.head:GetText() == "Famulus " .. News.RELEASE and card.react:IsShown()
        and FamulusDB.news.card == News.RELEASE, "a few seconds later a card in the live feed tells of the news")
    check(card.react.count:IsShown() and card.react.count:GetText() == ns.L.ui_news_view and card.react:GetWidth() > 32,
        "its button says what it does, beside the icon")
    Feed.Clear()
    News.Check()
    mock.Advance(10)
    check(#Feed.Shown() == 0 and News.Unread(), "the card comes once; the news stays unread")
    ns:SetOption("liveFeed", "keep", "always")
    check(Feed.IsKeeping(), "(keep is on while the live feed runs)")
    enable("liveFeed", false)
    Feed.Clear()
    check(News.ShowCard() and #Feed.Shown() == 1 and not Feed.IsKeeping(),
        "with the live feed off the card comes all the same, without keeping the last three")
    Feed.Clear()
    ns:SetOption("liveFeed", "keep", "hide")
    enable("liveFeed")
    local window = FamulusOptionsFrame
    window:Show()
    local about = navButton(ns.L.cat_about)
    local chronicle = navButton(ns.L.area_chronicle)
    chronicle:GetScript("OnClick")()
    FamulusDB.news.read = nil
    about:GetScript("OnClick")()
    check(navButton(ns.L.about_news).dot:IsShown() and News.Unread() and not about.dot,
        "only the news shortcut marks unread news")
    chronicle:GetScript("OnClick")()
    window:Hide()
    FamulusDB.news.read = nil
    check(News.Story().detail == ns.L.ui_news_card_detail, "the card says a click shows what is new")
    News.Story().reaction.give()
    local page = welcomePage(true)
    check(window:IsShown() and page and page:IsShown() and not News.Unread()
        and not FamulusMinimapButton.dot:IsShown() and not navButton(ns.L.about_news).dot:IsShown(),
        "the card's button opens the news page over the window, and the dots go")
    check(News.ITEMS[1].preview == "feed" and page.stage.scenes.feed.toolbar:IsShown()
        and page.stage.scenes.feed.cards[1]:IsShown(), "the release opens with the widget and a card")
    check(page.eyebrow:GetText() == "NEW IN v" .. News.RELEASE and page.title:GetText() == ns.L.ui_news_heading
        and #page.rows == News.COUNT and page.rows[1].name:GetText() == ns.L.ui_news_1_t
        and page.rows[1].line:GetText() == ns.L.ui_news_1_s and page.rows[News.COUNT].line:IsShown()
        and page.rows[1].pill:IsShown() and page.rows[1].pill.text:GetText() == ns.L["ui_news_kind_" .. News.ITEMS[1].kind]
        and page.rows[1].mark:IsShown() and not page.rows[2].mark:IsShown()
        and page.detail.text:GetText() == ns.UI.Breadcrumbs(ns.L.ui_news_1) and page.detail.title:GetText() == ns.L.ui_news_1_t
        and page.stage:IsShown() and page.stage.current == News.ITEMS[1].preview and page.stage.focus == News.ITEMS[1].focus
        and page.done.label:GetText() == ns.L.ui_news_done,
        "the news page: a row each with kind, title and short line; the first chosen, its picture and whole text at the right")
    check(not page.rows[2]:GetScript("OnEnter"), "pointing at a row does not choose it")
    mock.Click(page.rows[4])
    ;(function()
        local cards = page.stage.scenes.guildBoard.cards
        for _, card in ipairs(cards) do
            local item = card.itemTarget
            item.scripts.OnEnter(item)
            check(ns.UI.tip.owner == item and ns.UI.tip.text:GetText():find(ns.L.tt_exchange_wanted, 1, true)
                and ns.UI.tip.text:GetText():find(ns.UI.Colored("tooltipOffline", ns.UI.exchangeBullet .. cards[1].name:GetText()), 1, true),
                "both preview items show the sample requesters, including the offline guildmate")
            item.scripts.OnLeave(item)
            check(not ns.UI.tip:IsShown(), "leaving the preview clears the item tooltip")
        end
        local recipe = cards[1].recipeTarget
        recipe.scripts.OnEnter(recipe)
        mock.Advance(0.2)
        check(ns.UI.tip.owner == recipe and ns.UI.tip.text:GetText() == ns.L.ui_exchange_recipe_164
            and ns.UI.tip.note:GetText() == ns.L.ui_exchange_recipe_desc,
            "the sample plans explain recipe requests")
        recipe.scripts.OnLeave(recipe)
        local stock = cards[1].stockTarget
        stock.scripts.OnEnter(stock)
        check(ns.UI.tip.owner == stock and ns.UI.tip.text:GetText() == "Bags  5x\nBank  12x",
            "the preview backpack explains the sample total without inspecting live bags")
    end)()
    mock.Click(page.rows[2])
    check(not ns.UI.tip:IsShown(), "switching stories closes the sample tooltip")
    check(page.stage.scenes.mailAssistant.panel:IsVisible(), "news shows the sample mailbox")
    check(page.rows[1].pill.star and page.rows[2].pill.star and not page.rows[3].pill.star
        and page.rows[1].icon:GetWidth() > page.rows[3].icon:GetWidth(), "only highlights have a star and larger icon")
    check(page.stage:GetAlpha() < 1, "a story click starts the preview fade")
    mock.Click(page.rows[4])
    mock.Advance(0.2)
    check(page.stage:GetAlpha() == 1, "a second click replaces the fade and returns to full opacity")
    check(News.COUNT == 4 and not page.stage.scenes.feed.celebration and page.stage.current == "guildBoard",
        "news ends with Exchange search and leaves milestone celebrations a surprise")
    ;(function()
        ns:SetOption("general", "embers", false)
        mock.Advance(0.1)
        check(not page.sparks.playing and not page.embers.playing, "the particle switch stops both news layers")
        ns:SetOption("general", "embers", true)
        mock.Advance(0.1)
        check(page.sparks.playing and page.embers.playing, "the particle switch resumes both news layers")
        ns.UI.Previews.Show(page.stage, "setupPlans")
        local scene = page.stage.scenes.setupPlans
        local first, last = scene.cards[1], scene.cards[2]
        check(first.mockPoint[1] == "CENTER" and first.mockPoint[2] == -last.mockPoint[2]
            and not first.roleStrip and last.roleStrip.roles == "td",
            "news centres the sample plans and shows roles only on the dungeon card")
        local before = #mock.sent
        mock.Click(last.action)
        check(last.action.on and #mock.sent == before, "sample interest stays local in news")
        mock.Click(last.action)
        page:SelectStory()
        local board = page.stage.scenes.guildBoard
        local saved = ns:GetOption("general", "accent")
        for _, accent in ipairs(ns.UI.accents) do
            ns:SetOption("general", "accent", accent)
            mock.Advance(0.1)
            check(page.stage.scenes.guildBoard == board and board:IsVisible()
                and page.stage.current == News.ITEMS[4].preview
                and page.sky.artCell == 6 and page.sky.art:GetHeight() == ns.UI.Options.ART_SIZE
                and ns.UI.colors.previewEdge and page.sparks.playing == page.embers.playing,
                "the news preview stays in place in " .. accent)
        end
        ns:SetOption("general", "accent", saved)
        mock.Advance(0.1)
    end)()
    mock.Click(page.rows[2])
    check(page.chosen == 2 and page.rows[2].mark:IsShown()
        and not page.rows[1].mark:IsShown() and page.stage.current == News.ITEMS[2].preview
        and page.detail.text:GetText() == ns.UI.Breadcrumbs(ns.L.ui_news_2),
        "a click chooses another row and shows its picture and text")
    mock.Click(page.rows[1])
    check(not page.detail.text:GetText():find("{", 1, true)
        and page.detail.text:GetText():find(ns.UI.Colored("accent", ns.L.cat_general .. " » " .. ns.L.ui_tab_widget), 1, true),
        "a path through the window stands in the accent, without its braces")
    -- (In functions of their own: the main chunk is near Lua's 200 locals.)
    ;(function()
        local picture = page.model.items[3].preview
        page.model.items[3].preview = nil
        mock.Click(page.rows[3])
        check(page.chosen == 3 and not page.stage:IsShown() and page.detail.title:IsShown()
            and page.detail.title:GetText() == ns.L.ui_news_3_t and page.detail.text:GetText() == ns.UI.Breadcrumbs(ns.L.ui_news_3),
            "a row without a picture shows its title and text in the picture's place")
        page.model.items[3].preview = picture
        -- "Who uses Famulus" (news of 0.6.0): the readiness tab's rows, the logo lit for two, faint for the third.
        mock.Click(page.rows[2])
        ns.UI.Previews.Show(page.stage, "famulus")
        local scene = page.stage.scenes.famulus
        local rows = scene and scene.list.rows
        check(page.stage:IsShown() and page.stage.current == "famulus" and rows and rows[1].famulus:IsShown()
            and not rows[1].famulus.logo:IsDesaturated() and rows[3].famulus.logo:IsDesaturated(),
            "the picture of who uses Famulus: their rows, the logo lit for whoever answered")
    end)()
    ;(function()
        local old, sent = ns:GetOption("general", "accent"), #mock.sent
        page:SelectStory()
        ns.UI.Previews.Show(page.stage, "palette")
        local palette = page.stage.scenes.palette
        for i, id in ipairs(ns.UI.accents) do
            mock.Click(palette.choices[i])
            check(palette.selected == id and palette.caption:GetText() == ns.L["g_accent_" .. id]
                and palette.window.shape.fill.token == "schemeWindow_" .. id
                and palette.choices[i].mark:IsShown() and ns:GetOption("general", "accent") == old,
                id .. " stays inside the interactive preview")
        end
        for _, row in ipairs(page.rows) do mock.Click(row) end
        local widgets, model = mock.widgetCount, page.model
        for _, row in ipairs(page.rows) do mock.Click(row) end
        check(mock.widgetCount == widgets and page.model == model and #mock.sent == sent,
            "revisiting all stories reuses the scenes and never contacts the guild")
        local stock = page.stage.scenes.stock
        check(stock.count:GetText() == "17x" and stock.bags:GetText():find("5x", 1, true)
            and stock.bank:GetText():find("12x", 1, true), "the stock example adds up")
    end)()
    -- Column and text end above the foot in every language, whichever row is chosen.
    ;(function()
        local original = ns:GetOption("general", "font")
        for _, family in ipairs({ "openSans", "inter" }) do
            ns:SetOption("general", "font", family)
            for _, language in ipairs(ns:GetLocaleCodes()) do
                ns:SetOption("general", "language", language)
                mock.Advance(0.1)
                for index = 1, News.COUNT do
                    page.chosen = index
                    page:Refresh()
                    check(page.stage.current == News.ITEMS[index].preview
                        and page.detail.text:GetText() == ns.UI.Breadcrumbs(ns.L["ui_news_" .. index]),
                        family .. " shows the localized preview and description for " .. language .. " row " .. index)
                    if index == 4 then
                        local scene = page.stage.scenes.guildBoard
                        local label = scene.cards[1].recipe
                        check(label:GetText() == ns.L.ui_exchange_recipe_164 and label:GetStringHeight() <= 32
                            and -scene.hint.mockPoint[3] >= (scene.height + scene.cards[1]:GetHeight()) / 2 + 12
                            and scene.hint:GetStringHeight() <= scene.height + scene.hint.mockPoint[3],
                            "sample recipe and hint fit in " .. language .. " with " .. family)
                        ns.UI.Previews.Show(page.stage, "setupPlans")
                        local strip = page.stage.scenes.setupPlans.cards[2].roleStrip
                        check(strip.tip == ns.L.ui_ready_role_t .. ", " .. ns.L.ui_ready_role_d,
                            "sample roles follow the language in " .. language .. " with " .. family)
                        page:SelectStory()
                    end
                    local column = 44 + 46 + 16 + page.title:GetStringHeight() + 8 + page.lede:GetStringHeight() + ns.UI.space.section
                        + (News.COUNT - 1) * 4
                    for _, row in ipairs(page.rows) do
                        column = column + row:GetHeight()
                    end
                    local right = -page.stage.mockPoint[5] + page.stage.height + ns.UI.space.panel
                        + page.detail.kind:GetStringHeight() + 4 + page.detail.title:GetStringHeight()
                        + ns.UI.space.panel + page.detail.text:GetStringHeight()
                    local room = page:GetWidth() - 2 * (ns.UI.Splash.SIDE + math.max(page.done:GetWidth(), page.open:GetWidth()) + 12)
                    check(page.detail.kind:GetText() == ns.Upper(ns.L["ui_news_kind_" .. News.ITEMS[index].kind])
                        and page.thanks:GetText() == ns.L.ui_news_thanks and page.adventure:GetText() == ns.L.ui_news_adventure
                        and math.max(page.thanks:GetStringWidth(), page.adventure:GetStringWidth()) <= room,
                        "localized category and centred footer fit in " .. language .. " with " .. family)
                    check(column <= page:GetHeight() - 76 - 8 and right <= page:GetHeight() - 76 - 8,
                        "the news page fits above its foot in " .. language .. " with row " .. index .. " chosen")
                end
                if language == "deDE" then
                    check(page:IsShown() and page.title:GetText() == ns.locales.deDE.ui_news_heading, "switching the language, the page follows")
                end
            end
        end
        ns:SetOption("general", "font", original)
    end)()
    ns:SetOption("general", "language", "enUS")
    mock.Advance(0.1)
    mock.Click(page.done)
    check(not page:IsShown() and navButton(ns.L.area_chronicle).selected
        and sparkGroups() > 0 and not page.embers.playing,
        "its button leaves the window on the page it showed")
    ns:ShowNews()
    mock.Click(page.rows[2])
    window:Hide()
    window:Show()
    check(not page:IsShown() and page.chosen == 1 and page.stage:GetAlpha() == 1 and not page.sparks.playing,
        "closed with the window, it does not come back by itself, and starts again at the first row")
    about:GetScript("OnClick")()
    ;(function()
        local shortcut = navButton(ns.L.about_news)
        check(navButton(ns.L.cat_general).mockPoint[3] > shortcut.mockPoint[3]
            and shortcut.mockPoint[3] > about.mockPoint[3], "news sits between Settings and About")
        check(window.sidebar.version:GetText() == (ns.version == "dev" and "dev" or "v" .. ns.version),
            "the sidebar shows the installed version")
        check(not window.linkDialog, "the Discord dialog is lazy")
        mock.Click(window.sidebar.discord)
        local dialog = window.linkDialog
        local link, ui = window.sidebar.discord, ns.UI
        check(link.icon:GetWidth() == 16 and dialog.icon:GetWidth() == 22, "the Discord dialog uses the larger mark")
        local function track(region, r, g, b)
            region.observed = { r, g, b }
        end
        local function matches(region, token)
            local r, g, b = ui.Color(token)
            local rgb = region.observed
            return rgb and rgb[1] == r and rgb[2] == g and rgb[3] == b
        end
        local saved = ns:GetOption("general", "accent")
        link.icon.SetVertexColor, dialog.icon.SetVertexColor = track, track
        for _, accent in ipairs(ui.accents) do
            ns:SetOption("general", "accent", accent)
            mock.Advance(0.1)
            link.scripts.OnEnter(link)
            check(matches(link.icon, "accent2") and not link.label and ui.tip.owner == link, "the Discord icon lights up with its tooltip in " .. accent)
            link.scripts.OnLeave(link)
            check(matches(link.icon, "accent") and ui.tip.owner ~= link, "the Discord link resets in " .. accent)
            local r, g, b = ui.Color("discord")
            check(r == 88/255 and g == 101/255 and b == 242/255 and (accent == saved or matches(dialog.icon, "discord")),
                "the invitation keeps Discord Blurple in " .. accent)
        end
        link.icon.SetVertexColor, dialog.icon.SetVertexColor = nil, nil
        ns:SetOption("general", "accent", saved)
        mock.Advance(0.1)
        check(dialog:IsShown() and dialog.edit:GetText() == "https://discord.gg/DXddEabwPY"
            and dialog.edit.highlighted and mock.focus == dialog.edit, "the invitation is selected for copying")
        dialog.edit:SetText("mistake")
        dialog.edit.scripts.OnTextChanged(dialog.edit, true)
        check(dialog.edit:GetText() == "https://discord.gg/DXddEabwPY", "typing cannot change the invitation")
        dialog.edit.scripts.OnEscapePressed(dialog.edit)
        check(not dialog:IsShown() and window:IsShown() and mock.focus ~= dialog.edit, "Escape closes only the invitation")
        mock.Click(window.sidebar.discord)
        for _, language in ipairs(ns:GetLocaleCodes()) do
            ns:SetOption("general", "language", language)
            mock.Advance(0.1)
            local width = math.max(window.wordmark:GetStringWidth(), window.tagline:GetStringWidth())
            local total = window.logo:GetWidth() + 10 + width + 2 * window.logo.mockPoint[4]
            check(math.abs(total - window.sidebar:GetWidth()) <= 1 and window.logo.mockPoint[4] >= 0
                and dialog.title:GetText() == ns.L.ui_discord_title and navButton(ns.L.about_news),
                "the brand stays centred and the open invitation and news shortcut follow " .. language)
        end
        ns:SetOption("general", "language", "enUS")
        mock.Advance(0.1)
        mock.Click(dialog.close)
        check(window.linkDialog == dialog and not dialog:IsShown(), "the Discord window is reusable")
        mock.Click(shortcut)
        check(page:IsShown(), "the sidebar opens news directly")
        mock.Click(page.done)
        check(not page:IsShown() and navButton(ns.L.cat_about).selected, "closed, About is where it was")
    end)()
    ;(function()
        local O = ns.UI.Options
        local sent = #mock.sent
        for _, index in ipairs({ 2, 3, 4 }) do
            local id = News.ITEMS[index].target
            ns:ShowNews()
            mock.Click(page.rows[index])
            check(page.hint:IsShown() and page.open.label:GetText() == ns.L.ui_off_enable,
                "disabled " .. id .. " explains how to open settings")
            mock.Click(page.open)
            check(not page:IsShown() and O.currentPage == id and O.CurrentTab().id == "settings"
                and not ns.features[id].enabled and #mock.sent == sent, "news never opts into " .. id)
        end
        ns:ShowNews()
        mock.Click(page.rows[1])
        mock.Click(page.open)
        check(not page:IsShown() and O.currentPage == "general" and O.CurrentTab().id == "widget",
            "widget news opens widget settings")
    end)()
    window:Hide()
    check(News.UpdateStory("9.9.9").reaction == nil and News.UpdateStory("9.9.9").detail:find("CurseForge", 1, true),
        "the card of a newer release says itself where to get it, without a button")
    -- Asked for while the news page shows, an alias wins over it.
    ns:ShowNews()
    ns:EditAlias("Thrall")
    check(not page:IsShown() and navButton(ns.L.area_aliases).selected
        and sparkGroups() > 0 and not page.embers.playing, "over the news page an alias asked for shows the aliases page")
    ns:ShowNews()
    ns:EditAlias("Thrall")
    check(not page:IsShown(), "also when the aliases page lay below it")
    window:Hide()
    local version = ns.version

    -- A newer release, told by friends and guild members in their greetings.
    ns.version = "0.4.0-alpha.2"
    check(News.IsNewer("0.4.0", ns.version) and not News.IsNewer("0.3.9", ns.version) and News.IsNewer("0.10.0", "0.9.0")
        and not News.IsNewer("0.4.0", "0.4.0") and not News.IsNewer("0.5.0-beta.1", "0.4.0")
        and not News.IsNewer("dev", "0.4.0") and not News.IsNewer("0.5.0", "dev"),
        "releases compare as numbers, newer than their own alphas and betas; an alpha, a beta or dev is never one")
    Feed.Clear()
    News.Heard("0.5.0", "jaina")
    News.Heard("0.5.0", "jaina")
    News.Heard("0.6.0-beta.1", "jaina")
    News.Heard("0.6.0-beta.1", "thrall")
    News.Heard("0.6.0|cff", "thrall")
    News.Heard(nil, "thrall")
    mock.Advance(10)
    check(#Feed.Shown() == 0 and News.Available() == nil, "one player alone, a beta or a field of junk tells of no release")
    mock.state.inCombat = true
    News.Heard("0.5.0", "thrall")
    mock.Advance(10)
    check(#Feed.Shown() == 0, "told by two, still no card in combat")
    mock.state.inCombat = false
    mock.Advance(10)
    card = Feed.Shown()[1]
    check(card and card.head:GetText() == "Famulus 0.5.0" and card.title:GetText() == ns.L.ui_update_card
        and not card.react:IsShown() and FamulusDB.news.update == "0.5.0" and News.Available() == "0.5.0",
        "after combat a card tells of the release two players run, without a button")
    Feed.Clear()
    News.Heard("0.5.0", "garrosh")
    News.Heard("0.4.1", "jaina")
    News.Heard("0.4.1", "thrall")
    mock.Advance(20)
    check(#Feed.Shown() == 0, "once per release, and an older one after it is no news")
    ns.version = "0.5.0"
    check(News.Available() == nil, "once it runs, About no longer names it")
    ns.version = "dev"
    News.Heard("0.7.0", "jaina")
    News.Heard("0.7.0", "thrall")
    mock.Advance(20)
    check(#Feed.Shown() == 0, "a build by hand hears of no release")
    local Codec = ns.SharingCodecService
    check(Codec.EncodeHello(5) == "1~H~5" and Codec.GuildGreeting() == "1~P", "a build by hand sends no release")
    ns.version = "0.4.0"
    check(Codec.EncodeHello(5) == "1~H~5~0.4.0" and Codec.GuildGreeting() == "1~P~0.4.0",
        "both greetings carry the release as a last field, which older versions skip")
    ns.version = "0.4.0-beta.1"
    check(Codec.EncodeHello(5) == "1~H~5", "a beta sends none")

    ns.version = "0.4.0"
    FamulusDB.news.update = nil
    Feed.Clear()
    News.Heard("0.8.0", "jaina")
    News.Heard("0.8.0", "thrall")
    News.Heard("0.9.0", "garrosh")
    News.Heard("0.9.0", "varian")
    mock.Advance(10)
    check(#Feed.Shown() == 1 and Feed.Shown()[1].head:GetText() == "Famulus 0.9.0",
        "of several releases told in one burst, as after a release, one card names the newest")
    -- The greetings bring it: a guild member's to the guild, a friend's hello by whisper.
    FamulusDB.news.update = nil
    Feed.Clear()
    enable("sharing", false)
    setState({ friends = { jaina }, guild = { { name = "Thrall Hellscream-Forever", online = true } } })
    enable("sharing")
    mock.Advance(2)
    mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~P~9.9.9", "GUILD", "Thrall Hellscream-Forever")
    mock.Fire("CHAT_MSG_ADDON", "Famulus", "1~H~0~9.9.9", "WHISPER", "Jaina Proudmoore")
    mock.Advance(10)
    check(#Feed.Shown() == 1 and Feed.Shown()[1].head:GetText() == "Famulus 9.9.9" and FamulusDB.news.update == "9.9.9",
        "the guild greeting and a friend's hello carry the release to the card")
    enable("sharing", false)
    Feed.Clear()
    FamulusDB.news.update = nil

    ns.version = "dev"
    FamulusDB.news = nil
    check(not News.Unread(), "a build by hand shows no news by itself")
    ns.version = version
    News.MarkRead()
end

---------------------------------------------------------------------------
section("Skins")
---------------------------------------------------------------------------
-- Last, since it walks every page: a skin needs nothing for any of them.
do
    local UI = ns.UI
    SlashCmdList.FAMULUS("")
    ns:SetOption("general", "skin", "bronze")
    mock.Advance(0.1)
    -- Every page and tab drawn in this look for the first time (their parts
    -- are made now, in it), the search, the bug report: nothing for it to add.
    local walked = 0
    for _, frame in ipairs(mock.frames) do
        if frame.navId == "news" then
            mock.Click(frame)
            local news = welcomePage(true)
            check(news:IsShown() and not news.sparks.playing, "the news shortcut respects the still skin")
            mock.Click(news.done)
        elseif frame.navId and frame:IsShown() then
            mock.Click(frame)
            for _, button in ipairs(window.tabs.buttons) do
                if button:IsShown() then
                    mock.Click(button)
                    mock.Advance(0.3)
                    walked = walked + 1
                end
            end
        end
    end
    window.search.edit:SetText("a")
    window.search.edit.scripts.OnTextChanged(window.search.edit)
    window.search.edit:SetText("")
    window.search.edit.scripts.OnTextChanged(window.search.edit)
    SlashCmdList.FAMULUS("report")
    check(walked > 10, "every page and tab draws in this look (" .. walked .. " tabs)")
    -- Whatever skin is in use, each surface shows its look of it and no other.
    local function shown(part)
        if part.parts then
            for _, each in ipairs(part.parts) do
                if each:IsShown() then
                    return true
                end
            end
            return false
        end
        return part:IsShown()
    end
    local function rightLooks()
        local wrong = 0
        for _, surface in ipairs(UI.surfaces) do
            if not surface.looks[UI.skin] then
                wrong = wrong + 1
            end
            for skin, look in pairs(surface.looks) do
                for _, part in ipairs(look.parts) do
                    if skin ~= UI.skin and shown(part) then
                        wrong = wrong + 1
                    end
                end
            end
        end
        return wrong
    end
    check(rightLooks() == 0, "each of the " .. #UI.surfaces .. " surfaces shows its bronze look and no other")
    check(window.search.ground:Look().fill.token == "input" and editor.name.ground:Look().fill.token == "input",
        "bronze preserves the window background for both unframed inputs")
    local switching = UI.Toggle(window)
    switching:Set(false)
    switching:Set(true, true)
    local checkArt = switching.surface:Look().check
    ns:SetOption("general", "skin", "modern")
    mock.Advance(0.2)
    check(not checkArt:IsShown() and switching.on, "an unfinished fade cannot restore a previous skin's checkmark")
    switching:Hide()
    check(UI.skin == "modern" and rightLooks() == 0,
        "back in the window's own look, each surface shows it, those first made in bronze too")
end

---------------------------------------------------------------------------
print("Famulus widget")
do
    local UI, feed = ns.UI, ns.features.liveFeed
    local Feed, O = UI.Feed, UI.Options
    enable("liveFeed")
    ns:SetOption("liveFeed", "display", "both")
    local bar = Feed.widget
    do
        local look = bar.surface:Look()
        check(bar.surface.kind == "panel" and look.fill.token == "sidebar"
            and look.accent:IsShown() and #look.parts == 5 and not look.trim,
            "widget uses a flat sidebar panel with an accent and three hairlines")
        local function checkLayout()
            local factor = PixelUtil.GetPixelToUIUnitFactor
            PixelUtil.GetPixelToUIUnitFactor = function() return 0.5 end
            UI.RefreshRules()
            check(look.accent:GetHeight() == 1 and look.parts[3]:GetHeight() == 0.5
                and look.parts[4]:GetWidth() == 0.5 and look.parts[5]:GetWidth() == 0.5,
                "widget top accent stays two physical pixels and the outline one")
            local dividers, shadows = 0, 0
            for _, line in ipairs(bar.regions) do
                if line.sublevel == -8 then shadows = shadows + 1 end
                if line.layer == "BORDER" and line:GetHeight() == 15 then
                    check(line:GetAlpha() == 0.60, "widget dividers use 60% opacity")
                    check(line:GetWidth() == 0.5 and line.mockPoint[2] == 40 + ((bar:GetWidth() - 104) / 3) * dividers,
                        "the widget divider stays one screen pixel wide")
                    dividers = dividers + 1
                end
            end
            check(bar.chronicle.icon:GetWidth() == UI.iconSize.inline and bar.pause.active:GetWidth() == UI.iconSize.inline
                and bar.settings:GetWidth() == 32, "compact icons keep the full action targets")
            check(shadows == 0, "the toolbar casts no shadow")
            check(bar.chronicle.icon.mockPoint[3] == -1 and bar.pause.active.mockPoint[3] == -1
                and bar.settings.icon.mockPoint[3] == -1 and bar.chronicle.mockPoint[3] == 0,
                "icons sit below the accent while hit targets stay aligned")
            check(dividers == 4, "four half-height dividers keep the two actions together")
            PixelUtil.GetPixelToUIUnitFactor = factor
            UI.RefreshRules()
            local count, button = O.counts.chronicle, bar.chronicle
            for _, n in ipairs({ 0, 1, 23, 100 }) do
                O.counts.chronicle = function() return n end
                bar:Refresh("chronicle")
                check(button:GetAlpha() == (n == 0 and 0.70 or 1), "only empty counters are muted at " .. n)
                local content = button.icon:GetWidth() + UI.iconGap + UI.TextWidth(button.count)
                check(math.abs(2 * button.icon.mockPoint[2] + content - button:GetWidth()) <= 1,
                    "icon and count are centered together at " .. n)
            end
            O.counts.chronicle = count
            bar:Refresh("chronicle")
        end
        checkLayout()
        local gear = bar.settings
        check(gear.tip == ns.L.ui_widget_settings and not gear.note, "the gear only names widget settings")
        check(bar:GetAlpha() == 0.80, "the toolbar starts slightly transparent")
        bar.scripts.OnEnter(bar)
        check(bar:GetAlpha() == 1, "the space between controls also reveals the toolbar")
        bar.scripts.OnLeave(bar)
        check(bar:GetAlpha() == 0.80, "leaving the toolbar restores its opacity")
        gear.scripts.OnEnter(gear)
        check(bar:GetAlpha() == 1, "hovering an action reveals the entire toolbar")
        mock.Advance(0.2)
        check(gear.hover.level == 1 and bar.logo.hover.level == 0, "only the hovered widget action lights up")
        gear.scripts.OnMouseDown(gear)
        check(gear.hover.token == "pressed", "widget actions use the shared pressed state")
        gear.scripts.OnMouseUp(gear)
        gear.scripts.OnLeave(gear)
        mock.Advance(0.2)
        check(bar:GetAlpha() == 0.80, "leaving a control outside the bar restores its opacity")
        check(gear.hover.level == 0 and gear.hover.token == "hover", "widget action restores its resting state")
    end
    check(bar:IsShown() and bar:GetWidth() == 340 and bar:GetHeight() == 30, "compact toolbar on the feed anchor")
    do
        local card = Feed.Card(UIParent)
        local long = string.rep("Long event ", 6)
        local story = { title = long, chip = { text = "Mira" }, detail = long }
        Feed.Fill(card, story, false)
        check(card:GetHeight() == 84 and card.title.mockMaxLines == 2 and card.detail.mockMaxLines == 1,
            "a long title gets the fourth row before a long detail")
        Feed.Fill(card, story, true)
        check(card:GetHeight() == 34 and card.title.mockMaxLines == 1, "compact cards still fit one line")
        story.title = "Reached level 40"
        Feed.Fill(card, story, false)
        check(card:GetHeight() == 82 and card.title.mockMaxLines == 1 and card.detail.mockMaxLines == 2,
            "a long detail can use the fourth row")
        story.detail = "Duskwood"
        Feed.Fill(card, story, false)
        check(card:GetHeight() == 68 and card.detail.mockMaxLines == 1, "short cards reclaim the extra row")
        card:Hide()
    end
    Feed.SetMoving(true)
    check(not bar:IsShown() and Feed.mover:IsShown(), "the mover takes the toolbar's place")
    Feed.SetMoving(false)
    Feed.Clear()
    Feed.Show(ns.UI.FeedStory(ns.ChronicleService.Sample("level")))
    mock.Advance(0.5)
    check(Feed.Shown()[1].y == -36, "the first card hangs below the toolbar")
    local instance = mock.state.instanceType
    do
        local sounds = mock.count("PlaySoundFile")
        local function notice(title, duration)
            local card = Feed.Shown()[1]
            return #Feed.Shown() == 1 and card.title:GetText() == title
                and card.detail:GetText() == (duration or "") and #Feed.Waiting() == 0
        end
        ns:SetOption("liveFeed", "keep", "always")
        mock.Click(bar.pause)
        Feed.Chime()
        Feed.Show({})
        check(feed.paused and bar.pause.active:IsShown() and notice(ns.L.ui_widget_paused, ns.L.ui_widget_30)
            and mock.count("PlaySoundFile") == sounds, "pause clears cards and silences all feed sources")
        check(feed.pause == 30 and feed.enabled, "one click pauses the feed for 30 minutes")
        mock.Advance(4)
        mock.Advance(1)
        check(#Feed.Shown() == 0, "pause feedback disappears even when cards normally stay")
        mock.Advance(1794)
        check(feed.paused, "the pause lasts the full 30 minutes")
        mock.Advance(1)
        check(not feed.paused and feed.enabled and notice(ns.L.ui_widget_resumed), "the feed confirms automatic resume")
        mock.Click(bar.pause)
        mock.Click(bar.pause)
        check(not feed.paused and feed.enabled and notice(ns.L.ui_widget_resumed), "early resume replaces the pause notice")
        ns:SetOption("liveFeed", "keep", "hide")
        mock.Click(bar.pause, "RightButton")
        check(not UI.menu.rows[4] or not UI.menu.rows[4]:IsShown(), "no indefinite pause outside instances")
        mock.Click(UI.menu.rows[1])
        check(feed.pause == 15, "the menu starts a timed pause")
        mock.Advance(901)
        check(not feed.paused and notice(ns.L.ui_widget_resumed), "a timed pause ends without replay")
        mock.state.instanceType = "party"
        mock.Click(bar.pause, "RightButton")
        mock.Click(UI.menu.rows[4])
        check(feed.pause == "instance" and notice(ns.L.ui_widget_paused, ns.L.ui_widget_instance),
            "the pause notice names the instance duration")
    end
    mock.state.instanceType = nil
    mock.Fire("PLAYER_ENTERING_WORLD")
    check(not feed.paused and not feed.events.PLAYER_ENTERING_WORLD, "leaving ends the pause and removes the listener")
    ns:SetOption("liveFeed", "quiet", true)
    mock.Click(bar.pause)
    mock.state.instanceType = "party"
    mock.Fire("PLAYER_ENTERING_WORLD")
    mock.Advance(1801)
    check(feed.paused and not feed.pause, "automatic instance pause survives the end of a timed pause")
    mock.Click(bar.pause)
    check(not feed.paused, "manual resume overrides automatic pause")
    mock.state.instanceType = instance
    ns:SetOption("liveFeed", "quiet", false)
    ns:SetOption("liveFeed", "display", "bar")
    Feed.Show({})
    check(bar:IsShown() and #Feed.Shown() == 0, "bar alone has no cards")
    ns:SetOption("liveFeed", "display", "cards")
    check(not bar:IsShown() and not Feed.blocked, "cards alone use the original display")
    ns:SetOption("liveFeed", "display", "both")
    ns:SetOption("categories", "chronicle", false)
    check(feed.enabled and bar:IsShown() and bar.chronicle.count:GetText() == "–", "widget works independently of Chronicle")
    ns:SetOption("categories", "chronicle", true)
    window:Hide()
    mock.Click(bar.settings)
    check(window:IsShown() and O.currentPage == "general" and O.CurrentTab().id == "widget", "gear opens Widget")
    check(O.detailKey == "general:widget:liveFeed" and window.detail.stage.current == "feed",
        "gear goes straight to the widget controls")
    mock.Click(tabButton(ns.L.ui_tab_general))
    mock.Click(visibleEntries()[1])
    mock.Click(bar.settings)
    check(O.detailKey == "general:widget:liveFeed", "gear replaces a different General selection")
    for _, id in ipairs({ "chronicle", "readiness", "exchange" }) do
        mock.Click(bar[id])
        check(O.currentPage == id and bar[id].count:GetText() == tostring(O.counts[id]()), "shortcut and count for " .. id)
    end
    do
        local logo, saved = bar.logo, ns.global.feed
        check(logo.icon:GetWidth() == UI.iconSize.action and logo:GetWidth() == 40 and logo:GetAlpha() == 0.62,
            "the smaller flame starts muted with its full drag target")
        logo.scripts.OnEnter(logo)
        check(logo:GetAlpha() == 1, "hover brings the flame to full brightness")
        logo.scripts.OnLeave(logo)
        check(logo:GetAlpha() == 0.62, "leaving the logo dims the flame again")
        logo.scripts.OnMouseDown(logo, "LeftButton")
        logo.scripts.OnDragStart(logo)
        logo.scripts.OnDragStop(logo)
        mock.Click(logo)
        check(window:IsShown() and ns.global.feed ~= saved and ns.global.feed.point == "CENTER",
            "dragging the logo saves the feed position without toggling the window on release")
        ns.global.feed = saved
        logo.scripts.OnMouseDown(logo, "LeftButton")
        logo.scripts.OnMouseUp(logo, "LeftButton")
    end
    mock.Click(bar.logo)
    check(not window:IsShown(), "logo toggles the main window")
end

print("Mega celebrations")
;(function()
    local Feed, feed = ns.UI.Feed, ns.features.liveFeed
    local function option(key, value) ns:SetOption("liveFeed", key, value) end
    local function level(n, who)
        local entry = { k = "level", level = n, t = time(), who = who }
        ns:Fire("CHRONICLE_CHANGED", entry)
        return entry
    end
    option("level", true)
    option("reaction", true)
    option("sound", true)
    option("own", false)
    option("group", "show")
    option("keep", "hide")
    ns:SetOption("categories", "chronicle", true)
    Feed.Clear()
    local entries = #ns.ChronicleService.Entries()
    local prior = Feed.Show({ title = "Before" }, 6)
    local function checkFanfare(level)
        local expected = level == 40 and 171878 or 171877
        for i = #mock.calls, 1, -1 do
            local call = mock.calls[i]
            if call[1] == "PlaySound" then
                check(call[2] == expected
                    and call[3] == "SFX", "the level " .. level .. " test plays the current fanfare")
                return
            end
        end
        check(false, "missing fanfare for level " .. level)
    end
    mock.Advance(1)
    local sounds = mock.count("PlaySoundFile")
    local kits, stops = mock.count("PlaySound"), mock.count("StopSound")
    SlashCmdList.FAMULUS("feed test 40")
    mock.Advance(1)
    local frame = Feed.celebration
    check(frame:IsVisible() and frame.title:GetText() == ns.L.c_level:format(40)
        and Feed.widget:IsVisible() and not prior:IsShown() and mock.count("PlaySoundFile") == sounds
        and mock.count("PlaySound") == kits + 1,
        "test 40 replaces the stack below the toolbar with a fanfare")
    checkFanfare(40)
    local _, how = Feed.Show({ title = "After" })
    check(how == "waiting" and #Feed.Waiting() == 1, "ordinary cards wait during a celebration")
    SlashCmdList.FAMULUS("feed test 60")
    mock.Advance(0.38)
    check(frame.seal.scale > 1.12 and not frame.ripple:IsShown(), "silver reveal follows the Ardenweald swell")
    -- Sample opposite phases after the silver burst has fully faded.
    mock.Advance(1.42)
    local phase = frame.seal.scale
    mock.Advance(1)
    check(math.abs(frame.seal.scale - phase) > 0.04, "the level badge keeps pulsing after the opening flash")
    check(frame.counter.mockPoint[1] == "CENTER" and not frame.counter.mockPoint[4]
        and frame.counter:GetParent().mockPoint[5] == -124, "the reaction pop scales around a fixed center")
    mock.Advance(0.2)
    check(frame.counter:IsShown() and tonumber(frame.number:GetText()) > 1 and #Feed.Waiting() == 1,
        "the test count animates while the regular queue is suspended")
    mock.Click(frame, "RightButton")
    mock.Advance(1)
    check(frame:IsVisible() and frame.title:GetText() == ns.L.c_level:format(60)
        and not prior:IsShown() and mock.count("PlaySoundFile") == sounds
        and mock.count("PlaySound") == kits + 2 and mock.count("StopSound") == stops + 1,
        "right-click cuts the previous kit and advances without a click sound")
    checkFanfare(60)
    mock.Advance(0.32)
    check(frame.seal.scale > 1.17 and frame.ripple:IsShown(), "Bastion impact launches the gold wave")
    local angle = frame.rays.rotation
    mock.Advance(2.62)
    check(frame.rays.rotation > angle and frame.sheen:IsShown() and not frame.ripple:IsShown(),
        "rotating rays and a name highlight follow the wave")
    mock.Advance(4.16)
    check(not Feed.celebrating and not frame:IsShown() and prior:IsShown() and Feed.Shown()[1].title:GetText() == "After"
        and #ns.ChronicleService.Entries() == entries, "test commands leave no records and restore suspended cards and queue")
    Feed.Clear()
    option("sound", false)
    sounds = mock.count("PlaySoundFile")
    level(39)
    check(not Feed.celebrating and #Feed.Shown() == 0, "ordinary own levels remain silent")
    local own = level(60)
    mock.Advance(1)
    check(Feed.celebrating and Feed.celebrating.entry == own and not frame.counter:IsShown()
        and mock.count("PlaySoundFile") == sounds and mock.count("PlaySound") == kits + 2,
        "an own milestone respects muted sound and starts without made-up reactions")
    own.r = { Mira = "cheer", Borin = "cheer" }
    ns:Fire("CHRONICLE_CHANGED")
    ns:Fire("CHRONICLE_REACTION", own, "Borin", "cheer")
    mock.Advance(0.6)
    check(frame.number:GetText() == "2" and #Feed.Waiting() == 0, "two replies count up in place without duplicate cards")
    own.r.Mira = nil
    ns:Fire("CHRONICLE_CHANGED")
    mock.Advance(0.6)
    check(frame.number:GetText() == "1", "taking back a reaction updates the total")
    mock.Click(frame, "RightButton")
    ns:Fire("CHRONICLE_REACTION", own, "Aria", "cheer")
    ns:Fire("CHRONICLE_REACTION", own, "Lysa", "cheer")
    mock.Advance(0.6)
    check(Feed.Shown()[1].badgeText:GetText() == "2" and #Feed.Shown() == 1,
        "congratulations after the celebration still count up on a single card")
    Feed.Clear()
    local friend = level(40, "Mira")
    mock.Advance(0.6)
    check(frame:IsVisible() and Feed.celebrating.entry == friend and not frame.counter:IsShown(), "a friend's level 40 celebrates without invented counts")
    Feed.Clear()
    feed:Pause(30)
    level(40)
    check(not Feed.celebrating, "celebrations respect pause by default")
    option("celebratePaused", true)
    level(60)
    mock.Advance(1)
    local _, blocked = Feed.Show({ title = "Silent" })
    check(frame:IsVisible() and feed.paused and blocked == "paused" and #Feed.Waiting() == 0, "the exception lets only milestones through")
    mock.Click(frame, "RightButton")
    check(feed.paused and Feed.blocked and #Feed.Shown() == 0, "skipping leaves the pause in place")
    feed:Pause(nil)
    Feed.Clear()
    option("celebratePaused", false)
    option("display", "bar")
    level(60)
    check(not Feed.celebrating, "bar-only mode stays free of cards")
    option("display", "both")
    option("keep", "always")
    local kept = Feed.Show({ title = "Kept" }, 1)
    mock.Advance(2)
    level(60)
    mock.Advance(1)
    option("level", false)
    mock.Advance(0.4)
    check(not Feed.celebrating and kept:IsShown() and kept.resting and kept.slim,
        "disabling level events restores compact cards without restarting them")
    option("level", true)
    option("keep", "hide")
    Feed.Clear()
    level(40)
    Feed.Clear()
    mock.Advance(9)
    check(not frame:IsShown() and #Feed.Shown() == 0, "clearing during the lead-in cancels the celebration")
    option("sound", true)
end)()

print("Isolated demo session")
dofile("tests/demo.lua")(check)
print("")
if mock.errors then
    for _, message in ipairs(mock.errors) do
        print("  ERROR in handler: " .. message)
    end
    failed = failed + #mock.errors
end

local names = {}
for name in pairs(mock.undefinedGlobals) do
    names[#names + 1] = name
end
table.sort(names)
print("Optional globals probed (missing in the mock): " .. table.concat(names, ", "))
print(string.format("%d checks passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
