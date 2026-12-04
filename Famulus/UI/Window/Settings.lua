-- The Settings page's tabs: the entries on the left, the chosen one in full on the right.

local _, ns = ...
local L = ns.L
local UI = ns.UI
local O = UI.Options

local SIDEBAR, PAD, CONTENT_W, HEAD, HEADER = O.SIDEBAR, O.PAD, O.CONTENT_W, O.HEAD, O.HEADER
local pages, CurrentTab = O.pages, O.CurrentTab
local ValueText, RowRefresh, RowSetItem, CreateRow = O.ValueText, O.RowRefresh, O.RowSetItem, O.CreateRow
local RenderSplit, RefreshSplit

---------------------------------------------------------------------------
-- Settings tabs: the entries on the left, the chosen one in full on the
-- right: its main control, status, picture and options. An entry
-- is an item that is no option of another; the options that follow it
-- belong to it.
---------------------------------------------------------------------------

local LIST_W, SPLIT_GAP = 296, 20
local DETAIL_W = CONTENT_W - LIST_W - SPLIT_GAP
local ENTRY_H, ENTRY_GAP, ENTRY_TITLE = 56, 4, 24
local ICON_TILE, ENTRY_TEXT = 30, 54 -- the icon's tile; where the name begins
local DETAIL_PAD, PICTURE_H = 24, 196
local CHIP_H, CHIP_GAP, CHIP_COLUMNS = 34, 8, 3

local entryFrames, entryTitles, detailRows = {}, {}, {}
local chosenEntries = {} -- page:tab -> id of the entry shown in full
local ChooseEntry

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
        return item.desc(), "textMuted"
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
    local alpha = IsDisabled(item) and 0.45 or 1
    frame.label:SetText(item.label())
    UI.Ink(frame.label, frame.chosen and "text" or "textDim")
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
        right = 34
    elseif kind == "select" then
        frame.value:SetText(ValueText(item))
        right = math.min(110, math.ceil(frame.value:GetStringWidth()) + 2)
        frame.value:SetWidth(right)
    elseif kind == "swatch" then
        frame.dot:SetVertexColor(UI.AccentSwatch(item.get()))
        right = 14
    end
    local width = LIST_W - ENTRY_TEXT - 14 - (right > 0 and right + 12 or 0)
    frame.label:SetWidth(width)
    frame.sub:SetWidth(width)

    -- The icon follows selection. The switch and subtitle show the setting.
    frame.icon:SetTexture(UI.media[item.icon] or UI.media.sparkle)
    UI.Tint(frame.icon, frame.chosen and "accent" or "textDim")
    frame.tile:SetColor(frame.chosen and "accentSoft" or "control")

    -- The chosen entry lies on a card, with the accent mark at its left.
    frame.ground:Set(not frame.chosen and "none" or nil)
    frame.mark:SetShown(frame.chosen)
end

