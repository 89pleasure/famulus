-- The fellows' overview: the three closest as tiles, everyone else
-- in a list; a click opens the person's story, which shows their card beside
-- a book. UI/Window/Areas/Campfire.lua builds the model and places the parts.
--
--   local overview = UI.FellowOverview(content, cardParent, cardWidth)
--   local height = overview:SetModel(model, width)
--   overview:SetCard(person, actions) -- the card alone, beside a story
--
--   model = {
--       top = { person, ... },     -- at most three, the most time together first
--       rest = { person, ... },    -- the list, sorted by model.sort
--       more = <n>,                -- people beyond the list
--       sort = "last" | "time", sortValues = { { value, text }, ... },
--       onChoose(guid), onSort(value),
--       onWhisper(guid),           -- the speech bubble on tiles, rows and the card
--       onAlias(guid), onForget(guid), -- the card's buttons
--       onChronicle(who),          -- beside a story: their events in the chronicle
--   }
--   person = { guid, name, realName, classFile, levelClass, tier, progress,
--              nextText, timeText, hours, minutes, statsText, times, bosses,
--              together, lastText, lastShort, firstText, firstLevelText,
--              whisper,             -- the client can open a whisper to them
--              chronicle }          -- beside a story: their name in the chronicle, if it has entries
--
-- Frames are made as needed and used again; nothing runs per frame.

local _, ns = ...
local L = ns.L
local UI = ns.UI

local GAP = UI.space.card -- between tiles
local TILE_H = 222
local TITLE_H = 30 -- a section title and the space below it
local HEADS_H = 30 -- the list's column heads
local ROW_H = 54
local CARD_PAD = 20
local RANKS = { "I", "II", "III" }

local function Card(parent)
    local frame = CreateFrame("Button", nil, parent)
    frame.shape = UI.Surface(frame, "panel", { board = true })
    return frame
end

local function Centered(parent, size, token, weight)
    local text = UI.Text(parent, size, token, weight)
    text:SetJustifyH("CENTER")
    return text
end

---------------------------------------------------------------------------
-- Tiles
---------------------------------------------------------------------------

local function CreateTile(overview)
    local tile = Card(overview)
    tile:SetHeight(TILE_H)
    tile.numeral = UI.Text(tile, UI.fontSize.numeral, "textMuted")
    UI.SetDisplayFont(tile.numeral, UI.fontSize.numeral)
    tile.numeral:SetPoint("TOPLEFT", 16, -14)
    -- Opposite the rank: a whisper to them.
    tile.whisper = UI.IconButton(tile, "chat", function(self)
        overview.model.onWhisper(self:GetParent().guid)
    end, UI.controlHeight)
    tile.whisper:SetPoint("TOPRIGHT", -10, -9)
    tile.crest = UI.Crest(tile, 68)
    tile.crest:SetPoint("TOP", 0, -18)
    tile.name = Centered(tile, UI.fontSize.fellowName, "text")
    UI.SetDisplayFont(tile.name, UI.fontSize.fellowName)
    tile.name:SetPoint("TOP", tile.crest, "BOTTOM", 0, -10)
    tile.name:SetWordWrap(false)
    tile.sub = Centered(tile, UI.fontSize.caption, "textMuted")
    tile.sub:SetPoint("TOP", tile.name, "BOTTOM", 0, -5)
    tile.badge = UI.TierBadge(tile)
    tile.badge:SetPoint("TOP", tile.sub, "BOTTOM", 0, -9)
    tile.stats = Centered(tile, UI.fontSize.body, "textDim", "medium")
    tile.stats:SetPoint("TOP", tile.badge, "BOTTOM", 0, -10)
    -- The foot: in the group now, or when and where last.
    tile.footFrame = CreateFrame("Frame", nil, tile)
    tile.footFrame:SetPoint("BOTTOMLEFT")
    tile.footFrame:SetPoint("BOTTOMRIGHT")
    tile.footFrame:SetHeight(30)
    tile.footGround = UI.Rect(tile.footFrame, "sunken", { inset = 1 })
    tile.footText = Centered(tile.footFrame, UI.fontSize.caption, "textMuted", "medium")
    tile.footText:SetPoint("CENTER")
    tile.footText:SetJustifyV("MIDDLE")
    -- Under the mouse the tile lights up, like a clickable card in the book.
    tile.hover = UI.Rect(tile, "hover", { inset = 4, sublevel = 2 })
    tile.hover:Hide()
    tile:SetScript("OnEnter", function(self)
        self.hover:Fade(true)
    end)
    tile:SetScript("OnLeave", function(self)
        self.hover:Fade(false)
    end)
    tile:SetScript("OnClick", function(self)
        self.hover:Hide()
        overview.model.onChoose(self.guid)
    end)
    UI.OverflowTip(tile, tile.name)
    return tile
end

local function FillTile(tile, person, rank)
    tile.guid = person.guid
    for _, text in ipairs({ tile.name, tile.sub, tile.stats, tile.footText }) do
        text:SetWidth(tile:GetWidth() - 24)
    end
    tile.numeral:SetText(RANKS[rank])
    tile.crest:SetPerson(person.name, person.classFile)
    tile.crest:SetProgress(person.progress)
    tile.name:SetText(person.name)
    tile.sub:SetText(person.levelClass)
    tile.badge:SetTier(person.tier)
    tile.stats:SetText(person.statsText)
    tile.footText:SetText(person.lastText)
    UI.Ink(tile.footText, person.together and "accent" or "textMuted")
    tile.whisper:SetShown(person.whisper and true or false)
    tile.whisper.tip = L.ui_action_whisper
    if not tile:IsMouseOver() then
        tile.hover:Hide()
    end
end

-- A tile of the closest fellows on another frame, to look at only: the
-- picture of the fellows' settings (UI/Previews/Campfire.lua). Its width
-- is set before UI.FillFellowTile(tile, person, rank); person as in the
-- overview's model.
function UI.FellowTile(parent)
    local tile = CreateTile(parent)
    tile:EnableMouse(false)
    tile.whisper:EnableMouse(false)
    return tile
end

function UI.FillFellowTile(tile, person, rank)
    FillTile(tile, person, rank, false)
end
UI.FELLOW_TILE_H = TILE_H

---------------------------------------------------------------------------
-- List
---------------------------------------------------------------------------

local COLUMNS = { name = 0, bond = 0.46, time = 0.66, last = 0.82 } -- share of the width

