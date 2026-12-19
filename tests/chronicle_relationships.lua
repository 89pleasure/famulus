-- Phase 2.6. The same compact evidence can be read with different cutoffs.
return function(check, login, copy)
    local owner, other = "Player-1-A", "Player-1-B"
    local library, ns, mock = login({ seen = true, welcome = true }, owner, "Ada")
    local service = ns.ChronicleRelationshipService
    local lib, book, alt
    local function reset()
        lib = library.New()
        book = library.Identify(lib, owner, "Ada")
        alt = library.Identify(lib, "Player-1-ALT", "Alt")
    end
    local function person(guid, place, name)
        return { name = name or "Sam", guid = guid, online = true, place = place }
    end
    local a, b = person(other, "m2"), person("Player-1-C", "m3")
    local function add(at, kind, place, roster, extra)
        local entry = extra or {}
        entry.c, entry.t, entry.k = "Ada", at, kind
        local group
        if roster then
            local scope = #roster == 0 and "solo" or "party"
            if entry.partial and #roster == 0 then scope = "unknown" end
            group = { place = place, roster = roster, scope = scope, partial = entry.partial }
        end
        local signal = ns.ChronicleRecordingService.signals[kind]
        local source = type(signal) == "string" and signal or "fixture"
        local id, saved = library.AddFact(lib, book, entry, source, at, group,
            { map = entry.map, instanceType = entry.instanceType })
        assert(id)
        return id
    end
    local function noon(y, m, d)
        return os.time({ year = y, month = m, day = d, hour = 12 })
    end
    local midnight = os.time({ year = 2026, month = 12, day = 21, hour = 0, min = 0, sec = 0 })
    local sun, mon = 20261220, 20261221
    reset()
    local first = add(midnight - 5000, "group", "m2", { a, b })
    local level = add(midnight - 4000, "level", "m2", { a, b }, { level = 30 })
    local renamed = person(other, "m3", "New")
    local trip = add(midnight - 100, "zone", "m3", { renamed, b })
    add(midnight + 10, "group", "m3", {})
    add(midnight + 20, "group", "m2", { a })
    add(midnight + 30, "group", "m2", {})
    local result = service.Read(lib, book, mon, mon)
    local pair, second = result[other], result[b.guid]
    check(pair.first == first and pair.firstOuting == trip and pair.contacts == 2 and pair.outings == 1
        and pair.levels[30] == level and not second.levels[30] and second.outings == 0,
        "an initial contact, a level witness and later shared travel have separate evidence")
    check(pair.days == 2 and pair.seconds == 5020 and pair.zoneSeconds == 5020
        and second.days == 1 and second.seconds == 5010 and second.zoneSeconds == 110,
        "distinct GUIDs, a rename and a cross-midnight adventure retain independent totals")
    check(pair.recent.days == 1 and pair.recent.seconds == 10 and pair.recent.outings == 0
        and second.recent.seconds == 0 and second.recent.days == 0,
        "the recent window uses adventure ownership and excludes the carryover")
    check(pair.milestones[1].kind == "hours" and pair.milestones[1].value == 1
        and pair.milestones[1].t == midnight - 1400 and #pair.milestones == 1,
        "record the exact crossing time of a threshold inside a quiet stretch")
    local prior = service.Read(lib, book, sun)[other]
    check(prior.seconds == 4900 and prior.last == trip and prior.days == 1
        and not next(service.Read(lib, alt, mon)), "no extrapolation to midnight, later evidence or other characters")
    check(service.Read(lib, book, 20270201)[other].recent.days == 0
        and service.Read(lib, book, 20270201)[other].seconds == 5020, "recent activity can fade without erasing history")
    local step = service.Begin(copy(lib), book, mon, mon)
    local steps, batched = 0
    repeat steps = steps + 1 batched = step(1) until batched ~= false
    check(steps == 6 and batched[other].seconds == pair.seconds and batched[other].firstOuting == trip,
        "one-row batches and a single pass have identical context")
    local moving = service.Begin(lib, book, mon)
    check(moving(1) == false, "a partial historical result stays private")
    add(midnight + 40, "group", "m2", { a })
    check(moving(1) == nil, "a new observation invalidates a suspended pass")

    reset()
    local offline = person(other)
    offline.online = false
    local unknown = person(other)
    unknown.online = nil
    local t = noon(2026, 12, 20)
    add(t, "group", "m2", { a, b })
    add(t + 10, "group", "m2", { offline, b })
    add(t + 20, "group", "m2", { unknown, b })
    add(t + 30, "group", "m2", { a, b })
    add(t + 50, "group", "m2", { b }, { partial = true })
    add(t + 70, "group", "m2", {}, { partial = true })
    add(t + 100, "group", "m2", { a })
    add(t + 130, "logout", "m2", { a })
    add(t + 150, "reload")
    add(t + 200, "group", "m2", { a })
    add(t + 220, "group", "m2", {})
    add(t + 300, "group", "m2", { a })
    add(t + 400, "logout")
    add(t + 6000, "login")
    add(t + 6050, "group", "m2", { a })
    result = service.Read(lib, book, sun)
    check(result[other].seconds == 60 and result[b.guid].seconds == 50 and result[other].days == 1,
        "offline, unknown, missing, filtered, reload and open intervals cannot inflate shared time")

    reset()
    local near, far = person(other), person(b.guid)
    near.visible = true
    local group = { near, far }
    local function inside(offset, kind, boss, raid)
        local map = raid and 409 or 36
        return add(t + offset, kind, "i" .. map, group,
            { id = boss, map = map, instanceType = raid and "raid" or "party" })
    end
    add(t - 3, "login", nil, nil, { guild = false })
    local membership = add(t - 2, "guild", nil, nil, { guild = "Travelers" })
    local visit = inside(0, "visit")
    local item = add(t + 5, "item", "i36", group, { item = 987 })
    local win = inside(15, "boss", 2747)
    inside(20, "boss", 2747)
    add(t + 21, "exit", nil, nil, { map = 36, instanceType = "party" })
    inside(25, "visit")
    inside(45, "boss", 2747)
    inside(60, "visit", nil, true)
    local attempt = inside(90, "encounterStart", 12, true)
    local raidWin = inside(100, "boss", 672, true)
    inside(120, "visit", nil, true)
    add(t + 130, "group", "m2", {})
    inside(86400, "visit", nil, true)
    add(t + 86450, "group", "m2", {})
    result = service.Read(lib, book, mon)
    pair, second = result[other], result[b.guid]
    check(pair.afterGuild[membership] == visit and pair.items[987] == item
        and pair.attempts[12].first == attempt and not pair.bosses[12]
        and not second.items[987] and not second.afterGuild[membership],
        "nearby observations distinguish a guild transition, an inventory check and an attempt without a win")
    check(pair.dungeons[36] == visit and pair.dungeonFinals == 2 and pair.finishes[36] == win
        and pair.bosses[2747].count == 3 and pair.bosses[2747].first == win,
        "one observed final per visit, with repeat victories and firsts retained separately")
    check(pair.raidDays == 2 and pair.raids[409] and pair.raidFinals[409] == raidWin
        and not second.raids[409] and not next(second.bosses) and second.raidDays == 0,
        "raid days include a visit without a kill, distant members have no attributed activity")
    check(pair.seconds == 180 and pair.nearbySeconds == 100 and pair.zoneSeconds == 0
        and second.nearbySeconds == 0 and second.seconds == 180,
        "instance proximity needs both endpoints and never adds to total shared time")

    reset()
    for i = 1, 25 do
        local day = noon(2024, 1, 31) + (i - 1) * 86400
        add(day, "group", "m2", { a })
        add(day, "group", "m2", {})
    end
    pair = service.Read(lib, book, 20260131)[other]
    check(pair.days == 25 and pair.seconds == 0 and pair.anniversaries[1] == 20240229
        and pair.anniversaries[3] == 20240430 and pair.anniversaries[12] == 20250131
        and pair.anniversaries[24] == 20260131 and #pair.milestones == 4,
        "brief contacts count once per day, anniversaries clamp and annual eligibility persists")
    check(not service.Read(lib, book, 20240228)[other].anniversaries[1],
        "an anniversary cannot be observed before its calendar date")
    reset()
    add(noon(2024, 2, 29), "group", "m2", { a })
    add(noon(2024, 2, 29) + 36000, "group", "m2", {})
    pair = service.Read(lib, book, 20240529)[other]
    check(pair.anniversaries[1] == 20240329 and not pair.anniversaries[3] and #pair.milestones == 3,
        "shared hours alone can qualify a pair and one interval can cross several thresholds")
    reset()
    add(noon(2024, 1, 1), "group", "m2", { a })
    add(noon(2024, 1, 1), "group", "m2", {})
    for i = 1, 5 do
        add(noon(2024, 2, i + 1), "group", "m2", { a })
        add(noon(2024, 2, i + 1), "group", "m2", {})
    end
    pair = service.Read(lib, book, 20240302)[other]
    check(not pair.anniversaries[1] and pair.recent.days == 5,
        "late progress cannot backdate qualification and the rolling window respects leap February")

    -- Real observers, silent opt-out, reload and verified deletion.
    lib, book = library.Get(), library.CurrentBook()
    local oldTime = time
    local now = midnight + 100
    time = function() return now end
    mock.state.group = { members = { a } }
    ns:SetOption("rememberFellows", "enabled", true)
    local before = lib.nextId
    now = now + 60
    ns:SetOption("rememberFellows", "enabled", false)
    now = now + 7200
    mock.Fire("GROUP_ROSTER_UPDATE")
    check(before == lib.nextId, "no group observation during opt-out")
    ns:SetOption("rememberFellows", "enabled", true)
    now = now + 15
    mock.Fire("PLAYER_LOGOUT")
    time = oldTime
    pair = service.Read(lib, book, mon)[other]
    check(pair.seconds == 15 and not mock.errors, "the current roster closes time at logout, opt-out stays unknown")
    local db = copy(FamulusDB)
    library, ns, mock = login(db, owner, "Ada")
    lib, book, service = library.Get(), library.CurrentBook(), ns.ChronicleRelationshipService
    now = now + 10
    time = function() return now end
    mock.state.group = { members = { a } }
    mock.Fire("GROUP_ROSTER_UPDATE")
    now = now + 5
    mock.Fire("PLAYER_ENTERING_WORLD", false, true)
    now = now + 30
    mock.state.group = nil
    mock.Fire("GROUP_ROSTER_UPDATE")
    time = oldTime
    pair = service.Read(lib, book, mon)[other]
    check(pair.seconds == 45 and pair.contacts == 2 and not mock.errors,
        "world entry confirms a pre-load roster without counting the reload")
    local pending = service.Begin(lib, book, mon)
    check(pending(1) == false and ns.FellowService.Forget(other)
        and not next(service.Read(lib, book, mon)) and pending(20) == nil,
        "deliberate forgetting removes relationships even from a suspended pass")
end
