-- Private, account-wide Chronicle storage. The existing feed owns its own
-- entries. No table in a book points into that list or depends on its order.
local _, ns = ...
local Library = {}
ns.ChronicleLibraryService = Library

local SCHEMA = 1
local MAX_ID = 2 ^ 53 - 1 -- last consecutive integer in a Lua number
local IsPlainText = ns.ChatService.IsPlainText

-- Also used to build a detached candidate before publishing an import.
function Library.New()
    return {
        schema = SCHEMA, nextId = 1,
        books = {}, facts = {}, people = {}, reactions = {},
        guildMoments = {}, unresolved = {},
    }
end

local function Valid(lib)
    return type(lib) == "table" and lib.schema == SCHEMA
        and type(lib.nextId) == "number" and lib.nextId >= 1 and lib.nextId % 1 == 0
        and type(lib.books) == "table" and type(lib.facts) == "table"
        and type(lib.people) == "table" and type(lib.reactions) == "table"
        and type(lib.guildMoments) == "table" and type(lib.unresolved) == "table"
end
Library.Valid = Valid

-- Reserve the entire write before changing any table. Never reconstruct
-- the counter from a list length, even after the last record was deleted.
local function Reserve(lib, count)
    local first = lib.nextId
    if first > MAX_ID - count then return nil end
    for id = first, first + count - 1 do
        if lib.books[id] ~= nil or lib.facts[id] ~= nil or lib.people[id] ~= nil
            or lib.guildMoments[id] ~= nil or lib.reactions[id] ~= nil
            or lib.unresolved[id] ~= nil then return nil end
    end
    lib.nextId = first + count
    return first
end

local function Name(value)
    return IsPlainText(value) and value:find("%S") ~= nil
end

local function ValidBook(id, book)
    return type(id) == "number" and id > 0 and id % 1 == 0
        and type(book) == "table" and Name(book.name) and (book.guid == nil or Name(book.guid))
        and type(book.days) == "table" and type(book.companions) == "table"
end

local function NewBook(lib, name, guid)
    local id = Reserve(lib, 1)
    if not id then return nil end
    lib.books[id] = {
        name = name, guid = guid, days = {}, companions = {}, adventures = {}, chapters = {},
    }
    return id
end

-- Historical names are evidence, not identifiers for a logged-in player.
-- Normalization can flag a conflict but cannot resolve it.
function Library.ProvisionalBook(lib, name)
    if not Valid(lib) or not Name(name) then return nil end
    local key = ns.SocialService.Key(name)
    local found
    for id, book in pairs(lib.books) do
        if not ValidBook(id, book) then return nil end
        if ns.SocialService.Key(book.name) == key then
            if found or book.guid or book.name ~= name then return nil end
            found = id
        end
    end
    return found or NewBook(lib, name)
end

-- Only a caller with independent ownership evidence may supply a confirmed
-- provisional ID. Login never supplies one. A rename keeps all references.
local function Identify(lib, guid, name, confirmed, separate)
    if not Valid(lib) or not Name(guid) or not Name(name) or ns.IsSecret(confirmed) then return nil end
    local key = ns.SocialService.Key(name)
    local found, candidate
    for id, book in pairs(lib.books) do
        if not ValidBook(id, book) then return nil end
        if book.guid == guid then
            if found then return nil end
            found = id
        elseif not separate and not book.guid and ns.SocialService.Key(book.name) == key then
            if candidate then return nil end
            candidate = id
        end
    end
    if found then
        if confirmed and confirmed ~= found then return nil end
        lib.books[found].name = name
        return found
    end
    if candidate then
        if confirmed ~= candidate or lib.books[candidate].name ~= name then return nil end
        lib.books[candidate].guid = guid
        return candidate
    end
    if confirmed then return nil end
    return NewBook(lib, name, guid)
end

function Library.Identify(lib, guid, name, confirmed)
    return Identify(lib, guid, name, confirmed, false)
end

-- Lookups never create or replace a missing, damaged or newer store.
function Library.Get()
    local db = ns.global
    if ns.demoMode or not db or db.dataVersion ~= ns.DATA_VERSION then return nil end
    if Valid(db.library) then return db.library end
end