local function CreateRow(overview)
    local row = CreateFrame("Button", nil, overview.list)
    row:SetHeight(ROW_H)
    row.hover = UI.Rect(row, "hover", { sublevel = 1 })
    row.hover:Hide()
    row.line = UI.RowDivider(row)
    row.crest = UI.Crest(row, 38)
    row.crest:SetPoint("LEFT", UI.space.card, 0)
    row.name = UI.Text(row, UI.fontSize.player, "text", "medium")
    row.name:SetWordWrap(false)
    row.sub = UI.Text(row, UI.fontSize.caption, "textMuted")
    row.sub:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -4)
    row.sub:SetWordWrap(false)
    row.badge = UI.TierBadge(row)
    row.time = UI.Text(row, UI.fontSize.metadata, "textDim", "medium")
    row.time:SetJustifyV("MIDDLE")
    row.last = UI.Text(row, UI.fontSize.metadata, "textMuted")
    row.last:SetJustifyV("MIDDLE")
    row.last:SetWordWrap(false)
    row.whisper = UI.IconButton(row, "chat", function(self)
        overview.model.onWhisper(self:GetParent().guid)
    end, UI.controlHeight)
    row.whisper:SetPoint("RIGHT", -UI.space.card, 0)
    row:SetScript("OnEnter", function(self)
        self.hover:Fade(true)
    end)
    row:SetScript("OnLeave", function(self)
        self.hover:Fade(false)
    end)
    row:SetScript("OnClick", function(self)
        overview.model.onChoose(self.guid)
    end)
    UI.OverflowTip(row, row.name, row.sub, row.last)
    return row
end

local function PlaceColumns(row, width)
    -- Name and line end before the bond column.
    row.name:SetWidth(width * COLUMNS.bond - 78)
    row.sub:SetWidth(width * COLUMNS.bond - 78)
    row.badge:ClearAllPoints()
    row.badge:SetPoint("LEFT", row, "LEFT", width * COLUMNS.bond, 0)
    row.time:ClearAllPoints()
    row.time:SetPoint("LEFT", row, "LEFT", width * COLUMNS.time, 0)
    row.last:ClearAllPoints()
    row.last:SetPoint("LEFT", row, "LEFT", width * COLUMNS.last, 0)
    -- The last column ends before the whisper button.
    row.last:SetWidth(width * (1 - COLUMNS.last) - 48)
end

local function FillRow(row, person, first)
    row.guid = person.guid
    row.crest:SetPerson(person.name, person.classFile)
    row.crest:SetProgress(person.progress)
    row.name:SetText(person.name)
    row.sub:SetText(person.realName and (person.realName .. "  ·  " .. person.levelClass) or person.levelClass)
    local textHeight = row.name:GetStringHeight() + UI.space.text + row.sub:GetStringHeight()
    row.name:SetPoint("TOPLEFT", row.crest, "RIGHT", UI.space.card, textHeight / 2)
    row.badge:SetTier(person.tier)
    row.time:SetText(person.timeText)
    row.last:SetText(person.lastShort)
    UI.Ink(row.last, person.together and "accent" or "textMuted")
    row.whisper:SetShown(person.whisper and true or false)
    row.whisper.tip = L.ui_action_whisper
    row.line:SetShown(not first)
end

---------------------------------------------------------------------------
-- The card of the chosen person
---------------------------------------------------------------------------

local STRIP_H = 62 -- the strip of numbers on the card
local STRIP_TOP = 11 -- from its top edge to the top of the numbers
-- Between the parts of the card: who, the bond, the numbers, when you met.
-- The card runs the full height; with this the parts fill it, and a two-line
-- "met" sentence still ends well above the buttons.
local SECTION_GAP = 32
-- The card's buttons, squares with an icon; the whisper a little larger.
local ICON_BUTTON, WHISPER_BUTTON = 34, 40

