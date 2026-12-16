-- The rail beside the chronicle's book: a column of small cards that stays
-- put while the book scrolls. UI/Window/Areas/ decide what it shows.
--
--   local rail = UI.Rail(parent, width)
--   local height = rail:SetCards(cards)
--
--   cards = {
--       { kind = "stats", title = "This week", note = "Kip",
--         stats = { { value = "19", plus = "+4", label = "Level" }, ... } },
--       { kind = "people", title = "Friends", note = "3", hint = "Click a name ...",
--         people = { { key = "<who>", initial = "J", class = "MAGE", name = "Jule",
--                      line = "Reached level 22  ·  19:58", level = "Level 22",
--                      selected = false,
--                      actions = { { icon = "chat", tip = "Whisper", give = function() end } } } },
--         onSelect = function(key) end },
--       { kind = "bars", title = "Professions",
--         bars = { { label = "Tailoring", value = 92, max = 150 } } },
--       { kind = "brief", key = "<who>", initial = "J", class = "MAGE", name = "Jule",
--         level = "Level 21",
--         selected = false, stats = { ... } or nil, empty = "No stats",
--         onSelect = function(key) end },
--       { kind = "note", title = "Stats", text = "..." },
--       { kind = "select", title = "Character", text = "Kip Hollow",
--         values = { { value = "Kip Hollow", text = "Kip Hollow" } }, current = "Kip Hollow",
--         onSelect = function(value) end },
--       { kind = "group", title = "Most frequent group", note = "4×",
--         people = { { name = "Mira Stormfeather", class = "MAGE", progress = 0.7 } },
--         names = "Mira and Borin", line = "12 h 20 min together", text = "..." },
--       { kind = "places", title = "Where your people are", note = "12 online",
--         places = { { name = "Tanaris", line = "Level 38–42", count = 4, here = true } },
--         more = "3 more zones" },
--   }
--
-- A number may stand alone in its row (stats: { wide = true }).
--
-- Frames are made as needed and used again; nothing runs per frame.

local _, ns = ...
local UI = ns.UI

local GAP = UI.space.action -- between two cards
local PAD = UI.space.panel -- inside a card, left and right
local TITLE_TOP = UI.space.card
local BODY_TOP = 34 -- below a card's title
local ROW = 50 -- a person
local ROW_TEXT = PAD + 30 + GAP -- inset, portrait and gap
local BAR = 32 -- a profession
local PLACE = 34 -- a zone
local CREST, CREST_GAP = 34, 6 -- the people of a group

---------------------------------------------------------------------------
-- Parts of a card, made when first needed
---------------------------------------------------------------------------

local function CreateCard(rail)
    local card = CreateFrame("Frame", nil, rail)
    card:SetWidth(rail.width)
    card.shape = UI.Surface(card, "panel")
    card.title = UI.Text(card, UI.fontSize.section, "listHeading", "semibold")
    card.title:SetPoint("TOPLEFT", PAD, -TITLE_TOP)
    card.note = UI.Text(card, UI.fontSize.caption, "textMuted", "medium")
    card.note:SetPoint("TOPRIGHT", -PAD, -TITLE_TOP)
    card.note:SetJustifyH("RIGHT")
    card.text = UI.Text(card, UI.fontSize.metadata, "textMuted")
    card.text:SetWidth(rail.width - PAD * 2)
    card.text:SetSpacing(2)
    card.hintLine = UI.Line(card, "divider")
    card.cells, card.rows, card.bars, card.crests, card.places = {}, {}, {}, {}, {}
    return card
end

-- A group's names in the game's book font, and the line below them.
local function GroupTexts(card)
    if not card.names then
        card.names = card:CreateFontString(nil, "OVERLAY")
        UI.SetDisplayFont(card.names, UI.fontSize.groupNames)
        UI.Ink(card.names, "accent2")
        card.names:SetJustifyH("LEFT")
        card.groupLine = UI.Text(card, UI.fontSize.caption, "textMuted")
        card.groupLine:SetJustifyH("LEFT")
    end
    return card.names, card.groupLine
