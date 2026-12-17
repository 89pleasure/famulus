-- A row of a card, drawn from its item, and the card behind a block of rows.

local _, ns = ...
local UI = ns.UI
local O = UI.Options

local CONTENT_W, PERSON_ROWS = O.CONTENT_W, O.PERSON_ROWS
-- First letter of an alias for its avatar; UTF-8 aware, upper case for
-- plain letters.
local Initial = UI.Initial

-- The text of a select's value: the chosen one, or the one given.
local function ValueText(item, current)
    if current == nil then
        current = item.get()
    end
    for _, entry in ipairs(item.values()) do
        if entry.value == current then
            return entry.text
        end
    end
    return tostring(current)
end

local function RowRefresh(row, animate)
    local item = row.item
    local disabled = item.disabled ~= nil and item.disabled() or false
    row.disabled = disabled
    local alpha = disabled and UI.disabledAlpha or 1
    row.label:SetAlpha(alpha)
    row.desc:SetAlpha(alpha)
    local kind = item.kind
    if kind == "toggle" then
        row.toggle:Set(item.get(), animate)
        row.toggle:SetAlpha(alpha)
    elseif kind == "select" then
        row.dropdown.text:SetText(ValueText(item))
        row.dropdown:SetAlpha(alpha)
    elseif kind == "swatch" then
        row.swatches:SetValues(item.values(), item.get())
    elseif kind == "info" and not item.statusIcon then
        row.desc:SetText(item.desc())
    elseif kind == "action" then
        row.action:SetLabel(item.button())
        row.action:SetDisabled(not item.usable(), row.desc:GetText())
    end
end

local function EnsureControls(row, kind)
    if kind == "toggle" and not row.toggle then
        row.toggle = UI.Toggle(row)
        row.toggle:SetPoint("RIGHT", -UI.space.panel, 0)
    elseif kind == "select" and not row.dropdown then
        row.dropdown = UI.Dropdown(row, true)
        row.dropdown:TrackButton(row)
        row.dropdown:SetPoint("RIGHT", -UI.space.panel, 0)
    elseif kind == "swatch" and not row.swatches then
        row.swatches = UI.Swatches(row, function(value)
            row.item.set(value)
        end)
        row.swatches:SetPoint("RIGHT", -14, 0)
    elseif kind == "aliasEdit" and not row.editor then
        row.editor = O.CreateAliasEditor(row) -- Areas/Aliases.lua
    elseif kind == "action" and not row.action then
        row.action = UI.Button(row, function()
            row.item.click()
        end)
        row.action:SetPoint("RIGHT", -UI.space.panel, 0)
    elseif PERSON_ROWS[kind] and not row.remove then
        row.remove = UI.IconButton(row, "close", function()
            row.item.remove()
        end, UI.controlHeight, false, "control", true)
        row.remove:SetPoint("RIGHT", -UI.space.panel, 0)
        row.avatar = row:CreateTexture(nil, "ARTWORK")
        row.avatar:SetTexture(UI.media.circle)
        row.avatar:SetSize(30, 30)
        row.avatar:SetPoint("LEFT", UI.space.panel, 0)
        UI.Tint(row.avatar, "accentSoft")
        row.initial = UI.Text(row, UI.fontSize.body, "accent", "regular")
        row.initial:SetPoint("CENTER", row.avatar, "CENTER", 0, 0)
        row.initial:SetJustifyH("CENTER")
        row.initial:SetJustifyV("MIDDLE")
    end
    local controls = {
        toggle = row.toggle,
        select = row.dropdown,
        swatch = row.swatches,
        aliasEdit = row.editor,
        action = row.action,
    }
    for controlKind, control in pairs(controls) do
        if control then
            control:SetShown(controlKind == kind)
        end
    end
    if row.avatar then
        local person = PERSON_ROWS[kind] == true
        row.remove:SetShown(person)
        row.avatar:SetShown(person)
        row.initial:SetShown(person)
    end
end

local function ControlWidth(row, kind)
    if kind == "toggle" then
        return row.toggle:GetWidth()
    elseif kind == "select" then
        return row.dropdown:GetWidth()
    elseif kind == "swatch" then
        return row.swatches:GetWidth()
    elseif kind == "action" then
        return row.actionWidth
    elseif PERSON_ROWS[kind] then
        return row.remove:GetWidth()
    end
    return 0
end

