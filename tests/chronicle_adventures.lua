-- Phase 2.5. Build through the real compact writer using local calendar dates.
return function(check, login, copy)
    local library, ns = login({ seen = true, welcome = true }, "Player-1-A", "Ada")
    local read = ns.ChronicleAdventureService.Read
    local lib, book
    local function reset()
        lib = library.New()
        book = library.Identify(lib, "Player-1-A", "Ada")
    end
    local midnight = os.time({ year = 2026, month = 12, day = 21, hour = 0, min = 0, sec = 0 })
    local sun, mon = 20261220, 20261221
    local function member(guid, place, name)
        return { name = name or guid, guid = guid, online = true, place = place }
    end
    local function add(offset, kind, place, members, gameId, partial)
        local at = midnight + offset
        local group
        if members then
            local scope = #members > 0 and "party" or (partial and "unknown" or "solo")
            group = { place = place, roster = members, scope = scope, partial = partial }
        end
        local f = { k = kind, t = at, c = "Ada", id = gameId }
        local signal = ns.ChronicleRecordingService.signals[kind]
        local source = type(signal) == "string" and signal or "fixture"
        local id, saved = library.AddFact(lib, book, f, source, at, group)
        assert(id)
        saved.place = place
        if place and place:sub(1, 1) == "i" then
            saved.map, saved.instanceType = tonumber(place:sub(2)), "party"
        end
        lib.facts[id] = assert(ns.ChronicleFactCodecService.Encode(lib.dictionary, saved))
        return id
    end
    local a, b = member("one", "m2"), member("two", "m2")
    reset()
    add(-20000, "login")
    add(-4000, "level")
    add(-3900, "logout")
    add(-2101, "login")
    add(-1800, "logout")
    local other = library.Identify(lib, "Player-1-B", "Alt")
    library.AddFact(lib, other, { k = "login", t = midnight - 900, c = "Alt" },
        "PLAYER_ENTERING_WORLD", midnight - 900)
    local first = add(0, "group", "m2", { a })
    add(2, "login")
    add(10, "logout")
    add(5000, "reload")
    add(5100, "level", "m2", { a })
    add(15000, "login")
    local all = read(lib, book)
    check(#all.sessions == 2 and #all.sessions[1].events == 5 and #all.sessions[2].events == 6,
        "silence, a 1799-second absence, reload and unpaired login do not prove a new session")
    check(all.sessions[2].first == first and all.sessions[2].away == 1800
        and #read(lib, other).sessions == 1 and not read(lib, book + 9999),
        "a verified half hour away starts a session even when loading a party before world entry")
    check(read(lib, book, mon, mon).sessions[1].away == 1800,
        "an exit from the previous day supplies context for the first login in the window")
    reset()
    add(-1800, "logout")
    add(-1, "group", "m2", { a })
    add(0, "login")
    check(#read(lib, book).sessions == 1, "a group observation bounds the absence before login")

    reset()
    local contact = add(-60, "group", "m2", { a, b })
    add(-50, "zone", "m3", { member("one", "m3", "Renamed"), b })
    local begin = add(-30, "instance", "i36", { a, b })
    add(-28, "encounterStart", "i36", { a, b }, 12)
    add(-27, "death", "i36", { a, b })
    add(-26, "boss", "i36", { a, b }, 12)
    add(-20, "logout")
    add(1, "reload")
    add(1, "instanceSeen", "i36", { a, b })
    local level = add(2, "level", "i36", { a, member("three") })
    local item = add(3, "item", "i36")
    local win = add(4, "boss", "i36", { a, member("three") }, 2747)
    local exit = add(5, "exit", "i36")
    local again = add(5, "visit", "i36", { a })
    add(6, "death", "i36", { a })
    add(7, "exit", "i36")
    add(8, "group", "m2", {})
    local solo = add(9, "level", "m2")
    local nextVisit = add(10, "visit", "i36")
    local sunday = read(lib, book, sun, sun)
    local monday = read(lib, book, mon, mon)
    local outing = sunday.adventures[1]
    check(#sunday.adventures == 1 and outing.id == contact and outing.day == sun
        and outing.last == midnight + 7 and #outing.activities == 3,
        "a Sunday adventure crosses the week boundary once and retains all activities")
    local travel, dungeon, repeatVisit = unpack(outing.activities)
    check(travel.kind == "journey" and table.concat(travel.routes.one[1], ",") == "m2,m3"
        and #travel.routes.two[1] == 1, "only matching outdoor places for the same GUID support shared travel")
    check(outing.members.one.samples == outing.samples and outing.members.two.samples < outing.samples
        and outing.members.three.first == level, "distinguish the recurring core, a replacement and a rename")
    check(dungeon.entry == begin and dungeon.exit == exit and #dungeon.victories == 2
        and #dungeon.finals == 1 and dungeon.finals[1] == win and repeatVisit.entry == again
        and #repeatVisit.finals == 0, "a reload preserves a visit, a return preserves a separate unfinished visit")
    check(dungeon.events[6].id == level and dungeon.events[7].id == item
        and dungeon.events[7].day == mon and #sunday.standalone == 0,
        "progress during a visit keeps its actual day and appears only inside the adventure")
    check(#monday.adventures == 1 and monday.adventures[1].id == nextVisit
        and #monday.standalone == 1 and monday.standalone[1].id == solo
        and #read(lib, book).sessions == 1, "Monday excludes the carryover and includes independent play")
    check(lib.books[book].days[mon][1] ~= contact and next(lib.books[book].adventures) == nil,
        "the calendar index and saved adventure table stay independent of the reading")
    dungeon.events[1].fact.map = 0
    check(read(copy(lib), book).adventures[1].activities[2].events[1].fact.map == 36,
        "a new interpretation after reload is detached from the previous one")

    reset()
    add(-4, "group", "m2", { a, b })
    add(-3, "group", "m3", { b })
    add(-2, "group", "m4", { a })
    add(-1, "group", "m2", { member("other", "m2", "one") })
    add(0, "group", "m2", {}, nil, true)
    add(1, "group", "m2", { member("other", "m2", "one") }, nil, true)
    all = read(lib, book)
    check(#all.adventures == 4 and all.adventures[1].activities[1].kind == "presence"
        and all.adventures[2].activities[1].kind == "contact" and all.adventures[4].partial,
        "a former member, equal labels, an unknown roster or a distant party cannot prove shared travel")
    reset()
    add(-3, "group", "m2", { a, b })
    local offline = member("one")
    offline.online = false
    add(-2, "group", "m2", { offline, b })
    add(-1, "group", "m3", { a, b })
    add(0, "group", "m3", { member("one", "m3"), b })
    add(1, "group", "i36", { a, b })
    local arrival = add(1, "instance", "i36", { a, b })
    all = read(lib, book)
    local activities = all.adventures[1].activities
    check(#activities[1].routes.one == 2 and activities[1].kind == "presence"
        and all.adventures[1].members.one.samples == 5,
        "a disconnect interrupts the companion's route even while the rest of the party stays")
    check(#activities == 2 and activities[2].entry == arrival and #activities[2].events == 2,
        "a group update arriving before the area handler cannot double the visit")
    reset()
    add(-10, "group", "m2", { a })
    add(0, "login")
    add(1, "group", "m3", { member("one", "m3") })
    all = read(lib, book)
    check(#all.adventures == 2 and #all.sessions == 1 and not all.sessions[1].away,
        "an unpaired login cannot establish absence or prove that a journey continued")
    reset()
    add(-86401, "visit", "i36", { a })
    add(-500, "boss", "i36", { a }, 3)
    add(-400, "group", "i36", { b })
    add(5, "boss", "i36", { b }, 4)
    add(6, "logout")
    add(1806, "login")
    local returned = add(1807, "instanceSeen", "i36", { b })
    all = read(lib, book)
    check(#all.adventures == 2 and #all.adventures[1].activities[1].victories == 2
        and all.adventures[2].id == returned and not all.adventures[2].activities[1].entry,
        "a continuing visit survives party changes, a long absence breaks it without inventing an entry")
    check(read(lib, book, 20261219, 20261219).adventures[1].last == midnight + 5
        and read(lib, book, mon, mon).adventures[1].id == returned
        and #read(lib, book, sun, sun).adventures == 0, "context may extend more than one day in either direction")
    reset()
    for i = 1, 2 do
        library.AddFact(lib, book, { c = "Ada", t = midnight + i, k = "boss", map = 36,
            instance = "Old label", with = { "One" } })
    end
    all = read(lib, book)
    check(#all.adventures == 0 and #all.sessions == 0 and #all.standalone == 2,
        "legacy labels and proximity in time never reconstruct an adventure or session")
    add(86401, "level", "m2")
    local tomorrow = read(lib, book, 20261222, 20261222)
    check(#tomorrow.standalone == 1 and tomorrow.standalone[1].fact.k == "level",
        "a window after a legacy archive needs no inferred historical context")
end
