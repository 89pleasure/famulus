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
-- A feature hears bosses immediately via feature:OnBoss(encounterID, name, signal).
-- The service listens only while such a feature is on, ways 2 and 3 only
-- inside a dungeon or raid. In developer mode every boss writes a line BOSS
-- with the way it came by into the devLog.

local _, ns = ...

local BossService = {}
ns.BossService = BossService

local ECHO = 30 -- seconds to merge victory signals unless a new encounter has started
-- shortcut: a second run of the same instance within the hour keeps the first run's kills, so a
-- boss only its loot tells is not counted there; a reset cannot be seen (the copy's ID is secret).
local RESUME = 3600 -- seconds outside after which an instance's kills are forgotten (a corpse run is no new run)

local EVENTS = { "ENCOUNTER_START", "ENCOUNTER_END", "BOSS_KILL", "ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD" }
local INSIDE = { "UNIT_DIED", "PARTY_KILL", "LOOT_OPENED" }
local NAMED_UNITS = { "target", "mouseover", "focus" }

local listening, inside = false, false
local instance, instanceMap, leftAt
local attempt, startedAt
local killed = {} -- [encounter ID] = first signal in this run, with any improved name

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

local function EncounterID(id)
    if ns.IsSecret(id) or type(id) ~= "number" or id <= 0 or id % 1 ~= 0 then return nil end
    local row = Row(id)
    return row and row[#row] or id
end

local function Tell(way, id, name, late, wait, result)
    id = EncounterID(id)
    local key, now = id or 0, time()
    name = ns.ChatService.IsPlainText(name) and name or nil
    if not id and not name then return end
    local previous = killed[key]
    local distinct = not late and id and attempt == id
    if distinct then attempt = nil end
    if previous and not distinct and (late or now - previous.t < ECHO) then
        if result and id and not previous.result then
            previous.result = result
            if previous.confirm then ns.safecall(previous.confirm, result) end
        end
        if previous.wait and name and (way == "ENCOUNTER_END" or way == "BOSS_KILL") then
            previous.name = name
        end
        return
    end
    local signal = { source = way, t = now, name = name, wait = wait, result = result, distinct = distinct }
    killed[key] = signal
    ns:DevLog("BOSS", way)
    for _, feature in ipairs(ns.featureList) do
        if feature.enabled and feature.OnBoss then
            ns.safecall(feature.OnBoss, feature, id, name, signal)
        end
    end
end

-- Capture the group and location immediately. The feed can wait briefly
-- for ENCOUNTER_END to supply the localized name.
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
        Tell(way, row[#row], name, false, WAIT)
    end
end

-- A loot slot can come from several corpses (area loot): GUID, count, GUID, count, ...
local function Looted(...)
    for i = 1, select("#", ...), 2 do
        Died("LOOT_OPENED", (select(i, ...)), true)
    end
end

local handlers = {}

local function Integer(value)
    if not ns.IsSecret(value) and type(value) == "number" and value >= 0 and value % 1 == 0 then return value end
end

-- A start is evidence of an attempt, not a result. Only success == 1
-- enters the existing victory path. A missing result stays unknown.
local function Encounter(_, event, id, name, difficulty, size, success)
    id = EncounterID(id)
    name = ns.ChatService.IsPlainText(name) and name or nil
    if not id and not name then return end
    local details = { id = id, name = name, difficulty = Integer(difficulty), size = Integer(size) }
    if event == "ENCOUNTER_START" then
        local now = time()
        if id and attempt == id and startedAt == now then return end
        attempt, startedAt = id, now
    elseif not ns.IsSecret(success) and success == 1 then
        details.success = true
        Tell(event, id, name, false, nil, details)
        return
    else
        if attempt == id then attempt = nil end
        if not ns.IsSecret(success) and success == 0 then details.success = false end
    end
    for _, feature in ipairs(ns.featureList) do
        if feature.enabled and feature.OnEncounter then
            ns.safecall(feature.OnEncounter, feature, event, details)
        end
    end
end
handlers.ENCOUNTER_START = Encounter
handlers.ENCOUNTER_END = Encounter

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

-- This cache only suppresses repeat reports. It does not define a run.
function BossService.Refresh()
    if not listening then return end
    local kind, map, zone = ns.InstanceStatus()
    if not kind then return end
    local now = kind == "party" or kind == "raid"
    if now then
        zone = zone or ns.Zone()
        local changed = map and instanceMap and map ~= instanceMap
            or (not map or not instanceMap) and zone and instance and zone ~= instance
        if changed or (leftAt and time() - leftAt > RESUME) then
            attempt = nil
            wipe(killed)
        end
        instance, instanceMap, leftAt = zone, map, nil
    end
    if now == inside then return end
    inside = now
    if inside then
        for _, event in ipairs(INSIDE) do
            ns:RegisterEvent(event, BossService, handlers[event])
        end
    else
        leftAt, attempt = time(), nil
        for _, event in ipairs(INSIDE) do
            ns:UnregisterEvent(event, BossService)
        end
    end
end
handlers.ZONE_CHANGED_NEW_AREA = BossService.Refresh
handlers.PLAYER_ENTERING_WORLD = BossService.Refresh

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
        inside, attempt = false, nil
    end
end)
