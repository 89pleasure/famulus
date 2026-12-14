-- The sidebar: logo, search, a card per main feature, the addon's own pages
-- and who is online.

local _, ns = ...
local L = ns.L
local UI = ns.UI
local O = UI.Options

local SIDEBAR, HEIGHT, HEAD, NAV_ROW = O.SIDEBAR, O.HEIGHT, O.HEAD, O.NAV_ROW
local pages, pageOrder, selectedTabs, navButtons, embers = O.pages, O.pageOrder, O.selectedTabs, O.navButtons, O.embers
local AreaOn = O.AreaOn

-- The icon and count are one shortcut. The rest of the card remembers its tab.
local function NavShortcut(button, page)
    local chronicle = page.id == "chronicle"
    local badge = CreateFrame("Button", nil, button)
    badge:SetPoint("RIGHT", -8, 0)
    badge:SetHeight(32)
    badge.count = UI.Text(badge, 12, "accent", "semibold")
    badge.count:SetPoint("RIGHT", -6, 0)
    badge.icon = UI.Icon(badge, chronicle and "sparkle" or "fire", 16, "accent")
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
        selectedTabs[page.id] = chronicle and "friends" or "readiness"
        O.SelectPage(page.id, chronicle and "new" or nil)
    end)
    function badge:Refresh(count)
        self:SetShown(count > 0)
        self.count:SetText(count > 0 and tostring(count) or "")
        self:SetWidth(count > 0 and 32 + math.ceil(UI.TextWidth(self.count)) or 1)
        if count > 0 then
            self.tip = (chronicle and ns.Plural("c_unread", count) or ns.Plural("ui_ready_count", count)):format(count)
            self.note = chronicle and L.c_open_unread or L.ui_ready_open_tab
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
local function RefreshNav()
    local searching = O.searchText ~= ""
    for _, id in ipairs(pageOrder) do
        local button, page = navButtons[id], pages[id]
        local selected = not searching and id == O.currentPage
        button.selected = selected
        button.fill:SetShown(selected)
        button.bar:SetShown(selected)
        button.label:SetText(page.title())
        UI.Ink(button.label, selected and "text" or "textDim")
        if page.area then
            button.icon:SetDesaturated(not selected)
            UI.Tint(button.icon, selected and "gameArt" or "textDim")
        else
            UI.Tint(button.icon, selected and "accent" or "textMuted")
        end
        if page.area then
            local on = AreaOn(page.area)
            button.label:SetAlpha(on and 1 or 0.45)
            button.icon:SetAlpha(on and 1 or 0.45)
            local count = on and page.count and page.count()
            if button.shortcut then
                button.shortcut:Refresh(count or 0)
            else
                button.count:SetText(count and tostring(count) or "")
            end
            button.pill:SetShown(not on)
            button.pill:Set(L.ui_category_off, false)
        end
        if button.dot then
            UI.SetDot(button.dot, nil, page.dot())
        end
    end
    O.window.tagline:SetText(L.ui_tagline)
    O.window.online:Refresh()
end

