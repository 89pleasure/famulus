-- End-to-end acceptance across account upgrade, live observers, the feed,
-- on-demand readers, character changes and explicit removal. Synthetic only.
return function(check, login, copy)
    local monday = os.time({ year = 2024, month = 12, day = 30, hour = 0, min = 0, sec = 0 })
    local sun, mon = 20241229, 20241230
    local guid, alt = "Player-1-ADA", "Player-1-ALT"
    local db = { dataVersion = 12, seen = true, welcome = true, profile = {
        sharing = { enabled = false }, groupChat = { enabled = false }, liveFeed = { enabled = false },
        rememberFellows = { enabled = true },
    }, chronicle = { entries = {
        { c = "Ada", k = "level", level = 10, t = monday - 86400, r = { Friend = "heart" } },
    } } }
    local library, ns, mock = login(db, guid, "Ada")
    local originalTime, now = time, monday - 90
    local function clock(parts)
        if parts then return originalTime(parts) end
        return now
    end
    time = clock
    local lib, book = library.Get(), library.CurrentBook()
    local legacy = db.chronicle.entries[1].factId
    local historical = library.ReadFact(lib, legacy).book
    check(db.dataVersion == 14 and lib.schema == 2 and historical ~= book
        and not lib.books[historical].guid and lib.reactions[legacy].Friend == "heart"
        and ns.features.rememberFellows.enabled and not ns.features.sharing.enabled,
        "an account upgrade retains the owner's settings, old reactions and provisional ownership")

    local members = {}
    for i = 1, 39 do
        members[i] = { guid = "Player-1-R" .. i, name = "Raider" .. i, class = "MAGE", level = 60 }
    end
    local companion, distant = members[1].guid, members[2].guid
    members[2].far = true
    local function raid()
        mock.state.group = { raid = true, members = members }
        mock.state.zone, mock.state.instanceType, mock.state.instanceMap = "Raid", "raid", 409
        mock.Fire("GROUP_ROSTER_UPDATE")
    end
    local changes = 0
    ns:On("CHRONICLE_CHANGED", function(entry) if entry then changes = changes + 1 end end)
    mock.Fire("PLAYER_ENTERING_WORLD", true, false)
    raid()
    mock.Fire("ZONE_CHANGED_NEW_AREA")
    now = monday - 10
    mock.Fire("ENCOUNTER_START", 9001, "Guardian", 9, 40)
    local before = lib.nextId
    for _ = 1, 20 do mock.Fire("GROUP_ROSTER_UPDATE") end
    check(lib.nextId == before, "unchanged full raid updates never grow the permanent book")
    now = monday + 10
    local boss = lib.nextId
    mock.Fire("ENCOUNTER_END", 9001, "Guardian", 9, 40, 1)
    mock.Fire("BOSS_KILL", 9001, "Guardian")
    local feed, codec = ns.ChronicleService, ns.SharingCodecService
    local entries = feed.Entries()
    local card, fact = entries[#entries], library.ReadFact(lib, boss)
    check(fact.k == "boss" and #fact.roster == 39 and fact.size == 40 and card.factId == boss
        and not card.roster and card.others == 39 and db.fellows[companion].bosses == 1
        and changes == 2, "one public victory, one Campfire count and a full private raid snapshot")
    local public = { k = "boss", id = 9001, t = now, name = card.name, zone = card.zone, first = card.first }
    check(library.MatchesPlayer(card)
        and not library.MatchesPlayer({ factId = boss, t = now + 1, k = "boss" })
        and not library.MatchesPlayer({ factId = boss, t = now, k = "level" })
        and not library.MatchesPlayer({ factId = lib.nextId, t = now, k = "boss" }),
        "compact link checks still reject the wrong time, kind and a missing fact")
    check(codec.EncodeEntry(card) == codec.EncodeEntry(public)
        and codec.EncodeReaction(card) == codec.EncodeReaction(public)
        and not codec.EncodeEntry(fact) and not codec.EncodeEntry(fact, "Friend")
        and not codec.EncodeReaction(fact), "the feed still shares public fields, decoded book rows cannot travel")
    local private = true
    for kind in pairs(ns.ChronicleRecordingService.signals) do
        local signal = { k = kind, t = now }
        if codec.EncodeEntry(signal) or codec.EncodeReaction(signal) then private = false end
    end
    check(private and not codec.EncodeEntry({ k = "level", t = now, level = 10, private = true })
        and not codec.EncodeReaction({ k = "level", t = now, reason = "identity" }),
        "private signals, unpublished facts and unresolved observations cannot become messages")
    local at = now
    table.remove(entries)
    check(feed.Receive(at, "boss", { id = 9001 }, "Friend", "strong") and changes == 2
        and lib.reactions[boss].Friend == "strong", "a late reaction updates the evicted raid detail silently")
    now = monday + 20
    mock.Fire("PLAYER_LOGOUT")
    time = originalTime
    check(not mock.errors, table.concat(mock.errors or {}, "\n"))

    db = copy(db)
    library, ns, mock = login(db, alt, "Alt")
    lib = library.Get()
    local other = library.CurrentBook()
    check(other ~= book and not library.MatchesPlayer(card)
        and not ns.ChronicleService.Receive(at, "boss", { id = 9001 }, "Friend", nil)
        and lib.reactions[boss].Friend == "strong", "the alt cannot retract a reaction to the original character")
    now = monday + 300
    time = clock
    mock.Fire("PLAYER_ENTERING_WORLD", true, false)
    mock.state.group = { members = { { guid = companion, name = "Renamed" } } }
    mock.Fire("GROUP_ROSTER_UPDATE")
    now = now + 60
    mock.Fire("PLAYER_LEVEL_UP", 18)
    local altLevel = ns.ChronicleService.Entries()[#ns.ChronicleService.Entries()].factId
    now = now + 30
    mock.state.group = nil
    mock.Fire("GROUP_ROSTER_UPDATE")
    time = originalTime
    local relationships, daily = ns.ChronicleRelationshipService, ns.ChronicleDailyService
    local party = relationships.Read(lib, other, mon)
    local history = relationships.Read(lib, book, mon)
    check(party[companion].seconds == 90 and party[companion].raidDays == 0
        and history[companion].seconds == 110 and history[companion].raidDays == 1
        and history[companion].bosses[9001].first == boss and not history[distant].bosses[9001]
        and not party[distant], "the same GUID on two characters retains independent durations and encounter evidence")
    local readers, timers, frames = lib.nextId, mock.ActiveTimers(), mock.CountOnUpdateFrames()
    local attempts, size = #mock.attempts, #ns.ChronicleService.Entries()
    local day = daily.Read(lib, book, sun)
    check(day.details[boss].day == mon and day.details[boss].reactions.Friend == "strong"
        and not daily.Read(lib, book, mon).details[boss] and not day.details[altLevel]
        and daily.Locate(lib, book, boss) == sun, "an evicted raid victory survives the calendar and character switch")
    check(readers == lib.nextId and mock.ActiveTimers() == timers and mock.CountOnUpdateFrames() == frames
        and #mock.attempts == attempts and #ns.ChronicleService.Entries() == size,
        "historical reading schedules no work and never publishes to the feed or network")
    for _, code in ipairs({ "deDE", "enUS", "frFR", "esES", "itIT" }) do
        ns:SetOption("general", "language", code)
        local page = daily.Week(lib, book, sun)
        check(page.details[boss].entry == day.details[boss].entry
            and page.details[boss].fact.id == 9001 and page.details[boss].ownerDay == sun
            and relationships.Read(lib, book, mon)[companion].seconds == 110,
            "stable calendar, identifiers and times after switching to " .. code)
    end
    -- If a roster is damaged, neither the single nor bulk action may
    -- report success and leave the permanent character references behind.
    local original, dictionary = lib.facts[boss], copy(lib.dictionary)
    lib.facts[boss] = original .. ",?5"
    local person = ns.FellowService.Person(companion)
    local function stranger() return false end
    check(not ns.FellowService.Forget(companion) and ns.FellowService.Person(companion) == person
        and ns.FellowService.RemoveOutsiders(stranger, { [companion] = true }) == 0
        and ns.FellowService.Person(companion) == person and #library.ReadFact(lib, altLevel).roster == 1,
        "unreadable group history prevents a partial removal from either store")
    local unchanged = true
    for key, value in pairs(lib.dictionary) do if value ~= dictionary[key] then unchanged = false end end
    check(unchanged, "a failed cleanup cannot add orphaned strings to the dictionary")
    lib.facts[boss] = original
    local pending = relationships.Begin(lib, book, mon)
    check(pending(3) == false and ns.FellowService.Forget(companion) == "Renamed"
        and pending(100) == nil, "explicit removal also invalidates a read of another character's book")
    local removed = true
    for _, person in pairs(lib.people) do
        if person.guid == companion then removed = false end
    end
    check(removed and not relationships.Read(lib, book, mon)[companion]
        and not relationships.Read(lib, other, mon)[companion] and #library.ReadFact(lib, boss).roster == 38
        and #library.ReadFact(lib, altLevel).roster == 0 and lib.reactions[boss].Friend == "strong",
        "forget both labels across books without losing other members, personal facts or reactions")
    local nextId = lib.nextId
    check(library.ResetBook(book) and not lib.facts[boss] and not lib.reactions[boss]
        and not next(lib.books[book].days) and lib.facts[altLevel] and lib.facts[legacy],
        "reset removes only the chosen book and its reaction links")
    check(not mock.errors, table.concat(mock.errors or {}, "\n"))
    library, ns = login(copy(db), guid, "Ada")
    lib = library.Get()
    check(library.CurrentBook() == book and lib.nextId == nextId
        and not ns.ChronicleDailyService.Locate(lib, book, boss)
        and ns.ChronicleDailyService.Locate(lib, other, altLevel) == mon
        and lib.reactions[legacy].Friend == "heart" and not next(lib.people),
        "reload after cleanup preserves surviving links without importing or reusing retired identifiers")

    -- Removing yesterday's companion in the middle of today's party
    -- must still allow the actual end of today's quiet time to be read.
    library, ns, mock = login({ seen = true, welcome = true,
        profile = { rememberFellows = { enabled = true } } }, guid, "Ada")
    lib, book = library.Get(), library.CurrentBook()
    time = clock
    mock.state.group = { members = { members[1] } }
    mock.Fire("GROUP_ROSTER_UPDATE")
    now = now + 5
    mock.state.group = { members = { members[2] } }
    mock.Fire("GROUP_ROSTER_UPDATE")
    check(ns.FellowService.RemoveOutsiders(stranger, { [companion] = true }) == 1,
        "bulk cleanup removes the selected former companion only")
    now = now + 120
    mock.state.group = nil
    mock.Fire("GROUP_ROSTER_UPDATE")
    time = originalTime
    history = ns.ChronicleRelationshipService.Read(lib, book, mon)
    check(not history[companion] and history[distant].seconds == 120 and not mock.errors,
        "cleanup keeps the unrelated active group's end observable")
end