end

-- A number with its label below it, two to a row.
local function Cell(card, index)
    local cell = card.cells[index]
    if cell then
        return cell
    end
    cell = CreateFrame("Frame", nil, card)
    cell.value = UI.Text(cell, UI.fontSize.statistic, "text", "medium")
    cell.value:SetPoint("TOPLEFT")
    cell.plus = UI.Text(cell, UI.fontSize.metadata, "accent", "medium")
    cell.plus:SetPoint("BOTTOMLEFT", cell.value, "BOTTOMRIGHT", 6, 2)
    cell.label = UI.Text(cell, UI.fontSize.metadata, "textMuted")
    cell.label:SetPoint("TOPLEFT", cell.value, "BOTTOMLEFT", 0, -3)
    card.cells[index] = cell
    return cell
end

-- A person: avatar, name and a line below it; the level on the right of
-- the name. A click narrows the book to them.
local function Row(card, index)
    local row = card.rows[index]
    if row then
        return row
    end
    row = CreateFrame("Button", nil, card)
    row:SetHeight(ROW)
    local pixel = UI.Pixel(row)
    row.divider = UI.RowDivider(row, PAD)
    -- The chosen one: the accent fading out to the right, a bar on the left.
    row.fill = row:CreateTexture(nil, "BACKGROUND", nil, 1)
    row.fill:SetPoint("TOPLEFT", pixel, -pixel)
    row.fill:SetPoint("BOTTOMRIGHT", -pixel, pixel)
    UI.Shade(row.fill, "HORIZONTAL", "accentFade", "accentFadeEnd")
    row.bar = row:CreateTexture(nil, "BORDER")
    row.bar:SetWidth(2)
    row.bar:SetPoint("TOPLEFT", 0, -12)
    row.bar:SetPoint("BOTTOMLEFT", 0, 12)
    UI.Paint(row.bar, "accent")
    row.hover = UI.Rect(row, "hover", { inset = 4, sublevel = 2 })
    row.hover:Hide()

    row.avatar = UI.Icon(row, "circle", 30, "accentSoft")
    row.avatar:SetPoint("LEFT", PAD, 0)
    row.initial = UI.Text(row, UI.fontSize.body, "accent", "medium")
    row.initial:SetPoint("CENTER", row.avatar, "CENTER")
    row.initial:SetJustifyH("CENTER")
    row.initial:SetJustifyV("MIDDLE")
    -- Where the class is known, its icon instead of the initial.
    row.class = UI.ClassIcon(row, 30)
    row.class:SetPoint("CENTER", row.avatar, "CENTER")
    row.name = UI.Text(row, UI.fontSize.player, "text", "medium")
    row.name:SetWordWrap(false)
    row.line = UI.Text(row, UI.fontSize.caption, "textMuted")
    row.line:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -UI.space.text)
    row.line:SetWordWrap(false)
    row.level = UI.Text(row, UI.fontSize.metadata, "textDim")
    row.level:SetJustifyH("RIGHT")
    -- Up to two buttons at the row's end, in the level's place: what to do with them.
    row.actions = {}
    for slot = 1, 2 do
        local button = UI.IconButton(row, "chat", function(self)
            if self.give then
                self.give()
            end
        end, UI.controlHeight)
        button:SetPoint("RIGHT", row, "RIGHT", -PAD - (slot - 1) * (UI.controlHeight + GAP), 0)
        button:Hide()
        row.actions[slot] = button
    end

    row:SetScript("OnEnter", function(self)
        if not self.selected then
            self.hover:Fade(true)
        end
    end)
    row:SetScript("OnLeave", function(self)
        self.hover:Fade(false)
    end)
    row:SetScript("OnClick", function(self)
        self.hover:Hide()
        if self.onSelect then
            self.onSelect(self.key)
        end
    end)
    card.rows[index] = row
    UI.OverflowTip(row, row.name, row.line)
    return row
end

