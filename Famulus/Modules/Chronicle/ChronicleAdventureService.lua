-- Reconstruct one character's outings on demand. No saved summaries,
-- timers or dependencies on the feed, the current party or the UI locale.
local _, ns = ...
local Adventures = {}
ns.ChronicleAdventureService = Adventures
local Library = ns.ChronicleLibraryService
local BREAK = 30 * 60
local entry = { instance = true, visit = true }
local sampled = { zone = true, level = true, boss = true, death = true }

local function Instance(f)
    -- On exit, place already names the destination. False means that
    -- we have instance evidence but no usable map for linking it.
    if f.k == "exit" then return f.map or false end
    local key = f.place and f.place:match("^i(%d+)$")
    if entry[f.k] or f.k == "instanceSeen" or f.instanceType then
        return f.map or tonumber(key) or false
    end
    return tonumber(key)
end

-- A GUID is stable through renames. Only compare adjacent observations.
-- A former companion cannot bridge two unrelated parties.
local function Members(lib, f)
    local online = {}
    if f.scope == "party" or f.scope == "raid" then
        for _, member in ipairs(f.roster or {}) do
            local person = lib.people[member.ref]
            if member.online and person and person.guid then online[person.guid] = member end
        end
    end
    return online
end

local function Overlap(previous, online)
    for guid in pairs(online) do
        if previous[guid] then return true end
    end
end

