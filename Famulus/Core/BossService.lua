-- BossService: which boss the player's group has just defeated, told once.
--
-- Forever's dungeons send no BOSS_KILL (in game, 2026-11-29), so the service
-- listens on several ways:
--   1. ENCOUNTER_END won, or BOSS_KILL: the encounter ID and its name.
--   2. UNIT_DIED and PARTY_KILL inside a dungeon or raid: the NPC ID in the
--      dead unit's GUID (BossService.creatures, Core/Data/BossCreatures.lua).
--      The client may make that GUID secret there; then this way says nothing.
--   3. Looting a boss (LOOT_OPENED): a boss that fell out of reach of the other
--      ways, told only if no way told it in this run of the instance.
-- Every way names a boss by one ID: the last encounter ID of its NPC, so a
-- boss with a Classic Era and a Forever row is one boss.
--
-- A feature hears the bosses by a method feature:OnBoss(encounterID, name).
-- The service listens only while such a feature is on, ways 2 and 3 only
-- inside a dungeon or raid. In developer mode every boss writes a line BOSS
-- with the way it came by into the devLog.

local _, ns = ...

local BossService = {}
ns.BossService = BossService

local ECHO = 30 -- seconds; the ways tell one kill together, never the same boss again this soon
-- shortcut: a second run of the same instance within the hour keeps the first run's kills, so a
-- boss only its loot tells is not counted there; a reset cannot be seen (the copy's ID is secret).
local RESUME = 3600 -- seconds outside after which an instance's kills are forgotten (a corpse run is no new run)

local EVENTS = { "ENCOUNTER_END", "BOSS_KILL", "ZONE_CHANGED_NEW_AREA" }
local INSIDE = { "UNIT_DIED", "PARTY_KILL", "LOOT_OPENED" }
local NAMED_UNITS = { "target", "mouseover", "focus" }

local listening, inside = false, false
local instance, leftAt
local killed = {} -- [encounter ID] = time() it was told, in this run of the instance

-- [encounter ID] = the boss's row in BossService.creatures, built on first use.
local byEncounter
local function Row(encounterID)
    if not byEncounter then
        byEncounter = {}
        for _, row in pairs(BossService.creatures or {}) do
            for _, id in ipairs(row) do
                byEncounter[id] = row
            end
        end
    end
    return byEncounter[encounterID]
end

-- The boss's NPC ID from a creature's GUID ("Creature-0-1-2-3-<npc>-<spawn>").
local function NpcOf(guid)
    if ns.IsSecret(guid) or type(guid) ~= "string" then
        return nil
    end
    local kind, npc = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
    if kind ~= "Creature" and kind ~= "Vehicle" then
        return nil
    end
    return tonumber(npc)
end

-- The name the client gives a unit with this GUID the player has in sight,
-- in the client's language.
local function NameOf(guid)
    for _, unit in ipairs(NAMED_UNITS) do
        local seen = UnitGUID(unit)
        if not ns.IsSecret(seen) and seen == guid then
            local name = UnitName(unit)
            return ns.ChatService.IsPlainText(name) and name or nil
        end
    end
    return nil
end

local function Tell(way, id, name, late)
    if not ns.IsSecret(id) and type(id) == "number" then
        local row = Row(id)
        id = row and row[#row] or id
    else
        id = nil
    end
    local key, now = id or 0, time()
    local at = killed[key]
    if at and (late or now - at < ECHO) then
        return
    end
    killed[key] = now
    ns:DevLog("BOSS", way)
    for _, feature in ipairs(ns.featureList) do
        if feature.enabled and feature.OnBoss then
            ns.safecall(feature.OnBoss, feature, id, name)
        end
    end
end

-- A dead creature: told if it is a boss. UNIT_DIED comes before ENCOUNTER_END,
-- which names the boss in the client's language; it gets a moment to come first.
local WAIT = 1 -- seconds
local function Died(way, guid, late)
    local npc = NpcOf(guid)
    local row = npc and BossService.creatures and BossService.creatures[npc]
    if not row then
        return
    end
    local name = NameOf(guid) or row.name
    if late then
        Tell(way, row[#row], name, true)
    else
        C_Timer.After(WAIT, function()
            Tell(way, row[#row], name)
        end)
    end
end

-- A loot slot can come from several corpses (area loot): GUID, count, GUID, count, ...
local function Looted(...)
    for i = 1, select("#", ...), 2 do
        Died("LOOT_OPENED", (select(i, ...)), true)
    end
end

local handlers = {}

function handlers.ENCOUNTER_END(_, _, id, name, _, _, success)
    if not ns.IsSecret(success) and success == 1 then
        Tell("ENCOUNTER_END", id, name)
    end
end

function handlers.BOSS_KILL(_, _, id, name)
    Tell("BOSS_KILL", id, name)
end

function handlers.UNIT_DIED(_, _, guid)
    Died("UNIT_DIED", guid)
end

function handlers.PARTY_KILL(_, _, _, guid)
    Died("PARTY_KILL", guid)
end

function handlers.LOOT_OPENED()
    if not (GetNumLootItems and GetLootSourceInfo) then
        return
    end
    local count = GetNumLootItems()
    if ns.IsSecret(count) or type(count) ~= "number" then
        return
    end
    for slot = 1, count do
        Looted(GetLootSourceInfo(slot))
    end
end

-- Inside a dungeon or a raid the other ways listen too. Entering another
-- instance, or the same one after a long time outside, starts a new run.
function handlers.ZONE_CHANGED_NEW_AREA()
    local now = false
    if IsInInstance then
        local isIn, kind = IsInInstance()
        now = not ns.IsSecret(isIn) and isIn and ns.ChatService.IsPlainText(kind)
            and (kind == "party" or kind == "raid") or false
    end
    if now == inside then
        return
    end
    inside = now
    if inside then
        local zone = ns.Zone()
        if zone ~= instance or (leftAt and time() - leftAt > RESUME) then
            wipe(killed)
        end
        instance = zone
        for _, event in ipairs(INSIDE) do
            ns:RegisterEvent(event, BossService, handlers[event])
        end
    else
        leftAt = time()
        for _, event in ipairs(INSIDE) do
            ns:UnregisterEvent(event, BossService)
        end
    end
end

-- Listens while a feature with OnBoss is on.
ns:On("FEATURE_STATE", function()
    if ns.demoMode then return end
    local wanted = false
    for _, feature in ipairs(ns.featureList) do
        if feature.enabled and feature.OnBoss then
            wanted = true
            break
        end
    end
    if wanted == listening then
        return
    end
    listening = wanted
    if wanted then
        for _, event in ipairs(EVENTS) do
            ns:RegisterEvent(event, BossService, handlers[event])
        end
        handlers.ZONE_CHANGED_NEW_AREA()
    else
        for _, event in ipairs(EVENTS) do
            ns:UnregisterEvent(event, BossService)
        end
        for _, event in ipairs(INSIDE) do
            ns:UnregisterEvent(event, BossService)
        end
        inside = false
    end
end)
