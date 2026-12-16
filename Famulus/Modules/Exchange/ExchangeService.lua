-- Resolve item names locally and group filtered matches by guildmate.
local _, ns = ...
local Service = {}
ns.ExchangeService = Service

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

function Service.Suggestions(own)
    local result = {}
    for _, profession in ipairs(ns.ProfessionService.List()) do
        local bands = Service.materials[profession.skill]
        if bands then
            for i = #bands, 1, -1 do
                local row = bands[i]
                if profession.rank >= row[1] then
                    local ids = {}
                    for j = 2, #row do
                        local id = row[j]
                        if not Service.Contains(own[1], id) and not Service.Contains(own[2], id) then
                            ids[#ids + 1] = id
                        end
                    end
                    if #ids > 0 then
                        result[#result + 1] = { profession = profession, ids = ids }
                    end
                    break
                end
            end
        end
    end
    return result
end

local function ByName(a, b)
    return a.sort < b.sort or (a.sort == b.sort and a.id < b.id)
end

-- Only search local IDs while the player is typing. Do not enumerate the game catalog.
function Service.Find(data, text, resolve)
    local query, seen, matches = ns.Lower(text), {}, {}
    if query == "" then return matches end
    local function Include(id)
        if seen[id] then return end
        seen[id] = true
        local item = resolve(id)
        if not item.pending and item.sort:find(query, 1, true) then matches[#matches + 1] = item end
    end
    for _, bands in pairs(Service.materials) do
        for _, row in ipairs(bands) do
            for i = 2, #row do Include(row[i]) end
        end
    end
    for _, post in pairs(data.posts) do
        for _, side in ipairs(post) do
            for _, id in ipairs(side) do Include(id) end
        end
    end
    table.sort(matches, ByName)
    return matches
end

local function ValidIcon(icon)
    return not ns.IsSecret(icon) and type(icon) == "number" and icon > 0 and icon ~= 134400
end

local function Resolve(id)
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
local function ItemCounts(id)
    if not C_Item.GetItemCount then return end
    local total = C_Item.GetItemCount(id, true, false, true, false)
    if ns.IsSecret(total) or type(total) ~= "number" or total <= 0 then return end
    local carried = C_Item.GetItemCount(id)
    if ns.IsSecret(carried) or type(carried) ~= "number" or carried < 0 or carried > total then return end
    return { total = total, bags = carried, bank = total - carried }
end

local function StockLookup()
    local counts = {}
    return function(id)
        if counts[id] == nil then counts[id] = ItemCounts(id) or false end
        return counts[id] or nil
    end
end

local function CanHelp(data, id, stock)
    return Service.Contains(data.own[2], id) or stock(id)
end

-- Count each person once, without resolving item names or requesting icons.
local helpCount
ns:On("EXCHANGE_CHANGED", function(change)
    if change ~= "view" then helpCount = nil end
end)
function Service.HelpCount()
    local exchange = ns.features.exchange
    if not exchange.enabled then return 0 end
    if helpCount then return helpCount end
    local data, members = exchange.View()
    if not data then return 0 end
    local stock, count = StockLookup(), 0
    for key, post in pairs(data.posts) do
        if members[key] then
            for _, id in ipairs(post[1]) do
                if CanHelp(data, id, stock) then
                    count = count + 1
                    break
                end
            end
        end
    end
    helpCount = count
    return count
end

function Service.Model(data, members, filter, search, updateBadge)
    local cards, items = {}, {}
    local loading, failed = false, false
    local Stock = StockLookup()
    local function Item(id)
        if not items[id] then items[id] = Resolve(id) end
        return items[id]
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
            local card
            for side, ids in ipairs(post) do
                local special = side == 1 and 5 or 4
                for _, id in ipairs(ids) do
                    if Match(id) then
                        Count(1, key)
                        Count(side + 1, key)
                        local relevant
                        if side == 1 then
                            relevant = CanHelp(data, id, Stock)
                        else
                            relevant = Service.Contains(data.own[1], id)
                        end
                        if relevant then Count(special, key) end
                        if filter == 1 or filter == side + 1 or (filter == special and relevant) then
                            card = card or { member = member, id = key, {}, {} }
                            local item = Item(id)
                            card[side][#card[side] + 1] = item
                            if side == 1 then item.stock = Stock(id) end
                        end
                    end
                end
            end
            if card then
                card.sort = ns.Lower(member.name)
                table.sort(card[1], ByName)
                table.sort(card[2], ByName)
                cards[#cards + 1] = card
            end
        end
    end
    table.sort(cards, ByName)
    -- Filter counts cover every member unless a search narrows the source.
    -- Only the live board may populate the sidebar cache.
    if updateBadge and query == "" then helpCount = counts[5] end
    return cards, Item, loading, failed, counts
end
