-- The chronicle's tab "Groups": every group you were in, as a book, and the week beside it.
-- It reads the campfire's record (FellowService), so it belongs to the campfire's main switch.

local _, ns = ...
local L = ns.L
local UI = ns.UI
local O = UI.Options

local WEEK = 7 * 86400
local Duration, Span, SessionChapters, ShowStoryOf = O.Duration, O.Span, O.SessionChapters, O.ShowStoryOf

---------------------------------------------------------------------------
-- The tab "Groups": every group you were in, the newest first, as a book. A
-- chapter per group: its head says when, where, how long, how many bosses
-- and deaths (from the chronicle), who was there and how often the same
-- people came together again; below it the dungeons cleared, the people you
-- met and the bond tiers you reached while it lasted.
-- The rail beside it sums up the week.
---------------------------------------------------------------------------

local GROUPS_ROWS = 50 -- events in the book; older groups stay in the saved data
local RUN_SHORT = 60 -- a group shorter than this, without a boss, is not told
local RUN_NOTE = 5 * 60 -- joined this much later or left this much earlier: the plate says when
local REGULAR_PEOPLE = 5 -- of a group, the first ones are looked at for coming together again
local GROUPS_PEOPLE = 5 -- rows of the rail's list

local GROUPS_EMPTY_ITEM = {
    kind = "info", statusIcon = "people", settings = "campfire", setting = "rememberFellows",
    label = function()
        return L.ui_group_empty
    end,
    desc = function()
        return L.ui_group_empty_desc
    end,
}

-- (The tab names a person by AliasService.Short, the alias or else the
-- first name, and lists names with ns.NameList.)

-- From when to when someone was with a group; until now while it lasts.
local function Presence(run, guid, seen, open, now)
    if run == open and ns.FellowService.IsTogether(guid) then
        return seen.f, now
    end
    return seen.f, seen.l
end

