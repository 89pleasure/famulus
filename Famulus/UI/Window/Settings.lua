-- Local and global settings tabs: the entries on the left, the chosen one in full on the right.

local _, ns = ...
local L = ns.L
local UI = ns.UI
local O = UI.Options

local SIDEBAR, PAD, CONTENT_W, HEADER = O.SIDEBAR, O.PAD, O.CONTENT_W, O.HEADER
local pages, CurrentTab = O.pages, O.CurrentTab
local ValueText, RowRefresh, RowSetItem, CreateRow = O.ValueText, O.RowRefresh, O.RowSetItem, O.CreateRow
local RenderSplit, RefreshSplit

---------------------------------------------------------------------------
-- Settings tabs: the entries on the left, the chosen one in full on the
-- right: its picture (if it has one), its text and its options. An entry
-- is an item that is no option of another; the options that follow it
-- belong to it.
---------------------------------------------------------------------------

local LIST_W, SPLIT_GAP = 296, 20
local DETAIL_W = CONTENT_W - LIST_W - SPLIT_GAP
local ENTRY_H, ENTRY_GAP, ENTRY_TITLE = 56, UI.space.text, UI.space.section
local GROUP_GAP, TEXT_GAP = UI.space.section, UI.space.text
local ICON_TILE = 30
local ENTRY_TEXT = UI.space.card + ICON_TILE + UI.space.action
local DETAIL_PAD, PICTURE_H = UI.space.section, 196
local CHIP_H, CHIP_GAP, CHIP_COLUMNS = UI.controlHeight, UI.space.action, 3

local entryFrames, entryTitles, detailRows = {}, {}, {}
local chosenEntries = {} -- page:tab -> id of the entry shown in full
local ChooseEntry

-- A notice should lead to the switch it names, even after another entry was selected.
function O.OpenSetting(page, feature)
    local target = ns:IsCategoryEnabled(page) and feature or nil
    chosenEntries[page .. ":settings"] = target or ("categories." .. page)
    O.SelectPage(page, "settings")
end

