-- Build expandable daily records on demand. A fact lives in one detail
-- table. Entries and structural context refer to it by its archive ID.
local _, ns = ...
local Daily = {}
ns.ChronicleDailyService = Daily

local function Noon(day)
    if type(day) ~= "number" or day % 1 ~= 0 or day < 10000101 or day > 99991231 then return end
    local ok, t = pcall(time, { year = math.floor(day / 10000), month = math.floor(day / 100) % 100,
        day = day % 100, hour = 12, min = 0, sec = 0 })
    if ok and t and tonumber(date("%Y%m%d", t)) == day then return t end
end

local function Earlier(a, b)
    if a.first == b.first then return a.id < b.id end
    return a.first < b.first
end

local function Person(lib, result, ref)
    local p = lib.people[ref]
    if p and not result.people[ref] then
        result.people[ref] = { name = p.name, guid = p.guid }
    end
end

local function Detail(lib, result, page, event, entry)
    local id, f = event.id, event.fact
    if lib.reactions[id] then
        event.reactions = {}
        for who, kind in pairs(lib.reactions[id]) do event.reactions[who] = kind end
    end
    if f.with then for _, ref in ipairs(f.with) do Person(lib, result, ref) end end
    if f.fell then for _, ref in ipairs(f.fell) do Person(lib, result, ref) end end
    if f.roster then for _, member in ipairs(f.roster) do Person(lib, result, member.ref) end end
    event.ownerDay = page.day
    result.details[id] = event
    if not entry then
        page.context[#page.context + 1] = id
        return
    end
    event.entry = entry.id
    entry.details[#entry.details + 1] = id
    entry.counts[f.k] = (entry.counts[f.k] or 0) + 1
    entry.last = f.t
end

-- Keep an immediate empty return to a familiar map in the evidence
-- without creating another summary. Never suppress a discovery, an
-- unresolved visit, a death or an attempt. A baseline alone is context.
local IMMEDIATE = 10
local function ContextOnly(activity)
    local events = activity.events
    local first, last = events[1].fact, events[#events].fact
    if #events == 1 and first.k == "instanceSeen" then return true end
    return #events == 2 and activity.map and first.k == "visit" and first.instance
        and last.k == "exit" and last.t - first.t <= IMMEDIATE
end

-- Preserve the separate outings and visits even when adjacent repeats
-- can share a heading. A matched map never joins two parties.
local function Adventure(lib, result, page, outing)
    local kept, map = {}, nil
    for _, activity in ipairs(outing.activities) do
        if ContextOnly(activity) then
            for _, event in ipairs(activity.events) do Detail(lib, result, page, event) end
        else
            kept[#kept + 1] = activity
            if activity.kind ~= "instance" or not activity.map or map and map ~= activity.map then
                map = false
            elseif map == nil then
                map = activity.map
            end
        end
    end
    if not kept[1] then return end
    outing.activities = kept
    local first = kept[1].events[1]
    page.entries[#page.entries + 1] = { kind = "adventure", id = first.id, first = first.fact.t,
        map = map or nil, outing = outing }
end

local function Expand(lib, result, page, entry, outing)
    entry.outings[#entry.outings + 1] = outing
    for _, activity in ipairs(outing.activities) do
        activity.from = #entry.details + 1
        for _, event in ipairs(activity.events) do
            event.activity = activity.id
            Detail(lib, result, page, event, entry)
        end
        activity.to = #entry.details
        activity.events = nil
    end
end

-- Group consecutive observations by kind only for simple daily counts.
-- These headings do not imply a common cause, route or participant.
local repeated = { death = true, level = true, zone = true }
local function Summarise(lib, result, page)
    local groups = {}
    table.sort(page.entries, Earlier)
    for _, part in ipairs(page.entries) do
        local entry = groups[#groups]
        local combine = entry and entry.kind == part.kind and (repeated[part.kind]
            or part.map and part.map == entry.map)
        if not combine then
            entry = { id = part.id, kind = part.kind, first = part.first, map = part.map,
                counts = {}, details = {}, outings = part.outing and {} or nil }
            groups[#groups + 1] = entry
        end
        if part.outing then Expand(lib, result, page, entry, part.outing)
        else Detail(lib, result, page, part.event, entry) end
    end
    page.entries = groups
    table.sort(page.context, function(a, b)
        local left, right = result.details[a].fact.t, result.details[b].fact.t
        if left == right then return a < b end
        return left < right
    end)
end

-- Inclusive local calendar dates. Step from noon so clock changes near
-- midnight cannot duplicate or drop a day in a week.
function Daily.Read(lib, bookId, fromDay, toDay)
    toDay = toDay or fromDay
    local start, finish = Noon(fromDay), Noon(toDay)
    if not start or not finish or start > finish then return end
    local source = ns.ChronicleAdventureService.Read(lib, bookId, fromDay, toDay)
    if not source then return end
    local result = { book = bookId, days = {}, details = {}, people = {} }
    local pages = {}
    for t = start, finish + 43200, 86400 do
        local day = tonumber(date("%Y%m%d", t))
        local page = { day = day, entries = {}, context = {} }
        pages[day] = page
        result.days[#result.days + 1] = page
    end
    for _, event in ipairs(source.context) do Detail(lib, result, pages[event.day], event) end
    for _, event in ipairs(source.standalone) do
        local page = pages[event.day]
        if event.fact.k == "exit" then
            Detail(lib, result, page, event)
        else
            page.entries[#page.entries + 1] = { id = event.id, first = event.fact.t,
                kind = event.fact.k, event = event }
        end
    end
    for _, outing in ipairs(source.adventures) do Adventure(lib, result, pages[outing.day], outing) end
    for _, page in ipairs(result.days) do Summarise(lib, result, page) end
    return result
end

function Daily.Week(lib, bookId, day)
    local noon = Noon(day)
    if not noon then return end
    local monday = noon - (date("*t", noon).wday + 5) % 7 * 86400
    return Daily.Read(lib, bookId, tonumber(date("%Y%m%d", monday)),
        tonumber(date("%Y%m%d", monday + 6 * 86400)))
end

-- A durable chapter link only needs the book and fact IDs. Follow the
-- current grouping even if a late observation changed the owning day.
function Daily.Locate(lib, bookId, id)
    local library = ns.ChronicleLibraryService
    if not library.Valid(lib) or lib.schema ~= 2 then return end
    local book, fact = lib.books[bookId], library.ReadFact(lib, id)
    if not book or not fact or fact.book ~= bookId then return end
    local function Contains(ids)
        if ids then
            for _, value in ipairs(ids) do
                if value == id then return true end
            end
        end
    end
    local day = tonumber(date("%Y%m%d", fact.t))
    if not Contains(book.days[day]) then
        -- The player may now use a different local time zone.
        day = nil
        for key, ids in pairs(book.days) do
            if Contains(ids) then day = key break end
        end
        if not day then return end
    end
    local source = ns.ChronicleAdventureService.Read(lib, bookId, day, day)
    if source then return source.carried[id] or day end
end
