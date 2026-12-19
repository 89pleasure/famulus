-- Phase 2.7. Day ownership, detail links and calendar navigation without UI.
return function(check, login, copy)
    local library, ns = login({ seen = true, welcome = true }, "Player-1-A", "Ada")
    local daily = ns.ChronicleDailyService
    local lib, book = library.Get(), library.CurrentBook()
    local sun, mon = 20261220, 20261221
    local midnight = os.time({ year = 2026, month = 12, day = 21, hour = 0, min = 0, sec = 0 })
    local function add(offset, kind, place, values, members)
        local entry = values or {}
        entry.c, entry.k, entry.t = "Ada", kind, midnight + offset
        local group
        if members then
            group = { place = place, roster = members, scope = #members == 0 and "solo" or "party" }
        end
        local signal = ns.ChronicleRecordingService.signals[kind]
        local source = type(signal) == "string" and signal or "fixture"
        local map = place and tonumber(place:sub(2))
        local context = { distinct = true, success = entry.success }
        if place and place:sub(1, 1) == "i" then
            context.map, context.instanceType = map, "party"
        end
        return assert(library.AddFact(lib, book, entry, source, entry.t, group, context))
    end
    local function verify(result)
        local seen, valid = {}, true
        local function record(day, id, entry)
            local detail = result.details[id]
            valid = valid and not seen[id] and detail and detail.id == id and detail.ownerDay == day
                and detail.entry == entry and detail.fact.book == book
            seen[id] = true
        end
        for _, day in ipairs(result.days) do
            local first = 0
            for _, entry in ipairs(day.entries) do
                valid = valid and entry.first >= first and entry.id == entry.details[1]
                first = entry.first
                local previous = 0
                for _, id in ipairs(entry.details) do
                    record(day.day, id, entry.id)
                    local fact = result.details[id].fact
                    valid = valid and fact.t >= previous
                    previous = fact.t
                end
            end
            for _, id in ipairs(day.context) do record(day.day, id) end
        end
        for id in pairs(result.details) do valid = valid and seen[id] end
        for _, ids in pairs(lib.books[book].days) do
            for _, id in ipairs(ids) do valid = valid and seen[id] end
        end
        check(valid, "each fact belongs to one entry or one context list with stable links and chronological details")
    end

    local empty = daily.Week(lib, book, 20250101)
    check(#empty.days == 7 and empty.days[1].day == 20241230 and empty.days[7].day == 20250105
        and not next(empty.details), "an empty week retains all seven days across New Year")
    local leap = daily.Week(lib, book, 20240229)
    check(leap.days[4].day == 20240229 and leap.days[7].day == 20240303
        and #daily.Read(lib, book, 20260328, 20260330).days == 3
        and #daily.Read(lib, book, 20261024, 20261026).days == 3, "leap day and clock changes retain local calendar dates")
    check(not daily.Week(lib, book, 20260229) and not daily.Read(lib, book, mon, sun)
        and not daily.Read(lib, book + 999, sun), "reject invalid dates, reversed windows and unknown books")

    local loginId = add(-120, "login")
    local party = { { guid = "Player-1-B", name = "Bea", online = true, visible = true } }
    local start = add(-90, "instance", "i36", { instance = "Mine" }, party)
    local death = add(-4, "death", "i36", { fell = { "Cai" } }, party)
    local fail = add(-2, "encounterEnd", "i36", { id = 1, success = false }, party)
    local level = add(1, "level", "i36", { level = 18 }, party)
    local item = add(1, "item", "i36", { item = 987 }, party)
    local boss = add(2, "boss", "i36", { id = 2747, name = "Foe" }, party)
    local exit = add(3, "exit", "i36")
    local departure = add(4, "group", "m2", nil, {})
    local solo = add(5, "level", nil, { level = 19 })
    local second = add(6, "level", nil, { level = 20 })
    local firstDeath = add(15, "death")
    local nextDeath = add(15, "death")
    local sunday = daily.Week(lib, book, sun)
    local monday = daily.Week(lib, book, mon)
    local page, nextPage = sunday.days[7], monday.days[1]
    local row = page.entries[1]
    check(page.day == sun and nextPage.day == mon and #page.entries == 1 and #nextPage.entries == 2
        and row.id == start and row.last == midnight + 3 and not monday.details[boss],
        "the Sunday visit appears once with later details, independent Monday progress stays on Monday")
    check(row.counts.death == 1 and row.counts.boss == 1 and row.counts.level == 1 and row.counts.item == 1
        and row.details[4] == level and row.details[5] == item and sunday.details[item].ownerDay == sun
        and sunday.details[item].day == mon and sunday.details[item].fact.t == midnight + 1,
        "an item and level in the same second stay ordered inside the visit and keep their original timestamps")
    local activity = row.outings[1].activities[1]
    check(activity.entry == start and activity.exit == exit and activity.finals[1] == boss
        and sunday.details[fail].fact.success == false and sunday.details[death].fact.success == nil
        and sunday.details[boss].activity == activity.id and activity.from == 1 and activity.to == 7,
        "attempts, deaths, discovery and the final remain distinct evidence inside one activity")
    check(page.context[1] == loginId and nextPage.context[1] == departure and not sunday.details[solo]
        and nextPage.entries[1].details[1] == solo and nextPage.entries[1].details[2] == second
        and nextPage.entries[2].counts.death == 2 and nextPage.entries[2].details[1] == firstDeath
        and nextPage.entries[2].details[2] == nextDeath, "group simple repetitions and keep technical signals out of the summaries")
    local ref = sunday.details[boss].fact.roster[1].ref
    check(sunday.people[ref].guid == party[1].guid and sunday.people[sunday.details[death].fact.fell[1]].name == "Cai",
        "resolve verified and legacy participants by reference without merging their identities")
    local rows = lib.nextId
    lib.reactions[boss] = { Bea = "strong" }
    local updated = daily.Read(lib, book, sun)
    check(not sunday.details[boss].reactions and updated.details[boss].reactions.Bea == "strong"
        and updated.details[boss].entry == start, "late reactions are visible on reread without moving the original event")
    updated.details[boss].reactions.Bea, updated.people[ref].name, updated.details[item].fact.item = nil, "Alias", 0
    check(lib.nextId == rows and lib.reactions[boss].Bea == "strong" and lib.people[ref].name == "Bea"
        and library.ReadFact(lib, item).item == 987 and not next(lib.books[book].adventures),
        "daily projections and reactions are detached, reading stores no generated history")
    verify(daily.Read(lib, book, sun, mon))
    ns:SetOption("general", "language", "deDE")
    local switched = daily.Read(lib, book, daily.Locate(lib, book, boss))
    check(switched.days[1].day == sun and switched.details[boss].entry == start
        and switched.details[boss].fact.name == "Foe" and daily.Locate(lib, book, solo) == mon,
        "a stable reference resolves across the week boundary and a language switch")
    ns:SetOption("general", "language", "auto")

    local earlier = add(4, "zone", nil, { zone = "Plain" })
    local late = daily.Read(copy(lib), book, mon)
    check(late.days[1].entries[1].id == earlier and late.days[1].entries[2].id == solo
        and late.details[second].entry == solo, "a late fact changes ordering without renumbering existing detail links")
    local foreign = library.Identify(lib, "Player-1-ALT", "Alt")
    local altId = library.AddFact(lib, foreign, { c = "Alt", k = "death", t = midnight + 6 })
    check(not daily.Read(lib, book, mon).details[altId] and not daily.Read(lib, foreign, mon).details[solo],
        "simultaneous observations from another character stay in their own book")
    check(not daily.Locate(lib, foreign, boss) and library.DeleteFact(solo)
        and not daily.Locate(lib, book, solo) and daily.Read(lib, book, mon).details[second].entry == second,
        "a deleted or foreign link cannot resolve to a different detail after regrouping")
    add(-1, "group", "m2", {})
    add(-1, "exit", "i36")
    check(daily.Locate(lib, book, boss) == mon and daily.Read(lib, book, mon).details[boss].day == mon,
        "late evidence can change a link's owning day without changing its ID")

    lib = library.New()
    book = library.Identify(lib, "Player-1-A", "Ada")
    local function visit(offset, k)
        return add(offset, k or "visit", "i36", { instance = "Mine" })
    end
    local discovery = visit(0, "instance")
    add(1, "exit", "i36")
    local emptyVisit = visit(2)
    add(12, "exit", "i36")
    local longer = visit(15)
    add(26, "exit", "i36")
    local unfinished = visit(30)
    local attempt = add(31, "encounterStart", "i36", { id = 8 })
    add(32, "exit", "i36")
    local open = visit(40)
    local visits = daily.Read(lib, book, mon)
    row = visits.days[1].entries[1]
    check(#visits.days[1].entries == 1 and #row.outings == 4 and row.id == discovery
        and row.outings[2].id == longer and row.outings[3].id == unfinished and row.outings[4].id == open
        and visits.details[attempt].entry == discovery and row.counts.visit == 3 and not row.counts.boss,
        "only an empty immediate repeat is omitted, separate visits survive without inferred clears")
    check(visits.days[1].context[1] == emptyVisit and not visits.details[emptyVisit].entry
        and row.outings[2].activities[1].from == 3 and row.outings[3].activities[1].to == 7,
        "omitted returns retain evidence and activity ranges point into the combined details")
    verify(visits)

    lib = library.New()
    book = library.ProvisionalBook(lib, "Ada")
    local old = { c = "Ada", k = "boss", t = midnight, map = 36, with = { "Bea" } }
    local one = library.AddFact(lib, book, old)
    local two = library.AddFact(lib, book, old)
    local history = daily.Read(lib, book, mon)
    check(#history.days[1].entries == 2 and history.details[one].entry == one
        and history.details[two].entry == two and not history.days[1].entries[1].outings
        and not history.people[history.details[one].fact.with[1]].guid,
        "identical legacy cards retain separate identities without reconstructing a party or run")
end