-- An entry of the list: name, a line below it and, at the right, its
-- switch, its value or its colour. A click chooses it; the switch has a
-- hit area of its own.
local function CreateEntry(parent)
    local entry = CreateFrame("Button", nil, parent)
    entry:SetSize(LIST_W, ENTRY_H)
    entry:SetFrameLevel(parent:GetFrameLevel() + 2)
    entry.ground = UI.Surface(entry, "card")
    entry.hover = UI.Rect(entry, "hover", { sublevel = 3 })
    entry.hover:Hide()
    entry.mark = entry:CreateTexture(nil, "ARTWORK")
    entry.mark:SetPoint("TOPLEFT", 3, -12)
    entry.mark:SetPoint("BOTTOMLEFT", 3, 12)
    entry.mark:SetWidth(3)
    UI.Paint(entry.mark, "accent")

    -- The icon on a small tile in front of the name.
    local tile = CreateFrame("Frame", nil, entry)
    tile:SetSize(ICON_TILE, ICON_TILE)
    tile:SetPoint("LEFT", 10, 0)
    entry.tile = UI.Rect(tile, "control")
    entry.icon = UI.Icon(tile, "sparkle", 16, "textMuted")
    entry.icon:SetPoint("CENTER")

    entry.label = UI.Text(entry, 13, "text", "medium")
    entry.label:SetPoint("TOPLEFT", ENTRY_TEXT, -11)
    entry.label:SetWordWrap(false)
    entry.sub = UI.Text(entry, 11, "textMuted")
    entry.sub:SetPoint("TOPLEFT", entry.label, "BOTTOMLEFT", 0, -5)
    entry.sub:SetWordWrap(false)

    entry.toggle = UI.Toggle(entry, { quiet = true })
    entry.toggle:SetPoint("RIGHT", -14, 0)
    entry.switch = CreateFrame("Button", nil, entry)
    entry.switch:SetSize(56, ENTRY_H)
    entry.switch:SetPoint("RIGHT")
    entry.switch:SetScript("OnClick", function()
        local item = entry.entry.item
        if not IsDisabled(item) then
            item.set(not item.get())
        end
    end)
    entry.value = UI.Text(entry, 12, "textDim", "medium")
    entry.value:SetPoint("RIGHT", -14, 0)
    entry.value:SetJustifyH("RIGHT")
    entry.value:SetJustifyV("MIDDLE")
    entry.value:SetWordWrap(false)
    entry.dot = UI.Icon(entry, "circle", 14)
    entry.dot:SetPoint("RIGHT", -16, 0)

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
        return detail.toggle, 34
    elseif kind == "select" then
        return detail.dropdown, detail.dropdown:GetWidth()
    elseif kind == "swatch" then
        detail.swatches:SetValues(item.values(), item.get())
        return detail.swatches, detail.swatches:GetWidth()
    elseif kind == "action" then
        -- Room for the longer of its two labels.
        detail.action:SetLabel(item.confirm())
        local wide = detail.action:GetWidth()
        detail.action:SetLabel(item.button())
        return detail.action, math.max(wide, detail.action:GetWidth())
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
    local alpha = IsDisabled(item) and 0.45 or 1
    if item.kind == "toggle" then
        detail.toggle:Set(item.get(), animate)
        detail.toggle:SetAlpha(alpha)
    elseif item.kind == "select" then
        detail.dropdown.text:SetText(ValueText(item))
        detail.dropdown:SetAlpha(alpha)
    elseif item.kind == "swatch" then
        detail.swatches:SetValues(item.values(), item.get())
    elseif item.kind == "action" then
        local armed = item.armed()
        detail.action:SetLabel(armed and item.confirm() or item.button())
        detail.action:SetTone(armed and "danger" or nil)
        detail.action:SetDisabled(not item.usable())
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

-- A heading and below it a block of option rows, which lie a little
-- deeper than the card; one per heading of the chosen entry, never freed.
local function NewOptionsBox(detail, body)
    local box = { rows = {} }
    box.title = UI.Text(body, 12, "textDim", "heading")
    box.frame = CreateFrame("Frame", nil, body)
    UI.Surface(box.frame, "inset")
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