-- The people of a group who are still on the list, the earliest first.
local function RunPeople(run, byGuid)
    local list = {}
    for guid, seen in pairs(run.who or {}) do
        if byGuid[guid] then
            list[#list + 1] = { guid = guid, seen = seen, person = byGuid[guid] }
        end
    end
    table.sort(list, function(a, b)
        if a.seen.f ~= b.seen.f then
            return a.seen.f < b.seen.f
        elseif a.seen.l ~= b.seen.l then
            return a.seen.l > b.seen.l
        end
        return (a.person.name .. a.guid) < (b.person.name .. b.guid)
    end)
    return list
end

-- The people of a set in the same order wherever they are named: the most
-- time together first.
local function ByTimeTogether(guids, data)
    local Fellows = ns.FellowService
    local seconds, list = {}, {}
    for index, guid in ipairs(guids) do
        list[index] = guid
        seconds[guid] = Fellows.Seconds(guid, data.byGuid[guid], data.now)
    end
    table.sort(list, function(a, b)
        if seconds[a] ~= seconds[b] then
            return seconds[a] > seconds[b]
        end
        return a < b
    end)
    return list
end

-- Every set of two or more of the people (of the first few), each with a
-- key that is the same whatever the order: { guids = {...}, key = "..." }.
local function Sets(people)
    local sets = {}
    local count = math.min(#people, REGULAR_PEOPLE)
    for mask = 1, 2 ^ count - 1 do
        local guids = {}
        for index = 1, count do
            if math.floor(mask / 2 ^ (index - 1)) % 2 == 1 then
                guids[#guids + 1] = people[index].guid
            end
        end
        if #guids >= 2 then
            local sorted = {}
            for index, guid in ipairs(guids) do
                sorted[index] = guid
            end
            table.sort(sorted)
            sets[#sets + 1] = { guids = guids, key = table.concat(sorted, "|") }
        end
    end
    return sets
end

-- Which set comes first: more often, then more people, then more time, then by key.
local function BetterSet(a, b)
    if not b then
        return true
    elseif a.count ~= b.count then
        return a.count > b.count
    elseif #a.guids ~= #b.guids then
        return #a.guids > #b.guids
    elseif (a.seconds or 0) ~= (b.seconds or 0) then
        return (a.seconds or 0) > (b.seconds or 0)
    end
    return a.key < b.key
end

-- What the book and the rail are made from: the groups, the people on the
-- list, and per group its people and the set of them that came together
-- most often so far. nil without any group. Made once per drawing (`window.drawn`):
-- the tab's cards, its book and its rail all ask.
local function GroupsData()
    local drawn = O.window.drawn
    if drawn.groupsData ~= nil then
        return drawn.groupsData or nil
    end
    drawn.groupsData = false
    local Fellows = ns.FellowService
    local runs, open = Fellows.Groups()
    if #runs == 0 then
        return nil
    end
    local now = time()
    local byGuid = {}
    for _, each in ipairs(Fellows.List()) do
        byGuid[each.guid] = each.person
    end
    local counts, told, metIn = {}, {}, {}
    for _, run in ipairs(runs) do
        local people = RunPeople(run, byGuid)
        local again
        if not run.raid then
            for _, set in ipairs(Sets(people)) do
                counts[set.key] = (counts[set.key] or 0) + 1
                set.count = counts[set.key]
                if set.count >= 2 and BetterSet(set, again) then
                    again = set
                end
            end
        end
        local finish = run == open and now or run.l
        -- A party with nobody left on the list (forgotten, tidied away) has nothing to tell.
        local known = run.raid or #people > 0
        if known and (finish - run.f >= RUN_SHORT or (tonumber(run.b) or 0) > 0) then
            told[#told + 1] = { run = run, finish = finish, people = people, again = again }
            -- Who was met in this group: their first time together is in it.
            for _, member in ipairs(people) do
                local first = tonumber(member.person.first)
                if first and first >= run.f - 60 and first <= finish + 60 then
                    metIn[member.guid] = run
                end
            end
        end
    end
    drawn.groupsData = { runs = runs, open = open, now = now, byGuid = byGuid, told = told, metIn = metIn }
    return drawn.groupsData
end

-- When each person reached a new bond tier, as far as the groups tell: the
-- walk starts from the time before the first of them.
local function TierMoments(data)
    local Fellows = ns.FellowService
    local spans, order = {}, {}
    for _, run in ipairs(data.runs) do
        for guid, seen in pairs(run.who or {}) do
            if data.byGuid[guid] then
                local from, to = Presence(run, guid, seen, data.open, data.now)
                if not spans[guid] then
                    spans[guid] = {}
                    order[#order + 1] = guid
                end
                table.insert(spans[guid], { f = from, l = to })
            end
        end
    end
    table.sort(order)
    local moments = {}
    for _, guid in ipairs(order) do
        local list = spans[guid]
        local logged = 0
        for _, span in ipairs(list) do
            logged = logged + math.max(0, span.l - span.f)
        end
        local running = math.max(0, Fellows.Seconds(guid, data.byGuid[guid], data.now) - logged)
        local tier = Fellows.Tier(running)
        for _, span in ipairs(list) do
            local length = math.max(0, span.l - span.f)
            local nextAt = Fellows.TIERS[tier + 1]
            while nextAt and running + length >= nextAt do
                moments[#moments + 1] = { guid = guid, tier = tier + 1, t = span.f + (nextAt - running) }
                tier = tier + 1
                nextAt = Fellows.TIERS[tier + 1]
            end
            running = running + length
        end
    end
    return moments
end

-- A person's crest as the book shows it: where they stand on the way to the next tier.
local function CrestOf(guid, person, now)
    local Fellows = ns.FellowService
    local _, progress = Fellows.Tier(Fellows.Seconds(guid, person, now))
    return { name = person.name, class = person.class, progress = progress }
end

-- What happened while a group lasted, from the chronicle (it keeps every boss
-- and death of the player's): the bosses' entries and the number of deaths.
local function Happenings(run, finish)
    local entries = ns.ChronicleService.Entries()
    -- The entries are oldest first: find the first one from the group's start.
    local low, high = 1, #entries + 1
    while low < high do
        local middle = math.floor((low + high) / 2)
        if entries[middle].t < run.f then
            low = middle + 1
        else
            high = middle
        end
    end
    local bosses, deaths = {}, 0
    for index = low, #entries do
        local entry = entries[index]
        if entry.t > finish then
            break
        end
        if entry.who == nil and (not entry.demo or run.demo) then
            if entry.k == "boss" then
                bosses[#bosses + 1] = entry
            elseif entry.k == "death" then
                deaths = deaths + 1
            end
        end
    end
    return bosses, deaths
end

local BULLET = "  •  " -- between the names of bosses

-- A clear, the most a group can achieve: a card of its own in the middle of
-- the line, a milestone with the instance's icon; below the title its time,
-- then the bosses of its run.
local function ClearEvent(entry, names)
    local event = UI.ChronicleEvent(entry)
    -- Never "for the first time": the player's first clear is not this group's.
    event.title = L.c_cleared:format(entry.instance)
    event.detail = #names > 0 and event.when .. "\n" .. table.concat(names, BULLET) or event.when
    event.when = nil
    event.big, event.center = true, true
    event.chip, event.onClick = nil, nil
    event.t, event.from, event.rank = entry.t, entry.t, 0
    return event
end

-- The group's bosses, oldest first: a clear takes those that fell at its
-- place since the last clear there, its run. What fell elsewhere, or in a
-- run that cleared nothing, is named below the heading, a place a line
-- ("Tanaris: Gahz'rilla"). Returns the clears' cards and those lines.
local function SortBosses(bosses)
    local clears, pending, order = {}, {}, {}
    for _, entry in ipairs(bosses) do
        local where = entry.instance or entry.zone
        where = ns.ChatService.IsPlainText(where) and where or ""
        if not pending[where] then
            pending[where] = {}
            order[#order + 1] = where
        end
        if ns.ChatService.IsPlainText(entry.name) then
            table.insert(pending[where], entry.name)
        end
        if ns.ChatService.IsPlainText(entry.instance) then
            clears[#clears + 1] = ClearEvent(entry, pending[where])
            pending[where] = {}
        end
    end
    local lines = {}
    for _, where in ipairs(order) do
        if #pending[where] > 0 then
            local names = table.concat(pending[where], BULLET)
            lines[#lines + 1] = where ~= "" and L.ui_group_bosses_in:format(where, names) or names
        end
    end
    return clears, #lines > 0 and table.concat(lines, "\n") or nil
end

-- A group as a chapter: its head says when, where, how long and what came of
-- it, and who was there; its events are the clears, the people met and the
-- bond tiers reached while it lasted.
local function RunChapter(each, data)
    local run, finish = each.run, each.finish
    -- Each zone once, in the order it was first reached.
    local zones, seen = {}, {}
    for _, zone in ipairs(run.z or {}) do
        if not seen[zone] then
            seen[zone] = true
            zones[#zones + 1] = zone
        end
    end
    local where = #zones > 0 and ns.NameList(zones) or nil
    local chapter = { events = {}, content = UI.GroupHead }
    UI.BookSessions.SetHeading(chapter, run.f, finish, data.now)
    if run.raid then
        chapter.title = where and L.ui_group_raid:format(where) or L.ui_group_raid_nowhere
    else
        chapter.title = where or L.ui_fellow_together
    end
    local parts = { Duration(finish - run.f) or L.ui_fellow_minutes:format(0) }
    if run.raid and run.n then
        parts[#parts + 1] = ns.Plural("ui_group_people", run.n):format(run.n)
    end
    local bosses, deaths = Happenings(run, finish)
    local count = math.max(tonumber(run.b) or 0, #bosses)
    if count > 0 then
        parts[#parts + 1] = ns.Plural("ui_fellow_bosses", count):format(count)
    end
    if deaths > 0 then
        parts[#parts + 1] = ns.Plural("ui_group_deaths", deaths):format(deaths)
    end
    chapter.sub = table.concat(parts, "  ·  ")
    local clears
    clears, chapter.note = SortBosses(bosses)
    for _, event in ipairs(clears) do
        chapter.events[#chapter.events + 1] = event
    end
    -- A raid keeps only the number of people; a party says who, and who
    -- came later or left earlier.
    if not run.raid then
        chapter.people = {}
        for _, member in ipairs(each.people) do
            local from, to = Presence(run, member.guid, member.seen, data.open, data.now)
            local note
            if to < finish - RUN_NOTE then
                note = L.ui_group_until:format(ns.FormatTime(to))
            elseif from > run.f + RUN_NOTE then
                note = L.ui_group_from:format(ns.FormatTime(from))
            end
            chapter.people[#chapter.people + 1] = { name = ns.AliasService.Short(member.person.name), class = member.person.class, note = note }
        end
    end
    if each.again then
        local names = {}
        for index, guid in ipairs(ByTimeTogether(each.again.guids, data)) do
            names[index] = ns.AliasService.Short(data.byGuid[guid].name)
        end
        chapter.again = ns.Plural("ui_group_again", each.again.count):format(ns.NameList(names), each.again.count)
    end
    return chapter
end

local function MeetEvent(guid, person, data)
    local first = tonumber(person.first)
    local zone = type(person.firstZone) == "string" and person.firstZone or nil
    local level = tonumber(person.firstLevel)
    local detail = zone and level and L.ui_group_met_where_level:format(zone, level)
        or zone and L.c_in:format(zone) or level and L.ui_fellow_met_detail:format(level) or nil
    return {
        kind = "bond",
        title = L.ui_group_met:format(ns.AliasService.Short(person.name)),
        detail = detail,
        when = ns.FormatTime(first),
        crest = CrestOf(guid, person, data.now),
        onClick = function()
            ShowStoryOf(guid)
        end,
        t = first,
        from = first,
        rank = 3,
    }
end

local function TierEvent(moment, data)
    local person = data.byGuid[moment.guid]
    return {
        kind = "bond",
        big = moment.tier >= 3, -- like the badge: from Trusted on in the accent
        title = L.ui_group_tier:format(ns.AliasService.Short(person.name), ns.Lower(L["ui_bond_" .. moment.tier])),
        detail = L.ui_group_tier_detail:format(math.floor(ns.FellowService.TIERS[moment.tier] / 3600)),
        when = ns.FormatTime(moment.t),
        crest = CrestOf(moment.guid, person, data.now),
        onClick = function()
            ShowStoryOf(moment.guid)
        end,
        t = moment.t,
        from = moment.t,
        rank = 2,
    }
end

-- One chapter per group, the newest first; what happened while it lasted
-- hangs below its head. Returns nil if there is nothing to tell.
local function GroupsBook()
    -- Once per drawing: the cards ask whether there is a book, then it is laid out.
    local built = O.window.drawn.groupsBook
    if built then
        return built[1], built[2]
    end
    built = {}
    O.window.drawn.groupsBook = built
    local data = GroupsData()
    if not data or #data.told == 0 then
        return nil
    end
    local chapters, byRun = {}, {}
    for index = #data.told, 1, -1 do
        local each = data.told[index]
        local chapter = RunChapter(each, data)
        chapter.from, chapter.finish = each.run.f, each.finish
        chapters[#chapters + 1] = chapter
        byRun[each.run] = chapter
    end
    -- The people met in a group, and the tiers reached while one lasted.
    for guid, person in pairs(data.byGuid) do
        local run = data.metIn[guid]
        if run and byRun[run] then
            table.insert(byRun[run].events, MeetEvent(guid, person, data))
        end
    end
    for _, moment in ipairs(TierMoments(data)) do
        for _, chapter in ipairs(chapters) do
            if moment.t >= chapter.from and moment.t <= chapter.finish then
                table.insert(chapter.events, TierEvent(moment, data))
                break
            end
        end
    end
    -- At most GROUPS_ROWS heads and cards: cards are never freed.
    local shown, rows = {}, 0
    for _, chapter in ipairs(chapters) do
        rows = rows + 1 + #chapter.events
        if rows > GROUPS_ROWS and #shown > 0 then
            break
        end
        table.sort(chapter.events, function(a, b)
            if a.t ~= b.t then
                return a.t > b.t
            elseif a.rank ~= b.rank then
                return a.rank < b.rank
            end
            return a.title < b.title
        end)
        for _, event in ipairs(chapter.events) do
            event.content = event.content or UI.FellowCard
        end
        chapter.from, chapter.finish = nil, nil
        shown[#shown + 1] = chapter
    end
    built[1], built[2] = shown, #shown < #chapters and L.ui_group_more or nil
    return built[1], built[2]
end

-- The week beside the book: the time in groups and what came of it, the
-- group that came together most often, and with whom you spent the most time.
local function GroupsRail()
    local data = GroupsData()
    if not data then
        return nil
    end
    local Fellows = ns.FellowService
    local since = data.now - WEEK
    local total, count, perPerson, sets, best = 0, 0, {}, {}, nil
    for _, each in ipairs(data.told) do
        local run, finish = each.run, each.finish
        if finish >= since then
            local length = finish - math.max(run.f, since)
            total, count = total + length, count + 1
            for _, member in ipairs(each.people) do
                local from, to = Presence(run, member.guid, member.seen, data.open, data.now)
                perPerson[member.guid] = (perPerson[member.guid] or 0) + math.max(0, to - math.max(from, since))
            end
            if not run.raid then
                for _, set in ipairs(Sets(each.people)) do
                    local entry = sets[set.key]
                    if not entry then
                        entry = { guids = set.guids, key = set.key, count = 0, seconds = 0 }
                        sets[set.key] = entry
                    end
                    entry.count, entry.seconds = entry.count + 1, entry.seconds + length
                end
            end
        end
    end
    for _, entry in pairs(sets) do
        if entry.count >= 2 and BetterSet(entry, best) then
            best = entry
        end
    end
    local people = {}
    for guid in pairs(perPerson) do
        people[#people + 1] = guid
    end
    table.sort(people, function(a, b)
        if perPerson[a] ~= perPerson[b] then
            return perPerson[a] > perPerson[b]
        end
        return a < b
    end)
    local met, tiers = 0, 0
    for guid in pairs(data.metIn) do
        local first = tonumber(data.byGuid[guid].first)
        if first and first >= since then
            met = met + 1
        end
    end
    for _, moment in ipairs(TierMoments(data)) do
        if moment.t >= since then
            tiers = tiers + 1
        end
    end
    local cards = {
        {
            kind = "stats",
            title = L.c_week,
            stats = {
                { value = Duration(total) or L.ui_fellow_minutes:format(0), label = L.ui_group_week_time, wide = true },
                { value = tostring(count), label = L.ui_group_week_groups },
                { value = tostring(#people), label = L.ui_group_week_people },
                { value = tostring(met), label = L.ui_group_week_met },
                { value = tostring(tiers), label = L.ui_group_week_tiers },
            },
        },
    }
    if best then
        local crests, names = {}, {}
        for index, guid in ipairs(ByTimeTogether(best.guids, data)) do
            local person = data.byGuid[guid]
            crests[index] = CrestOf(guid, person, data.now)
            names[index] = ns.AliasService.Short(person.name)
        end
        cards[#cards + 1] = {
            kind = "group",
            title = L.ui_group_regular,
            note = L.ui_group_regular_count:format(best.count),
            people = crests,
            names = ns.NameList(names),
            line = L.ui_fellow_day_time:format(Duration(best.seconds) or L.ui_fellow_minutes:format(0)),
            text = L.ui_group_regular_desc,
        }
    end
    if #people > 0 then
        local rows = {}
        for index = 1, math.min(GROUPS_PEOPLE, #people) do
            local guid = people[index]
            local person = data.byGuid[guid]
            local tier = Fellows.Tier(Fellows.Seconds(guid, person, data.now))
            rows[index] = {
                key = guid,
                initial = UI.Initial(person.name),
                class = person.class,
                name = ns.AliasService.Get(person.name) or person.name,
                line = L["ui_bond_" .. tier],
                level = Duration(perPerson[guid]) or L.ui_fellow_minutes:format(0),
            }
        end
        cards[#cards + 1] = {
            kind = "people",
            title = L.ui_group_most,
            note = L.ui_group_most_note,
            people = rows,
            onSelect = ShowStoryOf,
        }
    end
    return cards
end

local function GroupsTab()
    return {
        id = "groups",
        category = "campfire",
        label = function()
            return L.ui_tab_groups
        end,
        settings = {},
        -- The groups are told as a book; a card only says that it is empty.
        blocks = function()
            if GroupsBook() then
                return {}
            end
            return { { items = { GROUPS_EMPTY_ITEM } } }
        end,
        book = GroupsBook,
        rail = GroupsRail,
        -- The search finds the people on the overview, not here again.
        search = function()
            return {}
        end,
    }
end

O.GroupsTab = GroupsTab
