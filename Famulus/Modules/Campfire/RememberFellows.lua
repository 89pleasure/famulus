-- Remembers the players the player was in a group with: when and where you
-- met, how often and how long you played together, and how many bosses
-- you defeated together. Works without the others' cooperation: the client
-- tells who is in the group. Nothing is sent to anyone.
--
-- With the option friendsOnly it remembers only friends (Battle.net friends
-- too) and guild members: the people the chronicle hears from, and more.

local _, ns = ...
local Fellows = ns.FellowService
local Presence = ns.ChroniclePresenceService

local rememberFellows = ns:NewFeature({
    id = "rememberFellows",
    category = "campfire",
    icon = "people", -- its entry in the settings (UI.media)
    preview = "fellows", -- its picture there (UI/Previews/Campfire.lua)
    default = false,
    requires = { "GetNumGroupMembers", "UnitGUID", "UnitName" },
    options = {
        { key = "raids", type = "toggle", default = true },
        { key = "friendsOnly", type = "toggle", default = false },
    },
})

local Zone = ns.Zone

-- True inside a dungeon or a raid: the group's run keeps such a zone as an instance.
local function Inside()
    if not IsInInstance then
        return false
    end
    local inside, kind = IsInInstance()
    return not ns.IsSecret(inside) and inside and not ns.IsSecret(kind) and (kind == "party" or kind == "raid") or false
end

-- Where the player is, and whether it is a dungeon or a raid. Outside an
-- instance only what the world map names: while it cannot tell (around a
-- loading screen) ns.Zone falls back on the client's own name, which can be
-- another language's ("Sturmwind" beside the map's "Stormwind" on a German
-- client, seen in game), and a group would keep the place twice. Then nil.
local function Place()
    local inside = Inside()
    if inside or not (C_Map and C_Map.GetBestMapForUnit) or ns.ZoneKey() then
        return Zone(), inside
    end
    return nil, false
end

function rememberFellows:Scan(event)
    local members, roster, scope, partial = ns.GroupService.Roster(self:Get("raids"), self:Get("friendsOnly"))
    local zone, inside = Place()
    Fellows.Sync(members, time(), zone, ns.PlayerLevel(), scope == "raid", inside)
    Presence.Observe(event, roster, scope, partial)
end

function rememberFellows:GroupUnitChanged(event, unit)
    if not ns.GroupService.IsGroupUnit(unit) then return end
    if event == "UNIT_AREA_CHANGED" then
        Presence.Observe(event)
    else
        self:Scan(event)
    end
end

-- The group's run keeps where it went; if the map cannot tell yet, a moment later.
local MAP_WAIT = 2
function rememberFellows:ZONE_CHANGED_NEW_AREA()
    Presence.Observe("ZONE_CHANGED_NEW_AREA")
    local zone, inside = Place()
    if zone then
        Fellows.Move(zone, inside)
    else
        self:After(MAP_WAIT, function()
            Fellows.Move(Place())
            Presence.Observe("mapReady")
        end)
    end
end

-- Only friends: someone who becomes a friend while in the group counts
-- from then on, not only from the next change of the group; the same when
-- the player joins or leaves a guild, gains or loses a Battle.net friend,
-- or Battle.net connects again. All four come rarely (unlike
-- BN_FRIEND_INFO_CHANGED, which every status change of a friend sends).
local FRIEND_EVENTS = { "FRIENDLIST_UPDATE", "PLAYER_GUILD_UPDATE", "BN_FRIEND_LIST_SIZE_CHANGED", "BN_CONNECTED" }

function rememberFellows:ListenToFriends()
    local listen = self:Get("friendsOnly")
    for _, event in ipairs(FRIEND_EVENTS) do
        if listen then
            self:RegisterEvent(event, "Scan")
        else
            self:UnregisterEvent(event)
        end
    end
end

function rememberFellows:OnEnable()
    self:RegisterEvent("GROUP_ROSTER_UPDATE", "Scan")
    self:RegisterEvent("UNIT_CONNECTION", "GroupUnitChanged")
    self:RegisterEvent("UNIT_NAME_UPDATE", "GroupUnitChanged")
    self:RegisterEvent("UNIT_AREA_CHANGED", "GroupUnitChanged")
    -- Entering a battleground ends the stretch; leaving it starts it again.
    self:RegisterEvent("PLAYER_ENTERING_WORLD", "Scan")
    self:RegisterEvent("PLAYER_LOGOUT")
    self:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    self:ListenToFriends()
    self:Scan("enabled")
end

function rememberFellows:OnDisable()
    Presence.Clear()
    Fellows.PartAll(time(), Zone())
end

function rememberFellows:OnOptionChanged(key)
    if key == "friendsOnly" then
        self:ListenToFriends()
    end
    if key == "raids" or key == "friendsOnly" then
        self:Scan()
    end
end

-- ns.BossService tells each boss once.
function rememberFellows:OnBoss(_, name, signal)
    self:Scan()
    local detail = Fellows.Boss(name, Zone(), ns.GroupService.InRaid())
    if detail and signal.wait then
        self:After(signal.wait, function()
            if signal.name and signal.name ~= detail.n then
                detail.n = signal.name
                ns:Fire("FELLOWS_CHANGED")
            end
        end)
    end
end

-- The saved data is written after this event, so the stretches end here.
function rememberFellows:PLAYER_LOGOUT()
    Fellows.PartAll(time(), Zone())
end
