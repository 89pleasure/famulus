-- The fellowship's tab "Campfire" (its id stays "nearby"): friends and guild
-- online right now, and what they and the player are up for (readiness).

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
    kind = "info",
    label = function()
        return L.ui_near_off
    end,
    desc = function()
        return L.ui_near_off_desc
    end,
}

local NEAR_EMPTY_ITEM = {
    kind = "info",
    label = function()
        return L.ui_near_empty
    end,
    desc = function()
        return L.ui_near_empty_desc
    end,
}

-- One look per render: blocks, list and rail all ask for it.
local nearbyLook

local function NearbyData()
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
    local people, here, level = Nearby.People(feature:Get("guild"))
    local list = {}
    for _, person in ipairs(people) do
        -- Whoever is in the group is with the player anyway.
        if not person.grouped then
            list[#list + 1] = person
        end
    end
    nearbyLook = { at = at, people = list, here = here, level = level, now = time() }
    return nearbyLook
end

local function LevelApart(person, data)
    if not (person.level and data.level) then
        return 1000
    end
    return math.abs(person.level - data.level)
end

local function NearPerson(person, data)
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
    local diff
    if person.level and data.level and person.level ~= data.level then
        diff = (person.level > data.level and "+" or "−") .. math.abs(person.level - data.level)
    end
    -- Up for something: the line below the name says what, and a button says
    -- the player would come along (once per readiness of theirs).
    local readiness, ready, interest = ns.features.readiness, nil, nil
    local r = readiness and not person.out and readiness.Of(person.full or person.name)
    if r then
        ready = readiness.Text(r) .. "  ·  " .. readiness.When(r)
        local who = person.full or person.name
        interest = {
            lit = readiness.Interested(who),
            give = function()
                readiness.Interest(who)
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
        apart = LevelApart(person, data),
        famulus = famulus,
        source = person,
    }
end

-- The closest bond first, then the nearest level, then by name.
local function NearOrder(a, b)
    if a.seconds ~= b.seconds then
        return a.seconds > b.seconds
    elseif a.apart ~= b.apart then
        return a.apart < b.apart
    end
    return a.label < b.label
end

local function NearbyModel()
    local data = NearbyData()
    if not data or #data.people == 0 then
        return nil
    end
    local ready, here, similar, others, out = {}, {}, {}, {}, {}
    for _, person in ipairs(data.people) do
        local row = NearPerson(person, data)
        if row.out then
            out[#out + 1] = row
        elseif row.ready then
            ready[#ready + 1] = row
        elseif row.here then
            here[#here + 1] = row
        elseif row.apart <= NEAR_SIMILAR then
            similar[#similar + 1] = row
        else
            others[#others + 1] = row
        end
    end
    table.sort(ready, NearOrder)
    table.sort(here, NearOrder)
    table.sort(similar, NearOrder)
    local function ByLevel(a, b)
        if a.apart ~= b.apart then
            return a.apart < b.apart
        end
        return a.label < b.label
    end
    table.sort(others, ByLevel)
    table.sort(out, ByLevel)
    local sections = {}
    if #ready > 0 then
        sections[#sections + 1] = { title = L.ui_near_section_ready, note = tostring(#ready) .. "  ·  " .. L.ui_near_ready_note, people = ready }
    end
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
    return {
        sections = sections,
        onChoose = function(person)
            if person.guid then
                ShowStoryOf(person.guid)
            end
        end,
        onWhisper = function(person)
            ns.NearbyService.Whisper(person.source)
        end,
        onInterest = function(person)
            person.interest.give()
        end,
    }
end

-- The zones the people are in: the player's own first, then the fullest.
local function NearbyRail()
    local data = NearbyData()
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

---------------------------------------------------------------------------
-- Readiness: the player's own at the top of the campfire, set with chips
-- (O.readinessDraft while it is being set), and who would come along.
---------------------------------------------------------------------------

local function Readiness()
    local readiness = ns.features.readiness
    return readiness and readiness.enabled and readiness or nil
end

local function ReadinessLabels()
    return {
        what = L.ui_ready_what,
        which = L.ui_ready_which,
        when = L.ui_ready_when,
        edit = L.ui_ready_edit,
        stop = L.ui_ready_stop,
        show = L.ui_ready_show,
        save = L.ui_ready_show,
        cancel = L.ui_ready_cancel,
    }
end

-- "Borin and Kael would come along."
local function FansLine(fans)
    if #fans == 0 then
        return nil
    end
    local names = {}
    for index, fan in ipairs(fans) do
        names[index] = ns.AliasService.Short(fan.name)
    end
    return L.ui_ready_fans_line:format(ns.NameList(names, 3, function(more)
        return ns.Plural("ui_near_others", more):format(more)
    end))
end

local function Has(list, value)
    for _, each in ipairs(list) do
        if each == value then
            return true
        end
    end
    return false
end

local function ReadinessModel()
    local readiness = Readiness()
    local labels = ReadinessLabels()
    if not readiness then
        return { mode = "note", title = L.ui_ready_empty, text = L.ui_ready_off, labels = labels }
    end
    local sharing = ns.features.sharing
    if not (sharing and sharing.enabled) then
        return { mode = "note", title = L.ui_ready_empty, text = L.ui_ready_needs_sharing, labels = labels }
    end
    local own, draft = readiness.Own(), O.readinessDraft
    local function Edit()
        local from = readiness.Own()
        O.readinessDraft = {
            kinds = from and { unpack(from.kinds) } or {},
            dungeon = from and from.dungeon,
            when = from and from.when or "evening",
        }
        O.Render()
    end
    if not draft then
        if own then
            local rest = math.max(1, math.floor((own.untilT - time()) / 60))
            return {
                mode = "view",
                title = L.ui_ready_title,
                text = readiness.Text(own) .. "  ·  " .. readiness.When(own) .. "  ·  " .. L.ui_ready_until:format(ns.FormatTime(own.untilT)),
                line = FansLine(readiness.Fans()),
                rest = rest,
                labels = labels,
                onEdit = Edit,
                onStop = function()
                    readiness.End()
                end,
            }
        end
        return { mode = "empty", title = L.ui_ready_empty, text = L.ui_ready_empty_desc, labels = labels, onEdit = Edit }
    end

    local kinds = {}
    for index, kind in ipairs(readiness.KINDS) do
        kinds[index] = { id = kind, label = L["ui_ready_kind_" .. kind], icon = readiness.ICONS[kind], on = Has(draft.kinds, kind) }
    end
    local dungeons
    if Has(draft.kinds, "dungeon") then
        dungeons = { { id = 0, label = L.ui_ready_any, icon = "shield", on = not draft.dungeon } }
        local level = UnitLevel and UnitLevel("player")
        local list = readiness.Suggested(level)
        if draft.dungeon and not Has(list, draft.dungeon) then
            list[#list + 1] = draft.dungeon
        end
        for _, map in ipairs(list) do
            dungeons[#dungeons + 1] = { id = map, label = readiness.DungeonName(map) or tostring(map), icon = "shield", on = draft.dungeon == map }
        end
    end
    local times = {}
    for index, when in ipairs(readiness.WHEN) do
        times[index] = { id = when, label = L["ui_ready_when_" .. when], icon = "clock", on = draft.when == when }
    end
    local summary = #draft.kinds > 0 and (readiness.Text(draft) .. "  ·  " .. L["ui_ready_when_" .. draft.when])
        or L.ui_ready_pick
    return {
        mode = "edit",
        kinds = kinds,
        dungeons = dungeons,
        times = times,
        summary = summary,
        canSave = #draft.kinds > 0,
        labels = labels,
        onKind = function(kind)
            local list = {}
            for _, each in ipairs(draft.kinds) do
                if each ~= kind then
                    list[#list + 1] = each
                end
            end
            if not Has(draft.kinds, kind) then
                list[#list + 1] = kind
                -- The oldest choice gives way to a fourth.
                while #list > readiness.MAX do
                    table.remove(list, 1)
                end
            end
            draft.kinds = list
            O.Render()
        end,
        onDungeon = function(map)
            draft.dungeon = map ~= 0 and map or nil
            O.Render()
        end,
        onWhen = function(when)
            draft.when = when
            O.Render()
        end,
        onSave = function()
            O.readinessDraft = nil
            readiness.Set(draft.kinds, draft.dungeon, draft.when)
            O.Render()
        end,
        onCancel = function()
            O.readinessDraft = nil
            O.Render()
        end,
    }
end

-- The rail's card of who would come along: a click invites them.
local function FansCard()
    local readiness = Readiness()
    if not readiness then
        return nil
    end
    if not readiness.Own() then
        return { kind = "note", title = L.ui_ready_fans_title, text = L.ui_ready_fans_none }
    end
    -- Their class as the lists name it, while they are online.
    local classes, data = {}, NearbyData()
    for _, person in ipairs(data and data.people or {}) do
        classes[ns.SocialService.Key(person.full or person.name)] = person.class
    end
    local people = {}
    for index, fan in ipairs(readiness.Fans()) do
        local label = ns.AliasService.Get(fan.name) or fan.name
        people[index] = {
            key = fan.name,
            initial = UI.Initial(label),
            class = classes[ns.SocialService.Key(fan.name)],
            name = label,
            line = L.ui_ready_fan_since:format(ns.FormatTime(fan.at)),
        }
    end
    if #people == 0 then
        return { kind = "note", title = L.ui_ready_fans_title, text = L.ui_ready_fans_wait }
    end
    return {
        kind = "people",
        title = L.ui_ready_fans_title,
        note = tostring(#people),
        hint = L.ui_ready_fans_hint,
        people = people,
        onSelect = function(name)
            if ns.GroupService.CanInvite() then
                ns.GroupService.Invite(name)
            else
                ns.ChatService.Whisper(name)
            end
        end,
    }
end

-- The strip on the fellowship's overview: who is at the campfire and what
-- they are up for. Only while "Nearby" reads the lists.
local STRIP_PEOPLE = 3

function O.CampfireStrip()
    local data = NearbyData()
    if not data then
        return nil
    end
    local readiness, people, ready = Readiness(), {}, 0
    local online = 0
    for _, person in ipairs(data.people) do
        if not person.out then
            online = online + 1
            local r = readiness and readiness.Of(person.full or person.name)
            if r then
                ready = ready + 1
                if #people < STRIP_PEOPLE then
                    people[#people + 1] = {
                        name = person.name,
                        class = person.class,
                        label = ns.AliasService.Short(person.name),
                        what = readiness.Text(r),
                        when = readiness.When(r),
                    }
                end
            end
        end
    end
    local own = readiness and readiness.Own()
    local fans = own and readiness.Fans() or {}
    return {
        title = L.ui_tab_nearby,
        note = ns.Plural("ui_near_places_note", online):format(online),
        people = people,
        empty = readiness and L.ui_ready_strip_none or L.ui_ready_strip_off,
        ownTitle = L.ui_ready_strip_own,
        own = own and (readiness.Text(own) .. "  ·  " .. readiness.When(own)) or nil,
        ownLine = #fans > 0 and FansLine(fans) or nil,
        ready = ready,
    }
end

local function FellowNearbyTab()
    return {
        id = "nearby",
        category = "fellows",
        label = function()
            return L.ui_tab_nearby
        end,
        settings = {},
        -- The list is drawn by UI.NearbyList; a card only says why it is empty.
        blocks = function()
            local data = NearbyData()
            if not data then
                return { { items = { NEAR_OFF_ITEM } } }
            elseif #data.people == 0 then
                return { { items = { NEAR_EMPTY_ITEM } } }
            end
            return {}
        end,
        nearby = NearbyModel,
        readiness = ReadinessModel,
        -- Who would come along first, then where the people are.
        rail = function()
            local cards, fans = NearbyRail() or {}, FansCard()
            if fans then
                table.insert(cards, 1, fans)
            end
            return #cards > 0 and cards or nil
        end,
        -- The search finds the people on the overview, not here.
        search = function()
            return {}
        end,
    }
end

O.FellowNearbyTab = FellowNearbyTab
