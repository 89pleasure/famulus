-- The sidebar: logo, search, a card per main feature, and the addon's own pages.

local _, ns = ...
local L = ns.L
local UI = ns.UI
local O = UI.Options

local SIDEBAR, HEIGHT, HEAD, NAV_ROW = O.SIDEBAR, O.HEIGHT, O.HEAD, O.NAV_ROW
local pages, pageOrder, selectedTabs, navButtons, embers = O.pages, O.pageOrder, O.selectedTabs, O.navButtons, O.embers
local AreaOn = O.AreaOn
local TILE, CARD_HEIGHT, CARD_GAP = 26, 48, UI.space.action

-- The icon and count are one shortcut. The rest of the card remembers its tab.
local function NavShortcut(button, page)
    local chronicle, exchange = page.id == "chronicle", page.id == "exchange"
    local badge = CreateFrame("Button", nil, button)
    badge:SetPoint("RIGHT", -8, 0)
    badge:SetHeight(32)
    badge.count = UI.Text(badge, UI.fontSize.metadata, "accent", "medium")
    badge.count:SetPoint("RIGHT", -6, 0)
    badge.icon = UI.Icon(badge, chronicle and "sparkle" or exchange and "backpack" or "fire", UI.iconSize.action, "accent")
    badge.icon:SetPoint("RIGHT", badge.count, "LEFT", -4, 0)
    local function hideTip(self)
        self.hovered = false
        UI.Ink(self.count, "accent")
        UI.HideTip(self)
    end
    badge:SetScript("OnEnter", function(self)
        self.hovered = true
        UI.Ink(self.count, "text")
        UI.ShowTip(self, self.note)
    end)
    badge:SetScript("OnLeave", hideTip)
    badge:SetScript("OnHide", hideTip)
    badge:SetScript("OnClick", function(self)
        hideTip(self)
        if chronicle then selectedTabs.chronicle = "friends" end
        O.SelectPage(page.id, chronicle and "new" or exchange and "help" or nil)
    end)
    function badge:Refresh(count)
        self:SetShown(count > 0)
        self.count:SetText(count > 0 and tostring(count) or "")
        self:SetWidth(count > 0 and 32 + math.ceil(UI.TextWidth(self.count)) or 1)
        if count > 0 then
            self.tip = (chronicle and ns.Plural("c_unread", count) or exchange and ns.Plural("ui_exchange_count_help", count)
                or ns.Plural("ui_ready_count", count)):format(count)
            self.note = chronicle and L.c_open_unread or exchange and L.ui_exchange_help or L.ui_ready_open_tab
            if self.hovered then
                UI.ShowTip(self, self.note)
            end
        end
    end
    badge:Hide()
    return badge
end

-- The sidebar lists the pages: the main features at the top (a switched-off
-- one greyed and marked OFF), the addon's own pages at the bottom.
local function RefreshButton(id, searching)
    local button, page = navButtons[id], pages[id]
    local selected = not searching and id == O.currentPage
    if button.selected == nil or not button:IsVisible() then
        button.fill:SetShown(selected)
    elseif button.selected ~= selected then
        button.fill:Fade(selected)
    end
    button.selected = selected
    button.bar:SetShown(selected)
    button.label:SetText(page.title())
    UI.Ink(button.label, selected and "text" or "textDim")
    if page.area then
        button.ground:Set(selected and "chosen" or nil)
        button.icon:SetDesaturated(not selected)
        UI.Tint(button.icon, selected and "gameArt" or "textDim")
    else
        UI.Tint(button.icon, selected and "accent" or "textMuted")
    end
    if page.area then
        local on = AreaOn(page.area)
        button.label:SetAlpha(on and 1 or UI.disabledAlpha)
        button.icon:SetAlpha(on and 1 or UI.disabledAlpha)
        local count = on and page.count and page.count()
        if button.shortcut then
            button.shortcut:Refresh(count or 0)
        else
            button.count:SetText(count and tostring(count) or "")
        end
        button.pill:SetShown(not on)
        button.pill:Set(L.ui_category_off, false)
        local badge = not on and button.pill or button.shortcut or button.count
        button.label:SetPoint("RIGHT", badge, "LEFT", -8, 0)
        -- Fit single words beside wide counts. Longer phrases can still wrap.
        local right = not on and 10 or button.shortcut and 8 or 14
        local badgeWidth = badge == button.count and UI.TextWidth(badge) or badge:GetWidth()
        local room = button:GetWidth() - (UI.space.card + TILE + UI.space.action) - 8 - right - badgeWidth
        for size = UI.fontSize.navigation, UI.fontSize.fitMinimum, -1 do
            if button.labelSize ~= size then
                UI.SetFont(button.label, size)
                button.labelSize = size
            end
            if UI.TextWidth(button.label) <= room then break end
        end
    end
    if button.dot then
        UI.SetDot(button.dot, nil, page.dot())
    end
