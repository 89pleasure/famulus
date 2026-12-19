-- Standalone, synthetic benchmark. Run with luajit tests/chronicle_retention.lua.
-- The serializer approximates the size of Lua SavedVariables. Only generated
-- fixtures pass through loadstring. No player files are read or written.
local mock = dofile("tests/wowmock.lua")
mock.state = { units = { player = { name = "Ada" } }, level = 17, zone = "Westfall" }
FamulusDB = { seen = true, welcome = true, profile = { sharing = { enabled = false },
    liveFeed = { enabled = false }, groupChat = { enabled = false } } }
local ns = mock.LoadAddon("Famulus", "Famulus")
mock.Fire("ADDON_LOADED", "Famulus")
mock.Fire("PLAYER_LOGIN")
local service, feed = ns.ChronicleLibraryService, ns.ChronicleService
local lib, bookId = assert(service.Get()), assert(service.CurrentBook())

local function memory()
    collectgarbage("collect")
    return collectgarbage("count")
end

local function serialize(value)
    if type(value) == "string" then return string.format("%q", value) end
    if type(value) ~= "table" then return tostring(value) end
    local parts = { "{" }
    for k, v in pairs(value) do
        parts[#parts + 1] = "[" .. serialize(k) .. "]=" .. serialize(v) .. ",\n"
    end
    return table.concat(parts) .. "}"
end

local function loadCopy(text)
    local chunk = assert(loadstring("return " .. text))
    setfenv(chunk, {})
    return chunk()
end

-- A busy character plays every day for five calendar years, including
-- February 29. Cycle through 200 recurring participants and 40 bosses.
local function noon(year)
    return os.time({ year = year, month = 1, day = 1, hour = 12 })
end
local start, finish = noon(2020), noon(2025)
local realTime, now = time, start
time = function() return now end
local before, begin = memory(), os.clock()
local days, events, first = {}, 0
for t = start, finish - 1, 86400 do
    local key = tonumber(date("%Y%m%d", t))
    days[#days + 1] = key
    for i = 1, 20 do
        now = t + i * 60
        local entry = { zone = "Westfall", level = 60 }
        local kind = "death"
        if i % 2 == 1 then
            kind = "boss"
            entry.id, entry.name = events % 40 + 1, "Boss " .. (events % 40 + 1)
            entry.with = { "Bea", "Cai", "Dan", "Companion " .. (events / 2 % 200) }
        end
        entry = ns.ChronicleRecordingService.Add(kind, entry, kind == "boss" and "ENCOUNTER_END" or "PLAYER_DEAD")
        assert(entry and entry.factId)
        if i % 5 == 1 then assert(feed.Receive(entry.t, kind, {}, "Bea", "strong")) end
        first = first or entry.factId
        events = events + 1
    end
end
time = realTime
local elapsed = os.clock() - begin
local growth = memory() - before
assert(#days == 1827 and events == 36540 and #feed.Entries() == 2000)
assert(service.ReadFact(lib, first).t == start + 60 and lib.reactions[first].Bea == "strong")
assert(not mock.errors, table.concat(mock.errors or {}, "\n"))

local feedText = serialize(FamulusDB.chronicle)
local text = serialize(lib)
-- Release the live rows before measuring reload. Lua interns equal strings.
local nextId = lib.nextId
FamulusDB.library, lib = nil, nil
memory()
local baseline = os.clock()
assert(#loadCopy(feedText).entries == 2000)
local feedTime = os.clock() - baseline
local kb, clock = memory(), os.clock()
local restored = loadCopy(text)
local loadTime = os.clock() - clock
local heap = memory() - kb
local pages = restored.books[bookId].days
-- Compare exactly the same observations and metadata in the two formats.
local legacy = service.New(1)
for key, value in pairs(restored) do
    if key ~= "facts" and key ~= "schema" and key ~= "dictionary" then legacy[key] = value end
end
local count = 0
for _, day in ipairs(days) do
    assert(#pages[day] == 20)
    for _, id in ipairs(pages[day]) do
        assert(type(restored.facts[id]) == "string")
        local fact = service.ReadFact(restored, id)
        legacy.facts[id] = fact
        assert(fact.book == bookId and tonumber(date("%Y%m%d", fact.t)) == day)
        assert(fact.source and fact.arrived == fact.t and not fact.private)
        if fact.with then assert(restored.people[fact.with[1]].name == "Bea") end
        count = count + 1
    end
end
assert(count == events and restored.nextId == nextId and restored.reactions[first].Bea == "strong")
local oldBytes = #serialize(legacy)
assert(#text < oldBytes)
local upgrade = { dataVersion = 13, library = legacy }
local started = os.clock()
ns.MigrateSaved(upgrade, "account")
local migration = os.clock() - started
assert(upgrade.dataVersion == ns.DATA_VERSION and upgrade.library.schema == 2)
for id, fact in pairs(legacy.facts) do
    assert(service.Time(upgrade.library, id) == fact.t)
end
local sum, read = 0, os.clock()
for i = 1, 100000 do
    local day = days[1 + (i * 37) % #days]
    for _, id in ipairs(pages[day]) do sum = sum + service.Time(restored, id) end
end
local lookup = os.clock() - read
assert(sum > 0)
print(string.format("%d days, %d events, %d in feed, %.1f ms recording, %.1f MiB heap growth",
    #days, count, #feed.Entries(), elapsed * 1000, growth / 1024))
print(string.format("Feed %d bytes, %.1f ms reload. Library %d bytes, %.1f ms reload, %.1f MiB heap",
    #feedText, feedTime * 1000, #text, loadTime * 1000, heap / 1024))
print(string.format("Previous library %d bytes, %.1f%% saved, %.1f ms verified migration",
    oldBytes, 100 * (1 - #text / oldBytes), migration * 1000))
print(string.format("100000 days of timestamp reads: %.1f ms", lookup * 1000))

-- Separate five-year fixture for private group evidence. One 40-person
-- raid per week, otherwise a party. Each includes a disconnect and a
-- reconnect before a personal event. Expiring Campfire lists are not input.
FamulusDB.library = service.New()
local owner = assert(service.CurrentBook())
ns:SetOption("rememberFellows", "enabled", true)
time = function() return now end
local samples, people = {}, {}
for i = 1, 200 do
    people[i] = { guid = "Player-1-" .. i, name = "Member " .. i }
end
mock.state.mapZone = "Westfall"
for day = 1, #days do
    local raid = day % 7 == 0
    local size = raid and 39 or 4
    now = start + (day - 1) * 86400
    local members = {}
    for i = 1, size do members[i] = people[1 + (day + i) % #people] end
    mock.state.group = { raid = raid, members = members }
    mock.Fire("GROUP_ROSTER_UPDATE")
    local unit = raid and "raid2" or "party1"
    now = now + 60
    members[1].offline = true
    mock.Fire("UNIT_CONNECTION", unit, false)
    now = now + 60
    members[1].offline = nil
    mock.Fire("UNIT_CONNECTION", unit, true)
    now = now + 60
    local entry = ns.ChronicleRecordingService.Add("boss", { id = day }, "ENCOUNTER_END")
    samples[day] = assert(entry.factId)
    now = now + 60
    mock.state.group = nil
    mock.Fire("GROUP_ROSTER_UPDATE")
end
time = realTime
assert(not mock.errors, table.concat(mock.errors or {}, "\n"))
local groupText = serialize(service.Get())
local archive = loadCopy(groupText)
local rosterCount = 0
for day, key in ipairs(days) do
    local page = archive.books[owner].days[key]
    assert(#page == 5 and page[4] == samples[day])
    for i, id in ipairs(page) do
        local f = service.ReadFact(archive, id)
        assert(f.book == owner and f.k == (i == 4 and "boss" or "group"))
        assert(#f.roster == (i == 5 and 0 or day % 7 == 0 and 39 or 4))
        local offline = 0
        for _, member in ipairs(f.roster) do
            assert(archive.people[member.ref].guid and member.online ~= nil)
            if not member.online then offline = offline + 1 end
        end
        assert(offline == (i == 2 and 1 or 0))
        rosterCount = rosterCount + 1
    end
end
print(string.format("Group fixture: %d facts, %d days, %d serialized library bytes",
    rosterCount, #days, #groupText))

-- Query a moving seven-day window late in each book. Include calendar
-- selection, decoding and the context required for adventure ownership.
local function week(history, id, label, checkWeek)
    local readWeek = ns.ChronicleAdventureService.Read
    local rounds, total = 30, 0
    for i = 1, rounds do
        local last = #days - i * 7
        local started = os.clock()
        local result = assert(readWeek(history, id, days[last - 6], days[last]))
        total = total + os.clock() - started
        checkWeek(result, last)
    end
    print(string.format("%s: %.2f ms per seven-day query (%d windows)", label, total * 1000 / rounds, rounds))
end
week(restored, bookId, "Personal", function(result)
    assert(#result.standalone == 140 and #result.adventures == 0)
end)
week(archive, owner, "Groups", function(result, last)
    assert(#result.adventures == 7 and #result.standalone == 0)
    local raids = 0
    for i, outing in ipairs(result.adventures) do
        local day = last - 7 + i
        local activity = outing.activities[1]
        assert(outing.day == days[day] and activity.events[4].id == samples[day])
        local n = 0
        for _ in pairs(outing.members) do n = n + 1 end
        assert(n == (day % 7 == 0 and 39 or 4))
        if n == 39 then raids = raids + 1 end
    end
    assert(raids == 1)
end)

-- Include projection into daily entries, reaction copies and character
-- resolution. Every fact has exactly one owner even in a full raid.
local function dailyWeeks(history, id, label, expected)
    local elapsed = 0
    for i = 1, 30 do
        local started = os.clock()
        local result = assert(ns.ChronicleDailyService.Week(history, id, days[#days - i * 7]))
        elapsed = elapsed + os.clock() - started
        local seen, count = {}, 0
        local function claim(key, factId)
            assert(not seen[factId] and result.details[factId].ownerDay == key)
            seen[factId], count = true, count + 1
        end
        assert(#result.days == 7)
        for _, page in ipairs(result.days) do
            for _, group in ipairs(page.entries) do
                for _, factId in ipairs(group.details) do claim(page.day, factId) end
            end
            for _, factId in ipairs(page.context) do claim(page.day, factId) end
            for _, factId in ipairs(history.books[id].days[page.day]) do
                assert(seen[factId])
                if history.reactions[factId] then
                    assert(result.details[factId].reactions.Bea == "strong")
                end
            end
        end
        assert(count == expected)
    end
    print(string.format("%s: %.2f ms per calendar week of daily records (30 windows)", label, elapsed * 1000 / 30))
end
dailyWeeks(restored, bookId, "Personal", 140)
dailyWeeks(archive, owner, "Groups", 35)

-- One historical pass per book, with an independent seven-day view.
local relationships = ns.ChronicleRelationshipService.Read
local historyStart = os.clock()
local history = assert(relationships(archive, owner, days[#days], days[#days - 6]))
local historyTime = os.clock() - historyStart
local pairsSeen, sharedDays, sharedSeconds, recentDays = 0, 0, 0, 0
for _, pair in pairs(history) do
    pairsSeen = pairsSeen + 1
    sharedDays, sharedSeconds = sharedDays + pair.days, sharedSeconds + pair.seconds
    recentDays = recentDays + pair.recent.days
    assert(pair.outings == 0 and pair.raidDays == 0 and not next(pair.bosses))
end
assert(pairsSeen == 200 and sharedDays == #days * 4 + 261 * 35 and recentDays == 63)
assert(sharedSeconds == sharedDays * 240 - #days * 60)
local personalStart = os.clock()
assert(not next(assert(relationships(restored, bookId, days[#days]))))
print(string.format("Relationship histories: %d pairs in %.1f ms, name-only book in %.1f ms",
    pairsSeen, historyTime * 1000, (os.clock() - personalStart) * 1000))
local step = ns.ChronicleRelationshipService.Begin(archive, owner, days[#days], days[#days - 6])
local batches, slowest, batchResult = 0, 0
repeat
    local tick = os.clock()
    batchResult = step(32)
    assert(batchResult ~= nil)
    batches = batches + 1
    slowest = math.max(slowest, os.clock() - tick)
until batchResult
for guid, pair in pairs(history) do
    local replay = assert(batchResult[guid])
    assert(pair.days == replay.days and pair.seconds == replay.seconds
        and pair.recent.seconds == replay.recent.seconds and #pair.milestones == #replay.milestones)
end
print(string.format("%d batches of up to 32 rows, slowest %.1f ms", batches, slowest * 1000))

-- A long series of solo visits has no group-end or login markers.
-- Reading a late week must not decode years of independent visits.
local solo = service.New()
local character = assert(service.Identify(solo, "Player-1-SOLO", "Ada"))
for day = 1, #days do
    local at = start + (day - 1) * 86400
    for _, kind in ipairs({ "visit", "encounterStart", "boss", "exit" }) do
        assert(service.AddFact(solo, character, { k = kind, c = "Ada", t = at, map = 36,
            instance = "Mine", id = kind == "boss" and 2747 or nil },
            "fixture", at, nil, { map = 36, instanceType = "party" }))
        at = at + 60
    end
end
local decoded, originalRead = 0, service.ReadFact
service.ReadFact = function(...)
    decoded = decoded + 1
    return originalRead(...)
end
local thenRead = os.clock()
local weekOfVisits = assert(ns.ChronicleDailyService.Week(solo, character, days[#days - 7]))
local duration = os.clock() - thenRead
service.ReadFact = originalRead
for _, page in ipairs(weekOfVisits.days) do
    assert(#page.entries == 1 and #page.entries[1].outings == 1 and #page.entries[1].details == 4)
end
print(string.format("Late solo week: %d decodes, %.2f ms", decoded, duration * 1000))
-- Seven days plus one context day and its backwards search.
assert(decoded <= 9 * 4)

-- Simulate loading the compact book in a fresh client. Parsing saved
-- variables is separate from activating features on the parsed account.
local reloaded = dofile("tests/wowmock.lua")
reloaded.state = { units = { player = { name = "Ada" } }, level = 17, zone = "Westfall" }
FamulusDB = { seen = true, welcome = true, dataVersion = ns.DATA_VERSION,
    library = restored, chronicle = loadCopy(feedText), profile = {
        sharing = { enabled = false }, liveFeed = { enabled = false }, groupChat = { enabled = false },
    } }
FamulusCharDB = {}
local app = reloaded.LoadAddon("Famulus", "Famulus")
local storage, codec = app.ChronicleLibraryService, app.ChronicleFactCodecService
local reads, decode = 0, codec.Decode
codec.Decode = function(...)
    reads = reads + 1
    return decode(...)
end
local loginAt = os.clock()
reloaded.Fire("ADDON_LOADED", "Famulus")
reloaded.Fire("PLAYER_LOGIN")
local loginTime = os.clock() - loginAt
assert(not reloaded.errors, table.concat(reloaded.errors or {}, "\n"))
assert(storage.Get() == restored and storage.CurrentBook() == bookId)
assert(reads == 0, "activating the addon must not decode archived rosters or encounters")
print(string.format("Activation: %.2f ms, %d decodes of %d saved facts", loginTime * 1000, reads, events))
local oldest = assert(storage.ReadFact(restored, first))
assert(app.ChronicleService.Receive(oldest.t, oldest.k, { id = oldest.id }, "Bea", "heart"))
assert(restored.reactions[first].Bea == "heart" and #app.ChronicleService.Entries() == 2000)
local headers, header = 0, codec.Header
codec.Header = function(...)
    headers = headers + 1
    return header(...)
end
reads = 0
local deletedAt = os.clock()
assert(storage.DeleteFact(first))
local deleted = os.clock() - deletedAt
codec.Header, codec.Decode = header, decode
assert(reads == 1 and headers < events / 10, "repeated payloads must not expand the entire book")
assert(not restored.facts[first] and not restored.reactions[first] and #pages[days[1]] == 19)
assert(storage.ReadFact(restored, pages[days[#days]][20]).k == "death")
local resetAt = os.clock()
assert(storage.ResetBook(bookId))
local reset = os.clock() - resetAt
assert(not next(restored.facts) and not next(restored.people) and not next(restored.reactions)
    and not next(restored.dictionary) and not next(pages) and restored.nextId == nextId
    and #app.ChronicleService.Entries() == 0)
print(string.format("Delete oldest: %.1f ms, headers: %d, full decodes: %d. Reset: %.1f ms",
    deleted * 1000, headers, reads, reset * 1000))

-- Vary one scalar in every row so no two payloads match. Repeated lists
-- still have to survive, including those found after the temporary set fills.
local distinct = loadCopy(text)
FamulusDB.library = distinct
for id, row in pairs(distinct.facts) do distinct.facts[id] = row .. ",T" .. id end
local uniqueAt = os.clock()
assert(storage.DeleteFact(first))
print(string.format("Delete with all payloads distinct: %.1f ms", (os.clock() - uniqueAt) * 1000))
local remaining = 0
for id in pairs(distinct.facts) do
    local fact = assert(storage.ReadFact(distinct, id))
    assert(fact.statisticAt == id)
    if fact.with then
        for _, ref in ipairs(fact.with) do
            assert(distinct.people[ref] and distinct.books[bookId].companions[ref])
        end
    end
    remaining = remaining + 1
end
assert(remaining == events - 1 and not distinct.facts[first] and not distinct.reactions[first])

FamulusDB.library = archive
local raidAt = os.clock()
assert(storage.DeleteFact(samples[7]))
print(string.format("Delete a raid event: %.1f ms", (os.clock() - raidAt) * 1000))
assert(not archive.facts[samples[7]])
for _, member in ipairs(assert(storage.ReadFact(archive, samples[14])).roster) do
    assert(archive.people[member.ref] and archive.books[owner].companions[member.ref])
end