-- A profession: its name and points, and a slim bar below.
local function Bar(card, index)
    local bar = card.bars[index]
    if bar then
        return bar
    end
    bar = CreateFrame("Frame", nil, card)
    bar:SetHeight(BAR)
    bar.label = UI.Text(bar, UI.fontSize.body, "text")
    bar.label:SetPoint("TOPLEFT")
    bar.label:SetWordWrap(false)
    bar:EnableMouseMotion(true)
    UI.OverflowTip(bar, bar.label)
    bar.value = UI.Text(bar, UI.fontSize.caption, "textMuted")
    bar.value:SetPoint("TOPRIGHT")
    bar.value:SetJustifyH("RIGHT")
    bar.track = bar:CreateTexture(nil, "BORDER")
    bar.track:SetHeight(4)
    bar.track:SetPoint("TOPLEFT", 0, -19)
    bar.track:SetPoint("TOPRIGHT", 0, -19)
    UI.Paint(bar.track, "track")
    bar.fill = bar:CreateTexture(nil, "ARTWORK")
    bar.fill:SetHeight(4)
    bar.fill:SetPoint("TOPLEFT", bar.track, "TOPLEFT")
    UI.Shade(bar.fill, "HORIZONTAL", "accent", "accent2")
    card.bars[index] = bar
    return bar
end

-- A zone: its name, the levels of the people there, and how many they are.
-- The player's own zone stands out in the accent.
local function Place(card, index)
    local place = card.places[index]
    if place then
        return place
    end
    place = CreateFrame("Frame", nil, card)
    place:SetHeight(PLACE)
    place:EnableMouse(true)
    local hover = UI.Rect(place, "hover")
    hover:Hide()
    place:SetScript("OnEnter", function() hover:Show() end)
    place:SetScript("OnLeave", function() hover:Hide() end)
    place:SetScript("OnHide", function() hover:Hide() end)
    place.divider = UI.Line(place, "divider")
    place.divider:SetPoint("TOPLEFT")
    place.divider:SetPoint("TOPRIGHT")
    place.count = UI.Text(place, UI.fontSize.metadata, "textDim", "medium")
    place.count:SetPoint("RIGHT", 0, 0)
    place.count:SetJustifyH("RIGHT")
    place.count:SetJustifyV("MIDDLE")
    place.line = UI.Text(place, UI.fontSize.caption, "textMuted")
    place.line:SetPoint("RIGHT", place.count, "LEFT", -10, 0)
    place.line:SetJustifyH("RIGHT")
    place.line:SetJustifyV("MIDDLE")
    place.name = UI.Text(place, UI.fontSize.body, "text")
    place.name:SetPoint("LEFT", 0, 0)
    place.name:SetJustifyV("MIDDLE")
    place.name:SetMaxLines(2)
    card.places[index] = place
    UI.OverflowTip(place, place.name)
    return place
end

local function Reset(card)
    card.title:Hide()
    card.note:Hide()
    card.text:Hide()
    card.hintLine:Hide()
    for _, list in ipairs({ card.cells, card.rows, card.bars, card.crests, card.places }) do
        for _, part in ipairs(list) do
            part:Hide()
        end
    end
    if card.names then
        card.names:Hide()
        card.groupLine:Hide()
    end
    if card.select then
        card.select:Hide()
    end
end

local function Title(card, spec)
    card.title:SetShown(spec.title ~= nil)
    card.title:SetText(spec.title or "")
    card.note:SetShown(spec.note ~= nil)
    card.note:SetText(spec.note or "")
end

---------------------------------------------------------------------------
-- Layouts, one per kind of card; each returns the card's height
---------------------------------------------------------------------------

