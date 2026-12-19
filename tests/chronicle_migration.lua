return function(check, login, copy)
    local now, guid = os.time(), "Player-1-ONE"
    local function row(kind, owner)
        return { t = now - 60, k = kind, c = owner }
    end
    local function saved(entries)
        return { dataVersion = 12, seen = true, welcome = true, chronicle = { entries = entries },
            profile = { sharing = { enabled = false }, liveFeed = { sound = false } } }
    end
    local function count(t)
        local n = 0
        for _ in pairs(t) do n = n + 1 end
        return n
    end
    local boss = row("boss", "Ada")
    boss.id, boss.map, boss.first, boss.instance = 20, 33, 1, "Keep"
    boss.with, boss.fell = { "Bea", "Cai" }, { "Cai" }
    boss.r, boss.heard = { Bea = "strong" }, { Bea = true }
    local other = { t = boss.t, k = "boss", id = 20, who = "Ada", via = "Bea",
        mine = "clap", told = "fire", unread = true }
    local db = saved({ boss, copy(boss), row("joined", "Kin"), other,
        { demo = true, t = now, k = "death", c = "Ada" } })
    local ago = now - 90 * 86400
    db.groups = { { f = ago, l = ago + 2, b = 1, z = { "Keep" }, who = { B = { f = ago, l = ago + 2 } } } }
    db.fellows = { B = { name = "Bea", tag = "Private#0000", first = ago, last = ago + 2,
        times = 1, seconds = 2, bosses = 1 } }
    local service, ns, mock, lib = login(db, guid, "Ada")
    local report = lib.import
    local first, second = boss.factId, db.chronicle.entries[2].factId
    local fact = service.ReadFact(lib, first)
    local past, current = fact.book, service.CurrentBook()
    local ids = lib.books[past].days[tonumber(date("%Y%m%d", boss.t))]
    check(db.dataVersion == ns.DATA_VERSION and report.done and report.fromVersion == 12 and report.seen == 5
        and report.personal == 3 and report.external == 1 and report.demo == 1 and report.unresolved == 0,
        "upgrade reconciles every row before login")
    check(current ~= past and not lib.books[past].guid and lib.books[current].guid == guid
        and count(lib.books) == 3 and not next(lib.books[current].days),
        "an unverified book cannot block the active GUID or be claimed by name")
    check(ids[1] == first and ids[2] == second and first ~= second and fact.id == 20
        and fact.historical and not fact.arrived and fact.map == 33 and fact.first == 1
        and lib.people[fact.fell[1]].name == "Cai" and service.ReadFact(lib, db.chronicle.entries[3].factId).scope == "accountOnboarding",
        "equal legacy observations remain distinct with their original values, people and day order")
    check(not other.factId and other.unread and other.mine == "clap" and other.told == "fire"
        and boss.heard.Bea and lib.reactions[first].Bea == "strong" and lib.reactions[first] ~= boss.r
        and not ns.features.sharing.enabled and not ns:GetOption("liveFeed", "sound"),
        "relay echoes, opt-outs, read flags, deliveries and received reactions survive unchanged")
    local evidence = lib.accountHistory
    local daily = ns.ChronicleDailyService.Read(lib, past, tonumber(date("%Y%m%d", boss.t)))
    check(#daily.days[1].entries == 2 and daily.details[first].reactions.Bea == "strong"
        and daily.details[second].fact.historical and not daily.details[first].activity,
        "daily records retain migrated duplicate cards and reactions without inferring an instance visit")
    ns.FellowService.Sync({ { guid = "C", name = "Cai" } }, now, "Forest", 17)
    check(#db.groups == 1 and db.groups[1].f == now and evidence.groups[1].f == ago
        and evidence.fellows.B.seconds == 2 and not evidence.fellows.B.tag and evidence.fellows.B ~= db.fellows.B,
        "a group expiring from Campfire keeps its separate account evidence without BattleTags")
    check(ns.FellowService.Forget("B") == "Bea" and not evidence.fellows.B and not next(evidence.groups)
        and lib.people[fact.with[1]].name == "Bea",
        "explicit Campfire removal also forgets the imported account record, leaving personal observations intact")
    local previous = lib.nextId
    db.dataVersion = 12
    ns.MigrateSaved(db, "account")
    check(db.library == lib and lib.nextId == previous and ns.ChronicleMigrationService.Import(db),
        "a completed import can be retried without replaying the source")
    local mixed = saved({ row("level", "Ada Oak"), row("death", "Ada-Oak"), row("level"),
        { c = "Kin", who = "Bea", k = "level", t = now }, { k = "future", t = now },
        { k = "death", t = -1 }, [8] = row("level", "Kay"),
        [9] = { k = "boss", c = "Ada", t = now, with = { [2] = "Bea" } } })
    mixed.profile.ownJourney = { enabled = false }
    local off = login(mixed, guid, "Ada")
    local archive = mixed.library
    check(not off.CurrentBook() and archive.import.personal == 1 and archive.import.unresolved == 4
        and count(archive.unresolved) == 4 and count(archive.books) == 1 and archive.import.seen == 8,
        "both conflicting spellings, unknown and conflicting owners stay separate even across holes")
    check(archive.import.invalid == 2 and archive.import.unsupported == 1
        and mixed.chronicle.recovery[5].k == "future" and mixed.chronicle.recovery[6].t == -1
        and mixed.chronicle.recovery[9].with[2] == "Bea",
        "unsupported and malformed rows are recoverable outside the active feed")

    local entries = { row("death", "Ada") }
    for i = 1, 2001 do entries[i + 1] = { k = "level", t = now, c = "Kay", level = 2 } end
    local large = saved(entries)
    local seed = service.New(1)
    local keep = service.Identify(seed, "Player-2", "Original")
    seed.books[keep].anchor = { page = 5 }
    large.library = seed
    local fail = copy(large)
    local savedRows = fail.chronicle.entries
    fail.library.people[5] = { name = "Block" }
    local blocked = login(fail, guid, "Ada")
    check(fail.dataVersion == 12 and not blocked.Get() and not fail.library.import
        and fail.chronicle.entries == savedRows and #savedRows == 2002 and not savedRows[1].factId
        and fail.library.nextId == 2 and not next(fail.library.facts),
        "a mid-import collision publishes nothing and suppresses feed cleanup")
    fail.library.people[5] = nil
    local retry = login(fail, guid, "Ada")
    local imported = retry.Get()
    check(imported.import.personal == 2002 and count(imported.facts) == 2002
        and #fail.chronicle.entries == 2000 and retry.ReadFact(imported, savedRows[1].factId).k == "death"
        and imported.books[keep].anchor.page == 5, "retry preserves existing IDs and imports before trimming")
    local newer = saved({ row("death", "Ada") })
    newer.library = { schema = 55 }
    local incompatible = login(newer, guid, "Ada")
    check(not incompatible.Get() and newer.library.schema == 55 and newer.dataVersion == 12
        and not newer.chronicle.entries[1].factId, "an unknown library blocks migration without changing its source")
    local demo = saved({ row("level", "Ada") })
    login(demo, guid, "Ada", { demo = true })
    check(demo.dataVersion == 12 and not demo.library, "demo login never migrates the real account")

    db = copy(db)
    service, ns, mock = login(db, guid, "Ada")
    lib = service.Get()
    local feed = ns.ChronicleService
    check(lib.nextId == previous and service.CurrentBook() == current and count(lib.facts) == 3,
        "reload does not import history twice")
    local a, b = { t = now, milestone = "one", count = 5 }, { t = now, milestone = "two", count = 10 }
    local original = ns.SharingCodecService.EncodeEntry({ k = "milestone", t = now, milestone = "one", count = 5 })
    check(feed.Add("milestone", a) and feed.Add("milestone", b)
        and not feed.Add("milestone", { t = now, milestone = "one", count = 5 })
        and count(lib.facts) == 5 and service.ReadFact(lib, a.factId).book == current and service.ReadFact(lib, b.factId).arrived,
        "only accepted personal events are archived and marks distinguish simultaneous events")
    check(ns.SharingCodecService.EncodeEntry(a) == original,
        "a stable local fact link never changes the wire payload")
    mock.state.playerGUID = "Player-OTHER"
    check(not feed.Receive(now, "milestone", { milestone = "one" }, "Bea", "heart")
        and not a.r and not lib.reactions[a.factId] and #feed.OwnSince(now - 1, 10) == 0,
        "a namesake cannot send another verified character's history or accept their reaction")
    mock.state.playerGUID = guid
    check(not feed.Add("level", { who = mock.SECRET }) and count(lib.facts) == 5,
        "a restricted author cannot be mistaken for the player")
    feed.Receive(now, "milestone", { milestone = "one" }, "Bea", "clap")
    check(lib.reactions[a.factId].Bea == "clap" and lib.reactions[a.factId] ~= a.r and not lib.reactions[b.factId],
        "live reactions follow the accepted feed event")
    db = copy(db)
    service, ns, mock = login(db, guid, "Ada")
    feed, lib = ns.ChronicleService, service.Get()
    feed.Receive(now, "milestone", { milestone = "one" }, "Bea", "heart")
    check(lib.reactions[a.factId].Bea == "heart", "reaction edits survive independent deserialization")
    feed.Receive(now, "milestone", { milestone = "one" }, "Bea", nil)
    check(not lib.reactions[a.factId], "retraction removes only the target's reaction")
    ns:SetOption("ownJourney", "enabled", false)
    feed.Add("joined", { t = now })
    check(count(lib.facts) == 5, "sharing cannot start personal recording after opt-out")
    ns:SetOption("ownJourney", "enabled", true)
    mock.state.playerGUID = mock.SECRET
    local hidden = { t = now - 1, zone = "Keep" }
    feed.Add("zone", hidden)
    check(lib.unresolved[hidden.factId].reason == "identity" and count(lib.facts) == 5,
        "a restricted player identity keeps the observation outside all books")
    mock.state.playerGUID = guid
    local death = { t = now - 2, with = { "Bea", "New" } }
    feed.Add("death", death)
    local new = service.ReadFact(lib, death.factId).with[2]
    death.fell = { "New" }
    service.UpdateFallen(death)
    check(service.ReadFact(lib, death.factId).fell[1] == new, "a later death observation updates the same archived fact")
    local day = lib.books[current].days
    ns:SetOption("general", "language", "deDE")
    check(lib.books[current].days == day and lib.people[new].name == "New", "language changes preserve the archive")
    check(service.DeleteFact(death.factId) and not lib.facts[death.factId] and not lib.people[new]
        and lib.people[fact.with[1]] and not service.DeleteFact(death.factId), "deletion keeps shared people only")
    for _, entry in ipairs(feed.Entries()) do assert(entry.factId ~= death.factId) end
    local retained = db.chronicle.entries
    for i = 1, 1002 do retained[#retained + 1] = { t = now, k = "level", who = "Kay" } end
    feed.Add("level", { t = now, who = "Zed", level = 22 })
    local outside = 0
    for _, entry in ipairs(retained) do if entry.who then outside = outside + 1 end end
    check(outside == 1000 and count(lib.facts) == 5 and lib.reactions[first].Bea == "strong",
        "the external cap never removes a personal fact or archived reaction")
    for i = 1, 2000 do retained[#retained + 1] = { t = now, k = "level", c = "Kay" } end
    local late = { t = now - 3600 }
    feed.Add("death", late)
    check(#retained == 2000 and lib.facts[late.factId] and retained[1] ~= late,
        "a late record can be evicted immediately without losing its fact")
    local notifications = 0
    ns:On("CHRONICLE_REACTION", function() notifications = notifications + 1 end)
    feed.Receive(now, "milestone", {}, "Bea", "heart")
    check(not lib.reactions[a.factId] and not lib.reactions[b.factId], "ambiguous late reaction is ignored")
    feed.Receive(now, "milestone", { milestone = "two" }, "Bea", "heart")
    check(lib.reactions[b.factId].Bea == "heart" and notifications == 0 and #retained == 2000,
        "a unique reaction after eviction is stored silently")
    mock.state.playerGUID = "Player-OTHER"
    feed.Receive(now, "milestone", { milestone = "two" }, "Bea", nil)
    check(lib.reactions[b.factId].Bea == "heart", "a different GUID cannot change an evicted memory")
    mock.state.playerGUID = guid
    local beforeReset = lib.nextId
    check(service.ResetBook(current) and not next(lib.books[current].days) and not lib.reactions[b.factId]
        and lib.facts[first] and lib.reactions[first].Bea == "strong", "reset affects one character book only")
    db = copy(db)
    service = login(db, guid, "Ada")
    check(service.Get().nextId == beforeReset and count(db.library.facts) == 3
        and not db.library.facts[death.factId], "reset and deletion survive reload without recycling IDs")

    -- Drive the real delayed party observation through the feature.
    local fresh = { seen = true, welcome = true }
    service, ns, mock = login(fresh, guid, "Ada")
    mock.state.group = { members = { { guid = "Player-2", name = "Bea", level = 15, class = "MAGE" } } }
    mock.Advance(6)
    mock.Fire("PLAYER_DEAD")
    local own = ns.ChronicleService.Entries()[1]
    mock.state.group.members[1].dead = true
    mock.Advance(15)
    local recorded = service.ReadFact(fresh.library, own.factId)
    check(recorded.fell[1] == recorded.with[1] and count(fresh.library.facts) == 1 and not mock.errors,
        "the delayed party check adds the fallen companion without recording another death")
end
