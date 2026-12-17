-- One complete positive set per requested profession. Zero bits mean unknown.
local _, ns = ...
local Sync = {}
ns.RecipeSyncService = Sync
local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
local dictionaries, values = {}, {}
for i = 1, #alphabet do values[alphabet:sub(i, i)] = i - 1 end

-- Bind bit positions to both IDs. A changed catalog cannot reinterpret old bits.
local function Dictionary(skill)
    if dictionaries[skill] then return dictionaries[skill] end
    local spells = ns.RecipeService.spells[skill]
    local ids, index, taught, fingerprint = {}, {}, {}, 1
    for item in pairs(spells) do ids[#ids + 1] = item end
    table.sort(ids)
    for i, id in ipairs(ids) do
        index[id], taught[spells[id]] = i - 1, id
        fingerprint = ((fingerprint * 31 + id) * 31 + spells[id]) % 2147483647
    end
    local dict = { ids = ids, index = index, taught = taught, version = tostring(fingerprint), length = math.ceil(#ids / 6) }
    dictionaries[skill] = dict
    return dict
end

local function Encode(skill)
    local dict, known = Dictionary(skill), ns.RecipeService.Snapshot(skill)
    local out = {}
    for i = 1, #dict.ids, 6 do
        local value = 0
        for bit = 0, 5 do
            if known and known[dict.ids[i + bit]] then value = value + 2 ^ bit end
        end
        out[#out + 1] = alphabet:sub(value + 1, value + 1)
    end
    return table.concat(out), known ~= nil
end

local function Fresh(revision, now)
    return revision > (now - 86400) * 1000 and revision < (now + 60) * 1000
end

-- Called only after guild, self, ignore and roster checks. Never create a post here.
function Sync.Receive(post, text, history, member)
    if not post or not post.recipes or #text > 224 then return end
    local key, stamp, version, bits = text:match("^1K~(%d%d%d)~(%d+)~(%d+)~([A-Za-z0-9_%-]+)$")
    if not key or #stamp ~= 13 then return end
    local skill, revision = tonumber(key), tonumber(stamp)
    local now = GetServerTime()
    if not ns.RecipeService.spells[skill] or not ns.ExchangeService.Contains(post.recipes, skill)
        or not Fresh(revision, now) then return end
    local previous = post.knowledge and post.knowledge[skill]
    local last = history and history[member]
    if revision <= (last and last[skill] or 0) or (previous and revision <= previous.revision) then return end
    local dict = Dictionary(skill)
    if version ~= dict.version then
        -- A newer incompatible dictionary supersedes old evidence, never decodes it.
        if history and #version <= 10 and tostring(tonumber(version)) == version then
            last = last or {}
            history[member], last[skill] = last, revision
            if previous then post.knowledge[skill] = nil end
            return true, previous ~= nil
        end
        return
    end
    if #bits ~= dict.length then return end
    local tail = #dict.ids % 6
    if tail > 0 and values[bits:sub(-1)] >= 2 ^ tail then return end
    if last then last[skill] = nil end
    post.knowledge = post.knowledge or {}
    post.knowledge[skill] = { revision = revision, version = version, bits = bits }
    return true, not previous or previous.bits ~= bits or previous.version ~= version or not Fresh(previous.revision, now)
end

-- Remember only the revision of withdrawn masks, scoped to character and guild.
function Sync.Retire(data, key, old, post)
    if not old or not old.knowledge then return end
    for skill, record in pairs(old.knowledge) do
        if post and post.recipes and ns.ExchangeService.Contains(post.recipes, skill) then
            post.knowledge = post.knowledge or {}
            post.knowledge[skill] = record
        else
            local history = data.recipeHistory
            history[key] = history[key] or {}
            history[key][skill] = record.revision
        end
    end
end

function Sync.Prune(history, members)
    local now = GetServerTime()
    for key, skills in pairs(history) do
        for skill, revision in pairs(skills) do
            if not Fresh(revision, now) then skills[skill] = nil end
        end
        if not members[key] or not next(skills) then history[key] = nil end
    end
end

-- Validate once per member and skill, then use the same record for every item.
function Sync.Record(post, skill, now)
    local record = post.knowledge and post.knowledge[skill]
    if not record or not Fresh(record.revision, now) or not ns.RecipeService.spells[skill]
        or not post.recipes or not ns.ExchangeService.Contains(post.recipes, skill) then return end
    local dict = Dictionary(skill)
    if record.version == dict.version and #record.bits == dict.length then return record end
end

local function Has(bits, bit)
    if not bit then return end
    local pos = math.floor(bit / 6) + 1
    local value = values[bits:sub(pos, pos)]
    if value and math.floor(value / 2 ^ (bit % 6)) % 2 == 1 then return true end
end

function Sync.Contains(record, skill, item)
    if record then return Has(record.bits, dictionaries[skill].index[item]) end
end

function Sync.Known(post, skill, item, now)
    local record = Sync.Record(post, skill, now or GetServerTime())
    return Sync.Contains(record, skill, item)
end

-- A new post or guild invalidates pending sends. Cache only the latest local
-- masks for active requests, never another character's spell book.
local active
local function Run()
    local state, feature = active, ns.features.exchange
    if not state or feature.Data() ~= state.data or state.data.own ~= state.own then return end
    state.scheduled = nil
    local skill = state.own.recipes[state.next]
    if not skill then return end
    local retry = ns.ChatService.InLockdown()
    if not retry then
        if not state.cache[skill] then
            state.cache[skill], state.trained[skill] = Encode(skill)
        end
        local bits = state.cache[skill]
        if state.full or state.sent[skill] ~= bits then
            local data = state.data
            local revision = math.max(GetServerTime() * 1000, (data.recipeRevision or 0) + 1)
            local text = table.concat({ "1K", skill, revision, Dictionary(skill).version, bits }, "~")
            local accepted
            retry, accepted = state.send(text)
            if accepted then
                data.recipeRevision, state.sent[skill] = revision, bits
            end
        end
    end
    if not retry then state.next = state.next + 1 end
    if state.own.recipes[state.next] then
        state.schedule(retry and 5 or 0.4)
    elseif state.dirty then
        state.next, state.full, state.dirty = 1, nil, nil
        state.schedule(2)
    else
        state.full = nil
    end
end

local function ScheduleUpdate()
    -- Finish the current round before revisiting earlier professions.
    if active.scheduled then
        if active.next > 1 then active.dirty = true end
        return
    end
    active.next = 1
    active.schedule(2)
end

function Sync.Dirty()
    if not active then return end
    wipe(active.cache)
    ScheduleUpdate()
end

-- Rank gains do not change the learned set. Rebuild only on training or loss.
function Sync.SkillsChanged()
    if not active then return end
    local trained, changed = {}, false
    for _, profession in ipairs(ns.ProfessionService.List()) do
        if profession.rank > 0 then trained[profession.skill] = true end
    end
    for _, skill in ipairs(active.own.recipes) do
        if active.cache[skill] and active.trained[skill] ~= (trained[skill] == true) then
            active.cache[skill], changed = nil, true
        end
    end
    if changed then ScheduleUpdate() end
end

-- Only a positive player spell book read can set a bit. If the event precedes
-- the spell book, retry via the coalesced snapshot for that profession.
function Sync.Learned(spell)
    if not active then return end
    if ns.IsSecret(spell) or type(spell) ~= "number" then return Sync.Dirty() end
    for _, skill in ipairs(active.own.recipes) do
        local dict = Dictionary(skill)
        local item, bits = dict.taught[spell], active.cache[skill]
        if item and bits then
            local bit = dict.index[item]
            if Has(bits, bit) then return end
            if ns.RecipeService.Known(skill, item) then
                local pos = math.floor(bit / 6) + 1
                local n = values[bits:sub(pos, pos)] + 2 ^ (bit % 6) + 1
                active.cache[skill] = bits:sub(1, pos - 1) .. alphabet:sub(n, n) .. bits:sub(pos + 1)
            else
                active.cache[skill] = nil
            end
            ScheduleUpdate()
            return
        end
    end
end

function Sync.Stop()
    active = nil
end

-- Start only once the corresponding category snapshot has actually been sent.
function Sync.Publish(data, send)
    if not data.own.recipes or #data.own.recipes == 0 then return end
    if not active or active.own ~= data.own or active.data ~= data then
        local state = { data = data, own = data.own, cache = {}, trained = {}, sent = {}, send = send }
        function state.schedule(delay)
            if state.scheduled then return end
            state.scheduled = true
            ns.features.exchange:After(delay, function()
                if active == state then Run() end
            end)
        end
        active = state
    end
    active.full, active.next, active.dirty = true, 1, nil
    active.schedule(0.4)
end