end

local function RefreshNav(only)
    local searching = O.searchText ~= ""
    if only then return RefreshButton(only, searching) end
    for _, id in ipairs(pageOrder) do RefreshButton(id, searching) end
    O.window.tagline:SetText(L.ui_tagline)
end

-- The page heading and its navigation card use the same inset and icon crop.
function O.AreaTile(parent, size)
    local tile = CreateFrame("Frame", nil, parent)
    tile:SetSize(size, size)
    UI.Surface(tile, "control")
    local inset = UI.Pixel(tile)
    local icon = tile:CreateTexture(nil, "ARTWORK")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon:SetPoint("TOPLEFT", inset, -inset)
    icon:SetPoint("BOTTOMRIGHT", -inset, inset)
    return tile, icon
end

-- A page's entry in the sidebar. A main feature is a card: its icon on a
-- tile, its name and a count or shortcut on the right. The addon's own pages
-- are plain rows with icon and name. The chosen one: the accent fading out to
-- the right, and a glowing bar at its left edge.
local function CreateNavButton(parent, page)
    local width, height = SIDEBAR - 2 * UI.space.card, page.area and CARD_HEIGHT or NAV_ROW
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width, height)
    button.navId = page.id

    if page.area then
        button.ground = UI.Surface(button, "card", { navigation = true })
    end
    button.fill = UI.Rect(button, "navFade", { sublevel = 2, inset = page.area and UI.Pixel(button) or 0 })
    button.fill:SetGradient("HORIZONTAL", "navFade", "accentFadeEnd")
    button.fill:Hide()
    local hover = UI.Rect(button, "hover", { sublevel = 3 })
    hover:Hide()

    button.bar = CreateFrame("Frame", nil, button)
    button.bar:SetSize(3, page.area and TILE or height - 16)
    button.bar:SetPoint("LEFT")
    local stroke = button.bar:CreateTexture(nil, "ARTWORK")
    stroke:SetAllPoints(button.bar)
    UI.Shade(stroke, "VERTICAL", "accent2", "accent")
    UI.Shadow(button.bar, 6, 0, "accentGlow")
    button.bar:Hide()

    if page.area then
        local tile, icon = O.AreaTile(button, TILE)
        tile:SetPoint("LEFT", UI.space.card, 0)
        button.icon = icon
        icon:SetTexture(UI.gameIcons["area_" .. page.id])
        if page.shortcut then
            button.shortcut = NavShortcut(button, page)
            button.count = button.shortcut.count
        else
            button.count = UI.Text(button, UI.fontSize.metadata, "textMuted", "medium")
            button.count:SetPoint("RIGHT", -14, 0)
            button.count:SetJustifyH("RIGHT")
            button.count:SetJustifyV("MIDDLE")
        end
        button.pill = UI.Pill(button) -- "OFF" in place of the number
        button.pill:SetPoint("RIGHT", -10, 0)
        button.label = UI.Text(button, UI.fontSize.navigation, "textDim")
        button.labelSize = UI.fontSize.navigation
        button.label:SetPoint("LEFT", tile, "RIGHT", UI.space.action, 0)
        button.label:SetJustifyV("MIDDLE")
        button.label:SetWordWrap(true)
    else
        button.icon = UI.Icon(button, page.icon, UI.iconSize.action, "textMuted")
        button.icon:SetPoint("LEFT", UI.space.panel, 0)
        button.label = UI.Text(button, UI.fontSize.secondaryNavigation, "textDim")
        button.label:SetPoint("LEFT", button.icon, "RIGHT", UI.space.action, 0)
        button.label:SetJustifyV("MIDDLE")
        if page.dot then
            button.dot = UI.GlowDot(button, 6)
            button.dot:SetPoint("RIGHT", -14, 0)
        end
    end

    button:SetScript("OnEnter", function(self)
        if not self.selected then
            hover:Fade(true)
        end
    end)
    button:SetScript("OnLeave", function()
        hover:Fade(false)
    end)
    button:SetScript("OnClick", function()
        hover:Hide()
        O.SelectPage(page.id)
    end)
    navButtons[page.id] = button
    return button
end

-- The sidebar's dark ground is drawn on the window itself, so
-- that the grain lies over it as over the content. left, top, right,
-- bottom: from the window's top left corner.
local function Ground(left, top, right, bottom)
    local piece = O.window:CreateTexture(nil, "BACKGROUND", nil, 2)
    piece:SetPoint("TOPLEFT", O.window, "TOPLEFT", left, -top)
    piece:SetPoint("BOTTOMRIGHT", O.window, "TOPLEFT", right, -bottom)
    UI.Paint(piece, "sidebar")
    return piece
