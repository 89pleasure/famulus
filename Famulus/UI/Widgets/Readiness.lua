-- The readiness (Modules/Campfire/Readiness.lua) in the window: the player's
-- own at the top of the campfire's tab "Readiness".
-- UI/Window/Areas/Readiness.lua builds its model.
--
--   local card = UI.ReadinessCard(parent)
--   local height = card:SetModel(model, width)
--   model = {
--       mode = "note" | "empty" | "view" | "edit",
--       title, text, line, people, -- plan, replies and their actions
--       kinds = { { id, label, icon, on } }, dungeons = { { id, label, on } } or nil,
--       summary, canSave,   -- edit
--       labels = { what, which, edit, stop, show, save, cancel },
--       onEdit(), onStop(), onKind(id), onDungeon(id), onSave(), onCancel(),
--   }

local _, ns = ...
local UI = ns.UI

local PAD = 16
local TILE = 40
local GAP = 8
local CHIP_H = 34
local HEADING = 22 -- a heading's row in the editor

local function Tile(parent)
    local tile = CreateFrame("Frame", nil, parent)
    tile:SetSize(TILE, TILE)
    tile.ground = UI.Rect(tile, "accentSoft")
    tile.icon = UI.Icon(tile, "fire", 22, "accent")
    tile.icon:SetPoint("CENTER")
    return tile
end

