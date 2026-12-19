-- Run against isolated clients, including a reload with no shared
-- Lua table references. Only synthetic history is used here.
return function(check)
    local function copy(value)
        if type(value) ~= "table" then return value end
        local result = {}
        for k, v in pairs(value) do result[k] = copy(v) end
        return result
    end

    local function login(db, guid, name, options)
        local mock = dofile("tests/wowmock.lua")
        options = options or {}
        mock.state = {
            units = { player = { name = name, surname = options.surname } },
            playerGUID = options.secret and mock.SECRET or guid, level = 17, zone = "Westfall",
        }
        FamulusDB, FamulusCharDB = db, { demoNext = options.demo }
        local ns = mock.LoadAddon("Famulus", "Famulus")
        mock.Fire("ADDON_LOADED", "Famulus")
        local before = db.library
        mock.Fire("PLAYER_LOGIN")
        check(not mock.errors, table.concat(mock.errors or {}, "\n"))
        return ns.ChronicleLibraryService, ns, mock, before
    end

    local now = os.time()
    local old = { t = now - 60, k = "level", level = 16, c = "Ada Oak", r = { Friend = "cheer" } }
    local db = { seen = true, welcome = true, dataVersion = 13, chronicle = { entries = { old } } }
    local guid = "Player-1-ONE"
    local service, ns, mock, before = login(db, guid, "Ada", { surname = "Oak" })
    local lib = service.Get()
    check(lib and lib.nextId == 2 and next(lib.books), "activation binds the player before the first lookup")
    local a = service.CurrentBook()
    check(before == nil and lib and db.library == lib and lib.books[a].name == "Ada Oak",
        "the account library first opens for the logged-in character")
    check(lib.books[a].guid == guid and service.CurrentBook() == a and lib.nextId == 2,
        "reading the active book never allocates a second identity")
    check(not ns.character.library and not db.profile.library and not next(lib.facts)
        and db.chronicle.entries[1] == old and old.r.Friend == "cheer",
        "the library is independent of profiles and leaves existing history in place")
    local original = { c = "Ada Oak", k = "boss", id = 42, t = now, name = "Test boss",
        with = { "Bea", "Cai" }, fell = { "Bea" }, firstEver = 1, tag = "Private#0000",
        heard = { Bea = true }, alias = "Private", unread = true }
    local one = service.AddFact(lib, a, original)
    local first = service.ReadFact(lib, one)
    local bea = first.with[1]
    check(one ~= a and first.id == 42 and first.firstEver == 1 and first.book == a and first.name == "Test boss",
        "the local fact ID is distinct from the original boss ID")
    check(not first.alias and not first.tag and not first.heard and not first.unread and not original.book,
        "private display and transport fields stay out of the archived event and vice versa")
    original.with[1], original.name = "Changed", "Edited"
    check(first.name == "Test boss" and first.fell[1] == bea and lib.people[bea].name == "Bea"
        and lib.books[a].companions[bea], "participant evidence is detached and shared by reference")
    local two = service.AddFact(lib, a, { c = "Ada Oak", k = "milestone", t = now, milestone = "one" })
    local three = service.AddFact(lib, a, { c = "Ada Oak", k = "milestone", t = now, milestone = "two" })
    local day = tonumber(date("%Y%m%d", now))
    local ids = lib.books[a].days[day]
    check(one < two and two < three and ids[1] == one and ids[2] == two and ids[3] == three,
        "three same-second observations including two milestones stay distinct")
    local noon = date("*t", now)
    noon.hour, noon.min, noon.sec = 12, 0, 0
    local earlier = time(noon) - 86400
    local lateDay = tonumber(date("%Y%m%d", earlier))
    local late1 = service.AddFact(lib, a, { c = "Ada Oak", k = "death", t = earlier, with = { "Bea" } })
    local late2 = service.AddFact(lib, a, { c = "Ada Oak", k = "level", level = 5, t = earlier - 8 })
    local list = lib.books[a].days[lateDay]
    check(list[1] == late2 and list[2] == late1 and late2 > late1 and late1 > three and service.ReadFact(lib, late1).with[1] == bea,
        "late arrivals change chronological order without renumbering or losing companions")
    local nextId = lib.nextId
    for _, changes in ipairs({
        { via = "Relay" }, { who = "Other" }, { demo = true }, { k = "friendLevel" },
        { k = "bogus" }, { t = 0 }, { t = 0 / 0 }, { c = "Another" }, { name = mock.SECRET },
        { with = { "New", mock.SECRET } }, { fell = { [2] = "New" } }, { t = mock.SECRET },
        { who = mock.SECRET }, { zone = {} }, { rank = math.huge }, { id = 0 / 0 },
    }) do
        local entry = { c = "Ada Oak", k = "level", level = 2, t = now }
        for k, v in pairs(changes) do entry[k] = v end
        check(not service.AddFact(lib, a, entry) and lib.nextId == nextId and #ids == 3,
            "invalid, foreign or restricted data cannot consume an ID or append a reference")
    end
    check(not service.AddFact(lib, 999, old) and not service.AddFact(lib, a, mock.SECRET)
        and not service.Identify(lib, mock.SECRET, "Other") and lib.nextId == nextId,
        "unknown books and unavailable identities are refused")
    local detached = service.New()
    local past = service.ProvisionalBook(detached, "Former Name")
    check(past and service.ProvisionalBook(detached, "Former Name") == past
        and not service.ProvisionalBook(detached, "Former-Name") and not detached.books[past].guid,
        "a repeated historical spelling resolves, a normalized collision stays unassigned")
    local pastEvent = service.AddFact(detached, past, { c = "Former Name", k = "joined", t = now })
    check(service.ReadFact(detached, pastEvent).scope == "accountOnboarding" and lib.nextId == nextId,
        "detached candidates distinguish joining Famulus from joining a guild")
    check(not service.Identify(detached, guid, "Former Name")
        and not service.Identify(detached, guid, "Different", past)
        and not service.Identify(detached, guid, "Former Name", 77) and not detached.books[past].guid,
        "a login or mismatched confirmation cannot claim a provisional book")
    check(service.Identify(detached, guid, "Former Name", past) == past
        and detached.books[past].guid == guid and service.ReadFact(detached, pastEvent).book == past,
        "independent confirmation retains the provisional ID and its facts")
    check(not service.ProvisionalBook(detached, "Former Name"),
        "an unverified historical observation cannot claim a verified book")
    lib.books[a].anchor = { fact = one }
    db = copy(db)
    local again = login(db, guid, "Renamed")
    lib = again.Get()
    check(again.CurrentBook() == a and lib.books[a].name == "Renamed" and lib.nextId == nextId
        and lib.books[a].anchor.fact == one and service.ReadFact(lib, one).id == 42,
        "reload and rename preserve the original book, anchor, counter and observations")
    local second = login(db, "Player-1-TWO", "Renamed")
    local b = second.CurrentBook()
    check(b == nextId and b ~= a and not lib.books[b].anchor and lib.books[a].guid == guid,
        "characters with the same name and different GUIDs have separate books")
    local later = second.AddFact(lib, b, { c = "Renamed", k = "death", t = now, with = { "Bea" } })
    check(later > b and service.ReadFact(lib, later).with[1] == bea and lib.books[b].days[day][1] == later
        and #lib.books[a].days[day] == 3, "participant lookup survives reload and each book has its own day")
    lib.facts[later], lib.books[b].days[day] = nil, nil
    local after = second.AddFact(lib, b, { c = "Renamed", k = "level", level = 17, t = now })
    check(after > later and not lib.facts[later], "deleting the last fact never releases its number")
    local malformed = copy(lib)
    malformed.nextId = a
    check(not second.AddFact(malformed, b, { c = "Renamed", k = "level", t = now })
        and malformed.nextId == a, "a damaged counter cannot overwrite an existing ID")
    malformed = copy(lib)
    local blocked = malformed.nextId
    malformed.people[blocked + 1] = { name = "Conflict" }
    check(not second.AddFact(malformed, b, { c = "Renamed", k = "death", t = now, with = { "New" } })
        and malformed.nextId == blocked and not malformed.facts[blocked]
        and malformed.people[blocked + 1].name == "Conflict", "reserve all IDs before writing any part of an event")
    malformed = copy(lib)
    malformed.books[b].guid = guid
    check(not second.Identify(malformed, guid, "Unknown") and malformed.books[a].name == "Renamed",
        "conflicting bindings are left untouched")

    local previous = lib.nextId
    local hidden, _, player = login(db, guid, "Renamed", { secret = true })
    check(not hidden.CurrentBook() and lib.nextId == previous, "a restricted GUID never falls back to the name")
    local unitGUID = UnitGUID
    UnitGUID = function() return nil end
    check(not hidden.CurrentBook() and lib.nextId == previous, "a missing GUID leaves the book unresolved")
    UnitGUID = unitGUID
    player.state.playerGUID = guid
    player.state.units.player.surname = player.SECRET
    check(not hidden.CurrentBook() and lib.nextId == previous, "a restricted surname cannot replace a full name")
    player.state.units.player.surname = nil
    check(hidden.CurrentBook() == a and lib.nextId == previous, "identity becomes available without a second book")
    local disabled = { seen = true, profile = { ownJourney = { enabled = false } } }
    local stopped = login(disabled, guid, "Ada")
    check(not disabled.library and not stopped.CurrentBook(), "opting out of recording creates no library")
    local inactive = { seen = true, profile = { categories = { chronicle = false } } }
    local off, owner = login(inactive, guid, "Ada")
    check(not off.CurrentBook() and not inactive.library, "disabled Chronicle creates no book")
    owner:SetOption("categories", "chronicle", true)
    check(off.CurrentBook() and inactive.library, "enabling recording resolves the player without a reload")
    local demo = login(db, guid, "Ada", { demo = true })
    check(not demo.Get() and not demo.CurrentBook() and lib.nextId == previous, "isolated demo cannot bind real books")
    for _, invalid in ipairs({ { schema = 55 }, { schema = 1, nextId = 0 }, false }) do
        local bad = { seen = true, library = invalid }
        local closed = login(bad, guid, "Ada")
        check(not closed.Get() and not closed.CurrentBook() and bad.library == invalid,
            "incompatible libraries are never silently replaced")
    end
    local future = { dataVersion = ns.DATA_VERSION + 1, seen = true }
    local unknown = login(future, guid, "Ada")
    check(not unknown.Get() and not future.library, "never add a library to a future saved file")

    dofile("tests/chronicle_migration.lua")(check, login, copy)
    dofile("tests/chronicle_recording.lua")(check, login, copy)
    dofile("tests/chronicle_compact.lua")(check, login, copy)
    dofile("tests/chronicle_progress.lua")(check, login, copy)
    dofile("tests/chronicle_presence.lua")(check, login, copy)
    dofile("tests/chronicle_instances.lua")(check, login, copy)
    dofile("tests/chronicle_adventures.lua")(check, login, copy)
    dofile("tests/chronicle_relationships.lua")(check, login, copy)
    dofile("tests/chronicle_daily.lua")(check, login, copy)
    dofile("tests/chronicle_acceptance.lua")(check, login, copy)
end
