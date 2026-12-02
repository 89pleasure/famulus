-- Wire format for the chronicle's addon messages.
-- Messages (fields separated by "~", at most 255 bytes):
--   1~P~<release>         to the guild: "I am here"; answered with a hello
--   1~H~<time>~<release>  hello: "I have your news up to <time>"
--                         <release>: the sender's Famulus ("0.4.0"), only a
--                         plain release; older versions skip it
--                         (Core/NewsService.lua tells of a newer one)
--   1~E~<time>~<kind>~k=v;k=v   one chronicle entry of the sender; among
--                         the values p=<time of the sender's entry before
--                         it>, by which the receiver sees that one got lost
--   1~S~<level>~id=n;id=n~<class>   the sender's level, statistics and
--                         class ("MAGE"); older versions leave the class out
--                         and ignore it
--   1~O~<who>~<time>      offer: "I have news of <who> up to <time>"
--   1~W~<who>~<time>      want: "send me what you have of <who> after <time>"
--   1~R~<who>~<time>~<kind>~k=v;k=v   one entry of <who>, passed on
--   1~X~<time>~<kind>~<reaction>~k=v  the sender's reaction to an entry of
--                         the receiver's ("cheer", "heart", ...; empty:
--                         taken back); k=v
--                         tells two entries of one second apart
--   1~G                   up for a group (who is nearby)
--   1~B~<seconds>~<kinds>~<dungeon>~<when>   the sender's readiness
--                         (Modules/Campfire/Readiness.lua): seconds left,
--                         kinds "dungeon,quest", a dungeon's map ID or
--                         empty, "now", "evening" or "day"; 0 and no kinds:
--                         ended
--   1~I                   interest: the sender would come along

local _, ns = ...
local Chronicle = ns.ChronicleService

local VERSION = "1"
local MAX_TEXT = 60 -- bytes of a name or place in a message
local Codec = { VERSION = VERSION }
ns.SharingCodecService = Codec

-- What may travel, per kind: field -> "n" (number) or "s" (text).
local FIELDS = {
    level = { level = "n", zone = "s" },
    death = { level = "n", zone = "s", inside = "n" },
    boss = { id = "n", name = "s", zone = "s", first = "n", instance = "s", map = "n" },
    achievement = { id = "n", name = "s", icon = "n" },
    zone = { level = "n", zone = "s" },
    instance = { instance = "s", level = "n", map = "n" },
    pvpRank = { rank = "n", name = "s" },
    profession = { skill = "n", name = "s", icon = "n" },
    ability = { ability = "s", name = "s", level = "n" },
    item = { item = "n", name = "s", level = "n", zone = "s" },
    mount = { mount = "n", name = "s", icon = "n", level = "n", zone = "s" },
    skill = { skill = "n", name = "s", rank = "n", icon = "n" },
    joined = { level = "n" },
    milestone = { milestone = "s", count = "n", level = "n", zone = "s" },
}
local PREVIOUS = { p = "n" }

function Codec.SupportsEntry(kind)
    return FIELDS[kind] ~= nil
end

function Codec.Decode(text)
    return strsplit("~", text)
end

-- The kind of a message, "H" for "1~H~...".
function Codec.KindOf(text)
    return type(text) == "string" and string.match(text, "^%d+~(%u)") or "?"
end

-- Text that is safe inside a message and on screen: no separators, no
-- escape sequences, not too long.
local function Clean(text)
    text = string.gsub(tostring(text), "[~;=|%c]", " ")
    if #text > MAX_TEXT then
        text = string.sub(text, 1, MAX_TEXT)
        text = string.gsub(text, "[\192-\255][\128-\191]*$", "") -- no half UTF-8 character
    end
    return text
end

