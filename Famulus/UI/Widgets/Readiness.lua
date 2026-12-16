-- The readiness (Modules/Readiness/Readiness.lua) in the window: the player's
-- own at the top of the campfire's tab "Readiness".
-- UI/Window/Areas/Readiness.lua builds its model.
--
--   local card = UI.ReadinessCard(parent)
--   local height = card:SetModel(model, width)
--   model = {
--       mode = "note" | "empty" | "view" | "edit",
--       title, text, line, people, -- plan, replies and their actions
--       kinds = { { id, label, icon, on } }, dungeons = { { id, label, on, detail } } or nil,
--       zones = { { id, label, on, detail } } or nil, summary, canSave,   -- edit
--       labels = { what, which, edit, stop, show, save, cancel },
--       onEdit(), onStop(), onKind(id), onDungeon(id), onZone(id), onSave(), onCancel(),
--   }

local _, ns = ...
local UI = ns.UI

local PAD = UI.formGap
local TILE = 40
local GAP = UI.space.action
local CHIP_H = UI.controlHeight
local HEADING = 22 -- a heading's row in the editor

local function Tile(parent)
    local tile = CreateFrame("Frame", nil, parent)
    tile:SetSize(TILE, TILE)
    tile.ground = UI.Rect(tile, "accentSoft")
    tile.icon = UI.Icon(tile, "fire", 22, "accent")
    tile.icon:SetPoint("CENTER")
    return tile
end

-- The text block is centered as a whole, with the icon beside its title.
local function ChipContent(chip, spec, width)
    local left = UI.space.card + chip.icon:GetWidth() + GAP
    local room = width - left - UI.space.card
    chip.label:SetWidth(room)
    chip.label:ClearAllPoints()
    chip.icon:ClearAllPoints()
    chip.icon:SetPoint("LEFT", chip.label, "LEFT", -chip.icon:GetWidth() - GAP, 0)
    local title = chip.label:GetStringHeight()
    if not spec.detail then
        if chip.detail then chip.detail:Hide() end
        chip.label:SetPoint("LEFT", left, 0)
        return title + UI.space.card
    end
    if not chip.detail then
        chip.detail = UI.Text(chip, UI.fontSize.caption, "textMuted")
        chip.detail:SetPoint("TOPLEFT", chip.label, "BOTTOMLEFT", 0, -UI.space.text)
    end
    chip.detail:SetWidth(room)
    chip.detail:SetText(spec.detail)
    chip.detail:Show()
    local extra = UI.space.text + chip.detail:GetStringHeight()
    chip.label:SetPoint("LEFT", left, extra / 2)
    return title + extra + UI.space.card
end

-- Chips of a pool, laid out three to a row from y; returns where they end.
local function LayChips(card, pool, specs, y, width, onClick)
    local column = (width - PAD - GAP * 2) / 3
    local height = CHIP_H
    for index, spec in ipairs(specs) do
        local chip = pool[index]
        if not chip then
            chip = UI.Chip(card, function(self)
                self.onClick(self.id)
            end)
            chip.label:ClearAllPoints()
            chip.label:SetWordWrap(true)
            pool[index] = chip
        end
        chip.id, chip.onClick = spec.id, onClick
        chip:Set(spec.label, spec.icon or "circle", spec.on)
        chip:SetWidth(column)
        height = math.max(height, ChipContent(chip, spec, column))
    end
    -- Share the tallest label across this grid. Measure each chip only once.
    for index = 1, #specs do
        local chip = pool[index]
        local col = (index - 1) % 3
        chip:SetHeight(height)
        chip:ClearAllPoints()
        chip:SetPoint("TOPLEFT", card, "TOPLEFT", col * (column + GAP), -y)
        chip:Show()
        if col == 2 or index == #specs then y = y + height + GAP end
    end
    return y - GAP
end

local function Heading(card, index, text, y, x)
    local heading = card.headings[index]
    if not heading then
        heading = UI.Text(card, UI.fontSize.caption, "listHeading", "medium")
        card.headings[index] = heading
    end
    heading:SetText(text and ns.Upper(text) or "")
    heading:ClearAllPoints()
    heading:SetPoint("TOPLEFT", card, "TOPLEFT", x or 0, -y)
    heading:Show()
    return y + HEADING
