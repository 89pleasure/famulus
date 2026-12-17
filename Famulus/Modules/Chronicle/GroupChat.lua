-- Tells the player's party in chat what the group cares about: a challenge
-- completed and an instance cleared (its last boss defeated: "Uldaman
-- cleared"). Level-ups stay out: they mean nothing to a group (the owner).
-- A cleared instance was the group's work, so its line thanks them.
-- Everyone in the party reads it, with Famulus or without:
--
--   "{rt2} Famulus: Uldaman cleared. Thanks, Mira, Tom and Lysa!"
--
-- The client draws {rt2} as the orange circle raid icon for everyone; an
-- addon cannot send a picture of its own, the server removes |T escapes.
-- For Famulus users a chat filter puts the flame logo in its place. The
-- sentences are the chronicle's own, in the sender's language.
--
-- Party and instance groups only: never solo, in a raid, a battleground or
-- an arena. It listens to the chronicle, not to the game: no event, no timer
-- while idle. Lines go out GAP seconds apart; during chat lockdown (boss
-- fights) they wait, and one older than MAX_AGE is dropped. The first line
-- tells the player once per account where to switch it off.

local _, ns = ...

local IsPlainText = ns.ChatService.IsPlainText

local groupChat = ns:NewFeature({
    id = "groupChat",
    category = "chronicle",
    icon = "chat", -- its entry in the settings (UI.media)
    preview = "groupChat", -- its picture there (UI/Previews/Chronicle.lua)
    -- The owner's decision (2026-11-29): on, with a switch to turn it off.
    default = true,
    requires = {
        "C_ChatInfo.SendChatMessage", "IsInGroup", "IsInRaid",
        "ChatFrameUtil.AddMessageEventFilter", "ChatFrameUtil.RemoveMessageEventFilter",
    },
})

local TOKEN = "{rt2}"
local MARKER = TOKEN .. " Famulus: "
groupChat.LOGO = "|TInterface\\AddOns\\Famulus\\Media\\logo:0|t"
local MAX_BYTES = 255 -- the most a chat message carries
local GAP = 1.5 -- seconds between two lines
local LOCK_RETRY = 2 -- seconds between looks while chat is locked
local MAX_AGE = 120 -- seconds a line may wait

groupChat.MARKER = MARKER

local queue, pumping, lastSent = {}, false, nil

-- "PARTY" or "INSTANCE_CHAT" while in such a group, else nil.
local function Channel()
    if not IsInGroup() or IsInRaid() then
        return nil
    end
    if IsInInstance then
        local inside, kind = IsInInstance()
        if not ns.IsSecret(inside) and inside and IsPlainText(kind) and (kind == "pvp" or kind == "arena") then
            return nil
        end
    end
    if LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then
        return "INSTANCE_CHAT"
    end
    return "PARTY"
end

-- What the party hears of an entry, or nil.
local function Line(entry)
    local kind = entry.k
    -- A boss only as an instance cleared, on every run: "for the first time"
    -- would mean "since Famulus runs", which is false for whoever played before.
    if kind ~= "achievement" and not (kind == "boss" and type(entry.instance) == "string") then
        return nil
    end
    local told = entry
    -- A challenge as the game's link, which every client can click.
    local link = kind == "achievement" and GetAchievementLink and tonumber(entry.id) and GetAchievementLink(entry.id)
    if IsPlainText(link) then
        told = setmetatable({ name = link }, { __index = entry })
    end
    local line = ns.ChronicleService.Text(told)
    if kind == "boss" then
        line = groupChat.Thanks(line, entry.with)
    end
    local text = MARKER .. line
    return #text <= MAX_BYTES and text or nil
end

-- A boss is the group's doing: the line thanks them by first name, as players
-- call each other in chat. Never by alias: aliases are the player's own.
function groupChat.Thanks(line, with)
    local names = {}
    for _, name in ipairs(type(with) == "table" and with or {}) do
        local first = IsPlainText(name) and name:match("^[^%s%-]+")
        if first then
            names[#names + 1] = first
        end
    end
    if #names == 0 then
        return ns.L.c_chat_thanks_all:format(line)
    end
    return ns.L.c_chat_thanks:format(line, ns.NameList(names))
end

local function TellOnce()
    local db = ns.global
    if db and not db.groupChatTold then
        db.groupChatTold = true
        -- Print, not Notify: it says once what was posted in the player's name, even with feedback off.
        ns:Print(ns.L.msg_group_chat_told:format(ns.L.f_groupChat, ns.L.area_chronicle .. " » " .. ns.L.cat_general))
    end
end

local function Pump()
    pumping = false
    local now = GetTime()
    while queue[1] and now - queue[1].at > MAX_AGE do
        table.remove(queue, 1)
    end
    if not queue[1] then
        return
    end
    local channel = Channel()
    if not channel then
        queue = {} -- left the group: the news is for the group it was meant for
        return
    end
    local wait
    if ns.ChatService.InLockdown() then
        wait = LOCK_RETRY
    elseif lastSent and now - lastSent < GAP then
        wait = GAP - (now - lastSent)
    end
    if wait then
        -- Snapshot only delayed lines. Never replace the original audience
        -- on a retry, even if a different party is already active.
        if not queue[1].channel then
            queue[1].channel, queue[1].party = channel, ns.GroupService.PartyKey()
        end
    else
        if queue[1].channel then
            local party = ns.GroupService.PartyKey()
            while queue[1] and (not party or queue[1].party ~= party or queue[1].channel ~= channel) do
                table.remove(queue, 1)
            end
            if not queue[1] then return end
        end
        C_ChatInfo.SendChatMessage(table.remove(queue, 1).text, channel)
        lastSent = now
        TellOnce()
        if not queue[1] then
            return
        end
        wait = GAP
    end
    pumping = true
    groupChat:After(wait, Pump)
end

local function OnChronicleChanged(entry)
    if not groupChat.enabled or type(entry) ~= "table" or entry.who or entry.demo then
        return
    end
    -- Caught up on or replayed: no news any more.
    if time() - (tonumber(entry.t) or 0) > ns.ChronicleService.FRESH then
        return
    end
    local channel = Channel()
    if not channel then return end
    local text = Line(entry)
    if text then
        local line = { text = text, at = GetTime() }
        queue[#queue + 1] = line
        if pumping then
            line.channel, line.party = channel, ns.GroupService.PartyKey()
        else
            Pump()
        end
    end
end

-- The flame in place of the raid icon, for Famulus users. A filter gets the
-- chat frame, the event and its arguments; false and the arguments anew
-- change the line.
local function Filter(_, _, message, ...)
    if IsPlainText(message) and message:sub(1, #MARKER) == MARKER then
        return false, groupChat.LOGO .. message:sub(#TOKEN + 1), ...
    end
    return false
end
groupChat.Filter = Filter

local CHANNELS = { "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER" }

function groupChat:OnEnable()
    self:Once("listen", function()
        ns:On("CHRONICLE_CHANGED", OnChronicleChanged)
    end)
    for _, event in ipairs(CHANNELS) do
        ChatFrameUtil.AddMessageEventFilter(event, Filter)
    end
end

function groupChat:OnDisable()
    queue, pumping = {}, false
    for _, event in ipairs(CHANNELS) do
        ChatFrameUtil.RemoveMessageEventFilter(event, Filter)
    end
end
