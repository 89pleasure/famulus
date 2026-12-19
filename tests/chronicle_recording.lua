-- Isolated client. The private observation must survive a delayed, missing
-- or evicted feed entry without inferring context from the later world.
return function(check, login, copy)
    local db = { seen = true, welcome = true, profile = {
        sharing = { enabled = false }, liveFeed = { enabled = false }, groupChat = { enabled = false },
    } }
    local guid = "Player-1-ADA"
    local library, ns, mock = login(db, guid, "Ada")
    local lib, book = library.Get(), library.CurrentBook()
    local recording, feed, codec = ns.ChronicleRecordingService, ns.ChronicleService, ns.SharingCodecService
    local originalTime = time
    local clock = os.time({ year = 2026, month = 12, day = 20, hour = 23, min = 59, sec = 59 })
    time = function() return clock end
    local changes = 0
    ns:On("CHRONICLE_CHANGED", function(entry) if entry then changes = changes + 1 end end)
    local first = lib.nextId
    for _, values in ipairs({ { who = "Other" }, { via = "Relay" }, { demo = true },
        { who = mock.SECRET }, { factId = 123 }, { c = "Other" }, { t = clock } }) do
        check(not recording.Capture("level", values, "PLAYER_LEVEL_UP") and lib.nextId == first,
            "a live observer cannot supply ownership, transport, demo or timing metadata")
    end
    check(not recording.Capture("invalid", {}, "test") and not recording.Capture("level", {}, mock.SECRET)
        and lib.nextId == first, "unknown observations and restricted sources cannot allocate facts")
    local hidden, private = recording.Capture("level", { level = 22, zone = mock.SECRET,
        alias = "Secret", tag = "Private#0000", r = { Bea = "strong" } }, "PLAYER_LEVEL_UP")
    check(hidden and private.private and not private.zone and not private.alias and not private.tag
        and not lib.reactions[hidden.factId] and #feed.Entries() == 0 and changes == 0
        and not feed.Receive(clock, "level", {}, "Bea", "strong"), "private recording creates no card or reaction target")
    check(library.DeleteFact(hidden.factId) and not feed.Publish(hidden), "deleted observations cannot be published later")

    mock.state.zone, mock.state.instanceType, mock.state.instanceMap = "The Deadmines", "party", 36
    mock.state.group = { members = { { guid = "Player-1-BEA", name = "Bea" } } }
    ns:SetOption("rememberFellows", "enabled", true)
    mock.state.statistics = { [63570] = "1" }
    mock.Fire("ZONE_CHANGED_NEW_AREA")
    local before, at = changes, clock
    local vanCleef = "Creature-0-1-36-1-639-0000000001"
    local id = lib.nextId
    mock.Fire("UNIT_DIED", vanCleef)
    mock.Fire("PARTY_KILL", guid, vanCleef)
    local fact = library.ReadFact(lib, id)
    check(fact and fact.id == 2747 and fact.t == at and fact.arrived == at and fact.source == "UNIT_DIED"
        and fact.place == "i36" and fact.private and changes == before,
        "the first signal records the win before either the name or statistics arrive")
    local nextId = lib.nextId
    mock.state.group, mock.state.zone, mock.state.instanceMap = nil, "Another place", 70
    mock.Fire("GROUP_ROSTER_UPDATE")
    clock = at + 1
    mock.Fire("ENCOUNTER_END", 2747, "Edwin van Cleef", 1, 5, 1)
    clock = at + 2
    mock.Advance(2.1)
    local card = feed.Entries()[#feed.Entries()]
    fact = library.ReadFact(lib, id)
    local sunday = lib.books[book].days[20261220]
    local companion = db.fellows["Player-1-BEA"]
    local kill = companion.days[20261220].k[1]
    check(companion.bosses == 1 and kill.n == "Edwin van Cleef" and kill.t == at and kill.z == "The Deadmines",
        "Campfire counts the original party once and accepts a localized name even after disbanding")
    local departure = library.ReadFact(lib, nextId)
    check(departure and departure.k == "group" and departure.scope == "solo" and departure.private
        and #departure.roster == 0 and sunday[#sunday] == nextId,
        "the group ends before publication without moving the original victory")
    check(changes == before + 1 and nextId + 1 == lib.nextId and sunday[#sunday - 1] == id
        and not lib.books[book].days[20261221] and not fact.private and card.factId == id
        and fact.t == at and card.t == at and fact.name == "Edwin van Cleef" and fact.map == 36
        and lib.people[fact.with[1]].name == "Bea" and card.with[1] == "Bea"
        and lib.people[fact.roster[1].ref].guid == "Player-1-BEA" and fact.roster[1].visible and not card.roster
        and fact.success and fact.difficulty == 1 and fact.size == 5
        and fact.killCount == 1 and fact.statisticAt == clock and card.firstEver == 1 and not fact.firstEver,
        "enrichment after midnight keeps the original event, group, place, time and day")
    local wire = codec.EncodeEntry(card)
    check(not wire:find("Bea") and not wire:find("UNIT_DIED") and not wire:find("factId")
        and not wire:find("killCount") and not wire:find("i36"), "observation context stays local")
    check(not feed.Publish(card) and changes == before + 1, "an entry can only be published once")
    check(feed.Receive(at, "boss", {}, "Bea", "heart") == card and lib.reactions[id].Bea == "heart",
        "an older client can still react to a single victory without game identifiers")

    clock = at + 10
    local a = lib.nextId
    mock.Fire("ENCOUNTER_END", 9871, "A", 1, 5, 1)
    local b = lib.nextId
    mock.Fire("ENCOUNTER_END", 9872, "B", 1, 5, 1)
    mock.Fire("BOSS_KILL", 9871, "A")
    local monday = lib.books[book].days[20261221]
    check(#monday == 2 and monday[1] == a and monday[2] == b and a ~= b and changes == before + 3
        and not recording.Add("boss", { id = 9871 }, "BOSS_KILL"), "two wins in one second survive echoes in order")
    local _, marks = codec.DecodeReaction(tostring(clock), "id=9871;factId=7", "boss")
    check(marks.id == 9871 and not marks.factId and not feed.Receive(clock, "boss", {}, "Bea", "heart")
        and feed.Receive(clock, "boss", marks, "Bea", "strong").factId == a
        and lib.reactions[a].Bea == "strong" and not lib.reactions[b], "only a unique marked reaction reaches a simultaneous win")
    local entries = feed.Entries()
    table.remove(entries, #entries - 1)
    check(not feed.Receive(clock, "boss", {}, "Bea", "heart") and not lib.reactions[b]
        and feed.Receive(clock, "boss", marks, "Bea", "heart").id == 9871 and lib.reactions[a].Bea == "heart",
        "a legacy reaction remains ambiguous after one of two cards expires")
    check(feed.Add("boss", { who = "Cai", t = clock, id = 11 }) and feed.Add("boss", { who = "Cai", t = clock, id = 12 })
        and not feed.Add("boss", { who = "Cai", t = clock, id = 11 }) and #monday == 2,
        "friends' simultaneous victories stay distinct and outside the archive")
    mock.Fire("ACHIEVEMENT_EARNED", 51, false)
    mock.Fire("ACHIEVEMENT_EARNED", 52, false)
    mock.Fire("ACHIEVEMENT_EARNED", 51, false)
    check(#monday == 4 and library.ReadFact(lib, monday[3]).id == 51 and library.ReadFact(lib, monday[4]).id == 52,
        "game identifiers also distinguish simultaneous challenges")

    clock = at + 60
    local pending = lib.nextId
    mock.Fire("ENCOUNTER_END", 2940, "Thermaplugg", 1, 5, 1)
    local size = #entries
    ns:SetOption("ownJourney", "enabled", false)
    mock.Advance(3)
    check(library.ReadFact(lib, pending).private and #entries == size and not recording.Capture("level", {}, "test"),
        "switching off stops pending publication and new recording without losing an observed victory")
    check(not mock.errors, table.concat(mock.errors or {}, "\n"))
    time = originalTime
    local restored, other = login(copy(db), guid, "Ada")
    local saved = restored.Get()
    local win = restored.ReadFact(saved, id)
    check(win.place == "i36" and win.t == at and win.killCount == 1
        and restored.ReadFact(saved, pending).private and saved.reactions[a].Bea == "heart"
        and other.ChronicleService.Receive(at + 10, "boss", marks, "Bea", nil).id == 9871
        and not saved.reactions[a], "reload preserves context, silent facts and unambiguous late withdrawal")
end