-- A page's entry in the sidebar. A main feature is a card: its icon on a
-- tile, its name and a count or shortcut on the right. The addon's own pages
-- are plain rows with icon and name. The chosen one: the accent fading out to
-- the right, and a glowing bar at its left edge.
local function CreateNavButton(parent, page)
    local width, height = SIDEBAR - 24, page.area and 64 or NAV_ROW -- a main feature is a card
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width, height)
    button.navId = page.id

    if page.area then
        UI.Surface(button, "card")
    end
    button.fill = UI.Rect(button, "accentFade", { sublevel = 2 })
    button.fill:SetGradient("HORIZONTAL", "accentFade", "accentFadeEnd")
    button.fill:Hide()
    local hover = UI.Rect(button, "hover", { sublevel = 3 })
    hover:Hide()

    button.bar = CreateFrame("Frame", nil, button)
    button.bar:SetSize(3, height - (page.area and 28 or 16))
    button.bar:SetPoint("LEFT")
    local stroke = button.bar:CreateTexture(nil, "ARTWORK")
    stroke:SetAllPoints(button.bar)
    UI.Shade(stroke, "VERTICAL", "accent2", "accent")
    UI.Shadow(button.bar, 6, 0, "accentGlow")
    button.bar:Hide()

    if page.area then
        local tile = CreateFrame("Frame", nil, button)
        tile:SetSize(34, 34)
        tile:SetPoint("LEFT", 10, 0)
        UI.Surface(tile, "control") -- a light frame, or the icon's edge is lost
        -- The area's icon of the game, cut out of its frame, filling the tile
        -- inside its frame: grey until the area is chosen (RefreshNav).
        local inset = UI.Pixel(tile)
        button.icon = tile:CreateTexture(nil, "ARTWORK")
        button.icon:SetTexture(UI.gameIcons["area_" .. page.id])
        button.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        button.icon:SetPoint("TOPLEFT", inset, -inset)
        button.icon:SetPoint("BOTTOMRIGHT", -inset, inset)
        if page.id == "campfire" or page.id == "chronicle" then
            button.shortcut = NavShortcut(button, page)
            button.count = button.shortcut.count
        else
            button.count = UI.Text(button, 12, "textMuted", "semibold")
            button.count:SetPoint("RIGHT", -14, 0)
            button.count:SetJustifyH("RIGHT")
            button.count:SetJustifyV("MIDDLE")
        end
        button.pill = UI.Pill(button) -- "OFF" in place of the number
        button.pill:SetPoint("RIGHT", -10, 0)
        button.label = UI.Text(button, 14, "textDim", "heading")
        button.label:SetPoint("LEFT", tile, "RIGHT", 10, 0)
        button.label:SetPoint("RIGHT", button.shortcut or button.count, "LEFT", -8, 0)
        button.label:SetJustifyV("MIDDLE")
    else
        button.icon = UI.Icon(button, page.icon, 16, "textMuted")
        button.icon:SetPoint("LEFT", 14, 0)
        button.label = UI.Text(button, 13, "textDim", "medium")
        button.label:SetPoint("LEFT", button.icon, "RIGHT", 10, 0)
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
    local edge = UI.VLine(sidebar, "divider")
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
    logo:SetPoint("TOPLEFT", 15, -(HEAD - 40) / 2)
    local picture = logo:CreateTexture(nil, "ARTWORK")
    picture:SetTexture(UI.media.logo)
    picture:SetAllPoints(logo)

    local wordmark = UI.Text(logo, 16, "text", "heading")
    wordmark:SetPoint("TOPLEFT", logo, "TOPRIGHT", 8, -4)
    wordmark:SetText("Famulus")

    O.window.tagline = UI.Text(logo, 11, "textMuted")
    O.window.tagline:SetPoint("TOPLEFT", wordmark, "BOTTOMLEFT", 0, -3)

    -- The search at the top; below it the main features, the addon's own
    -- pages at the bottom.
    O.window.search = UI.SearchBox(sidebar, function(text)
        text = strtrim(text)
        if text ~= O.searchText then
            O.searchText = text
            O.Render()
        end
    end)
    O.window.search:SetPoint("TOPLEFT", 16, -HEAD - 16)
    O.window.search:SetPoint("TOPRIGHT", -16, -HEAD - 16)

    local top, bottom = HEAD + 64, 12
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
            top = top + navButtons[id]:GetHeight() + 8
        end
    end
    local line = UI.Line(sidebar, "divider")
    line:SetPoint("BOTTOMLEFT", 20, bottom + 6)
    line:SetPoint("BOTTOMRIGHT", -20, bottom + 6)

    -- Who of friends and guild is playing right now, in the room the areas
    -- leave; a click opens Campfire › Nearby. Only while the campfire's
    -- area is on; the lists are read only while "Nearby" is.
    local online = UI.OnlineNow(sidebar, SIDEBAR - 24, function()
        selectedTabs.campfire = "nearby"
        O.SelectPage("campfire")
    end)
    online:SetPoint("TOPLEFT", 12, -(top + 8))
    local look -- one reading of the lists per moment, however often the sidebar is drawn
    function online:Refresh()
        self:SetShown(ns:IsCategoryEnabled("campfire"))
        local feature = ns.features.nearbyFriends
        if not self:IsShown() or not (feature and feature.enabled) then
            look = nil
            self:Set({ title = L.ui_online_title, note = L.ui_online_off:format(L.f_nearbyFriends) })
            return
        end
        local at = GetTime()
        if not (look and look.at == at) then
            ns.NearbyService.Ask() -- a fresh guild roster, at most every ten seconds
            local people, here, level = ns.NearbyService.People(feature:Get("guild"))
            local list = {}
            local readiness = ns.features.readiness
            for _, person in ipairs(people) do
                -- Whoever is in the group or out of reach is no one to ask now.
                if not person.grouped and not person.out then
                    list[#list + 1] = {
                        label = ns.AliasService.Short(person.name),
                        class = person.class,
                        place = person.zone or L.ui_near_nowhere,
                        here = here ~= nil and person.zone == here,
                        ready = readiness ~= nil and readiness.Of(person.full or person.name) ~= nil,
                        apart = (person.level and level) and math.abs(person.level - level) or 1000,
                    }
                end
            end
            -- Here first, then the nearest level, then by name.
            table.sort(list, function(a, b)
                if a.here ~= b.here then
                    return a.here
                elseif a.apart ~= b.apart then
                    return a.apart < b.apart
                end
                return a.label < b.label
            end)
            look = { at = at, list = list }
        end
        local list, shown = look.list, {}
        for index = 1, math.min(#list, UI.ONLINE_MOST) do
            shown[index] = list[index]
        end
        local rest = #list - #shown
        self:Set({
            title = L.ui_online_title,
            count = #list > 0 and tostring(#list) or nil,
            people = shown,
            note = #list == 0 and L.ui_online_none or nil,
            more = rest > 0 and ns.Plural("ui_online_more", rest):format(rest) or nil,
        })
    end
    O.window.online = online
    O.window.sidebar = sidebar
end

O.RefreshNav, O.Ground, O.BuildSidebar = RefreshNav, Ground, BuildSidebar
