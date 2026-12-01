-- Readiness: what the player is up for today ("The Deadmines, Questing, this
-- evening"), shown to friends and guild members with Famulus at the campfire
-- (the campfire's tab), and theirs to the player. Whoever would like to
-- come along says so with a click. The live feed shows a friend's new
-- readiness and an interest in the player's (LiveFeed.lua).
--
-- Sharing carries it (Sharing.lua, "1~B" and "1~I"): to everyone whose
-- Famulus answered this session when it is set or ended, and to whoever says
-- hello later. Nothing is passed on through others, and nothing is kept of
-- anyone else: a readiness is for today, and ends by itself.
--
--   readiness.Own() -> { kinds = { "dungeon", ... }, dungeon, when, untilT } or nil
--   readiness.Set(kinds, dungeon, when) / readiness.End()
--   readiness.Of(name) -> a friend's readiness, still running, or nil
--   readiness.Interest(name) -> whether it went out; readiness.Interested(name)
--   readiness.Fans() -> { { name, at } }: interested in the player's
--   readiness.Text(r) -> "The Deadmines, Questing"; readiness.When(r) -> "This evening"
--
-- Saved: FamulusCharDB.readiness = { kinds, dungeon, when, untilT } while it runs.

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
readiness.WHEN = { "now", "evening", "day" }
readiness.MAX = 3 -- kinds at once
readiness.SUGGEST = 5 -- dungeons the window suggests besides "any"

local SPAN = 2 * 60 * 60 -- "now", and the least any readiness lasts
local EVENING = 23 -- o'clock "this evening" ends
local CARD_SPAN = 60 -- seconds: one card per friend at most in this
local KNOWN = {}
for _, kind in ipairs(readiness.KINDS) do
    KNOWN[kind] = true
end

local others = {} -- key -> { name, kinds, dungeon, when, untilT }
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

-- When a readiness set now ends: "now" in SPAN, "this evening" at EVENING
-- o'clock, "until the end of the day" at midnight; never sooner than SPAN.
function readiness.Until(when, now)
    local day = date("*t", now)
    local at = 0
    if when == "evening" then
        at = time({ year = day.year, month = day.month, day = day.day, hour = EVENING, min = 0, sec = 0 })
    elseif when == "day" then
        at = time({ year = day.year, month = day.month, day = day.day + 1, hour = 0, min = 0, sec = 0 })
    end
    return math.max(at, now + SPAN)
end

local function Running(r)
    return r ~= nil and type(r.untilT) == "number" and r.untilT > time() and #r.kinds > 0
end

function readiness.Own()
    local saved = type(FamulusCharDB) == "table" and FamulusCharDB.readiness or nil
    if type(saved) ~= "table" or type(saved.kinds) ~= "table" or not Running(saved) then
        return nil
    end
    return saved
end

-- The message of the player's readiness; ended without one.
local function Message(own)
    return ns.SharingCodecService.EncodeReadiness(own and own.untilT - time() or 0, own and own.kinds,
        own and own.dungeon, own and own.when)
end

local function TellAll()
    local sharing = Sharing()
    if sharing then
        sharing.TellAll(Message(readiness.Own()))
    end
end

-- kinds: up to MAX of KINDS; dungeon: a map ID of CompanionService.dungeons or
-- nil (any); when: one of WHEN.
function readiness.Set(kinds, dungeon, when)
    if not readiness.enabled or type(FamulusCharDB) ~= "table" then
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
    when = (when == "now" or when == "day") and when or "evening"
    FamulusCharDB.readiness = {
        kinds = list,
        dungeon = hasDungeon and tonumber(dungeon) or nil,
        when = when,
        untilT = readiness.Until(when, time()),
    }
    TellAll()
    Changed()
    return true
end

function readiness.End()
    if type(FamulusCharDB) == "table" and FamulusCharDB.readiness then
        FamulusCharDB.readiness = nil
        TellAll()
    end
    fans = {}
    Changed()
end

function readiness.Of(name)
    local r = name and others[Key(name)]
    if not (readiness.enabled and Running(r)) then
        return nil
    end
    return r
end

-- Every friend whose readiness runs, as { name = r }.
function readiness.Others()
    local list = {}
    for key, r in pairs(others) do
        if readiness.enabled and Running(r) then
            list[r.name] = r
        else
            others[key] = nil
        end
    end
    return list
end

function readiness.Interested(name)
    return name ~= nil and interested[Key(name)] == true
end

-- Tells a friend the player would come along, once per readiness of theirs.
function readiness.Interest(name)
    local sharing, key = Sharing(), name and Key(name)
    if not (key and readiness.Of(name) and sharing) or interested[key] then
        return false
    end
    if not sharing.Tell(name, ns.SharingCodecService.EncodeInterest()) then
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
    for _, row in ipairs(ns.CompanionService.dungeons) do
        if row.map == map then
            return row.name
        end
    end
    return nil
end

-- "The Deadmines, Questing": the kinds, a dungeon by its name.
function readiness.Text(r)
    local L, parts = ns.L, {}
    for _, kind in ipairs(r.kinds) do
        local text = L["ui_ready_kind_" .. kind]
        if kind == "dungeon" and r.dungeon then
            text = readiness.DungeonName(r.dungeon) or text
        end
        parts[#parts + 1] = text
    end
    return table.concat(parts, ", ")
end

-- "This evening", or for a friend's of a newer version "until 23:00".
function readiness.When(r)
    local L = ns.L
    if r.when then
        return L["ui_ready_when_" .. r.when]
    end
    return L.ui_ready_until:format(ns.FormatTime(r.untilT))
end

-- The dungeons the window suggests: those made for about the player's level.
function readiness.Suggested(level)
    local list = {}
    level = tonumber(level) or 1
    for _, row in ipairs(ns.CompanionService.dungeons) do
        if level >= row.low - 3 and level <= row.high + 2 and #list < readiness.SUGGEST then
            list[#list + 1] = row.map
        end
    end
    return list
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
    local known = {}
    for _, kind in ipairs(r and r.kinds or {}) do
        if KNOWN[kind] then
            known[#known + 1] = kind
        end
    end
    if r and #known == 0 then
        r = nil
    end
    if r then
        r.kinds = known
        r.name = name
        r.untilT = time() + r.seconds
        others[key] = r
    else
        others[key] = nil
    end
    if not Same(before, r) then
        interested[key] = nil
    end
    local now = GetTime()
    if r and not (Running(before) and Same(before, r)) and not (shownAt[key] and now - shownAt[key] < CARD_SPAN) then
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

-- A friend said hello: they get the player's readiness, if one runs.
local function OnHello(name)
    local sharing, own = Sharing(), readiness.Own()
    if readiness.enabled and own and sharing and name then
        sharing.Tell(name, Message(own))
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
    Changed()
end

-- Switched off, the player's readiness ends for their friends too.
function readiness:OnDisable()
    if type(FamulusCharDB) == "table" and FamulusCharDB.readiness then
        FamulusCharDB.readiness = nil
        TellAll()
    end
    others, interested, fans, shownAt = {}, {}, {}, {}
    Changed()
end
