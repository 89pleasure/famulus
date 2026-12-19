-- Phase 2.2. World entry flags and guild status are independent evidence.
-- Keep tests separate from the feed and from later session interpretation.
return function(check, login, copy)
    local guid = "Player-1-ADA"
    local db = { seen = true, welcome = true, profile = {
        sharing = { enabled = false }, liveFeed = { enabled = false }, groupChat = { enabled = false },
    } }
    local service, ns, mock = login(db, guid, "Ada")
    local lib, book = service.Get(), service.CurrentBook()
    local originalTime = time
    local now = os.time({ year = 2026, month = 12, day = 20, hour = 23, min = 30, sec = 0 })
    time = function() return now end
    local first = lib.nextId
    local function fact(id) return service.ReadFact(lib, id) end
    local changes = 0
    ns:On("CHRONICLE_CHANGED", function() changes = changes + 1 end)
    local function enter(initial, reload) mock.Fire("PLAYER_ENTERING_WORLD", initial, reload) end
    enter(nil, nil)
    enter(false, false)
    enter(true, true)
    enter(mock.SECRET, false)
    enter(true, mock.SECRET)
    check(lib.nextId == first, "transfers and ambiguous flags cannot establish login or reload")
    mock.state.guild, mock.state.guildName = {}, "Travelers"
    enter(true, false)
    enter(true, false)
    enter(false, false)
    local start = fact(first)
    check(start.k == "login" and start.t == now and start.source == "PLAYER_ENTERING_WORLD"
        and start.level == 17 and start.guild == "Travelers" and start.private and lib.nextId == first + 1,
        "an initial world entry records a level and guild snapshot once without asserting a gain or join")

    local function update(unit) mock.Fire("PLAYER_GUILD_UPDATE", unit) end
    update("player")
    mock.state.guildName = "Other"
    update("party1")
    update(mock.SECRET)
    local inGuild, info = IsInGuild, GetGuildInfo
    IsInGuild = function() return mock.SECRET end
    update("player")
    IsInGuild = function() return false end
    GetGuildInfo = function() return "Other" end
    update("player")
    IsInGuild = inGuild
    GetGuildInfo = function() return mock.SECRET end
    update("player")
    GetGuildInfo = function() return nil end
    update("player")
    GetGuildInfo = info
    check(lib.nextId == first + 1, "other units, hidden, inconsistent and loading guild data produce no transitions")
    update("player")
    update("player")
    mock.state.guild = nil
    update("player")
    update("player")
    mock.state.guild = {}
    update(nil)
    check(lib.nextId == first + 4 and fact(first + 1).guild == "Other"
        and fact(first + 2).guild == false and fact(first + 3).guild == "Other"
        and fact(first + 3).source == "PLAYER_GUILD_UPDATE",
        "retain ordered same-second changes including explicit guildlessness and a return")
    check(changes == 0 and #ns.ChronicleService.Entries() == 0 and not ns.SharingCodecService.EncodeEntry(start)
        and not ns.ChronicleService.Receive(now, "login", {}, "Bea", "heart")
        and not service.Publish({ k = "login", t = now, factId = first }) and fact(first).private,
        "presence and own guild records never become feed entries, messages or reaction targets")

    local progress = lib.nextId
    mock.Fire("PLAYER_LEVEL_UP", mock.SECRET)
    mock.Fire("PLAYER_LEVEL_UP", 0)
    mock.Fire("ACHIEVEMENT_EARNED", mock.SECRET, false)
    mock.Fire("ACHIEVEMENT_EARNED", 501, mock.SECRET)
    mock.Fire("PLAYER_LEVEL_UP", 18)
    mock.Fire("PLAYER_LEVEL_UP", 18)
    mock.Fire("PLAYER_LEVEL_UP", 19)
    check(lib.nextId == progress + 2 and fact(progress).level == 18 and fact(progress + 1).level == 19
        and fact(progress).source == "PLAYER_LEVEL_UP", "distinct gains survive in one second without invalid rows or echoes")
    mock.state.mapZone, mock.state.onTaxi = "Redridge Mountains", true
    mock.Fire("ZONE_CHANGED_NEW_AREA")
    check(lib.nextId == progress + 2, "flying over a zone does not discover it")
    mock.state.onTaxi = false
    mock.Fire("ZONE_CHANGED_NEW_AREA")
    mock.state.mapZone = "Same area in another locale"
    mock.Fire("ZONE_CHANGED_NEW_AREA")
    local area = fact(progress + 2)
    check(area.k == "zone" and area.place == "m2" and area.zone == "Redridge Mountains" and lib.nextId == progress + 3,
        "a new zone is archived once by stable map key even when its label changes")
    mock.state.professions = { { name = "Mining", rank = 1, id = 186 } }
    mock.Fire("SKILL_LINES_CHANGED")
    mock.state.professions[1].rank = 76
    mock.Fire("SKILL_LINES_CHANGED")
    check(fact(progress + 3).k == "profession" and fact(progress + 3).skill == 186
        and fact(progress + 4).k == "skill" and fact(progress + 4).rank == 75,
        "profession and observed threshold remain separate facts")
    local count = lib.nextId
    ns:SetOption("ownJourney", "enabled", false)
    mock.state.professions[1].rank = 152
    ns:SetOption("ownJourney", "enabled", true)
    mock.Fire("SKILL_LINES_CHANGED")
    check(lib.nextId == count and FamulusCharDB.skills[186] == 152,
        "a higher rank after opting back in updates the baseline without inventing a gain")
    local spells = C_SpellBook
    C_SpellBook = { IsSpellKnown = function() return mock.SECRET end }
    mock.Fire("SPELLS_CHANGED")
    C_SpellBook = spells
    check(lib.nextId == count, "restricted spell knowledge cannot become an ability gain")
    now = now + 3600
    enter(false, false)
    check(lib.nextId == count, "an hour without events and a loading screen do not establish absence")
    mock.Fire("PLAYER_LOGOUT")
    mock.Fire("PLAYER_LOGOUT")
    check(lib.nextId == count + 1 and fact(count).k == "logout" and fact(count).private
        and fact(count).t == now and fact(count).source == "PLAYER_LOGOUT" and fact(count).book == book,
        "the client exit signal is kept once without a reason or a session decision")
    check(not mock.errors, table.concat(mock.errors or {}, "\n"))
    time = originalTime

    db = copy(db)
    service, ns, mock = login(db, guid, "Ada")
    lib = service.Get()
    time = function() return now + 3 end
    enter(false, true)
    time = originalTime
    local reload = fact(count + 1)
    check(reload.k == "reload" and reload.book == book and reload.guild == false
        and reload.t == now + 3 and fact(first + 2).guild == false and fact(count).k == "logout"
        and fact(progress + 2).place == "m2", "reload keeps private evidence and earlier progress across midnight")
    ns:SetOption("ownJourney", "enabled", false)
    local stopped = lib.nextId
    mock.state.guild = {}
    update("player")
    mock.Fire("PLAYER_LOGOUT")
    mock.Fire("PLAYER_LEVEL_UP", 20)
    check(lib.nextId == stopped, "recording opt-out also suppresses membership and logout observations")
    ns:SetOption("ownJourney", "enabled", true)
    enter(false, false)
    check(lib.nextId == stopped, "re-enabling recording is not a return")
    ns:SetOption("categories", "chronicle", false)
    update("player")
    mock.Fire("PLAYER_LOGOUT")
    check(lib.nextId == stopped and not mock.errors, "the category switch stops all private signals immediately")
    ns:SetOption("categories", "chronicle", true)

    service, ns, mock = login(copy(db), "Player-1-BEA", "Bea")
    lib = service.Get()
    local other = service.CurrentBook()
    local id = lib.nextId
    enter(true, false)
    check(other ~= book and fact(id).book == other and fact(first).book == book
        and fact(id).k == "login" and not mock.errors, "switching character adds no synthetic logout to the previous book")
    local hidden = { seen = true, welcome = true }
    service, ns, mock = login(hidden, guid, "Ada", { secret = true })
    enter(true, false)
    update("player")
    mock.Fire("PLAYER_LOGOUT")
    check(not hidden.library and not mock.errors, "no unverified character receives private guild or presence evidence")
end
