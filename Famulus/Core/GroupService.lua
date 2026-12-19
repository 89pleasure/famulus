-- GroupService: who is in the player's group right now.
--
-- Names, GUIDs and classes of party and raid members are not secret in the
-- client, not even in combat (the identity rule only hides units outside the
-- group); every value is still checked before it is used. Battlegrounds and
-- arenas do not count: their groups are strangers thrown together.
--
--   GroupService.Members(withRaid) -> { { guid, name, level, class, unit }, ... }
--   GroupService.CanInvite() -> whether the player may invite someone now
--   GroupService.Invite(name) -> invites them; whether it went out
--
-- name is "First Last", class the game's file name of the class ("MAGE"),
-- unit the unit token ("party2") at the moment of asking.
-- Members who are offline, or whose name the client does not know yet, are
-- left out; the next change of the group brings them.

local _, ns = ...

local GroupService = {}
ns.GroupService = GroupService

local IsPlainText = ns.ChatService.IsPlainText

-- Unreadable instance types cannot safely exclude a PvP group.
local function ExcludedGroup()
    if not IsInInstance then
        return false
    end
    local inInstance, instanceType = IsInInstance()
    if ns.IsSecret(inInstance) or type(inInstance) ~= "boolean" then return true end
    if not inInstance then return false end
    if not IsPlainText(instanceType) then return true end
    return instanceType == "pvp" or instanceType == "arena"
end

local function Member(unit, own, includeOffline)
    local guid = UnitGUID(unit)
    if not IsPlainText(guid) or guid == own then
        return nil
    end
    local online = UnitIsConnected and UnitIsConnected(unit)
    if ns.IsSecret(online) or type(online) ~= "boolean" then online = nil end
    if not includeOffline and UnitIsConnected and not online then return nil end
    local name, surname = UnitName(unit)
    if not IsPlainText(name) or name == UNKNOWNOBJECT or ns.IsSecret(surname) then
        return nil
    end
    name = ns.SocialService.FullName(name, surname)
    local level = UnitLevel and UnitLevel(unit)
    if ns.IsSecret(level) or type(level) ~= "number" or level < 1 then
        level = nil
    end
    local class
    if UnitClass then
        local _, file = UnitClass(unit)
        class = IsPlainText(file) and file or nil
    end
    return { guid = guid, name = name, level = level, class = class, unit = unit, online = online }
end

-- Everyone else in the group, or an empty list outside a group, in PvP, and
-- in a raid unless withRaid is set.
local function Members(withRaid, includeOffline)
    if ns.demoMode then return {} end
    local members = {}
    local count = GetNumGroupMembers and GetNumGroupMembers()
    if ns.IsSecret(count) or type(count) ~= "number" or count < 0 or count % 1 ~= 0
        or count > 40 or ExcludedGroup() then
        return members, "unknown"
    end
    if count < 2 then
        local grouped = IsInGroup and IsInGroup()
        if ns.IsSecret(grouped) or grouped ~= false then return members, "unknown" end
        return members, "solo"
    end
    local raid = IsInRaid and IsInRaid()
    if ns.IsSecret(raid) or type(raid) ~= "boolean" or (raid and not withRaid)
        or (not raid and count > 5) or not UnitGUID then
        return members, "unknown"
    end
    local own = UnitGUID("player")
    if not IsPlainText(own) then return members, "unknown" end
    local prefix, last = "party", count - 1
    if raid then
        prefix, last = "raid", count
    end
    local seen = {}
    for i = 1, last do
        local member = Member(prefix .. i, own, includeOffline)
        if member and not seen[member.guid] then
            seen[member.guid] = true
            members[#members + 1] = member
        end
    end
    return members, raid and "raid" or "party", #members ~= count - 1
end

-- One filtered group read for Campfire and private Chronicle observations.
-- The live list keeps its original online-only semantics.
function GroupService.Roster(withRaid, friendsOnly, historyOnly)
    local all, scope, partial = Members(withRaid, true)
    local live, roster = {}, {}
    for _, member in ipairs(all) do
        local known = true
        if friendsOnly then
            known, member.tag = ns.SocialService.Unit(member.unit, member.guid)
        elseif not historyOnly and (member.online or not UnitIsConnected) then
            member.tag = ns.SocialService.BattleTag(member.guid)
        end
        if known then
            roster[#roster + 1] = member
            if member.online or not UnitIsConnected then live[#live + 1] = member end
        else
            partial = true
        end
    end
    return live, roster, scope, partial
end

function GroupService.Members(withRaid)
    local members = Members(withRaid)
    return members
end

function GroupService.IsGroupUnit(unit)
    return IsPlainText(unit) and (unit:match("^party%d+$") or unit:match("^raid%d+$")) ~= nil
end

-- A delayed party line may only go to the original recipients. Include
-- offline members and ignore changes in party slot order.
function GroupService.PartyKey()
    local count = GetNumGroupMembers and GetNumGroupMembers()
    if ns.IsSecret(count) or type(count) ~= "number" or count < 1 or not UnitGUID then return nil end
    local guids = {}
    for i = 1, count - 1 do
        local guid = UnitGUID("party" .. i)
        if not IsPlainText(guid) then return nil end
        guids[i] = guid
    end
    table.sort(guids)
    return table.concat(guids, ",")
end

-- True while the player is in a raid group.
function GroupService.InRaid()
    local raid = IsInRaid and IsInRaid()
    return not ns.IsSecret(raid) and raid and true or false
end

-- Whether the player can invite someone now: the client has the call, and
-- the player is in no group or leads it (or assists in a raid). Asked when a
-- card is made, not again on the click; the game says why if it fails.
function GroupService.CanInvite()
    if ns.demoMode then return false end
    if not (C_PartyInfo and C_PartyInfo.InviteUnit) then
        return false
    end
    local grouped = IsInGroup and IsInGroup()
    if ns.IsSecret(grouped) then
        return false
    elseif not grouped then
        return true
    end
    local lead = UnitIsGroupLeader and UnitIsGroupLeader("player")
    local assist = UnitIsGroupAssistant and UnitIsGroupAssistant("player")
    return (not ns.IsSecret(lead) and lead == true) or (not ns.IsSecret(assist) and assist == true and GroupService.InRaid())
end

-- Invites someone into the player's group (C_PartyInfo.InviteUnit), by name
-- as the lists or a message wrote it. Returns whether the invite went out.
function GroupService.Invite(name)
    if GroupService.CanInvite() and IsPlainText(name) then
        C_PartyInfo.InviteUnit(name)
        return true
    end
    return false
end
