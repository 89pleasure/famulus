-- Private, account-wide Chronicle storage. The existing feed owns its own
-- entries. No table in a book points into that list or depends on its order.
local _, ns = ...
local Recording = ns.ChronicleRecordingService
local Codec = ns.ChronicleFactCodecService
local Library = {}
ns.ChronicleLibraryService = Library

local SCHEMA = 2
local MAX_ID = 2 ^ 53 - 1 -- last consecutive integer in a Lua number
local IsPlainText = ns.ChatService.IsPlainText

-- Step 13 still builds the original shape. Step 14 converts it separately.
function Library.New(schema)
    schema = schema or SCHEMA
    return {
        schema = schema, nextId = 1, dictionary = schema == SCHEMA and {} or nil,
        books = {}, facts = {}, people = {}, reactions = {},
        guildMoments = {}, unresolved = {},
    }
end

local function Valid(lib)
    return type(lib) == "table" and (lib.schema == 1
        or (lib.schema == SCHEMA and type(lib.dictionary) == "table"))
        and type(lib.nextId) == "number" and lib.nextId >= 1 and lib.nextId % 1 == 0
        and type(lib.books) == "table" and type(lib.facts) == "table"
        and type(lib.people) == "table" and type(lib.reactions) == "table"
        and type(lib.guildMoments) == "table" and type(lib.unresolved) == "table"
end
Library.Valid = Valid

-- A decoded observation is a snapshot. Mutating it cannot alter the save.
function Library.ReadFact(lib, id)
    local row = lib.facts[id]
    if lib.schema == 1 then return row end
    return Codec.Decode(lib.dictionary, row)
end

-- The timestamp prefix lets day and reaction lookups skip unrelated facts.
function Library.Time(lib, id)
    local row = lib.facts[id]
    if lib.schema == 1 then return row and row.t end
    if type(row) == "string" then return tonumber(row:match("^(%d+),")) end
end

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
    if Valid(db.library) and db.library.schema == SCHEMA then return db.library end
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
    if not Valid(lib) or lib.schema ~= SCHEMA then return nil end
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

-- Never promote historical names to GUIDs. A rename retains both labels
-- under separate references with the same verified GUID.
local indexes = setmetatable({}, { __mode = "k" })
local participantFields = { "with", "fell" }
local function PersonKey(name, guid)
    return guid and (guid .. "\0" .. name) or name
