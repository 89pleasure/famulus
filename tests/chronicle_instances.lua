-- Phase 2.4. Exercise raw transitions independently of later run grouping.
return function(check, login, copy)
    local db = { seen = true, welcome = true, profile = {
        sharing = { enabled = false }, liveFeed = { enabled = false }, groupChat = { enabled = false },
    } }
    local guid = "Player-1-ADA"
    local library, ns, mock = login(db, guid, "Ada")
    local lib, book = library.Get(), library.CurrentBook()
    local state, fire = mock.state, mock.Fire
    local oldTime = time
    local now = os.time({ year = 2026, month = 12, day = 20, hour = 23, min = 59, sec = 55 })
    time = function() return now end
    local function fact(id) return library.ReadFact(lib, id) end
    local function last()
        local ids = lib.books[book].days[tonumber(date("%Y%m%d", now))]
        return fact(ids[#ids]), ids[#ids]
    end
    local function move(zone, kind, map)
        state.zone, state.instanceType, state.instanceMap = zone, kind, map
        fire("ZONE_CHANGED_NEW_AREA")
    end
    local function entries() return ns.ChronicleService.Entries() end
    local first = lib.nextId
    move("Razorfen Kraul")
    check(lib.nextId == first and not ns.ChronicleService.ZoneSeen("Razorfen Kraul"),
        "a label without a map during loading does not consume the discovery")
    state.instanceType, state.instanceMap = "party", 47
    fire("PLAYER_ENTERING_WORLD", false, false)
    mock.Advance(1.2)
    fire("ZONE_CHANGED_NEW_AREA")
    check(lib.nextId == first + 1 and fact(first).k == "instance" and fact(first).map == 47
        and fact(first).instanceType == "party" and fact(first).place == "i47" and not fact(first).with
        and #entries() == 1 and entries()[1].factId == first,
        "world entry resolves the solo discovery once and supersedes the pending zone retry")
    local rawInstance = IsInInstance
    IsInInstance = function() return mock.SECRET, mock.SECRET end
    fire("ZONE_CHANGED_NEW_AREA")
    mock.Advance(1.1)
    IsInInstance = rawInstance
    check(lib.nextId == first + 1, "an unreadable transition does not establish an exit")
    local info = GetInstanceInfo
    GetInstanceInfo = function() return "Other", "raid", 0, "", 40, 0, false, 409 end
    fire("ZONE_CHANGED_NEW_AREA")
    mock.Advance(1.1)
    GetInstanceInfo = info
    check(lib.nextId == first + 1, "conflicting client reports cannot turn a dungeon into a raid")
    state.mapZone = "Westfall"
    move("Westfall")
    check(last().k == "exit" and last().map == 47 and last().private and last().success == nil,
        "leaving without an encounter establishes neither failure nor a clear")
    move("Razorfen Kraul", "party", 47)
    check(last().k == "visit" and last().map == 47 and last().private and #entries() == 1,
        "returning the same second is a private visit with no inferred reset")
    local seen = lib.nextId
    fire("PLAYER_ENTERING_WORLD", false, false)
    fire("ZONE_CHANGED_NEW_AREA")
    check(lib.nextId == seen, "overlapping world and area events do not split a visit")
    move("Raid", "raid", 409)
    check(fact(seen).k == "exit" and fact(seen).map == 47 and fact(seen + 1).k == "instance"
        and fact(seen + 1).map == 409 and fact(seen + 1).instanceType == "raid",
        "a direct dungeon to raid transfer preserves both maps")

    state.group = { raid = true, members = { { name = "Bea", guid = "Player-1-BEA" } } }
    ns:SetOption("rememberFellows", "enabled", true)
    local feedCount, attempt = #entries(), lib.nextId
    fire("ENCOUNTER_START", 9001, "First", 9, 40)
    fire("ENCOUNTER_START", 9001, "First", 9, 40)
    check(lib.nextId == attempt + 1 and fact(attempt).k == "encounterStart"
        and fact(attempt).map == 409 and fact(attempt).size == 40 and #fact(attempt).roster == 1
        and fact(attempt).private and not ns.SharingCodecService.EncodeEntry(fact(attempt)),
        "a raid start keeps the reported size apart from observable players")
    fire("PLAYER_DEAD")
    fire("PLAYER_DEAD")
    local death = last()
    check(death.k == "death" and death.map == 409 and not death.id and death.success == nil
        and #entries() == feedCount + 1, "death echoes count once without inferring the boss or a wipe")
    fire("PLAYER_UNGHOST")
    fire("PLAYER_DEAD")
    check(#entries() == feedCount + 2 and last().k == "death" and entries()[feedCount + 1].factId ~= entries()[feedCount + 2].factId,
        "confirmed revival permits another death even in the same second")
    fire("ENCOUNTER_END", 9001, "First", 9, 40, 0)
    local failed, failID = last()
    check(failed.k == "encounterEnd" and failed.success == false and failed.private
        and #entries() == feedCount + 2 and db.fellows["Player-1-BEA"].bosses == 0,
        "an explicit unsuccessful outcome has no victory, notification or Campfire credit")
    fire("ENCOUNTER_START", 9001, "First", 9, 40)
    fire("ENCOUNTER_END", 9001, "First", 9, 40, 1)
    fire("BOSS_KILL", 9001, "First")
    local win, winID = last()
    check(win.k == "boss" and win.success and win.difficulty == 9 and win.size == 40 and win.map == 409
        and win.instanceType == "raid" and #entries() == feedCount + 3 and not entries()[#entries()].map
        and db.fellows["Player-1-BEA"].bosses == 1, "one intermediate victory with no extra fields in the feed")
    now = now + 6
    fire("ENCOUNTER_START", 9001, "First", 9, 40)
    fire("ENCOUNTER_END", 9001, "First", 9, 40, 1)
    check(last().k == "boss" and last().t == now and fact(winID).t == now - 6
        and db.fellows["Player-1-BEA"].bosses == 2, "a fresh encounter start separates quick repeat victories across midnight")
    fire("ENCOUNTER_END", 9002, mock.SECRET, mock.SECRET, mock.SECRET, mock.SECRET)
    local unknown = last()
    check(unknown.k == "encounterEnd" and unknown.id == 9002 and unknown.success == nil
        and not unknown.name and not unknown.size and not unknown.difficulty, "restricted results remain unknown")
    fire("ENCOUNTER_START", 9003, "Unfinished", 9, 40)
    now = now + 30
    fire("ENCOUNTER_START", 9003, "Unfinished", 9, 40)
    check(last().k == "encounterStart" and last().t == now,
        "a missing result cannot permanently suppress the next attempt")
    local leaving = lib.nextId
    move("Westfall")
    local exit, group
    for id = leaving, lib.nextId - 1 do
        local observation = fact(id)
        if observation.k == "exit" then exit = observation end
        if observation.k == "group" then group = observation end
    end
    check(exit and exit.map == 409 and exit.success == nil and group and group.place == "m2",
        "the group location changes independently of leaving an unfinished attempt")
    fire("BOSS_KILL", 9005, "Outdoor")
    local _, early = last()
    fire("ENCOUNTER_END", 9005, "Outdoor", 1, 5, 1)
    check(lib.nextId == early + 1 and fact(early).source == "BOSS_KILL" and fact(early).success
        and fact(early).size == 5, "an encounter result can enrich an already published victory")

    state.group = { members = { { name = "Bea", guid = "Player-1-BEA" } } }
    mock.Advance(6)
    now = now + 6
    fire("PLAYER_DEAD")
    local _, deathID = last()
    state.group.members[1] = { name = "Bea", guid = "Player-1-OTHER", dead = true }
    mock.Advance(16)
    check(not fact(deathID).fell, "a replacement with the same name cannot join an earlier death")
    state.group, state.mapZone = nil, nil
    move("Late map")
    state.instanceType, state.instanceMap = "party", 70
    mock.Advance(1.1)
    check(last().k == "instance" and last().map == 70, "the one-shot retry can resolve a late dungeon without another event")
    local before = lib.nextId
    move("Pending")
    ns:SetOption("ownJourney", "enabled", false)
    mock.Advance(2)
    fire("ENCOUNTER_START", 9004, "Disabled", 1, 5)
    fire("ENCOUNTER_END", 9004, "Disabled", 1, 5, 0)
    check(lib.nextId == before and not mock.errors, "disabling personal records cancels deferred reads and attempt logging")
    local result = ns.ChronicleAdventureService.Read(lib, book, 20261220, 20261220)
    local raid = result.adventures[3].activities[1]
    check(raid.map == 409 and raid.instanceType == "raid" and raid.exit
        and #raid.victories == 2 and raid.victories[1] == winID and #raid.finals == 0,
        "the live observer sequence keeps both raid victories on Sunday without inferring a clear")
    time = oldTime
    db = copy(db)
    library, ns, mock = login(db, guid, "Ada")
    lib, state, fire = library.Get(), mock.state, mock.Fire
    state.zone, state.instanceType, state.instanceMap = "Raid", "raid", 409
    ns:SetOption("ownJourney", "enabled", true)
    local after = lib.nextId
    fire("PLAYER_ENTERING_WORLD", false, true)
    check(fact(after).k == "reload" and fact(after + 1).k == "instanceSeen" and fact(after + 1).map == 409
        and fact(failID).success == false and fact(winID).success and not mock.errors,
        "reloading inside a raid establishes presence without an arrival and preserves both outcomes")
end
