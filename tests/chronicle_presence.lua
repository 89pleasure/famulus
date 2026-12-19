-- Character-owned line-ups. The only persisted identity is a readable
-- character GUID plus the observed display name, independent of Campfire TTL.
return function(check, login, copy)
    local guid = "Player-1-ADA"
    local db = { seen = true, welcome = true, profile = {
        sharing = { enabled = false }, liveFeed = { enabled = false }, groupChat = { enabled = false },
    } }
    local library, ns, mock = login(db, guid, "Ada")
    local lib, book = library.Get(), library.CurrentBook()
    local state, fire = mock.state, mock.Fire
    local oldTime = time
    local t = os.time()
    time = function() return t end
    local function fact(id) return library.ReadFact(lib, id) end
    local function last()
        local ids = lib.books[book].days[tonumber(date("%Y%m%d", t))]
        return fact(ids[#ids]), ids[#ids]
    end
    local a = { name = "Sam", guid = "Player-1-A" }
    local b = { name = "Sam", guid = "Player-1-B", offline = true }
    state.group = { members = { b, a } }
    state.mapZone = "Westfall"
    state.unitMaps = { party2 = 2 }
    local first = lib.nextId
    fire("GROUP_ROSTER_UPDATE")
    check(lib.nextId == first and not db.fellows, "no new named history with Campfire recording off")
    ns:SetOption("rememberFellows", "enabled", true)
    local row = fact(first)
    local aa, bb = row.roster[1], row.roster[2]
    check(row.k == "group" and row.private and row.scope == "party" and row.book == book and not row.partial
        and aa.ref ~= bb.ref and lib.people[aa.ref].guid == a.guid and lib.people[bb.ref].guid == b.guid
        and aa.online and row.place == "m2" and aa.place == "m2" and bb.online == false and bb.place == nil
        and db.fellows[a.guid] and not db.fellows[b.guid], "same name, distinct GUIDs and explicit offline membership")
    local count = lib.nextId
    state.group.members = { a, b }
    state.unitMaps = { party1 = 2 }
    fire("GROUP_ROSTER_UPDATE")
    fire("UNIT_NAME_UPDATE", "party1")
    fire("UNIT_AREA_CHANGED", "target")
    fire("UNIT_CONNECTION", mock.SECRET, true)
    check(count == lib.nextId and #ns.ChronicleService.Entries() == 0,
        "slot reordering, unrelated units and repeated reports are silent")
    b.offline = nil
    fire("UNIT_CONNECTION", "party2", true)
    check(last().roster[2].online and not last().roster[2].place and db.fellows[b.guid],
        "a connection alone never puts a companion in the player's zone")
    state.unitMaps.party2 = 1450
    fire("UNIT_AREA_CHANGED", "party2")
    check(last().roster[2].place == "m1450" and last().place == "m2", "member and player maps remain independent")
    state.unitMaps.party2 = mock.SECRET
    local connected = UnitIsConnected
    UnitIsConnected = function(unit) if unit == "party1" then return mock.SECRET end return connected(unit) end
    fire("GROUP_ROSTER_UPDATE")
    check(last().roster[1].online == nil and not last().roster[1].place and not last().roster[2].place,
        "restricted status stays unknown and a secret map cannot leak")
    UnitIsConnected = connected
    state.unitMaps.party2 = 2
    b.name = "Renamed"
    fire("UNIT_NAME_UPDATE", "party2")
    local renamed = last().roster[2].ref
    check(renamed ~= bb.ref and lib.people[renamed].guid == lib.people[bb.ref].guid
        and lib.people[bb.ref].name == "Sam" and lib.people[renamed].name == "Renamed",
        "a rename preserves the original observation under the same character GUID")
    state.group.members[3] = { name = "Hidden", guid = mock.SECRET }
    fire("GROUP_ROSTER_UPDATE")
    check(last().partial and #last().roster == 2, "one unreadable slot leaves a partial roster")
    state.group.members[3] = nil
    fire("GROUP_ROSTER_UPDATE")
    check(not last().partial, "a complete roster replaces no earlier evidence")
    fire("PLAYER_LEVEL_UP", 18)
    local level, levelID = last()
    local card = ns.ChronicleService.Entries()[1]
    check(level.k == "level" and #level.roster == 2 and level.roster[2].ref == renamed and not card.roster
        and card.factId == levelID and not ns.SharingCodecService.EncodeEntry(card):find("Renamed")
        and not ns.SharingCodecService.EncodeEntry(row), "the personal gain has private context absent from the wire")
    state.mapZone = "New area"
    local map = C_Map.GetBestMapForUnit
    C_Map.GetBestMapForUnit = function(unit) if unit == "player" then return 1431 end return map(unit) end
    fire("ZONE_CHANGED_NEW_AREA")
    local discovery = fact(ns.ChronicleService.Entries()[2].factId)
    check(discovery.k == "zone" and discovery.place == "m1431" and discovery.roster[1].place == "m2"
        and fact(levelID).place == "m2", "the player reaching a new zone does not move anyone else")
    C_Map.GetBestMapForUnit = map
    state.instanceType, state.instanceMap = "party", 47
    b.far = true
    fire("PLAYER_ENTERING_WORLD", false, false)
    check(last().place == "i47" and last().roster[1].visible and not last().roster[2].visible
        and not last().roster[1].place, "only positive visibility supports proximity inside an instance")
    state.instanceType, state.instanceMap = nil, nil
    state.group = nil
    fire("GROUP_ROSTER_UPDATE")
    local stop = last()
    count = lib.nextId
    fire("GROUP_ROSTER_UPDATE")
    check(stop.scope == "solo" and #stop.roster == 0 and count == lib.nextId,
        "a confirmed group end is recorded once even after several changes in one second")
    check(ns.FellowService.Forget(b.guid) and not lib.people[renamed] and not lib.people[bb.ref]
        and not lib.books[book].companions[renamed] and fact(levelID).partial
        and #fact(levelID).roster == 1 and fact(levelID).roster[1].ref == aa.ref
        and fact(first).roster[1].ref == aa.ref, "forgetting one GUID removes all its verified labels only")
    state.group = { members = { a, b } }
    state.instanceType = "pvp"
    fire("GROUP_ROSTER_UPDATE")
    check(count == lib.nextId, "no battleground line-up or invented group start")
    state.instanceType = nil
    state.friends = { { guid = a.guid, name = a.name } }
    ns:SetOption("rememberFellows", "friendsOnly", true)
    check(last().partial and #last().roster == 1 and last().roster[1].ref == aa.ref,
        "only eligible companions are recorded under the social filter")
    ns:SetOption("rememberFellows", "raids", false)
    state.group.raid = true
    fire("GROUP_ROSTER_UPDATE")
    check(last().scope == "unknown" and last().partial and #last().roster == 0,
        "an excluded raid interrupts observation without claiming a departure")
    local raid = {}
    for i = 1, 39 do raid[i] = { name = "Member " .. i, guid = "Player-1-R" .. i } end
    state.group.members = raid
    ns:SetOption("rememberFellows", "friendsOnly", false)
    count = lib.nextId
    ns:SetOption("rememberFellows", "raids", true)
    local raidFact, raidID = last()
    check(raidID == count and raidFact.scope == "raid" and #raidFact.roster == 39 and not raidFact.partial
        and lib.nextId == count + 40, "a full raid reserves the fact and 39 verified members without counting self")
    count = lib.nextId
    for _ = 1, 10 do fire("GROUP_ROSTER_UPDATE") end
    check(lib.nextId == count, "ten unchanged raid updates add no observations")
    ns:SetOption("categories", "chronicle", false)
    state.group.members[1].offline = true
    fire("UNIT_CONNECTION", "raid2", false)
    check(lib.nextId == count and not ns.FellowService.IsTogether(raid[1].guid),
        "Campfire still updates while Chronicle is disabled")
    ns:SetOption("categories", "chronicle", true)
    ns:SetOption("categories", "campfire", false)
    count = lib.nextId
    fire("GROUP_ROSTER_UPDATE")
    fire("PLAYER_LEVEL_UP", 19)
    check(lib.nextId == count + 1 and last().k == "level" and not last().roster,
        "Campfire opt-out keeps ordinary personal recording available")
    check(not mock.errors, table.concat(mock.errors or {}, "\n"))
    time = oldTime
    db.groups, db.fellows = nil, nil
    library, ns, mock = login(copy(db), guid, "Ada")
    lib = library.Get()
    check(#fact(raidID).roster == 39 and fact(first).roster[1].ref == aa.ref
        and lib.people[aa.ref].guid == a.guid and not lib.people[renamed], "reload survives Campfire expiry and explicit cleanup")
    check(library.DeleteFact(first) and lib.people[aa.ref] and library.ResetBook(book)
        and not next(lib.people) and not next(lib.dictionary), "reset frees the last roster, people and dictionary contents")
end