-- Chips of a pool, laid out three to a row from y; returns where they end.
local function LayChips(card, pool, specs, y, width, onClick)
    local column = (width - PAD * 2 - GAP * 2) / 3
    for index, spec in ipairs(specs) do
        local chip = pool[index]
        if not chip then
            chip = UI.Chip(card, function(self)
                self.onClick(self.id)
            end)
            pool[index] = chip
        end
        chip.id, chip.onClick = spec.id, onClick
        chip:Set(spec.label, spec.icon or "circle", spec.on)
        chip:SetWidth(column)
        chip:ClearAllPoints()
        local row, col = math.floor((index - 1) / 3), (index - 1) % 3
        chip:SetPoint("TOPLEFT", card, "TOPLEFT", PAD + col * (column + GAP), -(y + row * (CHIP_H + GAP)))
        chip:Show()
    end
    for index = #specs + 1, #pool do
        pool[index]:Hide()
    end
    local rows = math.ceil(#specs / 3)
    return y + rows * CHIP_H + math.max(0, rows - 1) * GAP
end

local function Heading(card, index, text, y)
    local heading = card.headings[index]
    if not heading then
        heading = UI.Text(card, 11, "textMuted", "medium")
        card.headings[index] = heading
    end
    heading:SetText(text and ns.Upper(text) or "")
    heading:ClearAllPoints()
    heading:SetPoint("TOPLEFT", card, "TOPLEFT", PAD, -y)
    heading:Show()
    return y + HEADING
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
    card.shape = UI.Surface(card, "card")
    card.tile = Tile(card)
    card.tile:SetPoint("TOPLEFT", PAD, -PAD)
    card.fire = UI.Icon(card, "fire", 20, "accent")
    card.fire:SetPoint("TOPLEFT", PAD, -14)
    card.title = UI.Text(card, 13, "text", "semibold")
    card.text = UI.Text(card, 12, "textDim")
    card.text:SetSpacing(2)
    card.line = UI.Text(card, 12, "textMuted")
    card.line:SetWordWrap(false)
    card.divider = UI.Line(card, "divider")
    card.summary = UI.Text(card, 12, "textDim")
    card.summary:SetWordWrap(false)
    card.headings, card.kindChips, card.dungeonChips = {}, {}, {}
    card.rows = {}
    -- The main step in the accent, the others outlined.
    local function Click(self)
        self.click()
    end
    card.primary = UI.Button(card, Click, "primary")
    card.second = UI.Button(card, Click)
    card.third = UI.Button(card, Click)

    -- list: { { button = "primary" | "second" | "third", label, click, disabled } },
    -- right to left from the card's right edge, y down. Returns the room they take.
    local function Buttons(list, y)
        local right, used = -PAD, {}
        for _, spec in ipairs(list) do
            local each = card[spec.button]
            used[each] = true
            each.click = spec.click
            each:SetLabel(spec.label or "")
            each:SetDisabled(spec.disabled)
            each:ClearAllPoints()
            each:SetPoint("TOPRIGHT", card, "TOPRIGHT", right, -y)
            each:Show()
            right = right - each:GetWidth() - GAP
        end
        for _, each in ipairs({ card.primary, card.second, card.third }) do
            if not used[each] then
                each:Hide()
            end
        end
        return #list > 0 and -right - PAD - GAP or 0
    end

    function card:SetModel(model, width)
        self:SetWidth(width)
        local mode = model.mode
        local labels = model.labels or {}
        self.shape:Set(mode == "view" and "chosen" or nil)
        for _, list in ipairs({ self.headings, self.kindChips, self.dungeonChips }) do
            for _, part in ipairs(list) do
                part:Hide()
            end
        end
        self.divider:Hide()
        self.line:Hide()
        for _, row in ipairs(self.rows) do
            row:Hide()
        end
        self.summary:Hide()
        self.tile:SetShown(mode == "note" or mode == "empty")
        self.fire:SetShown(mode == "view")
        self.title:SetShown(mode ~= "edit")
        self.text:SetShown(mode ~= "edit")
        self.title:ClearAllPoints()
        self.text:ClearAllPoints()

        if mode == "view" then
            local room = Buttons({
                { button = "second", label = labels.stop, click = model.onStop },
                { button = "third", label = labels.edit, click = model.onEdit },
            }, 10)
            UI.SetFont(self.title, 13, "semibold")
            UI.Ink(self.title, "accent")
            self.title:SetWidth(0)
            self.title:SetText(model.title)
            self.title:SetPoint("LEFT", self.fire, "RIGHT", 10, 0)
            local left = PAD + 30 + math.ceil(UI.TextWidth(self.title)) + 12
            UI.SetFont(self.text, 13, "medium")
            UI.Ink(self.text, "text")
            self.text:SetWidth(width - left - 12 - room - PAD)
            self.text:SetText(model.text)
            local height = self.text:GetStringHeight()
            self.text:SetPoint("TOPLEFT", left, -math.max(10, 24 - height / 2))
            local y = math.max(48, height + 20)
            if model.line then
                self.divider:ClearAllPoints()
                self.divider:SetPoint("TOPLEFT", self, "TOPLEFT", PAD, -y)
                self.divider:SetPoint("TOPRIGHT", self, "TOPRIGHT", -PAD, -y)
                self.divider:Show()
                self.line:SetText(model.line)
                local labelWidth = math.ceil(UI.TextWidth(self.line))
                self.line:SetWidth(labelWidth)
                y = UI.LayPeopleRows(self, model, width, y, PAD + labelWidth + GAP)
                self.line:ClearAllPoints()
                self.line:SetPoint("RIGHT", self.rows[1], "LEFT", -GAP, 0)
                self.line:Show()
            end
            self:SetHeight(y)
            return y
        end

        if mode ~= "edit" then
            local buttons = {}
            if mode == "empty" then
                buttons[1] = { button = "primary", label = labels.show, click = model.onEdit }
            end
            local room = Buttons(buttons, PAD + (TILE - 28) / 2)
            local textLeft = PAD + TILE + 14
            local textWidth = width - textLeft - PAD - (room > 0 and room + 12 or 0)
            UI.SetFont(self.title, 14, "semibold")
            UI.Ink(self.title, "text")
            self.title:SetText(model.title)
            self.title:SetWidth(textWidth)
            UI.SetFont(self.text, 12)
            UI.Ink(self.text, "textDim")
            self.text:SetWidth(textWidth)
            self.text:SetText(model.text)
            local textHeight = self.title:GetStringHeight() + 4 + self.text:GetStringHeight()
            local top = PAD + math.max(0, (TILE - textHeight) / 2)
            self.title:SetPoint("TOPLEFT", self, "TOPLEFT", textLeft, -top)
            self.text:SetPoint("TOPLEFT", self.title, "BOTTOMLEFT", 0, -4)
            local y = PAD + math.max(TILE, textHeight) + PAD
            self:SetHeight(y)
            return y
        end

        -- The editor: what, which dungeon; below, what it says and the buttons.
        local y = PAD
        y = Heading(self, 1, labels.what, y)
        y = LayChips(self, self.kindChips, model.kinds, y, width, model.onKind) + 16
        if model.dungeons then
            y = Heading(self, 2, labels.which, y)
            y = LayChips(self, self.dungeonChips, model.dungeons, y, width, model.onDungeon) + 16
        end
        self.divider:ClearAllPoints()
        self.divider:SetPoint("TOPLEFT", self, "TOPLEFT", PAD, -y)
        self.divider:SetPoint("TOPRIGHT", self, "TOPRIGHT", -PAD, -y)
        self.divider:Show()
        y = y + 12
        local room = Buttons({
            { button = "primary", label = labels.save, click = model.onSave, disabled = not model.canSave },
            { button = "second", label = labels.cancel, click = model.onCancel },
        }, y)
        self.summary:SetText(model.summary or "")
        self.summary:SetWidth(width - PAD * 2 - room - 12)
        self.summary:ClearAllPoints()
        self.summary:SetPoint("LEFT", self, "TOPLEFT", PAD, -(y + 14))
        self.summary:Show()
        y = y + 28 + PAD
        self:SetHeight(y)
        return y
    end

    return card
end

---------------------------------------------------------------------------
-- Friends' plans. Measure the whole row before placing the next one so that
-- longer translations wrap and the actions stay aligned across each row.
---------------------------------------------------------------------------

local COLUMNS, CARD_GAP = 3, 12
local SIDE_PAD, HEADER_PAD, FOOTER_PAD = 12, 10, 8
local FOOTER_HEIGHT = 28 + FOOTER_PAD * 2

local function PlanCard(grid)
    local card = CreateFrame("Frame", nil, grid)
    card.shape = UI.Surface(card, "card")
    local edge = UI.Pixel(card)
    card.header = card:CreateTexture(nil, "BORDER", nil, -1)
    card.header:SetPoint("TOPLEFT", edge, -edge)
    card.header:SetPoint("TOPRIGHT", -edge, -edge)
    UI.Paint(card.header, "sheenSoft", 0.5)
    local divider = UI.Line(card, "divider")
    divider:SetPoint("TOPLEFT", card.header, "BOTTOMLEFT", -edge, 0)
    divider:SetPoint("TOPRIGHT", card.header, "BOTTOMRIGHT", edge, 0)
    card.crest = WithTip(UI.Crest(card, 42))
    card.crest:SetPoint("LEFT", card.header, "LEFT", SIDE_PAD - edge, 0)
    card.name = UI.Text(card, 15, "text", "semibold")
    card.alias = UI.Text(card, 14, "textDim", "medium")
    card.age = UI.Text(card, 12, "textDim")
    card.clock = UI.Icon(card, "clock", 14, "textDim")
    card.clock:SetPoint("RIGHT", card.age, "LEFT", -4, 0)
    card.level = UI.Text(card, 12, "textDim")
    card.diff = WithTip(UI.Pill(card))
    card.diff:SetPoint("LEFT", card.level, "RIGHT", 6, 0)
    card.details = UI.Text(card, 12, "textDim")
    card.open = UI.Text(card, 12, "textDim", "semibold")
    card.activities = {}
    card.story = UI.IconButton(card, "people", function()
        if card.person.guid then
            grid.model.onStory(card.person.guid)
        end
    end, 28)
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
    card.whisper:SetIconOnly(28)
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
    local detailTop = titleHeight + 7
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
    card.name:SetPoint("TOPLEFT", card.crest, "RIGHT", 12, height / 2)
    local bottom = HEADER_PAD * 2 + math.max(card.crest:GetHeight(), height)
    card.header:SetHeight(bottom - UI.Pixel(card))
    return bottom + 12
end

-- Keep the draft action with its dungeon, including when a long name
-- pushes the action onto its own line.
local function PlaceSuggestion(card, row, width)
    local button, name = card.suggest, card.person.suggestion
    button:SetLabel(ns.L.ui_ready_suggest:format(name))
    button.tip = ns.L.ui_ready_draft:format(name)
    button:ClearAllPoints()
    button:Show()
    if button:GetWidth() + UI.TextWidth(row.label) + 26 + GAP <= width then
        button:SetPoint("RIGHT", row, "RIGHT", 0, 0)
        row:SetHeight(math.max(row:GetHeight(), button:GetHeight()))
        return 0
    end
    if button:GetWidth() > width - 26 then
        button:SetLabel(ns.L.ui_ready_suggest_short)
    end
    button:SetPoint("TOPLEFT", row, "BOTTOMLEFT", 16, 0)
    return button:GetHeight()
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
    for index, spec in ipairs(activities) do
        local row = card.activities[index]
        if not row then
            row = CreateFrame("Frame", nil, card)
            row.match = row:CreateTexture(nil, "BACKGROUND")
            row.match:SetPoint("TOPLEFT", -GAP, 3)
            row.match:SetPoint("BOTTOMRIGHT", GAP, -3)
            UI.Paint(row.match, "accentSoft", 0.7)
            row.icon = UI.Icon(row, spec.icon, 18)
            row.icon:SetPoint("LEFT")
            row.label = UI.Text(row, 13, "text", "medium")
            row.label:SetPoint("LEFT", row.icon, "RIGHT", GAP, 0)
            row.link = WithTip(CreateFrame("Frame", nil, row))
            row.link:SetSize(24, 24)
            row.link:SetPoint("RIGHT")
            UI.Icon(row.link, "link", 22, "accent"):SetPoint("CENTER")
            card.activities[index] = row
        end
        row.icon:SetTexture(UI.media[spec.icon])
        UI.Tint(row.icon, spec.shared and "accent" or "textDim")
        UI.Ink(row.label, spec.shared and "accent" or "text")
        local shared = spec.shared == true
        row.match:SetShown(shared)
        SetTip(row.link, shared and spec.label or nil, shared and ns.L.ui_ready_shared or nil)
        row.link:SetShown(shared)
        row.label:SetWidth(width - 26 - (shared and row.link:GetWidth() + GAP or 0))
        row.label:SetText(spec.label)
        row:SetSize(width, math.max(18, row.label:GetStringHeight()))
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", SIDE_PAD, -y)
        if spec.kind == "dungeon" and card.person.suggestion then
            y = y + PlaceSuggestion(card, row, width)
        end
        row:Show()
        y = y + row:GetHeight() + GAP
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
    local y = PlanHeader(card, person, inner - card.crest:GetWidth() - 12)
    y = PlanActivities(card, person.activities, inner, y)
    -- Keep the action width stable when the confirmation replaces the hand.
    card.interest:SetLabel(L.ui_ready_interest)
    card.interest.tip = person.interested and L.ui_ready_interested or nil
    card.interest.icon:SetTexture(person.interested and UI.media.check or UI.media.wave)
    card.interest:SetTone(person.interested and "textDim" or "accent")
    card.interest.ground:Set(not person.interested and "chosen" or nil)
    card.whisper:SetLabel(L.ui_near_whisper)
    return y + 4 + FOOTER_HEIGHT
end

function UI.ReadinessGrid(parent)
    local grid = CreateFrame("Frame", nil, parent)
    grid.filters, grid.cards = {}, {}
    grid.title = UI.Text(grid, 15, "text", "heading")
    grid.title:SetPoint("TOPLEFT")
    grid:SetScript("OnHide", function(self)
        if self.model then
            self.model.onHide()
        end
    end)

    function grid:SetModel(model, width, top)
        self.model = model
        self.offsets = {}
        self:SetWidth(width)
        self.title:SetText(ns.L.ui_ready_plans)
        local x, y = 0, self.title:GetStringHeight() + 10
        for index, spec in ipairs(model.filters) do
            local chip = self.filters[index]
            if not chip then
                chip = UI.Chip(self, function(button)
                    grid.model.onFilter(button.kind)
                end)
                self.filters[index] = chip
            end
            chip.kind = spec.id
            chip:Set(spec.label, spec.icon, spec.on)
            local length = math.ceil(UI.TextWidth(chip.label)) + 48
            if x + length > width then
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
        if #model.filters > 0 then
            y = y + CHIP_H + 12
        end
        local column = (width - (COLUMNS - 1) * CARD_GAP) / COLUMNS
        for first = 1, #model.rows, COLUMNS do
            local last, height = math.min(first + COLUMNS - 1, #model.rows), 0
            for index = first, last do
                local card = self.cards[index] or PlanCard(self)
                self.cards[index] = card
                local guid = model.rows[index].guid
                if guid then
                    self.offsets[guid] = top + y
                end
                card:ClearAllPoints()
                card:SetPoint("TOPLEFT", self, "TOPLEFT", (index - first) * (column + CARD_GAP), -y)
                height = math.max(height, FillPlan(card, model.rows[index], column))
                card:Show()
            end
            for index = first, last do
                self.cards[index]:SetHeight(height)
            end
            y = y + height + CARD_GAP
        end
        for index = #model.rows + 1, #self.cards do
            self.cards[index]:Hide()
        end
        self:SetHeight(y)
        return y
    end
    return grid
end
