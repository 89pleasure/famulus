-- Recommendations from the activity catalogue only. Never open Group Finder,
-- change filters or query player listings.
local _, ns = ...
local Levels = {}
ns.ReadinessLevelService = Levels

local DUNGEONS, ZONES, MAX_LEVEL = 2, 116, 60
local cache, retry = {}, {}

local function Positive(n)
    return not ns.IsSecret(n) and type(n) == "number" and n > 0
end

local function Range(low, high)
    if Positive(low) and Positive(high) and low <= high and low <= MAX_LEVEL then
        return low, math.min(high, MAX_LEVEL)
    end
end

local function Name(value)
    if not ns.IsSecret(value) and type(value) == "string" and value ~= "" then return value end
end

local function Read(fn, ...)
    if fn then
        local ok, value = pcall(fn, ...)
        if ok and not ns.IsSecret(value) and type(value) == "table" then return value end
    end
end

local function Index(result, category, id, info)
    local low, high = Range(info.minLevelSuggestion, info.maxLevelSuggestion)
    if not low then return end
    local short, full = Name(info.shortName), Name(info.fullName)
    local row = { low = low, high = high }
    if category == ZONES then
        -- mapID here is a continent, not a zone. Both names use the game locale.
        result[id] = row
        if short then result[short] = row end
        if full then result[full] = row end
    elseif Positive(info.mapID) then
        -- Plans identify instances, so combine all their wings.
        local previous = result[info.mapID]
        if previous then
            row.low, row.high = math.min(previous.low, low), math.max(previous.high, high)
        else
            row.name = short or full
        end
        result[info.mapID] = row
    end
end

local function Catalogue(category)
    local api = C_LFGList
    if not (api and api.GetAvailableActivities and api.GetActivityInfoTable) then return end
    local result = cache[category]
    if result and (not retry[category] or GetTime() < retry[category]) then return result end
    local seen, incomplete = {}, false
    result = {}
    local function Collect(group)
        local ids = Read(api.GetAvailableActivities, category, group)
        if not ids then incomplete = true return end
        for _, id in ipairs(ids) do
            if Positive(id) and not seen[id] then
                seen[id] = true
                local info = Read(api.GetActivityInfoTable, id)
                if info then
                    Index(result, category, id, info)
                else
                    incomplete = true
                end
            end
        end
    end
    Collect(nil)
    for _, group in ipairs(Read(api.GetAvailableActivityGroups, category) or {}) do
        if Positive(group) then Collect(group) end
    end
    -- Early calls may precede the client data. Retry on demand without a timer.
    retry[category] = (incomplete or not next(result)) and GetTime() + 10 or nil
    cache[category] = result
    return result
end

function Levels.Zone(id, name)
    local zones = Catalogue(ZONES)
    local row = zones and (zones[Levels.zoneActivities[id]] or zones[name])
    if row then return row.low, row.high end
    if C_Map and C_Map.GetMapLevels then return Range(C_Map.GetMapLevels(id)) end
end

function Levels.Dungeon(map)
    local dungeons = Catalogue(DUNGEONS)
    return dungeons and dungeons[map]
end

function Levels.Clear()
    cache, retry = {}, {}
end
