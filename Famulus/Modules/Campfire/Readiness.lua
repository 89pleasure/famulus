-- Readiness: what the player is up for right now ("The Deadmines,
-- Questing"), shown to friends and guild members with Famulus at the campfire
-- (the campfire's tab), and theirs to the player. Whoever would like to
-- come along says so with a click. The live feed shows a friend's new
-- readiness and an interest in the player's (LiveFeed.lua).
--
-- Sharing carries it (Sharing.lua, "1~B" and "1~I"): to everyone whose
-- Famulus answered this session when it is set or ended, and to whoever says
-- hello later. Nothing is passed on through others, and nothing is kept of
-- anyone else: a friend's readiness lasts until they end it or go offline.
--
-- It has no deadline: it runs until the player ends it, or until they were
-- logged out for longer than AWAY (players forget to end it; a /reload or
-- another character keeps it).
--
--   readiness.Own() -> { kinds = { "dungeon", ... }, dungeon, updatedAt } or nil
--   readiness.Set(kinds, dungeon) / readiness.End()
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
    category = "campfire",
    icon = "fire", -- its entry in the settings (UI.media)
    preview = "readiness", -- its picture there (UI/Previews/Campfire.lua)
    default = false,
    requires = { "C_ChatInfo.SendAddonMessage" },
})

readiness.KINDS = { "dungeon", "quest", "level", "craft", "pvp", "chat" }
readiness.ICONS = { dungeon = "shield", quest = "flag", level = "star", craft = "hammer", pvp = "swords", chat = "chat" }
readiness.MAX = 3 -- kinds at once
readiness.SUGGEST = 5 -- dungeons the window suggests besides "any"
readiness.AWAY = 60 * 60 -- seconds logged out after which the player's readiness ends

local CARD_SPAN = 60 -- seconds: one card per friend at most in this
local KNOWN = {}
for _, kind in ipairs(readiness.KINDS) do
    KNOWN[kind] = true
end

local others = {} -- key -> { name, kinds, dungeon, updatedAt }
local interested = {} -- key -> true: the player said they would come along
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
    local saved = type(FamulusDB) == "table" and FamulusDB.readiness or nil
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

-- Back after a logout: logged out for longer than AWAY, the readiness ended;
-- sooner (a /reload, another character), it runs on.
local function Back()
    local saved = Saved()
    if saved and saved.leftAt then
        if time() - saved.leftAt > readiness.AWAY then
            FamulusDB.readiness = nil
        else
            saved.leftAt = nil
        end
    end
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

-- The message of the player's readiness; ended without one.
local function Message(own)
    local stamp = own and readiness.ValidUpdate(own.updatedAt, readiness.ServerNow())
    return ns.SharingCodecService.EncodeReadiness(own and own.kinds, own and own.dungeon, stamp)
end

local function TellAll()
    local sharing = Sharing()
    if sharing then
        sharing.TellAll(Message(readiness.Own()))
    end
end

-- kinds: up to MAX of KINDS; dungeon: a map ID of FellowService.dungeons or
-- nil (any).
function readiness.Set(kinds, dungeon)
    if not readiness.enabled or type(FamulusDB) ~= "table" then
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
    local hasDungeon = false
    for _, kind in ipairs(list) do
        hasDungeon = hasDungeon or kind == "dungeon"
    end
    FamulusDB.readiness = {
        kinds = list,
        dungeon = hasDungeon and tonumber(dungeon) or nil,
        updatedAt = readiness.ServerNow(),
    }
    TellAll()
    Changed()
    return true
end

function readiness.End()
    if type(FamulusDB) == "table" and FamulusDB.readiness then
        FamulusDB.readiness = nil
        TellAll()
    end
    fans = {}
    Changed()
end

function readiness.Of(name)
    return readiness.enabled and name and others[Key(name)] or nil
end

-- Every friend whose readiness runs, as { name = r }: the campfire's tab
-- "Readiness" lists them.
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
    return name ~= nil and interested[Key(name)] == true
end

-- Tells a friend the player would come along, once per readiness of theirs.
-- A sample friend's only lights up: nothing is sent.
function readiness.Interest(name)
    local sharing, key = Sharing(), name and Key(name)
    local r = key and readiness.Of(name)
    if not (r and sharing) or interested[key] then
        return false
    end
    if not r.demo and not sharing.Tell(name, ns.SharingCodecService.EncodeInterest()) then
        return false
    end
    interested[key] = true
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
    if type(name) == "string" and name ~= "" and not ns.IsSecret(name) then
        return name
    end
    for _, row in ipairs(ns.FellowService.dungeons) do
        if row.map == map then
            return row.name
        end
    end
    return nil
end

function readiness.Activity(kind, dungeon)
    local name = kind == "dungeon" and dungeon and readiness.DungeonName(dungeon)
    return name or ns.L["ui_ready_kind_" .. kind]
end

-- "The Deadmines, Questing": the kinds, a dungeon by its name.
function readiness.Text(r)
    local parts = {}
    for _, kind in ipairs(r.kinds) do
        parts[#parts + 1] = readiness.Activity(kind, r.dungeon)
    end
    return table.concat(parts, ", ")
end

-- A player can deliberately pick a nearby dungeon in the editor. Only
-- propose it to someone else within its stated range, using a live level.
function readiness.FitsDungeon(map, level)
    if ns.IsSecret(level) or type(level) ~= "number" then
        return false
    end
    for _, row in ipairs(ns.FellowService.dungeons) do
        if row.map == map then
            return level >= row.low and level <= row.high
        end
    end
    return false
end

-- The dungeons the window suggests: those made for about the player's level.
function readiness.Suggested(level)
    local list = {}
    if ns.IsSecret(level) then
        return list
    end
    level = tonumber(level) or 1
    for _, row in ipairs(ns.FellowService.dungeons) do
        if level >= row.low - 3 and level <= row.high + 2 and #list < readiness.SUGGEST then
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

local DEMO = {
    { "dungeon" },
    { "quest", "level" },
    { "pvp" },
}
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

function readiness.Demo()
    if not readiness.enabled then
        return 0
    end
    readiness.ClearDemo()
    local now = time()
    local server = readiness.ServerNow()
    local level = UnitLevel and UnitLevel("player")
    local count = 0
    for index, kinds in ipairs(DEMO) do
        local person = ns.FellowService.SamplePerson(index)
        if person then
            local dungeon = kinds[1] == "dungeon" and readiness.Suggested(level)[1] or nil
            others[Key(person.name)] = { name = person.name, class = person.class, kinds = kinds,
                dungeon = dungeon, demo = true, updatedAt = server and server - (index - 1) * 3600 - 600 }
            count = count + 1
        end
    end
    local fan = ns.FellowService.SamplePerson(DEMO_FAN)
    if fan then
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
end

-- A friend's readiness (nil: ended). A new one brings a card, once per
-- CARD_SPAN; a changed one only changes the campfire.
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
    Changed()
end

-- The saved data is written after this event: the readiness keeps when the
-- player left, so that the next login knows how long they were away.
function readiness:PLAYER_LOGOUT()
    local saved = Saved()
    if saved then
        saved.leftAt = time()
    end
end

-- Switched off, the player's readiness ends for their friends too.
function readiness:OnDisable()
    if type(FamulusDB) == "table" and FamulusDB.readiness then
        FamulusDB.readiness = nil
        TellAll()
    end
    others, interested, fans, shownAt = {}, {}, {}, {}
    Changed()
end