end
local function Participants(lib, entry, group)
    if entry.with == nil and entry.fell == nil and not group then return {} end
    local names = indexes[lib]
    if not names then
        names = {}
        for id, person in pairs(lib.people) do
            if type(id) ~= "number" or type(person) ~= "table" or not Name(person.name)
                or (person.guid ~= nil and not Name(person.guid)) then return nil end
            local key = PersonKey(person.name, person.guid)
            if names[key] then return nil end
            names[key] = id
        end
        indexes[lib] = names
    end
    local pending = {}
    local function Include(name, guid)
        local key = PersonKey(name, guid)
        if not names[key] and not pending[key] then
            pending[#pending + 1] = { name = name, guid = guid }
            pending[key] = true
        end
    end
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
                Include(name)
            end
        end
    end
    if group then
        for _, member in ipairs(group.roster) do
            if not Name(member.name) or not Name(member.guid) then return nil end
            Include(member.name, member.guid)
        end
    end
    return pending, names
end

local function Attach(lib, book, fact, entry, first, pending, byName, group)
    for i, person in ipairs(pending) do
        lib.people[first + i - 1] = person
        byName[PersonKey(person.name, person.guid)] = first + i - 1
    end
    if group then
        fact.scope, fact.partial, fact.roster = group.scope, group.partial or nil, {}
        for i, member in ipairs(group.roster) do
            local ref = byName[PersonKey(member.name, member.guid)]
            book.companions[ref] = true
            fact.roster[i] = { ref = ref, online = member.online, place = member.place, visible = member.visible }
        end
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

-- Append one personal observation. Live sources check for echoes using
-- game identifiers. Historical imports preserve even identical rows.
function Library.AddFact(lib, bookId, entry, source, now, group, context)
    if not Valid(lib) or ns.IsSecret(bookId) or ns.IsSecret(entry) or type(entry) ~= "table" then return nil end
    if type(bookId) ~= "number" or bookId % 1 ~= 0 then return nil end
    local book = lib.books[bookId]
    if not ValidBook(bookId, book) then return nil end
    for _, field in ipairs({ "c", "who", "via", "demo", "k", "t", "with", "fell" }) do
        if ns.IsSecret(entry[field]) then return nil end
    end
    local signal = Recording.signals[entry.k]
    if entry.who ~= nil or entry.via ~= nil or entry.demo or not Name(entry.c) or entry.c ~= book.name
        or not (Recording.marks[entry.k] or (signal and book.guid and Name(source)
            and (signal == source or signal == true)))
        or type(entry.t) ~= "number" or entry.t <= 0 or entry.t % 1 ~= 0 then return nil end
    local ok, key = pcall(date, "%Y%m%d", entry.t)
    local day = ok and tonumber(key)
    if not day then return nil end
    local ids = book.days[day]
    if ids == nil then ids = {} end
    if type(ids) ~= "table" then return nil end
    local slot = #ids + 1
    while slot > 1 do
        local previous = Library.ReadFact(lib, ids[slot - 1])
        if type(previous) ~= "table" or previous.book ~= bookId or type(previous.t) ~= "number" then return nil end
        if previous.t <= entry.t then break end
        slot = slot - 1
    end

    local fact = { book = bookId, k = entry.k, t = entry.t }
    if context then
        if ns.IsSecret(context.instanceType) or ns.IsSecret(context.success) or ns.IsSecret(context.distinct)
            or (context.instanceType ~= nil and context.instanceType ~= "party" and context.instanceType ~= "raid")
            or (context.success ~= nil and type(context.success) ~= "boolean") then return nil end
        for _, key in ipairs({ "map", "difficulty", "size" }) do
            local value = context[key]
            if ns.IsSecret(value) or (value ~= nil and (type(value) ~= "number" or value < 0 or value % 1 ~= 0)) then
                return nil
            end
        end
        fact.instanceType, fact.map = context.instanceType, context.map
        fact.difficulty, fact.size, fact.success = context.difficulty, context.size, context.success
    end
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
    -- Legacy final-boss cards may use the zone as their display label.
    -- A zone alone does not establish that the player was inside.
    if context and entry.k == "boss" and not fact.instanceType then fact.instance = nil end
    -- Signal handlers suppress repeated notifications. Distinct changes
    -- can legitimately return to the same state within a single second.
    if signal then
        if ns.IsSecret(entry.guild) or (entry.guild ~= nil and entry.guild ~= false
            and not Name(entry.guild)) then return nil end
        if entry.k == "guild" and entry.guild == nil then return nil end
        fact.guild = entry.guild
    elseif source and not (context and context.distinct) then
        for i = slot - 1, 1, -1 do
            if Library.Time(lib, ids[i]) ~= entry.t then break end
            local previous = Library.ReadFact(lib, ids[i])
            if not previous then return nil end
            if previous.k == fact.k and Recording.SameEvent(previous, fact) then return nil end
        end
    end
    if source then
        fact.source, fact.private = source, true
        if group then fact.place = group.place else fact.place = ns.ZoneKey() end
    end
    fact.arrived = now
    local pending, byName = Participants(lib, entry, group)
    local reactions = Reactions(entry)
    if not pending or reactions == false then return nil end
    local id = Reserve(lib, 1 + #pending)
    if not id then return nil end
    Attach(lib, book, fact, entry, id + 1, pending, byName, group)
    lib.reactions[id] = reactions
    if lib.schema == 1 then
        lib.facts[id] = fact
    else
        lib.facts[id] = assert(Codec.Encode(lib.dictionary, fact))
    end
    table.insert(ids, slot, id)
    book.days[day] = ids
    return id, fact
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

-- A live observation starts private. Legacy callers already accepted by
-- the bounded feed have no source and keep their original behaviour.
function Library.Record(entry, now, source, context)
    if ns.demoMode or entry.demo or entry.who ~= nil or entry.via ~= nil
        or entry.k == "friendLevel" or not ns.features.ownJourney.enabled then return end
    local book = Library.CurrentBook()
    local lib = Library.Get()
    if not lib and ns.global.dataVersion == ns.DATA_VERSION and ns.global.library == nil then
        lib = Library.New()
        ns.global.library = lib
    end
    if not lib then return end
    if source and book then entry.c = lib.books[book].name end
    if book and lib.books[book].name == entry.c then
        local group = source and entry.t == now and ns.ChroniclePresenceService.ForEvent(entry.k)
        local id, fact = Library.AddFact(lib, book, entry, source, now, group, context)
        entry.factId = id
        return fact
    end
    entry.factId = Library.KeepUnresolved(lib, entry, "identity")
    sessionEntries[entry] = true
    local fact = lib.unresolved[entry.factId]
    if fact then
        fact.arrived = now
        if source then
            fact.source, fact.place, fact.private = source, ns.ZoneKey(), true
        end
    end
    return fact
end

-- The encounter can report success before or after feed publication.
-- Keep the original time, source, party and location either way.
function Library.ConfirmBoss(id, book, result)
    local lib = Library.Get()
    local fact = lib and Library.ReadFact(lib, id)
    if not fact or fact.k ~= "boss" or fact.book ~= book or fact.id ~= result.id then return end
    fact.difficulty, fact.size, fact.success = result.difficulty, result.size, true
    lib.facts[id] = assert(Codec.Encode(lib.dictionary, fact))
end

-- Publish only after the updated observation is durable. A pending
-- notification cannot recreate a deleted record or change its identity.
function Library.Publish(entry, details)
    local lib = Library.Get()
    local id = entry.factId
    if not lib or not id or Recording.signals[entry.k] then return false end
    local fact = Library.ReadFact(lib, id) or lib.unresolved[id]
    if not fact or not fact.private or fact.k ~= entry.k or fact.t ~= entry.t then return false end
    if details and fact.k == "boss" then
        fact.name, fact.killCount, fact.statisticAt = details.name, details.killCount, details.statisticAt
    end
    fact.private = nil
    if lib.facts[id] then
        local row = Codec.Encode(lib.dictionary, fact)
        if not row then return false end
        lib.facts[id] = row
    end
    return true
end

-- A verified binding can disprove a name match after character replacement.
-- Older unlinked events and provisional books retain the feed's name rules.
function Library.MatchesPlayer(entry)
    if not entry.factId or sessionEntries[entry] then return true end
    local lib = Library.Get()
    if not lib then return false end
    local t, owner, kind = Codec.Header(lib.dictionary, lib.facts[entry.factId])
    local book = owner and lib.books[owner]
    if not book or kind ~= entry.k or t ~= entry.t then return false end
    if not book.guid then return true end
    local guid = UnitGUID and UnitGUID("player")
    return Name(guid) and guid == book.guid
end

-- The death observer checks once immediately and again after a short delay.
function Library.UpdateFallen(entry)
    local lib = Library.Get()
    if not lib or not entry.factId or not entry.fell then return end
    local fact = Library.ReadFact(lib, entry.factId)
    if fact and fact.k == "death" and fact.t == entry.t then
        local group = { fell = entry.fell }
        local pending, names = Participants(lib, group)
        local first = pending and Reserve(lib, #pending)
        if first then
            Attach(lib, lib.books[fact.book], fact, group, first, pending, names)
            lib.facts[entry.factId] = assert(Codec.Encode(lib.dictionary, fact))
        end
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
    local fact = lib and (Library.ReadFact(lib, id) or lib.unresolved[id])
    if fact and fact.k == entry.k and fact.t == entry.t then
        SetReaction(lib, id, who, reaction)
    end
end

-- Return false for ambiguous evidence, nil for no archived candidate.
local function ReactionTarget(when, kind, marks)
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
                local fact = Library.Time(lib, id) == when and Library.ReadFact(lib, id)
                if fact and not fact.private and Recording.Matches(fact, when, kind, marks) then
                    if match then return false end
                    match = id
                end
            end
        end
    end
    return match
end

-- Check live matches against the whole day in case a second candidate
-- left the feed. A uniquely matched evicted fact receives reactions silently.
function Library.LateReaction(when, kind, marks, who, reaction, live)
    local id = ReactionTarget(when, kind, marks)
    if id == false or (id and live and id ~= live.factId) then return nil end
    if live then return live end
    if id then
        local lib = Library.Get()
        SetReaction(lib, id, who, reaction)
        return Library.ReadFact(lib, id)
    end
end

-- Explicit Campfire cleanup reaches every verified reference, even after
-- renames. Never assign an older name-only observation to a GUID.
function Library.ForgetFellows(gone)
    local lib = Library.Get()
    if not lib then return ns.demoMode or not ns.global or ns.global.library == nil end
    local refs = {}
    for ref, person in pairs(lib.people) do
        if person.guid and gone[person.guid] then refs[ref] = true end
    end
    if not next(refs) then return true end
    -- Encoding a shortened roster can intern a new string. Keep even
    -- those additions private until every affected row is readable.
    local updates, dictionary = {}, {}
    for key, text in pairs(lib.dictionary) do dictionary[key] = text end
    for id, row in pairs(lib.facts) do
        if Codec.HasRoster(row) then
            local fact = Library.ReadFact(lib, id)
            if not fact or not fact.roster then return false end
            local roster = fact.roster
            local count = #roster
            for i = count, 1, -1 do
                if refs[roster[i].ref] then table.remove(roster, i) end
            end
            if count ~= #roster then
                fact.partial = true
                updates[id] = Codec.Encode(dictionary, fact)
                if not updates[id] then return false end
            end
        elseif not Codec.Header(lib.dictionary, row) then
            return false
        end
    end
    lib.dictionary = dictionary
    for id, row in pairs(updates) do lib.facts[id] = row end
    for ref in pairs(refs) do
        lib.people[ref] = nil
        for _, book in pairs(lib.books) do book.companions[ref] = nil end
    end
    indexes[lib] = nil
    ns.ChroniclePresenceService.Forget(gone)
    Codec.Prune(lib)
    return true
end

-- Storage primitives for confirmed reader actions. Remove the bounded
-- source too, and only release participant names no other book references.
local function Remove(lib, bookId, factId)
    local book = lib.books[bookId]
    if not ValidBook(bookId, book) then return false end
    -- If another row is unreadable, its participants may still be needed.
    -- Resolve survivors before removing any evidence or feed links.
    local companions, removed, used = {}, {}
    if factId then
        local indexed, day, slot = {}
        for key, ids in pairs(book.days) do
            if type(ids) ~= "table" then return false end
            for i, id in ipairs(ids) do
                if type(id) ~= "number" or indexed[id] or not lib.facts[id] then return false end
                if id == factId then day, slot = key, i end
                indexed[id] = true
            end
        end
        if not slot then return false end
        indexed[factId] = nil
        used, companions = Codec.Survivors(lib, bookId, indexed, factId)
        if not used then return false end
        removed[factId] = true
        lib.facts[factId], lib.reactions[factId] = nil, nil
        table.remove(book.days[day], slot)
        if #book.days[day] == 0 then book.days[day] = nil end
    else
        for day, ids in pairs(book.days) do
            for i = #ids, 1, -1 do
                local id = ids[i]
                removed[id] = true
                lib.facts[id], lib.reactions[id], ids[i] = nil, nil, nil
            end
            book.days[day] = nil
        end
    end
    if not next(removed) then return false end
    Codec.Prune(lib, used)
    local entries = ns.ChronicleService.Entries()
    for i = #entries, 1, -1 do
        if removed[entries[i].factId] then table.remove(entries, i) end
    end
    if not factId or (book.anchor and removed[book.anchor.fact]) then book.anchor = nil end
    if not factId then book.chapters, book.adventures = {}, {} end
    local previous = book.companions
    book.companions = companions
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
    local fact = lib and Library.ReadFact(lib, id)
    if fact then return Remove(lib, fact.book, id) end
    return false
end

function Library.ResetBook(id)
    local lib = Library.Get()
    if lib and lib.books[id] then return Remove(lib, id) end
    return false
end
