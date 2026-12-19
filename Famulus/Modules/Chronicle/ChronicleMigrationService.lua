-- Account step 13 runs before DATABASE_READY can sanitize or trim the feed.
local _, ns = ...
local Library = ns.ChronicleLibraryService
local Migration = {}
ns.ChronicleMigrationService = Migration

local function Copy(value)
    if type(value) ~= "table" then return value end
    local result = {}
    for k, v in pairs(value) do result[k] = Copy(v) end
    return result
end

-- A historical group has no reliable player character. Preserve the old
-- evidence once, independently of Campfire expiry and without account tags.
local function Evidence(db)
    local result = { fellows = {}, groups = {} }
    if type(db.fellows) == "table" then
        for guid, person in pairs(db.fellows) do
            if type(guid) == "string" and type(person) == "table" and not person.demo then
                local record = {}
                for _, key in ipairs({ "name", "level", "class", "first", "firstZone", "last",
                    "zone", "times", "seconds", "bosses", "firstLevel", "days" }) do
                    record[key] = Copy(person[key])
                end
                result.fellows[guid] = record
            end
        end
    end
    if type(db.groups) == "table" then
        for _, run in ipairs(db.groups) do
            if type(run) == "table" and not run.demo and (run.who == nil or type(run.who) == "table") then
                local record = {}
                for _, key in ipairs({ "f", "l", "z", "i", "b", "who", "raid", "n" }) do
                    record[key] = Copy(run[key])
                end
                result.groups[#result.groups + 1] = record
            end
        end
    end
    if next(result.fellows) or next(result.groups) then return result end
end

local function Name(value)
    return ns.ChatService.IsPlainText(value) and value:find("%S") ~= nil
end

local known = { c = true, k = true, t = true, with = true, fell = true, r = true,
    heard = true, unread = true, demo = true }
for _, key in ipairs(Library.fields) do known[key] = true end

local function Classify(entry, now)
    if type(entry) ~= "table" then return "invalid" end
    if entry.demo then return "demo" end
    if not ns.ChronicleTextService.IsKind(entry.k) then return "unsupported" end
    if type(entry.t) ~= "number" or entry.t % 1 ~= 0 or entry.t <= 0 or entry.t > now + 300 then
        return "invalid"
    end
    for _, key in ipairs(Library.fields) do
        local value = entry[key]
        if type(value) == "table" or (type(value) == "number"
            and (value ~= value or math.abs(value) == math.huge)) then return "invalid" end
    end
    for _, key in ipairs({ "with", "fell" }) do
        if entry[key] ~= nil then
            if type(entry[key]) ~= "table" then return "invalid" end
            local count, last = 0, 0
            for index, name in pairs(entry[key]) do
                if type(index) ~= "number" or index < 1 or index % 1 ~= 0 or not Name(name) then return "invalid" end
                count, last = count + 1, math.max(last, index)
            end
            if count ~= last then return "invalid" end
        end
    end
    if entry.r ~= nil then
        if type(entry.r) ~= "table" then return "invalid" end
        for who, reaction in pairs(entry.r) do
            if not Name(who) or not Name(reaction) then return "invalid" end
        end
    end
    if entry.who ~= nil then
        if entry.c ~= nil or not Name(entry.who) then return "conflict" end
        return "external"
    end
    if entry.via ~= nil or entry.k == "friendLevel" then return "conflict" end
    for field in pairs(entry) do
        if not known[field] then return "unsupported" end
    end
    if not Name(entry.c) then return "missing" end
    return "personal"
end

-- Classify all spellings before allocating the first book. Sparse source
-- keys and equal times retain their original relative order.
local function Inventory(entries)
    local rows, names, now = {}, {}, time()
    for index, entry in pairs(entries) do
        if type(index) ~= "number" or index < 1 or index % 1 ~= 0 then return nil end
        local kind = Classify(entry, now)
        if kind == "personal" then
            local key = ns.SocialService.Key(entry.c)
            if names[key] == nil then names[key] = entry.c end
            if names[key] ~= entry.c then names[key] = false end
        end
        rows[#rows + 1] = { index = index, kind = kind, entry = entry }
    end
    table.sort(rows, function(a, b) return a.index < b.index end)
    return rows, names
end

-- Validate the new references against the original observations, not just
-- the number of records. Do not rely on table identity after serialization.
local function Verified(lib, links, expected)
    local seen, count = {}, 0
    for bookId, book in pairs(lib.books) do
        for day, ids in pairs(book.days) do
            for _, id in ipairs(ids) do
                local fact = lib.facts[id]
                if seen[id] or not fact or fact.book ~= bookId then return false end
                seen[id] = day
            end
        end
    end
    for entry, id in pairs(links) do
        local fact = lib.facts[id]
        if not fact or seen[id] ~= tonumber(date("%Y%m%d", entry.t))
            or fact.k ~= entry.k or fact.t ~= entry.t or lib.books[fact.book].name ~= entry.c then return false end
        for _, key in ipairs(Library.fields) do
            if fact[key] ~= entry[key] then return false end
        end
        for _, key in ipairs({ "with", "fell" }) do
            for i, name in ipairs(entry[key] or {}) do
                if lib.people[fact[key][i]].name ~= name then return false end
            end
        end
        for who, reaction in pairs(entry.r or {}) do
            if lib.reactions[id][who] ~= reaction then return false end
        end
        count = count + 1
    end
    return count == expected
end

function Migration.Import(db)
    if ns.demoMode then return false end
    local previous = db.library
    if previous ~= nil then
        if not Library.Valid(previous) then return false end
        if previous.import ~= nil then return previous.import.done == true end
        if previous.schema ~= 1 then return false end
    end
    local source = db.chronicle
    local entries
    if type(source) == "table" then entries = source.entries end
    if entries ~= nil and type(entries) ~= "table" then return false end
    local evidence = Evidence(db)
    if not evidence and not next(entries or {}) then return true end
    local rows, names = Inventory(entries or {})
    if not rows then return false end
    local lib = previous and Copy(previous) or Library.New(1)
    local report = { fromVersion = db.dataVersion or 0, seen = #rows, personal = 0,
        external = 0, demo = 0, unresolved = 0, invalid = 0, unsupported = 0 }
    local links, recovery, feed, unresolved, books = {}, {}, {}, {}, {}
    for _, row in ipairs(rows) do
        local entry, kind = row.entry, row.kind
        if kind == "personal" then
            local book
            if names[ns.SocialService.Key(entry.c)] then
                book = books[entry.c] or Library.ProvisionalBook(lib, entry.c)
                books[entry.c] = book
            end
            if book then
                local id = Library.AddFact(lib, book, entry)
                if not id then return false end
                lib.facts[id].historical = true
                links[entry] = id
            else
                kind = "conflict"
            end
        end
        if kind == "conflict" or kind == "missing" then
            local id = Library.KeepUnresolved(lib, entry, kind, row.index)
            if not id then return false end
            if entry.who == nil and entry.via == nil and entry.k ~= "friendLevel"
                and (entry.c == nil or Name(entry.c)) then unresolved[entry] = id end
            kind = "unresolved"
        end
        if kind == "invalid" or kind == "unsupported" or (kind == "unresolved" and not unresolved[entry]) then
            -- Keep unrecognized input outside both the reader and the library.
            recovery[row.index] = entry
        else
            feed[#feed + 1] = entry
        end
        report[kind] = report[kind] + 1
    end
    if report.seen ~= report.personal + report.external + report.demo + report.unresolved
        + report.invalid + report.unsupported or not Verified(lib, links, report.personal) then return false end
    if next(recovery) and source.recovery ~= nil then return false end
    report.done = true
    lib.import, lib.accountHistory = report, evidence
    -- All fallible work precedes publication. The feed keeps its original
    -- entry objects, including read state, pending deliveries and reactions.
    if entries then
        if next(recovery) then source.recovery = recovery end
        source.entries = feed
        for entry, id in pairs(links) do entry.factId = id end
        for entry, id in pairs(unresolved) do entry.factId = id end
    end
    db.library = lib
    return true
end

local function Equal(original, restored)
    if original == restored then return true end
    if type(original) ~= "table" or type(restored) ~= "table" then return false end
    for key, value in pairs(original) do
        if not Equal(value, restored[key]) then return false end
    end
    for key in pairs(restored) do
        if original[key] == nil then return false end
    end
    return true
end

-- Step 14 only replaces the fact store. All other tables stay untouched,
-- including day order, unresolved evidence, reactions, anchors and feed links.
function Migration.Compact(db)
    if ns.demoMode then return false end
    local old = db.library
    if old == nil then return true end
    if not Library.Valid(old) then return false end
    if old.schema == 2 then
        for id in pairs(old.facts) do
            if not Library.ReadFact(old, id) then return false end
        end
        return true
    end
    if old.dictionary ~= nil then return false end
    local candidate = Library.New()
    for key, value in pairs(old) do
        if key ~= "schema" and key ~= "facts" then candidate[key] = value end
    end
    local codec = ns.ChronicleFactCodecService
    for id, fact in pairs(old.facts) do
        if type(fact) ~= "table" or not old.books[fact.book] or not Name(fact.k)
            or type(fact.t) ~= "number" or fact.t <= 0 or fact.t % 1 ~= 0 then return false end
        local row = codec.Encode(candidate.dictionary, fact)
        if not row then return false end
        candidate.facts[id] = row
    end
    -- Read with the normal reader against the final dictionary. Check both
    -- directions so false, absent and empty fields cannot silently change.
    for id, fact in pairs(old.facts) do
        if not Equal(fact, Library.ReadFact(candidate, id)) then return false end
    end
    db.library = candidate
    return true
end
