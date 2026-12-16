-- One complete snapshot per character. Only the guild channel carries it.
local _, ns = ...
local exchange = ns:NewFeature({
    id = "exchange", category = "exchange", default = false, icon = "chest", preview = "exchange",
    requires = { "C_ChatInfo.SendAddonMessage", "C_ChatInfo.RegisterAddonMessagePrefix",
        "GetGuildInfo", "GetGuildRosterInfo", "GetNumGuildMembers", "IsInGuild", "UnitName",
        "C_Item.GetItemInfo", "C_Item.GetItemInfoInstant" },
})
local Social, Plain = ns.SocialService, ns.ChatService.IsPlainText
local PREFIX = "FamulusTrade"
local guild, members, pending, greeting
local function Changed()
    ns:Fire("EXCHANGE_CHANGED")
end

-- Ten 10-digit IDs on either side still fit in a single addon message.
exchange.LIMIT = 10
exchange.waiting = {}
function exchange.Decode(text)
    if not Plain(text) or #text > 224 then return end
    local mode, want, offer = text:match("^1([HD])~([%d,]*)~([%d,]*)$")
    if not mode then return end
    local seen, post = {}, {}
    for side, field in ipairs({ want, offer }) do
        local ids = {}
        for token in field:gmatch("%d+") do
            local id = tonumber(token)
            if #token > 10 or id < 1 or id > 2147483647 or seen[id] or #ids >= exchange.LIMIT then return end
            seen[id] = true
            ids[#ids + 1] = id
        end
        if table.concat(ids, ",") ~= field then return end
        post[side] = ids
    end
    return post, mode == "H"
end

local function Guild()
    local name = GetGuildInfo("player")
    if Plain(name) then return name end
end

function exchange.Data()
    if guild and guild == Guild() then return FamulusCharDB.exchange end
end

function exchange.Members()
    return members
end

-- The window and bag tooltips share the demo. Guild traffic always uses Data().
local demo
function exchange.Demo()
    if not exchange.enabled then return end
    local sample = ns.FellowService.DEMO_EXCHANGE
    demo = { demo = true, own = sample.own, posts = sample.posts }
    Changed()
end

function exchange.ClearDemo()
    demo = nil
    Changed()
end

function exchange.View()
    if not demo then return exchange.Data(), members end
    local locale = ns:GetLocaleCode()
    if demo.locale == locale and demo.people then return demo, demo.people end
    local people = {}
    for i in ipairs(demo.posts) do
        local person = ns.FellowService.SamplePerson(i)
        person.online = not ns.FellowService.DEMO_EXCHANGE.offline[i]
        people[i] = person
    end
    demo.locale, demo.people = locale, people
    return demo, people
end

-- Combine a burst of greetings or edits into one reply with the latest data.
local function Send()
    local data = exchange.Data()
    if not data then
        pending, greeting = nil, nil
        return
    end
    local retry = ns.ChatService.InLockdown()
    if not retry then
        local own = data.own
        local text = (greeting and "1H~" or "1D~") .. table.concat(own[1], ",") .. "~" .. table.concat(own[2], ",")
        local result = C_ChatInfo.SendAddonMessage(PREFIX, text, "GUILD")
        local codes = Enum and Enum.SendAddonMessageResult
        retry = codes and not ns.IsSecret(result) and result ~= nil and
            (result == codes.AddonMessageThrottle or result == codes.ChannelThrottle or result == codes.AddOnMessageLockdown)
    end
    if retry then
        exchange:After(5, Send)
    else
        pending, greeting = nil, nil
    end
end

local function Queue(hello)
    greeting = greeting or hello
    if pending then return end
    pending = true
    exchange:After(0.5 + math.random(), Send)
end

function exchange.PostChanged(post, original)
    for side = 1, 2 do
        local old, new = original[side], post[side]
        if #old ~= #new then return true end
        for i, id in ipairs(new) do
            if old[i] ~= id then return true end
        end
    end
    return false
end

function exchange.Save(post, owner)
    local data = demo or exchange.Data()
    if not data or data ~= owner then return false end
    if not exchange.PostChanged(post, data.own) then return true, false end
    data.own = post
    if not demo then Queue() end
    Changed()
    return true, true
end

-- Build the reverse lookup only on the first bag hover after a roster or post change.
local requests
local TOOLTIP_LIMIT = 3
local function OnlineFirst(a, b)
    if a.online ~= b.online then return a.online end
    return a.name < b.name
end

local function BagTooltip(tooltip)
    if tooltip ~= GameTooltip or not tooltip.GetProcessingTooltipInfo
        or (tooltip.IsForbidden and tooltip:IsForbidden()) then return end
    local info = tooltip:GetProcessingTooltipInfo()
    if not info or info.append or info.getterName ~= "GetBagItem" or not info.getterArgs then return end
    local bag, slot = (SafeUnpack or unpack)(info.getterArgs)
    local lastBag = NUM_TOTAL_EQUIPPED_BAG_SLOTS or (Enum.BagIndex and Enum.BagIndex.ReagentBag) or 5
    if ns.IsSecret(bag) or ns.IsSecret(slot) or type(bag) ~= "number" or type(slot) ~= "number"
        or bag < 0 or bag > lastBag or slot < 1 then return end
    local data = demo or exchange.Data()
    if not data or not next(data.posts) then return end
    local id = C_Container.GetContainerItemID(bag, slot)
    if ns.IsSecret(id) or not id then return end
    -- Sample names follow the selected language. Resolve them only when rebuilding.
    local demoLocale = demo and ns:GetLocaleCode()
    if not requests or requests.demoLocale ~= demoLocale then
        requests = { demoLocale = demoLocale }
        local roster = members
        if demo then roster = select(2, exchange.View()) end
        for key, post in pairs(data.posts) do
            local member = roster[key]
            if member then
                for _, item in ipairs(post[1]) do
                    local people = requests[item] or {}
                    people[#people + 1] = member
                    requests[item] = people
                end
            end
        end
    end
    local people = requests[id]
    if not people then return end
    if not people.sorted then
        table.sort(people, OnlineFirst)
        people.sorted = true
    end
    local shown = 0
    for _, member in ipairs(people) do
        local name = member.name
        if member.demo or not Social.Ignored(name) then
            if shown == TOOLTIP_LIMIT then
                local r, g, b = ns.UI.Color("text")
                tooltip:AddLine(ns.L.tt_exchange_more, r, g, b, true)
                break
            end
            if shown == 0 then tooltip:AddLine(ns.L.tt_exchange_wanted, ns.UI.Color("accent")) end
            local r, g, b = ns.UI.Color(member.online and "tooltipGuild" or "tooltipOffline")
            tooltip:AddLine("- " .. ns.ExchangeService.DisplayName(member), r, g, b, true)
            shown = shown + 1
        end
    end
end

local function Roster()
    requests = nil
    local name = Guild()
    local joined = guild ~= name
    local previous, changed = members, joined
    guild, members = name, {}
    if name then
        local data = FamulusCharDB.exchange
        if not data or data.guild ~= name then
            data = { guild = name, own = { {}, {} }, posts = {} }
            FamulusCharDB.exchange = data
        end
        Social.EachGuildMember(function(full, online, mobile, _, class)
            if full then
                local key, plain = Social.Key(full), Social.Plain(full)
                local old = not joined and previous and previous[key]
                local available = online and not mobile
                if old and old.name == plain and old.class == class and old.online == available then
                    members[key] = old
                else
                    members[key] = { name = plain, class = class, online = available }
                end
            end
        end, joined)
        if next(members) then
            if not previous or not next(previous) then changed = true end
            for key in pairs(data.posts) do
                local member, old = members[key], previous and previous[key]
                if not member or Social.Ignored(member.name) then
                    data.posts[key], changed = nil, true
                elseif member ~= old then
                    changed = true
                end
            end
        elseif previous and next(previous) then
            changed = true
        end
        if joined then Queue(true) end
    end
    if changed then Changed() end
end

function exchange:CHAT_MSG_ADDON(_, prefix, text, channel, sender)
    if not Plain(prefix) or prefix ~= PREFIX or not Plain(channel) or channel ~= "GUILD" or not Plain(sender) then return end
    local data = exchange.Data()
    local me = Social.FullName(UnitName("player"))
    local key = Social.Key(sender)
    if not data or not me or key == Social.Key(me) or Social.Ignored(sender) then return end
    local post, hello = exchange.Decode(text)
    if not post then return end
    if hello and (#data.own[1] > 0 or #data.own[2] > 0) then Queue() end
    if next(members) and not members[key] then return end
    -- A guild greeting can arrive before the first roster. Display only roster matches.
    if #post[1] + #post[2] == 0 then post = nil end
    local old = data.posts[key]
    if old and post and not exchange.PostChanged(post, old) then return end
    if post or data.posts[key] then
        data.posts[key] = post
        requests = nil
        Changed()
    end
end

-- A lookup and an explicit request can finish through different events.
-- Keep the request marked until a subsequent read actually resolves it.
local function ItemLoaded(_, event, id, success)
    if ns.IsSecret(id) or ns.IsSecret(success) then return end
    local request = exchange.waiting[id]
    if request and request[event] ~= success then
        request[event] = success
        -- A late event triggers another read. Only resolved data clears a timeout.
        request.failed = request.expired or not success
        Changed()
    end
end

-- One wake-up for all visible item deadlines, even on a large guild board.
-- Clearing waiting on exit also drops the old requests from the next pass.
local watchScheduled
local function ExpireItems()
    local now, earliest, changed = GetTime()
    for _, request in pairs(exchange.waiting) do
        if request.deadline then
            if request.deadline <= now + 0.001 then
                request.deadline, request.expired = nil, true
                if not request.failed then
                    request.failed, changed = true, true
                end
            elseif not earliest or request.deadline < earliest then
                earliest = request.deadline
            end
        end
    end
    watchScheduled = earliest ~= nil
    if earliest then exchange:After(earliest - now, ExpireItems) end
    if changed then Changed() end
end

function exchange.WatchItem(id)
    local request = exchange.waiting[id]
    if not request or request.deadline or request.expired then return end
    request.deadline = GetTime() + 8
    if not watchScheduled then
        watchScheduled = true
        exchange:After(8, ExpireItems)
    end
end

function exchange:OnEnable()
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType
        and Enum.TooltipDataType.Item and C_Container and C_Container.GetContainerItemID then
        self:Once("bagTooltip", function()
            TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, self:Guard(BagTooltip))
        end)
    end
    self:Once("prefix", function() C_ChatInfo.RegisterAddonMessagePrefix(PREFIX) end)
    self:RegisterEvent("CHAT_MSG_ADDON")
    self:RegisterEvent("GUILD_ROSTER_UPDATE", Roster)
    self:RegisterEvent("PLAYER_GUILD_UPDATE", Roster)
    self:RegisterEvent("CURSOR_CHANGED", function() ns:Fire("EXCHANGE_CURSOR") end)
    self:RegisterEvent("ITEM_DATA_LOAD_RESULT", ItemLoaded)
    self:RegisterEvent("GET_ITEM_INFO_RECEIVED", ItemLoaded)
    if C_Item.GetItemCount then
        self:RegisterEvent("BAG_UPDATE_DELAYED", Changed)
        self:RegisterEvent("BANKFRAME_OPENED", Changed)
        self:RegisterEvent("PLAYERBANKSLOTS_CHANGED", Changed)
    end
    if HandleModifiedItemClick and IsModifiedClick then
        self:HookFunction("HandleModifiedItemClick", function(link)
            local modified = IsModifiedClick("CHATLINK")
            if not ns.IsSecret(modified) and modified and Plain(link) then ns:Fire("EXCHANGE_LINK", link) end
        end)
    end
    Roster()
    if not guild then Changed() end
    if C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster() end
end

function exchange:OnDisable()
    watchScheduled = nil
    requests = nil
    demo = nil
    wipe(exchange.waiting)
    local data = exchange.Data()
    if data and (#data.own[1] + #data.own[2] > 0) and not ns.ChatService.InLockdown() then
        C_ChatInfo.SendAddonMessage(PREFIX, "1D~~", "GUILD")
    end
    guild, members, pending, greeting = nil, nil, nil, nil
    Changed()
end
