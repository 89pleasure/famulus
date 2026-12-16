-- The campfire's tab "Nearby": friends and guild online right now, where
-- they are and how near their level is. Whoever is up for something
-- (readiness) says so on their row; the page "Readiness"
-- (UI/Window/Areas/Readiness.lua) lists only them.

local _, ns = ...
local L = ns.L
local UI = ns.UI
local O = UI.Options

local ClassWord, ShowStoryOf = O.ClassWord, O.ShowStoryOf

---------------------------------------------------------------------------
-- Nearby: friends and guild who are online right now, the ones in the
-- player's zone first, then those of a similar level, then everyone else,
-- and last who is out of reach (another realm, the other faction); beside
-- it, the zones of those within reach. Only while "Who is nearby" runs: it
-- keeps the lists fresh.
---------------------------------------------------------------------------

local NEAR_SIMILAR = 5 -- levels apart that still count as similar
local NEAR_ROWS = 40 -- rows of "Also online"; the rest are counted
local NEAR_PLACES = 8 -- zones in the rail

local NEAR_OFF_ITEM = {
    kind = "info", statusIcon = "gear", settings = "campfire", setting = "nearbyFriends",
    label = function()
        return L.ui_near_off
    end,
    desc = function()
        return L.ui_near_off_desc
    end,
}

local NEAR_GUILD_ITEM = {
    kind = "info", statusIcon = "people", loading = "nearbyFriends",
    label = function() return L.ui_state_players end,
    desc = function() return L.ui_fellow_tidy_wait_guild end,
}

local NEAR_FRIENDS_ITEM = {
    kind = "info", statusIcon = "people", loading = "nearbyFriends",
    label = function() return L.ui_state_players end,
    desc = function() return L.ui_fellow_tidy_wait_friends end,
}

local NEAR_EMPTY_ITEM = {
    kind = "info", statusIcon = "people",
    label = function()
        return L.ui_near_empty
    end,
    desc = function()
        return L.ui_near_empty_desc
    end,
}

-- One look per render: blocks, list and rail all ask for it.
local nearbyLook

