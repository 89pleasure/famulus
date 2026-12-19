-- Famulus: core namespace, event dispatcher, internal messages, helpers.
-- Design rule: nothing in here runs per frame, and no event is registered
-- with the client until a feature that needs it is actually enabled.

local ADDON_NAME, ns = ...

ns.name = ADDON_NAME

local GetMetadata = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
-- A release build carries its tag ("v0.2.0-beta.1"); the window shows it without the "v".
local version = GetMetadata and GetMetadata(ADDON_NAME, "Version")
ns.version = version and (version:gsub("^v", "")) or "dev"

-- Calls a function so that an error in one handler is reported through the
-- normal error handler but does not stop the remaining handlers.
local safecall = securecallfunction or function(fn, ...)
    return fn(...)
end
ns.safecall = safecall

---------------------------------------------------------------------------
-- Event dispatcher
---------------------------------------------------------------------------
-- One frame for the whole addon. handlers[event] is an array of
-- { owner = <table>, fn = <function> }. The arrays are copy-on-write, so a
-- handler may (un)register events while an event is being dispatched and the
-- dispatch loop itself never allocates.

local eventFrame = CreateFrame("Frame")
local handlers = {}

eventFrame:SetScript("OnEvent", function(_, event, ...)
    local list = handlers[event]
    if not list then
        return
    end
    for i = 1, #list do
        local h = list[i]
        safecall(h.fn, h.owner, event, ...)
    end
end)