-- The values of an entry as "k=v;k=v", those named in fields only: field
-- -> "n" (number) or "s" (text).
local function EncodeFields(entry, fields)
    local parts = {}
    for field, kind in pairs(fields) do
        local value = entry[field]
        if kind == "n" and type(value) == "number" then
            parts[#parts + 1] = field .. "=" .. string.format("%d", value)
        elseif kind == "s" and type(value) == "string" and value ~= "" then
            parts[#parts + 1] = field .. "=" .. Clean(value)
        end
    end
    table.sort(parts)
    return table.concat(parts, ";")
end

-- An entry as "1~E~..." or, with who, as "1~R~<who>~...". before: for an
-- own entry the time of the one before it (ChronicleService.OwnBefore), sent
-- along as "p" (see handlers.E); left out where the message would grow too
-- long. Older versions drop the value as one they do not know.
function Codec.EncodeEntry(entry, who, before)
    local fields = FIELDS[entry.k]
    if not fields then
        return nil
    end
    local head = who and (VERSION .. "~R~" .. Clean(who)) or (VERSION .. "~E")
    local values = EncodeFields(entry, fields)
    local text = table.concat({ head, string.format("%d", entry.t), entry.k, values }, "~")
    if before and before > 0 then
        local longer = text .. (values ~= "" and ";" or "") .. string.format("p=%d", before)
        if #longer <= 255 then
            return longer
        end
    end
    return text
end

-- The player's reaction to a friend's entry, as it is now, as "1~X~...".
function Codec.EncodeReaction(entry)
    return table.concat({ VERSION, "X", string.format("%d", entry.t), entry.k, entry.mine or "",
        EncodeFields(entry, Chronicle.MARKS) }, "~")
end

-- A whole number as a message writes it: digits only, and no more of them
-- than a time or an ID has. tonumber alone also reads "1e999" (infinite),
-- "nan" and "0x10"; a time that is no number would break the order of the
-- chronicle's entries.
function Codec.Int(text)
    if type(text) ~= "string" or #text > 10 or not string.match(text, "^%d+$") then
        return nil
    end
    return tonumber(text)
end

-- "k=v;k=v" -> table, keeping only the fields that kind allows.
local function DecodeFields(text, fields)
    local values = {}
    for field, value in string.gmatch(text or "", "([%a]+)=([^;]*)") do
        local kind = fields[field]
        if kind == "n" then
            values[field] = Codec.Int(value)
        elseif kind == "s" and value ~= "" then
            values[field] = Clean(value)
        end
    end
    return values
end

-- The installed release for the greetings; none for an alpha, a beta or a
-- build by hand ("dev").
local function Release()
    return string.match(ns.version or "", "^%d+%.%d+%.%d+$")
end

function Codec.GuildGreeting()
    return table.concat({ VERSION, "P", Release() }, "~")
end

function Codec.EncodeHello(since)
    return table.concat({ VERSION, "H", string.format("%d", since), Release() }, "~")
end

function Codec.EncodeOffer(who, newest)
    return table.concat({ VERSION, "O", Clean(who), string.format("%d", newest) }, "~")
end

function Codec.EncodeRequest(who, since)
    return table.concat({ VERSION, "W", Clean(who), string.format("%d", since) }, "~")
end

function Codec.EncodeStatistics(level, stats, classFile)
    local parts = {}
    for id, value in pairs(stats) do
        parts[#parts + 1] = string.format("%d=%d", id, value)
    end
    table.sort(parts)
    return table.concat({ VERSION, "S", string.format("%d", level), table.concat(parts, ";"), classFile }, "~")
end

local READY_MOST = 24 * 60 * 60 -- seconds a readiness may run at most
local READY_KINDS = 3
local READY_WHEN = { now = true, evening = true, day = true }

-- A readiness as "1~B~...": seconds left, its kinds, its dungeon, when.
-- Without kinds or time, it ended.
function Codec.EncodeReadiness(seconds, kinds, dungeon, when)
    seconds = math.max(0, math.floor(seconds or 0))
    if not kinds or #kinds == 0 or seconds == 0 then
        return table.concat({ VERSION, "B", "0", "", "", "" }, "~")
    end
    return table.concat({ VERSION, "B", string.format("%d", seconds), table.concat(kinds, ","),
        dungeon and string.format("%d", dungeon) or "", when or "" }, "~")
end

-- Untrusted: only plain words of letters, three at most, and at most a day.
-- A kind this version does not know is kept: the window names it as it can.
-- Returns nil for a readiness that ended.
function Codec.DecodeReadiness(seconds, kinds, dungeon, when)
    seconds = Codec.Int(seconds)
    if not seconds or seconds == 0 then
        return nil
    end
    local list = {}
    for kind in string.gmatch(kinds or "", "[^,]+") do
        if #list < READY_KINDS and #kind <= 12 and string.match(kind, "^%l+$") then
            list[#list + 1] = kind
        end
    end
    if #list == 0 then
        return nil
    end
    return {
        seconds = math.min(seconds, READY_MOST),
        kinds = list,
        dungeon = Codec.Int(dungeon),
        when = READY_WHEN[when or ""] and when or nil,
    }
end

function Codec.EncodeInterest()
    return VERSION .. "~I"
end

function Codec.DecodeEntry(kind, when, fields)
    local allowed = FIELDS[kind]
    if not allowed then
        return nil
    end
    local entry = DecodeFields(fields, allowed)
    entry.t = Codec.Int(when)
    return entry
end

function Codec.PreviousEntryTime(fields)
    return DecodeFields(fields, PREVIOUS).p
end

function Codec.DecodeReaction(when, marks)
    return Codec.Int(when), DecodeFields(marks, Chronicle.MARKS)
end

function Codec.DecodeStatistics(level, fields)
    local stats = {}
    for pair in string.gmatch(fields or "", "[^;]+") do
        local id, value = string.match(pair, "^([^=]+)=(.+)$")
        id, value = Codec.Int(id), Codec.Int(value)
        if id and value then
            stats[id] = value
        end
    end
    return { level = Codec.Int(level) or 0, numbers = stats }
end
