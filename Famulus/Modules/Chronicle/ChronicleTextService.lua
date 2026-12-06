-- Localized headlines, details and names for chronicle entries.

local _, ns = ...
local L = ns.L
local IsPlainText = ns.ChatService.IsPlainText

local ChronicleTextService = {}
ns.ChronicleTextService = ChronicleTextService

-- A zone for a sentence, or nil.
local function Place(entry)
    return type(entry.zone) == "string" and entry.zone or nil
end

-- Two parts of a detail line, either may be missing.
local function Join(a, b)
    if a and b then
        return a .. "  ·  " .. b
    end
    return a or b
end

-- Names for a sentence: "Mira and Tom" (alias, else first name), or nil.
local function Names(list)
    if type(list) ~= "table" then
        return nil
    end
    local names = {}
    for _, name in ipairs(list) do
        if type(name) == "string" and name ~= "" then
            names[#names + 1] = ns.AliasService.Short(name)
        end
    end
    return #names > 0 and ns.NameList(names) or nil
end

-- Who was there, for a boss or death in a group: "with Mira and Tom", for a
-- death "fell together with Mira" when they died too, or "with 12 others" in a
-- raid. Nil without a group.
local function Party(entry)
    local fell = Names(entry.fell)
    if fell then
        return L.c_fell_with:format(fell)
    end
    local with = Names(entry.with)
    if with then
        return L.c_with:format(with)
    end
    local others = tonumber(entry.others)
    if others and others > 0 then
        return ns.Plural("c_with_others", others):format(others)
    end
    return nil
end

-- A friend's name as the player knows them: the alias, if there is one.
-- A sample (ChronicleService.Sample) may bring the alias it shows under.
local function Friend(entry)
    local name = entry.who or L.c_someone
    local alias = entry.sampleAlias or ns.AliasService and ns.AliasService.Get(name)
    if alias then
        return alias, name
    end
    return name, nil
end

-- A friend's name as the chronicle shows it: the alias with the
-- character's name in brackets behind it ("Anna (Jaina Proudmoore)"),
-- unless the player switched that off; without an alias, the name. An alias
-- that is the first name would stand twice ("Ori (Ori Schattenflut)"): then
-- the character's name alone.
local function Label(entry)
    local name, realName = Friend(entry)
    if realName and ns:GetOption("general", "chronicleNames") then
        local first = ns.Lower(realName):match("^(%S+)")
        if first == ns.Lower(name) then
            return realName
        end
        return name .. " (" .. realName .. ")"
    end
    return name
end

-- The name of an entry's item: as this client names it, else as the one
-- who told of it did.
local function ItemName(entry)
    local id = tonumber(entry.item)
    local name = id and C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
    if IsPlainText(name) then
        return name
    end
    return entry.name or L.c_an_item
end

-- The name of an entry's mount: as this client names it, else as the one
-- who got it did.
local function MountName(entry)
    local id, journal = tonumber(entry.mount), C_MountJournal
    local name = id and journal and journal.GetMountInfoByID and journal.GetMountInfoByID(id)
    if IsPlainText(name) then
        return name
    end
    return entry.name or L.c_a_mount
end

-- The name of an entry's ability: as this client names its spell, else as
-- the one who learned it did.
local function AbilityName(entry, known)
    local name = known and C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(known.spell)
    if IsPlainText(name) then
        return name
    end
    return entry.name or L.c_an_ability
end

-- A count as the game writes large numbers ("10,000").
local function Count(n)
    n = tonumber(n) or 0
    return BreakUpLargeNumbers and BreakUpLargeNumbers(n) or tostring(n)
end

-- Copper as the game writes money with its coin letters ("12g 3s", "12G 3S"
-- on a German client), without the coins that are 0.
local function Money(copper)
    copper = math.max(0, math.floor(tonumber(copper) or 0))
    local parts = {}
    for _, coin in ipairs({
        { 10000, GOLD_AMOUNT_SYMBOL or "g" },
        { 100, SILVER_AMOUNT_SYMBOL or "s" },
        { 1, COPPER_AMOUNT_SYMBOL or "c" },
    }) do
        local count = math.floor(copper / coin[1])
        copper = copper - count * coin[1]
        if count > 0 or (coin[1] == 1 and #parts == 0) then
            parts[#parts + 1] = Count(count) .. coin[2]
        end
    end
    return table.concat(parts, " ")
end

-- title(entry): the headline. detail(entry): the line below it, or nil.
-- An entry with `who` tells of a friend and names them in the headline.
local kinds = {
    level = {
        title = function(e)
            if e.who then
                return L.c_their_level:format(Label(e), tonumber(e.level) or 0)
            end
            return L.c_level:format(tonumber(e.level) or 0)
        end,
        detail = function(e)
            return Place(e) and L.c_in:format(Place(e)) or nil
        end,
    },
    death = {
        title = function(e)
            if e.who then
                return Place(e) and L.c_their_death:format(Label(e), Place(e)) or L.c_their_death_nowhere:format(Label(e))
            end
            return Place(e) and L.c_death:format(Place(e)) or L.c_death_nowhere
        end,
        detail = function(e)
            return Join(e.level and L.c_at_level:format(tonumber(e.level) or 0), Party(e))
        end,
    },
    -- The last boss of an instance clears it (`instance`, its name); else a
    -- boss defeated for the first time by the character says so (`first`).
    boss = {
        title = function(e)
            if type(e.instance) == "string" then
                if e.who then
                    return L.c_their_cleared:format(Label(e), e.instance)
                end
                -- firstEver: the server's kill count says so (OwnJourney.lua), not only Famulus's memory.
                return (e.firstEver and L.c_cleared_first or L.c_cleared):format(e.instance)
            end
            local first = e.first and "_first" or ""
            if e.who then
                return L["c_their_boss" .. first]:format(Label(e), e.name or L.c_a_foe)
            end
            return L["c_boss" .. first]:format(e.name or L.c_a_foe)
        end,
        detail = function(e)
            return Join(Place(e) and L.c_in:format(Place(e)), Party(e))
        end,
    },
    achievement = {
        title = function(e)
            if e.who then
                return L.c_their_achievement:format(Label(e), e.name or L.c_a_challenge)
            end
            return L.c_achievement:format(e.name or L.c_a_challenge)
        end,
    },
    -- The first time in a dungeon or a raid: its name in `instance`, so that
    -- the book, which leaves out the place, still names it.
    instance = {
        title = function(e)
            local name = type(e.instance) == "string" and e.instance or "?"
            if e.who then
                return L.c_their_instance:format(Label(e), name)
            end
            return L.c_instance:format(name)
        end,
        detail = function(e)
            return Party(e) or e.level and L.c_at_level:format(tonumber(e.level) or 0) or nil
        end,
    },
    -- A PvP rank: its number, and below it its title as the one who reached
    -- it saw it (it depends on their faction).
    pvpRank = {
        title = function(e)
            if e.who then
                return L.c_their_pvp_rank:format(Label(e), tonumber(e.rank) or 0)
            end
            return L.c_pvp_rank:format(tonumber(e.rank) or 0)
        end,
        detail = function(e)
            return type(e.name) == "string" and e.name or nil
        end,
    },
    zone = {
        title = function(e)
            if e.who then
                return L.c_their_zone:format(Label(e), Place(e) or "?")
            end
            return Place(e) and L.c_zone:format(Place(e)) or L.c_zone_nowhere
        end,
        detail = function(e)
            return e.level and L.c_at_level:format(tonumber(e.level) or 0) or nil
        end,
    },
    ability = {
        -- Riding has its own sentences; every other ability is named as the
        -- game names its spell, also one this version does not know (a
        -- friend's newer addon).
        title = function(e)
            local known = type(e.ability) == "string" and ns.ChronicleService.Ability(e.ability) or nil
            if e.who then
                if known and known.sentences then
                    return L["c_their_ability_" .. e.ability]:format(Label(e))
                end
                return L.c_their_profession:format(Label(e), AbilityName(e, known))
            end
            if known and known.sentences then
                return L["c_ability_" .. e.ability]
            end
            return L.c_profession:format(AbilityName(e, known))
        end,
        detail = function(e)
            return e.level and L.c_at_level:format(tonumber(e.level) or 0) or nil
        end,
    },
    item = {
        title = function(e)
            if e.who then
                return L.c_their_item:format(Label(e), ItemName(e))
            end
            return L.c_item:format(ItemName(e))
        end,
        detail = function(e)
            return Place(e) and L.c_in:format(Place(e)) or nil
        end,
    },
    mount = {
        title = function(e)
            if e.who then
                return L.c_their_mount:format(Label(e), MountName(e))
            end
            return L.c_mount:format(MountName(e))
        end,
        detail = function(e)
            return Place(e) and L.c_in:format(Place(e)) or nil
        end,
    },
    profession = {
        title = function(e)
            if e.who then
                return L.c_their_profession:format(Label(e), e.name or L.c_a_craft)
            end
            return L.c_profession:format(e.name or L.c_a_craft)
        end,
    },
    skill = {
        title = function(e)
            if e.who then
                return L.c_their_skill:format(Label(e), e.name or L.c_a_craft, tonumber(e.rank) or 0)
            end
            return L.c_skill:format(e.name or L.c_a_craft, tonumber(e.rank) or 0)
        end,
    },
    -- A statistic of the game passed a mark (ChronicleService.milestones):
    -- "Hugs given: 100". One this version does not know (a friend's newer
    -- addon) still tells its number.
    milestone = {
        title = function(e)
            local known = type(e.milestone) == "string" and ns.ChronicleService.Milestone(e.milestone)
            local told = known and L["c_ms_" .. e.milestone]:format(Count(e.count))
                or L.c_ms_unknown:format(Count(e.count))
            if e.who then
                return L.c_their_milestone:format(Label(e), told)
            end
            return told
        end,
        detail = function(e)
            return e.level and L.c_at_level:format(tonumber(e.level) or 0) or nil
        end,
    },
    -- Gold the player put into the guild bank (OwnJourney.lua).
    deposit = {
        title = function(e)
            if e.who then
                return L.c_their_deposit:format(Label(e), Money(e.money))
            end
            return L.c_deposit:format(Money(e.money))
        end,
        detail = function(e)
            return e.level and L.c_at_level:format(tonumber(e.level) or 0) or nil
        end,
    },
    -- Famulus is new on this account; friends and guild can welcome them
    -- (written once, when sharing is first on: Modules/Chronicle/Sharing.lua).
    joined = {
        title = function(e)
            if e.who then
                return L.c_their_joined:format(Label(e))
            end
            return L.c_joined
        end,
        detail = function(e)
            return e.level and L.c_at_level:format(tonumber(e.level) or 0) or nil
        end,
    },
}
-- Seen on the friends list rather than told by the friend: a level-up.
kinds.friendLevel = kinds.level

-- Recording and loading share the formatter's list of event kinds.
function ChronicleTextService.IsKind(kind)
    return kinds[kind] ~= nil
end

-- Headline and detail of an entry. anonymous: the headline does not name
-- the friend ("Reached level 20" instead of "Jaina reaches level 20"),
-- for places that say whose event it is by other means.
function ChronicleTextService.Text(entry, anonymous)
    local spec = kinds[entry.k]
    if not spec then
        return "", nil
    end
    local told = entry
    if anonymous and entry.who then
        told = setmetatable({ who = false }, { __index = entry })
    end
    local detail = spec.detail and spec.detail(entry) or nil
    -- Under an alias, the character's name stands in brackets wherever the
    -- friend is named (Label), not in the detail line.
    if entry.who and entry.via then
        detail = Join(detail, L.c_via:format(entry.via))
    end
    return spec.title(told), detail
end

-- Several entries told as one, the way the book bundles what repeats: deaths
-- in one place, zones discovered, or levels of one friend. run: the entries, newest first,
-- all of one kind and one person. Headline and detail like Text.
function ChronicleTextService.TextRun(run, anonymous)
    local newest, count = run[1], #run
    local name = newest.who and not anonymous and Label(newest) or nil
    local zone, low, high = Place(newest), nil, nil
    for _, entry in ipairs(run) do
        local level = tonumber(entry.level)
        if level then
            low, high = math.min(low or level, level), math.max(high or level, level)
        end
        if Place(entry) ~= zone then
            zone = nil
        end
    end
    local title, detail
    if newest.k == "death" then
        if name then
            title = zone and ns.Plural("c_their_deaths", count):format(name, count, zone)
                or ns.Plural("c_their_deaths_nowhere", count):format(name, count)
        else
            title = zone and ns.Plural("c_deaths", count):format(count, zone)
                or ns.Plural("c_deaths_nowhere", count):format(count)
        end
        if low then
            detail = low == high and L.c_at_level:format(low) or L.c_at_levels:format(low, high)
        end
        -- shortcut: the newest death's group stands for the run; fine while a wipe keeps one group
        detail = Join(detail, Party(newest))
    elseif newest.k == "deposit" then
        local sum = 0
        for _, entry in ipairs(run) do
            sum = sum + (tonumber(entry.money) or 0)
        end
        title = ns.Plural("c_deposits", count):format(Money(sum), count)
    elseif newest.k == "zone" then
        -- Only the book bundles zones, and it names the person in the card's strip.
        title = ns.Plural("c_zones", count):format(count)
        -- The zones in the order they were found, three at most: "A, B and 6 more zones".
        local zones = {}
        for index = count, 1, -1 do
            zones[#zones + 1] = Place(run[index])
        end
        detail = #zones > 0 and ns.NameList(zones, 3, function(more)
            return ns.Plural("ui_near_places_more", more):format(more)
        end) or nil
    else
        low, high = low or 0, high or 0
        title = name and L.c_their_levels:format(name, low, high) or L.c_levels:format(low, high)
        detail = zone and L.c_in:format(zone) or nil
    end
    return title, detail
end

-- A friend as the player knows them: alias first, then the name.
ChronicleTextService.Friend = Friend
-- And as the chronicle shows them: the alias with the name in brackets.
ChronicleTextService.Label = Label
