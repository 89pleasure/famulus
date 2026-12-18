-- Resolve item names locally and group filtered matches by guildmate.
local _, ns = ...
local Service = {}
ns.ExchangeService = Service

function Service.PrimarySkills(professions)
    local skills = {}
    for _, job in ipairs(professions or ns.ProfessionService.List()) do
        if Service.primary[job.skill] and job.rank > 0 and job.rank <= 999 then
            skills[#skills + 1] = job.skill .. ":" .. job.rank
            if #skills == 2 then break end
        end
    end
    table.sort(skills)
    return table.concat(skills, ",")
end

-- Accept a canonical pair or two ordered pairs. Empty snapshots clear the line.
local function ReadProfessions(value, skill)
    if type(value) ~= "string" or value == "" or #value > 15 then return end
    local result, previous = nil, 0
    for part in (value .. ","):gmatch("(.-),") do
        local id, rank = part:match("^(%d%d%d):([1-9]%d?%d?)$")
        id = tonumber(id)
        if not Service.primary[id] or id <= previous then return end
        previous = id
        if not skill then
            local label = ns.L["ui_exchange_job_" .. id] .. " " .. rank
            result = result and result .. " · " .. label or label
        elseif id == skill then
            result = tonumber(rank)
        end
    end
    return result
end

function Service.ProfessionText(value)
    return ReadProfessions(value)
end

function Service.ProfessionRank(value, skill)
    if Service.primary[skill] then return ReadProfessions(value, skill) end
end

function Service.DisplayName(member, formattedName)
    local name = formattedName or member.name
    local alias = not member.demo and ns.AliasService.Get(member.name)
    return alias and (name .. " (" .. alias .. ")") or name
end

function Service.ItemID(text)
    if not ns.ChatService.IsPlainText(text) then return end
    local id = tonumber(text:match("|Hitem:(%d+)") or text:match("^%s*(%d+)%s*$"))
    if id and id > 0 and id <= 2147483647 then
        local found = C_Item.GetItemInfoInstant(id)
        if not ns.IsSecret(found) and found == id then return id end
    elseif not id then
        local found = C_Item.GetItemInfoInstant(text)
        if not ns.IsSecret(found) and type(found) == "number" then
            local name = C_Item.GetItemInfo(found)
            if ns.ChatService.IsPlainText(name) and ns.Lower(name) == ns.Lower(text) then return found end
        end
    end
end

function Service.Contains(list, id)
    for i, value in ipairs(list) do
        if id == value then return i end
    end
end

function Service.Supported(skill)
    for _, value in pairs(Service.recipeSkills) do
        if value == skill then return true end
    end
    return false
end

function Service.AvailableRecipes(own, professions)
    local result = {}
    for _, profession in ipairs(professions) do
        local skill = profession.skill
        if profession.rank > 0 and Service.Supported(skill) and not Service.Contains(result, skill)
            and not (own.recipes and Service.Contains(own.recipes, skill)) then
            result[#result + 1] = skill
        end
    end
    table.sort(result)
    return result
end

-- Negative keys exist only in the view and its lookups, never in item API calls or posts.
function Service.RecipeItem(skill)
    local name = ns.L["ui_exchange_recipe_" .. skill]
    return { id = -skill, skill = skill, name = name, sort = ns.Lower(name),
        icon = "Interface\\Icons\\INV_Scroll_03" }
end

local classified, unresolved = {}, {}
function Service.RecipeLoaded(id)
    if unresolved[id] then
        unresolved[id] = nil
        Service.InventoryChanged()
        return true
    end
end
-- Cache true for recipes outside the supported professions, false for other items.
local function Classify(id)
    if classified[id] == nil then
        local found, _, _, _, _, class, sub = C_Item.GetItemInfoInstant(id)
        if ns.IsSecret(found) or ns.IsSecret(class) or ns.IsSecret(sub)
            or found ~= id or type(class) ~= "number" or type(sub) ~= "number" then
            unresolved[id] = true
            return
        end
        unresolved[id] = nil
        classified[id] = class == 9 and (Service.recipeSkills[sub] or true) or false
    end
    return classified[id]
end

function Service.RecipeSkill(id)
    local skill = Classify(id)
    if type(skill) == "number" then return skill end
end

function Service.IsRecipe(data, id)
    local sample = data.demo and ns.FellowService.DEMO_STOCK[id]
    if sample then return sample.skill ~= nil end
    return ns.RecipeService.requiredRanks[id] ~= nil or not not Classify(id)
end

function Service.Suggestions(own, professions)
    professions = professions or ns.ProfessionService.List()
    local result, seen = {}, {}
    local available = Service.AvailableRecipes(own, professions)
    for _, profession in ipairs(professions) do
        local skill, ids = profession.skill, {}
        local bands = Service.materials[skill]
        if Service.Contains(available, skill) then ids[1] = -skill end
        if bands then
            for i = #bands, 1, -1 do
                local row = bands[i]
                if profession.rank >= row[1] then
                    for j = 2, #row do
                        local id = row[j]
                        if not Service.Contains(own[1], id) and not Service.Contains(own[2], id) then
                            ids[#ids + 1] = id
                        end
                    end
                    break
                end
            end
        end
        if #ids > 0 and not seen[skill] then
            result[#result + 1] = { profession = profession, ids = ids }
            seen[skill] = true
        end
    end
    return result
end

function Service.ByName(a, b)
    return a.sort < b.sort or (a.sort == b.sort and a.id < b.id)
end

-- A cached item can appear on both sides. Only use the matching direction.
local function WantedFirst(a, b)
    local left = a.recommendedRecipes and 0 or a.offeredByMe and 1 or a.stock and 2 or 3
    local right = b.recommendedRecipes and 0 or b.offeredByMe and 1 or b.stock and 2 or 3
    if left ~= right then return left < right end
    return Service.ByName(a, b)
end

local function OfferedFirst(a, b)
    if a.requestedByMe ~= b.requestedByMe then return a.requestedByMe end
    return Service.ByName(a, b)
end

local function ValidIcon(icon)
    return not ns.IsSecret(icon) and type(icon) == "number" and icon > 0 and icon ~= 134400
end

function Service.Resolve(id)
    local name, _, quality, _, _, _, _, _, _, icon = C_Item.GetItemInfo(id)
    if not ns.ChatService.IsPlainText(name) and C_Item.GetItemNameByID then
        name = C_Item.GetItemNameByID(id)
    end
    if not ValidIcon(icon) then
        icon = select(5, C_Item.GetItemInfoInstant(id))
        if not ValidIcon(icon) and C_Item.GetItemIconByID then icon = C_Item.GetItemIconByID(id) end
    end
    local missing = not ns.ChatService.IsPlainText(name)
    local pending = missing or not ValidIcon(icon)
    local waiting = ns.features.exchange.waiting
    if not pending then
        waiting[id] = nil
    elseif not waiting[id] then
        waiting[id] = {}
        if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
    end
    local failed = waiting[id] and waiting[id].failed
    if missing then name = ns.L.ui_exchange_failed end
    return { id = id, name = name, missingName = missing, pending = pending, failed = failed, sort = ns.Lower(name),
        quality = not ns.IsSecret(quality) and quality or nil,
        icon = ValidIcon(icon) and icon or nil }
end

-- Counts belong to the current character only. Never copy them into a post.
local boundBags, boundBank = {}, {}
local function ItemCounts(id)
    if not C_Item.GetItemCount then return end
    local total = C_Item.GetItemCount(id, true, false, true, false)
    if ns.IsSecret(total) or type(total) ~= "number" or total <= 0 then return end
    local carried = C_Item.GetItemCount(id)
    if ns.IsSecret(carried) or type(carried) ~= "number" or carried < 0 or carried > total then return end
    if Service.AccountRestricted(id) then return end
    if C_Container and C_Container.GetContainerItemInfo then Service.InventoryIDs() end
    local bank = math.max(0, total - carried - (boundBank[id] or 0))
    carried = math.max(0, carried - (boundBags[id] or 0))
    if carried + bank > 0 then return { total = carried + bank, bags = carried, bank = bank } end
end

-- The badge is reused across renders, but only until the first relevant
-- record expires. Recheck on access without scheduling any idle work.
local expiry
local Sync = ns.RecipeSyncService
local function Record(post, skill, now)
    local record = Sync.Record(post, skill, now)
    if record then
        local deadline = math.ceil(record.revision / 1000) + 86400
        if not expiry or deadline < expiry then expiry = deadline end
    end
    return record
end

-- Discover IDs on demand. Retain observed IDs and invalidate totals on inventory changes.
local observed, totals, scanned = {}, nil, false
function Service.InventoryChanged(reset)
    totals, scanned = nil, false
    wipe(boundBags)
    if reset then
        wipe(boundBank)
        observed, classified, unresolved, expiry = {}, {}, {}, nil
    end
end

function Service.LastBag()
    local index = Enum and Enum.BagIndex
    return NUM_TOTAL_EQUIPPED_BAG_SLOTS or (index and index.ReagentBag) or 5
end

-- Forever uses GetBagItem for both carried items and individual bank tabs.
-- Negative bag buttons and account bank tabs are outside this allowlist.
function Service.TooltipBag(bag)
    if ns.IsSecret(bag) or type(bag) ~= "number" or bag < 0 or bag % 1 ~= 0 then return false end
    local index = Enum and Enum.BagIndex
    if index and index.AccountBankTab_1 and bag >= index.AccountBankTab_1 then return false end
    if bag <= Service.LastBag() then return true end
    return index and index.CharacterBankTab_1 and index.CharacterBankTab_9
        and bag >= index.CharacterBankTab_1 and bag <= index.CharacterBankTab_9
end

-- Binding belongs to a particular copy, even when two slots share an item ID.
local function SlotID(info)
    if ns.IsSecret(info) or not info or ns.IsSecret(info.itemID) then return end
    if type(info.itemID) == "number" and info.itemID > 0 then return info.itemID end
end

local function Unbound(info)
    return not ns.IsSecret(info.isBound) and info.isBound == false
end

local function Available(info)
    return SlotID(info) and Unbound(info) and not ns.IsSecret(info.isLocked) and info.isLocked == false
        and not ns.IsSecret(info.stackCount) and type(info.stackCount) == "number" and info.stackCount > 0
end

-- Check item-wide restrictions only once per matching ID, regardless of stack count.
function Service.AccountRestricted(id)
    if C_Item.IsItemBindToAccount then
        local bound = C_Item.IsItemBindToAccount(id)
        if ns.IsSecret(bound) or bound ~= false then return true end
    end
    if C_Item.IsItemBindToAccountUntilEquip then
        local bound = C_Item.IsItemBindToAccountUntilEquip(id)
        if ns.IsSecret(bound) or bound ~= false then return true end
    end
    return false
end

function Service.TradeableBagID(bag, slot)
    local info = C_Container.GetContainerItemInfo(bag, slot)
    local id = SlotID(info)
    if id and Unbound(info) and not Service.AccountRestricted(id) then return id end
end

-- Mail shows the current carried quantity, never remembered bank stock.
function Service.MailStock(sample)
    local stock, sources = {}, {}
    if sample then
        for id, counts in pairs(ns.FellowService.DEMO_STOCK) do
            if id > 0 and counts.bags > 0 then stock[id] = counts.bags end
        end
    elseif not ns.demoMode and C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemInfo then
        for bag = 0, Service.LastBag() do
            local slots = C_Container.GetContainerNumSlots(bag)
            if not ns.IsSecret(slots) and type(slots) == "number" then
                for slot = 1, slots do
                    local info = C_Container.GetContainerItemInfo(bag, slot)
                    if Available(info) then
                        if not sources[info.itemID] then
                            sources[info.itemID] = { bag = bag, slot = slot, count = info.stackCount }
                        end
                        stock[info.itemID] = (stock[info.itemID] or 0) + info.stackCount
                    end
                end
            end
        end
    end
    return stock, sources
end

-- Never substitute another stack for the one described by the hover hint.
function Service.MailStackCurrent(item)
    local source = item.source
    if not source or not C_Container or not C_Container.GetContainerItemInfo then return false end
    local info = C_Container.GetContainerItemInfo(source.bag, source.slot)
    return Available(info) and info.itemID == item.id and info.stackCount == source.count
        and not Service.AccountRestricted(item.id)
end

local function Scan(bag, bound)
    local slots = C_Container.GetContainerNumSlots(bag)
    if ns.IsSecret(slots) or type(slots) ~= "number" then return end
    for slot = 1, slots do
        local info, id
        if C_Container.GetContainerItemInfo then
            info = C_Container.GetContainerItemInfo(bag, slot)
            id = SlotID(info)
            if id and not Unbound(info) then
                local n = info.stackCount
                if ns.IsSecret(n) or type(n) ~= "number" or n <= 0 then n = math.huge end
                bound[id] = (bound[id] or 0) + n
            end
        else
            id = C_Container.GetContainerItemID(bag, slot)
        end
        if not ns.IsSecret(id) and type(id) == "number" and id > 0 then
            observed[id] = true
        end
    end
    return slots > 0
end

function Service.InventoryIDs()
    if ns.demoMode then return ns.FellowService.DEMO_STOCK end
    if not scanned and C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemID then
        scanned = true
        local index = Enum and Enum.BagIndex
        for bag = 0, Service.LastBag() do Scan(bag, boundBags) end
        if index and index.CharacterBankTab_1 and index.CharacterBankTab_9 then
            local current, accessible = {}, false
            for bag = index.CharacterBankTab_1, index.CharacterBankTab_9 do
                if Scan(bag, current) then accessible = true end
            end
            if accessible then boundBank = current end
        end
    end
    return observed
end

local function AddRecipe(groups, skill, id, stock)
    local sum = groups[skill] or { bags = 0, bank = 0, total = 0, items = {} }
    sum.items[id] = stock
    sum.bags, sum.bank = sum.bags + stock.bags, sum.bank + stock.bank
    sum.total = sum.total + stock.total
    groups[skill] = sum
end

-- Build once per demo session without reading or invalidating live inventory.
function Service.DemoStock()
    local stock = {}
    for id, item in pairs(ns.FellowService.DEMO_STOCK) do
        stock[id] = item
        if item.skill then AddRecipe(stock, -item.skill, id, item) end
    end
    return stock
end

local function RecipeCounts(skill, record)
    if not totals then
        totals = {}
        for id in pairs(Service.InventoryIDs()) do
            local profession = Service.RecipeSkill(id)
            local stock = profession and ItemCounts(id)
            if stock then AddRecipe(totals, profession, id, stock) end
        end
    end
    local total = totals[skill]
    if not total or not record then return total end
    -- A new mask replaces its record. Old entries disappear with the old
    -- record, and inventory changes discard the whole per-skill cache.
    total.filtered = total.filtered or setmetatable({}, { __mode = "k" })
    if total.filtered[record] ~= nil then return total.filtered[record] or nil end
    local bags, bank = total.bags, total.bank
    for id, stock in pairs(total.items) do
        if Sync.Contains(record, skill, id) then
            bags, bank = bags - stock.bags, bank - stock.bank
        end
    end
    local result = bags + bank > 0 and { bags = bags, bank = bank, total = bags + bank, items = total.items }
    total.filtered[record] = result
    return result or nil
end

-- A specific pattern can also be included in a profession request. Prefer a
-- visible row, then the explicit request. Only inspect the few IDs on this card.
function Service.HiddenStock(list, limit)
    local summary = { bags = 0, bank = 0, total = 0 }
    for i = limit + 1, #list do
        local item = list[i]
        local stock = item.stock
        if stock then
            local bags, bank = stock.bags, stock.bank
            for j, other in ipairs(list) do
                local category, exact
                if item.skill and not other.skill then category, exact = item, other
                elseif not item.skill and other.skill and j <= limit then category, exact = other, item end
                local contents = category and category.stock and category.stock.items
                local overlap = contents and contents[exact.id]
                if overlap and not Sync.Contains(category.record, category.skill, exact.id) then
                    bags, bank = bags - overlap.bags, bank - overlap.bank
                end
            end
            if bags + bank > 0 then
                summary.bags, summary.bank = summary.bags + bags, summary.bank + bank
                summary.total = summary.total + bags + bank
                summary[#summary + 1] = { name = item.name, count = bags + bank }
            end
        end
    end
    if summary.total > 0 then return summary end
end

local function StockLookup(data)
    if data.demo or ns.demoMode then
        local stock = data.demo and data.stock or ns.FellowService.DEMO_STOCK
        return function(id) return stock[id] end
    end
    local counts = {}
    return function(id, record)
        if id < 0 then return RecipeCounts(-id, record) end
        if counts[id] == nil then counts[id] = ItemCounts(id) or false end
        return counts[id] or nil
    end
end

-- Exact offers are shared. A category match depends on the individual requester.
local function HelpLookup(data, stock, countOnly, now)
    local offers = {}
    return function(id, post)
        local offered, record
        if id < 0 then
            if post.knowledge then
                now = now or GetServerTime()
                record = Record(post, -id, now)
            end
            if not offers[id] then
                local list = {}
                for _, item in ipairs(data.own[2]) do
                    if Service.RecipeSkill(item) == -id then list[#list + 1] = item end
                end
                offers[id] = list
            end
            offered = false
            for _, item in ipairs(offers[id]) do
                if not Sync.Contains(record, -id, item) then
                    offered = true
                    break
                end
            end
        else
            if offers[id] == nil then offers[id] = Service.Contains(data.own[2], id) ~= nil end
            offered = offers[id]
        end
        if countOnly and offered then return true end
        local owned = stock(id, record)
        return offered or owned, offered, owned, record
    end
end

function Service.RequestKey(post, i)
    return post[1][i] or -post.recipes[i - #post[1]]
end

-- Count each person once, without resolving item names or requesting icons.
local helpCount
ns:On("EXCHANGE_CHANGED", function(change)
    if change ~= "view" and change ~= "ranks" then helpCount = nil end
end)
function Service.HelpCount()
    local exchange = ns.features.exchange
    if not exchange.enabled then return 0 end
    local now = expiry and GetServerTime()
    if expiry and now >= expiry then helpCount, expiry = nil, nil end
    if helpCount then return helpCount end
    local data, members = exchange.View()
    if not data then return 0 end
    local CanHelp, count = HelpLookup(data, StockLookup(data), true, now), 0
    for key, post in pairs(data.posts) do
        if members[key] then
            local ids = post[1]
            for i = 1, #ids + (post.recipes and #post.recipes or 0) do
                if CanHelp(Service.RequestKey(post, i), post) then
                    count = count + 1
                    break
                end
            end
        end
    end
    helpCount = count
    return count
end

-- The editor only needs the item cache, without guild cards or stock checks.
function Service.ItemResolver()
    local items = {}
    return function(id)
        if not items[id] then items[id] = id < 0 and Service.RecipeItem(-id) or Service.Resolve(id) end
        return items[id]
    end
end

-- Rank each owned plan once per board refresh, against the entire guild even
-- when a search hides some cards. A category's stock.items includes known
-- recipes too. The shared recipient lookup applies knowledge and ignore rules.
local function Recommend(card, Winner, categories)
    local exact
    for i, item in ipairs(card[1]) do
        if item.stock and not item.skill and ns.RecipeService.requiredRanks[item.id] and Winner(item.id) == card.member then
            -- The resolver shares the original item across members and offers.
            local copy = {}
            for key, value in pairs(item) do copy[key] = value end
            copy.recommendedRecipes = { item.id }
            card[1][i] = copy
            exact = exact or {}
            exact[item.id] = true
        end
    end
    for _, item in ipairs(card[1]) do
        local contents = item.skill and item.stock and item.stock.items
        if contents then
            local byMember = categories[item.skill]
            if not byMember then
                byMember = {}
                categories[item.skill] = byMember
                for id in pairs(contents) do
                    local member = Winner(id)
                    if member then
                        local ids = byMember[member] or {}
                        ids[#ids + 1] = id
                        byMember[member] = ids
                    end
                end
            end
            local ids = byMember[card.member]
            if ids and exact then
                -- Each member has at most one category row per profession.
                for i = #ids, 1, -1 do
                    if exact[ids[i]] then table.remove(ids, i) end
                end
            end
            if ids and #ids > 0 then
                table.sort(ids)
                item.recommendedRecipes = ids
            end
        end
    end
end

-- Explicit requests also cover a second copy of a known recipe. The board
-- reuses the profession list within one render. A tooltip checks one item.
function Service.Requested(data, id, professions)
    local own = data.own
    if Service.Contains(own[1], id) then return true, professions end
    if own.recipes and #own.recipes > 0 then
        local sample = data.demo and ns.FellowService.DEMO_STOCK[id]
        local skill = sample and sample.skill or Service.RecipeSkill(id)
        if skill and Service.Contains(own.recipes, skill) then
            if data.demo then return true, professions end
            professions = professions or ns.ProfessionService.List()
            return not ns.RecipeService.Known(skill, id, professions), professions
        end
    end
    return false, professions
end

function Service.Model(data, members, filter, search, updateBadge)
    local cards, Item = {}, Service.ItemResolver()
    local winners, categories = {}, {}
    local function Winner(id)
        if winners[id] == nil then winners[id] = ns.features.exchange.Recommended(data, id) or false end
        return winners[id]
    end
    local loading, failed = false, false
    local Stock = StockLookup(data)
    local CanHelp = HelpLookup(data, Stock)
    local wanted, professions = {}, nil
    local function Requested(id)
        if wanted[id] == nil then
            wanted[id], professions = Service.Requested(data, id, professions)
        end
        return wanted[id]
    end
    local query = ns.Lower(search or "")
    -- Count members once per filter, including when several items match.
    -- Resolve names on demand and share the inventory cache with the badges.
    local counts, lastMember = { 0, 0, 0, 0, 0 }, {}
    local function Count(index, key)
        if lastMember[index] ~= key then
            lastMember[index] = key
            counts[index] = counts[index] + 1
        end
    end
    local function Match(id)
        if query == "" then return true end
        local item = Item(id)
        if item.matches ~= nil then return item.matches end
        item.matches = not item.missingName and item.sort:find(query, 1, true) ~= nil
        if not item.missingName then return item.matches end
        if item.failed then
            failed = true
        else
            loading = true
            ns.features.exchange.WatchItem(id)
        end
    end
    for key, post in pairs(data.posts) do
        local member = members[key]
        if member then
            local card, hasPlans
            for side, ids in ipairs(post) do
                local special = side == 1 and 5 or 4
                local extra = side == 1 and post.recipes and #post.recipes or 0
                for i = 1, #ids + extra do
                    local id = ids[i] or Service.RequestKey(post, i)
                    if Match(id) then
                        Count(1, key)
                        Count(side + 1, key)
                        local relevant, offered, owned, record
                        if side == 1 then
                            relevant, offered, owned, record = CanHelp(id, post)
                        else
                            relevant = Requested(id)
                        end
                        if relevant then Count(special, key) end
                        if filter == 1 or filter == side + 1 or (filter == special and relevant) then
                            card = card or { member = member, id = key, professions = post.professions or member.professions, {}, {} }
                            -- Never share mutable category badges between different members.
                            local item = id < 0 and Service.RecipeItem(-id) or Item(id)
                            card[side][#card[side] + 1] = item
                            if side == 1 then
                                item.stock, item.offeredByMe, item.record = owned, offered, record
                                if owned and (owned.items or ns.RecipeService.requiredRanks[id]) then hasPlans = true end
                            else
                                item.requestedByMe = relevant
                            end
                        end
                    end
                end
            end
            if card then
                card.sort = ns.Lower(member.name)
                if hasPlans then Recommend(card, Winner, categories) end
                table.sort(card[1], WantedFirst)
                table.sort(card[2], OfferedFirst)
                cards[#cards + 1] = card
            end
        end
    end
    table.sort(cards, Service.ByName)
    -- Filter counts cover every member unless a search narrows the source.
    -- Only the live board may populate the sidebar cache.
    if updateBadge and query == "" then helpCount = counts[5] end
    return cards, Item, loading, failed, counts
end