local function ObserveParty(outing, activity, event, online, previous)
    local f = event.fact
    outing.samples = outing.samples + 1
    if f.partial or f.scope == "unknown" then outing.partial = true end
    for guid, member in pairs(online) do
        local seen = outing.members[guid]
        if not seen then
            seen = { first = event.id, samples = 0 }
            outing.members[guid] = seen
        end
        seen.samples, seen.last = seen.samples + 1, event.id
        if not previous[guid] then seen.since = event.id end
        if activity.kind ~= "instance" and f.place and f.place:match("^m%d+$")
            and member.place == f.place then
            -- A companion can leave and return while others stay grouped.
            -- Keep each stretch of matching places separate.
            local routes = activity.routes[guid] or {}
            activity.routes[guid] = routes
            local route = routes[#routes]
            if not route or route.since ~= seen.since then
                route = { since = seen.since }
                routes[#routes + 1] = route
            end
            if route[#route] ~= f.place then route[#route + 1] = f.place end
            if #route > 1 then activity.kind = "journey"
            elseif activity.kind == "contact" then activity.kind = "presence" end
        end
    end
end

-- An explicit return is always a separate visit. The map alone never
-- proves a reset, and seeing it again on reload is not a new arrival.
local function Activity(outing, event, map, continuing)
    local f = event.fact
    local last = outing.activities[#outing.activities]
    if map ~= nil then
        if continuing then
            if entry[f.k] then last.entry = event.id end
            return last
        end
        last = { kind = "instance", map = map or nil, instanceType = f.instanceType,
            entry = entry[f.k] and event.id or nil, victories = {}, finals = {} }
    elseif last and last.kind ~= "instance" then
        return last
    else
        last = { kind = "contact", routes = {} }
    end
    last.id, last.events = event.id, {}
    outing.activities[#outing.activities + 1] = last
    return last
end

local function Append(state, event, map, online, continuing)
    local f, outing = event.fact, state.outing
    if not outing then
        outing = { id = event.id, day = event.day, first = f.t, activities = {}, members = {}, samples = 0 }
        state.outing = outing
        if state.selected then
            local list = state.result.adventures
            list[#list + 1] = outing
        end
    end
    local activity = Activity(outing, event, map, continuing)
    activity.events[#activity.events + 1] = event
    outing.last = f.t
    if f.roster then
        ObserveParty(outing, activity, event, online, state.online)
        state.online = online
    elseif sampled[f.k] or entry[f.k] or f.k == "instanceSeen" then
        outing.partial = true
        state.online = {}
    end
    if activity.kind == "instance" then
        activity.instanceType = activity.instanceType or f.instanceType
        if f.k == "exit" then
            activity.exit = event.id
            if not next(state.online) then state.outing = nil end
        elseif f.k == "boss" then
            activity.victories[#activity.victories + 1] = event.id
            if ns.ChronicleService.finalBosses[f.id] then
                activity.finals[#activity.finals + 1] = event.id
            end
        end
    end
    return outing, activity, online
end

local function Stop(state)
    state.outing, state.online = nil, {}
end

local function Personal(state, event)
    if state.selected then
        local list = state.result.standalone
        list[#list + 1] = event
    end
end

-- Structural observations have no separate daily entry. Keep them
-- distinct from activity details carried over from a previous day.
local function Signal(state, event)
    if state.selected then
        local list = state.result.context
        list[#list + 1] = event
    end
end

local function Interpret(state, event)
    local f = event.fact
    if f.historical or not f.source then return Personal(state, event) end
    if state.selected then
        local sessions = state.result.sessions
        if not state.session then
            state.session = { first = event.id, away = state.away, events = {} }
            sessions[#sessions + 1] = state.session
        end
        local events = state.session.events
        events[#events + 1] = event
    end
    state.away = nil
    if f.k == "login" or f.k == "logout" or f.k == "reload" then return Signal(state, event) end
    if f.k == "joined" or f.k == "guild" then return Personal(state, event) end

    local map, online = Instance(f), Members(state.lib, f)
    local outing = state.outing
    local last = outing and outing.activities[#outing.activities]
    local inside = last and last.kind == "instance" and not last.exit
    -- A group scan may report the new map before the area handler.
    local loading = inside and not last.entry and last.events[1].fact.k == "group"
        and last.events[#last.events].fact.k == "group" and last.events[1].fact.t == f.t
    local continuing = inside and map and last.map == map and (not entry[f.k] or loading)
    if f.k == "exit" and not continuing then
        -- An unmatched exit can follow a missing entry or an area update.
        return Personal(state, event)
    end
    if map == nil and not next(online) then
        if f.k == "group" or sampled[f.k] or inside and f.place then Stop(state) end
        if f.k == "group" then return Signal(state, event) end
        return Personal(state, event)
    end
    if f.k == "group" and f.source == "resumed" then
        Stop(state)
        continuing = false
    elseif not continuing and not Overlap(state.online, online) then
        Stop(state)
    end
    return Append(state, event, map, online, continuing)
end

local function Emit(state, event)
    state.selected = not state.visit and event.day >= state.from and event.day <= state.to
    local outing, activity, online = Interpret(state, event)
    if state.selected and outing and outing.day < state.from then
        state.result.carried[event.id] = outing.day
    end
    if state.visit then state.visit(event, outing, activity, online) end
end

-- Group scans during loading can precede PLAYER_ENTERING_WORLD. Hold
-- those samples until we know if this was a login or a UI reload.
local function Flush(state, nextEvent)
    local queued = state.loading
    if nextEvent and nextEvent.fact.k == "login" then
        local away = (queued[1] or nextEvent).fact.t - state.logout
        if away >= BREAK then
            state.session, state.away = nil, away
            Stop(state)
        end
    elseif not nextEvent or nextEvent.fact.k ~= "reload" then
        -- An unmatched exit cannot establish how long the player was away.
        Stop(state)
    end
    state.logout, state.loading = nil, nil
    for _, event in ipairs(queued) do
        Emit(state, event)
    end
end

local function ReadEvent(state, event)
    local f = event.fact
    if state.logout and f.source and not f.historical then
        if f.k == "group" then
            state.loading[#state.loading + 1] = event
            return
        end
        Flush(state, event)
    elseif f.k == "login" and f.source and not f.historical then
        Stop(state)
    end
    Emit(state, event)
    if f.k == "logout" and f.source and not f.historical then
        state.logout, state.loading = f.t, {}
    end
end

-- Read backwards only to a point where earlier evidence cannot affect
-- ownership in the requested window. Never cut at an arbitrary day count.
local function StartPage(lib, book, days, first)
    local login, earliest = nil, first
    for i = first - 1, 1, -1 do
        local ids = book.days[days[i]]
        for j = #ids, 1, -1 do
            local id = ids[j]
            local f = ns.ChronicleFactCodecService.HasSource(lib.facts[id]) and Library.ReadFact(lib, id)
            if f and not f.historical then
                earliest = i
                if f.k == "logout" and login and login - f.t >= BREAK then return i end
                -- A fresh entry without an attached party starts a new
                -- outing, except when a group scan led it that second.
                if entry[f.k] and not f.roster and (j == 1 or Library.Time(lib, ids[j - 1]) ~= f.t) then
                    return i
                end
                if Instance(f) == nil and (sampled[f.k] and not f.roster
                    or f.k == "group" and f.scope == "solo") then return i end
                if f.k == "login" or f.k == "group" and login then login = f.t
                else login = nil end
            end
        end
    end
    return earliest
end

local function Calendar(book, through)
    local days = {}
    for day in pairs(book.days) do
        if not through or day <= through then days[#days + 1] = day end
    end
    table.sort(days)
    return days
end

-- Numeric local calendar days, inclusive. Sessions expose the evidence in
-- the window. Adventures belong to their first day and include later details.
function Adventures.Read(lib, bookId, fromDay, toDay)
    if not Library.Valid(lib) or lib.schema ~= 2 then return end
    local book = lib.books[bookId]
    if not book or type(book.days) ~= "table" then return end
    local days = Calendar(book)
    local result = { sessions = {}, adventures = {}, standalone = {}, context = {}, carried = {} }
    local state = { lib = lib, result = result, online = {}, from = fromDay or 0, to = toDay or math.huge }
    local first = 1
    while days[first] and days[first] < state.from do first = first + 1 end
    if not days[first] or days[first] > state.to then return result end
    for i = StartPage(lib, book, days, first), #days do
        local day = days[i]
        for _, id in ipairs(book.days[day]) do
            if day > state.to and not (state.outing and state.outing.day >= state.from
                and state.outing.day <= state.to) and not (state.loading and state.loading[1]
                and state.loading[1].day <= state.to) then return result end
            local f = Library.ReadFact(lib, id)
            if not f or f.book ~= bookId then return nil end
            ReadEvent(state, { id = id, day = day, fact = f })
        end
    end
    if state.logout then Flush(state) end
    return result
end

-- A historical pass uses the same grouping rules but releases completed
-- outings. The caller decides when to read the next batch or abandon it.
function Adventures.Walk(lib, bookId, throughDay, visit)
    local book = lib.books[bookId]
    local days = Calendar(book, throughDay)
    local state = { lib = lib, online = {}, visit = visit }
    local page, slot = 1, 1
    local nextId, companions, dictionary = lib.nextId, book.companions, lib.dictionary
    return function(limit)
        if nextId ~= lib.nextId or companions ~= book.companions or dictionary ~= lib.dictionary then return nil end
        while days[page] do
            if limit <= 0 then return false end
            local day = days[page]
            local ids = book.days[day]
            local id = ids[slot]
            if ns.ChronicleFactCodecService.HasSource(lib.facts[id]) then
                local f = Library.ReadFact(lib, id)
                if not f or f.book ~= bookId then return nil end
                if not f.historical then ReadEvent(state, { id = id, day = day, fact = f }) end
            end
            limit, slot = limit - 1, slot + 1
            if slot > #ids then page, slot = page + 1, 1 end
        end
        if state.logout then Flush(state) end
        return true
    end
end
