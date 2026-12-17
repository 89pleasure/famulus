-- Readiness: what the player is up for right now ("The Deadmines,
-- Questing"), shown to friends and guild members on the Readiness
-- page, and theirs to the player. Whoever would like to
-- come along says so with a click. The live feed shows a friend's new
-- readiness and an interest in the player's (LiveFeed.lua).
--
-- Sharing carries it (Sharing.lua, "1~B" and "1~I"): to everyone whose
-- Famulus answered this session when it is set or ended, and to whoever says
-- hello later. Nothing is passed on through others, and nothing is kept of
-- anyone else: a friend's readiness lasts until they end it or go offline.
--
-- Only the original character resumes a plan after a brief switch.
--
--   readiness.Own() -> { kinds = { "dungeon", ... }, dungeon, roles, zone, updatedAt } or nil
--   readiness.Set(kinds, dungeon, zone) / readiness.End()
--   readiness.Of(name) -> a friend's readiness, or nil
--   readiness.Interest(name) -> whether it went out; readiness.Interested(name)
--   readiness.Fans() -> { { name, at } }: interested in the player's
--   readiness.Others() -> { [name] = r }: every friend's readiness
--   readiness.CountOthers() -> number of plans without copying the list
--   readiness.Text(r) -> "The Deadmines, Questing"
--   readiness.Demo() / readiness.ClearDemo() -> how many: sample friends up for
--   something and one who would come along (/fam readiness demo)
--
-- Saved account-wide: updatedAt is the last explicit save in server seconds.
-- leftAt is the logout time used only to decide whether to resume the plan.

local _, ns = ...

local readiness = ns:NewFeature({
    id = "readiness",
    category = "readiness",
    icon = "fire", -- its entry in the settings (UI.media)
    preview = "readiness", -- its picture there (UI/Previews/Campfire.lua)
    default = true,
    requires = { "C_ChatInfo.SendAddonMessage" },
})

readiness.KINDS = { "dungeon", "quest", "level", "craft", "pvp", "chat" }
readiness.ICONS = { dungeon = "shield", quest = "flag", level = "star", craft = "hammer", pvp = "swords", chat = "chat" }
readiness.ROLES = { "t", "h", "d" } -- tank, healer, damage

function readiness.ToggleRole(roles, id)
    local result = ""
    for _, role in ipairs(readiness.ROLES) do
        local selected = roles and roles:find(role, 1, true) ~= nil or false
        if selected ~= (role == id) then result = result .. role end
    end
    return result ~= "" and result or nil
end

readiness.MAX = 3 -- kinds at once
readiness.AWAY = 60 * 60
readiness.SWITCH_GRACE = 10 * 60

local CARD_SPAN = 60 -- seconds: one card per friend at most in this
local KNOWN = {}
for _, kind in ipairs(readiness.KINDS) do
    KNOWN[kind] = true
end

local others = {} -- key -> { name, kinds, dungeon, updatedAt }
local interested = {} -- key -> plan at the time the player expressed interest
local fans = {} -- key -> { name, at }: who would come along with the player
local shownAt = {} -- key -> GetTime() of their last card

local Key = ns.SocialService.Key

local function Sharing()
    local sharing = ns.features.sharing
    return sharing and sharing.enabled and sharing or nil
end

local function Changed()
    ns:Fire("NEARBY_CHANGED")
end

local function Saved()
    local saved = type(ns.global) == "table" and ns.global.readiness or nil
    if type(saved) ~= "table" or type(saved.kinds) ~= "table" or #saved.kinds == 0 then
        return nil
    end
    return saved
end

-- Still marked as logged out (before OnEnable settled it): not running.
function readiness.Own()
    local saved = Saved()
    return saved and not saved.leftAt and saved or nil
end

local function Character()
    if ns.demoMode then return "Player-0-FAMDEMO00" end
    local guid = UnitGUID and UnitGUID("player")
    return not ns.IsSecret(guid) and guid or nil
end

-- Keep the original logout timestamp across character changes and reloads.
-- A parked plan is invisible, so expiry needs no background timer.
local function Back()
    local saved = Saved()
    if not saved then return end
    saved.roles = ns.SharingCodecService.ReadinessRoles(saved.roles)
    local owner = saved.owner and saved.owner == Character()
    if not owner then saved.switched = true end
    local limit = saved.switched and readiness.SWITCH_GRACE or readiness.AWAY
    if not saved.owner or (not owner and not saved.leftAt)
        or (saved.leftAt and time() - saved.leftAt > limit) then
        ns.global.readiness = nil
    elseif owner and readiness.enabled then
        saved.leftAt, saved.switched = nil, nil
    end
end

-- A character with Readiness switched off still counts as a switch.
ns:On("LOGIN", function()
    if not readiness.enabled then Back() end
end)

local function SharesQuests(plan)
    return plan and plan.owner and (plan.zone or plan.dungeon)
end

-- Use one clock across players. If it is unavailable, the plan still works
-- without an age. No readiness can predate Forever's launch (2026-11-04).
local LAUNCH = 1793750400
function readiness.ServerNow()
    if GetServerTime then
        local now = GetServerTime()
        if not ns.IsSecret(now) and type(now) == "number" and now >= LAUNCH and now < 1e10 then
            return math.floor(now)
        end
    end
end

function readiness.ValidUpdate(stamp, now)
    if now and not ns.IsSecret(stamp) and type(stamp) == "number" and stamp >= LAUNCH and stamp <= now and stamp == math.floor(stamp) then
        return stamp
    end
end

local Quests = ns.ReadinessQuestService
local index, pending, lastMessage

function readiness.QuestIndex()
    index = index or Quests.Scan()
    return index
end

-- The message of the player's readiness; ended without one.
local function Message(own)
    local stamp = own and readiness.ValidUpdate(own.updatedAt, readiness.ServerNow())
    local outdoor, instance
    if SharesQuests(own) and own.owner == Character() then
        local groups = readiness.QuestIndex().groups
        outdoor = own.zone and groups[Quests.ZoneName(own.zone)]
        instance = own.dungeon and readiness.DungeonQuests(own.dungeon)
    end
    return ns.SharingCodecService.EncodeReadiness(own and own.kinds, own and own.dungeon, stamp,
        own and own.zone, outdoor, instance, own and own.roles)
end

local function TellAll(onlyChanges)
    if ns.demoMode then return end
    local sharing = Sharing()
    if sharing then
        local message = Message(readiness.Own())
        if not onlyChanges or message ~= lastMessage then
            lastMessage = message
            sharing.TellAll(message)
        end
    end
end

-- kinds: up to MAX of KINDS; dungeon: a map ID of FellowService.dungeons or
-- nil (any).
function readiness.Set(kinds, dungeon, zone, roles)
    if not readiness.enabled or type(ns.global) ~= "table" then
        return false
    end
    local list = {}
    for _, kind in ipairs(kinds) do
        if KNOWN[kind] and #list < readiness.MAX then
            list[#list + 1] = kind
        end
    end
    if #list == 0 then
        return false
    end
    local hasDungeon, hasQuest = false, false
    for _, kind in ipairs(list) do
        hasDungeon = hasDungeon or kind == "dungeon"
        hasQuest = hasQuest or kind == "quest"
    end
    dungeon = hasDungeon and tonumber(dungeon) or nil
    zone = hasQuest and tonumber(zone) or nil
    index = nil
    ns.global.readiness = {
        kinds = list,
        dungeon = dungeon,
        roles = hasDungeon and ns.SharingCodecService.ReadinessRoles(roles) or nil,
        zone = zone,
        owner = Character(),
        updatedAt = readiness.ServerNow(),
    }
    TellAll()
    Changed()
    return true
end

function readiness.End()
    if readiness.Own() then
        ns.global.readiness = nil
        TellAll()
    end
    fans = {}
    Changed()
end

function readiness.Of(name)
    return readiness.enabled and name and others[Key(name)] or nil
end

-- Every friend whose readiness runs, as { name = r }: the Readiness page lists them.
function readiness.Others()
    local list = {}
    if readiness.enabled then
        for _, r in pairs(others) do
            list[r.name] = r
        end
    end
    return list
end

function readiness.CountOthers()
    local count = 0
    if readiness.enabled then
        for _ in pairs(others) do
            count = count + 1
        end
    end
    return count
end

function readiness.Interested(name)
    return name ~= nil and interested[Key(name)] ~= nil
end

-- Tells a friend the player would come along, once per readiness of theirs.
-- A sample friend's only lights up: nothing is sent.
function readiness.Interest(name)
    local sharing, key = Sharing(), name and Key(name)
    local r = key and readiness.Of(name)
    if not (r and sharing) or interested[key] then
        return false
    end
    -- An interest message carries no plan ID. Only send it if the original
    -- choice survived the wait, including any chat lockdown.
    if not r.demo and not sharing.Tell(name, ns.SharingCodecService.EncodeInterest(), function()
        return interested[key] == r
    end) then
        return false
    end
    interested[key] = r
    Changed()
    return true
end

function readiness.Fans()
    local list = {}
    if readiness.Own() then
        for _, fan in pairs(fans) do
            list[#list + 1] = fan
        end
        table.sort(list, function(a, b)
            return a.at < b.at
        end)
    end
    return list
end

-- The name of a dungeon as the client names it, else as the table does.
function readiness.DungeonName(map)
    local name = GetRealZoneText and GetRealZoneText(map)
    if not ns.IsSecret(name) and type(name) == "string" and name ~= "" then
        return name
    end
    local activity = ns.ReadinessLevelService.Dungeon(map)
    if activity and activity.name then return activity.name end
    for _, row in ipairs(ns.FellowService.dungeons) do
        if row.map == map then
            return row.name
        end
    end
    return nil
end

-- Quest headers use the game locale even when Famulus uses another one.
function readiness.DungeonQuests(map)
    local groups = readiness.QuestIndex().groups
    for _, row in ipairs(ns.FellowService.dungeons) do
        if row.map == map then
            local header = row.questHeader and row.questHeader[GetLocale()]
            return groups[header] or groups[readiness.DungeonName(map)] or groups[row.name]
        end
    end
end

function readiness.Activity(kind, dungeon, zone)
    if kind == "quest" and zone then
        local name = Quests.ZoneName(zone)
        if name then
            return ns.L.ui_ready_kind_quest .. " · " .. name
        end
    end
    local name = kind == "dungeon" and dungeon and readiness.DungeonName(dungeon)
    return name or ns.L["ui_ready_kind_" .. kind]
end

-- "The Deadmines, Questing": the kinds, a dungeon by its name.
function readiness.Text(r)
    local parts = {}
    for _, kind in ipairs(r.kinds) do
        parts[#parts + 1] = readiness.Activity(kind, r.dungeon, r.zone)
    end
    return table.concat(parts, ", ")
end

function readiness.DungeonRange(map)
    local activity = ns.ReadinessLevelService.Dungeon(map)
    if activity then return activity.low, activity.high end
    for _, row in ipairs(ns.FellowService.dungeons) do
        if row.map == map then
            return row.low, row.high
        end
    end
end

-- A player can deliberately pick a nearby dungeon in the editor. Only
-- propose it to someone else within its stated range, using a live level.
function readiness.FitsDungeon(map, level)
    if ns.IsSecret(level) or type(level) ~= "number" then
        return false
    end
    local low, high = readiness.DungeonRange(map)
    return low ~= nil and level >= low and level <= high
end

-- The dungeons the window suggests: those made for about the player's level.
function readiness.Suggested(level)
    local list = {}
    if ns.IsSecret(level) then
        return list
    end
    level = tonumber(level) or 1
    for _, row in ipairs(ns.FellowService.dungeons) do
        local activity = ns.ReadinessLevelService.Dungeon(row.map) or row
        if level >= activity.low - 3 and level <= activity.high + 2 then
            list[#list + 1] = row.map
        end
    end
    return list
end

---------------------------------------------------------------------------
-- Sample data (/fam readiness demo): the samples' people up for something,
-- as sharing would bring them, and one who would come along with the
-- player's. Held in memory only, like any friend's readiness, so a /reload
-- forgets them; nothing is sent. Only while readiness runs.
---------------------------------------------------------------------------

local DEMO_FAN = 4 -- the sample person who would come along

function readiness.ClearDemo()
    local removed = 0
    for key, r in pairs(others) do
        if r.demo then
            others[key], interested[key] = nil, nil
            removed = removed + 1
        end
    end
    for key, fan in pairs(fans) do
        if fan.demo then
            fans[key] = nil
        end
    end
    if removed > 0 then
        Changed()
    end
    return removed
end

-- Prefer a published destination with readable titles. Otherwise show
-- the largest overlap, so the expanded list can be tried with one client.
local function DemoDestination(kind)
    if ns.demoMode then
        local samples = ns.FellowService.DEMO_QUESTS
        return kind == "quest" and samples.zone or samples.dungeon
    end
    local index, own = readiness.QuestIndex(), readiness.Own()
    local samples = ns.FellowService.DEMO_QUESTS
    local best, ids, count = nil, nil, 0
    local function Consider(id, group, preferred)
        if not group then return end
        local size = #Quests.Shared(index, group)
        if size > 0 and (preferred or size > count) then
            best, ids, count = id, group, size
            return preferred
        end
    end
    if kind == "quest" then
        for _, zone in ipairs(Quests.Zones(index)) do
            if Consider(zone.id, index.groups[zone.name], own and own.zone == zone.id) then break end
        end
        return best or samples.zone, ids
    end
    for _, row in ipairs(ns.FellowService.dungeons) do
        if Consider(row.map, readiness.DungeonQuests(row.map), own and own.dungeon == row.map) then break end
    end
    return best or samples.dungeon, ids
end

function readiness.Demo()
    if not readiness.enabled then
        return 0
    end
    readiness.ClearDemo()
    local now = time()
    local server = readiness.ServerNow()
    local count = 0
    local firstDungeon
    for index, sample in ipairs(ns.FellowService.DEMO_PLANS) do
        local kinds = sample.kinds
        local person = ns.FellowService.SamplePerson(sample.person)
        if person and not others[Key(person.name)] then
            local plan = { name = person.name, class = person.class, level = person.level, kinds = kinds, roles = sample.roles,
                demo = true, updatedAt = server and server - (index - 1) * 3600 - 600 }
            if sample.dungeon then
                -- Keep three distinct destinations even if Mira picked one of
                -- the two fixed maps. Never reuse Stockade quests elsewhere.
                plan.dungeon = sample.dungeon == firstDungeon and ns.FellowService.DEMO_QUESTS.dungeon or sample.dungeon
                plan.instance = readiness.DungeonQuests(plan.dungeon) or {}
            elseif kinds[1] == "dungeon" then
                plan.dungeon, plan.instance = DemoDestination("dungeon")
                firstDungeon = plan.dungeon
            elseif kinds[1] == "quest" then
                plan.zone, plan.outdoor = DemoDestination("quest")
            end
            others[Key(person.name)] = plan
            count = count + 1
        end
    end
    local fan = ns.FellowService.SamplePerson(DEMO_FAN)
    if fan and not fans[Key(fan.name)] then
        fans[Key(fan.name)] = { name = fan.name, at = now - 600, demo = true,
            class = fan.class, level = fan.level, zone = fan.zone }
    end
    Changed()
    return count
end

---------------------------------------------------------------------------
-- What sharing hears
---------------------------------------------------------------------------

local function Same(a, b)
    return a and b and table.concat(a.kinds, ",") == table.concat(b.kinds, ",") and a.dungeon == b.dungeon
        and a.zone == b.zone and a.roles == b.roles
end

-- A friend's readiness (nil: ended). A new one brings a card, once per
-- CARD_SPAN; a changed one only updates the list.
local function OnReadiness(name, r)
    if not (readiness.enabled and name) then
        return
    end
    local key = Key(name)
    local before = others[key]
    -- A kind of a newer version this one cannot name is left out.
    local known, seen = {}, {}
    for _, kind in ipairs(r and r.kinds or {}) do
        if KNOWN[kind] and not seen[kind] then
            seen[kind] = true
            known[#known + 1] = kind
        end
    end
    if r and #known == 0 then
        r = nil
    end
    if r then
        r.kinds = known
        r.name = name
        r.updatedAt = readiness.ValidUpdate(r.updatedAt, readiness.ServerNow())
        others[key] = r
    else
        others[key] = nil
    end
    if not Same(before, r) then
        interested[key] = nil
    end
    local now = GetTime()
    if r and not Same(before, r) and not (shownAt[key] and now - shownAt[key] < CARD_SPAN) then
        shownAt[key] = now
        ns:Fire("READINESS_NEW", name, r)
    end
    Changed()
end

-- Someone would come along: only while the player's readiness runs, one
-- card per friend and readiness.
local function OnInterest(name)
    if not (readiness.enabled and name and readiness.Own()) then
        return
    end
    local key = Key(name)
    if fans[key] then
        return
    end
    fans[key] = { name = name, at = time() }
    ns:Fire("READINESS_INTEREST", name)
    Changed()
end

-- A friend said hello: they get the player's readiness, or that none runs,
-- since an end lost in the queue (a /reload during a boss fight) would
-- otherwise stay with them until the player goes offline.
local function OnHello(name)
    local sharing = Sharing()
    if readiness.enabled and sharing and name then
        sharing.Tell(name, Message(readiness.Own()))
    end
end

local function OnGone(name)
    local key = name and Key(name)
    if key and others[key] then
        others[key], interested[key] = nil, nil
        Changed()
    end
end

local listening = false

function readiness:OnEnable()
    if not listening then
        listening = true
        ns:On("FRIEND_READINESS", OnReadiness)
        ns:On("FRIEND_INTEREST", OnInterest)
        ns:On("FRIEND_HELLO", OnHello)
        ns:On("FRIEND_GONE", OnGone)
    end
    self:RegisterEvent("PLAYER_LOGOUT")
    Back()
    self:RegisterEvent("QUEST_LOG_UPDATE")
    Changed()
end

-- Quest progress can fire in bursts. Rebuild only an index in use, and
-- send only when the selected IDs changed, preserving the plan's age.
function readiness:QUEST_LOG_UPDATE()
    local own = readiness.Own()
    if pending or not (index or SharesQuests(own)) then
        return
    end
    pending = true
    self:After(0.5, function()
        pending, index = nil, nil
        local plan = readiness.Own()
        if SharesQuests(plan) then
            TellAll(true)
        end
        Changed()
    end)
end

-- The saved data is written after this event: the readiness keeps when the
-- player left, so that the next login knows how long they were away.
function readiness:PLAYER_LOGOUT()
    local saved = readiness.Own()
    if saved then
        saved.leftAt = time()
    end
end

-- Switched off, the player's readiness ends for their friends too.
function readiness:OnDisable(restarting)
    ns.ReadinessLevelService.Clear()
    index, pending, lastMessage = nil, nil, nil
    others, interested, shownAt = {}, {}, {}
    if restarting then
        fans = {}
        Changed()
    else
        readiness.End()
    end
end