-- Numbers two to a row from `top`, a wide one alone; returns where they end.
local function LayCells(card, stats, top, size, width)
    local column = (width - PAD * 2) / 2
    local rows, row = {}, nil
    for index, stat in ipairs(stats) do
        if stat.wide or not row or row.wide or #row == 2 then
            row = { wide = stat.wide }
            rows[#rows + 1] = row
        end
        row[#row + 1] = index
    end
    local y = top
    for _, each in ipairs(rows) do
        local height = 0
        local cellWidth = (each.wide and column * 2 or column) - 8
        for position, index in ipairs(each) do
            local stat, cell = stats[index], Cell(card, index)
            UI.SetFont(cell.value, size, "medium")
            cell.value:SetText(stat.value or "")
            cell.plus:SetShown(stat.plus ~= nil)
            cell.plus:SetText(stat.plus or "")
            cell.label:SetWidth(cellWidth)
            cell.label:SetText(stat.label or "")
            local cellHeight = cell.value:GetStringHeight() + 3 + cell.label:GetStringHeight()
            cell:SetSize(cellWidth, cellHeight)
            cell:ClearAllPoints()
            cell:SetPoint("TOPLEFT", card, "TOPLEFT", PAD + (position - 1) * column, -y)
            cell:Show()
            height = math.max(height, cellHeight)
        end
        y = y + height + 12
    end
    return y
end

local function SetRow(row, person, width, onSelect)
    row.key, row.onSelect = person.key, onSelect
    row.selected = person.selected and true or false
    row.fill:SetShown(row.selected)
    row.bar:SetShown(row.selected)
    row.hover:Hide()
    row:EnableMouse(onSelect ~= nil)
    row:EnableMouseMotion(true) -- Read-only rows can still explain clipped text.
    local classShown = UI.SetClass(row.class, person.class)
    row.avatar:SetShown(not classShown)
    row.initial:SetShown(not classShown)
    row.initial:SetText(person.initial or "?")
    row.name:SetText(person.name or "")
    row.line:SetShown(person.line ~= nil)
    row.line:SetText(person.line or "")
    row.level:SetShown(person.level ~= nil)
    row.level:SetText(person.level or "")
    local actions = person.actions or {}
    for slot, button in ipairs(row.actions) do
        local action = actions[slot]
        button:SetShown(action ~= nil)
        if action then
            button.icon:SetTexture(UI.media[action.icon])
            button.tip, button.give = action.tip, action.give
        end
    end
    -- The level on the right takes what it needs beside the name; the line
    -- below has the row's whole width, unless buttons stand there.
    local buttons = #actions > 0 and #actions * (UI.controlHeight + GAP) or 0
    local right = person.level and row.level:GetStringWidth() + GAP or 0
    local room = width - ROW_TEXT - PAD
    row.name:SetWidth(math.max(1, room - math.max(right, buttons)))
    row.line:SetWidth(math.max(1, room - buttons))
    local textHeight = row.name:GetStringHeight()
    if person.line and person.line ~= "" then
        textHeight = textHeight + UI.space.text + row.line:GetStringHeight()
    end
    local top = (ROW - textHeight) / 2
    row.name:SetPoint("TOPLEFT", ROW_TEXT, -top)
    row.level:SetPoint("TOPRIGHT", -PAD, -top)
    row:SetWidth(width)
end

local layouts = {}

function layouts.stats(card, spec, width)
    Title(card, spec)
    return LayCells(card, spec.stats or {}, BODY_TOP - 4, UI.fontSize.statistic, width)
end

-- The player's plan can put a heading beside the rows and supplies its own top divider.
function UI.LayPeopleRows(card, spec, width, y, left)
    left = left or 0
    for index, person in ipairs(spec.people or {}) do
        local row = Row(card, index)
        SetRow(row, person, width - left, spec.onSelect)
        row.divider:SetShown(index > 1)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", card, "TOPLEFT", left, -y)
        row:Show()
        y = y + ROW
    end
    for index = #(spec.people or {}) + 1, #card.rows do
        card.rows[index]:Hide()
    end
    return y
end

function layouts.people(card, spec, width)
    Title(card, spec)
    local y = UI.LayPeopleRows(card, spec, width, BODY_TOP - 4)
    if spec.hint then
        card.hintLine:ClearAllPoints()
        card.hintLine:SetPoint("TOPLEFT", card, "TOPLEFT", 0, -y)
        card.hintLine:SetPoint("TOPRIGHT", card, "TOPRIGHT", 0, -y)
        card.hintLine:Show()
        card.text:SetText(spec.hint)
        card.text:ClearAllPoints()
        card.text:SetPoint("TOPLEFT", card, "TOPLEFT", PAD, -(y + 10))
        card.text:Show()
        y = y + 10 + card.text:GetStringHeight() + 12
    end
    return y
end

function layouts.bars(card, spec, width)
    Title(card, spec)
    local y = BODY_TOP
    for index, each in ipairs(spec.bars or {}) do
        local bar = Bar(card, index)
        bar:SetWidth(width - PAD * 2)
        bar.label:SetText(each.label or "")
        bar.value:SetText(each.max and (each.value .. " / " .. each.max) or tostring(each.value or ""))
        bar.label:SetWidth(width - PAD * 2 - bar.value:GetStringWidth() - 8)
        local share = each.max and math.min(1, math.max(0, (each.value or 0) / each.max)) or 1
        bar.fill:SetShown(share > 0)
        bar.fill:SetWidth(math.max(1, (width - PAD * 2) * share))
        bar:ClearAllPoints()
        bar:SetPoint("TOPLEFT", card, "TOPLEFT", PAD, -y)
        bar:Show()
        y = y + BAR
    end
    return y + 4
end

-- A friend's stats: the person on top, their numbers below.
function layouts.brief(card, spec, width)
    local row = Row(card, 1)
    SetRow(row, spec, width, spec.onSelect)
    row.divider:Hide()
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", card, "TOPLEFT", 0, 0)
    row:Show()
    if spec.stats then
        return LayCells(card, spec.stats, ROW + 2, UI.fontSize.compactStatistic, width)
    end
    card.text:SetText(spec.empty or "")
    card.text:ClearAllPoints()
    card.text:SetPoint("TOPLEFT", card, "TOPLEFT", PAD, -(ROW + 2))
    card.text:Show()
    return ROW + 2 + card.text:GetStringHeight() + 14
end

-- A group that keeps coming together: their crests side by side, their
-- names in the book font, a line, and a sentence.
function layouts.group(card, spec, width)
    Title(card, spec)
    local y = BODY_TOP
    for index, person in ipairs(spec.people or {}) do
        local crest = card.crests[index]
        if not crest then
            crest = UI.Crest(card, CREST)
            card.crests[index] = crest
        end
        crest:SetPerson(person.name, person.class)
        crest:SetProgress(person.progress)
        crest:ClearAllPoints()
        crest:SetPoint("TOPLEFT", card, "TOPLEFT", PAD + (index - 1) * (CREST + CREST_GAP), -y)
        crest:Show()
    end
    if spec.people and #spec.people > 0 then
        y = y + CREST + 10
    end
    local names, line = GroupTexts(card)
    names:SetWidth(width - PAD * 2)
    names:SetText(spec.names or "")
    names:ClearAllPoints()
    names:SetPoint("TOPLEFT", card, "TOPLEFT", PAD, -y)
    names:Show()
    y = y + names:GetStringHeight() + 3
    line:SetWidth(width - PAD * 2)
    line:SetText(spec.line or "")
    line:ClearAllPoints()
    line:SetPoint("TOPLEFT", card, "TOPLEFT", PAD, -y)
    line:Show()
    y = y + line:GetStringHeight()
    if spec.text then
        card.text:SetText(spec.text)
        card.text:ClearAllPoints()
        card.text:SetPoint("TOPLEFT", card, "TOPLEFT", PAD, -(y + 10))
        card.text:Show()
        y = y + 10 + card.text:GetStringHeight()
    end
    return y + 14
end

-- Where the people are: one row per zone, the player's own first.
function layouts.places(card, spec, width)
    Title(card, spec)
    local y = BODY_TOP - 6
    for index, each in ipairs(spec.places or {}) do
        local place = Place(card, index)
        place:SetWidth(width - PAD * 2)
        place.divider:SetShown(index > 1)
        place.count:SetText(tostring(each.count or ""))
        place.line:SetText(each.line or "")
        UI.Ink(place.count, each.here and "accent" or "textDim")
        UI.Ink(place.name, each.here and "accent" or "text")
        UI.SetFont(place.name, UI.fontSize.body, each.here and "medium" or "regular")
        place.name:SetText(each.name or "")
        local room = width - PAD * 2 - math.ceil(UI.TextWidth(place.count)) - 10
        if each.line and each.line ~= "" then room = room - math.ceil(UI.TextWidth(place.line)) - 10 end
        place.name:SetWidth(math.max(1, room))
        place:SetHeight(math.max(PLACE, place.name:GetStringHeight() + 10))
        place:ClearAllPoints()
        place:SetPoint("TOPLEFT", card, "TOPLEFT", PAD, -y)
        place:Show()
        y = y + place:GetHeight()
    end
    if spec.more then
        card.text:SetText(spec.more)
        card.text:ClearAllPoints()
        card.text:SetPoint("TOPLEFT", card, "TOPLEFT", PAD, -(y + 4))
        card.text:Show()
        y = y + 4 + card.text:GetStringHeight()
    end
    return y + 10
end

-- A choice: the title, and a dropdown below it across the card.
function layouts.select(card, spec, width)
    Title(card, spec)
    local box = card.select
    if not box then
        box = CreateFrame("Button", nil, card)
        box.dropdown = UI.Dropdown(box, true)
        box.dropdown:TrackButton(box)
        box.dropdown:SetAllPoints(box)
        box:SetScript("OnClick", function(self)
            local current = card.spec
            UI.OpenMenu(self.dropdown, current.values, current.current, current.onSelect)
        end)
        card.select = box
    end
    local filtered = spec.reset and spec.current ~= nil
    if filtered and not box.reset then
        box.reset = UI.ResetFilter(box, function() card.spec.reset() end)
        box.reset:SetPoint("LEFT", box, "RIGHT", GAP, 0)
    end
    if box.reset then box.reset:SetShown(filtered or false) end
    box.dropdown:SetFiltered(filtered)
    box:SetSize(width - PAD * 2 - (filtered and UI.controlHeight + GAP or 0), UI.controlHeight)
    box:ClearAllPoints()
    box:SetPoint("TOPLEFT", card, "TOPLEFT", PAD, -BODY_TOP)
    box.dropdown.text:SetText(spec.text or "")
    box:Show()
    return BODY_TOP + 28 + 14
end

function layouts.note(card, spec)
    Title(card, spec)
    card.text:SetText(spec.text or "")
    card.text:ClearAllPoints()
    card.text:SetPoint("TOPLEFT", card, "TOPLEFT", PAD, -BODY_TOP + 4)
    card.text:Show()
    return BODY_TOP - 4 + card.text:GetStringHeight() + 14
end

---------------------------------------------------------------------------

function UI.Rail(parent, width)
    local rail = CreateFrame("Frame", nil, parent)
    rail:SetWidth(width)
    rail.width = width
    rail.cards = {}

    -- Lays the cards out and returns the height they take.
    function rail:SetCards(cards)
        local y = 0
        for index, spec in ipairs(cards) do
            local card = self.cards[index]
            if not card then
                card = CreateCard(self)
                self.cards[index] = card
            end
            Reset(card)
            card.spec = spec
            local height = math.floor(layouts[spec.kind](card, spec, self.width) + 0.5)
            card:SetHeight(height)
            local list = spec.kind == "people" or spec.kind == "places" or spec.kind == "bars"
            card.shape:Set(list and "none" or spec.selected and "chosen" or nil)
            card:ClearAllPoints()
            card:SetPoint("TOPLEFT", self, "TOPLEFT", 0, -y)
            card:Show()
            y = y + height + GAP
        end
        for index = #cards + 1, #self.cards do
            self.cards[index]:Hide()
        end
        self:SetHeight(math.max(1, y))
        return y
    end

    return rail
end
