-- Self-test against the real client.
--
-- The LuaJIT test suite proves the addon's own logic against a mock. This
-- file answers the other question: does the client we are running in really
-- provide what the addon assumes? "/fam test" runs the checks and stores a
-- report in FamulusDB.selfTest; the client writes it to disk on /reload or
-- logout, where it can be read with tools/read_selftest.lua.
--
-- Everything here is read-only. Nothing runs, and no event is registered, unless
-- the player asks for it ("/fam test") or switches developer mode on
-- ("/fam dev").

local ADDON_NAME, ns = ...
local L = ns.L

local REPORT_SCHEMA = 1
local MAX_LOG_ENTRIES = 100
local MAX_TRACE_ENTRIES = 500
local FOLD_SECONDS = 2 -- the same trace line again within this counts up the last one
local MAX_CHAT_LINES = 8

-- Client API the project notes (AGENTS.md) claim to exist or to be removed.
-- A mismatch is a warning: the notes are wrong, not necessarily the addon.
local EXPECT_PRESENT = {
    "C_Container",
    "C_AddOns",
    "C_Item.GetItemInfo",
    "C_Spell.GetSpellInfo",
    "C_Map",
    "C_Timer.After",
    "C_Timer.NewTicker",
    "TooltipDataProcessor.AddTooltipPostCall",
    "Settings.RegisterAddOnCategory",
    "Settings.RegisterCanvasLayoutCategory",
    "MenuUtil",
    "ChatFrameUtil.AddMessageEventFilter",
    "ChatFrameUtil.AddSenderNameFilter",
    "Menu.ModifyMenu",
    "UnitNameUnmodified",
    "C_Map.GetMapInfo",
    "issecretvalue",
    "securecallfunction",
    "hooksecurefunc",
    "EventRegistry.RegisterCallback",
    -- What Core/GroupService.lua and the fellows' page lean on.
    "IsInRaid",
    "IsInInstance",
    "UnitIsConnected",
    "UnitClass",
    "UNKNOWNOBJECT",
    "LOCALIZED_CLASS_NAMES_MALE",
    -- What Core/SocialService.lua asks to tell friends and guild members.
    "C_FriendList.IsFriend",
    "UnitIsInMyGuild",
    "C_BattleNet.GetAccountInfoByGUID",
    "C_GuildInfo.GuildRoster",
    "C_FriendList.ShowFriends",
    "BNConnected",
    "C_FriendList.IsIgnored", -- (sharing hears nobody the player ignores)
    -- What Modules/Campfire/NearbyService.lua uses to tell who is nearby:
    -- Battle.net friends in this game, who of them is out of reach, quiet
    -- places, and the whisper (to Battle.net friends by Battle.net).
    "BNET_CLIENT_WOW",
    "WOW_PROJECT_ID",
    "C_BattleNet.GetGameAccountInfoByGUID",
    "UnitFactionGroup",
    "IsResting",
    "UnitOnTaxi",
    "ChatFrameUtil.SendTell",
    "ChatFrameUtil.SendBNetTell",
    -- What Modules/Chronicle/Sharing.lua reads from SendAddonMessage: a
    -- refused message waits and goes again, none to someone offline.
    "Enum.SendAddonMessageResult.AddonMessageThrottle",
    "Enum.SendAddonMessageResult.AddOnMessageLockdown",
    "Enum.SendAddonMessageResult.TargetOffline",
}

local EXPECT_ABSENT = {
    "GetItemInfo",
    "GetSpellInfo",
}

-- A printable description of a value that is safe for secret values.
local function Describe(value)
    if ns.IsSecret(value) then
        return "<secret>"
    end
    local kind = type(value)
    if kind == "string" or kind == "number" or kind == "boolean" or kind == "nil" then
        return tostring(value)
    end
    return kind
end

local report
local probeFrame
local probeCooldown -- a Cooldown frame in it, for the crest's ring