local function SplitEntries(tab)
    local list = {}
    for _, block in ipairs(tab.blocks()) do
        for index, item in ipairs(block.items) do
            local last = list[#list]
            if item.child and last then
                last.options[#last.options + 1] = item
            else
                list[#list + 1] = { item = item, options = {}, title = index == 1 and block.title or nil }
            end
        end
    end
    return list
end

local function IsDisabled(item)
    return item.disabled ~= nil and item.disabled() or false
end

-- Below an entry's name: why it cannot run, if so; for a switch whether
-- it is on and how many options it has; otherwise what it does.
local function EntrySub(entry)
    local item = entry.item
    local note = item.note and item.note()
    if note then
        return note, "warning"
    end
    if item.kind ~= "toggle" then
        return item.summaryKey and L[item.summaryKey] or item.desc(), "textMuted"
    end
    local state = item.get() and L.ui_state_on or L.ui_state_off
    -- A group of chips (the live feed's kinds) counts as one option.
    local count, groups = 0, {}
    for _, option in ipairs(entry.options) do
        if not (option.group and groups[option.group]) then
            count = count + 1
        end
        if option.group then
            groups[option.group] = true
        end
    end
    if count > 0 then
        return ns.Plural("ui_entry_options", count):format(state, count), "textMuted"
    end
    return state, "textMuted"
end

local function EntryRefresh(frame, animate)
    local item = frame.entry.item
    local kind = item.kind
    local alpha = IsDisabled(item) and UI.disabledAlpha or 1
    frame.label:SetText(item.label())
    frame.label:SetAlpha(alpha)
    local sub, token = EntrySub(frame.entry)
    frame.sub:SetText(sub)
    UI.Ink(frame.sub, token)

    frame.toggle:SetShown(kind == "toggle")
    frame.switch:SetShown(kind == "toggle")
    frame.value:SetShown(kind == "select")
    frame.dot:SetShown(kind == "swatch")
    local right = 0
    if kind == "toggle" then
        frame.toggle:Set(item.get(), animate)
        frame.toggle:SetAlpha(alpha)
        right = frame.toggle:GetWidth()
    elseif kind == "select" then
        frame.value:SetText(ValueText(item))
        right = math.min(110, math.ceil(UI.TextWidth(frame.value)) + 2)
        frame.value:SetWidth(right)
    elseif kind == "swatch" then
        frame.dot:SetVertexColor(UI.AccentSwatch(item.get()))
        right = 14
    end
    local width = LIST_W - ENTRY_TEXT - UI.space.card - (right > 0 and right + UI.space.card or 0)
    frame.label:SetWidth(width)
    frame.sub:SetWidth(width)
    -- Measure on refresh only. Translations and current values can change line counts.
    local textHeight = frame.label:GetStringHeight() + TEXT_GAP + frame.sub:GetStringHeight()
    local height = math.max(ENTRY_H, math.ceil(textHeight + 20))
    if frame.textHeight ~= textHeight then
        frame.textHeight = textHeight
        frame.label:SetPoint("TOPLEFT", ENTRY_TEXT, -math.floor((height - textHeight) / 2))
    end
    local resized = frame.height ~= height
    if resized then
        frame.height = height
        frame:SetHeight(height)
        frame.switch:SetHeight(height)
    end

    -- Its icon, in the accent while it runs.
    local on = kind == "toggle" and item.get() == true and alpha == 1
    frame.icon:SetTexture(UI.media[item.icon] or UI.media.sparkle)
    UI.Tint(frame.icon, on and "accent" or "textMuted")
    frame.tile:SetColor(on and "accentSoft" or "control")
    frame.icon:SetAlpha(alpha)

    -- Keep the accent mark visible alongside the selection tint.
    frame.ground:Set(frame.chosen and "chosen" or "none")
    frame.mark:SetShown(frame.chosen)
    return resized
end

-- An entry of the list: name, a line below it and, at the right, its
-- switch, its value or its colour. A click chooses it; the switch has a
-- hit area of its own.
local function ExplainSwitch(button, item)
    if IsDisabled(item) and item.reason then UI.ShowTip(button, item.reason(), item.label()) end
end

local function CreateEntry(parent)
    local entry = CreateFrame("Button", nil, parent)
    entry:SetSize(LIST_W, ENTRY_H)
    entry:SetFrameLevel(parent:GetFrameLevel() + 2)
    entry.ground = UI.Surface(entry, "panel", { settings = true })
    entry.divider = UI.RowDivider(entry)
    entry.hover = UI.Rect(entry, "hover", { sublevel = 3 })
    entry.hover:Hide()
    entry.mark = entry:CreateTexture(nil, "BORDER")
    entry.mark:SetPoint("LEFT")
    entry.mark:SetHeight(24)
    entry.mark:SetWidth(2)
    UI.Paint(entry.mark, "accent")

    -- The icon on a small tile in front of the name.
    local tile = CreateFrame("Frame", nil, entry)
    tile:SetSize(ICON_TILE, ICON_TILE)
    tile:SetPoint("LEFT", UI.space.card, 0)
    entry.tile = UI.Rect(tile, "control")
    entry.icon = UI.Icon(tile, "sparkle", UI.iconSize.action, "textMuted")
    entry.icon:SetPoint("CENTER")

    entry.label = UI.Text(entry, UI.fontSize.body, "text", "medium")
    entry.label:SetWordWrap(true)
    entry.sub = UI.Text(entry, UI.fontSize.caption, "textMuted")
    entry.sub:SetPoint("TOPLEFT", entry.label, "BOTTOMLEFT", 0, -TEXT_GAP)
    entry.sub:SetWordWrap(true)
    entry.sub:SetSpacing(2)
    if entry.sub.SetMaxLines then entry.sub:SetMaxLines(2) end

    entry.toggle = UI.Toggle(entry)
    entry.toggle:SetPoint("RIGHT", -UI.space.card, 0)
    entry.switch = CreateFrame("Button", nil, entry)
    entry.switch:SetSize(56, ENTRY_H)
    entry.switch:SetPoint("RIGHT")
    entry.switch:SetScript("OnEnter", function(self) ExplainSwitch(self, entry.entry.item) end)
    entry.switch:SetScript("OnLeave", UI.HideTip)
    entry.switch:SetScript("OnHide", UI.HideTip)
    entry.switch:SetScript("OnClick", function()
        local item = entry.entry.item
        if not IsDisabled(item) then
            item.set(not item.get())
        end
    end)
    entry.value = UI.Text(entry, UI.fontSize.body, "textDim", "regular")
    entry.value:SetPoint("RIGHT", -UI.space.card, 0)
    entry.value:SetJustifyH("RIGHT")
    entry.value:SetJustifyV("MIDDLE")
    entry.value:SetWordWrap(false)
    entry.dot = UI.Icon(entry, "circle", 14)
    entry.dot:SetPoint("RIGHT", -UI.space.card, 0)

    entry:SetScript("OnEnter", function(self)
        if not self.chosen then
            self.hover:Fade(true)
        end
    end)
    entry:SetScript("OnLeave", function(self)
        self.hover:Fade(false)
    end)
    entry:SetScript("OnClick", function(self)
        ChooseEntry(self.entry.item.id)
    end)
    UI.OverflowTip(entry, entry.value, entry.label, entry.sub)
    return entry
end

-- The control at the right of the chosen entry's name, and its width.
local function DetailControl(detail, kind)
    local item = detail.current
    detail.toggle:SetShown(kind == "toggle")
    detail.switch:SetShown(kind == "toggle")
    detail.dropdown:SetShown(kind == "select")
    detail.swatches:SetShown(kind == "swatch")
    detail.action:SetShown(kind == "action")
    if kind == "toggle" then
        return detail.toggle, detail.toggle:GetWidth()
    elseif kind == "select" then
        return detail.dropdown, detail.dropdown:GetWidth()
    elseif kind == "swatch" then
        detail.swatches:SetValues(item.values(), item.get())
        return detail.swatches, detail.swatches:GetWidth()
    elseif kind == "action" then
        detail.action:SetLabel(item.button())
        return detail.action, detail.action:GetWidth()
    end
    return nil, 0
end

-- Whether the chosen entry is on, and its default. True if there is one.
local function DetailPills(detail)
    local item = detail.current
    local first, second = detail.pills[1], detail.pills[2]
    local default = item.default and item.default()
    first:Hide()
    second:Hide()
    if item.kind == "toggle" then
        local on = item.get() == true
        local running = on and not IsDisabled(item)
        first:Set(running and L.ui_state_on or (on and L.ui_saved_on or L.ui_state_off), running)
        second:Set(default and L.ui_default_on or L.ui_default_off, false)
        first:Show()
        second:Show()
    elseif item.kind == "select" and default ~= nil then
        first:Set(L.ui_default_value:format(ValueText(item, default)), false)
        first:Show()
    end
    return first:IsShown()
end

-- Refreshes the chosen entry's controls, pills and chips in place.
local function RefreshDetail(animate)
    local detail = O.window.detail
    if not detail or not detail:IsShown() or not detail.current then
        return
    end
    local item = detail.current
    local alpha = IsDisabled(item) and UI.disabledAlpha or 1
    if item.kind == "toggle" then
        detail.toggle:Set(item.get(), animate)
        detail.toggle:SetAlpha(alpha)
    elseif item.kind == "select" then
        detail.dropdown.text:SetText(ValueText(item))
        detail.dropdown:SetAlpha(alpha)
    elseif item.kind == "swatch" then
        detail.swatches:SetValues(item.values(), item.get())
    elseif item.kind == "action" then
        detail.action:SetLabel(item.button())
        local disabled = not item.usable()
        detail.action:SetDisabled(disabled, disabled and item.desc() or nil)
    end
    DetailPills(detail)
    UI.Previews.Refresh(detail.stage)
    local on, total = 0, 0
    for _, chip in ipairs(detail.chips) do
        if chip:IsShown() then
            local option = chip.option
            chip:Set(option.label(), option.icon, option.get(), IsDisabled(option))
            total = total + 1
            on = on + (option.get() and 1 or 0)
        end
    end
    detail.chipsCount:SetText(L.ui_chips_count:format(on, total))
end

-- A heading and transparent option rows on the shared detail panel.
local function NewOptionsBox(detail, body)
    local box = { rows = {} }
    box.title = UI.Text(body, UI.fontSize.section, "listHeading", "semibold")
    box.frame = CreateFrame("Frame", nil, body)
    detail.boxes[#detail.boxes + 1] = box
    return box
end

-- A chip switches its option; pointed at, the line below the chips
-- explains it, and the picture may show it.
local function NewChip(detail)
    local chip = UI.Chip(detail.scroll.content, function(self)
        self.option.set(not self.option.get())
    end)
    chip.onEnter = function(self)
        if self.disabled and self.option.reason then
            UI.ShowTip(self, self.option.reason(), self.option.label())
        end
        detail.hint:SetText(self.option.desc())
        UI.Previews.Focus(detail.stage, self.option.optionKey)
    end
    chip.onLeave = function()
        detail.hint:SetText(detail.hintText or "")
        UI.Previews.Focus(detail.stage, nil)
    end
    detail.chips[#detail.chips + 1] = chip
    return chip
end

-- Align the explanations after the widest mouse gesture in the current locale.
local function LayoutControls(detail, keys, width, y)
    local body = detail.scroll.content
    if not keys then
        if detail.controls then detail.controls:Hide() end
        return y
    end
    if not detail.controls then
        local group = CreateFrame("Frame", nil, body)
        group.title = UI.Text(group, UI.fontSize.section, "listHeading", "semibold")
        group.title:SetPoint("TOPLEFT")
        group.rows = {}
        for index = 1, #keys do
            group.rows[index] = { key = UI.Pill(group), action = UI.Text(group, UI.fontSize.body, "textDim") }
        end
        detail.controls = group
    end
    local group = detail.controls
    group:Show()
    y = y + GROUP_GAP
    group:SetPoint("TOPLEFT", body, "TOPLEFT", DETAIL_PAD, -y)
    group.title:SetText(L.ui_widget_controls)
    local left = 0
    for index, key in ipairs(keys) do
        local row = group.rows[index]
        row.key:Set(L[key], true)
        left = math.max(left, row.key:GetWidth() + UI.space.card)
    end
    local height = math.max(ENTRY_TITLE, group.title:GetStringHeight() + UI.space.action)
    for index, key in ipairs(keys) do
        local row = group.rows[index]
        row.action:SetWidth(width - left)
        row.action:SetText(L[key .. "_desc"])
        local h = math.max(row.key:GetHeight(), row.action:GetStringHeight())
        row.key:SetPoint("LEFT", group, "TOPLEFT", 0, -height - h / 2)
        row.action:SetPoint("LEFT", group, "TOPLEFT", left, -height - h / 2)
        height = height + h + TEXT_GAP
    end
    group:SetSize(width, height - TEXT_GAP)
    return y + group:GetHeight()
end

-- Lays out the right part of a settings tab for one entry: its picture
-- (if it has one), name and control, whether it is on and its default, its
-- text, then its options: rows with their help text, a group as chips.
local function ShowEntry(entry)
    local detail, item = O.window.detail, entry.item
    detail.current = item
    local body = detail.scroll.content
    local width = DETAIL_W - 2 * DETAIL_PAD
    local y = DETAIL_PAD - 2

    if UI.Previews.Show(detail.stage, item.preview) then
        y = DETAIL_PAD + PICTURE_H + 20
    end

    -- Above the name, where it belongs: the page's name.
    detail.crumb:ClearAllPoints()
    detail.crumb:SetPoint("TOPLEFT", body, "TOPLEFT", DETAIL_PAD, -y)
    detail.crumb:SetWidth(width)
    detail.crumb:SetText(pages[O.currentPage].title())
    y = y + 20

    -- The control sits on the middle of the name's first line.
    local control, controlWidth = DetailControl(detail, item.kind)
    detail.title:ClearAllPoints()
    detail.title:SetWidth(width - (controlWidth > 0 and controlWidth + 16 or 0))
    detail.title:SetText(item.label())
    local titleHeight = detail.title:GetStringHeight()
    local lineHeight = math.max(UI.controlHeight, titleHeight, control and control:GetHeight() or 0)
    detail.title:SetPoint("TOPLEFT", body, "TOPLEFT", DETAIL_PAD, -y - (lineHeight - titleHeight) / 2)
    if control then
        control:ClearAllPoints()
        control:SetPoint("RIGHT", body, "TOPRIGHT", -DETAIL_PAD, -(y + lineHeight / 2))
    end
    y = y + lineHeight + UI.space.card

    if DetailPills(detail) then
        detail.pills[1]:ClearAllPoints()
        detail.pills[1]:SetPoint("TOPLEFT", body, "TOPLEFT", DETAIL_PAD, -y)
        y = y + 22 + UI.space.card
    end

    -- What it does, or why it cannot run.
    local note = item.note and item.note()
    detail.desc:ClearAllPoints()
    detail.desc:SetPoint("TOPLEFT", body, "TOPLEFT", DETAIL_PAD, -y)
    detail.desc:SetWidth(width)
    local pending = item.waiting and item.waiting()
    local loading = UI.WaitForPlayers(detail, pending)
    if loading then
        detail.strip = detail.strip or UI.LoadingStrip(body)
        detail.strip:SetPoint("TOPLEFT", body, "TOPLEFT", DETAIL_PAD, -y)
        detail.strip:Show()
        y = y + detail.strip:GetHeight() + 10
    elseif detail.strip then
        detail.strip:Hide()
    end
    detail.desc:SetText(note or (pending and not loading and L.ui_state_wait) or item.desc())
    UI.Ink(detail.desc, note and "warning" or "textDim")
    y = y + detail.desc:GetStringHeight()
    y = LayoutControls(detail, item.controls, width, y)

    local plain, grouped = {}, {}
    for _, option in ipairs(entry.options) do
        local list = option.group and grouped or plain
        list[#list + 1] = option
    end
    -- Options of a switched-off feature stay visible, greyed, with a word why.
    local switch = item.optionSwitch or item
    local off = #entry.options > 0 and switch.kind == "toggle" and not switch.get()
    detail.off:SetShown(off)
    if off then
        y = y + 16
        detail.off:ClearAllPoints()
        detail.off:SetPoint("TOPLEFT", body, "TOPLEFT", DETAIL_PAD, -y)
        detail.off:SetWidth(width)
        detail.off:SetText(L.ui_options_off:format(switch.label()))
        y = y + detail.off:GetStringHeight()
    end

    -- Plain options in blocks under their heading (option.heading), in the
    -- order they come; those without one under "Options".
    local blocks = {}
    for _, option in ipairs(plain) do
        local last = blocks[#blocks]
        if not last or last.heading ~= option.headingId then
            last = { heading = option.headingId, title = option.heading and option.heading() or L.ui_options }
            blocks[#blocks + 1] = last
        end
        last[#last + 1] = option
    end
    for index, block in ipairs(blocks) do
        local box = detail.boxes[index] or NewOptionsBox(detail, body)
        y = y + GROUP_GAP
        box.title:ClearAllPoints()
        box.title:SetPoint("TOPLEFT", body, "TOPLEFT", DETAIL_PAD, -y)
        box.title:SetWidth(width)
        box.title:SetText(block.title)
        box.title:Show()
        y = y + math.max(ENTRY_TITLE, box.title:GetStringHeight() + UI.space.action)
        local offset = 0
        for number, option in ipairs(block) do
            local row = box.rows[number]
            if not row then
                row = CreateRow(box.frame)
                -- Pointed at, an option may show what it does in the picture.
                row:HookScript("OnEnter", function(self)
                    UI.Previews.Focus(detail.stage, self.item and self.item.optionKey)
                end)
                row:HookScript("OnLeave", function()
                    UI.Previews.Focus(detail.stage, nil)
                end)
                box.rows[number] = row
                detailRows[#detailRows + 1] = row
            end
            RowSetItem(row, option, number, width)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", box.frame, "TOPLEFT", 0, -offset)
            row:Show()
            offset = offset + row.height
        end
        for number = #block + 1, #box.rows do
            box.rows[number]:Hide()
        end
        box.frame:ClearAllPoints()
        box.frame:SetPoint("TOPLEFT", body, "TOPLEFT", DETAIL_PAD, -y)
        box.frame:SetSize(width, math.max(1, offset))
        box.frame:Show()
        y = y + offset
    end
    for index = #blocks + 1, #detail.boxes do
        detail.boxes[index].title:Hide()
        detail.boxes[index].frame:Hide()
    end

    detail.chipsTitle:SetShown(#grouped > 0)
    detail.chipsCount:SetShown(#grouped > 0)
    detail.hint:SetShown(#grouped > 0)
    if #grouped > 0 then
        y = y + GROUP_GAP
        detail.chipsTitle:ClearAllPoints()
        detail.chipsTitle:SetPoint("TOPLEFT", body, "TOPLEFT", DETAIL_PAD, -y)
        detail.chipsTitle:SetText(grouped[1].groupLabel())
        detail.chipsCount:ClearAllPoints()
        detail.chipsCount:SetPoint("TOPRIGHT", body, "TOPRIGHT", -DETAIL_PAD, -y)
        y = y + ENTRY_TITLE
        local chipWidth = math.floor((width - CHIP_GAP * (CHIP_COLUMNS - 1)) / CHIP_COLUMNS)
        for index, option in ipairs(grouped) do
            local chip = detail.chips[index] or NewChip(detail)
            chip.option = option
            local column, line = (index - 1) % CHIP_COLUMNS, math.floor((index - 1) / CHIP_COLUMNS)
            chip:ClearAllPoints()
            chip:SetPoint("TOPLEFT", body, "TOPLEFT", DETAIL_PAD + column * (chipWidth + CHIP_GAP),
                -(y + line * (CHIP_H + CHIP_GAP)))
            chip:SetWidth(chipWidth)
            chip:Show()
        end
        local lines = math.ceil(#grouped / CHIP_COLUMNS)
        y = y + lines * CHIP_H + (lines - 1) * CHIP_GAP + 12
        detail.hintText = grouped[1].groupDesc()
        detail.hint:ClearAllPoints()
        detail.hint:SetPoint("TOPLEFT", body, "TOPLEFT", DETAIL_PAD, -y)
        detail.hint:SetWidth(width - 4)
        detail.hint:SetText(detail.hintText)
        y = y + 34 -- room for an explanation of two lines
    end
    for index = #grouped + 1, #detail.chips do
        detail.chips[index]:Hide()
    end

    detail.scroll:SetContentHeight(y + DETAIL_PAD)
    RefreshDetail(false)
end

local function CreateDetail()
    local detail = CreateFrame("Frame", nil, O.window)
    detail:SetPoint("TOPLEFT", O.window, "TOPLEFT", SIDEBAR + PAD + LIST_W + SPLIT_GAP, -HEADER)
    detail:SetPoint("BOTTOMRIGHT", O.window, "BOTTOMRIGHT", -PAD, 18)
    UI.Surface(detail, "panel")
    local pixel = UI.Pixel(detail)

    local scroll = UI.Scroll(detail)
    scroll:SetPoint("TOPLEFT", pixel, -pixel)
    scroll:SetPoint("BOTTOMRIGHT", -pixel, pixel)
    scroll.content:SetWidth(DETAIL_W - 2 * pixel)
    detail.scroll = scroll
    local body = scroll.content

    -- The picture of what the chosen entry does, a scene drawn live.
    detail.stage = UI.Previews.Stage(body, DETAIL_W - 2 * DETAIL_PAD, PICTURE_H)
    detail.stage:SetPoint("TOPLEFT", DETAIL_PAD, -DETAIL_PAD)

    detail.crumb = UI.Text(body, UI.fontSize.metadata, "textMuted")
    detail.crumb:SetWordWrap(false)
    detail.title = UI.Text(body, UI.fontSize.detailTitle, "text", "heading")
    detail.toggle = UI.Toggle(body)
    detail.switch = CreateFrame("Button", nil, body)
    detail.switch:SetSize(56, 40)
    detail.switch:SetScript("OnEnter", function(self) ExplainSwitch(self, detail.current) end)
    detail.switch:SetScript("OnLeave", UI.HideTip)
    detail.switch:SetScript("OnHide", UI.HideTip)
    detail.switch:SetPoint("CENTER", detail.toggle, "CENTER")
    detail.switch:SetScript("OnClick", function()
        local item = detail.current
        if not IsDisabled(item) then
            item.set(not item.get())
        end
    end)
    detail.dropdown = UI.Dropdown(body, true)
    detail.dropdown.open = CreateFrame("Button", nil, detail.dropdown)
    detail.dropdown.open:SetScript("OnEnter", function(self) ExplainSwitch(self, detail.current) end)
    detail.dropdown:TrackButton(detail.dropdown.open)
    detail.dropdown.open:SetAllPoints(detail.dropdown)
    detail.dropdown.open:SetScript("OnClick", function()
        local item = detail.current
        if not IsDisabled(item) then
            UI.OpenMenu(detail.dropdown, item.values(), item.get(), item.set)
        end
    end)
    detail.swatches = UI.Swatches(body, function(value)
        detail.current.set(value)
    end)
    detail.action = UI.Button(body, function()
        detail.current.click()
    end)

    detail.pills = { UI.Pill(body), UI.Pill(body) }
    detail.pills[2]:SetPoint("LEFT", detail.pills[1], "RIGHT", 6, 0)
    detail.desc = UI.Text(body, UI.fontSize.body, "textDim")
    detail.desc:SetSpacing(3)
    detail.off = UI.Text(body, UI.fontSize.metadata, "textMuted")
    detail.boxes = {}
    local first = NewOptionsBox(detail, body)
    detail.optionsTitle, detail.options = first.title, first.frame
    first.title:Hide()
    first.frame:Hide()
    detail.chipsTitle = UI.Text(body, UI.fontSize.section, "listHeading", "semibold")
    detail.chipsCount = UI.Text(body, UI.fontSize.metadata, "textMuted", "medium")
    detail.chipsCount:SetJustifyH("RIGHT")
    detail.hint = UI.Text(body, UI.fontSize.metadata, "textMuted")
    detail.hint:SetSpacing(2)
    detail.chips = {}
    detail:Hide()
    O.window.detail = detail
end

local function BuildSplit()
    local list = UI.Scroll(O.window)
    list:SetPoint("TOPLEFT", O.window, "TOPLEFT", SIDEBAR + PAD, -HEADER)
    list:SetPoint("BOTTOMLEFT", O.window, "BOTTOMLEFT", SIDEBAR + PAD, 18)
    list:SetWidth(LIST_W)
    list.content:SetWidth(LIST_W)
    list:Hide()
    O.window.list = list
    CreateDetail()
end

local function LayoutEntries()
    local list, y = O.window.list, 0
    for index, frame in ipairs(entryFrames) do
        if not frame:IsShown() then break end
        local heading = frame.heading
        if heading then
            if index > 1 then y = y + GROUP_GAP - ENTRY_GAP end
            heading:SetPoint("TOPLEFT", list.content, "TOPLEFT", UI.space.card, -y)
            heading:SetWidth(LIST_W - 2 * UI.space.card)
            y = y + math.max(ENTRY_TITLE, heading:GetStringHeight() + UI.space.action)
        end
        frame:SetPoint("TOPLEFT", list.content, "TOPLEFT", 0, -y)
        y = y + frame.height + ENTRY_GAP
    end
    list:SetContentHeight(y)
end

-- Shows the entries of a settings tab and the chosen one, or hides both.
function RenderSplit(page, tab, shown)
    if not shown then
        if O.window.list then
            O.window.list:SetContentHeight(1) -- the thumbs lie outside the frames
            O.window.list:Hide()
            O.window.detail.scroll:SetContentHeight(1)
            O.window.detail:Hide()
        end
        O.listKey, O.detailKey = nil, nil
        return
    end
    if not O.window.list then
        BuildSplit()
    end
    local list = SplitEntries(tab)
    local where = page.id .. ":" .. tab.id
    if tab.startAtTop and O.listKey ~= where then chosenEntries[where] = nil end
    local chosen = list[1]
    for _, entry in ipairs(list) do
        if entry.item.id == chosenEntries[where] then
            chosen = entry
        end
    end
    chosenEntries[where] = chosen and chosen.item.id or nil

    local content = O.window.list.content
    local titles = 0
    for index, entry in ipairs(list) do
        local heading
        if entry.title then
            titles = titles + 1
            heading = entryTitles[titles]
            if not heading then
                heading = UI.Text(content, UI.fontSize.section, "listHeading", "semibold")
                entryTitles[titles] = heading
            end
            heading:SetText(entry.title)
            heading:Show()
        end
        local frame = entryFrames[index]
        if not frame then
            frame = CreateEntry(content)
            entryFrames[index] = frame
        end
        frame.entry = entry
        frame.divider:SetShown(index > 1 and not entry.title)
        frame.chosen = entry == chosen
        frame.hover:Hide()
        frame.heading = heading
        EntryRefresh(frame, false)
        frame:Show()
    end
    for index = #list + 1, #entryFrames do
        entryFrames[index]:Hide()
    end
    for index = titles + 1, #entryTitles do
        entryTitles[index]:Hide()
    end
    O.window.list:Show()
    LayoutEntries()
    if where ~= O.listKey then
        O.listKey = where
        O.window.list:ScrollToTop()
    end

    O.window.detail:SetShown(chosen ~= nil)
    if chosen then
        ShowEntry(chosen)
        local key = where .. ":" .. chosen.item.id
        if key ~= O.detailKey then
            O.detailKey = key
            O.window.detail.scroll:ScrollToTop()
        end
    end
end

-- Refreshes the entries and the chosen one in place.
function RefreshSplit(animate)
    if not O.window.list or not O.window.list:IsShown() then
        return
    end
    local resized = false
    for _, frame in ipairs(entryFrames) do
        if frame:IsShown() and EntryRefresh(frame, animate) then resized = true end
    end
    if resized then LayoutEntries() end
    for _, row in ipairs(detailRows) do
        if row:IsShown() then
            RowRefresh(row, animate)
        end
    end
    RefreshDetail(animate)
end

function ChooseEntry(id)
    local page = pages[O.currentPage]
    chosenEntries[page.id .. ":" .. CurrentTab(page).id] = id
    O.Render()
end

O.RenderSplit, O.RefreshSplit = RenderSplit, RefreshSplit
