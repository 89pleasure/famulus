-- The readiness (Modules/Fellows/Readiness.lua) in the window: the player's
-- own at the top of the campfire, and a strip on the fellowship's overview.
-- UI/Window/Areas/Nearby.lua builds both models.
--
--   local card = UI.ReadinessCard(parent)
--   local height = card:SetModel(model, width)
--   model = {
--       mode = "note" | "empty" | "view" | "edit",
--       title, text, line,  -- note and empty: a title and a text; view: the
--                           -- title in the accent, what and when, who would come along
--       kinds = { { id, label, icon, on } }, dungeons = { { id, label, on } } or nil,
--       times = { { id, label, on } }, summary, canSave,   -- edit
--       labels = { what, which, when, edit, stop, show, save, cancel },
--       onEdit(), onStop(), onKind(id), onDungeon(id), onWhen(id), onSave(), onCancel(),
--   }
--
--   local strip = UI.CampfireStrip(parent, onClick)
--   local height = strip:SetModel(model, width)
--   model = {
--       title, note,                                   -- "Campfire", "7 online"
--       people = { { name, class, label, what, when } }, -- up for something, three at most
--       empty,                                         -- when nobody is
--       ownTitle, own, ownLine,                        -- the player's, nil without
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

function UI.ReadinessCard(parent)
    local card = CreateFrame("Frame", nil, parent)
    card:SetFrameLevel(parent:GetFrameLevel() + 1)
    card.shape = UI.Surface(card, "card")
    card.tile = Tile(card)
    card.tile:SetPoint("TOPLEFT", PAD, -PAD)
    card.title = UI.Text(card, 13, "text", "semibold")
    card.text = UI.Text(card, 12, "textDim")
    card.text:SetSpacing(2)
    card.line = UI.Text(card, 12, "textMuted")
    card.line:SetWordWrap(false)
    card.divider = UI.Line(card, "divider")
    card.summary = UI.Text(card, 12, "textDim")
    card.summary:SetWordWrap(false)
    card.headings, card.kindChips, card.dungeonChips, card.timeChips = {}, {}, {}, {}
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
        for _, list in ipairs({ self.headings, self.kindChips, self.dungeonChips, self.timeChips }) do
            for _, part in ipairs(list) do
                part:Hide()
            end
        end
        self.divider:Hide()
        self.line:Hide()
        self.summary:Hide()
        self.tile:SetShown(mode ~= "edit")
        self.title:SetShown(mode ~= "edit")
        self.text:SetShown(mode ~= "edit")

        if mode ~= "edit" then
            local buttons = {}
            if mode == "empty" then
                buttons = { { button = "primary", label = labels.show, click = model.onEdit } }
            elseif mode == "view" then
                buttons = {
                    { button = "second", label = labels.stop, click = model.onStop },
                    { button = "third", label = labels.edit, click = model.onEdit },
                }
            end
            local room = Buttons(buttons, PAD + (TILE - 28) / 2)
            local textLeft = PAD + TILE + 14
            local textWidth = width - textLeft - PAD - (room > 0 and room + 12 or 0)
            UI.SetFont(self.title, mode == "view" and 11 or 14, "semibold")
            UI.Ink(self.title, mode == "view" and "accent" or "text")
            self.title:SetText(mode == "view" and ns.Upper(model.title or "") or (model.title or ""))
            self.title:SetWidth(textWidth)
            self.title:ClearAllPoints()
            self.text:SetText(model.text or "")
            UI.SetFont(self.text, mode == "view" and 13 or 12, mode == "view" and "medium" or nil)
            UI.Ink(self.text, mode == "view" and "text" or "textDim")
            self.text:SetWidth(textWidth)
            local textHeight = self.title:GetStringHeight() + 4 + self.text:GetStringHeight()
            local top = PAD + math.max(0, (TILE - textHeight) / 2)
            self.title:SetPoint("TOPLEFT", self, "TOPLEFT", textLeft, -top)
            self.text:ClearAllPoints()
            self.text:SetPoint("TOPLEFT", self.title, "BOTTOMLEFT", 0, -4)
            local y = PAD + math.max(TILE, textHeight) + PAD
            if model.line then
                self.divider:ClearAllPoints()
                self.divider:SetPoint("TOPLEFT", self, "TOPLEFT", PAD, -y)
                self.divider:SetPoint("TOPRIGHT", self, "TOPRIGHT", -PAD, -y)
                self.divider:Show()
                self.line:SetText(model.line)
                self.line:SetWidth(width - PAD * 2)
                self.line:ClearAllPoints()
                self.line:SetPoint("TOPLEFT", self, "TOPLEFT", PAD, -(y + 12))
                self.line:Show()
                y = y + 12 + self.line:GetStringHeight() + 12
            end
            self:SetHeight(y)
            return y
        end

        -- The editor: what, which dungeon, when; below, what it says and the buttons.
        local y = PAD
        y = Heading(self, 1, labels.what, y)
        y = LayChips(self, self.kindChips, model.kinds, y, width, model.onKind) + 16
        if model.dungeons then
            y = Heading(self, 2, labels.which, y)
            y = LayChips(self, self.dungeonChips, model.dungeons, y, width, model.onDungeon) + 16
        end
        y = Heading(self, 3, labels.when, y)
        y = LayChips(self, self.timeChips, model.times, y, width, model.onWhen) + 16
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
-- The strip on the fellowship's overview: who is at the campfire, who of
-- them is up for something, and the player's own readiness. A click opens
-- the campfire.
---------------------------------------------------------------------------

local STRIP_H = 72
local LEFT_W = 210
local OWN_W = 200
local CREST = 30

function UI.CampfireStrip(parent, onClick)
    local strip = CreateFrame("Button", nil, parent)
    strip:SetFrameLevel(parent:GetFrameLevel() + 1)
    strip:SetHeight(STRIP_H)
    strip.shape = UI.Surface(strip, "card")
    strip.hover = UI.Rect(strip, "hover", { inset = 2 })
    strip.hover:Hide()
    strip:SetScript("OnEnter", function(self)
        self.hover:Fade(true)
    end)
    strip:SetScript("OnLeave", function(self)
        self.hover:Fade(false)
    end)
    strip:SetScript("OnClick", function()
        onClick()
    end)
    strip.tile = Tile(strip)
    strip.tile:SetPoint("LEFT", PAD, 0)
    strip.title = UI.Text(strip, 14, "text", "heading")
    strip.title:SetPoint("BOTTOMLEFT", strip.tile, "RIGHT", 12, 1)
    strip.note = UI.Text(strip, 11, "textMuted")
    strip.note:SetPoint("TOPLEFT", strip.tile, "RIGHT", 12, -3)
    strip.note:SetWordWrap(false)
    strip.left = UI.VLine(strip, "divider")
    strip.left:SetPoint("TOPLEFT", LEFT_W, -10)
    strip.left:SetPoint("BOTTOMLEFT", LEFT_W, 10)
    strip.right = UI.VLine(strip, "divider")
    strip.empty = UI.Text(strip, 12, "textMuted")
    strip.empty:SetPoint("LEFT", LEFT_W + PAD, 0)
    strip.ownTitle = UI.Text(strip, 10, "textMuted", "medium")
    strip.own = UI.Text(strip, 12, "text", "medium")
    strip.own:SetWordWrap(false)
    strip.ownLine = UI.Text(strip, 11, "accent")
    strip.ownLine:SetWordWrap(false)
    strip.chevron = UI.Icon(strip, "chevron", 14, "textMuted")
    strip.chevron:SetPoint("RIGHT", -14, 0)
    strip.people = {}

    local function Person(index)
        local person = strip.people[index]
        if person then
            return person
        end
        person = CreateFrame("Frame", nil, strip)
        person:SetHeight(STRIP_H - 20)
        person.crest = UI.Crest(person, CREST)
        person.crest:SetPoint("LEFT", 0, 0)
        person.name = UI.Text(person, 12, "text", "medium")
        person.name:SetPoint("TOPLEFT", person.crest, "TOPRIGHT", 9, 4)
        person.name:SetWordWrap(false)
        person.what = UI.Text(person, 11, "accent")
        person.what:SetPoint("TOPLEFT", person.name, "BOTTOMLEFT", 0, -2)
        person.what:SetWordWrap(false)
        person.when = UI.Text(person, 10, "textMuted")
        person.when:SetPoint("TOPLEFT", person.what, "BOTTOMLEFT", 0, -2)
        person.when:SetWordWrap(false)
        strip.people[index] = person
        return person
    end

    function strip:SetModel(model, width)
        self:SetWidth(width)
        self.hover:Hide()
        self.title:SetText(model.title or "")
        self.note:SetText(model.note or "")
        self.note:SetWidth(LEFT_W - PAD - TILE - 12 - 8)
        local hasOwn = model.own ~= nil
        local ownLeft = width - 40 - (hasOwn and OWN_W or 0)
        self.right:SetShown(hasOwn)
        self.right:ClearAllPoints()
        self.right:SetPoint("TOPLEFT", ownLeft, -10)
        self.right:SetPoint("BOTTOMLEFT", ownLeft, 10)
        for _, part in ipairs({ self.ownTitle, self.own, self.ownLine }) do
            part:SetShown(hasOwn)
            part:SetWidth(OWN_W - PAD * 2)
            part:ClearAllPoints()
        end
        if hasOwn then
            self.ownTitle:SetText(ns.Upper(model.ownTitle or ""))
            self.own:SetText(model.own)
            self.ownLine:SetText(model.ownLine or "")
            self.own:SetPoint("LEFT", self, "LEFT", ownLeft + PAD, 0)
            self.ownTitle:SetPoint("BOTTOMLEFT", self.own, "TOPLEFT", 0, 4)
            self.ownLine:SetPoint("TOPLEFT", self.own, "BOTTOMLEFT", 0, -4)
        end
        local people = model.people or {}
        local room = ownLeft - LEFT_W - PAD * 2
        local each = #people > 0 and math.floor((room - (#people - 1) * 12) / #people) or 0
        for index = 1, math.max(#people, #self.people) do
            local spec = people[index]
            if spec then
                local person = Person(index)
                person:SetWidth(each)
                person.crest:SetPerson(spec.name, spec.class)
                person.crest:SetProgress(0)
                for _, text in ipairs({ person.name, person.what, person.when }) do
                    text:SetWidth(math.max(1, each - CREST - 9))
                end
                person.name:SetText(spec.label or spec.name)
                person.what:SetText(spec.what or "")
                person.when:SetText(spec.when or "")
                person:ClearAllPoints()
                person:SetPoint("LEFT", self, "LEFT", LEFT_W + PAD + (index - 1) * (each + 12), 0)
                person:Show()
            elseif self.people[index] then
                self.people[index]:Hide()
            end
        end
        self.empty:SetShown(#people == 0)
        self.empty:SetText(model.empty or "")
        self.empty:SetWidth(math.max(1, room))
        return STRIP_H
    end

    return strip
end