function ns:RegisterEvent(event, owner, fn)
    local old = handlers[event]
    local new = {}
    if old then
        for i = 1, #old do
            if old[i].owner ~= owner then
                new[#new + 1] = old[i]
            end
        end
    else
        eventFrame:RegisterEvent(event)
    end
    new[#new + 1] = { owner = owner, fn = fn }
    handlers[event] = new
end

function ns:UnregisterEvent(event, owner)
    local old = handlers[event]
    if not old then
        return
    end
    local new = {}
    for i = 1, #old do
        if old[i].owner ~= owner then
            new[#new + 1] = old[i]
        end
    end
    if #new == 0 then
        handlers[event] = nil
        eventFrame:UnregisterEvent(event)
    else
        handlers[event] = new
    end
end

-- Number of client events currently registered (shown on the About page and
-- used by the tests to prove that disabled features cost nothing).
function ns:CountRegisteredEvents()
    local n = 0
    for _ in pairs(handlers) do
        n = n + 1
    end
    return n
end

---------------------------------------------------------------------------
-- Internal messages (settings changed, locale changed, ...)
---------------------------------------------------------------------------

local listeners = {}

function ns:On(message, fn)
    local list = listeners[message]
    if not list then
        list = {}
        listeners[message] = list
    end
    list[#list + 1] = fn
end

function ns:Fire(message, ...)
    local list = listeners[message]
    if not list then
        return
    end
    for i = 1, #list do
        safecall(list[i], ...)
    end
end

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------

-- Resolves a dotted global path such as "C_FriendList.GetNumFriends".
-- Returns nil if any part is missing, so features can declare what they need
-- and stay switched off on a client that lacks it instead of erroring.
function ns.Resolve(path)
    local value = _G
    for part in string.gmatch(path, "[^%.]+") do
        if type(value) ~= "table" then
            return nil
        end
        value = value[part]
        if value == nil then
            return nil
        end
    end
    return value
end

-- Values the client marks as "secret" (restricted combat data) must not be
-- compared or concatenated by addons.
local issecretvalue = issecretvalue
function ns.IsSecret(value)
    return issecretvalue ~= nil and issecretvalue(value) or false
end

-- A zone's name, or nil if it is none (secret, empty, not a string).
local function ZoneName(name)
    if ns.IsSecret(name) or type(name) ~= "string" or name == "" then
        return nil
    end
    return name
end

local ZONE_MAP = 3 -- Enum.UIMapType.Zone

-- Zone maps under the current world, shared by exploration and the quest editor.
function ns.WorldZones()
    local map = C_Map
    if not (map and map.GetBestMapForUnit and map.GetMapInfo and map.GetMapChildrenInfo) then
        return nil
    end
    local id, root = map.GetBestMapForUnit("player"), nil
    for _ = 1, 8 do
        if ns.IsSecret(id) or not id or id == 0 then
            break
        end
        local info = map.GetMapInfo(id)
        if ns.IsSecret(info) or not info or ns.IsSecret(info.mapID) then
            break
        end
        root, id = info.mapID or id, info.parentMapID
    end
    local zoneType = Enum and Enum.UIMapType and Enum.UIMapType.Zone or ZONE_MAP
    return root and map.GetMapChildrenInfo(root, zoneType, true)
end

-- The zone around the player as the world map names it, and its map ID, or
-- nil inside an instance or when the map does not tell: the first map of type
-- Zone from the player's map upwards.
local function MapZone(unit, maps)
    local map = C_Map
    if not (map and map.GetBestMapForUnit and map.GetMapInfo) then
        return nil
    end
    if IsInInstance then
        local inside = IsInInstance()
        if ns.IsSecret(inside) or inside then
            return nil
        end
    end
    local zoneType = Enum and Enum.UIMapType and Enum.UIMapType.Zone or ZONE_MAP
    local id = map.GetBestMapForUnit(unit or "player")
    for _ = 1, 8 do
        if ns.IsSecret(id) or type(id) ~= "number" or id <= 0 or id % 1 ~= 0 then
            return nil
        end
        local info = maps and maps[id] or map.GetMapInfo(id)
        if ns.IsSecret(info) then return nil end
        if maps then maps[id] = info end
        local kind = info and info.mapType
        if ns.IsSecret(kind) or type(kind) ~= "number" or kind < zoneType then
            return nil
        end
        if kind == zoneType then
            local name = ZoneName(info.name)
            return name, name and id
        end
        id = info.parentMapID
    end
    return nil
end

-- No local fallback for another unit. A missing map stays unknown.
function ns.UnitZoneKey(unit, maps)
    local ok, _, id = pcall(MapZone, unit, maps)
    if ok then return ns.PlaceKey(id) end
end

-- The zone the player is in, or nil while the client does not say or the
-- name is secret. GetRealZoneText names an inn or a cave by itself ("Lakeshire
-- Inn", seen in game), so outside instances the world map's zone comes
-- first; inside an instance, the instance's name.
function ns.Zone()
    if ns.demoMode then
        local zones = ns.ChronicleService.DEMO_ZONES
        return (zones[ns:GetLocaleCode()] or zones.enUS)[4]
    end
    return MapZone() or ZoneName(GetRealZoneText and GetRealZoneText())
end

-- Keep the level in all demo views consistent with the latest sample level-up.
function ns.PlayerLevel()
    if ns.demoMode then return 40 end
    local level = UnitLevel and UnitLevel("player")
    if not ns.IsSecret(level) then return tonumber(level) end
end

-- The map ID of the instance the character is in (GetInstanceInfo's eighth
-- value), or nil. Outside an instance the client names the continent, so ask
-- only inside one.
function ns.InstanceMap()
    if not GetInstanceInfo then
        return nil
    end
    local map = select(8, GetInstanceInfo())
    return not ns.IsSecret(map) and type(map) == "number" and map > 0 and map or nil
end

-- A loading screen can leave the two client reports out of sync. Do not
-- infer an exit from a restricted flag or use an outdoor continent ID.
function ns.InstanceStatus()
    if not IsInInstance then return end
    local inside, kind = IsInInstance()
    if ns.IsSecret(inside) or type(inside) ~= "boolean" or ns.IsSecret(kind) then return end
    local name, reported, map
    if GetInstanceInfo then
        local title, category, _, _, _, _, _, id = GetInstanceInfo()
        if not ns.IsSecret(title) and type(title) == "string" and title ~= "" then name = title end
        if not ns.IsSecret(category) then reported = category end
        if not ns.IsSecret(id) and type(id) == "number" and id > 0 and id % 1 == 0 then map = id end
    end
    if not inside then
        if reported == "party" or reported == "raid" then return end
        return "none"
    end
    if kind ~= "party" and kind ~= "raid" then
        if kind == "pvp" or kind == "arena" then return "other" end
        return
    end
    if reported and reported ~= kind then return end
    return kind, map, name
end

-- A place's key, the same in every language: "i<map ID>" for an instance
-- (ns.InstanceMap), "m<map ID>" for a zone of the world map; nil without an ID.
-- Names change with the client's language, and Forever's are partly
-- untranslated. Saved in FamulusCharDB.zones: never change the form.
function ns.PlaceKey(id, instance)
    return id and (instance and "i" or "m") .. id or nil
end

-- The player's zone as a place key (ns.PlaceKey), or nil when the client does
-- not tell.
function ns.ZoneKey()
    local inside = IsInInstance and IsInInstance()
    if not ns.IsSecret(inside) and inside then
        return ns.PlaceKey(ns.InstanceMap(), true)
    end
    local _, id = MapZone()
    return ns.PlaceKey(id)
end

local PREFIX = "|cffffb347Famulus|r: "

function ns:Print(text)
    local chat = DEFAULT_CHAT_FRAME
    if chat then
        chat:AddMessage(PREFIX .. tostring(text))
    end
end

-- Feature feedback ("alias removed"). Can be silenced in the settings.
function ns:Notify(text)
    if self:GetOption("general", "chatOutput") then
        self:Print(text)
    end
end
