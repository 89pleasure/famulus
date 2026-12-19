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
local realTime = time
time = function() return finish end
local before, begin = memory(), os.clock()
local days, events, first = {}, 0
for t = start, finish - 1, 86400 do
    local key = tonumber(date("%Y%m%d", t))
    days[#days + 1] = key
    for i = 1, 20 do
        local entry = { t = t + i * 60, zone = "Westfall", level = 60 }
        local kind = "death"
        if i % 2 == 1 then
            kind = "boss"
            entry.id, entry.name = events % 40 + 1, "Boss " .. (events % 40 + 1)
            entry.with = { "Bea", "Cai", "Dan", "Companion " .. (events / 2 % 200) }
        end
        assert(feed.Add(kind, entry) and entry.factId)
        if i % 5 == 1 then assert(feed.Receive(entry.t, kind, {}, "Bea", "strong")) end
        first = first or entry.factId
        events = events + 1
    end
end
time = realTime
local elapsed = os.clock() - begin
local growth = memory() - before
assert(#days == 1827 and events == 36540 and #feed.Entries() == 2000)
assert(lib.facts[first].t == start + 60 and lib.reactions[first].Bea == "strong")
assert(not mock.errors, table.concat(mock.errors or {}, "\n"))

local feedText = serialize(FamulusDB.chronicle)
local text = serialize(lib)
local baseline = os.clock()
assert(#loadCopy(feedText).entries == 2000)
local feedTime = os.clock() - baseline
local kb, clock = memory(), os.clock()
local restored = loadCopy(text)
local loadTime = os.clock() - clock
local heap = memory() - kb
local pages = restored.books[bookId].days
local count = 0
for _, day in ipairs(days) do
    assert(#pages[day] == 20)
    for _, id in ipairs(pages[day]) do
        local fact = restored.facts[id]
        assert(fact.book == bookId and tonumber(date("%Y%m%d", fact.t)) == day)
        if fact.with then assert(restored.people[fact.with[1]].name == "Bea") end
        count = count + 1
    end
end
assert(count == events and restored.nextId == lib.nextId and restored.reactions[first].Bea == "strong")
local sum, read = 0, os.clock()
for i = 1, 100000 do
    local day = days[1 + (i * 37) % #days]
    for _, id in ipairs(pages[day]) do sum = sum + restored.facts[id].t end
end
local lookup = os.clock() - read
assert(sum > 0)
print(string.format("%d days, %d events, %d in feed, %.1f ms recording, %.1f MiB heap growth",
    #days, count, #feed.Entries(), elapsed * 1000, growth / 1024))
print(string.format("Feed %d bytes, %.1f ms reload. Library %d bytes, %.1f ms reload, %.1f MiB heap",
    #feedText, feedTime * 1000, #text, loadTime * 1000, heap / 1024))
print(string.format("100000 full day reads: %.1f ms", lookup * 1000))
