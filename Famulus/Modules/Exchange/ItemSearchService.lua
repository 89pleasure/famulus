-- Both editor fields share one client-language index. Only the five visible
-- matches need full item details (quality, icon and tooltip).
local _, ns = ...
local Search, Exchange = {}, ns.ExchangeService
ns.ItemSearchService = Search
local catalog, names, active, indexed

local function Catalog()
    if catalog then return catalog end
    catalog = { ids = {}, lookup = {} }
    local function Include(id)
        if catalog.lookup[id] then return end
        catalog.lookup[id] = true
        catalog.ids[#catalog.ids + 1] = id
    end
    for _, id in ipairs(Search.reagents) do Include(id) end
    for _, bands in pairs(Exchange.materials) do
        for _, row in ipairs(bands) do
            for i = 2, #row do Include(row[i]) end
        end
    end
    for _, recipes in pairs(ns.RecipeService.spells) do
        for id in pairs(recipes) do Include(id) end
    end
    return catalog
end

local function Read(id)
    if names[id] then return names[id] end
    local name = (C_Item.GetItemNameByID or C_Item.GetItemInfo)(id)
    if ns.ChatService.IsPlainText(name) then
        names[id] = ns.Lower(name)
        if catalog.lookup[id] then indexed = indexed + 1 end
        return names[id]
    end
end

local function Index(job, id)
    local name = Read(id)
    if not name then return false end
    job.pending[id] = nil
    for _, query in pairs(job.queries) do
        if name:find(query, 1, true) then job.dirty = true end
    end
    return true
end

function Search.Loaded(id, success)
    local job = active
    if job and job.requested[id] and not names[id] then
        if success then
            if Index(job, id) and job.done and job.dirty then
                job.dirty = nil
                ns:Fire("EXCHANGE_CHANGED", "view")
            end
        else
            job.pending[id] = nil
        end
    end
end

-- Bound both cache reads and cold requests. Item events never redraw the
-- board individually. A stale callback cannot restart a cancelled search.
local function Batch(job)
    if active ~= job then return end
    local cold = 0
    for _ = 1, 96 do
        local id = table.remove(job.priority)
        if not id then
            id = job.queue[job.next]
            if id then job.next = job.next + 1 end
        end
        if not id then break end
        if not names[id] and not job.requested[id] and not Index(job, id) then
            job.requested[id] = true
            job.pending[id] = true
            job.deadline = GetTime() + 8
            if C_Item.RequestLoadItemDataByID and not ns.features.exchange.waiting[id] then
                C_Item.RequestLoadItemDataByID(id)
            end
            cold = cold + 1
            if cold == 12 then break end
        end
    end
    local more = #job.priority > 0 or job.next <= #job.queue
    if more or (next(job.pending) and GetTime() < job.deadline) then
        ns.features.exchange:After(more and 0.06 or 0.25, function() Batch(job) end)
    else
        job.done, job.dirty = true, true
        wipe(job.pending)
    end
    if job.dirty and (job.done or not job.refreshAt or GetTime() >= job.refreshAt) then
        job.dirty = nil
        job.refreshAt = GetTime() + 0.2
        ns:Fire("EXCHANGE_CHANGED", "view")
    end
end

function Search.Stop(reset)
    active = nil
    if reset then names, indexed = nil, nil end
end

local function Start()
    if not names then names, indexed = {}, 0 end
    local job = { queue = Catalog().ids, queued = {}, priority = {}, next = 1,
        pending = {}, requested = {}, queries = {}, done = true }
    active = job
    if indexed == #job.queue then job.next = indexed + 1 end
    -- Check a small set of common materials before the first delayed batch.
    for i = 1, math.min(24, #job.queue) do Read(job.queue[i]) end
    return job
end

function Search.Clear(side)
    if not active then return end
    active.queries[side] = nil
    if not next(active.queries) then Search.Stop() end
end

local RESULT_LIMIT = 8
function Search.Find(data, text, side, selected)
    local query = ns.Lower(strtrim(text))
    if query == "" then Search.Clear(side) return {} end
    local job = active or Start()
    job.queries[side] = query
    local matches, positions = {}, {}
    local duplicate, duplicateExact
    local function Include(id)
        local name = names[id]
        if not name then return end
        local pos = name:find(query, 1, true)
        if not pos then return end
        -- Filter before ranking so a selected item never costs a result slot.
        if selected and Exchange.Contains(selected, id) then
            duplicate = duplicate or {}
            duplicate[id] = true
            if name == query then duplicateExact = id end
            return
        end
        if name == query then pos = 0 end
        -- Keep only the best matches, even for a single common letter.
        local at = 1
        while matches[at] do
            local other = matches[at]
            if other == id then return end
            if pos < positions[at] or (pos == positions[at] and
                (name < names[other] or (name == names[other] and id < other))) then break end
            at = at + 1
        end
        if at > RESULT_LIMIT then return end
        table.insert(matches, at, id)
        table.insert(positions, at, pos)
        matches[RESULT_LIMIT + 1], positions[RESULT_LIMIT + 1] = nil, nil
    end
    local budget = 24
    local function Local(id)
        if id <= 0 then return end -- Demo stock also includes profession categories.
        if not names[id] and not job.queued[id] then
            job.queued[id] = true
            if budget > 0 then
                budget = budget - 1
                Read(id)
            end
            if not names[id] then job.priority[#job.priority + 1] = id end
        end
        if not catalog.lookup[id] then Include(id) end
    end
    local inventory = data.demo and ns.FellowService.DEMO_STOCK or Exchange.InventoryIDs()
    for id in pairs(inventory) do Local(id) end
    for _, post in pairs(data.posts) do
        for _, list in ipairs(post) do
            for _, id in ipairs(list) do Local(id) end
        end
    end
    for _, id in ipairs(catalog.ids) do Include(id) end
    if job.done and (#job.priority > 0 or job.next <= #job.queue) then
        job.done = false
        ns.features.exchange:After(0.15, function() Batch(job) end)
    end
    local exact = positions[1] == 0 and matches[1] or duplicateExact
    return matches, exact, not job.done, duplicate
end
