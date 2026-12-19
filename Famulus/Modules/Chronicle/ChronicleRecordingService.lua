-- Personal observations have their own vocabulary. A kind can be recorded
-- without a card, a translation, a sharing packet or a chapter rule.
local _, ns = ...
local Recording = {}
ns.ChronicleRecordingService = Recording

-- Only game fields already public on the corresponding event can identify
-- it in a reaction. Local fact IDs, source and place keys stay private.
local marks = {
    boss = { id = "n" }, achievement = { id = "n" }, instance = { map = "n" },
    level = { level = "n" }, mount = { mount = "n" }, item = { item = "n" },
    profession = { skill = "n" }, skill = { skill = "n", rank = "n" },
    ability = { ability = "s" }, milestone = { milestone = "s" },
    pvpRank = { rank = "n" }, death = {}, joined = {}, zone = { zone = "s" },
}
Recording.marks = marks

-- Private signals have no feed kind, reaction marks or sharing packet.
-- Only a verified book can receive them. A reload is not a departure.
local signals = {
    login = "PLAYER_ENTERING_WORLD", reload = "PLAYER_ENTERING_WORLD",
    logout = "PLAYER_LOGOUT", guild = "PLAYER_GUILD_UPDATE", group = true,
    visit = true, exit = true, instanceSeen = true, encounterStart = true, encounterEnd = true,
}
Recording.signals = signals

function Recording.Observe(kind, guild)
    local library = ns.ChronicleLibraryService
    local book = library.CurrentBook()
    if not book or type(signals[kind]) ~= "string" then return end
    local lib, now = library.Get(), time()
    local entry = { k = kind, t = now, c = lib.books[book].name, guild = guild }
    if kind == "login" or kind == "reload" then
        entry.level = ns.PlayerLevel()
    end
    local group = ns.ChroniclePresenceService.ForEvent(kind)
    return library.AddFact(lib, book, entry, signals[kind], now, group)
end

local reserved = { "who", "via", "demo", "c", "t", "factId" }
-- Private observations use the same book, ID allocator and day index as
-- personal events. They never enter the feed or claim an unverified owner.
function Recording.Evidence(kind, values, source)
    if signals[kind] ~= true or kind == "group" then return end
    local library = ns.ChronicleLibraryService
    local book = library.CurrentBook()
    if not book then return end
    local lib, now = library.Get(), time()
    local entry = { k = kind, t = now, c = lib.books[book].name, instance = values.instance,
        id = values.id, name = values.name, map = values.map }
    return library.AddFact(lib, book, entry, source, now, ns.ChroniclePresenceService.ForEvent(kind), values)
end

local empty = {}

-- The caller has already matched owner, second and kind.
function Recording.SameEvent(a, b)
    for field in pairs(marks[a.k] or empty) do
        if a[field] ~= b[field] then return false end
    end
    return true
end

-- Older peers may send fewer marks. Accept a partial match only when
-- the receiver finds a single candidate across the feed and archive.
function Recording.Matches(entry, when, kind, supplied)
    if entry.t ~= when or entry.k ~= kind then return false end
    for field in pairs(marks[kind] or empty) do
        if supplied[field] ~= nil and entry[field] ~= supplied[field] then return false end
    end
    return true
end

-- Called synchronously by the observer. Only the feed adapter may publish
-- the returned entry. Holding it for enrichment never delays the archive.
function Recording.Capture(kind, values, source, observedAt, context)
    if ns.demoMode or not ns.features.ownJourney.enabled or ns.IsSecret(kind) or not marks[kind]
        or not ns.ChatService.IsPlainText(source) or ns.IsSecret(values) or type(values) ~= "table" then return end
    local now = time()
    if ns.IsSecret(observedAt) or (observedAt ~= nil and (type(observedAt) ~= "number"
        or observedAt <= 0 or observedAt > now or observedAt % 1 ~= 0)) then return end
    for _, key in ipairs(reserved) do
        if ns.IsSecret(values[key]) or values[key] ~= nil then return end
    end
    local library = ns.ChronicleLibraryService
    local entry = { k = kind, t = observedAt or now, c = ns.ChronicleService.Character() }
    for _, key in ipairs(library.fields) do
        local value = values[key]
        if not ns.IsSecret(value) and value ~= "" then entry[key] = value end
    end
    if not ns.IsSecret(values.with) then entry.with = values.with end
    local fact = library.Record(entry, now, source, context)
    if fact then return entry, fact end
end

-- The current journey observers also have an existing feed presentation.
function Recording.Add(kind, values, source, context)
    local entry = Recording.Capture(kind, values, source, nil, context)
    if entry then ns.ChronicleService.Publish(entry, nil, context and context.distinct) end
    return entry
end