-- index: of the row in its card. width: of the card.
local function RowSetItem(row, item, index, width)
    row.item = item
    row:SetWidth(width)
    local kind = item.kind
    EnsureControls(row, kind)
    if kind == "aliasEdit" then
        O.aliasEditor = row.editor
        O.aliasEditor:Relabel()
    elseif kind == "swatch" then
        RowRefresh(row, false) -- sizes the control before the text is laid out
    elseif kind == "action" then
        row.action:SetLabel(item.button())
        row.actionWidth = row.action:GetWidth()
    end

    if item.statusIcon then
        row.inStatus = true
        local caption, action = item.caption, item.action
        if item.settings then
            caption, action = "ui_off_enable", row.openSettings
        end
        row.hover:Hide()
        row.divider:Hide()
        RowRefresh(row, false)
        UI.SetFont(row.label, UI.fontSize.featuredTitle, "medium")
        UI.Ink(row.desc, "textDim")
        row.height = UI.SetStatus(row, width, item.statusIcon, item.label(), item.desc(),
            caption and ns.L[caption], action, item.loading)
        return
    elseif row.inStatus then
        UI.ClearStatus(row)
        row.label:SetJustifyH("LEFT")
        UI.SetFont(row.label, UI.fontSize.body, "regular")
        row.desc:Show()
        row.desc:SetJustifyH("LEFT")
        row.desc:ClearAllPoints()
        row.desc:SetPoint("TOPLEFT", row.label, "BOTTOMLEFT", 0, -UI.space.text)
        row.inStatus = nil
    end

    local indent = UI.space.panel + (PERSON_ROWS[kind] and row.avatar:GetWidth() + UI.space.card or 0)
    local padding = UI.space.card
    local controlWidth = ControlWidth(row, kind)
    local textWidth = width - indent - UI.space.panel - controlWidth - (controlWidth > 0 and UI.space.panel or 0)

    if PERSON_ROWS[kind] then
        row.initial:SetText(Initial(item.label()))
    end

    row.label:ClearAllPoints()
    row.label:SetWidth(textWidth)
    row.label:SetText(UI.Highlight(item.label(), O.searchQuery))

    local note = item.note and item.note()
    row.desc:SetWidth(textWidth)
    row.desc:SetText(UI.Highlight(note or item.desc(), O.searchQuery))
    UI.Ink(row.desc, note and "warning" or "textMuted")

    local height
    if kind == "aliasEdit" then
        row.label:SetPoint("TOPLEFT", indent, -padding)
        height = UI.formGap + row.editor:GetHeight() + row.editor.errorHeight
    else
        local textHeight = row.label:GetStringHeight()
        if row.desc:GetText() and row.desc:GetText() ~= "" then
            textHeight = textHeight + UI.space.text + row.desc:GetStringHeight()
        end
        height = math.max(54, math.ceil(padding * 2 + textHeight))
        row.label:SetPoint("TOPLEFT", indent, -(height - textHeight) / 2)
    end
    row.height = math.floor(height + 0.5)
    row:SetHeight(row.height)
    row.divider:SetShown(index > 1)
    row.hover:Hide()
    RowRefresh(row, false)
end

local function RowClicked(row)
    local item = row.item
    local kind = item.kind
    if row.disabled or kind == "info" or kind == "swatch" or kind == "action" then
        return
    end
    if PERSON_ROWS[kind] then
        item.open()
    elseif kind == "toggle" then
        item.set(not item.get())
    elseif kind == "select" then
        UI.OpenMenu(row.dropdown, item.values(), item.get(), item.set)
    end
end

local HOVERLESS = { info = true, aliasEdit = true, swatch = true, action = true }

local function CreateRow(parent)
    local row = CreateFrame("Button", nil, parent)
    row:SetWidth(CONTENT_W)
    function row.openSettings()
        O.OpenSetting(row.item.settings, row.item.setting)
    end
    row:SetFrameLevel(parent:GetFrameLevel() + 3)

    row.hover = UI.Rect(row, "hover", { inset = 4 })
    row.hover:Hide()

    -- The line above every row but a card's first.
    row.divider = UI.RowDivider(row, UI.space.panel)

    row.label = UI.Text(row, UI.fontSize.body, "text")
    row.desc = UI.Text(row, UI.fontSize.body, "textMuted")
    row.desc:SetPoint("TOPLEFT", row.label, "BOTTOMLEFT", 0, -UI.space.text)
    row.desc:SetSpacing(2)

    row:SetScript("OnEnter", function(self)
        if not self.disabled and not HOVERLESS[self.item.kind] then
            self.hover:Fade(true)
        end
    end)
    row:SetScript("OnLeave", function(self)
        self.hover:Fade(false)
    end)
    row:HookScript("OnEnter", function(self)
        local item = self.item
        if self.disabled then
            local reason = item.reason or item.note
            if reason then UI.ShowTip(self, reason(), item.label()) end
        end
    end)
    UI.OverflowTip(row, row.label, row.desc)
    row:SetScript("OnClick", RowClicked)
    return row
end

-- A card behind a block of rows, with the block's title above it.
local function CreateCard(parent)
    local card = CreateFrame("Frame", nil, parent)
    card:SetWidth(CONTENT_W)
    card:SetFrameLevel(parent:GetFrameLevel() + 1)
    card.shape = UI.Surface(card, "panel")

    card.title = UI.Text(card, UI.fontSize.section, "text", "semibold")
    card.title:SetPoint("BOTTOMLEFT", card, "TOPLEFT", 0, UI.space.action)
    card.note = UI.Text(card, UI.fontSize.metadata, "textMuted", "medium")
    card.note:SetPoint("BOTTOMRIGHT", card, "TOPRIGHT", 0, UI.space.action)
    card.note:SetJustifyH("RIGHT")
    return card
end

O.ValueText, O.RowRefresh, O.RowSetItem, O.CreateRow, O.CreateCard = ValueText, RowRefresh, RowSetItem, CreateRow, CreateCard