function O.NearbyData()
    local feature = ns.features.nearbyFriends
    if not (feature and feature.enabled) then
        return nil
    end
    local at = GetTime()
    if nearbyLook and nearbyLook.at == at then
        return nearbyLook
    end
    local Nearby = ns.NearbyService
    Nearby.Ask()
    local people, here, level, waiting = Nearby.People(feature:Get("guild"))
    local list = {}
    for _, person in ipairs(people) do
        -- Whoever is in the group is with the player anyway.
        if not person.grouped then
            list[#list + 1] = person
        end
    end
    nearbyLook = { at = at, people = list, waiting = waiting, here = here, level = level, now = time() }
    return nearbyLook
end

-- Nearby and Readiness sort by distance and show the signed difference.
function O.LevelApart(person, data)
    if not (person and person.level and data and data.level) then
        return 1000
    end
    local diff = person.level - data.level
    return math.abs(diff), diff ~= 0 and (diff > 0 and "+" or "−") .. math.abs(diff) or nil
end

function O.NearPerson(person, data)
    local tier, progress, seconds, guid = ns.NearbyService.Bond(person, data.now)
    local alias = ns.AliasService.Get(person.name)
    local parts = {}
    if alias then
        parts[#parts + 1] = person.name
    end
    parts[#parts + 1] = ClassWord(person.class)
    -- Out of reach: the other mode, the other faction in its colour, or both.
    if person.mode then
        parts[#parts + 1] = L.ui_near_realm:format(person.mode)
    end
    if person.faction then
        parts[#parts + 1] = UI.Colored("faction" .. person.faction, _G["FACTION_" .. string.upper(person.faction)] or person.faction)
    end
    if not person.out then
        parts[#parts + 1] = L["ui_near_from_" .. person.from]
    elseif not (person.mode or person.faction) then
        parts[#parts + 1] = person.out
    end
    -- Known only while sharing runs ("Nearby" itself sends nothing), and
    -- not of someone out of reach, whom no addon message reaches.
    local sharing, famulus = ns.features.sharing, nil
    if sharing and sharing.enabled and not person.out then
        local uses, release = sharing.Famulus(person.full or person.name)
        if uses then
            famulus = { tip = release and L.ui_near_famulus_release:format(release) or L.ui_near_famulus }
        else
            -- No answer cannot tell the two apart: without sharing nothing listens.
            famulus = { tip = L.ui_near_famulus_off, off = true }
        end
    end
    local apart, diff = O.LevelApart(person, data)
    -- Up for something: the line below the name says what, and a button says
    -- the player would come along (once per readiness of theirs).
    local readiness, ready, interest = ns.features.readiness, nil, nil
    local r = readiness and not person.out and readiness.Of(person.full or person.name)
    if r then
        ready = readiness.Text(r)
        local who = person.full or person.name
        interest = {
            lit = readiness.Interested(who),
            give = function()
                O.ShowInterest(who)
            end,
        }
        famulus = nil -- the button says it already
    end
    return {
        name = person.name,
        label = alias or person.name,
        sub = ready or table.concat(parts, "  ·  "),
        ready = ready ~= nil,
        interest = interest,
        class = person.class,
        progress = progress or 0,
        tier = tier,
        seconds = seconds or -1,
        guid = guid,
        level = person.level and tostring(person.level) or "",
        diff = diff,
        place = person.zone or L.ui_near_nowhere,
        here = not person.out and data.here ~= nil and person.zone == data.here,
        out = person.out ~= nil,
        apart = apart,
        famulus = famulus,
        source = person,
    }
end

function O.ByLevel(a, b)
    if a.apart ~= b.apart then
        return a.apart < b.apart
    end
    return a.label < b.label
end

-- The closest bond first, then the nearest level, then by name.
local function NearOrder(a, b)
    if a.seconds ~= b.seconds then
        return a.seconds > b.seconds
    end
    return O.ByLevel(a, b)
end

local function NearbyModel()
    local data = O.NearbyData()
    if not data or #data.people == 0 then
        return nil
    end
    local here, similar, others, out = {}, {}, {}, {}
    for _, person in ipairs(data.people) do
        local row = O.NearPerson(person, data)
        if row.out then
            out[#out + 1] = row
        elseif row.here then
            here[#here + 1] = row
        elseif row.apart <= NEAR_SIMILAR then
            similar[#similar + 1] = row
        else
            others[#others + 1] = row
        end
    end
    table.sort(here, NearOrder)
    table.sort(similar, NearOrder)
    table.sort(others, O.ByLevel)
    table.sort(out, O.ByLevel)
    local sections = {}
    if #here > 0 then
        sections[#sections + 1] = { title = L.ui_near_section_here:format(data.here), note = tostring(#here), people = here }
    end
    if #similar > 0 then
        sections[#sections + 1] = {
            title = L.ui_near_section_similar,
            note = tostring(#similar) .. "  ·  " .. ns.Plural("ui_near_similar_note", NEAR_SIMILAR):format(NEAR_SIMILAR),
            people = similar,
        }
    end
    if #others > 0 then
        local shown, more = others, nil
        if #others > NEAR_ROWS then
            shown = {}
            for index = 1, NEAR_ROWS do
                shown[index] = others[index]
            end
            more = ns.Plural("ui_near_others", #others - NEAR_ROWS):format(#others - NEAR_ROWS)
        end
        sections[#sections + 1] = { title = L.ui_near_section_others, note = tostring(#others), people = shown, more = more }
    end
    if #out > 0 then
        sections[#sections + 1] = { title = L.ui_near_section_out, note = tostring(#out) .. "  ·  " .. L.ui_near_out_note, people = out }
    end
    return O.NearbyAnswers({ sections = sections })
end

-- The zones the people are in: the player's own first, then the fullest.
local function NearbyRail()
    local data = O.NearbyData()
    if not data or #data.people == 0 then
        return nil
    end
    -- A zone of another realm only shares the name: those out of reach
    -- stand in the list alone.
    local within = {}
    for _, person in ipairs(data.people) do
        if not person.out then
            within[#within + 1] = person
        end
    end
    if #within == 0 then
        return nil
    end
    local byZone, zones = {}, {}
    for _, person in ipairs(within) do
        local name = person.zone or L.ui_near_nowhere
        local zone = byZone[name]
        if not zone then
            zone = { name = name, count = 0, here = data.here ~= nil and person.zone == data.here }
            byZone[name] = zone
            zones[#zones + 1] = zone
        end
        zone.count = zone.count + 1
        if person.level then
            zone.low = math.min(zone.low or person.level, person.level)
            zone.high = math.max(zone.high or person.level, person.level)
        end
    end
    table.sort(zones, function(a, b)
        if a.here ~= b.here then
            return a.here
        elseif a.count ~= b.count then
            return a.count > b.count
        end
        return a.name < b.name
    end)
    local places = {}
    for index = 1, math.min(#zones, NEAR_PLACES) do
        local zone = zones[index]
        local line
        if zone.low and zone.low == zone.high then
            line = L.c_p_level:format(zone.low)
        elseif zone.low then
            line = L.ui_near_range:format(zone.low, zone.high)
        end
        places[index] = { name = zone.name, line = line, count = zone.count, here = zone.here }
    end
    return {
        {
            kind = "places",
            title = L.ui_near_places,
            note = ns.Plural("ui_near_places_note", #within):format(#within),
            places = places,
            more = #zones > NEAR_PLACES and ns.Plural("ui_near_places_more", #zones - NEAR_PLACES):format(#zones - NEAR_PLACES) or nil,
        },
    }
end

-- What a click on a row does: its story,
-- a whisper, or that the player would come along.
function O.NearbyAnswers(model)
    -- Rows or tiles: kept while the game runs.
    model.view = O.nearbyView or "rows"
    model.onView = function(view)
        O.nearbyView = view
        O.Render()
    end
    model.onChoose = function(person)
        if person.guid then
            ShowStoryOf(person.guid)
        end
    end
    model.onWhisper = function(person)
        ns.NearbyService.Whisper(person.source)
    end
    model.onInterest = function(person)
        person.interest.give()
    end
    return model
end

function O.NearbyTab()
    return {
        id = "nearby",
        category = "campfire",
        label = function()
            return L.ui_tab_nearby
        end,
        settings = {},
        -- The list is drawn by UI.NearbyList; a card only says why it is empty.
        blocks = function()
            local data = O.NearbyData()
            if not data then
                return { { items = { NEAR_OFF_ITEM } } }
            elseif #data.people == 0 then
                local item = data.waiting == "guild" and NEAR_GUILD_ITEM
                    or data.waiting == "friends" and NEAR_FRIENDS_ITEM or NEAR_EMPTY_ITEM
                return { { items = { item } } }
            end
            return {}
        end,
        nearby = NearbyModel,
        rail = NearbyRail,
        -- The search finds the people on the tab "Fellows", not here.
        search = function()
            return {}
        end,
    }
end
