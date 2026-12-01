-- A row of a card, drawn from its item, and the card behind a block of rows.

local _, ns = ...
local UI = ns.UI
local O = UI.Options

local CONTENT_W, PERSON_ROWS = O.CONTENT_W, O.PERSON_ROWS
local CreateAliasEditor = O.CreateAliasEditor
-- First letter of an alias for its avatar; UTF-8 aware, upper case for
-- plain letters.
local Initial = UI.Initial

---------------------------------------------------------------------------
-- Rows
---------------------------------------------------------------------------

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
    local alpha = disabled and 0.45 or 1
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
    elseif kind == "info" then
        row.desc:SetText(item.desc())
    elseif kind == "action" then
        local armed = item.armed()
        row.action:SetLabel(armed and item.confirm() or item.button())
        row.action:SetTone(armed and "danger" or nil)
        row.action:SetDisabled(not item.usable())
    end
end

local function EnsureControls(row, kind)
    if kind == "toggle" and not row.toggle then
        row.toggle = UI.Toggle(row)
        row.toggle:SetPoint("RIGHT", -18, 0)
    elseif kind == "select" and not row.dropdown then
        row.dropdown = UI.Dropdown(row)
        row.dropdown:SetPoint("RIGHT", -18, 0)
    elseif kind == "swatch" and not row.swatches then
        row.swatches = UI.Swatches(row, function(value)
            row.item.set(value)
        end)
        row.swatches:SetPoint("RIGHT", -14, 0)
    elseif kind == "aliasEdit" and not row.editor then
        row.editor = CreateAliasEditor(row)
    elseif kind == "action" and not row.action then
        row.action = UI.Button(row, function()
            row.item.click()
        end)
        row.action:SetPoint("RIGHT", -18, 0)
    elseif PERSON_ROWS[kind] and not row.remove then
        row.remove = UI.IconButton(row, "close", function()
            row.item.remove()
        end)
        row.remove:SetPoint("RIGHT", -14, 0)
        row.avatar = row:CreateTexture(nil, "ARTWORK")
        row.avatar:SetTexture(UI.media.circle)
        row.avatar:SetSize(30, 30)
        row.avatar:SetPoint("LEFT", 16, 0)
        UI.Tint(row.avatar, "accentSoft")
        row.initial = UI.Text(row, 13, "accent", "semibold")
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
        return 34
    elseif kind == "select" then
        return row.dropdown:GetWidth()
    elseif kind == "swatch" then
        return row.swatches:GetWidth()
    elseif kind == "action" then
        return row.actionWidth
    elseif PERSON_ROWS[kind] then
        return 26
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
        -- Room for the longer of the button's two labels, so that asking
        -- does not push it over the text.
        row.action:SetLabel(item.confirm())
        local wide = row.action:GetWidth()
        row.action:SetLabel(item.button())
        row.actionWidth = math.max(wide, row.action:GetWidth())
    end

    local indent = PERSON_ROWS[kind] and 58 or 18
    local padding = 15
    local controlWidth = ControlWidth(row, kind)
    local textWidth = width - indent - 18 - controlWidth - (controlWidth > 0 and 24 or 0)

    if PERSON_ROWS[kind] then
        row.initial:SetText(Initial(item.label()))
    end

    row.label:ClearAllPoints()
    row.label:SetPoint("TOPLEFT", indent, -padding)
    row.label:SetWidth(textWidth)
    row.label:SetText(item.label())

    local note = item.note and item.note()
    row.desc:SetWidth(textWidth)
    row.desc:SetText(note or item.desc())
    UI.Ink(row.desc, note and "warning" or "textMuted")

    local height
    if kind == "aliasEdit" then
        height = 64
    else
        height = math.max(54, padding * 2 + row.label:GetStringHeight() + 4 + row.desc:GetStringHeight())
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
    row:SetFrameLevel(parent:GetFrameLevel() + 3)

    row.hover = UI.Rect(row, "hover", { inset = 4 })
    row.hover:Hide()

    -- The line above every row but a card's first.
    row.divider = UI.Line(row)
    row.divider:SetPoint("TOPLEFT", 18, 0)
    row.divider:SetPoint("TOPRIGHT", -18, 0)

    row.label = UI.Text(row, 13, "text", "medium")
    row.desc = UI.Text(row, 12, "textMuted")
    row.desc:SetPoint("TOPLEFT", row.label, "BOTTOMLEFT", 0, -4)
    row.desc:SetSpacing(2)

    row:SetScript("OnEnter", function(self)
        if not self.disabled and not HOVERLESS[self.item.kind] then
            self.hover:Fade(true)
        end
    end)
    row:SetScript("OnLeave", function(self)
        self.hover:Fade(false)
    end)
    row:SetScript("OnClick", RowClicked)
    return row
end

-- A card behind a block of rows, with the block's title above it.
local function CreateCard(parent)
    local card = CreateFrame("Frame", nil, parent)
    card:SetWidth(CONTENT_W)
    card:SetFrameLevel(parent:GetFrameLevel() + 1)
    UI.Card(card, "card", "cardBorder")

    -- A little light on the top edge.
    local pixel = UI.Pixel(card)
    local sheen = UI.Line(card, "sheenSoft")
    sheen:SetPoint("TOPLEFT", 10, -pixel)
    sheen:SetPoint("TOPRIGHT", -10, -pixel)

    card.title = UI.Text(card, 12, "textDim", "heading")
    card.title:SetPoint("BOTTOMLEFT", card, "TOPLEFT", 4, 9)
    card.note = UI.Text(card, 12, "textMuted", "medium")
    card.note:SetPoint("BOTTOMRIGHT", card, "TOPRIGHT", -4, 9)
    card.note:SetJustifyH("RIGHT")
    return card
end

O.ValueText, O.RowRefresh, O.RowSetItem, O.CreateRow, O.CreateCard = ValueText, RowRefresh, RowSetItem, CreateRow, CreateCard
