-- Library schema 2. Only numbers and field tags appear in a row. The
-- dictionary stores arbitrary strings verbatim, including localized names.
local _, ns = ...
local Codec = {}
ns.ChronicleFactCodecService = Codec

-- A row starts with timestamp, book ID and kind reference. Optional fields
-- are tagged so that an absent value never shifts another field.
local tags = {
    source = "s", place = "p", arrived = "a", historical = "h", private = "v",
    scope = "S", level = "l", zone = "z", name = "n", skill = "k", icon = "i",
    map = "m", instance = "I", id = "d", first = "f", firstEver = "F",
    milestone = "M", count = "c", item = "o", ability = "b", inside = "u",
    others = "O", rank = "r", mount = "R", with = "w", fell = "x",
    killCount = "K", statisticAt = "T", guild = "g", roster = "G", partial = "P",
    instanceType = "j", difficulty = "D", size = "N", success = "W",
}
local fields = {}
for key, tag in pairs(tags) do fields[tag] = key end

-- Keep only a transient lookup. Its keys are the dictionary strings, never
-- the decoded events. Rebuild on the first write after loading or pruning.
local indexes = setmetatable({}, { __mode = "k" })
local function Intern(dict, value)
    local index = indexes[dict]
    if not index then
        index = { last = 0, ids = {} }
        for id, text in pairs(dict) do
            index.ids[text] = id
            index.last = math.max(id, index.last)
        end
        indexes[dict] = index
    end
    local id = index.ids[value]
    if not id then
        id = index.last + 1
        index.last, index.ids[value], dict[id] = id, id, value
    end
    return id
end

local function Number(n)
    if n ~= n or math.abs(n) == math.huge then return nil end
    if n % 1 == 0 then return string.format("%.0f", n) end
    return string.format("%.17g", n)
end

local function Token(dict, key, value, timestamp)
    if key == "roster" then
        -- Sorted by GUID. Each member has a local person ID, connection
        -- state and optional map key or direct visibility in an instance.
        local parts = {}
        for i, member in ipairs(value) do
            local status = member.online == nil and "?" or (member.online and "+" or "-")
            parts[i] = Number(member.ref) .. status .. (member.visible and "v" or member.place or "")
        end
        return "@" .. Intern(dict, table.concat(parts, "."))
    end
    if key == "with" or key == "fell" then
        if type(value) ~= "table" then return nil end
        local ids = {}
        for i, id in ipairs(value) do
            if type(id) ~= "number" or id <= 0 or id % 1 ~= 0 then return nil end
            ids[i] = Number(id)
        end
        return "@" .. Intern(dict, table.concat(ids, "."))
    end
    if type(value) == "string" then return "@" .. Intern(dict, value) end
    if type(value) == "boolean" then return value and "+" or "-" end
    if type(value) == "number" then
        if key == "arrived" and value == timestamp then return "=" end
        return Number(value)
    end
end