-- Called on login and when recording is enabled again. Retry on demand if
-- the client could not supply a readable identity at the previous attempt.
function Library.CurrentBook()
    local db = ns.global
    if ns.demoMode or not db or db.dataVersion ~= ns.DATA_VERSION
        or not ns.features.ownJourney.enabled or not UnitGUID then return nil end
    local guid = UnitGUID("player")
    if not Name(guid) then return nil end
    local first, last = UnitName("player")
    if ns.IsSecret(first) or ns.IsSecret(last) then return nil end
    local name = ns.SocialService.FullName(first, last)
    if not Name(name) then return nil end

    local lib = db.library
    if lib == nil then lib = Library.New() end
    -- Unverified history must neither claim a GUID nor block new observations.
    local id = Identify(lib, guid, name, nil, true)
    if id then db.library = lib end
    return id
end

ns:On("FEATURE_STATE", function(feature)
    if feature.id == "ownJourney" and feature.enabled then Library.CurrentBook() end
end)

-- Archive only the fields produced by the personal recording path.
-- In particular, entry.id is the encounter or achievement, not a fact ID.
local fields = {
    "level", "zone", "name", "skill", "icon", "map", "instance", "id",
    "first", "firstEver", "milestone", "count", "item", "ability", "inside",
    "others", "rank", "mount",
}
Library.fields = fields