-- Lays out the right part of a settings tab for one entry: its name and
-- control, state and text, then its picture and options.
local function ShowEntry(entry)
    local detail, item = O.window.detail, entry.item
    detail.current = item
    local body = detail.scroll.content
    local width = DETAIL_W - 2 * DETAIL_PAD
    local y = DETAIL_PAD - 2

    -- Above the name, where it belongs: the page's name.
    detail.crumb:ClearAllPoints()
    detail.crumb:SetPoint("TOPLEFT", body, "TOPLEFT", DETAIL_PAD, -y)
    detail.crumb:SetWidth(width)
    detail.crumb:SetText(pages[O.currentPage].title())
    y = y + 20

    -- The control sits on the middle of the name's first line.
    local control, controlWidth = DetailControl(detail, item.kind)
    detail.title:ClearAllPoints()
    detail.title:SetPoint("TOPLEFT", body, "TOPLEFT", DETAIL_PAD, -y)
    detail.title:SetWidth(width - (controlWidth > 0 and controlWidth + 16 or 0))
    detail.title:SetText(item.label())
    if control then
        control:ClearAllPoints()
        control:SetPoint("RIGHT", body, "TOPRIGHT", -DETAIL_PAD, -(y + 11))
    end
    y = y + math.max(22, detail.title:GetStringHeight()) + 12

    -- A pause or failure takes the first line of status, above the saved choice.
    local hasPills = DetailPills(detail)
    local statusHeight = hasPills and (detail.pills[1]:GetHeight() + 10) or 0
    local note = item.note and item.note()
    detail.desc:ClearAllPoints()
    detail.desc:SetPoint("TOPLEFT", body, "TOPLEFT", DETAIL_PAD, -(note and y or y + statusHeight))
    detail.desc:SetWidth(width)
    detail.desc:SetText(note or item.desc())
    UI.Ink(detail.desc, note and "warning" or "textDim")
    local descHeight = detail.desc:GetStringHeight()
    if hasPills then
        local pillsY = note and y + descHeight + 10 or y
        detail.pills[1]:ClearAllPoints()
        detail.pills[1]:SetPoint("TOPLEFT", body, "TOPLEFT", DETAIL_PAD, -pillsY)
    end
    y = y + descHeight + statusHeight

    detail.stage:ClearAllPoints()
    detail.stage:SetPoint("TOPLEFT", body, "TOPLEFT", DETAIL_PAD, -(y + 18))
    if UI.Previews.Show(detail.stage, item.preview) then
        y = y + 18 + PICTURE_H
    end

    local plain, grouped = {}, {}
    for _, option in ipairs(entry.options) do
        local list = option.group and grouped or plain
        list[#list + 1] = option
    end
    -- Options of a switched-off feature stay visible, greyed, with a word why.
    local off = #entry.options > 0 and item.kind == "toggle" and not IsDisabled(item) and not item.get()
    detail.off:SetShown(off)
    if off then
        y = y + 16
        detail.off:ClearAllPoints()
        detail.off:SetPoint("TOPLEFT", body, "TOPLEFT", DETAIL_PAD, -y)
        detail.off:SetWidth(width)
        detail.off:SetText(L.ui_options_off:format(item.label()))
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
        y = y + 24
        box.title:ClearAllPoints()
        box.title:SetPoint("TOPLEFT", body, "TOPLEFT", DETAIL_PAD + 2, -y)
        box.title:SetText(block.title)
        box.title:Show()
        y = y + 22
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
        y = y + 24
        detail.chipsTitle:ClearAllPoints()
        detail.chipsTitle:SetPoint("TOPLEFT", body, "TOPLEFT", DETAIL_PAD + 2, -y)
        detail.chipsTitle:SetText(grouped[1].groupLabel())
        detail.chipsCount:ClearAllPoints()
        detail.chipsCount:SetPoint("TOPRIGHT", body, "TOPRIGHT", -DETAIL_PAD - 2, -y)
        y = y + 22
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
        detail.hint:SetPoint("TOPLEFT", body, "TOPLEFT", DETAIL_PAD + 2, -y)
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
    detail:SetPoint("TOPLEFT", O.window, "TOPLEFT", SIDEBAR + PAD + LIST_W + SPLIT_GAP, -(HEAD + HEADER))
    detail:SetPoint("BOTTOMRIGHT", O.window, "BOTTOMRIGHT", -PAD, 18)
    UI.Surface(detail, "card")
    local pixel = UI.Pixel(detail)
    local sheen = UI.Line(detail, "sheenSoft")
    sheen:SetPoint("TOPLEFT", 10, -pixel)
    sheen:SetPoint("TOPRIGHT", -10, -pixel)

    local scroll = UI.Scroll(detail)
    scroll:SetPoint("TOPLEFT", pixel, -pixel)
    scroll:SetPoint("BOTTOMRIGHT", -pixel, pixel)
    scroll.content:SetWidth(DETAIL_W - 2 * pixel)
    detail.scroll = scroll
    local body = scroll.content

    -- The picture of what the chosen entry does, a scene drawn live.
    detail.stage = UI.Previews.Stage(body, DETAIL_W - 2 * DETAIL_PAD, PICTURE_H)

    detail.crumb = UI.Text(body, 12, "textMuted")
    detail.crumb:SetWordWrap(false)
    detail.title = UI.Text(body, 19, "text", "heading")
    detail.toggle = UI.Toggle(body)
    detail.switch = CreateFrame("Button", nil, body)
    detail.switch:SetSize(56, 40)
    detail.switch:SetPoint("CENTER", detail.toggle, "CENTER")
    detail.switch:SetScript("OnClick", function()
        local item = detail.current
        if not IsDisabled(item) then
            item.set(not item.get())
        end
    end)
    detail.dropdown = UI.Dropdown(body)
    detail.dropdown.open = CreateFrame("Button", nil, detail.dropdown)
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
    detail.desc = UI.Text(body, 13, "textDim")
    detail.desc:SetSpacing(3)
    detail.off = UI.Text(body, 12, "textMuted")
    detail.boxes = {}
    local first = NewOptionsBox(detail, body)
    detail.optionsTitle, detail.options = first.title, first.frame
    first.title:Hide()
    first.frame:Hide()
    detail.chipsTitle = UI.Text(body, 12, "textDim", "heading")
    detail.chipsCount = UI.Text(body, 12, "textMuted", "medium")
    detail.chipsCount:SetJustifyH("RIGHT")
    detail.hint = UI.Text(body, 12, "textMuted")
    detail.hint:SetSpacing(2)
    detail.chips = {}
    detail:Hide()
    O.window.detail = detail
end

local function BuildSplit()
    local list = UI.Scroll(O.window)
    list:SetPoint("TOPLEFT", O.window, "TOPLEFT", SIDEBAR + PAD, -(HEAD + HEADER))
    list:SetPoint("BOTTOMLEFT", O.window, "BOTTOMLEFT", SIDEBAR + PAD, 18)
    list:SetWidth(LIST_W)
    list.content:SetWidth(LIST_W)
    list:Hide()
    O.window.list = list
    CreateDetail()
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
    local chosen = list[1]
    for _, entry in ipairs(list) do
        if entry.item.id == chosenEntries[where] then
            chosen = entry
        end
    end
    chosenEntries[where] = chosen and chosen.item.id or nil

    local content = O.window.list.content
    local y, titles = 0, 0
    for index, entry in ipairs(list) do
        if entry.title then
            titles = titles + 1
            local heading = entryTitles[titles]
            if not heading then
                heading = UI.Text(content, 12, "textDim", "heading")
                entryTitles[titles] = heading
            end
            y = y + (index > 1 and 12 or 0)
            heading:ClearAllPoints()
            heading:SetPoint("TOPLEFT", content, "TOPLEFT", 4, -y)
            heading:SetText(entry.title)
            heading:Show()
            y = y + ENTRY_TITLE
        end
        local frame = entryFrames[index]
        if not frame then
            frame = CreateEntry(content)
            entryFrames[index] = frame
        end
        frame.entry = entry
        frame.chosen = entry == chosen
        frame.hover:Hide()
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
        EntryRefresh(frame, false)
        frame:Show()
        y = y + ENTRY_H + ENTRY_GAP
    end
    for index = #list + 1, #entryFrames do
        entryFrames[index]:Hide()
    end
    for index = titles + 1, #entryTitles do
        entryTitles[index]:Hide()
    end
    O.window.list:Show()
    O.window.list:SetContentHeight(y)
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
    local changedEntry
    for _, frame in ipairs(entryFrames) do
        if frame:IsShown() then
            EntryRefresh(frame, animate)
            local item = frame.entry.item
            if frame.chosen and item.note and O.window.detail.desc:GetText() ~= (item.note() or item.desc()) then
                changedEntry = frame.entry
            end
        end
    end
    if changedEntry then
        -- The reason and the saved choice swap places when availability changes.
        ShowEntry(changedEntry)
        return
    end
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
    O.tidyArmed = false
    O.Render()
end

O.RenderSplit, O.RefreshSplit = RenderSplit, RefreshSplit
