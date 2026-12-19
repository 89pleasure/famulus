-- Build genuine schema 1 observations, then exercise account step 14.
return function(check, login, copy)
    local guid = "Player-1-ADA"
    local service, ns = login({ seen = true, welcome = true }, guid, "Ada")
    local old = service.New(1)
    local a = service.Identify(old, guid, "Ada")
    local b = service.ProvisionalBook(old, "Former")
    local at = time() - 300
    local name = "Málaga, 東京 @42.5 | %\n\"#\""
    local first = service.AddFact(old, a, {
        k = "boss", c = "Ada", t = at, name = name, with = { "Bea", "Cai" }, fell = {},
        zone = "Old place", instance = "", map = 36, id = 2747, first = 1, firstEver = false,
        level = 60, inside = true, r = { Bea = "strong" },
    })
    local fact = old.facts[first]
    fact.source, fact.place, fact.arrived = "ENCOUNTER_END", "i36", at
    fact.killCount, fact.statisticAt = 0, at + 2
    local second = service.AddFact(old, a, {
        k = "boss", c = "Ada", t = at, name = name, with = { "Cai", "Bea" },
        fell = { "Cai" }, id = 42, zone = "Shared", icon = "123", others = 2,
    })
    old.facts[second].arrived = at + 7
    local third = service.AddFact(old, b, {
        k = "joined", c = "Former", t = at, zone = "Shared", with = { "Bea", "Cai" },
    })
    old.facts[third].historical = true
    local hidden = service.AddFact(old, a, { k = "skill", c = "Ada", t = at + 1,
        skill = 186, rank = 75, icon = 88, ability = "test", milestone = "001", count = 0.125,
        mount = 123, item = 987, name = "Private" })
    old.facts[hidden].private = true
    old.books[a].anchor = { fact = second }
    old.accountHistory = { fellows = {}, groups = {} }
    local unknown = service.KeepUnresolved(old, { k = "death", t = at, with = { "Bea" } }, "missing", 3)
    old.import = { done = true, personal = 4 }
    local feed = { entries = { { t = at, c = "Ada", k = "boss", id = 2747, factId = first } } }
    local db = { dataVersion = 13, seen = true, library = old, chronicle = feed,
        profile = { ownJourney = { enabled = false }, sharing = { enabled = false } } }
    local function equal(left, right)
        if left == right then return true end
        if type(left) ~= "table" or type(right) ~= "table" then return false end
        for key, value in pairs(left) do if not equal(value, right[key]) then return false end end
        for key in pairs(right) do if left[key] == nil then return false end end
        return true
    end

    local original = copy(db)
    fact.unrecognized = "must survive"
    ns.MigrateSaved(db, "account")
    check(db.dataVersion == 13 and db.library == old and not old.dictionary and db.chronicle == feed
        and fact.unrecognized == "must survive", "unsupported fields prevent conversion without editing the original")
    fact.unrecognized = nil
    local codec = ns.ChronicleFactCodecService
    local decode = codec.Decode
    codec.Decode = function(dict, row)
        local restored = decode(dict, row)
        if restored.id == 2747 then restored.firstEver = nil end
        return restored
    end
    ns.MigrateSaved(db, "account")
    codec.Decode = decode
    check(equal(db, original) and db.library == old, "a missing false value fails verification before publication")
    ns.MigrateSaved(db, "account")
    local lib = db.library
    check(db.dataVersion == 14 and lib.schema == 2 and lib ~= old and lib.books == old.books
        and lib.nextId == old.nextId and lib.people == old.people and lib.reactions == old.reactions
        and lib.accountHistory == old.accountHistory and lib.unresolved[unknown] == old.unresolved[unknown]
        and lib.import == old.import and db.chronicle == feed and db.profile.ownJourney.enabled == false,
        "retry replaces only the facts and format, with stable ownership and references even while disabled")
    local occurrences = 0
    for _, text in pairs(lib.dictionary) do if text == name then occurrences = occurrences + 1 end end
    check(occurrences == 1, "arbitrary repeated text is stored once")
    for id, source in pairs(original.library.facts) do
        check(type(lib.facts[id]) == "string" and equal(source, service.ReadFact(lib, id))
            and service.Time(lib, id) == source.t, "every field survives, including ordered participants and missing arrival")
    end
    local sample = service.ReadFact(lib, first)
    sample.with[1], sample.name = 0, "edit"
    check(equal(fact, service.ReadFact(lib, first)), "decoded lists and facts are detached")
    check(not decode({}, lib.facts[first]) and not decode(lib.dictionary, lib.facts[first] .. ",?5")
        and not decode(lib.dictionary, "broken"), "missing dictionary entries and malformed rows fail closed")
    local snapshot = copy(db)
    service, ns = login(copy(db), guid, "Ada")
    lib = service.Get()
    check(equal(lib, snapshot.library) and equal(fact, service.ReadFact(lib, first)) and not service.CurrentBook(),
        "a reload does not migrate twice or require recording to be on")
    local row = lib.facts[second]
    lib.facts[second] = "broken"
    local damaged = copy(lib)
    check(not service.DeleteFact(first) and equal(damaged, lib),
        "unreadable survivors prevent partial deletion")
    local interrupted = { dataVersion = 13, library = lib }
    ns.MigrateSaved(interrupted, "account")
    check(interrupted.dataVersion == 13 and equal(damaged, lib),
        "an incomplete upgrade cannot bypass validation by setting the schema")
    local roster = assert(row:match(",w(@%d+)"))
    for _, invalid in ipairs({ row .. ",?5", row .. ",d42", row .. ",G" .. roster,
        row .. ",b@99999", row .. ",g-,g+", row .. ",G+", lib.facts[third] }) do
        lib.facts[second] = invalid
        local before = copy(FamulusDB)
        check(not service.DeleteFact(first) and equal(before, FamulusDB),
            "malformed fields, duplicate tags and foreign survivors prevent deletion")
    end
    lib.facts[second] = row
    local shared = assert(service.ReadFact(lib, first)).with[1]
    local person = lib.people[shared]
    lib.people[shared] = nil
    local missing = copy(lib)
    check(not service.DeleteFact(first) and equal(missing, lib), "missing survivor names prevent deletion")
    lib.people[shared] = person
    local day = lib.books[a].days[tonumber(date("%Y%m%d", at))]
    local savedId = table.remove(day, 2)
    local orphaned = copy(FamulusDB)
    check(savedId == second and not service.DeleteFact(first) and equal(orphaned, FamulusDB),
        "unindexed observations block deletion before references can be lost")
    table.insert(day, 2, savedId)
    check(service.DeleteFact(first) and equal(old.facts[second], service.ReadFact(lib, second))
        and not lib.reactions[first], "deleting one same-second event keeps the shared dictionary usable")
    check(lib.people[shared] and equal(old.facts[third], service.ReadFact(lib, third)),
        "deletion preserves the ordered list used only by the other book")
    check(service.ResetBook(a) and equal(old.facts[third], service.ReadFact(lib, third))
        and not lib.books[a].anchor and lib.unresolved[unknown], "reset preserves a different book and unresolved evidence")
    local leaked = false
    for _, text in pairs(lib.dictionary) do
        if text == "Private" or text == name or text == "Old place" then leaked = true end
    end
    check(not leaked, "deleting the last reference releases dictionary strings")
    local new = service.AddFact(lib, b, { k = "item", c = "Former", t = at + 3, name = "New", item = 19 })
    check(new and service.ReadFact(lib, new).name == "New" and equal(old.facts[third], service.ReadFact(lib, third)),
        "new writes after pruning never overwrite a surviving reference")
end