-- Participant IDs denote exact name observations, never a current roster
-- membership or a verified character. Rebuild the reverse index on demand.
local indexes = setmetatable({}, { __mode = "k" })
local participantFields = { "with", "fell" }
local function Participants(lib, entry)
    if entry.with == nil and entry.fell == nil then return {} end
    local names = indexes[lib]
    if not names then
        names = {}
        for id, person in pairs(lib.people) do
            if type(id) ~= "number" or type(person) ~= "table" or not Name(person.name)
                or names[person.name] then return nil end
            names[person.name] = id
        end
        indexes[lib] = names
    end
    local pending = {}
    for _, field in ipairs(participantFields) do
        local group = entry[field]
        if group ~= nil then
            if type(group) ~= "table" then return nil end
            local count = 0
            for i, name in pairs(group) do
                if ns.IsSecret(i) or type(i) ~= "number" or i < 1 or i % 1 ~= 0 or not Name(name) then return nil end
                count = count + 1
            end
            for i = 1, count do
                local name = group[i]
                if not name then return nil end
                if not names[name] and not pending[name] then
                    pending[#pending + 1] = name
                    pending[name] = true
                end
            end
        end
    end
    return pending, names
end

local function Attach(lib, book, fact, entry, first, pending, byName)
    for i, name in ipairs(pending) do
        lib.people[first + i - 1] = { name = name }
        byName[name] = first + i - 1
    end
    for _, field in ipairs(participantFields) do
        if entry[field] then
            fact[field] = {}
            for i, name in ipairs(entry[field]) do
                local ref = byName[name]
                book.companions[ref] = true
                fact[field][i] = ref
            end
        end
    end
end

local function Reactions(entry)
    if ns.IsSecret(entry.r) then return false end
    if entry.r == nil then return nil end
    if type(entry.r) ~= "table" then return false end
    local copy = {}
    for who, reaction in pairs(entry.r) do
        if not Name(who) or not Name(reaction) then return false end
        copy[who] = reaction
    end
    return copy
end

-- Append one already accepted personal observation. The caller decides
-- whether a source event is new. Equal timestamps never imply equal facts.
-- This primitive neither imports entries nor subscribes to the live feed.
function Library.AddFact(lib, bookId, entry)
    if not Valid(lib) or ns.IsSecret(bookId) or ns.IsSecret(entry) or type(entry) ~= "table" then return nil end
    if type(bookId) ~= "number" or bookId % 1 ~= 0 then return nil end
    local book = lib.books[bookId]
    if not ValidBook(bookId, book) then return nil end
    for _, field in ipairs({ "c", "who", "via", "demo", "k", "t", "with", "fell" }) do
        if ns.IsSecret(entry[field]) then return nil end
    end
    if entry.who ~= nil or entry.via ~= nil or entry.demo or not Name(entry.c) or entry.c ~= book.name
        or entry.k == "friendLevel" or not ns.ChronicleTextService.IsKind(entry.k)
        or type(entry.t) ~= "number" or entry.t <= 0 or entry.t % 1 ~= 0 then return nil end
    local ok, key = pcall(date, "%Y%m%d", entry.t)
    local day = ok and tonumber(key)
    if not day then return nil end
    local ids = book.days[day]
    if ids == nil then ids = {} end
    if type(ids) ~= "table" then return nil end
    local slot = #ids + 1
    while slot > 1 do
        local previous = lib.facts[ids[slot - 1]]
        if type(previous) ~= "table" or previous.book ~= bookId or type(previous.t) ~= "number" then return nil end
        if previous.t <= entry.t then break end
        slot = slot - 1
    end

    local fact = { book = bookId, k = entry.k, t = entry.t }
    if entry.k == "joined" then fact.scope = "accountOnboarding" end
    for _, field in ipairs(fields) do
        local value = entry[field]
        if ns.IsSecret(value) then return nil end
        if value ~= nil then
            if type(value) == "number" then
                if value ~= value or math.abs(value) == math.huge then return nil end
            elseif type(value) ~= "string" and type(value) ~= "boolean" then
                return nil
            end
            fact[field] = value
        end
    end
    local pending, byName = Participants(lib, entry)
    local reactions = Reactions(entry)
    if not pending or reactions == false then return nil end
    local id = Reserve(lib, 1 + #pending)
    if not id then return nil end
    Attach(lib, book, fact, entry, id + 1, pending, byName)
    lib.reactions[id] = reactions
    lib.facts[id] = fact
    table.insert(ids, slot, id)
    book.days[day] = ids
    return id
end

-- Do not infer the owner from the active character or a nearby event.
-- Keep uncertain evidence separate and never copy transport or alias data.
function Library.KeepUnresolved(lib, entry, reason, index)
    local record = { reason = reason, source = index, k = entry.k, t = entry.t }
    for _, key in ipairs({ "c", "who", "via" }) do
        if Name(entry[key]) then record[key] = entry[key] end
    end
    for _, key in ipairs(fields) do
        local value = entry[key]
        if ns.IsSecret(value) or type(value) == "table" then return nil end
        record[key] = value
    end
    for _, key in ipairs(participantFields) do
        local group = entry[key]
        if ns.IsSecret(group) then return nil end
        if group then
            record[key] = {}
            for i, name in pairs(group) do
                if not Name(name) then return nil end
                record[key][i] = name
            end
        end
    end
    local reactions = Reactions(entry)
    if reactions == false then return nil end
    local id = Reserve(lib, 1)
    if not id then return nil end
    lib.unresolved[id], lib.reactions[id] = record, reactions
    return id
end

-- An observation made in this session belongs to its feed even if the
-- client cannot provide a permanent character identity at that moment.
local sessionEntries = setmetatable({}, { __mode = "k" })

-- Only accepted personal entries reach this point. The feed can evict
-- even the newly inserted row, so archive before applying either cap.
function Library.Record(entry, now)
    if ns.demoMode or entry.demo or entry.who ~= nil or entry.via ~= nil
        or entry.k == "friendLevel" or not ns.features.ownJourney.enabled then return end
    local book = Library.CurrentBook()
    local lib = Library.Get()
    if not lib and ns.global.dataVersion == ns.DATA_VERSION and ns.global.library == nil then
        lib = Library.New()
        ns.global.library = lib
    end
    if not lib then return end
    if book and lib.books[book].name == entry.c then
        local id = Library.AddFact(lib, book, entry)
        if id then
            lib.facts[id].arrived = now
            entry.factId = id
        end
    else
        entry.factId = Library.KeepUnresolved(lib, entry, "identity")
        sessionEntries[entry] = true
    end
end

-- A verified binding can disprove a name match after character replacement.
-- Older unlinked events and provisional books retain the feed's name rules.
function Library.MatchesPlayer(entry)
    if not entry.factId or sessionEntries[entry] then return true end
    local lib = Library.Get()
    local fact = lib and lib.facts[entry.factId]
    local book = fact and lib.books[fact.book]
    if not book or fact.k ~= entry.k or fact.t ~= entry.t then return false end
    if not book.guid then return true end
    local guid = UnitGUID and UnitGUID("player")
    return Name(guid) and guid == book.guid
end

-- The death observer checks once immediately and again after a short delay.
function Library.UpdateFallen(entry)
    local lib = Library.Get()
    if not lib or not entry.factId or not entry.fell then return end
    local fact = lib.facts[entry.factId]
    if fact and fact.k == "death" and fact.t == entry.t then
        local group = { fell = entry.fell }
        local pending, names = Participants(lib, group)
        local first = pending and Reserve(lib, #pending)
        if first then Attach(lib, lib.books[fact.book], fact, group, first, pending, names) end
    elseif lib.unresolved[entry.factId] then
        lib.unresolved[entry.factId].fell = { unpack(entry.fell) }
    end
end

local function SetReaction(lib, id, who, reaction)
    local received = lib.reactions[id] or {}
    received[who] = reaction
    lib.reactions[id] = next(received) and received or nil
end

function Library.UpdateReaction(entry, who, reaction)
    local lib = Library.Get()
    local id = entry.factId
    local fact = lib and (lib.facts[id] or lib.unresolved[id])
    if fact and fact.k == entry.k and fact.t == entry.t then
        SetReaction(lib, id, who, reaction)
    end
end

-- An evicted event has no remaining feed reference. Only a verified
-- character and a unique match within its day can accept a late reaction.
-- This never recreates a card, sends an update or plays a notification.
function Library.LateReaction(when, kind, marks, who, reaction)
    local lib = Library.Get()
    if not lib or not UnitGUID or when <= 0 or when % 1 ~= 0 then return end
    local guid = UnitGUID("player")
    if not Name(guid) then return end
    local ok, key = pcall(date, "%Y%m%d", when)
    if not ok then return end
    local match
    for _, book in pairs(lib.books) do
        if book.guid == guid then
            for _, id in ipairs(book.days[tonumber(key)] or {}) do
                local fact = lib.facts[id]
                local same = fact and fact.t == when and fact.k == kind
                for field in pairs(ns.ChronicleService.MARKS) do
                    if same and marks[field] ~= nil and marks[field] ~= fact[field] then same = false end
                end
                if same then
                    if match then return end
                    match = id
                end
            end
        end
    end
    if match then
        SetReaction(lib, match, who, reaction)
        return lib.facts[match]
    end
end

-- Storage primitives for confirmed reader actions. Remove the bounded
-- source too, and only release participant names no other book references.
local function Remove(lib, bookId, factId)
    local book = lib.books[bookId]
    local removed = {}
    for day, ids in pairs(book.days) do
        for i = #ids, 1, -1 do
            local id = ids[i]
            if not factId or id == factId then
                removed[id] = true
                lib.facts[id], lib.reactions[id] = nil, nil
                table.remove(ids, i)
            end
        end
        if #ids == 0 then book.days[day] = nil end
    end
    if not next(removed) then return false end
    local entries = ns.ChronicleService.Entries()
    for i = #entries, 1, -1 do
        if removed[entries[i].factId] then table.remove(entries, i) end
    end
    if not factId or (book.anchor and removed[book.anchor.fact]) then book.anchor = nil end
    if not factId then book.chapters, book.adventures = {}, {} end
    local previous = book.companions
    book.companions = {}
    for _, ids in pairs(book.days) do
        for _, id in ipairs(ids) do
            for _, field in ipairs(participantFields) do
                for _, ref in ipairs(lib.facts[id][field] or {}) do book.companions[ref] = true end
            end
        end
    end
    for _, other in pairs(lib.books) do
        for ref in pairs(other.companions) do previous[ref] = nil end
    end
    for ref in pairs(previous) do lib.people[ref] = nil end
    indexes[lib] = nil
    ns:Fire("CHRONICLE_CHANGED")
    return true
end

function Library.DeleteFact(id)
    local lib = Library.Get()
    local fact = lib and lib.facts[id]
    if fact then return Remove(lib, fact.book, id) end
    return false
end

function Library.ResetBook(id)
    local lib = Library.Get()
    if lib and lib.books[id] then return Remove(lib, id) end
    return false
end
