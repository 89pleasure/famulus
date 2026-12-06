-- Remembers the players the player was in a group with: when and where you
-- met, how often and how long you played together, and how many bosses
-- you defeated together. Works without the others' cooperation: the client
-- tells who is in the group. Nothing is sent to anyone.
--
-- With the option friendsOnly it remembers only friends (Battle.net friends
-- too) and guild members: the people the chronicle hears from, and more.

local _, ns = ...
local Fellows = ns.FellowService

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
    return not ns.IsSecret(inside) and inside and (kind == "party" or kind == "raid") or false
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

function rememberFellows:Scan()
    local friendsOnly = self:Get("friendsOnly")
    local members = {}
    for _, member in ipairs(ns.GroupService.Members(self:Get("raids"))) do
        -- A Battle.net friend's BattleTag is kept either way: tidying up
        -- needs it to know them again while they are offline. Whether
        -- someone is a friend at all is only asked with the option.
        if friendsOnly then
            local known, tag = ns.SocialService.Unit(member.unit, member.guid)
            member.tag = tag
            if known then
                members[#members + 1] = member
            end
        else
            member.tag = ns.SocialService.BattleTag(member.guid)
            members[#members + 1] = member
        end
    end
    local zone, inside = Place()
    Fellows.Sync(members, time(), zone, UnitLevel and UnitLevel("player"), ns.GroupService.InRaid(), inside)
end

-- The group's run keeps where it went; if the map cannot tell yet, a moment later.
local MAP_WAIT = 2
function rememberFellows:ZONE_CHANGED_NEW_AREA()
    local zone, inside = Place()
    if zone then
        Fellows.Move(zone, inside)
    else
        self:After(MAP_WAIT, function()
            Fellows.Move(Place())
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
    -- Entering a battleground ends the stretch; leaving it starts it again.
    self:RegisterEvent("PLAYER_ENTERING_WORLD", "Scan")
    self:RegisterEvent("PLAYER_LOGOUT")
    self:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    self:ListenToFriends()
    self:Scan()
end

function rememberFellows:OnDisable()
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
function rememberFellows:OnBoss(_, name)
    self:Scan()
    Fellows.Boss(name, Zone(), ns.GroupService.InRaid())
end

-- The saved data is written after this event, so the stretches end here.
function rememberFellows:PLAYER_LOGOUT()
    Fellows.PartAll(time(), Zone())
end