function Codec.Encode(dict, fact)
    local row = { Number(fact.t), Number(fact.book), Intern(dict, fact.k) }
    for key, value in pairs(fact) do
        if key ~= "book" and key ~= "t" and key ~= "k" then
            local tag = tags[key]
            local token = tag and Token(dict, key, value, fact.t)
            if not token then return nil end
            row[#row + 1] = tag .. token
        end
    end
    return table.concat(row, ",")
end

local function Value(dict, key, token, timestamp, refs)
    if token:sub(1, 1) == "@" then
        local index = tonumber(token:sub(2))
        local text = dict[index]
        if type(text) ~= "string" then return nil end
        if refs then
            refs.used[index] = true
            -- The same dictionary text can also be an ordinary string.
            -- Only reuse validation for lists with the same grammar.
            local lists
            if key == "roster" then lists = refs.rosters
            elseif key == "with" or key == "fell" then lists = refs.names end
            if not lists or lists[index] then return text end
            lists[index] = true
        end
        if key == "roster" then
            local roster = {}
            if text == "" then return roster end
            for part in (text .. "."):gmatch("([^.]*)%.") do
                local ref, status, place = part:match("^(%d+)([+?-])(.*)$")
                if not ref or tonumber(ref) <= 0 or (status ~= "+" and place ~= "") then return nil end
                local member = { ref = tonumber(ref) }
                if status ~= "?" then member.online = status == "+" end
                if place == "v" then member.visible = true
                elseif place:match("^m%d+$") then member.place = place
                elseif place ~= "" then return nil end
                roster[#roster + 1] = member
            end
            return roster
        end
        if key ~= "with" and key ~= "fell" then return text end
        local ids = {}
        if text == "" then return ids end
        for part in (text .. "."):gmatch("([^.]*)%.") do
            local ref = tonumber(part)
            if not ref or ref <= 0 or ref % 1 ~= 0 then return nil end
            ids[#ids + 1] = ref
        end
        return ids
    end
    if key == "with" or key == "fell" or key == "roster" then return nil end
    if token == "=" and key == "arrived" then return timestamp end
    if token == "+" then return true end
    if token == "-" then return false end
    return tonumber(token)
end

function Codec.HasRoster(row)
    return type(row) == "string" and row:find("," .. tags.roster, 1, true) ~= nil
end

-- Only locally observed rows can carry context into a later window.
function Codec.HasSource(row)
    return type(row) == "string" and row:find("," .. tags.source, 1, true) ~= nil
end

-- The feed can check a link without expanding personal details, such
-- as all the members of a raid, just to identify the owning character.
function Codec.Header(dict, row)
    if type(row) ~= "string" then return nil end
    local t, book, kind, pos = row:match("^(%d+),(%d+),(%d+)()")
    if not pos or (pos <= #row and row:sub(pos, pos) ~= ",") then return nil end
    local kindId = tonumber(kind)
    local name = dict[kindId]
    if type(name) ~= "string" then return nil end
    return tonumber(t), tonumber(book), name, pos, kindId
end

-- The deletion scan uses the same parser. A per-field row ID replaces the
-- usual duplicate-field check so it needs no new fact table per survivor.
local function Read(dict, row, refs, id)
    local t, book, kind, pos, kindId = Codec.Header(dict, row)
    if not pos then return nil end
    if refs then refs.used[kindId] = true end
    local fact = refs and refs.fields or { t = t, book = book, k = kind }
    while pos <= #row do
        local tag, token, after = row:match("^,([a-zA-Z])([^,]+)()", pos)
        local key = fields[tag]
        if not key or (refs and fact[key] == id) or (not refs and fact[key] ~= nil) then return nil end
        local value = Value(dict, key, token, t, refs)
        if value == nil then return nil end
        if refs and type(value) == "table" then
            for _, member in ipairs(value) do
                local ref = key == "roster" and member.ref or member
                refs.companions[ref] = true
            end
        end
        fact[key], pos = id or value, after
    end
    return refs and book or fact
end

function Codec.Decode(dict, row)
    return Read(dict, row)
end

local function Mark(used, row, excludedBook)
    if type(row) ~= "string" then return false end
    local owner, kind = row:match("^%d+,(%d+),(%d+)")
    if not kind or tonumber(owner) == excludedBook then return false end
    used[tonumber(kind)] = true
    for id in row:gmatch("@(%d+)") do used[tonumber(id)] = true end
    return true
end

-- A timestamp cannot change a reference, even for an arrival encoded as
-- "=". Bound the set of checked payloads when most observations differ.
function Codec.Survivors(lib, bookId, indexed, removed)
    local refs = { used = {}, companions = {}, fields = {}, rosters = {}, names = {} }
    local seen, count = {}, 0
    for id, row in pairs(lib.facts) do
        if indexed[id] then
            local payload = type(row) == "string" and row:match("^%d+,(.+)$")
            if not payload then return nil end
            if not seen[payload] then
                if Read(lib.dictionary, row, refs, id) ~= bookId then return nil end
                if count == 1024 then seen, count = {}, 0 end
                seen[payload], count = true, count + 1
            end
        elseif id ~= removed and not Mark(refs.used, row, bookId) then
            return nil
        end
    end
    for ref in pairs(refs.companions) do
        if not lib.people[ref] then return nil end
    end
    return refs.used, refs.companions
end

function Codec.Prune(lib, used)
    if not used then
        used = {}
        for _, row in pairs(lib.facts) do
            if not Mark(used, row) then return end
        end
    end
    for id in pairs(lib.dictionary) do
        if not used[id] then lib.dictionary[id] = nil end
    end
    indexes[lib.dictionary] = nil
end
