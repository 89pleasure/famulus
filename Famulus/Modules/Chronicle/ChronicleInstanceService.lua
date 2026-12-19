-- Observe changes of place. A return to a map can be a corpse run,
-- a new copy or a continuation. Run grouping belongs to the reader.
local _, ns = ...
local Instances = {}
ns.ChronicleInstanceService = Instances
local Recording, Chronicle = ns.ChronicleRecordingService, ns.ChronicleService
local active, pending
local SETTLE = 1

local function Read()
    local kind, map, name = ns.InstanceStatus()
    if not kind then return nil end
    if kind == "none" or kind == "other" then return false end
    return { instanceType = kind, instance = name or ns.Zone(), map = map }
end

function Instances.Context()
    local place = Read()
    if place then return place end
    return {}
end

function Instances.Begin()
    pending, active = nil, Read()
end

local function Same(a, b)
    if a.instanceType ~= b.instanceType then return false end
    if a.map and b.map then return a.map == b.map end
    return not a.instance or not b.instance or a.instance == b.instance
end

-- World entry may arrive before or after the zone event. Retry once
-- when the client has only a localized label or conflicting reports.
function Instances.Check(feature, source, baseline, settled)
    local place = Read()
    local discover = source == "ZONE_CHANGED_NEW_AREA" or source == "PLAYER_CONTROL_GAINED" or pending and pending.discover
    baseline = baseline or pending and pending.baseline
    pending = nil
    local uncertain = place == nil or (place and (not place.map or not place.instance))
        or (not place and not baseline and not ns.ZoneKey())
    if ns:IsDevMode() then
        local state = place == nil and "unknown" or (place and place.instanceType or "outside")
        ns:DevLog("INSTANCE", source .. " " .. state .. " " .. tostring(place and place.map or 0))
    end
    if uncertain and not settled then
        local retry = { discover = discover, baseline = baseline }
        pending = retry
        feature:After(SETTLE, function()
            if pending == retry then Instances.Check(feature, "settled", baseline, true) end
        end)
        return
    end
    if place == nil then return end
    if settled then ns.BossService.Refresh() end
    if baseline then
        active = place
        if place then
            if place.instance then Chronicle.SeeZone(place.instance, ns.PlaceKey(place.map, true)) end
            Recording.Evidence("instanceSeen", place, source)
        end
        return
    end
    if active and place and Same(active, place) then
        if place.instance then Chronicle.SeeZone(place.instance, ns.PlaceKey(place.map, true)) end
        if place.map and not active.map then
            active = place
            Recording.Evidence("instanceSeen", place, source)
        end
        return
    end
    if active then Recording.Evidence("exit", active, source) end
    active = place
    if place then
        local first = place.instance and Chronicle.SeeZone(place.instance, ns.PlaceKey(place.map, true))
        if first and not Chronicle.BeenInside(place.map) then
            feature:DiscoverInstance(place)
        else
            Recording.Evidence("visit", place, source)
        end
    elseif discover then
        local zone = ns.Zone()
        if zone and Chronicle.SeeZone(zone, ns.ZoneKey()) then
            Recording.Add("zone", { zone = zone, level = ns.PlayerLevel() }, "area")
        end
    end
end
