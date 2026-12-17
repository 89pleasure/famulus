-- One non-interactive tooltip shared by the readiness cards. It never
-- changes Blizzard's tooltip or asks the player to select a quest.
local _, ns = ...
local UI = ns.UI
local WIDTH, PAD, GAP, ICON = 326, 16, UI.iconGap, UI.iconSize.item
local INNER = WIDTH - 2 * PAD
local tip

local function CreateTip()
    local frame = CreateFrame("Frame", nil, UIParent)
    frame:SetFrameStrata("TOOLTIP")
    frame:SetClampedToScreen(true)
    UI.Shadow(frame, 12, 3)
    UI.Surface(frame, "card", { border = "accentEdge", tooltip = true })
    frame.divider = UI.Line(frame, "divider")
    frame.rows = {}
    UI.questTip = frame
    return frame
end

-- Keep counters aligned on the right, with the remaining width for wrapping.
local function Add(text, size, tone, weight, gap, icon, counter, counterTone)
    local i = tip.used + 1
    tip.used = i
    local row = tip.rows[i]
    if not row then
        row = CreateFrame("Frame", nil, tip)
        row.text = UI.Text(row, size, tone, weight)
        row.text:SetSpacing(2)
        row.count = UI.Text(row, UI.fontSize.metadata, "textDim", "medium")
        row.count:SetPoint("RIGHT")
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetPoint("LEFT")
        tip.rows[i] = row
    end
    local item = icon and icon ~= UI.media.check
    local iconSize = item and ICON or UI.iconSize.inline
    if item and not row.iconEdge then row.iconEdge = UI.ItemIconEdge(row, row.icon) end
    if row.iconEdge then row.iconEdge:SetShown(item and true or false) end
    row.icon:SetShown(icon ~= nil)
    if icon then
        local crop = item and 0.08 or 0
        row.icon:SetTexCoord(crop, 1 - crop, crop, 1 - crop)
        row.icon:SetSize(iconSize, iconSize)
        row.icon:SetTexture(icon)
    end
    row.count:SetShown(counter ~= nil)
    local room = INNER
    if counter then
        UI.Ink(row.count, counterTone or tone)
        row.count:SetText(counter)
        room = room - math.ceil(UI.TextWidth(row.count)) - GAP
    end
    local inset = icon and iconSize + GAP or 0
    UI.SetFont(row.text, size, weight)
    UI.Ink(row.text, tone)
    row.text:ClearAllPoints()
    row.text:SetPoint("LEFT", inset, 0)
    row.text:SetWidth(room - inset)
    row.text:SetText(text)
    row:SetSize(INNER, math.max(row.text:GetStringHeight(), icon and iconSize or 0))
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", tip, "TOPLEFT", PAD, -(tip.y + gap))
    row:Show()
    tip.y = tip.y + gap + row:GetHeight()
end

local function Rewards(items)
    for _, item in ipairs(items) do
        local count = item.count and item.count > 1 and ("×" .. item.count) or nil
        Add(UI.QuestRewardName(item.name, item.quality), UI.fontSize.body, "text", "medium", GAP, item.icon, count)
    end
end

-- Fictional demo rows have no quest log entry. Never query the client for them.
local sample = { objectives = {}, rewards = {}, choices = {} }

function UI.ShowQuestTip(line)
    if not line.questID and not line.demoQuest then return end
    local data = line.demoQuest and sample or ns.ReadinessQuestService.Details(line.questID)
    tip = tip or CreateTip()
    tip.owner, tip.used, tip.y = line, 0, PAD
    local scale = line:GetEffectiveScale() / UIParent:GetEffectiveScale()
    tip:SetScale(scale)
    Add(line.label:GetText(), UI.fontSize.featuredTitle, "title", "medium", 0)
    local summary = line.demoQuest and ns.L.ui_quest_demo or data.summary
    if summary then Add(summary, UI.fontSize.body, "textDim", "regular", GAP) end
    if #data.objectives > 0 then
        Add(ns.L.ui_quest_objectives, UI.fontSize.section, "accent", "semibold", 14)
        for _, task in ipairs(data.objectives) do
            local counterTone = task.done and "levelClose" or task.started and "accent" or "textDim"
            Add(task.name, UI.fontSize.body, task.done and "levelClose" or "text", "regular", 6,
                task.done and UI.media.check or nil, task.progress, counterTone)
        end
    end

    local fixed = data.xp or data.money or #data.rewards > 0
    tip.divider:Hide()
    if fixed or #data.choices > 0 then
        tip.y = tip.y + 14
        tip.divider:ClearAllPoints()
        tip.divider:SetPoint("TOPLEFT", tip, "TOPLEFT", PAD, -tip.y)
        tip.divider:SetWidth(INNER)
        tip.divider:Show()
        if fixed then
            Add(ns.L.ui_quest_rewards, UI.fontSize.section, "accent", "semibold", 12)
            if data.xp or data.money then
                local xp = data.xp and (data.xp .. " " .. ns.L.ui_quest_xp)
                Add(xp or data.money, UI.fontSize.body, "text", "medium", GAP, nil, xp and data.money or nil)
            end
            Rewards(data.rewards)
        end
        if #data.choices > 0 then
            Add(ns.L.ui_quest_choose, UI.fontSize.section, "accent", "semibold", 12)
            Rewards(data.choices)
        end
    end
    for i = tip.used + 1, #tip.rows do tip.rows[i]:Hide() end
    tip:SetSize(WIDTH, tip.y + PAD)
    tip:ClearAllPoints()
    local x = line:GetCenter()
    if not ns.IsSecret(x) and x and (x + line:GetWidth() / 2 + WIDTH + GAP) * scale > UIParent:GetWidth() then
        tip:SetPoint("RIGHT", line, "LEFT", -GAP, 0)
    else
        tip:SetPoint("LEFT", line, "RIGHT", GAP, 0)
    end
    tip:Show()
end

function UI.HideQuestTip(line)
    if tip and tip.owner == line then
        tip.owner = nil
        tip:Hide()
    end
end