-- The time together with the digits large and "h" and "min" small beside
-- them, centred in the cell: "2 h 40 min". Under an hour only the minutes,
-- on the hour only the hours.
local function SetTime(cell, hours, minutes)
    local showHours, showMinutes = hours > 0, minutes > 0 or hours == 0
    cell.hours:SetShown(showHours)
    cell.hoursUnit:SetShown(showHours)
    cell.minutes:SetShown(showMinutes)
    cell.minutesUnit:SetShown(showMinutes)
    local parts = {}
    if showHours then
        parts[#parts + 1] = { cell.hours, cell.hoursUnit, tostring(hours), L.ui_unit_hours }
    end
    if showMinutes then
        parts[#parts + 1] = { cell.minutes, cell.minutesUnit, tostring(minutes), L.ui_unit_minutes }
    end
    local total = 0
    for index, part in ipairs(parts) do
        part[1]:SetText(part[3])
        part[2]:SetText(part[4])
        total = total + (index > 1 and 6 or 0) + part[1]:GetStringWidth() + 3 + part[2]:GetStringWidth()
    end
    local x = -total / 2
    for _, part in ipairs(parts) do
        local number, unit = part[1], part[2]
        number:ClearAllPoints()
        number:SetPoint("TOPLEFT", cell, "TOP", x, -STRIP_TOP)
        -- The unit sits on the number's baseline, near enough: the smaller
        -- type has the shorter descender.
        unit:ClearAllPoints()
        unit:SetPoint("BOTTOMLEFT", number, "BOTTOMRIGHT", 3, 2)
        x = x + number:GetStringWidth() + 3 + unit:GetStringWidth() + 6
    end
end

local function CreatePersonCard(overview, parent, width)
    local card = Card(parent)
    card:SetWidth(width)
    local inner = width - CARD_PAD * 2
    card.crest = UI.Crest(card, 88)
    card.crest:SetPoint("TOP", 0, -24)
    card.name = Centered(card, UI.fontSize.portraitName, "text")
    UI.SetDisplayFont(card.name, UI.fontSize.portraitName)
    card.name:SetPoint("TOP", card.crest, "BOTTOM", 0, -12)
    card.name:SetWidth(inner)
    card.name:SetWordWrap(false)
    card.sub = Centered(card, UI.fontSize.metadata, "textMuted")
    card.sub:SetPoint("TOP", card.name, "BOTTOM", 0, -6)
    card.sub:SetWidth(inner)
    card.sub:SetWordWrap(false)
    UI.OverflowTip(card, card.name, card.sub)
    card.status = Centered(card, UI.fontSize.metadata, "textMuted", "medium")
    card.status:SetPoint("TOP", card.sub, "BOTTOM", 0, -6)
    -- The bond: where you stand, the next tier, and how much time is left.
    card.bond = UI.TierBar(card, inner)
    card.bond:SetPoint("TOP", card.status, "BOTTOM", 0, -SECTION_GAP)
    card.remaining = Centered(card, UI.fontSize.caption, "textMuted")
    card.remaining:SetPoint("TOP", card.bond, "BOTTOM", 0, -8)

    -- Below it, the numbers in one sunken strip: the time takes half of it,
    -- times and bosses a quarter each. All three numbers are the same size;
    -- in the time, "h" and "min" stand small beside the digits.
    card.strip = CreateFrame("Frame", nil, card)
    card.strip:SetSize(inner, STRIP_H)
    card.strip:SetPoint("TOP", card.remaining, "BOTTOM", 0, -SECTION_GAP)
    UI.Card(card.strip, "sunken", "divider")
    card.cells = {}
    local shares = { 0.5, 0.25, 0.25 }
    local x = 0
    for index, share in ipairs(shares) do
        local cell = CreateFrame("Frame", nil, card.strip)
        cell:SetSize(inner * share, STRIP_H)
        cell:SetPoint("TOPLEFT", x, 0)
        if index > 1 then
            local line = UI.VLine(cell, "divider")
            line:SetPoint("TOPLEFT", 0, -8)
            line:SetPoint("BOTTOMLEFT", 0, 8)
        end
        cell.label = Centered(cell, UI.fontSize.caption, "textMuted")
        cell.label:SetPoint("BOTTOM", 0, 10)
        if index == 1 then
            cell.hours = UI.Text(cell, UI.fontSize.statistic, "text", "medium")
            cell.hoursUnit = UI.Text(cell, UI.fontSize.caption, "textMuted")
            cell.minutes = UI.Text(cell, UI.fontSize.statistic, "text", "medium")
            cell.minutesUnit = UI.Text(cell, UI.fontSize.caption, "textMuted")
        else
            cell.value = Centered(cell, UI.fontSize.statistic, "text", "medium")
            cell.value:SetPoint("TOP", 0, -STRIP_TOP)
        end
        card.cells[index] = cell
        x = x + inner * share
    end

    -- When you met; when you were last together says the status below the name.
    card.first = Centered(card, UI.fontSize.body, "textDim")
    card.first:SetPoint("TOP", card.strip, "BOTTOM", 0, -SECTION_GAP)
    card.first:SetWidth(inner)
    card.first:SetSpacing(3)
    -- The player's level then, on a line of its own so the sentence above does not break.
    card.firstLevel = Centered(card, UI.fontSize.caption, "textMuted")
    card.firstLevel:SetPoint("TOP", card.first, "BOTTOM", 0, -4)

    -- The buttons are icons in one row; the tooltip names them.
    card.whisper = UI.Button(card, function()
        overview.actions.onWhisper(card.guid)
    end, "primary", "chat")
    -- Their own events, if the chronicle has any: that book is the chronicle's.
    card.chronicle = UI.Button(card, function()
        overview.actions.onChronicle(card.chronicleWho)
    end, "secondary", "flag")
    card.alias = UI.Button(card, function()
        overview.actions.onAlias(card.guid)
    end, "secondary", "tag")
    card.forget = UI.Button(card, function()
        overview.actions.onForget(card.guid)
    end, "secondary", "trash")
    card.forget:SetTone("danger")
    card.whisper:SetIconOnly(WHISPER_BUTTON, 18)
    for _, button in ipairs({ card.chronicle, card.alias, card.forget }) do
        button:SetIconOnly(ICON_BUTTON)
    end
    return card
end

local BUTTON_GAP = UI.space.action
local BUTTON_MID = 36 -- the middle line of the card's buttons, above its foot

-- The buttons that are shown, side by side on the middle line, from x on:
-- rightwards (step 1) or leftwards (step -1).
local function ButtonLine(card, buttons, x, step)
    for _, button in ipairs(buttons) do
        if button:IsShown() then
            button:ClearAllPoints()
            button:SetPoint(step > 0 and "LEFT" or "RIGHT", card, "BOTTOM", x, BUTTON_MID)
            x = x + step * (button:GetWidth() + BUTTON_GAP)
        end
    end
end

-- One row at the foot. The whisper stands on the card's middle axis, like
-- everything above it: the alias to its left (and the chronicle, if there is
-- one, beyond it), forget to its right. Without it the rest is centred.
local function PlaceButtons(card)
    if card.whisper:IsShown() then
        local half = card.whisper:GetWidth() / 2 + BUTTON_GAP
        card.whisper:ClearAllPoints()
        card.whisper:SetPoint("CENTER", card, "BOTTOM", 0, BUTTON_MID)
        ButtonLine(card, { card.alias, card.chronicle }, -half, -1)
        ButtonLine(card, { card.forget }, half, 1)
        return
    end
    local buttons, width = { card.chronicle, card.alias, card.forget }, -BUTTON_GAP
    for _, button in ipairs(buttons) do
        if button:IsShown() then
            width = width + button:GetWidth() + BUTTON_GAP
        end
    end
    ButtonLine(card, buttons, -width / 2, 1)
end

local function FillPersonCard(card, person)
    card.guid = person.guid
    card.crest:SetPerson(person.name, person.classFile)
    card.crest:SetProgress(person.progress)
    card.name:SetText(person.name)
    card.sub:SetText(person.realName and (person.realName .. "  ·  " .. person.levelClass) or person.levelClass)
    card.status:SetText(person.lastText)
    UI.Ink(card.status, person.together and "accent" or "textMuted")
    card.bond:SetTier(person.tier, person.progress)
    card.remaining:SetText(person.nextText or "")
    local time, times, bosses = card.cells[1], card.cells[2], card.cells[3]
    SetTime(time, person.hours, person.minutes)
    time.label:SetText(L.ui_fellow_col_time)
    times.value:SetText(tostring(person.times))
    times.label:SetText(L.ui_fellow_stat_times)
    bosses.value:SetText(tostring(person.bosses))
    bosses.label:SetText(L.ui_fellow_stat_bosses)
    card.first:SetText(person.firstText or "")
    card.firstLevel:SetText(person.firstLevelText or "")

    card.whisper:SetLabel(L.ui_action_whisper)
    card.alias:SetLabel(L.ui_fellow_alias)
    card.chronicle:SetLabel(L.ui_fellow_chronicle)
    card.forget:SetLabel(L.ui_fellow_forget)
    card.whisper:SetShown(person.whisper and true or false)
    card.chronicleWho = person.chronicle or nil
    card.chronicle:SetShown(card.chronicleWho ~= nil)
    PlaceButtons(card)
end

---------------------------------------------------------------------------
-- The whole overview
---------------------------------------------------------------------------

function UI.FellowOverview(parent, cardParent, cardWidth)
    local overview = CreateFrame("Frame", nil, parent)
    overview.tiles, overview.rows = {}, {}

    overview.closest = UI.Text(overview, UI.fontSize.metadata, "listHeading", "medium")
    overview.closest:SetPoint("TOPLEFT", 2, -2)

    overview.others = UI.Text(overview, UI.fontSize.metadata, "listHeading", "medium")
    overview.sort = CreateFrame("Button", nil, overview)
    overview.sort:SetSize(210, UI.controlHeight)
    overview.sortBox = UI.Dropdown(overview.sort)
    overview.sortBox:TrackButton(overview.sort)
    overview.sortBox:SetAllPoints(overview.sort)
    overview.sort:SetScript("OnClick", function(self)
        local model = overview.model
        UI.OpenMenu(overview.sortBox, model.sortValues, model.sort, model.onSort)
    end)

    overview.list = CreateFrame("Frame", nil, overview)
    overview.heads = {}
    for _, key in ipairs({ "name", "bond", "time", "last" }) do
        local head = UI.Text(overview.list, UI.fontSize.badge, "listHeading", "medium")
        head.key = key
        overview.heads[#overview.heads + 1] = head
    end
    overview.more = UI.Text(overview.list, UI.fontSize.metadata, "textMuted")

    overview.card = CreatePersonCard(overview, cardParent, cardWidth)
    overview.card:Hide()

    -- Lays everything out for the model; returns the height of the left column.
    function overview:SetCard(person, actions)
        self.actions = actions
        FillPersonCard(self.card, person)
    end

    function overview:SetModel(model, width)
        self.model, self.actions = model, model
        self:SetWidth(width)

        self.closest:SetText(L.ui_fellow_closest)
        local tileWidth = (width - GAP * 2) / 3
        for index = 1, 3 do
            local person = model.top[index]
            local tile = self.tiles[index]
            if person then
                tile = tile or CreateTile(self)
                self.tiles[index] = tile
                tile:SetWidth(tileWidth)
                tile:ClearAllPoints()
                tile:SetPoint("TOPLEFT", self, "TOPLEFT", (index - 1) * (tileWidth + GAP), -TITLE_H)
                FillTile(tile, person, index)
                tile:Show()
            elseif tile then
                tile:Hide()
            end
        end
        local y = TITLE_H + TILE_H + 26

        local hasList = #model.rest > 0
        self.others:SetShown(hasList)
        self.sort:SetShown(hasList)
        self.list:SetShown(hasList)
        for index = #model.rest + 1, #self.rows do
            self.rows[index]:Hide()
        end
        if not hasList then
            self:SetHeight(y - 26)
            return y - 26
        end

        self.others:SetText(L.ui_fellow_others:format(#model.rest + model.more))
        self.others:ClearAllPoints()
        self.others:SetPoint("LEFT", self, "TOPLEFT", 2, -(y + 14))
        self.sort:ClearAllPoints()
        self.sort:SetPoint("RIGHT", self, "TOPRIGHT", 0, -(y + 14))
        for _, entry in ipairs(model.sortValues) do
            if entry.value == model.sort then
                self.sortBox.text:SetText(entry.text)
            end
        end
        y = y + 28 + 10

        local list = self.list
        list:SetWidth(width)
        list:ClearAllPoints()
        list:SetPoint("TOPLEFT", self, "TOPLEFT", 0, -y)
        for _, head in ipairs(self.heads) do
            head:SetText(ns.Upper(L["ui_fellow_col_" .. head.key]))
            head:ClearAllPoints()
            head:SetPoint("TOPLEFT", list, "TOPLEFT", head.key == "name" and 16 or width * COLUMNS[head.key], -12)
        end
        local rowY = HEADS_H
        for index, person in ipairs(model.rest) do
            local row = self.rows[index] or CreateRow(self)
            self.rows[index] = row
            row:SetWidth(width)
            PlaceColumns(row, width)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -rowY)
            FillRow(row, person, index == 1)
            row:Show()
            rowY = rowY + ROW_H
        end
        self.more:SetShown(model.more > 0)
        if model.more > 0 then
            self.more:SetText(ns.Plural("ui_fellow_more", model.more):format(model.more) .. "  ·  " .. L.ui_fellow_more_desc)
            self.more:ClearAllPoints()
            self.more:SetPoint("TOPLEFT", list, "TOPLEFT", 16, -(rowY + 10))
            rowY = rowY + 36
        end
        list:SetHeight(rowY + 6)
        -- Without a height the client cannot place the tiles and the list.
        self:SetHeight(y + rowY + 6)
        return y + rowY + 6
    end

    return overview
end

---------------------------------------------------------------------------
-- Nearby: friends and guild who are online, in sections ("Here in Tanaris",
-- "Similar level", "Also online", "Out of reach"), each a list. UI/Window/Areas/Nearby.lua builds
-- the model.
--
--   local list = UI.NearbyList(parent)
--   local height = list:SetModel(model, width)
--
--   model = {
--       sections = { { title = "Here in Tanaris", note = "4", more = "2 more" or nil,
--                      people = { person, ... } }, ... },
--       view = "rows" | "tiles", -- a list of rows or tiles as on "Fellows"; two
--       onView(view),            -- buttons at the top right switch it
--       onChoose(person),  -- a click on a fellow's row
--       onWhisper(person), -- the button at the row's end
--       onInterest(person), -- the button before it, for someone up for something
--   }
--   person = { name, label (the alias, else the name), sub, class, progress,
--              ready (sub is what they are up for, in the accent),
--              interest = { lit } or nil (the player would come along),
--              tier or nil, level, diff, place, here, out (drawn faint),
--              guid (a fellow's) or nil,
--              famulus = { tip, off (greyed: no answer) } or nil (unknown) }
---------------------------------------------------------------------------

local NEAR_ROW = 52
local NEAR_TEXT_GAP = UI.space.text
local NEAR_LEVEL = 0.46 -- align the level across all rows
local SECTION_SPACE = UI.space.section -- between two sections
local NEAR_LOGO = 16 -- the logo before the whisper: who shares with Famulus
local NEAR_LOGO_OFF = 0.35 -- the logo of someone who does not

local function CreateNearRow(list)
    local row = CreateFrame("Button", nil, list)
    -- Above the sections' cards, whichever was made first.
    row:SetFrameLevel(list:GetFrameLevel() + 3)
    row:SetHeight(NEAR_ROW)
    row.hover = UI.Rect(row, "hover", { sublevel = 1 })
    row.hover:Hide()
    row.line = UI.RowDivider(row)
    row.crest = UI.Crest(row, 36)
    row.crest:SetPoint("LEFT", UI.space.card, 0)
    row.name = UI.Text(row, UI.fontSize.player, "text", "medium")
    row.name:SetWordWrap(false)
    row.sub = UI.Text(row, UI.fontSize.caption, "textMuted")
    row.sub:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -NEAR_TEXT_GAP)
    row.sub:SetMaxLines(2)
    row.level = UI.Text(row, UI.fontSize.metadata, "textDim", "medium")
    row.level:SetJustifyV("MIDDLE")
    row.diff = UI.Text(row, UI.fontSize.caption, "textMuted")
    row.diff:SetPoint("LEFT", row.level, "RIGHT", 5, 0)
    row.place = UI.Text(row, UI.fontSize.metadata, "textMuted")
    row.place:SetJustifyV("MIDDLE")
    row.place:SetMaxLines(2)
    row.badge = UI.TierBadge(row)
    row.whisper = UI.IconButton(row, "chat", function(self)
        list.model.onWhisper(self:GetParent().person)
    end, UI.controlHeight)
    row.whisper:SetPoint("RIGHT", -UI.space.card, 0)
    -- A frame, not a texture: it explains itself under the mouse.
    row.famulus = CreateFrame("Frame", nil, row)
    row.famulus:SetSize(NEAR_LOGO, NEAR_LOGO)
    row.famulus:SetPoint("RIGHT", row.whisper, "LEFT", -8, 0)
    row.famulus.logo = row.famulus:CreateTexture(nil, "ARTWORK")
    row.famulus.logo:SetTexture(UI.media.logo)
    row.famulus.logo:SetAllPoints()
    row.famulus:SetScript("OnEnter", function(self)
        UI.ShowTip(self)
    end)
    row.famulus:SetScript("OnLeave", UI.HideTip)
    -- Up for something: the player would come along (in the logo's place;
    -- whoever is ready uses Famulus). Lit once said.
    row.interest = UI.IconButton(row, "wave", function(self)
        local person = self:GetParent().person
        if person and person.interest and not person.interest.lit then
            list.model.onInterest(person)
        end
    end, UI.controlHeight)
    row.interest:SetPoint("RIGHT", row.whisper, "LEFT", -UI.space.action, 0)
    row.interest:HookScript("OnLeave", function(self)
        if self.lit then
            UI.Tint(self.icon, "accent")
        end
    end)
    row:SetScript("OnEnter", function(self)
        self.hover:Fade(true)
    end)
    row:SetScript("OnLeave", function(self)
        self.hover:Fade(false)
    end)
    row:SetScript("OnClick", function(self)
        if self.person and self.person.guid then
            self.hover:Hide()
            list.model.onChoose(self.person)
        end
    end)
    UI.OverflowTip(row, row.name, row.sub, row.place)
    return row
end

local function FillNearRow(row, person, first, width)
    row.person = person
    row:SetWidth(width)
    row:SetAlpha(person.out and UI.disabledAlpha or 1)
    row.crest:SetPerson(person.name, person.class)
    row.crest:SetProgress(person.progress or 0)
    local levelX = math.floor(width * NEAR_LEVEL)
    local textWidth = levelX - row.crest:GetWidth() - 3 * UI.space.card
    row.name:SetWidth(textWidth)
    row.sub:SetWidth(textWidth)
    row.name:SetText(person.label or person.name)
    row.sub:SetText(person.sub or "")
    local textHeight = row.name:GetStringHeight()
    if person.sub and person.sub ~= "" then
        textHeight = textHeight + NEAR_TEXT_GAP + row.sub:GetStringHeight()
    end
    row.name:ClearAllPoints()
    row.name:SetPoint("TOPLEFT", row.crest, "RIGHT", 12, textHeight / 2)
    UI.Ink(row.sub, person.ready and "accent" or "textMuted")
    local interest = person.interest
    row.interest:SetShown(interest ~= nil)
    if interest then
        row.interest.lit = interest.lit == true
        row.interest.tip = interest.lit and L.ui_ready_interested or L.ui_ready_interest
        row.interest.ground:Set(interest.lit and "chosen" or nil)
        UI.Tint(row.interest.icon, interest.lit and "accent" or "textMuted")
    end
    local famulus = person.famulus
    row.famulus:SetShown(famulus ~= nil)
    if famulus then
        row.famulus.tip = famulus.tip
        row.famulus.logo:SetDesaturated(famulus.off == true)
        row.famulus.logo:SetAlpha(famulus.off and NEAR_LOGO_OFF or 1)
    end
    row.level:SetText(person.level or "")
    row.level:ClearAllPoints()
    row.level:SetPoint("LEFT", row, "LEFT", levelX, 0)
    row.diff:SetText(person.diff or "")
    row.place:SetText(person.place or "")
    UI.Ink(row.place, person.here and "accent" or "textMuted")
    -- Reserve only the controls that are visible. Localized badges size
    -- themselves, so the zone can use all the remaining width.
    local right = width - UI.space.card - row.whisper:GetWidth() - UI.space.action
    if interest then
        right = right - row.interest:GetWidth() - UI.space.action
    elseif famulus then
        right = right - NEAR_LOGO - UI.space.action
    end
    row.badge:SetShown(person.tier ~= nil)
    if person.tier then
        row.badge:SetTier(person.tier)
        row.badge:ClearAllPoints()
        row.badge:SetPoint("RIGHT", row, "LEFT", right, 0)
        right = right - row.badge:GetWidth() - UI.space.action
    end
    local placeX = levelX + math.max(56, math.ceil(UI.TextWidth(row.level) + UI.TextWidth(row.diff)) + 15)
    row.place:SetWidth(math.max(1, right - placeX))
    row.place:ClearAllPoints()
    row.place:SetPoint("LEFT", row, "LEFT", placeX, 0)
    row:SetHeight(math.max(NEAR_ROW, textHeight + 10, row.place:GetStringHeight() + 10))
    row.whisper.tip = L.ui_action_whisper
    row.line:SetShown(not first)
    if not row:IsMouseOver() then
        row.hover:Hide()
    end
end

-- A person as a tile, built like a tile of the closest fellows: the crest
-- with the bond's ring, name, class and from where (or what they are up
-- for), the bond, the level and the zone, and at the foot
-- the buttons side by side, centred together: the hand to come along and the
-- whisper. The logo stands in the top corner.
local NEAR_TILE_H = 246
local NEAR_FOOT = 48
local NEAR_BUTTON, NEAR_BUTTON_GAP = 30, UI.space.action
local NEAR_TILES = 3 -- tiles in a line

local function CreateNearTile(list)
    local tile = Card(list)
    tile:SetFrameLevel(list:GetFrameLevel() + 3)
    tile:SetHeight(NEAR_TILE_H)
    tile.footFrame = CreateFrame("Frame", nil, tile)
    tile.footFrame:SetPoint("BOTTOMLEFT")
    tile.footFrame:SetPoint("BOTTOMRIGHT")
    tile.footFrame:SetHeight(NEAR_FOOT)
    tile.footGround = UI.Rect(tile.footFrame, "sunken", { inset = 1 })
    tile.whisper = UI.IconButton(tile.footFrame, "chat", function()
        list.model.onWhisper(tile.person)
    end, NEAR_BUTTON)
    tile.interest = UI.IconButton(tile.footFrame, "wave", function()
        local person = tile.person
        if person and person.interest and not person.interest.lit then
            list.model.onInterest(person)
        end
    end, NEAR_BUTTON)
    tile.interest:HookScript("OnLeave", function(self)
        if self.lit then
            UI.Tint(self.icon, "accent")
        end
    end)
    tile.famulus = CreateFrame("Frame", nil, tile)
    tile.famulus:SetSize(NEAR_LOGO, NEAR_LOGO)
    tile.famulus:SetPoint("TOPRIGHT", -14, -14)
    tile.famulus.logo = tile.famulus:CreateTexture(nil, "ARTWORK")
    tile.famulus.logo:SetTexture(UI.media.logo)
    tile.famulus.logo:SetAllPoints()
    tile.famulus:SetScript("OnEnter", function(self)
        UI.ShowTip(self)
    end)
    tile.famulus:SetScript("OnLeave", UI.HideTip)
    tile.crest = UI.Crest(tile, 56)
    tile.crest:SetPoint("TOP", 0, -18)
    tile.name = Centered(tile, UI.fontSize.featuredTitle, "text", "medium")
    tile.name:SetPoint("TOP", tile.crest, "BOTTOM", 0, -10)
    tile.name:SetWordWrap(false)
    tile.sub = Centered(tile, UI.fontSize.caption, "textMuted")
    tile.sub:SetPoint("TOP", tile.name, "BOTTOM", 0, -5)
    tile.sub:SetWordWrap(false)
    tile.badge = UI.TierBadge(tile)
    tile.level = Centered(tile, UI.fontSize.metadata, "textDim", "medium")
    tile.place = Centered(tile, UI.fontSize.caption, "textMuted", "medium")
    tile.place:SetPoint("TOP", tile.level, "BOTTOM", 0, -4)
    tile.place:SetWordWrap(false)
    tile.hover = UI.Rect(tile, "hover", { inset = 4, sublevel = 2 })
    tile.hover:Hide()
    tile:SetScript("OnEnter", function(self)
        if self.person and self.person.guid then
            self.hover:Fade(true)
        end
    end)
    tile:SetScript("OnLeave", function(self)
        self.hover:Fade(false)
    end)
    tile:SetScript("OnClick", function(self)
        if self.person and self.person.guid then
            self.hover:Hide()
            list.model.onChoose(self.person)
        end
    end)
    UI.OverflowTip(tile, tile.name, tile.sub, tile.place)
    return tile
end

local function FillNearTile(tile, person, width)
    tile.person = person
    tile:SetWidth(width)
    tile:SetAlpha(person.out and UI.disabledAlpha or 1)
    for _, text in ipairs({ tile.name, tile.sub, tile.level, tile.place }) do
        text:SetWidth(width - 24)
    end
    tile.crest:SetPerson(person.name, person.class)
    tile.crest:SetProgress(person.progress or 0)
    tile.name:SetText(person.label or person.name)
    tile.sub:SetText(person.sub or "")
    UI.Ink(tile.sub, person.ready and "accent" or "textMuted")
    local above = tile.sub
    tile.badge:SetShown(person.tier ~= nil)
    if person.tier then
        tile.badge:SetTier(person.tier)
        tile.badge:ClearAllPoints()
        tile.badge:SetPoint("TOP", above, "BOTTOM", 0, -8)
        above = tile.badge
    end
    tile.level:ClearAllPoints()
    tile.level:SetPoint("TOP", above, "BOTTOM", 0, person.tier and -8 or -10)
    local level = person.level ~= "" and person.level and L.c_p_level:format(person.level) or ""
    tile.level:SetText(person.diff and (level .. "  " .. person.diff) or level)
    tile.place:SetText(person.place or "")
    UI.Ink(tile.place, person.here and "accent" or "textMuted")
    local interest = person.interest
    tile.interest:SetShown(interest ~= nil)
    if interest then
        tile.interest.lit = interest.lit == true
        tile.interest.tip = interest.lit and L.ui_ready_interested or L.ui_ready_interest
        tile.interest.ground:Set(interest.lit and "chosen" or nil)
        UI.Tint(tile.interest.icon, interest.lit and "accent" or "textMuted")
    end
    local famulus = person.famulus
    tile.famulus:SetShown(famulus ~= nil and interest == nil)
    if famulus then
        tile.famulus.tip = famulus.tip
        tile.famulus.logo:SetDesaturated(famulus.off == true)
        tile.famulus.logo:SetAlpha(famulus.off and NEAR_LOGO_OFF or 1)
    end
    tile.whisper.tip = L.ui_action_whisper
    -- The shown buttons as one group in the foot's middle.
    local half = interest and (NEAR_BUTTON + NEAR_BUTTON_GAP) / 2 or 0
    tile.interest:ClearAllPoints()
    tile.interest:SetPoint("CENTER", tile.footFrame, "CENTER", -half, 0)
    tile.whisper:ClearAllPoints()
    tile.whisper:SetPoint("CENTER", tile.footFrame, "CENTER", half, 0)
    if not tile:IsMouseOver() then
        tile.hover:Hide()
    end
end

function UI.NearbyList(parent)
    local list = CreateFrame("Frame", nil, parent)
    list.sections, list.rows, list.tiles = {}, {}, {}

    -- The view, at the top right beside the first section's title: rows or tiles.
    list.views = {}
    for index, view in ipairs({ "rows", "tiles" }) do
        local button = UI.IconButton(list, view == "rows" and "menu" or "tiles", function()
            if list.model and list.model.onView and list.model.view ~= view then
                list.model.onView(view)
            end
        end, UI.controlHeight)
        button:SetFrameLevel(list:GetFrameLevel() + 3)
        button:SetPoint("TOPRIGHT", list, "TOPRIGHT", -(2 - index) * (UI.controlHeight + UI.space.action), 0) -- not above: the scroll frame clips the top edge
        button.view = view
        button:HookScript("OnLeave", function(self)
            if self.lit then
                UI.Tint(self.icon, "accent")
            end
        end)
        list.views[index] = button
    end

    function list:SetModel(model, width)
        self.model = model
        self:SetWidth(width)
        local tiles = model.view == "tiles"
        for _, button in ipairs(self.views) do
            button:SetShown(model.onView ~= nil)
            button.lit = button.view == (tiles and "tiles" or "rows")
            button.tip = L["ui_view_" .. button.view]
            button.ground:Set(button.lit and "chosen" or nil)
            UI.Tint(button.icon, button.lit and "accent" or "textMuted")
        end
        local tileWidth = math.floor((width - (NEAR_TILES - 1) * GAP) / NEAR_TILES)
        local y, used, usedTiles = 0, 0, 0
        for index, section in ipairs(model.sections) do
            local part = self.sections[index]
            if not part then
                part = {}
                part.title = UI.Text(self, UI.fontSize.cardTitle, "listHeading", "medium")
                part.card = CreateFrame("Frame", nil, self)
                part.card:SetFrameLevel(self:GetFrameLevel() + 1)
                part.card:EnableMouse(false)
                part.more = UI.Text(part.card, UI.fontSize.metadata, "textMuted")
                self.sections[index] = part
            end
            part.title:SetText(section.note and (section.title .. "  ·  " .. section.note) or section.title)
            part.title:ClearAllPoints()
            local views = index == 1 and model.onView
            local reserved = views and 2 * (UI.controlHeight + UI.space.action) or 0
            part.title:SetWidth(width - reserved)
            local textHeight = part.title:GetStringHeight()
            local band = views and math.max(textHeight, UI.controlHeight) or textHeight
            part.title:SetPoint("TOPLEFT", self, "TOPLEFT", 0, -y - (band - textHeight) / 2)
            part.title:Show()
            y = y + band + UI.space.action
            if tiles then
                -- Tiles stand on the content's ground, three in a line.
                part.card:Hide()
                for position, person in ipairs(section.people) do
                    usedTiles = usedTiles + 1
                    local tile = self.tiles[usedTiles] or CreateNearTile(self)
                    self.tiles[usedTiles] = tile
                    FillNearTile(tile, person, tileWidth)
                    local column, line = (position - 1) % NEAR_TILES, math.floor((position - 1) / NEAR_TILES)
                    tile:ClearAllPoints()
                    tile:SetPoint("TOPLEFT", self, "TOPLEFT", column * (tileWidth + GAP), -(y + line * (NEAR_TILE_H + GAP)))
                    tile:Show()
                end
                local lines = math.ceil(#section.people / NEAR_TILES)
                local height = lines * NEAR_TILE_H + math.max(0, lines - 1) * GAP
                part.more:SetShown(section.more ~= nil)
                if section.more then
                    part.more:SetText(section.more)
                    part.more:ClearAllPoints()
                    part.more:SetPoint("TOPLEFT", self, "TOPLEFT", 2, -(y + height + 10))
                    height = height + 30
                end
                y = y + height + SECTION_SPACE
            else
                part.card:SetWidth(width)
                part.card:ClearAllPoints()
                part.card:SetPoint("TOPLEFT", self, "TOPLEFT", 0, -y)
                part.card:Show()
                local rowY = 4
                for position, person in ipairs(section.people) do
                    used = used + 1
                    local row = self.rows[used] or CreateNearRow(self)
                    self.rows[used] = row
                    FillNearRow(row, person, position == 1, width)
                    row:ClearAllPoints()
                    row:SetPoint("TOPLEFT", self, "TOPLEFT", 0, -(y + rowY))
                    row:Show()
                    rowY = rowY + row:GetHeight()
                end
                part.more:SetShown(section.more ~= nil)
                if section.more then
                    part.more:SetText(section.more)
                    part.more:ClearAllPoints()
                    part.more:SetPoint("TOPLEFT", part.card, "TOPLEFT", 16, -(rowY + 8))
                    rowY = rowY + 32
                end
                part.card:SetHeight(rowY + 4)
                y = y + rowY + 4 + SECTION_SPACE
            end
        end
        for index = #model.sections + 1, #self.sections do
            self.sections[index].title:Hide()
            self.sections[index].card:Hide()
        end
        for index = used + 1, #self.rows do
            self.rows[index]:Hide()
        end
        for index = usedTiles + 1, #self.tiles do
            self.tiles[index]:Hide()
        end
        local height = math.max(1, y - SECTION_SPACE)
        self:SetHeight(height)
        return height
    end

    return list
end

---------------------------------------------------------------------------
-- What a card of the fellows' books holds (UI/Book/Layout.lua): a
-- picture or a person's crest, the text, the people of a group as plates,
-- and a sunken strip below that says, in the accent, what the event adds.
--
--   story = {
--       content = UI.FellowCard,
--       kind, texture, icon, number, ...  -- the picture (UI.SetBookPicture)
--       noPicture = true,           -- the text takes the card's whole width
--       crest = { name = "Mira Stormfeather", class = "MAGE", progress = 0.4 },
--                                   -- a person's crest instead of the picture
--       big = true,                 -- a milestone: larger text, more room
--       title = "On the road in Uldaman", detail = "20:00 to 22:40" or nil,
--       when = "21:14",             -- optional: closes the detail line
--       people = { { name = "Mira", class = "MAGE", note = "until 22:40" or nil } },
--       foot = "Again with Mira and Borin",
--   }
---------------------------------------------------------------------------

local PICTURE = 54
local STRIP = 30 -- the sunken strip below
local PERSON_H, PERSON_ICON, PERSON_GAP = 22, 16, 4 -- a person's plate

-- The people as plates (class icon, else the initial, the name and a
-- note), row after row within `width`. Notes each plate's place (plate.x,
-- plate.y) and returns the height they take.
local function LayPeople(part, people, width)
    local list = people or {}
    local x, y = 0, 0
    for index, each in ipairs(list) do
        local plate = part.people[index]
        if not plate then
            plate = CreateFrame("Frame", nil, part)
            plate:SetHeight(PERSON_H)
            UI.Card(plate, "field", "fieldBorder")
            plate.disc = UI.Icon(plate, "circle", PERSON_ICON, "chip")
            plate.disc:SetPoint("LEFT", 3, 0)
            plate.initial = UI.Text(plate, UI.fontSize.initial, "textDim", "medium")
            plate.initial:SetPoint("CENTER", plate.disc, "CENTER")
            plate.initial:SetJustifyH("CENTER")
            plate.initial:SetJustifyV("MIDDLE")
            plate.class = UI.ClassIcon(plate, PERSON_ICON)
            plate.class:SetPoint("CENTER", plate.disc, "CENTER")
            plate.name = UI.Text(plate, UI.fontSize.caption, "textDim", "medium")
            plate.name:SetPoint("LEFT", plate.disc, "RIGHT", 5, 0)
            plate.name:SetWordWrap(false)
            plate.note = UI.Text(plate, UI.fontSize.caption, "textMuted")
            plate.note:SetPoint("LEFT", plate.name, "RIGHT", 5, 0)
            plate.note:SetWordWrap(false)
            plate:EnableMouseMotion(true)
            UI.OverflowTip(plate, plate.name, plate.note)
            part.people[index] = plate
        end
        local classShown = UI.SetClass(plate.class, each.class)
        plate.disc:SetShown(not classShown)
        plate.initial:SetShown(not classShown)
        plate.initial:SetText(UI.Initial(each.name))
        plate.note:SetShown(each.note ~= nil)
        plate.note:SetText(each.note or "")
        local noteWidth = each.note and 5 + plate.note:GetStringWidth() or 0
        local room = width - 3 - PERSON_ICON - 5 - noteWidth - 9
        -- A reused plate still has its last name's width, and the client
        -- measures a text no wider than its string is: free it first.
        plate.name:SetWidth(0)
        plate.name:SetText(each.name or "")
        plate.name:SetWidth(math.max(1, math.min(UI.TextWidth(plate.name) + 1, room)))
        local plateWidth = math.floor(3 + PERSON_ICON + 5 + plate.name:GetWidth() + noteWidth + 9 + 0.5)
        plate:SetWidth(plateWidth)
        if x > 0 and x + plateWidth > width then
            x, y = 0, y + PERSON_H + PERSON_GAP
        end
        plate.x, plate.y = x, y
        plate:Show()
        x = x + plateWidth + PERSON_GAP
    end
    for index = #list + 1, #part.people do
        part.people[index]:Hide()
    end
    part.peopleCount = #list
    return #list > 0 and y + PERSON_H or 0
end

local function BuildCard(part)
    UI.BookPicture(part)
    part.title = UI.Text(part, UI.fontSize.cardTitle, "text", "medium")
    part.title:SetSpacing(1)
    part.detail = UI.Text(part, UI.fontSize.metadata, "textMuted")
    part.detail:SetSpacing(2)
    part.detail:SetPoint("TOPLEFT", part.title, "BOTTOMLEFT", 0, -4)
    part.people = {}
    local pixel = UI.Pixel(part)
    local foot = CreateFrame("Frame", nil, part)
    part.foot = foot
    foot:SetHeight(STRIP)
    foot:SetPoint("BOTTOMLEFT")
    foot:SetPoint("BOTTOMRIGHT")
    UI.Rect(foot, "sunken", { inset = pixel })
    local footLine = UI.Line(foot)
    footLine:SetPoint("TOPLEFT", pixel, 0)
    footLine:SetPoint("TOPRIGHT", -pixel, 0)
    part.footIcon = UI.Icon(foot, "people", 13, "accent")
    part.footIcon:SetPoint("LEFT", foot, "LEFT", 12, 0)
    part.footText = UI.Text(foot, UI.fontSize.caption, "accent2", "medium")
    part.footText:SetPoint("LEFT", part.footIcon, "RIGHT", 7, 0)
    part.footText:SetWordWrap(false)
    foot:EnableMouseMotion(true)
    UI.OverflowTip(foot, part.footText)
end

function UI.FellowCard(part, story, width)
    if not part.title then
        BuildCard(part)
    end
    local look = UI.BookPictures[story.kind] or UI.BookPictures.zone
    local big = story.big and true or false
    local pad = big and 15 or 12
    local size = story.noPicture and 0 or PICTURE
    local beside = size > 0 and size + 12 or 0
    local textWidth = width - pad * 2 - beside

    -- Picture: an icon, or a number; or a person's crest.
    local crest = story.crest
    part.picture:SetShown(size > 0 and crest == nil)
    if crest and not part.crest then
        part.crest = UI.Crest(part, PICTURE)
    end
    if part.crest then
        part.crest:SetShown(crest ~= nil and size > 0)
        if crest then
            part.crest:SetPerson(crest.name, crest.class)
            part.crest:SetProgress(crest.progress)
        end
    end
    UI.SetBookPicture(part, story, PICTURE)

    -- Text: headline and detail, the time closing the detail line, below
    -- them the people.
    part.title:SetWidth(textWidth)
    part.title:SetText(story.title or "")
    UI.SetFont(part.title, big and UI.fontSize.featuredTitle or UI.fontSize.cardTitle, "medium")
    UI.Ink(part.title, look.title or "text")
    local textHeight = part.title:GetStringHeight()
    local detail = story.detail
    if story.when then
        detail = detail and (detail .. "  ·  " .. story.when) or story.when
    end
    part.detail:SetShown(detail ~= nil)
    if detail then
        part.detail:SetWidth(textWidth)
        part.detail:SetText(detail)
        textHeight = textHeight + 4 + part.detail:GetStringHeight()
    end
    local peopleTop = textHeight + 8
    local peopleHeight = LayPeople(part, story.people, textWidth)
    if peopleHeight > 0 then
        textHeight = peopleTop + peopleHeight
    end

    local footText = story.foot
    part.foot:SetShown(footText ~= nil)
    if footText then
        part.footText:SetWidth(width - 12 - 13 - 7 - 12)
        part.footText:SetText(footText)
    end

    local bodyHeight = math.floor(math.max(size, textHeight) + pad * 2 + 0.5)
    local pictureTop = -math.floor((bodyHeight - size) / 2 + 0.5)
    part.picture:ClearAllPoints()
    part.picture:SetPoint("TOPLEFT", part, "TOPLEFT", pad, pictureTop)
    if part.crest then
        part.crest:ClearAllPoints()
        part.crest:SetPoint("TOPLEFT", part, "TOPLEFT", pad, pictureTop)
    end
    local left = pad + beside
    local top = math.floor((bodyHeight - textHeight) / 2 + 0.5)
    part.title:ClearAllPoints()
    part.title:SetPoint("TOPLEFT", part, "TOPLEFT", left, -top)
    for index = 1, part.peopleCount do
        local plate = part.people[index]
        plate:ClearAllPoints()
        plate:SetPoint("TOPLEFT", part, "TOPLEFT", left + plate.x, -(top + peopleTop + plate.y))
    end
    return bodyHeight + (footText and STRIP or 0)
end

-- Below a group's chapter heading (the book's chapter.content), centred: the
-- bosses that fell outside a clear (chapter.note), who was there
-- (chapter.people, plates as on a card), and whether the same people came
-- together again (chapter.again).
local HEAD_LINE_GAP = 8
function UI.GroupHead(part, chapter, width)
    if not part.again then
        part.people = {}
        part.note = UI.Text(part, UI.fontSize.body, "textDim")
        part.note:SetSpacing(2)
        part.note:SetJustifyH("CENTER")
        part.again = UI.Text(part, UI.fontSize.caption, "accent2", "medium")
        part.again:SetJustifyH("CENTER")
    end
    local y = 0
    local function Line(text, line)
        line:SetShown(text ~= nil)
        if text then
            y = y > 0 and y + HEAD_LINE_GAP or y
            line:ClearAllPoints()
            line:SetPoint("TOPLEFT", part, "TOPLEFT", 0, -y)
            line:SetWidth(width)
            line:SetText(text)
            y = y + line:GetStringHeight()
        end
    end
    Line(chapter.note, part.note)
    local height = LayPeople(part, chapter.people, width)
    if height > 0 then
        y = y > 0 and y + HEAD_LINE_GAP or y
        -- LayPeople fills rows from the left; each row is centred here.
        local rows = {}
        for index = 1, part.peopleCount do
            local plate = part.people[index]
            rows[plate.y] = math.max(rows[plate.y] or 0, plate.x + plate:GetWidth())
        end
        for index = 1, part.peopleCount do
            local plate = part.people[index]
            plate:ClearAllPoints()
            plate:SetPoint("TOPLEFT", part, "TOPLEFT", math.floor((width - rows[plate.y]) / 2 + plate.x + 0.5), -(y + plate.y))
        end
        y = y + height
    end
    Line(chapter.again, part.again)
    return y
end