end

local function PlanSummary(card, summary, x, width)
    local y = Heading(card, 4, ns.L.ui_ready_title, 0, x)
    for i = 1, math.max(1, #summary) do
        local spec, row = summary[i], card.summary[i]
        if not row then
            row = CreateFrame("Frame", nil, card)
            row.icon = UI.Icon(row, "fire", 18, "accent")
            row.icon:SetPoint("TOPLEFT")
            row.label = UI.Text(row, UI.fontSize.body, "text", "medium")
            card.summary[i] = row
        end
        local inset = spec and row.icon:GetWidth() + GAP or 0
        row.icon:SetShown(spec ~= nil)
        if spec then row.icon:SetTexture(UI.media[spec.icon]) end
        row.label:ClearAllPoints()
        row.label:SetPoint("TOPLEFT", inset, -1)
        row.label:SetWidth(width - inset)
        row.label:SetText(spec and spec.label or ns.L.ui_ready_pick)
        UI.Ink(row.label, spec and "text" or "textDim")
        row:SetSize(width, math.max(18, row.label:GetStringHeight() + 1))
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", card, "TOPLEFT", x, -y)
        row:Show()
        y = y + row:GetHeight() + GAP
    end
    return y + PAD - GAP
end

local function WithTip(frame)
    frame:EnableMouse(true)
    frame:SetScript("OnEnter", function(self) UI.ShowTip(self, self.note) end)
    frame:SetScript("OnLeave", UI.HideTip)
    frame:SetScript("OnHide", UI.HideTip)
    return frame
end

local function SetTip(frame, tip, note)
    if frame.tip ~= tip or frame.note ~= note then
        UI.HideTip(frame)
        frame.tip, frame.note = tip, note
    end
end

function UI.ReadinessCard(parent)
    local card = CreateFrame("Frame", nil, parent)
    card:SetFrameLevel(parent:GetFrameLevel() + 1)
    card.formDivider = UI.FormDivider(card)
    card.tile = Tile(card)
    card.tile:SetPoint("TOPLEFT")
    card.fire = UI.Icon(card, "fire", 20, "accent")
    card.fire:SetPoint("TOPLEFT", 0, -4)
    card.title = UI.Text(card, UI.fontSize.cardTitle, "text", "medium")
    card.text = UI.Text(card, UI.fontSize.body, "textDim")
    card.text:SetSpacing(2)
    card.line = UI.Text(card, UI.fontSize.body, "text", "regular")
    card.line:SetWordWrap(false)
    card.divider = UI.Line(card, "divider")
    card.split = UI.VLine(card)
    card.summary = {}
    card.headings, card.kindChips, card.dungeonChips, card.zoneChips = {}, {}, {}, {}
    card.noticeIcon = WithTip(CreateFrame("Frame", nil, card))
    card.noticeIcon:SetSize(18, 18)
    UI.Icon(card.noticeIcon, "info", 18, "accent"):SetPoint("CENTER")
    card.notice = UI.Text(card, UI.fontSize.body, "text", "regular")
    card.notice:SetSpacing(3)
    card.notice:SetPoint("TOPLEFT", card.noticeIcon, "TOPRIGHT", GAP, -1)
    card.rows = {}
    -- The main step in the accent, the others outlined.
    local function Click(self)
        self.click()
    end
    card.primary = UI.Button(card, Click, "primary")
    card.second = UI.Button(card, Click)
    card.third = UI.Button(card, Click)

    -- list: { { button = "primary" | "second" | "third", label, click, disabled } },
    -- Rows run right to left. Editor actions stack from the bottom up.
    local function Buttons(list, y, stackWidth)
        local right, bottom, used = 0, PAD, {}
        for _, spec in ipairs(list) do
            local each = card[spec.button]
            used[each] = true
            each.click = spec.click
            each:SetLabel(spec.label or "")
            each:SetTone(spec.tone)
            each:SetDisabled(spec.disabled, ns.L.ui_ready_pick)
            each:ClearAllPoints()
            if stackWidth then
                each:SetWidth(stackWidth)
                each:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", 0, bottom)
                bottom = bottom + each:GetHeight() + GAP
            else
                each:SetPoint("TOPRIGHT", card, "TOPRIGHT", right, -y)
                right = right - each:GetWidth() - GAP
            end
            each:Show()
        end
        for _, each in ipairs({ card.primary, card.second, card.third }) do
            if not used[each] then
                each:Hide()
            end
        end
        if stackWidth then return bottom - GAP end
        return #list > 0 and -right - GAP or 0
    end

    function card:SetModel(model, width)
        self:SetWidth(width)
        local mode = model.mode
        local labels = model.labels or {}
        for _, list in ipairs({ self.headings, self.kindChips, self.dungeonChips, self.zoneChips, self.summary }) do
            for _, part in pairs(list) do
                part:Hide()
            end
        end
        self.divider:Hide()
        self.line:Hide()
        for _, row in ipairs(self.rows) do
            row:Hide()
        end
        self.split:Hide()
        self.noticeIcon:Hide()
        self.notice:Hide()
        self.tile:SetShown(mode == "note" or mode == "empty")
        self.fire:SetShown(mode == "view")
        self.title:SetShown(mode ~= "edit")
        self.text:SetShown(mode ~= "edit")
        self.title:ClearAllPoints()
        self.text:ClearAllPoints()

        if mode == "view" then
            local room = Buttons({
                { button = "second", label = labels.stop, click = model.onStop, tone = "danger" },
                { button = "third", label = labels.edit, click = model.onEdit },
            }, 0)
            UI.SetFont(self.title, UI.fontSize.cardTitle, "medium")
            UI.Ink(self.title, "accent")
            self.title:SetWidth(0)
            self.title:SetText(model.title)
            self.title:SetPoint("LEFT", self.fire, "RIGHT", 10, 0)
            local left = 30 + math.ceil(UI.TextWidth(self.title)) + 12
            UI.SetFont(self.text, UI.fontSize.body, "regular")
            UI.Ink(self.text, "text")
            self.text:SetWidth(width - left - 12 - room)
            self.text:SetText(model.text)
            local height = self.text:GetStringHeight()
            self.text:SetPoint("TOPLEFT", left, -math.max(0, UI.controlHeight / 2 - height / 2))
            local y = math.max(UI.controlHeight, height)
            if model.line then
                y = y + GAP
                self.divider:ClearAllPoints()
                self.divider:SetPoint("TOPLEFT", self, "TOPLEFT", 0, -y)
                self.divider:SetPoint("TOPRIGHT", self, "TOPRIGHT", 0, -y)
                self.divider:Show()
                self.line:SetText(model.line)
                local labelWidth = math.ceil(UI.TextWidth(self.line))
                self.line:SetWidth(labelWidth)
                y = UI.LayPeopleRows(self, model, width, y, labelWidth + GAP)
                self.line:ClearAllPoints()
                self.line:SetPoint("RIGHT", self.rows[1], "LEFT", -GAP, 0)
                self.line:Show()
            end
            y = y + PAD
            self:SetHeight(y)
            return y
        end

        if mode ~= "edit" then
            local buttons = {}
            if mode == "empty" then
                buttons[1] = { button = "primary", label = labels.show, click = model.onEdit }
            elseif model.settings then
                buttons[1] = { button = "second", label = ns.L.ui_off_enable,
                    click = function() UI.Options.OpenSetting(model.settings, model.setting) end }
            end
            local room = Buttons(buttons, (TILE - UI.controlHeight) / 2)
            local textLeft = TILE + 14
            local textWidth = width - textLeft - (room > 0 and room + 12 or 0)
            UI.SetFont(self.title, UI.fontSize.featuredTitle, "medium")
            UI.Ink(self.title, "text")
            self.title:SetText(model.title)
            self.title:SetWidth(textWidth)
            UI.SetFont(self.text, UI.fontSize.body)
            UI.Ink(self.text, "textDim")
            self.text:SetWidth(textWidth)
            self.text:SetText(model.text)
            local textHeight = self.title:GetStringHeight() + 4 + self.text:GetStringHeight()
            local top = math.max(0, (TILE - textHeight) / 2)
            self.title:SetPoint("TOPLEFT", self, "TOPLEFT", textLeft, -top)
            self.text:SetPoint("TOPLEFT", self.title, "BOTTOMLEFT", 0, -4)
            local y = math.max(TILE, textHeight) + PAD
            self:SetHeight(y)
            return y
        end

        -- Both columns start at the top and grow independently.
        local left = math.floor(width * 0.7)
        local x, room = left + PAD, width - left - PAD
        self.split:ClearAllPoints()
        self.split:SetPoint("TOPLEFT", self, "TOPLEFT", left, 0)
        self.split:SetPoint("BOTTOMLEFT", self, "BOTTOMLEFT", left, PAD)
        self.split:Show()
        local y = Heading(self, 1, labels.what, 0)
        y = LayChips(self, self.kindChips, model.kinds, y, left, model.onKind) + PAD
        if model.dungeons then
            y = Heading(self, 2, labels.which, y)
            y = LayChips(self, self.dungeonChips, model.dungeons, y, left, model.onDungeon) + PAD
        end
        if model.zones then
            y = Heading(self, 3, ns.L.ui_ready_zone, y)
            y = LayChips(self, self.zoneChips, model.zones, y, left, model.onZone) + PAD
        end
        local right = PlanSummary(self, model.summary, x, room)
        if model.zones or model.dungeons then
            self.noticeIcon:ClearAllPoints()
            self.noticeIcon:SetPoint("TOPLEFT", self, "TOPLEFT", x, -right)
            SetTip(self.noticeIcon, ns.L.ui_ready_common, ns.L.ui_ready_quest_notice_desc)
            self.noticeIcon:Show()
            self.notice:SetWidth(room - self.noticeIcon:GetWidth() - GAP)
            self.notice:SetText(ns.L.ui_ready_quest_notice)
            self.notice:Show()
            right = right + math.max(self.noticeIcon:GetHeight(), self.notice:GetStringHeight() + 1) + PAD
        end
        local actions = Buttons({
            { button = "second", label = labels.cancel, click = model.onCancel },
            { button = "primary", label = labels.save, click = model.onSave, disabled = not model.canSave },
        }, nil, room)
        y = math.max(y, right + actions)
        self:SetHeight(y)
        return y
    end

    return card
end

---------------------------------------------------------------------------
-- Friends' plans. Each column grows independently, in plan priority order.
---------------------------------------------------------------------------

local MIN_CARD_HEIGHT = 180
local ACTIVITY_ICON, ICON_GAP = UI.iconSize.inline, UI.iconGap
local ACTIVITY_INSET = ACTIVITY_ICON + ICON_GAP
local SIDE_PAD, FOOTER_PAD = UI.space.card, UI.space.action
local FOOTER_HEIGHT = UI.controlHeight + FOOTER_PAD * 2

local function PlanCard(grid)
    local card = CreateFrame("Frame", nil, grid)
    card.shape = UI.Surface(card, "panel", { board = true })
    UI.CampfireHeader(card)
    local edge = UI.Pixel(card)
    card.crest = WithTip(UI.Crest(card, UI.iconSize.boardCrest))
    card.crest:SetPoint("LEFT", card.header, "LEFT", SIDE_PAD - edge, 0)
    card.name = UI.Text(card, UI.fontSize.featuredTitle, "text", "medium")
    card.alias = UI.Text(card, UI.fontSize.player, "textDim", "medium")
    card.age = UI.Text(card, UI.fontSize.metadata, "textDim")
    card.clock = UI.Icon(card, "clock", UI.iconSize.inline, "textDim")
    card.clock:SetPoint("RIGHT", card.age, "LEFT", -4, 0)
    card.level = UI.Text(card, UI.fontSize.metadata, "textDim")
    card.diff = WithTip(UI.Pill(card))
    card.diff:SetPoint("LEFT", card.level, "RIGHT", 6, 0)
    card.details = UI.Text(card, UI.fontSize.body, "textDim")
    card.open = UI.Text(card, UI.fontSize.body, "textDim")
    card.openDivider = UI.Line(card, "divider")
    card.activities = {}
    card.story = UI.IconButton(card, "people", function()
        if card.person.guid then
            grid.model.onStory(card.person.guid)
        end
    end, UI.controlHeight)
    card.story:SetPoint("BOTTOMRIGHT", -SIDE_PAD, FOOTER_PAD)
    card.suggest = UI.Button(card, function()
        grid.model.onSuggest(card.person)
    end, "ghost", "chat")
    card.suggest:SetTone("accent")

    local line = UI.Line(card, "divider")
    line:SetPoint("BOTTOMLEFT", 0, FOOTER_HEIGHT)
    line:SetPoint("BOTTOMRIGHT", 0, FOOTER_HEIGHT)
    card.interest = UI.Button(card, function()
        if not card.person.interested then
            grid.model.onInterest(card.person.full)
        end
    end, "secondary", "wave")
    card.whisper = UI.Button(card, function()
        grid.model.onWhisper(card.person)
    end, "secondary", "chat")
    card.whisper:SetIconOnly(UI.controlHeight)
    UI.CardFeedback(card)
    UI.CardFeedback(card, card.crest)
    UI.CardFeedback(card, card.diff)
    UI.CardFeedback(card, card.story)
    UI.CardFeedback(card, card.suggest)
    UI.CardFeedback(card, card.interest)
    UI.CardFeedback(card, card.whisper)
    card.interest:SetPoint("RIGHT", card.whisper, "LEFT", -GAP, 0)
    return card
end

-- Only the signed difference owns the level hint. Leave the remaining
-- width for the class and zone, even when either level is unavailable.
local function PlanHeader(card, person, room)
    card.crest:SetPerson(person.label, person.class)
    card.crest:SetProgress(person.progress)
    SetTip(card.crest, person.bond, person.together)
    card.name:SetWidth(room)
    card.name:SetText(person.label)
    local titleHeight = card.name:GetStringHeight()
    card.alias:SetShown(person.alias ~= nil)
    if person.alias then
        local left = math.ceil(UI.TextWidth(card.name)) + 5
        local below = room - left < 40
        card.alias:ClearAllPoints()
        card.alias:SetPoint("TOPLEFT", card.name, "TOPLEFT", below and 0 or left, below and -titleHeight or -1)
        card.alias:SetWidth(below and room or room - left)
        card.alias:SetText(person.alias)
        local height = card.alias:GetStringHeight()
        titleHeight = below and titleHeight + height or math.max(titleHeight, height + 1)
    end
    local detailTop = titleHeight + UI.space.text
    card.level:ClearAllPoints()
    card.level:SetPoint("TOPLEFT", card.name, "TOPLEFT", 0, -detailTop)
    card.level:SetText(person.level or "")
    local offset = person.level and math.ceil(UI.TextWidth(card.level)) or 0
    local gap = person.gap
    SetTip(card.diff, gap and gap.tip, gap and gap.note)
    card.diff:SetShown(gap ~= nil)
    if gap then
        card.diff:Set(gap.text)
        card.diff.ground:SetColor(gap.tone, 0.13)
        UI.Ink(card.diff.text, gap.tone)
        offset = offset + 6 + card.diff:GetWidth()
    end
    card.details:ClearAllPoints()
    card.details:SetPoint("TOPLEFT", card.name, "TOPLEFT", offset, -detailTop)
    card.details:SetWidth(room - offset)
    local prefix = person.level and person.details ~= "" and "  ·  " or ""
    card.details:SetText(prefix .. person.details)
    -- Centre the visible text as one block, including wrapped lines but no empty detail row.
    local detailHeight = math.max(person.level and card.level:GetStringHeight() or 0,
        person.details ~= "" and card.details:GetStringHeight() or 0)
    local height = detailHeight > 0 and detailTop + detailHeight or titleHeight
    card.name:ClearAllPoints()
    card.name:SetPoint("TOPLEFT", card.crest, "RIGHT", SIDE_PAD, height / 2)
    return UI.FitCampfireHeader(card, card.crest, height) + GAP
end

-- Keep the draft action with its dungeon, including when a long name
-- pushes the action onto its own line.
local function PlaceSuggestion(card, row, width)
    local button, name = card.suggest, card.person.suggestion
    button:SetLabel(ns.L.ui_ready_suggest:format(name))
    button.tip = ns.L.ui_ready_draft:format(name)
    button:ClearAllPoints()
    button:Show()
    if button:GetWidth() + UI.TextWidth(row.label) + ACTIVITY_INSET + GAP <= width then
        button:SetPoint("RIGHT", row, "RIGHT", 0, 0)
        row:SetHeight(math.max(row:GetHeight(), button:GetHeight()))
        return 0
    end
    if button:GetWidth() > width - ACTIVITY_INSET then
        button:SetLabel(ns.L.ui_ready_suggest_short)
    end
    button:SetPoint("TOPLEFT", row, "BOTTOMLEFT", 16, 0)
    return button:GetHeight()
end

local function QuestLine(parent)
    local line = CreateFrame("Frame", nil, parent)
    line.label = UI.Text(line, UI.fontSize.body, "textDim")
    line.label:SetPoint("TOPLEFT", 0, -3)
    line.label:SetSpacing(2)
    line:SetScript("OnEnter", UI.ShowQuestTip)
    line:SetScript("OnLeave", UI.HideQuestTip)
    line:SetScript("OnHide", UI.HideQuestTip)
    UI.CardFeedback(parent:GetParent(), line)
    return line
end

local function SharedQuests(card, row, spec, width, y)
    local quests = spec.quests
    if not quests or #quests == 0 then
        if row.lines then
            row.questHeading:Hide()
            for _, line in ipairs(row.lines) do line:Hide() end
            row.more:Hide()
        end
        row.expanded = false
        return y
    end
    if not row.lines then
        row.questHeading = UI.Text(row, UI.fontSize.body, "accent", "regular")
        row.lines = {}
        row.more = UI.Button(row, function()
            row.expanded = not row.expanded
            card:GetParent().model.onToggleQuests()
        end, "ghost", "chevron")
        -- Only the label and arrow respond to hover, without a background.
        local function Rest(button)
            button:SetTone("textDim")
        end
        row.more:SetScript("OnEnter", function(button) button:SetTone("accent") end)
        row.more:SetScript("OnLeave", Rest)
        row.more:HookScript("OnHide", Rest)
        UI.CardFeedback(card, row.more)
    end
    if row.owner ~= card.person.full or row.kind ~= spec.kind then
        row.expanded = false
    end
    row.owner, row.kind = card.person.full, spec.kind
    y = y + 5
    local left, room = SIDE_PAD + ACTIVITY_INSET, width - ACTIVITY_INSET
    row.questHeading:SetWidth(room)
    row.questHeading:SetText(ns.L.ui_ready_common .. " (" .. #quests .. ")")
    row.questHeading:ClearAllPoints()
    row.questHeading:SetPoint("TOPLEFT", card, "TOPLEFT", left, -y)
    row.questHeading:Show()
    y = y + row.questHeading:GetStringHeight() + 3
    local count = row.expanded and #quests or math.min(#quests, 3)
    for i = 1, count do
        local quest = quests[i]
        local line = row.lines[i] or QuestLine(row)
        row.lines[i] = line
        if line.questID ~= quest.id then UI.HideQuestTip(line) end
        line.questID = quest.id
        line:EnableMouse(quest.id ~= nil)
        local prefix = quest.level and UI.QuestLevel(quest.id, quest.level) .. " " or ""
        line.label:SetWidth(room)
        line.label:SetText(prefix .. quest.title)
        line:SetSize(room, math.max(20, line.label:GetStringHeight() + 6))
        line:ClearAllPoints()
        line:SetPoint("TOPLEFT", card, "TOPLEFT", left, -y)
        line:Show()
        if UI.questTip and UI.questTip.owner == line then UI.ShowQuestTip(line) end
        y = y + line:GetHeight()
    end
    for i = count + 1, #row.lines do row.lines[i]:Hide() end
    y = y + GAP - 3
    if #quests > 3 then
        row.more.icon:SetTexCoord(0, 1, row.expanded and 1 or 0, row.expanded and 0 or 1)
        row.more:SetLabel(row.expanded and ns.L.ui_ready_less or ns.L.ui_ready_more .. " (+" .. (#quests - 3) .. ")")
        row.more:SetSize(width, 24)
        row.more:ClearAllPoints()
        row.more:SetPoint("TOPLEFT", card, "TOPLEFT", SIDE_PAD, -y)
        row.more:Show()
        y = y + 24 + GAP
    else
        row.more:Hide()
    end
    return y
end

local function PlanActivities(card, activities, width, y)
    card.suggest:Hide()
    card.open:SetText(ns.L.ui_ready_open)
    card.open:ClearAllPoints()
    card.open:SetPoint("TOPLEFT", SIDE_PAD, -y)
    -- Keep the full title width for the character and alias, even with an age.
    card.age:ClearAllPoints()
    card.age:SetPoint("TOPRIGHT", -SIDE_PAD, -y)
    card.age:SetText(card.person.age or "")
    card.age:SetShown(card.person.age ~= nil)
    card.clock:SetShown(card.person.age ~= nil)
    y = y + card.open:GetStringHeight() + GAP
    card.openDivider:ClearAllPoints()
    card.openDivider:SetPoint("TOPLEFT", SIDE_PAD, -y)
    card.openDivider:SetPoint("TOPRIGHT", -SIDE_PAD, -y)
    y = y + GAP
    for index, spec in ipairs(activities) do
        local row = card.activities[index]
        if not row then
            row = CreateFrame("Frame", nil, card)
            row.match = row:CreateTexture(nil, "BACKGROUND")
            row.match:SetPoint("TOPLEFT", -GAP, 3)
            row.match:SetPoint("BOTTOMRIGHT", GAP, -3)
            UI.Paint(row.match, "accentSoft", 0.7)
            row.icon = UI.Icon(row, spec.icon, ACTIVITY_ICON)
            row.icon:SetPoint("LEFT")
            row.label = UI.Text(row, UI.fontSize.body, "text", "medium")
            row.label:SetPoint("LEFT", row.icon, "RIGHT", ICON_GAP, 0)
            row.link = WithTip(CreateFrame("Frame", nil, row))
            UI.CardFeedback(card, row.link)
            row.link:SetSize(24, 24)
            row.link:SetPoint("RIGHT")
            UI.Icon(row.link, "link", ACTIVITY_ICON, "accent"):SetPoint("CENTER")
            card.activities[index] = row
        end
        row.icon:SetTexture(UI.media[spec.icon])
        UI.Tint(row.icon, spec.shared and "accent" or "textDim")
        UI.Ink(row.label, spec.shared and "accent" or "text")
        local shared = spec.shared == true
        row.match:SetShown(shared)
        SetTip(row.link, shared and spec.label or nil, shared and ns.L.ui_ready_shared or nil)
        row.link:SetShown(shared)
        row.label:SetWidth(width - ACTIVITY_INSET - (shared and row.link:GetWidth() + GAP or 0))
        row.label:SetText(spec.label)
        row:SetSize(width, math.max(18, row.label:GetStringHeight()))
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", SIDE_PAD, -y)
        if spec.kind == "dungeon" and card.person.suggestion then
            y = y + PlaceSuggestion(card, row, width)
        end
        row:Show()
        y = y + row:GetHeight() + GAP
        if spec.range then
            row.range = row.range or UI.Text(row, UI.fontSize.caption, "textMuted")
            row.range:ClearAllPoints()
            row.range:SetPoint("TOPLEFT", card, "TOPLEFT", SIDE_PAD + ACTIVITY_INSET, -(y - GAP + 4))
            row.range:SetWidth(width - ACTIVITY_INSET)
            row.range:SetText(spec.range)
            row.range:Show()
            y = y + 4 + row.range:GetStringHeight()
        elseif row.range then
            row.range:Hide()
        end
        y = SharedQuests(card, row, spec, width, y)
    end
    for index = #activities + 1, #card.activities do
        card.activities[index]:Hide()
    end
    return y
end

local function FillPlan(card, person, width)
    local L = ns.L
    card.person = person
    card:SetWidth(width)
    card.story:SetShown(person.guid ~= nil)
    card.story.tip = L.ui_fellow_story
    card.whisper:ClearAllPoints()
    if person.guid then
        card.whisper:SetPoint("RIGHT", card.story, "LEFT", -GAP, 0)
    else
        card.whisper:SetPoint("BOTTOMRIGHT", -SIDE_PAD, FOOTER_PAD)
    end
    local inner = width - SIDE_PAD * 2
    local y = PlanHeader(card, person, inner - card.crest:GetWidth() - SIDE_PAD)
    y = PlanActivities(card, person.activities, inner, y)
    -- Keep the action width stable when the confirmation replaces the hand.
    card.interest:SetLabel(L.ui_ready_interest)
    card.interest.tip = person.interested and L.ui_ready_interested or nil
    card.interest.icon:SetTexture(person.interested and UI.media.check or UI.media.wave)
    card.interest:SetTone(person.interested and "textDim" or "accent")
    card.interest.ground:Set(not person.interested and "chosen" or nil)
    card.whisper:SetLabel(L.ui_action_whisper)
    return y + FOOTER_HEIGHT
end

function UI.ReadinessGrid(parent)
    local grid = CreateFrame("Frame", nil, parent)
    local nextY = {}
    grid.filters, grid.cards, grid.offsets = {}, {}, {}
    grid.title = UI.Text(grid, UI.fontSize.featuredTitle, "text", "medium")
    grid.title:SetPoint("TOPLEFT")
    grid:SetScript("OnHide", function(self)
        if self.model then
            self.model.onHide()
        end
    end)

    function grid:SetModel(model, width, top)
        self.model = model
        wipe(self.offsets)
        self:SetWidth(width)
        self.title:SetWidth(width)
        self.title:SetText(ns.L.ui_ready_plans)
        local x, y = 0, self.title:GetStringHeight() + UI.space.card
        for index, spec in ipairs(model.filters) do
            local chip = self.filters[index]
            if not chip then
                chip = UI.Chip(self, function(button)
                    grid.model.onFilter(button.kind)
                end)
                self.filters[index] = chip
            end
            chip.kind = spec.id
            local length = UI.FilterChip(chip, spec.label, spec.count, spec.icon, spec.on)
            local tail = index == #model.filters and (GAP + UI.controlHeight) or 0
            if x > 0 and x + length + tail > width then
                x, y = 0, y + CHIP_H + GAP
            end
            chip:SetWidth(length)
            chip:ClearAllPoints()
            chip:SetPoint("TOPLEFT", self, "TOPLEFT", x, -y)
            chip:Show()
            x = x + length + GAP
        end
        for index = #model.filters + 1, #self.filters do
            self.filters[index]:Hide()
        end
        local active = model.filters[1] and not model.filters[1].on
        if active and not self.reset then
            self.reset = UI.ResetFilter(self, function() grid.model.onFilter(nil) end)
        end
        if active then
            if x + UI.controlHeight > width then x, y = 0, y + CHIP_H + GAP end
            self.reset:ClearAllPoints()
            self.reset:SetPoint("TOPLEFT", self, "TOPLEFT", x, -y)
        end
        if self.reset then self.reset:SetShown(active or false) end
        if #model.filters > 0 then
            y = y + CHIP_H + UI.space.card
        end
        local column = UI.StartBoard(nextY, width, y)
        for index, person in ipairs(model.rows) do
            local slot, left, offset = UI.BoardSlot(nextY, column)
            local card = self.cards[index] or PlanCard(self)
            self.cards[index] = card
            if person.guid then
                self.offsets[person.guid] = top + offset
            end
            card:ClearAllPoints()
            card:SetPoint("TOPLEFT", self, "TOPLEFT", left, -offset)
            local height = math.max(MIN_CARD_HEIGHT, FillPlan(card, person, column))
            card:SetHeight(height)
            card:Show()
            nextY[slot] = offset + height + UI.space.card
            y = math.max(y, nextY[slot])
        end
        for index = #model.rows + 1, #self.cards do
            self.cards[index]:Hide()
        end
        self:SetHeight(y)
        return y
    end
    return grid
end
