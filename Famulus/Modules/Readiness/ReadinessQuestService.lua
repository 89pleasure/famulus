-- Quest log headings survive collapsing and travelling. Map markers instead
-- describe where to go next, which can be a different zone altogether.
local _, ns = ...
local Quests = {}
ns.ReadinessQuestService = Quests

local function Name(value)
    if not ns.IsSecret(value) and type(value) == "string" and value ~= "" then
        return value
    end
end

function Quests.ZoneName(id)
    local info = id and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(id)
    local zoneType = Enum and Enum.UIMapType and Enum.UIMapType.Zone or 3
    if not ns.IsSecret(info) and info and not ns.IsSecret(info.mapType) and info.mapType == zoneType then
        return Name(info.name)
    end
end

-- One local index for all cards. Never look up arbitrary incoming quest IDs.
function Quests.Scan()
    local log = C_QuestLog
    local result = { groups = {}, quests = {} }
    if ns.demoMode then return result end
    if not (log and log.GetNumQuestLogEntries and log.GetInfo and log.IsComplete) then
        return result
    end
    local count = log.GetNumQuestLogEntries()
    if ns.IsSecret(count) or type(count) ~= "number" then
        return result
    end
    local heading
    for i = 1, count do
        local info = log.GetInfo(i)
        if ns.IsSecret(info) or not info or ns.IsSecret(info.isHeader) then
            heading = nil
        elseif info.isHeader then
            heading = Name(info.title)
        else
            local id = info.questID
            if not ns.IsSecret(id) and type(id) == "number" and id > 0
                and not ns.IsSecret(info.isHidden) and not info.isHidden then
                local done = log.IsComplete(id)
                if not ns.IsSecret(done) and done == false then
                    local title = Name(info.title)
                    if title then
                        local level = info.level
                        result.quests[id] = { id = id, title = title,
                            level = not ns.IsSecret(level) and type(level) == "number" and level > 0 and level or nil }
                    end
                    if heading then
                        local group = result.groups[heading] or {}
                        group[#group + 1] = id
                        result.groups[heading] = group
                    end
                end
            end
        end
    end
    return result
end

-- Only map-backed headings are destinations. Professions and instances
-- remain separate even if the player has open quests for them.
function Quests.Zones(index)
    if index.zones then
        return index.zones
    end
    local choices, seen = {}, {}
    local zones = ns.WorldZones()
    if not ns.IsSecret(zones) and type(zones) == "table" then
        for _, zone in ipairs(zones) do
            local name, id = Name(zone.name), zone.mapID
            local group = index.groups[name]
            if group and not seen[name] and not ns.IsSecret(id) and type(id) == "number" and id > 0 then
                choices[#choices + 1] = { id = id, name = name, count = #group }
                seen[name] = true
            end
        end
    end
    table.sort(choices, function(a, b) return a.name < b.name end)
    if #choices > 0 then
        index.zones = choices
    end
    return choices
end

function Quests.Shared(index, ids)
    local shared = {}
    for _, id in ipairs(ids or {}) do
        local quest = index.quests[id]
        if quest then
            shared[#shared + 1] = quest
        end
    end
    return shared
end

local function Number(value)
    if not ns.IsSecret(value) and type(value) == "number" then
        return value
    end
end

local function List(value)
    return not ns.IsSecret(value) and type(value) == "table" and value or {}
end

local function Reward(list, name, icon, count, quality)
    name = Name(name)
    if not name then return end
    list[#list + 1] = {
        name = name, icon = Number(icon) or Name(icon), count = Number(count), quality = Number(quality),
    }
end

local function Items(list, id, getCount, getInfo)
    if not getCount or not getInfo then return end
    for i = 1, Number(getCount(id)) or 0 do
        Reward(list, getInfo(i, id))
    end
end

-- Only the hovered quest needs details. Never change the quest log selection.
function Quests.Details(id)
    local log, info = C_QuestLog, C_QuestInfoSystem
    local details = { objectives = {}, rewards = {}, choices = {} }
    local index = log.GetLogIndexForQuestID and Number(log.GetLogIndexForQuestID(id))
    if index and index > 0 and GetQuestLogQuestText then
        local _, summary = GetQuestLogQuestText(index)
        details.summary = Name(summary)
    end
    for _, objective in ipairs(List(log.GetQuestObjectives and log.GetQuestObjectives(id))) do
        local text = not ns.IsSecret(objective) and Name(objective.text)
        if text then
            local have, need = Number(objective.numFulfilled), Number(objective.numRequired)
            local progress
            if have and need and need > 0 then
                -- Some clients already include the counter in the localized text.
                local counter = have .. "%s*/%s*" .. need
                local label = text:gsub("^" .. counter .. "%s*", ""):gsub("%s*:?%s*" .. counter .. "$", "")
                if label ~= "" and not label:find(counter) then
                    text, progress = label, have .. "/" .. need
                end
            end
            details.objectives[#details.objectives + 1] = { name = text, progress = progress, started = have and have > 0,
                done = not ns.IsSecret(objective.finished) and objective.finished == true }
        end
    end
    local required = log.GetRequiredMoney and Number(log.GetRequiredMoney(id))
    if required and required > 0 and GetMoney and GetMoneyString then
        local have = Number(GetMoney())
        if have then
            details.objectives[#details.objectives + 1] = {
                name = GetMoneyString(math.min(have, required)) .. " / " .. GetMoneyString(required), done = have >= required,
            }
        end
    end

    local xp = GetQuestLogRewardXP and Number(GetQuestLogRewardXP(id))
    local money = GetQuestLogRewardMoney and Number(GetQuestLogRewardMoney(id))
    local honor = GetQuestLogRewardHonor and Number(GetQuestLogRewardHonor(id))
    if xp and xp > 0 then details.xp = xp end
    if money and money > 0 and GetMoneyString then details.money = GetMoneyString(money) end
    if honor and honor > 0 and HONOR then Reward(details.rewards, honor .. " " .. HONOR) end
    for _, currency in ipairs(List(log.GetQuestRewardCurrencies and log.GetQuestRewardCurrencies(id))) do
        if not ns.IsSecret(currency) then
            Reward(details.rewards, currency.name, currency.texture, currency.totalRewardAmount, currency.quality)
        end
    end
    Items(details.rewards, id, GetNumQuestLogRewards, GetQuestLogRewardInfo)
    Items(details.choices, id, GetNumQuestLogChoices, GetQuestLogChoiceInfo)
    if info and info.GetQuestRewardSpells and info.GetQuestRewardSpellInfo then
        for _, spell in ipairs(List(info.GetQuestRewardSpells(id))) do
            if Number(spell) then
                local data = info.GetQuestRewardSpellInfo(id, spell)
                if not ns.IsSecret(data) and data then Reward(details.rewards, data.name, data.texture) end
            end
        end
    end
    return details
end