end

local function BuildSidebar()
    local sidebar = CreateFrame("Frame", nil, O.window)
    sidebar:SetPoint("TOPLEFT")
    sidebar:SetPoint("BOTTOMLEFT")
    sidebar:SetWidth(SIDEBAR)
    local pixel = UI.Pixel(O.window)
    Ground(pixel, pixel, SIDEBAR - pixel, HEIGHT - pixel)
    -- The logo sits on the sidebar's ground; a line parts it from the content.
    local edge = UI.VLine(sidebar, "mainDivider")
    edge:SetPoint("TOPRIGHT", 0, -pixel)
    edge:SetPoint("BOTTOMRIGHT")

    -- A soft glow in the accent colour behind the logo. It is one round
    -- spot, much larger than the corner it sits in, cut at the sidebar's edge.
    local SPOT = { left = -116, top = -136, width = 400, height = 360 }
    local function Haze(left, top, right, bottom)
        local piece = O.window:CreateTexture(nil, "BACKGROUND", nil, 3)
        piece:SetTexture(UI.media.shadow)
        piece:SetPoint("TOPLEFT", O.window, "TOPLEFT", left, -top)
        piece:SetPoint("BOTTOMRIGHT", O.window, "TOPLEFT", right, -bottom)
        piece:SetTexCoord(
            (left - SPOT.left) / SPOT.width,
            (right - SPOT.left) / SPOT.width,
            (top - SPOT.top) / SPOT.height,
            (bottom - SPOT.top) / SPOT.height
        )
        UI.Tint(piece, "accentHaze")
        return piece
    end
    local hazeBottom = SPOT.top + SPOT.height
    Haze(pixel, pixel, SIDEBAR - pixel, hazeBottom)

    -- A few sparks that rise behind the entries.
    embers[#embers + 1] = UI.Embers(sidebar, 7, 0, SIDEBAR, HEIGHT, 11)

    -- Logo: the flame, at the sidebar's top. It is a picture with
    -- its own colours and glow and looks the same in every scheme.
    local logo = CreateFrame("Frame", nil, O.window)
    logo:SetSize(40, 40)
    logo:SetPoint("TOPLEFT", UI.space.panel, -(HEAD - 40) / 2)
    local picture = logo:CreateTexture(nil, "ARTWORK")
    picture:SetTexture(UI.media.logo)
    picture:SetAllPoints(logo)

    local wordmark = UI.Text(logo, UI.fontSize.wordmark, "text", "heading")
    wordmark:SetPoint("TOPLEFT", logo, "TOPRIGHT", 8, 0)
    wordmark:SetText("Famulus")

    O.window.tagline = UI.Text(logo, UI.fontSize.caption, "textMuted")
    O.window.tagline:SetPoint("TOPLEFT", wordmark, "BOTTOMLEFT", 0, -UI.space.text)

    -- The search at the top; below it the main features, the addon's own
    -- pages at the bottom.
    O.window.search = UI.SearchBox(sidebar, function(text)
        if text ~= O.searchText then
            O.searchText = text
            O.searchQuery = text ~= "" and ns.Lower(text) or nil
            if O.window:IsShown() then O.Render() end
        end
    end)
    O.window.search:SetPoint("TOPLEFT", UI.space.panel, -HEAD - UI.space.panel)
    O.window.search:SetPoint("TOPRIGHT", -UI.space.panel, -HEAD - UI.space.panel)

    local top, bottom = HEAD + 2 * UI.space.panel + O.window.search:GetHeight(), UI.space.card
    for index = #pageOrder, 1, -1 do
        local page = pages[pageOrder[index]]
        local button = CreateNavButton(sidebar, page)
        if page.bottom then
            button:SetPoint("BOTTOMLEFT", 12, bottom)
            bottom = bottom + NAV_ROW + 2
        end
    end
    for _, id in ipairs(pageOrder) do
        if not pages[id].bottom then
            navButtons[id]:SetPoint("TOPLEFT", 12, -top)
            top = top + navButtons[id]:GetHeight() + CARD_GAP
        end
    end
    local line = UI.Line(sidebar, "mainDivider")
    line:SetPoint("BOTTOMLEFT", UI.space.panel, bottom + UI.space.action)
    line:SetPoint("BOTTOMRIGHT", -UI.space.panel, bottom + UI.space.action)

    O.window.sidebar = sidebar
end

O.RefreshNav, O.Ground, O.BuildSidebar = RefreshNav, Ground, BuildSidebar
