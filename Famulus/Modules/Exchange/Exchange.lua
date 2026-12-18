-- One complete snapshot per character. Only the guild channel carries it.
local _, ns = ...
local exchange = ns:NewFeature({
    id = "exchange", category = "exchange", default = true, icon = "chest", preview = "exchange",
    options = {
        { key = "tooltips", type = "toggle", default = true },
        { key = "offersOnly", type = "toggle", default = true, dependsOn = "tooltips" },
        { key = "mail", type = "toggle", default = false, standalone = true, icon = "backpack", preview = "mailAssistant" },
    },
    requires = { "C_ChatInfo.SendAddonMessage", "C_ChatInfo.RegisterAddonMessagePrefix",
        "GetGuildInfo", "GetGuildRosterInfo", "GetNumGuildMembers", "IsInGuild", "UnitName",
        "C_Item.GetItemInfo", "C_Item.GetItemInfoInstant" },
})
local Social, Plain = ns.SocialService, ns.ChatService.IsPlainText
local Sync = ns.RecipeSyncService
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

local Service = ns.ExchangeService
local empty = {}
function exchange.HasPost(post)
    return #post[1] + #post[2] + #(post.recipes or empty) > 0
end

-- An independent snapshot keeps exact posts readable by older clients.
local function Recipes(text)
    if not Plain(text) or #text > 34 then return end
    local field = text:match("^1R~([%d,]*)$")
    if not field then return end
    local skills = {}
    for token in field:gmatch("%d+") do
        local skill = tonumber(token)
        if not Service.Supported(skill) or skill <= (skills[#skills] or 0) then return end
        skills[#skills + 1] = skill
    end
    if table.concat(skills, ",") == field then return skills end
end

local Guild = Social.GuildName

function exchange.Data()
    if guild and guild == Guild() then return ns.character.exchange end
end

function exchange.Members()
    return members
end

-- The window and bag tooltips share the demo. Guild traffic always uses Data().
local demo
function exchange.Demo()
    if not exchange.enabled then return end
    local sample = ns.FellowService.DEMO_EXCHANGE
    demo = { demo = true, own = sample.own, posts = sample.posts, stock = Service.DemoStock() }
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
        person.professions = ns.FellowService.DEMO_EXCHANGE.professions[i]
        person.online = not ns.FellowService.DEMO_EXCHANGE.offline[i]
        people[i] = person
    end
    demo.locale, demo.people = locale, people
    return demo, people
end

-- Combine a burst of greetings or edits into one reply with the latest data.
local function Throttled(text)
    local result = C_ChatInfo.SendAddonMessage(PREFIX, text, "GUILD")
    local codes = Enum and Enum.SendAddonMessageResult
    if ns.IsSecret(result) then return false, false end
    local retry = codes and result ~= nil and (result == codes.AddonMessageThrottle
        or result == codes.ChannelThrottle or result == codes.AddOnMessageLockdown)
    return retry, result == nil or result == true or result == (codes and codes.Success or 0)
end

local sentItems, waitingRoster, replyAfter, replying
-- Send ranks separately so old clients can still decode both existing snapshots.
local rankTicket, lastRanks
local function PublishRanks(force)
    rankTicket = nil
    local data = exchange.Data()
    if not data or not exchange.HasPost(data.own) then
        lastRanks = nil
        return
    end
    local value = Service.PrimarySkills()
    if value == "" and not data.sharedRanks then return end
    if not force and lastRanks == value then return end
    local retry, accepted = ns.ChatService.InLockdown()
    if not retry then retry, accepted = Throttled("1P~" .. value) end
    if accepted then
        lastRanks = value
        data.sharedRanks = true
    elseif retry then
        local ticket = {}
        rankTicket = ticket
        exchange:After(5, function() if rankTicket == ticket then PublishRanks(force) end end)
    end
end

local function Send()
    local data = exchange.Data()
    if not data or (greeting and not next(members)) then
        if data then waitingRoster = true end
        pending, greeting, sentItems, replying = nil, nil, nil, nil
        return
    end
    local retry = ns.ChatService.InLockdown()
    local published = false
    if not retry then
        local own = data.own
        local text = (greeting and "1H~" or "1D~") .. table.concat(own[1], ",") .. "~" .. table.concat(own[2], ",")
        if sentItems == own then published = true
        else retry, published = Throttled(text) end
        if not retry and (data.clearRecipes or (greeting and data.sharedRecipes) or #(own.recipes or empty) > 0) then
            greeting, sentItems = nil, own
            data.sharedRecipes = true
            local accepted
            retry, accepted = Throttled("1R~" .. table.concat(own.recipes or empty, ","))
            published = published or accepted
            data.clearRecipes = not accepted and #(own.recipes or empty) == 0 or nil
            if accepted then Sync.Publish(data, Throttled) end
        end
    end
    if retry then
        local ticket = pending
        exchange:After(5, function() if pending == ticket then Send() end end)
    else
        if published then PublishRanks(true) end
        if replying then replyAfter = GetTime() + 6 end
        pending, greeting, sentItems, replying = nil, nil, nil, nil
    end
end

-- Give late arrivals a trailing reply. Edits bypass a delayed greeting reply.
local function Queue(hello, reply)
    if hello then sentItems = nil end
    greeting = greeting or hello
    if pending and (reply or not replying) then return end
    local delay = 0.5 + math.random()
    if reply and replyAfter then delay = math.max(delay, replyAfter - GetTime()) end
    local ticket = {}
    pending, replying = ticket, reply
    exchange:After(delay, function() if pending == ticket then Send() end end)
end

function exchange.PostChanged(post, original)
    for i = 1, 3 do
        local side = i == 3 and "recipes" or i
        local old, new = original[side] or empty, post[side] or empty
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
    if not demo and #(data.own.recipes or empty) > 0 and #(post.recipes or empty) == 0 then
        data.clearRecipes = true
    end
    data.own = post
    if not demo then
        Sync.Stop()
        replyAfter = nil
        Queue()
    end
    Changed()
    return true, true
end

-- Bag tooltips and the mailbox share one lazy index per roster and post snapshot.
local requests
local TOOLTIP_LIMIT = 3
local function OnlineFirst(a, b)
    if a.online ~= b.online then return a.online end
    return a.name < b.name
end

-- One set of buckets per requester list, shared across all minimum ranks.
-- People arrive online first and in name order, also the tie-break within a rank.
local function Ranked(index, people, skill)
    if people.ranked and people.ranked.version == index.version then return people.ranked end
    local buckets, ordered = {}, { version = index.version }
    for _, member in ipairs(people) do
        local value = index.posts[member].professions or member.professions
        local rank = Service.ProfessionRank(value, skill) or 0
        if not buckets[rank] then
            buckets[rank] = { rank = rank > 0 and rank or nil }
            if rank > 0 then ordered[#ordered + 1] = buckets[rank] end
        end
        local bucket = buckets[rank]
        bucket[#bucket + 1] = member
    end
    table.sort(ordered, function(a, b) return a.rank < b.rank end)
    ordered.unknown = buckets[0]
    people.ranked = ordered
    return ordered
end

local function Index(data)
    -- Sample names follow the selected language. Resolve them only when rebuilding.
    local demoLocale = demo and ns:GetLocaleCode()
    if not requests or requests.source ~= data or requests.demoLocale ~= demoLocale then
        requests = { source = data, demoLocale = demoLocale, posts = {}, version = 0 }
        local roster = members
        if demo then roster = select(2, exchange.View()) end
        local player = not demo and Social.FullName(UnitName("player"))
        local me = player and Social.Key(player)
        for key, post in pairs(data.posts) do
            local member = roster[key]
            if member and key ~= me then
                requests.posts[member] = post
                for i = 1, #post[1] + #(post.recipes or empty) do
                    local item = Service.RequestKey(post, i)
                    if item < 0 then requests.categories = true end
                    local people = requests[item] or {}
                    people[#people + 1] = member
                    requests[item] = people
                end
            end
        end
    end
    return requests
end

local function EachRequest(index, id, visit, onlyBest)
    local people, skill = index[id]
    if index.categories or (people and ns.RecipeService.requiredRanks[id]) then
        local sample = index.source.demo and ns.FellowService.DEMO_STOCK[id]
        if sample then skill = sample.skill else skill = Service.RecipeSkill(id) end
        local group = skill and index[-skill]
        if group and not people then
            people = group
        elseif group and not people.merged then
            local seen = {}
            for _, person in ipairs(people) do seen[person] = true end
            for _, person in ipairs(group) do
                if not seen[person] then people[#people + 1] = person end
            end
            people.merged, people.sorted, people.ranked = true, nil, nil
        end
    end
    if not people then return end
    if not people.sorted then
        table.sort(people, OnlineFirst)
        people.sorted = true
    end
    if onlyBest and not skill then return end
    if not skill then
        for _, member in ipairs(people) do
            if (member.demo or not Social.Ignored(member.name)) and visit(member, id) then return end
        end
        return
    end
    local now = GetServerTime()
    local required = ns.RecipeService.RequiredRank(skill, id)
    if onlyBest and not required then return end
    local chosen, explicit
    -- Knowledge can expire and ignores can change without a new guild snapshot.
    local function Offer(list)
        local rank = list.rank
        for _, member in ipairs(list) do
            local post = index.posts[member]
            local known = Sync.Known(post, skill, id, now)
            if (not known or (not onlyBest and Service.Contains(post[1], id)))
                and (member.demo or not Social.Ignored(member.name)) then
                if known and required then
                    explicit = explicit or {}
                    explicit[#explicit + 1] = { member = member, rank = rank }
                else
                    local best = not chosen and rank and rank >= required
                    if best then chosen = true end
                    if visit(member, id, best, rank, skill) then return true end
                end
            end
        end
    end
    if not required then return Offer(people) end
    local order = Ranked(index, people, skill)
    local first = 1
    while order[first] and order[first].rank < required do first = first + 1 end
    for i = first, #order do if Offer(order[i]) then return end end
    if onlyBest then return end
    if order.unknown and Offer(order.unknown) then return end
    for i = first - 1, 1, -1 do if Offer(order[i]) then return end end
    for _, entry in ipairs(explicit or empty) do
        if visit(entry.member, id, false, entry.rank, skill) then return end
    end
end

function exchange.Recommended(data, id)
    if not ns.RecipeService.requiredRanks[id] then return end
    local winner
    EachRequest(Index(data), id, function(member)
        winner = member
        return true
    end, true)
    return winner
end

-- Build the offer index only for tooltips and only with a saved request.
local function Offers(index, id, exact)
    local data = index.source
    if not exact and #(data.own.recipes or empty) == 0 then return end
    if not index.offers then
        index.offers = {}
        for member, post in pairs(index.posts) do
            for _, item in ipairs(post[2]) do
                local people = index.offers[item] or {}
                people[#people + 1] = member
                index.offers[item] = people
            end
        end
    end
    local people = index.offers[id]
    if not people or (not exact and not Service.Requested(data, id)) then return end
    if not people.sorted then
        table.sort(people, OnlineFirst)
        people.sorted = true
    end
    return people
end

local function AppendExchange(tooltip, data, id)
    local index = Index(data)
    local shown, more, offered = 0, false, false
    local function Add(member, _, best, rank, skill)
        if shown == TOOLTIP_LIMIT then
            more = true
            return true
        end
        if shown == 0 then
            tooltip:AddLine(offered and ns.L.tt_exchange_offered or ns.L.tt_exchange_wanted,
                ns.UI.Color(offered and "accent" or "success"))
        end
        local r, g, b = ns.UI.Color(member.online and "tooltipGuild" or "tooltipOffline")
        local line = (best and ns.UI.RecommendationStar() or ns.UI.exchangeBullet) .. Service.DisplayName(member)
        if rank then line = line .. " · " .. ns.L["ui_exchange_job_" .. skill] .. " " .. rank end
        tooltip:AddLine(line, r, g, b, true)
        shown = shown + 1
    end
    -- Category matches are always recipes. Only exact requests need classification.
    local exact = Service.Contains(data.own[1], id)
    if not exact or not exchange:Get("offersOnly") or Service.IsRecipe(data, id) then
        EachRequest(index, id, Add)
    end
    shown, offered = 0, true
    for _, member in ipairs(Offers(index, id, exact) or empty) do
        if (member.demo or not Social.Ignored(member.name)) and Add(member) then break end
    end
    if more then
        local r, g, b = ns.UI.Color("text")
        tooltip:AddLine(ns.L.tt_exchange_more, r, g, b, true)
    end
end

-- Preview the same lines without requiring an actual copy in the player's bag.
function exchange.DemoItemTooltip(tooltip, id)
    if demo and demo.stock[id] and exchange:Get("tooltips") then
        AppendExchange(tooltip, demo, id)
    end
end

local function BagTooltip(tooltip)
    if tooltip ~= GameTooltip or not exchange:Get("tooltips") or not tooltip.GetProcessingTooltipInfo
        or (tooltip.IsForbidden and tooltip:IsForbidden()) then return end
    local info = tooltip:GetProcessingTooltipInfo()
    if ns.IsSecret(info) or not info or ns.IsSecret(info.append) or info.append
        or ns.IsSecret(info.getterName) or info.getterName ~= "GetBagItem"
        or ns.IsSecret(info.getterArgs) or not info.getterArgs then return end
    -- Let the client unpack SafePack values without assuming a Lua table.
    local args = info.getterArgs
    local bag, slot
    if type(args) == "table" then
        bag, slot = (SafeUnpack or unpack)(args)
    elseif SafeUnpack then
        local ok
        ok, bag, slot = pcall(SafeUnpack, args)
        if not ok then return end
    else
        return
    end
    if not Service.TooltipBag(bag) or ns.IsSecret(slot) or type(slot) ~= "number"
        or slot < 1 or slot % 1 ~= 0 then return end
    local data = demo or exchange.Data()
    if not data or not next(data.posts) then return end
    local id = Service.TradeableBagID(bag, slot)
    if id then AppendExchange(tooltip, data, id) end
end

-- A click can arrive before the queued refresh after a post or roster change.
function exchange.MailRecipient(member, id)
    if not exchange.enabled or not exchange:Get("mail") or demo or ns.demoMode or not member or member.demo then return end
    local data = exchange.Data()
    local key = Social.Key(member.name)
    if not data or not members or members[key] ~= member or not data.posts[key] or Social.Ignored(member.name) then return end
    local found
    EachRequest(Index(data), id, function(person)
        if person == member then found = person.recipient return true end
    end)
    return found
end

function exchange.MailRows()
    local data = demo or exchange.Data()
    if not data or not next(data.posts) or (ns.demoMode and not demo) then return end
    local stock, sources = Service.MailStock(data.demo)
    local groups, byMember, items = {}, {}, {}
    local function Add(member, id, best)
        if not items[id] then
            if not data.demo and Service.AccountRestricted(id) then return true end
            local item = Service.Resolve(id)
            item.count, item.source = stock[id], sources[id]
            items[id] = item
        end
        local group = byMember[member]
        if not group then
            group = { member = member, online = member.online, name = member.name }
            byMember[member], groups[#groups + 1] = group, group
        end
        if best then
            items[id].recommended = member
            group.recommended = true
        end
        group[#group + 1] = items[id]
    end
    if not next(stock) then return end
    local index = Index(data)
    for id in pairs(stock) do EachRequest(index, id, Add) end
    if #groups == 0 then return end
    table.sort(groups, function(a, b)
        if a.recommended ~= b.recommended then return a.recommended end
        return OnlineFirst(a, b)
    end)
    local rows = { recipients = {} }
    for _, group in ipairs(groups) do
        table.sort(group, function(a, b)
            local left, right = a.recommended == group.member, b.recommended == group.member
            if left ~= right then return left end
            return Service.ByName(a, b)
        end)
        rows[#rows + 1] = group.member
        for _, item in ipairs(group) do
            rows[#rows + 1] = item
            rows.recipients[#rows] = group.member
        end
    end
    return rows, data.demo
end

local function Roster()
    requests = nil
    local name = Guild()
    local joined = guild ~= name
    if joined then
        rankTicket, lastRanks = nil, nil
        Sync.Stop()
        pending, greeting, sentItems, replying, replyAfter = nil, nil, nil, nil, nil
        waitingRoster = name ~= nil
    end
    local previous, changed = members, joined
    guild, members = name, {}
    if name then
        local data = ns.character.exchange
        if not data or data.guild ~= name then
            data = { guild = name, own = { {}, {} }, posts = {} }
            ns.character.exchange = data
        end
        data.recipeHistory = data.recipeHistory or {}
        Social.EachGuildMember(function(full, online, mobile, _, class)
            if full then
                local key, plain = Social.Key(full), Social.Plain(full)
                local old = not joined and previous and previous[key]
                local available = online and not mobile
                if old and old.recipient == full and old.class == class and old.online == available then
                    members[key] = old
                else
                    members[key] = { name = plain, recipient = full, class = class, online = available }
                end
            end
        end, joined)
        if next(members) then
            if next(data.recipeHistory) then Sync.Prune(data.recipeHistory, members) end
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
        if waitingRoster and next(members) then
            waitingRoster = nil
            Queue(true)
        end
    end
    if changed then Changed() end
end

function exchange:CHAT_MSG_ADDON(_, prefix, text, channel, sender)
    if not Plain(prefix) or prefix ~= PREFIX or not Plain(channel) or channel ~= "GUILD" or not Plain(sender) then return end
    local data = exchange.Data()
    local me = Social.FullName(UnitName("player"))
    local key = Social.Key(sender)
    if not data or not me or key == Social.Key(me) or Social.Ignored(sender) then return end
    if next(members) and not members[key] then return end
    if not Plain(text) then return end
    if text:sub(1, 3) == "1P~" then
        local post = data.posts[key]
        if not members[key] or not post or #text > 18 then return end
        local value = text:sub(4)
        if post.professions == value then return end
        if value == "" then value = nil
        elseif not Service.ProfessionText(value) then return end
        if post.professions ~= value then
            post.professions = value
            if not demo then
                if requests then requests.version = requests.version + 1 end
                ns:Fire("EXCHANGE_CHANGED", "ranks")
            end
        end
        return
    end
    if text:sub(1, 3) == "1K~" then
        if members[key] then
            local _, changed = Sync.Receive(data.posts[key], text, data.recipeHistory, key)
            if changed and not demo then Changed() end
        end
        return
    end
    local post, hello = exchange.Decode(text)
    if hello and members[key] and exchange.HasPost(data.own) then Queue(false, true) end
    local old = data.posts[key]
    if post then
        post.recipes = old and old.recipes
    else
        local skills = Recipes(text)
        if not skills then return end
        post = { old and old[1] or {}, old and old[2] or {}, recipes = skills }
    end
    if not exchange.HasPost(post) then post = nil end
    if old and post and not exchange.PostChanged(post, old) then return end
    if post or data.posts[key] then
        if post and old then post.professions = old.professions end
        Sync.Retire(data, key, old, post)
        data.posts[key] = post
        requests = nil
        Changed()
    end
end

-- A lookup and an explicit request can finish through different events.
-- Keep the request marked until a subsequent read actually resolves it.
local function ItemLoaded(_, event, id, success)
    if ns.IsSecret(id) or ns.IsSecret(success) then return end
    ns.ItemSearchService.Loaded(id, success)
    local resolved = success and Service.RecipeLoaded(id)
    local request = exchange.waiting[id]
    if request and request[event] ~= success then
        request[event] = success
        -- A late event triggers another read. Only resolved data clears a timeout.
        request.failed = request.expired or not success
        Changed()
    elseif resolved then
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

local function InventoryChanged()
    Service.InventoryChanged()
    Changed()
end

local refreshingRecipes
local function SpellChanged(_, event, spell)
    if event == "NEW_RECIPE_LEARNED" then Sync.Learned(spell) else Sync.Dirty() end
    if refreshingRecipes then return end
    local data = demo or exchange.Data()
    if not data or #(data.own.recipes or empty) == 0 then return end
    refreshingRecipes = true
    exchange:After(0.3, function()
        refreshingRecipes = nil
        ns:Fire("EXCHANGE_CHANGED", "view")
    end)
end

local function WatchItems(self)
    self:RegisterEvent("ITEM_DATA_LOAD_RESULT", ItemLoaded)
    self:RegisterEvent("GET_ITEM_INFO_RECEIVED", ItemLoaded)
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType
        and Enum.TooltipDataType.Item and C_Container and C_Container.GetContainerItemInfo then
        self:Once("bagTooltip", function()
            TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, self:Guard(BagTooltip))
        end)
    end
end

exchange.OnDemoEnable = WatchItems

function exchange:OnDemoDisable()
    ns.ItemSearchService.Stop(true)
    watchScheduled = nil
    wipe(exchange.waiting)
end

function exchange:OnEnable()
    self:Once("prefix", function() C_ChatInfo.RegisterAddonMessagePrefix(PREFIX) end)
    self:RegisterEvent("CHAT_MSG_ADDON")
    self:RegisterEvent("GUILD_ROSTER_UPDATE", Roster)
    self:RegisterEvent("PLAYER_GUILD_UPDATE", function(_, _, unit)
        if Social.PlayerGuildUpdate(unit) then Roster() end
    end)
    self:RegisterEvent("SKILL_LINES_CHANGED", function()
        Sync.SkillsChanged()
        local data = exchange.Data()
        if not rankTicket and data and exchange.HasPost(data.own) then
            local ticket = {}
            rankTicket = ticket
            self:After(5, function() if rankTicket == ticket then PublishRanks(false) end end)
        end
        ns:Fire("EXCHANGE_CHANGED", "view")
    end)
    self:RegisterEvent("SPELLS_CHANGED", SpellChanged)
    if C_EventUtils and C_EventUtils.IsEventValid and C_EventUtils.IsEventValid("NEW_RECIPE_LEARNED") then
        self:RegisterEvent("NEW_RECIPE_LEARNED", SpellChanged)
    end
    self:RegisterEvent("CURSOR_CHANGED", function() ns:Fire("EXCHANGE_CURSOR") end)
    WatchItems(self)
    if C_Item.GetItemCount then
        self:RegisterEvent("BAG_UPDATE_DELAYED", InventoryChanged)
        self:RegisterEvent("BANKFRAME_OPENED", function()
            Service.InventoryChanged()
            Service.InventoryIDs()
            Changed()
        end)
        self:RegisterEvent("PLAYERBANKSLOTS_CHANGED", InventoryChanged)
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

function exchange:OnDisable(restarting)
    rankTicket, lastRanks = nil, nil
    ns.ItemSearchService.Stop(true)
    Sync.Stop()
    Service.InventoryChanged(true)
    refreshingRecipes = nil
    watchScheduled = nil
    requests = nil
    demo = nil
    wipe(exchange.waiting)
    local data = exchange.Data()
    if not restarting and data and (exchange.HasPost(data.own) or data.clearRecipes) and not ns.ChatService.InLockdown() then
        C_ChatInfo.SendAddonMessage(PREFIX, "1D~~", "GUILD")
        if data.clearRecipes or #(data.own.recipes or empty) > 0 then
            C_ChatInfo.SendAddonMessage(PREFIX, "1R~", "GUILD")
        end
    end
    waitingRoster, replying, replyAfter = nil, nil, nil
    guild, members, pending, greeting, sentItems = nil, nil, nil, nil, nil
    Changed()
end