local function Add(group, name, status, detail)
    local checks = report.checks
    checks[#checks + 1] = { group = group, name = name, status = status, detail = detail }
    report.summary[status] = report.summary[status] + 1
end

local function CheckClient()
    local version, build, buildDate, tocVersion
    if GetBuildInfo then
        version, build, buildDate, tocVersion = GetBuildInfo()
    end
    report.client = {
        version = Describe(version),
        build = Describe(build),
        date = Describe(buildDate),
        toc = Describe(tocVersion),
        locale = GetLocale and GetLocale() or "?",
    }

    local getInterface = C_AddOns and C_AddOns.GetAddOnInterfaceVersion
    local addonToc = getInterface and getInterface(ADDON_NAME)
    if addonToc and tocVersion then
        if addonToc == tocVersion then
            Add("client", "interface version", "ok", Describe(tocVersion))
        else
            Add("client", "interface version", "warn", "toc file says " .. Describe(addonToc) .. ", client is " .. Describe(tocVersion))
        end
    else
        Add("client", "interface version", "ok", "client " .. Describe(tocVersion) .. " (toc value not readable)")
    end
end

local function CheckKnownApi()
    for i = 1, #EXPECT_PRESENT do
        local path = EXPECT_PRESENT[i]
        local value = ns.Resolve(path)
        if value ~= nil then
            Add("api", path, "ok", type(value))
        else
            Add("api", path, "warn", "expected, but missing")
        end
    end
    for i = 1, #EXPECT_ABSENT do
        local path = EXPECT_ABSENT[i]
        if ns.Resolve(path) == nil then
            Add("api", path, "ok", "removed as expected")
        else
            Add("api", path, "warn", "expected to be removed, but exists")
        end
    end
end

local function CheckFeatures()
    for i = 1, #ns.featureList do
        local feature = ns.featureList[i]
        local missing = {}
        if feature.requires then
            for _, path in ipairs(feature.requires) do
                if ns.Resolve(path) == nil then
                    missing[#missing + 1] = path
                end
            end
        end
        report.features[feature.id] = {
            available = #missing == 0 and feature:IsShown(),
            enabled = feature.enabled,
            failed = feature.failed or false,
        }
        if not feature:IsShown() then
            Add("feature", feature.id, "ok", "addon " .. feature.addon .. " not loaded")
        elseif #missing > 0 and feature.addon then
            -- The other addon is there, in a version without what the feature
            -- needs (Guildy before 1.18.0, without GuildyAPI): the feature is
            -- simply not offered, nothing in Famulus is broken.
            Add("feature", feature.id, "ok", "addon " .. feature.addon .. " lacks " .. table.concat(missing, ", ")
                .. "; the feature is not offered")
        elseif #missing > 0 then
            Add("feature", feature.id, "fail", "missing API: " .. table.concat(missing, ", "))
        elseif feature.failed then
            Add("feature", feature.id, "fail", "OnEnable raised an error")
        else
            Add("feature", feature.id, "ok", feature.enabled and "enabled" or "available")
        end
    end
end

local function CheckMedia()
    if not (ns.UI and ns.UI.media and CreateFrame) then
        return
    end
    if not probeFrame then
        probeFrame = CreateFrame("Frame")
        probeFrame:Hide()
    end
    local names = {}
    for name in pairs(ns.UI.media) do
        names[#names + 1] = name
    end
    table.sort(names)
    for i = 1, #names do
        local texture = probeFrame:CreateTexture()
        local loaded = texture:SetTexture(ns.UI.media[names[i]])
        -- The return value is the client's own verdict; a green square in
        -- the window is the visual sign of the same problem.
        if loaded then
            Add("media", names[i], "ok", "loaded")
        else
            Add("media", names[i], "warn", "SetTexture returned " .. Describe(loaded) .. "; look for green squares in the window")
        end
    end
    -- The game's icons the chronicle uses as pictures.
    local kinds = {}
    for kind in pairs(ns.UI.gameIcons or {}) do
        kinds[#kinds + 1] = kind
    end
    table.sort(kinds)
    for i = 1, #kinds do
        local texture = probeFrame:CreateTexture()
        local loaded = texture:SetTexture(ns.UI.gameIcons[kinds[i]])
        if loaded then
            Add("media", "icon " .. kinds[i], "ok", "loaded")
        else
            Add("media", "icon " .. kinds[i], "warn", "the client has no " .. ns.UI.gameIcons[kinds[i]] .. "; its picture stays empty")
        end
    end
    -- The dungeons' and raids' own icons (ChronicleService.instanceIcons), one texture for all.
    local probe, total, missing = probeFrame:CreateTexture(), 0, {}
    for map in pairs(ns.ChronicleService.instanceIcons) do
        total = total + 1
        if not probe:SetTexture(ns.UI.InstanceIcon(map)) then
            missing[#missing + 1] = map .. " " .. tostring(ns.ChronicleService.instanceIcons[map])
        end
    end
    table.sort(missing)
    Add("media", "instance icons", #missing == 0 and "ok" or "warn", #missing == 0 and ("all " .. total .. " loaded")
        or string.format("%d of %d missing, the kind's picture stays empty there: %s", #missing, total, table.concat(missing, ", ")))
    -- The crest of a fellow: the game's class icons, and the ring
    -- drawn as a paused Cooldown swipe.
    local classes = probeFrame:CreateTexture()
    if classes:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles") and type(CLASS_ICON_TCOORDS) == "table" then
        Add("media", "class icons", "ok", "loaded")
    else
        Add("media", "class icons", "warn", "no class icons or CLASS_ICON_TCOORDS; crests show the initial")
    end
    probeCooldown = probeCooldown or CreateFrame("Cooldown", nil, probeFrame)
    local cooldown = probeCooldown
    if cooldown.Pause and cooldown.SetSwipeTexture and cooldown.Clear then
        Add("media", "ring", "ok", "Cooldown can hold a swipe")
    else
        Add("media", "ring", "warn", "Cooldown lacks Pause, SetSwipeTexture or Clear; the ring shows no progress")
    end
end

-- A skin drawn in the client's art (UI/Skins/) names the atlases and
-- nine-slice layouts it uses; what the client lacks stays empty in that look.
local function CheckSkins()
    local UI = ns.UI
    for _, id in ipairs(UI and UI.SKINS or {}) do
        local skin = UI.skins[id]
        if skin.atlases or skin.layouts then
            if not UI.SkinAvailable(id) then
                Add("skin", id, "warn", "the client cannot draw it (NineSliceUtil, C_Texture.GetAtlasInfo); it is not offered")
            else
                local missing, total = {}, 0
                for _, name in ipairs(skin.atlases or {}) do
                    total = total + 1
                    if not C_Texture.GetAtlasInfo(name) then
                        missing[#missing + 1] = name
                    end
                end
                for _, name in ipairs(skin.layouts or {}) do
                    total = total + 1
                    if not NineSliceUtil.GetLayout(name) then
                        missing[#missing + 1] = "layout " .. name
                    end
                end
                Add("skin", id, #missing == 0 and "ok" or "warn", #missing == 0
                    and ("all " .. total .. " atlases and layouts known")
                    or ("the client lacks " .. table.concat(missing, ", ")))
            end
        end
    end
end

-- The window uses its own font files. SetFont returns false when the
-- client cannot load one; the window then falls back to the game's font.
local function CheckFonts()
    if not (ns.UI and ns.UI.fonts and CreateFrame) then
        return
    end
    if not probeFrame then
        probeFrame = CreateFrame("Frame")
        probeFrame:Hide()
    end
    local names = {}
    for name in pairs(ns.UI.fonts) do
        names[#names + 1] = name
    end
    table.sort(names)
    for i = 1, #names do
        -- The client loads a font only for visible text, so this hidden probe
        -- says yes only once the window has used the file.
        local path = ns.UI.fonts[names[i]]
        local text = probeFrame:CreateFontString()
        local state = ns.UI.fontLoaded and ns.UI.fontLoaded[path]
        if state or text:SetFont(path, 12, "") then
            Add("media", "font " .. names[i], "ok", "loaded")
        elseif state == false then
            Add("media", "font " .. names[i], "warn", "the window asked for it, but the client has not loaded it; the window uses the game's font")
        else
            Add("media", "font " .. names[i], "ok", "not used yet; open the window, then run /fam test again to check it")
        end
    end
end

-- The alias features match characters by name. Records how this client
-- spells names, without storing anybody's name in the report.
local function CheckNames()
    local consts = Constants and Constants.CharacterNameSeparatorConsts
    if consts then
        Add("names", "separators", "ok", string.format("surname %q, realm %q",
            Describe(consts.CHARACTERNAME_SURNAME_SEPARATOR), Describe(consts.CHARACTERNAME_REALMNAME_SEPARATOR)))
    else
        Add("names", "separators", "warn", "Constants.CharacterNameSeparatorConsts is missing")
    end
    if UnitName then
        local name, second = UnitName("player")
        local shape = "name " .. (ns.IsSecret(name) and "secret" or type(name))
        if not ns.IsSecret(name) and type(name) == "string" then
            shape = shape .. (string.find(name, "[%s%-]") and " (contains a separator)" or " (one word)")
        end
        shape = shape .. ", second value " .. (ns.IsSecret(second) and "secret" or type(second))
        Add("names", "UnitName(player)", "ok", shape)
    end
    -- An alias for a BattleTag finds its characters through the Battle.net
    -- friends list: how many friends it shows in this game, and how their
    -- character names are spelled.
    if BNGetNumFriends and C_BattleNet and C_BattleNet.GetFriendAccountInfo then
        local total = BNGetNumFriends()
        local inGame, shapes = 0, {}
        -- "Who is nearby" tells who is out of reach by the mode in the rich
        -- presence ("Forever - PvP - ...") and the faction: the player's own
        -- mode, the friends' modes, and for how many the faction is named.
        local Mode = ns.NearbyService.Mode
        local ownMode
        local guid = UnitGUID and UnitGUID("player")
        if C_BattleNet.GetGameAccountInfoByGUID and ns.ChatService.IsPlainText(guid) then
            local ok, own = pcall(C_BattleNet.GetGameAccountInfoByGUID, guid)
            ownMode = ok and not ns.IsSecret(own) and type(own) == "table" and Mode(own.richPresence) or nil
        end
        local modes, factions, noMode = {}, 0, 0
        if not ns.IsSecret(total) and type(total) == "number" then
            for i = 1, total do
                local info = C_BattleNet.GetFriendAccountInfo(i)
                local game = type(info) == "table" and info.gameAccountInfo
                local name = type(game) == "table" and game.characterName
                if ns.ChatService.IsPlainText(name) and game.wowProjectID == WOW_PROJECT_ID then
                    inGame = inGame + 1
                    shapes[string.find(name, "%s") and "space" or string.find(name, "-", 1, true) and "hyphen" or "one word"] = true
                    local mode = Mode(game.richPresence)
                    if mode then
                        modes[mode] = (modes[mode] or 0) + 1
                    else
                        noMode = noMode + 1
                    end
                    if ns.ChatService.IsPlainText(game.factionName) then
                        factions = factions + 1
                    end
                end
            end
        end
        local function Sorted(set)
            local list = {}
            for each in pairs(set) do
                list[#list + 1] = each
            end
            table.sort(list)
            return #list > 0 and table.concat(list, ", ") or "none seen"
        end
        Add("names", "Battle.net friends", "ok", string.format("%s friends, %d on a character of this game (project %s), names: %s",
            Describe(total), inGame, Describe(WOW_PROJECT_ID), Sorted(shapes)))
        local counted = {}
        for mode, count in pairs(modes) do
            counted[mode .. " " .. count] = true
        end
        Add("names", "Battle.net modes", ownMode and "ok" or "warn", string.format(
            "own mode %s; friends: %s, %d without; faction named for %d",
            ownMode or "unknown (only the faction tells who is out of reach)", Sorted(counted), noMode, factions))
    else
        Add("names", "Battle.net friends", "warn", "BNGetNumFriends or C_BattleNet.GetFriendAccountInfo is missing")
    end
    -- Tidying up the fellows compares with the friends list and the
    -- guild roster, also for people who are offline: whether both list them,
    -- and with GUIDs. Counts only, no names.
    local IsPlainText = ns.ChatService.IsPlainText
    if C_FriendList and C_FriendList.GetNumFriends and C_FriendList.GetFriendInfoByIndex then
        local total = C_FriendList.GetNumFriends()
        local withGuid = 0
        if not ns.IsSecret(total) and type(total) == "number" then
            for i = 1, total do
                local info = C_FriendList.GetFriendInfoByIndex(i)
                if not ns.IsSecret(info) and type(info) == "table" and IsPlainText(info.guid) then
                    withGuid = withGuid + 1
                end
            end
        end
        Add("names", "friends list", "ok", string.format("%s friends, %d with a GUID", Describe(total), withGuid))
    end
    if IsInGuild and GetNumGuildMembers and GetGuildRosterInfo then
        local inGuild = IsInGuild()
        if ns.IsSecret(inGuild) or not inGuild then
            Add("names", "guild roster", "ok", "not in a guild")
        else
            local total, online = GetNumGuildMembers()
            local usable = not ns.IsSecret(total) and type(total) == "number"
            local offline, withGuid = 0, 0
            for i = 1, usable and total or 0 do
                local _, _, _, _, _, _, _, _, isOnline, _, _, _, _, _, _, _, guid = GetGuildRosterInfo(i)
                if IsPlainText(guid) then
                    withGuid = withGuid + 1
                end
                if not ns.IsSecret(isOnline) and not isOnline then
                    offline = offline + 1
                end
            end
            Add("names", "guild roster", usable and total > 0 and "ok" or "warn", string.format(
                "%s members (%s online), %d listed as offline, %d with a GUID", Describe(total), Describe(online), offline, withGuid))
        end
    end
    -- Aliases in chat find the name in the game's notices that someone came
    -- online (in a player link) or went offline (as plain text, once).
    local online, offline = ERR_FRIEND_ONLINE_SS, ERR_FRIEND_OFFLINE_S
    local linked = type(online) == "string" and string.find(online, "|Hplayer:", 1, true) ~= nil
    local slots = type(offline) == "string" and select(2, string.gsub(offline, "%%s", "")) or 0
    Add("names", "online notices", linked and slots == 1 and "ok" or "warn", string.format(
        "online line %s, offline line has %d name slot(s)", linked and "links the name" or "has no player link", slots))
    local menu = ns.features.aliasMenu
    if menu and Menu and Menu.GetOpenMenuTags then
        Add("names", "context menu", "ok", #menu.TAGS .. " menu tags hooked while the feature is on")
    elseif menu then
        Add("names", "context menu", "warn", "Menu.GetOpenMenuTags is missing; the menu API may differ")
    end
end

-- The chronicle knows abilities and items by the game's IDs, most of them
-- taken from Classic: whether this client knows each one. One that it does
-- not know is never recorded; the line names it.
local function CheckChronicleIds()
    local Chronicle = ns.ChronicleService
    if not Chronicle then
        return
    end
    local IsPlainText = ns.ChatService.IsPlainText
    if C_Spell and C_Spell.GetSpellName then
        local total, missing = 0, {}
        for _, ability in ipairs(Chronicle.abilities) do
            local spells = { ability.spell }
            for _, spell in ipairs(ability.also or {}) do
                spells[#spells + 1] = spell
            end
            for _, spell in ipairs(spells) do
                total = total + 1
                if not IsPlainText(C_Spell.GetSpellName(spell)) then
                    missing[#missing + 1] = spell .. " (" .. ability.id .. ")"
                end
            end
        end
        if #missing == 0 then
            Add("chronicle", "ability spells", "ok", "the client knows all " .. total)
        else
            Add("chronicle", "ability spells", "warn", string.format("%d of %d unknown to the client, never recorded: %s",
                #missing, total, table.concat(missing, ", ")))
        end
    else
        Add("chronicle", "ability spells", "warn", "C_Spell.GetSpellName is missing; the IDs cannot be checked")
    end
    if C_Item and C_Item.GetItemInfoInstant then
        local missing = {}
        for _, item in ipairs(Chronicle.items) do
            if C_Item.GetItemInfoInstant(item.item) == nil then
                missing[#missing + 1] = tostring(item.item)
            end
        end
        if #missing == 0 then
            Add("chronicle", "special items", "ok", "the client knows all " .. #Chronicle.items)
        else
            Add("chronicle", "special items", "warn", string.format("%d of %d unknown to the client, never recorded: %s",
                #missing, #Chronicle.items, table.concat(missing, ", ")))
        end
    else
        Add("chronicle", "special items", "warn", "C_Item.GetItemInfoInstant is missing; the IDs cannot be checked")
    end
    -- The last bosses' kill counts (issue #146): read by category and position, as Forever's window does.
    local total, missing, seen = 0, {}, {}
    for _, statistic in pairs(Chronicle.finalBosses) do
        if type(statistic) == "number" and not seen[statistic] then
            seen[statistic], total = true, total + 1
            if Chronicle.BossKills(statistic) == nil then
                missing[#missing + 1] = tostring(statistic)
            end
        end
    end
    table.sort(missing)
    if #missing == 0 then
        Add("chronicle", "boss kill counts", "ok", "the client counts all " .. total)
    else
        Add("chronicle", "boss kill counts", "warn", string.format("%d of %d not found in category %d, first clears unknown: %s",
            #missing, total, Chronicle.BOSS_KILLS, table.concat(missing, ", ")))
    end
    -- The milestones' statistics: name and value as this client reports them,
    -- and the number read from it (money in copper), so a wrong ID or an
    -- unknown way of writing money shows here.
    local wanted, lines, unknown = {}, {}, 0
    for _, row in ipairs(Chronicle.milestones) do
        wanted[row.stat] = true
    end
    local texts = Chronicle.Statistics(wanted)
    for _, row in ipairs(Chronicle.milestones) do
        local name = GetAchievementInfo and select(2, GetAchievementInfo(row.stat))
        local text = texts[row.stat]
        if not IsPlainText(name) or text == nil then
            unknown = unknown + 1
        end
        lines[#lines + 1] = string.format("%d %s = %s -> %s", row.stat, IsPlainText(name) and name or "?",
            -- the bug report's edit box takes "|" for the start of a code
            text and (string.gsub(text, "|", "!")) or "?", tostring(Chronicle.StatisticValue(text)))
    end
    Add("chronicle", "milestone statistics", unknown == 0 and "ok" or "warn", string.format("%d of %d unknown; coins %s %s %s; %s",
        unknown, #Chronicle.milestones, tostring(GOLD_AMOUNT_SYMBOL), tostring(SILVER_AMOUNT_SYMBOL), tostring(COPPER_AMOUNT_SYMBOL),
        table.concat(lines, "; ")))
end

local function CheckIdleCost()
    local active, total = ns:CountActiveFeatures()
    local memory
    if UpdateAddOnMemoryUsage and GetAddOnMemoryUsage then
        local ok, value = pcall(function()
            UpdateAddOnMemoryUsage()
            return GetAddOnMemoryUsage(ADDON_NAME)
        end)
        if ok and type(value) == "number" and not ns.IsSecret(value) then
            memory = math.floor(value + 0.5)
        end
    end
    report.idle = {
        events = ns:CountRegisteredEvents(),
        activeFeatures = active,
        totalFeatures = total,
        memoryKB = memory,
    }
end

local CHECKS = {
    CheckClient,
    CheckKnownApi,
    CheckFeatures,
    CheckMedia,
    CheckSkins,
    CheckFonts,
    CheckNames,
    CheckChronicleIds,
    CheckIdleCost,
}

local function OnCheckError(message)
    return Describe(message)
end

-- Explicit /fam test recipes only. The generated API catalog and legacy
-- profession windows differ between builds. Do not retain player recipe lists.
function ns:ProbeRecipes()
    local trade = C_TradeSkillUI or {}
    local errors = 0
    local function Read(fn, ...)
        if type(fn) ~= "function" then return end
        local ok, a, b, _, _, _, f, g = pcall(fn, ...)
        if not ok then errors = errors + 1 return end
        return a, b, f, g
    end
    local function Number(value)
        if not ns.IsSecret(value) and type(value) == "number" then return value end
    end
    local function Shown(frame)
        if frame then
            local shown = Read(frame.IsShown, frame)
            if not ns.IsSecret(shown) and shown then return 1 end
        end
        return 0
    end
    local function Learned(id)
        local info = Read(trade.GetRecipeInfo, id)
        if ns.IsSecret(info) or type(info) ~= "table" or ns.IsSecret(info.learned) then return "?" end
        if info.learned == true then return "+" end
        if info.learned == false then return "-" end
        return "?"
    end
    local _, build = Read(GetBuildInfo)
    local parts = { "build=" .. Describe(build), "game=" .. GetLocale(), "addon=" .. ns:GetLocaleCode(),
        "frames=" .. Shown(TradeSkillFrame) .. "/" .. Shown(CraftFrame) .. "/" .. Shown(ProfessionsFrame) }
    local item = C_Item or {}
    local function Available(fn) return type(fn) == "function" and "+" or "-" end
    parts[#parts + 1] = "api=" .. Available(item.GetItemInfoInstant) .. Available(item.GetItemSpell)
        .. Available(trade.GetAllRecipeIDs) .. Available(trade.GetRecipeInfo)
        .. Available(GetTradeSkillRecipeLink) .. Available(GetCraftRecipeLink)
    local skills = {}
    for _, profession in ipairs(ns.ProfessionService.List()) do skills[profession.skill] = true end
    local function Window(label, countFn, linkFn)
        local n = Number(Read(countFn))
        local count, links, confirmed = math.min(n or 0, 64), 0, 0
        for i = 1, count do
            local link = Read(linkFn, i)
            if not ns.IsSecret(link) and type(link) == "string" then
                local id = tonumber(link:match("enchant:(%d+)") or link:match("spell:(%d+)"))
                if id then
                    links = links + 1
                    if Learned(id) == "+" then confirmed = confirmed + 1 end
                end
            end
        end
        parts[#parts + 1] = label .. "=" .. (n or "?") .. "/" .. count .. "/"
            .. (type(linkFn) == "function" and links or "?") .. "/" .. confirmed
    end
    Window("trade", GetNumTradeSkills, GetTradeSkillRecipeLink)
    Window("craft", GetNumCrafts, GetCraftRecipeLink)
    local ids = Read(trade.GetAllRecipeIDs)
    local size, checked, known, unknown = "?", 0, 0, 0
    if not ns.IsSecret(ids) and type(ids) == "table" then
        size = #ids
        for i = 1, math.min(size, 64) do
            local id = Number(ids[i])
            local state = id and Learned(id)
            checked = checked + 1
            if state == "+" then known = known + 1 elseif state == "-" then unknown = unknown + 1 end
        end
    end
    parts[#parts + 1] = "modern=" .. size .. "/" .. checked .. "/" .. known .. "/" .. unknown
    local books, totalKnown, totalChecked, totalUnreadable = {}, 0, 0, 0
    for skill in pairs(skills) do
        local items, scanned, learned, unavailable = ns.RecipeService.Snapshot(skill)
        if items then
            books[skill] = items
            totalKnown = totalKnown + learned
            totalChecked = totalChecked + scanned
            totalUnreadable = totalUnreadable + unavailable
            parts[#parts + 1] = "book" .. skill .. "=" .. learned .. "/" .. scanned .. "/" .. unavailable
        end
    end
    for _, sample in ipairs(ns.ProfessionService.recipeSamples) do
        local id, spell, subclass, skill = unpack(sample)
        local found, _, class, sub = Read(item.GetItemInfoInstant, id)
        local _, use = Read(item.GetItemSpell, id)
        local match = Number(found) == id and Number(class) == 9 and Number(sub) == subclass
        parts[#parts + 1] = id .. "=" .. (Number(class) or "?") .. "/" .. (Number(sub) or "?")
            .. (match and "+" or "?") .. "/" .. (Number(use) or "?") .. (Number(use) == spell and "+" or "?")
            .. "/" .. Learned(spell) .. (skills[skill] and "*" or "")
            .. "/" .. (books[skill] and books[skill][id] and "+" or "?")
    end
    parts[#parts + 1] = "errors=" .. errors
    local history = self.global.recipeProbes
    if type(history) ~= "table" then history = {} end
    if #history >= 6 then table.remove(history, 1) end
    history[#history + 1] = table.concat(parts, " ")
    self.global.recipeProbes = history
    self:Print(L.msg_recipe_probe:format(totalKnown, totalChecked, totalUnreadable))
end

-- Runs every check and stores the report. Returns the report. quiet: no
-- lines in the chat (the bug report runs it for its own text).
function ns:RunSelfTest(quiet)
    report = {
        schema = REPORT_SCHEMA,
        time = date and date("%Y-%m-%d %H:%M:%S") or "?",
        addonVersion = ns.version,
        summary = { ok = 0, warn = 0, fail = 0 },
        checks = {},
        features = {},
    }
    for i = 1, #CHECKS do
        -- A check that errors must not hide the results of the others.
        local ok, message = xpcall(CHECKS[i], OnCheckError)
        if not ok then
            Add("selftest", "check " .. i, "fail", "check raised an error: " .. tostring(message))
        end
    end
    local log = ns.global and ns.global.devLog
    report.loggedProblems = log and #log or 0

    local result = report
    report = nil
    if ns.global then
        ns.global.selfTest = result
    end
    if quiet then
        return result
    end

    local summary = result.summary
    ns:Print(L.msg_selftest:format(summary.ok, summary.warn, summary.fail))
    local printed = 0
    for i = 1, #result.checks do
        local check = result.checks[i]
        if check.status ~= "ok" and printed < MAX_CHAT_LINES then
            printed = printed + 1
            ns:Print(string.format("  [%s] %s / %s: %s", check.status, check.group, check.name, check.detail))
        end
    end
    return result
end

---------------------------------------------------------------------------
-- Developer mode: log blocked actions and Lua warnings, test after login
---------------------------------------------------------------------------

local devOwner = {}

local function Log(kind, text)
    local log = ns.global.devLog
    if not log then
        log = {}
        ns.global.devLog = log
    end
    if #log >= MAX_LOG_ENTRIES then
        table.remove(log, 1)
    end
    log[#log + 1] = { time = date and date("%Y-%m-%d %H:%M:%S") or "?", kind = kind, text = text }
end

local function OnActionBlocked(_, event, addon, action)
    if not ns.IsSecret(addon) and addon == ADDON_NAME then
        Log(event, Describe(action))
    end
end

local function OnLuaWarning(_, event, text)
    if not ns.IsSecret(text) and type(text) == "string" and text:find(ADDON_NAME, 1, true) then
        Log(event, text)
    end
end

-- Quest probe: does the client tell when a party member's quests change, and
-- does C_QuestLog.IsUnitOnQuest hold at a distance? Traced in developer mode
-- (kind QUEST) to learn whether the groups can list quests done together.
-- shortcut: a measurement only; remove once docs/campfire.md has the answer.
local QUEST_EVENTS = { "UNIT_QUEST_LOG_CHANGED", "QUEST_ACCEPTED", "QUEST_WATCH_UPDATE", "QUEST_TURNED_IN", "QUEST_REMOVED" }
local questsOf = {} -- [guid] = { [questID] = true }: which of the player's quests a party member was on

local function Flag(value)
    return ns.IsSecret(value) and "secret" or value and "yes" or "no"
end

-- The quests to ask about: the player's own, and those a member was on before
-- (IsUnitOnQuest takes any ID, so a quest the player turned in can still be
-- seen to leave the member's log).
local function QuestIDs(old)
    local ids, seen = {}, {}
    for i = 1, C_QuestLog.GetNumQuestLogEntries() do
        local info = C_QuestLog.GetInfo(i)
        local id = info and not info.isHeader and info.questID
        if type(id) == "number" and not seen[id] then
            seen[id], ids[#ids + 1] = true, id
        end
    end
    for id in pairs(old or {}) do
        if not seen[id] then
            seen[id], ids[#ids + 1] = true, id
        end
    end
    table.sort(ids)
    return ids
end

local function OnItList(questID)
    local units = {}
    for i = 1, 4 do
        local unit = "party" .. i
        if UnitGUID(unit) then
            local on = C_QuestLog.IsUnitOnQuest(unit, questID)
            units[#units + 1] = ns.IsSecret(on) and (unit .. "?") or on and unit or nil
        end
    end
    return #units > 0 and table.concat(units, " ") or "nobody"
end

local function OnQuestEvent(_, event, arg)
    if event == "UNIT_QUEST_LOG_CHANGED" then
        if arg == "player" then
            ns:DevTrace("QUEST", "player log changed")
            return
        end
        local guid = type(arg) == "string" and arg:match("^party%d$") and UnitGUID(arg)
        if ns.IsSecret(guid) or not guid then
            return
        end
        local old = questsOf[guid]
        local now, gone, new = {}, {}, {}
        for _, id in ipairs(QuestIDs(old)) do
            local on = C_QuestLog.IsUnitOnQuest(arg, id)
            if ns.IsSecret(on) then
                ns:DevTrace("QUEST", arg .. " changed, IsUnitOnQuest secret")
                return
            end
            now[id] = on or nil
            if on and not (old and old[id]) then
                new[#new + 1] = "+" .. id
            elseif not on and old and old[id] then
                gone[#gone + 1] = "-" .. id
            end
        end
        questsOf[guid] = now
        local diff = table.concat(gone, " ") .. (#gone > 0 and #new > 0 and " " or "") .. table.concat(new, " ")
        local visible = UnitIsVisible and Flag(UnitIsVisible(arg)) or "unknown"
        ns:DevTrace("QUEST", string.format("%s changed (visible %s, online %s)%s: %s", arg, visible,
            Flag(UnitIsConnected(arg)), old and "" or " first look", diff ~= "" and diff or "same quests"))
    elseif event == "QUEST_WATCH_UPDATE" then
        ns:DevTrace("QUEST", "progress " .. tostring(arg))
    elseif event == "QUEST_REMOVED" then
        ns:DevTrace("QUEST", "removed " .. tostring(arg))
    else
        local what = event == "QUEST_ACCEPTED" and "accepted " or "turned in "
        ns:DevTrace("QUEST", what .. tostring(arg) .. ", on it: " .. OnItList(arg))
    end
end

local function SetDevEvents(enabled)
    local probe = C_QuestLog and C_QuestLog.IsUnitOnQuest and C_QuestLog.GetInfo
    if enabled then
        ns:RegisterEvent("ADDON_ACTION_BLOCKED", devOwner, OnActionBlocked)
        ns:RegisterEvent("ADDON_ACTION_FORBIDDEN", devOwner, OnActionBlocked)
        ns:RegisterEvent("LUA_WARNING", devOwner, OnLuaWarning)
        for _, event in ipairs(probe and QUEST_EVENTS or {}) do
            ns:RegisterEvent(event, devOwner, OnQuestEvent)
        end
    else
        ns:UnregisterEvent("ADDON_ACTION_BLOCKED", devOwner)
        ns:UnregisterEvent("ADDON_ACTION_FORBIDDEN", devOwner)
        ns:UnregisterEvent("LUA_WARNING", devOwner)
        for _, event in ipairs(QUEST_EVENTS) do
            ns:UnregisterEvent(event, devOwner)
        end
        questsOf = {}
    end
end

-- A note for the developer log; kept only in developer mode. Never pass
-- names or other text of the player here.
function ns:DevLog(kind, text)
    if ns.global and ns.global.dev == true then
        Log(kind, text)
    end
end

function ns:IsDevMode()
    return ns.global ~= nil and ns.global.dev == true
end

-- The trace: what the addon does step by step, where a feature cannot be
-- followed otherwise (sharing: every message sent and received, and why one
-- was ignored). Kept only in developer mode, at most MAX_TRACE_ENTRIES, in
-- FamulusDB.devTrace; tools/read_selftest.lua prints it. The same line again
-- within FOLD_SECONDS counts up the last one (twenty entries caught up are
-- one line), and each session begins with a line of its own. Never pass names
-- or other text of the player here.
local traceStarted, lastTraceAt = false, nil

local function TraceLine(trace, kind, text)
    if #trace >= MAX_TRACE_ENTRIES then
        table.remove(trace, 1)
    end
    trace[#trace + 1] = { time = date and date("%Y-%m-%d %H:%M:%S") or "?", kind = kind, text = text }
end

function ns:DevTrace(kind, text)
    if not self:IsDevMode() then
        return
    end
    local trace = ns.global.devTrace
    if type(trace) ~= "table" then
        trace = {}
        ns.global.devTrace = trace
    end
    if not traceStarted then
        traceStarted = true
        TraceLine(trace, "SESSION", "login or reload, Famulus " .. tostring(ns.version))
    end
    local now = GetTime()
    local last = trace[#trace]
    if last and last.kind == kind and last.text == text and lastTraceAt and now - lastTraceAt <= FOLD_SECONDS then
        last.n = (last.n or 1) + 1
    else
        TraceLine(trace, kind, text)
    end
    lastTraceAt = now
end

function ns:SetDevMode(enabled)
    enabled = enabled and true or false
    if not ns.global or enabled == self:IsDevMode() then
        return
    end
    ns.global.dev = enabled or nil
    if not enabled then
        local browser = ns.UI.SoundBrowser.Frame()
        if browser then browser:Hide() end
        ns.global.devLog, ns.global.devTrace = nil, nil
        traceStarted, lastTraceAt = false, nil
    end
    SetDevEvents(enabled)
    ns:Print(enabled and L.msg_dev_on or L.msg_dev_off)
end

---------------------------------------------------------------------------
-- Bug report: what helps to find a bug, as plain text the player copies into
-- an issue ("/fam report", About › "Bug report"; UI/Window/Report.lua shows it).
-- In English, for whoever reads the issue. No names: the log and the trace
-- hold tags only, and nothing else here names anybody.
---------------------------------------------------------------------------

local REPORT_CHECKS = 40 -- checks that are not ok, at most
local REPORT_TRACE = 80 -- the newest lines of the trace

-- An edit box takes "|" as the start of a code, so the text has none.
local function Plain(text)
    return (string.gsub(tostring(text), "|", "/"))
end

function ns:BugReport()
    local result = self:RunSelfTest(true)
    local lines = {}
    local function Line(format, ...)
        lines[#lines + 1] = Plain(select("#", ...) > 0 and string.format(format, ...) or format)
    end

    local client = result.client or {}
    Line("Famulus %s, client %s (build %s, %s), interface %s", tostring(ns.version), client.version, client.build,
        client.date, client.toc)
    Line("Made %s, client language %s, Famulus language %s", result.time, client.locale, tostring(ns:GetLocaleCode()))
    Line("Data version %s, %s profile, developer mode %s", tostring(ns.global and ns.global.dataVersion),
        ns:UsesCharacterProfile() and "character" or "account", self:IsDevMode() and "on" or "off")

    -- What runs, what is off, and what cannot run here.
    local on, off, other = {}, {}, {}
    for _, feature in ipairs(ns.featureList) do
        local state = result.features[feature.id] or {}
        if feature.failed then
            other[#other + 1] = feature.id .. " (failed)"
        elseif not state.available then
            local why = not feature:IsShown() and "addon not loaded"
                or feature.addon and (feature.addon .. " without the API it needs") or "not available"
            other[#other + 1] = feature.id .. " (" .. why .. ")"
        elseif feature.enabled then
            on[#on + 1] = feature.id
        elseif ns:GetOption(feature.id, "enabled") then
            off[#off + 1] = feature.id .. " (area off)"
        else
            off[#off + 1] = feature.id
        end
    end
    local areasOff = {}
    for _, area in ipairs(ns.areas or {}) do
        if not ns:IsCategoryEnabled(area.id) then
            areasOff[#areasOff + 1] = area.id
        end
    end
    Line("")
    Line("On: %s", #on > 0 and table.concat(on, ", ") or "nothing")
    Line("Off: %s", #off > 0 and table.concat(off, ", ") or "nothing")
    if #other > 0 then
        Line("Cannot run: %s", table.concat(other, ", "))
    end
    if #areasOff > 0 then
        Line("Areas switched off: %s", table.concat(areasOff, ", "))
    end
    local idle = result.idle or {}
    Line("Running: %s of %s features, %s game events, %s KB memory", tostring(idle.activeFeatures),
        tostring(idle.totalFeatures), tostring(idle.events), tostring(idle.memoryKB or "?"))
    local sharing = ns.features.sharing
    if sharing and sharing.enabled and sharing.Status then
        Line("Sharing: %d linked, %d friends and guild members online, %d messages waiting", sharing.Status())
    end

    local summary = result.summary
    Line("")
    Line("Self-test: %d ok, %d warnings, %d failed", summary.ok, summary.warn, summary.fail)
    -- Failures first, then warnings.
    local listed = 0
    for _, status in ipairs({ "fail", "warn" }) do
        for _, check in ipairs(result.checks) do
            if check.status == status and listed < REPORT_CHECKS then
                listed = listed + 1
                Line("[%s] %s / %s: %s", status, tostring(check.group), tostring(check.name), tostring(check.detail))
            end
        end
    end
    if summary.fail + summary.warn > listed then
        Line("... and %d more", summary.fail + summary.warn - listed)
    end

    if not self:IsDevMode() then
        Line("")
        Line("Developer mode is off: no log, no trace.")
        return table.concat(lines, "\n")
    end
    local log = ns.global.devLog or {}
    Line("")
    Line("Developer log (%d):", #log)
    for _, entry in ipairs(log) do
        Line("%s  %s  %s", tostring(entry.time), tostring(entry.kind), tostring(entry.text))
    end
    local trace = ns.global.devTrace or {}
    local first = math.max(1, #trace - REPORT_TRACE + 1)
    Line("")
    Line("Trace (the last %d of %d lines):", #trace - first + 1, #trace)
    for i = first, #trace do
        local entry = trace[i]
        local times = (tonumber(entry.n) or 1) > 1 and ("  (" .. entry.n .. " times)") or ""
        Line("%s  %s  %s%s", tostring(entry.time), tostring(entry.kind), tostring(entry.text), times)
    end
    return table.concat(lines, "\n")
end

ns:On("LOGIN", function()
    if not ns:IsDevMode() then
        return
    end
    SetDevEvents(true)
    -- Give load-on-demand parts of the default UI a moment to settle.
    C_Timer.After(3, function()
        if ns:IsDevMode() then
            ns:RunSelfTest()
        end
    end)
end)
