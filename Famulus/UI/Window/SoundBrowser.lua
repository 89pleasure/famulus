-- /fam sounds. One reusable page of rows, built only on demand.
local _, ns = ...
local UI, L, sounds = ns.UI, ns.L, ns.SoundService
local browser = {}
UI.SoundBrowser = browser
local frame, results, query, favoritesOnly, page
local COUNT = 9

local function Draw()
    local pages = math.max(1, math.ceil(#results / COUNT))
    page = math.max(1, math.min(page, pages))
    frame.previous:SetDisabled(page == 1)
    frame.next:SetDisabled(page == pages)
    frame.pages:SetText(page .. " / " .. pages)
    frame.empty:SetShown(#results == 0)
    frame.filter:SetLabel(favoritesOnly and L.ui_exchange_all or L.ui_sounds_favorites)
    frame.short.toggle:Set(ns.global.hideShortSounds)
    local favorites = sounds.Favorites()
    for i, row in ipairs(frame.rows) do
        local entry = results[(page - 1) * COUNT + i]
        row:SetShown(entry ~= nil)
        if entry then
            row.id = entry.id
            row.number:SetText(tostring(entry.id))
            row.name:SetText(entry.name)
            row.favorite:SetTone(favorites[entry.id] and "accent" or "textMuted")
            row.favorite:SetLabel(favorites[entry.id] and L.ui_sounds_remove or L.ui_sounds_add)
            row.play:SetLabel(L.ui_sounds_play)
            row.click:SetLabel(L.ui_sounds_click)
        end
    end
end

local function Search()
    results = sounds.Search(query, favoritesOnly)
    Draw()
end

local function Stop()
    sounds.Stop()
    frame.status:SetText("")
end

local function Preview(row, click)
    local id = tostring(row.id)
    frame.status:SetText(id .. "  " .. row.name:GetText())
    sounds.Preview(row.id, click, function()
        frame.status:SetText(id .. "  " .. L.ui_sounds_failed)
    end, Search)
end

local function Row(i)
    local row = CreateFrame("Frame", nil, frame)
    row:SetPoint("TOPLEFT", 24, -120 - (i - 1) * 46)
    row:SetSize(772, 44)
    row:EnableMouse(true)
    row.favorite = UI.Button(row, function()
        local favorites = sounds.Favorites()
        favorites[row.id] = not favorites[row.id] or nil
        Search()
    end, "ghost", "heart")
    row.favorite:SetIconOnly(34)
    row.favorite:SetPoint("LEFT")
    row.number = UI.Text(row, UI.fontSize.body, "accent")
    row.number:SetPoint("LEFT", 42, 0)
    row.name = UI.Text(row, UI.fontSize.caption, "text")
    row.name:SetPoint("LEFT", 124, 0)
    row.name:SetWordWrap(false)
    row.name:SetMaxLines(1)
    UI.OverflowTip(row, row.name)
    row.click = UI.Button(row, function() Preview(row, true) end)
    row.click:SetPoint("RIGHT")
    row.play = UI.Button(row, function() Preview(row, false) end)
    row.play:SetPoint("RIGHT", row.click, "LEFT", -8, 0)
    row.name:SetPoint("RIGHT", row.play, "LEFT", -12, 0)
    return row
end

local function Build()
    frame = CreateFrame("Frame", nil, UIParent)
    frame:Hide()
    frame:SetSize(820, 604)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    UI.Surface(frame, "window", { border = "windowBorder" })
    UI.WatchViewport(frame, function() UI.FitWindow(frame) end)
    frame.title = UI.Text(frame, UI.fontSize.detailTitle, "text", "heading")
    frame.title:SetPoint("TOPLEFT", 24, -20)
    frame.close = UI.CloseButton(frame, function() frame:Hide() end, 26, -24, -14)
    frame.short = CreateFrame("Button", nil, frame)
    frame.short:SetPoint("TOPRIGHT", -80, -14)
    frame.short:SetHeight(34)
    frame.short.toggle = UI.Toggle(frame.short)
    frame.short.toggle:SetPoint("RIGHT")
    frame.short.label = UI.Text(frame.short, UI.fontSize.control, "text")
    frame.short.label:SetPoint("RIGHT", frame.short.toggle, "LEFT", -10, 0)
    frame.short:SetScript("OnClick", function()
        ns.global.hideShortSounds = not ns.global.hideShortSounds or nil
        page = 1
        Search()
    end)
    frame.filter = UI.Button(frame, function()
        favoritesOnly, page = not favoritesOnly, 1
        Search()
    end, "secondary", "heart")
    frame.filter:SetPoint("TOPRIGHT", -24, -66)
    frame.search = UI.SearchBox(frame, function(text)
        query, page = text, 1
        Search()
    end)
    frame.search:SetPoint("LEFT", frame, "TOPLEFT", 24, -66 - UI.controlHeight / 2)
    frame.search:SetPoint("RIGHT", frame.filter, "LEFT", -12, 0)
    frame.empty = UI.Text(frame, UI.fontSize.body, "textDim")
    frame.empty:SetPoint("CENTER")
    frame.rows = {}
    for i = 1, COUNT do frame.rows[i] = Row(i) end
    frame.stop = UI.Button(frame, Stop, "primary")
    frame.stop:SetPoint("BOTTOMLEFT", 24, 20)
    frame.next = UI.Button(frame, function() page = page + 1 Draw() end)
    frame.next:SetPoint("BOTTOMRIGHT", -24, 20)
    frame.pages = UI.Text(frame, UI.fontSize.caption, "textDim")
    frame.pages:SetPoint("CENTER", frame.next, "LEFT", -52, 0)
    frame.previous = UI.Button(frame, function() page = page - 1 Draw() end)
    frame.previous:SetPoint("RIGHT", frame.next, "LEFT", -104, 0)
    frame.status = UI.Text(frame, UI.fontSize.caption, "textDim")
    frame.status:SetPoint("LEFT", frame.stop, "RIGHT", 12, 0)
    frame.status:SetPoint("RIGHT", frame.previous, "LEFT", -12, 0)
    frame.status:SetWordWrap(false)
    frame:EnableMouseWheel(true)
    frame:SetScript("OnMouseWheel", function(_, delta)
        page = page + (delta > 0 and -1 or 1)
        Draw()
    end)
    frame:SetScript("OnHide", function()
        frame.search.edit:ClearFocus()
        Stop()
    end)
end

function browser.Toggle()
    if not ns:IsDevMode() then
        ns:Print(L.msg_dev_off .. " /fam dev")
        return
    end
    if frame and frame:IsShown() then frame:Hide() return end
    query, favoritesOnly, page = "", false, 1
    if not frame then Build() end
    frame.title:SetText(L.ui_sounds_title)
    frame.short.label:SetText(L.ui_sounds_short)
    frame.short:SetWidth(frame.short.label:GetStringWidth() + 48)
    frame.search.placeholder:SetText(L.ui_sounds_search)
    frame.empty:SetText(L.ui_sounds_empty)
    frame.stop:SetLabel(L.ui_sounds_stop)
    frame.previous:SetLabel("<")
    frame.next:SetLabel(">")
    frame.search.edit:SetText("")
    Search()
    UI.FitWindow(frame)
    frame:Show()
    frame.search.edit:SetFocus()
end

function browser.Frame()
    return frame
end
