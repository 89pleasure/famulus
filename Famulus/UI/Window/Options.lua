-- The settings window. Built on first open, never before: a player who
-- does not open it pays nothing for it.
--
-- Layout: sidebar (logo, search, one entry per main feature, then the
-- addon's own pages) | introduction, tabs, then cards of rows.
--
-- A page has tabs; a tab has blocks; a block is one card of rows. Every row
-- is described by an "item" (label, help text, getter, setter). Main
-- features ("areas", see Core/Features.lua) get their page from a layout.
-- A settings tab (tab.split) shows its items differently: a list of
-- entries on the left, the chosen one in full on the right.
--
-- The window's parts are files of their own in UI/Window/, loaded before
-- this one: Shared.lua (measures and shared state), Items.lua, Rows.lua,
-- Settings.lua, Sidebar.lua and one file per area in Areas/. This file
-- builds the window, draws it (Render) and keeps it in sync.

local _, ns = ...
local L = ns.L
local UI = ns.UI
local O = UI.Options

local WIDTH, HEIGHT, SIDEBAR, PAD, CONTENT_W = O.WIDTH, O.HEIGHT, O.SIDEBAR, O.PAD, O.CONTENT_W
local HEAD, TABS, HEADER = O.HEAD, O.TABS, O.HEADER
local CLOSE, CLOSE_X = 28, 24 -- clear of the corner bracket
local BOOK_W, RAIL_GAP, RAIL_W = O.BOOK_W, O.RAIL_GAP, O.RAIL_W
local BLOCK_GAP, BLOCK_TITLE = O.BLOCK_GAP, O.BLOCK_TITLE
local pages, pageOrder, selectedTabs = O.pages, O.pageOrder, O.selectedTabs
local rows, cards, embers, layouts = O.rows, O.cards, O.embers, O.layouts
local CurrentTab = O.CurrentTab
local AREA_ICONS, PERSON_ROWS, FELLOW_ROWS = O.AREA_ICONS, O.PERSON_ROWS, O.FELLOW_ROWS
local InfoItem, SettingsTabs = O.InfoItem, O.SettingsTabs
local RowRefresh, RowSetItem, CreateRow, CreateCard = O.RowRefresh, O.RowSetItem, O.CreateRow, O.CreateCard
local RenderSplit, RefreshSplit = O.RenderSplit, O.RefreshSplit
local RefreshNav, BuildSidebar = O.RefreshNav, O.BuildSidebar

local window -- the window, once built (also O.window)
local renderedKey -- page, tab or search the rows were last laid out for
-- (window.drawn: what one drawing builds once. A tab's cards, its book and its
-- rail ask for the same book or the same data; emptied when a drawing begins,
-- see Render.)
local railKey -- page and tab the chronicle's rail was last filled for
-- The welcome page (UI/Window/Welcome.lua): whether it is shown, and the page once built.
-- holdWelcome: the window opens for something asked for (an alias), not for it.
local welcoming, holdWelcome, welcomePage = false, false, nil
-- The news page (UI/Window/NewsPage.lua): whether it is shown, and the page once built.
local newsShown, newsPage = false, nil
local Render, PlayEmbers, SelectPage, RefreshState, OpenWelcome -- forward declarations

local function AddPage(page)
    pages[page.id] = page
    pageOrder[#pageOrder + 1] = page.id
end

O.counts = {
    chronicle = ns.ChronicleService.UnreadCount,
    readiness = O.ReadinessCount,
    exchange = ns.ExchangeService.HelpCount,
    aliases = ns.AliasService.Count,
}

local function BuildPages()
    local shortcuts = {}
    for _, spec in ipairs(O.shortcuts) do shortcuts[spec.id] = spec end
    for _, area in ipairs(ns.areas) do
        local views, settings = layouts[area.id]()
        views[#views + 1] = settings
        AddPage({
            id = area.id,
            area = area,
            icon = AREA_ICONS[area.id] or "sparkle",
            count = O.counts[area.id],
            shortcut = shortcuts[area.id],
            title = function()
                return L["area_" .. area.id]
            end,
            tabs = views,
        })
    end

    AddPage({
        id = "general",
        icon = "gear",
        bottom = true,
        title = function()
            return L.cat_general
        end,
        tabs = SettingsTabs(),
    })

    -- Keep the shortcut searchable without making the overlay a navigation destination.
    local news = {
        {
            kind = "action",
            id = "news",
            label = function()
                return L.about_news
            end,
            desc = function()
                return L.about_news_value:format(ns.NewsService.RELEASE)
            end,
            button = function()
                return L.about_news_button
            end,
            usable = function()
                return true
            end,
            click = function()
                ns:ShowNews()
            end,
        },
    }
    AddPage({
        id = "news",
        icon = "sparkle",
        bottom = true,
        dot = ns.NewsService.Unread,
        title = news[1].label,
        open = news[1].click,
        tabs = { { id = "news", blocks = function() return { { items = news } } end } },
    })

    local about = {
        InfoItem("version", function()
            return ns.version
        end),
        InfoItem("commands", function()
            return L.about_commands_value
        end),
        -- The welcome page once more, to switch the main features on later.
        {
            kind = "action",
            id = "welcome",
            label = function()
                return L.about_welcome
            end,
            desc = function()
                return L.about_welcome_value
            end,
            button = function()
                return L.about_welcome_button
            end,
            usable = function()
                return true
            end,
            click = function()
                OpenWelcome()
            end,
        },
        -- What helps to find a bug, ready to copy into an issue (UI/Window/Report.lua).
        {
            kind = "action",
            id = "report",
            label = function()
                return L.about_report
            end,
            desc = function()
                return L.about_report_value
            end,
            button = function()
                return L.about_report_button
            end,
            usable = function()
                return true
            end,
            click = function()
                ns:ShowBugReport()
            end,
        },
    }
    AddPage({
        id = "about",
        icon = "info",
        bottom = true,
        title = function()
            return L.cat_about
        end,
        tabs = {
            {
                id = "about",
                settings = {},
                blocks = function()
                    return { { items = about } }
                end,
            },
        },
    })
end

-- Search covers every tab of every page; hits are grouped by where they
-- live, one card per tab.
local function SearchBlocks(query)
    local blocks, total = {}, 0
    for _, id in ipairs(pageOrder) do
        local page = pages[id]
        local pageTitle = page.title()
        for _, tab in ipairs(page.tabs) do
            -- A switched-off feature is left out; its switch in the settings is not.
            if not tab.category or ns:IsCategoryEnabled(tab.category) then
                local where = pageTitle
                local tabTitle = #page.tabs > 1 and tab.label()
                if tabTitle and tabTitle ~= pageTitle then
                    where = pageTitle .. "  ·  " .. tabTitle
                end
                local context = ns.Lower(where)
                local hits, people, more = {}, 0, 0
                -- A tab that shows only part of a long list searches all of it.
                for _, block in ipairs(tab.search and tab.search() or tab.blocks()) do
                    for _, item in ipairs(block.items) do
                        if item.kind ~= "info" and item.kind ~= "aliasEdit" then
                            -- An item whose help text changes (a list of names) says what to search in.
                            local text = item.find and item.find() or (item.label() .. " " .. item.desc())
                            -- A person is found by their own row, not by the name of the page:
                            -- "f" would find every fellow through the tab "Fellows".
                            local person = PERSON_ROWS[item.kind]
                            local haystack = person and ns.Lower(text) or (ns.Lower(text) .. " " .. context)
                            if string.find(haystack, query, 1, true) then
                                -- Rows are never freed: no more people than the list shows.
                                if person and people >= FELLOW_ROWS then
                                    more = more + 1
                                else
                                    hits[#hits + 1] = item
                                    people = people + (person and 1 or 0)
                                end
                            end
                        end
                    end
                end
                if #hits > 0 then
                    blocks[#blocks + 1] = {
                        title = where,
                        items = hits,
                        note = more > 0 and ns.Plural("ui_fellow_more", more):format(more) or nil,
                    }
                    total = total + #hits + more
                end
            end
        end
    end
    return blocks, total
end

-- The chosen page's tabs at the top of the content, left to right, with
-- Settings anchored on the right and Reset beside it. In a fellow's story the way back stands
-- there instead; while searching there are none. A page with a single tab
-- (About) starts its content just below the introduction.
local function Bare(page)
    return O.searchText ~= "" or #page.tabs == 1
end

local function RefreshTabs()
    local bar = window.tabs
    local page = pages[O.currentPage]
    local searching = O.searchText ~= ""
    local story = not searching and O.fellowStory ~= nil
    bar.line:SetShown(not Bare(page))
    bar.back:SetShown(story)
    if story then
        local origin = O.storyReturn and O.storyReturn.tab
        bar.back:SetLabel(origin == "readiness" and L.ui_ready_back or origin == "nearby" and L.ui_tab_nearby or L.ui_fellow_back)
    end
    local shown = not searching and not story and #page.tabs > 1
    local current = CurrentTab(page).id
    local gearSpace = UI.iconSize.inline + UI.iconGap
    local switching = shown and bar.page == page and bar.current ~= current and bar:IsVisible()
    local gear
    local tabs = shown and page.tabs or {}
    for index, tab in ipairs(tabs) do
        local button = bar.buttons[index] or bar.NewTab(index)
        button.id = tab.id
        local settings = tab.id == "settings"
        if settings then gear = button end
        button.gear:SetShown(settings)
        button.label:SetPoint("LEFT", button.caption, "LEFT", settings and gearSpace or 0, 0)
        button.label:SetText(tab.label and tab.label() or page.title())
        local count = tab.count and tab.count() or 0
        button.count:SetShown(count > 0)
        button.count:SetText(count > 0 and tostring(count) or "")
        local alpha = tab.category ~= nil and not ns:IsCategoryEnabled(tab.category) and UI.disabledAlpha or 1
        button.label:SetAlpha(alpha)
        button.count:SetAlpha(alpha)
        button.selected = tab.id == current
        button:Paint(false)
        button.countWidth = count > 0 and UI.TextWidth(button.count) + UI.space.action or 0
    end
    window.resetButton:ClearAllPoints()
    if gear then
        window.resetButton:SetPoint("RIGHT", gear, "LEFT", -8, 0)
    else
        window.resetButton:SetPoint("RIGHT", bar, "RIGHT", 0, 0)
    end
    local room = math.huge
    if shown and window.resetButton:IsShown() then
        room = CONTENT_W + 24 - window.resetButton:GetWidth() - 8
    end
    -- Keep normal text wherever possible. A skin's game font can be wider.
    local padding, left = 24, 0
    for size = UI.fontSize.tab, UI.fontSize.fitMinimum, -1 do
        if not shown then break end
        local textWidth = 0
        for index = 1, #tabs do
            local button = bar.buttons[index]
            if button.labelSize ~= size then
                UI.SetFont(button.label, size)
                button.labelSize = size
            end
            button.textWidth = math.ceil(UI.TextWidth(button.label) + button.countWidth + (button == gear and gearSpace or 0))
            textWidth = textWidth + button.textWidth
        end
        padding = math.min(24, math.floor((room - textWidth - (#tabs - 1) * 4) / #tabs))
        if padding >= 12 then break end
    end
    for index = 1, #tabs do
        local button = bar.buttons[index]
        local width = button.textWidth + padding
        button:SetWidth(width)
        button.caption:SetWidth(button.textWidth)
        button:ClearAllPoints()
        local x = button == gear and CONTENT_W + 24 - width or left
        if button == gear then
            button:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 0, 0)
        else
            button:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", left, 0)
            left = left + width + 4
        end
        if button.selected then
            local opts = button.bar.opts
            opts.x, opts.width = x, width
            bar.motion = bar.motion or {}
            opts.motion = bar.motion
        end
        button.bar:Set(button.selected and "chosen" or nil, switching and button.selected)
        button:Show()
    end
    bar.page, bar.current = shown and page or nil, current
    for index = #tabs + 1, #bar.buttons do
        bar.buttons[index]:Hide()
    end
end

local function HasSettings(tab)
    for _, item in ipairs(tab.settings) do
        if item.section then
            return true
        end
    end
    return false
end

-- True if "reset" would change anything on the current tab.
local function TabDiffersFromDefaults(tab)
    for _, item in ipairs(tab.settings) do
        if item.section then
            if item.key then
                if not ns:IsDefault(item.section, item.key) then
                    return true
                end
            elseif not ns:IsSectionDefault(item.section) then
                return true
            end
        end
    end
    return false
end

local function UpdateResetButton()
    local button = window.resetButton
    local tab = CurrentTab()
    local usable = O.searchText == "" and TabDiffersFromDefaults(tab)
    button:SetDisabled(not usable, O.searchText ~= "" and L.ui_state_clear or L.ui_tip_defaults)
    button:SetLabel(L.ui_reset_page)
end

local function ApplyScale()
    if window then
        UI.FitWindow(window)
        local pixel = UI.Pixel(window)
        if window.rulePixel ~= pixel then
            window.rulePixel = pixel
            UI.RefreshRules()
        end
        if window.grain then
            window.grain:Fit() -- one texel per screen pixel at the new size
        end
    end
end

-- Refreshes switches and counters without touching the layout.
function RefreshState(animate)
    if newsShown and newsPage then
        newsPage:RefreshAction()
        return
    end
    for i = 1, #rows do
        if rows[i]:IsShown() then
            RowRefresh(rows[i], animate)
        end
    end
    RefreshSplit(animate)
    UpdateResetButton()
    RefreshNav()
    RefreshTabs()
end

-- The welcome page lies over the whole window; only close stays above it.
-- What lies below is left as it was and laid out again once the page is gone.
local function EndWelcome()
    welcoming = false
    PlayEmbers()
    selectedTabs.chronicle = nil
    SelectPage("chronicle")
end

local function ShowWelcome()
    if not welcomePage then
        welcomePage = UI.Welcome.Build(window, {
            width = WIDTH,
            height = HEIGHT,
        }, EndWelcome)
        PlayEmbers()
    end
    window.area:Hide()
    welcomePage:Refresh()
    welcomePage:Show()
end

-- Dismissal returns to the previous view. Following a story uses the same
-- navigation as the sidebar, with disabled features routed to their switch.
local function ShowNewsPage()
    if not newsPage then
        newsPage = UI.NewsPage.Build(window, {
            width = WIDTH,
            height = HEIGHT,
        }, {
            open = function(target, filter)
                newsShown = false
                PlayEmbers()
                if target == "chronicle" then
                    O.OpenSetting(target, "sharing")
                elseif target == "widget" or target == "appearance" or target == "general" then
                    selectedTabs.general = target
                    SelectPage("general")
                elseif ns.features[target] and not ns.features[target].enabled then
                    O.OpenSetting(target, target)
                elseif target == "exchange" and filter == "mail" then
                    O.OpenSetting(target, "exchange.mail")
                else
                    SelectPage(target, filter)
                end
            end,
            done = function()
                newsShown = false
                PlayEmbers()
                Render()
            end,
        })
        PlayEmbers()
    end
    window.area:Hide()
    if welcomePage then
        welcomePage:Hide()
    end
    newsPage:Refresh()
    newsPage:Show()
end

function OpenWelcome()
    welcoming = true
    PlayEmbers()
    Render()
end

-- A friend may have moved to another row while the story was open.
local function CloseStory()
    local origin = O.storyReturn
    O.fellowStory, O.storyReturn = nil, nil
    if origin then
        O.currentPage = origin.page
        selectedTabs.campfire = origin.campfireTab
    end
    Render()
    if origin then
        local grid = window.readyGrid
        local offset = origin.offset and grid:IsShown() and grid.offsets[origin.guid]
        window.scroll:ScrollTo(origin.scroll + (offset and offset - origin.offset or 0))
    end
end

-- A synchronous navigation also consumes any queued repaint.
local pendingRefresh, refreshScheduled, RequestRefresh
function Render()
    pendingRefresh = nil
    wipe(window.drawn)
    if (newsShown or welcoming) and window.exchange and window.exchange.legend then
        window.exchange.legend:Hide()
    end
    if newsShown or welcoming or O.searchText ~= "" or O.currentPage ~= "chronicle"
        or CurrentTab().id ~= "friends" or not ns:IsCategoryEnabled("chronicle") then
        O.LeaveFriends()
    end
    if newsShown then
        UI.CloseMenu()
        ShowNewsPage()
        return
    end
    if newsPage then
        newsPage:Hide()
    end
    if welcoming then
        UI.CloseMenu()
        ShowWelcome()
        return
    end
    if welcomePage then
        welcomePage:Hide()
    end
    local searching = O.searchText ~= ""
    window.area:Show()
    local page = pages[O.currentPage]
    local tab = CurrentTab(page)
    local blocks, key
    -- A switched-off main feature shows a notice instead of its content.
    local off = not searching and tab.category ~= nil and not ns:IsCategoryEnabled(tab.category)

    if searching then
        local total
        blocks, total = SearchBlocks(O.searchQuery)
        window.area:Set(L.ui_search_title, total > 0 and ns.Plural("ui_search_results", total):format(total)
            or L.ui_search_none:format(O.searchText), nil, "search", "search")
        key = "search:" .. O.searchText
    else
        local title = page.id == "about" and L.ui_about_title or page.title()
        window.area:Set(title, L["area_" .. page.id .. "_desc"], UI.gameIcons["area_" .. page.id], page.icon, page.id)
        blocks = off and {} or tab.blocks()
        key = page.id .. ":" .. tab.id .. ":" .. (O.chronicleWho or "") .. ":" .. (O.chronicleKind or "") .. ":" .. (O.fellowStory or "")
            .. ":" .. (tab.journey and (O.JourneyCharacter() or "*") or "")
    end
    -- The notice names the main feature the tab belongs to: the chronicle's tab "Groups" is the campfire's.
    -- A settings tab lists its entries and shows the chosen one instead of
    -- cards of rows; the search shows rows as everywhere.
    local split = not searching and not off and tab.split == true
    if split then
        blocks = {}
    end
    window.scroll:SetShown(not split)
    -- A menu stays open while the same settings tab is drawn again (news came
    -- in while the player chooses): its entries do not move. Anywhere else
    -- what it hangs on may have.
    if not (split and key == renderedKey) then
        UI.CloseMenu()
    end

    -- A fellow's story, if one is open and the person still there.
    local storyPerson, storyChapters
    if not searching and not off and tab.fellows and O.fellowStory then
        storyPerson, storyChapters = O.FellowStory(O.fellowStory)
        if not storyPerson then
            return CloseStory()
        end
    end

    -- A story keeps the person's card on the left; the book scrolls beside it.
    local left, contentWidth, top = SIDEBAR + PAD, CONTENT_W, searching and HEAD + 12 or HEADER
    if storyPerson then
        left, contentWidth = left + O.FELLOW_ASIDE, contentWidth - O.FELLOW_ASIDE
    end
    window.scroll:SetPoint("TOPLEFT", window, "TOPLEFT", left, -top)
    window.scroll.content:SetWidth(contentWidth)

    -- Reset where the tab has settings, at the right end of the tabs.
    window.resetButton:SetShown(not searching and not off and not storyPerson and HasSettings(tab))
    window.area:FitArt(searching, window.resetButton:IsShown())
    UpdateResetButton()

    -- A tab with a rail leaves it the right part of the content.
    local railCards = not searching and not off and tab.rail and tab.rail() or nil
    local overview = not searching and not off and not storyPerson and tab.fellows and tab.fellows() or nil
    local nearby = not searching and not off and tab.nearby and tab.nearby() or nil
    local aside = railCards and RAIL_GAP + RAIL_W or 0
    local width = railCards and BOOK_W or contentWidth
    local bottom = 18

    local content = window.scroll.content
    local y, rowCount = 0, 0
    local notice = window.offNotice
    if off then
        notice.category = tab.category
        local name = L["cat_" .. tab.category]
        local heading = tab.category == "aliases" and L.ui_off_aliases or L.ui_off_notice:format(name)
        local h = UI.SetStatus(notice, width, "gear", heading,
            L["ui_off_" .. tab.category .. "_desc"], L.ui_off_enable, notice.open)
        local offset = math.max(0, math.floor((HEIGHT - top - 18) / 3 - h / 2))
        notice:SetPoint("TOPLEFT", 0, -offset)
        y = offset + h
        notice:Show()
    elseif searching and #blocks == 0 then
        notice:SetPoint("TOPLEFT", 0, 0)
        y = UI.SetStatus(notice, width, "search", L.ui_state_no_hits, L.ui_state_try_search, L.ui_state_clear, notice.clear)
        notice:Show()
    else
        notice:Hide()
    end
    -- Above the chronicle's book: whom or which character it is narrowed to.
    if railCards then
        y = O.ChronicleBars(content, tab)
    else
        O.ChronicleBars(nil)
    end
    local exchangeOffset
    if not searching and not off and tab.id == "exchange" then
        window.exchange = window.exchange or UI.Exchange(content, window.scroll)
        window.exchange:ClearAllPoints()
        window.exchange:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
        local height
        height, exchangeOffset = window.exchange:Layout(width, O.openHelp, HEIGHT - top - bottom - y)
        y = y + height
        O.openHelp = nil
        window.exchange:Show()
        bottom = window.exchange:Footer(window, left, width)
    elseif window.exchange then
        window.exchange:Hide()
        if window.exchange.legend then window.exchange.legend:Hide() end
    end
    window.scroll:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -(PAD + aside), bottom)
    -- The player's own plan above the list of other plans.
    local readiness = not searching and not off and tab.readiness and tab.readiness() or nil
    if readiness then
        window.readiness = window.readiness or UI.ReadinessCard(content)
        window.readiness:ClearAllPoints()
        window.readiness:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
        y = y + window.readiness:SetModel(readiness, width) + UI.formGap
        window.readiness:Show()
    elseif window.readiness then
        window.readiness:Hide()
    end
    if readiness and readiness.grid then
        window.readyGrid = window.readyGrid or UI.ReadinessGrid(content, RequestRefresh)
        local grid = window.readyGrid
        grid:ClearAllPoints()
        grid:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
        y = y + grid:SetModel(readiness.grid, width, y)
        grid:Show()
        window.scroll.viewport = grid
    elseif window.readyGrid then
        window.scroll.viewport = nil
        window.readyGrid:Hide()
    end
    for blockIndex, block in ipairs(blocks) do
        local card = cards[blockIndex]
        if not card then
            card = CreateCard(content)
            cards[blockIndex] = card
        end
        local separated = searching and blockIndex > 1
        if separated and not card.searchDivider then
            local line = UI.Line(card, "accent")
            line:SetAlpha(0.15)
            local above = BLOCK_TITLE + UI.space.panel / 2
            line:SetPoint("TOPLEFT", card, "TOPLEFT", 0, above)
            line:SetPoint("TOPRIGHT", card, "TOPRIGHT", 0, above)
            card.searchDivider = line
        end
        if card.searchDivider then card.searchDivider:SetShown(separated) end
        if block.title then
            y = y + BLOCK_TITLE
        end
        local kind = block.items[1] and block.items[1].kind
        local form = kind == "aliasEdit"
        if form and not card.formDivider then card.formDivider = UI.FormDivider(card) end
        if card.formDivider then card.formDivider:SetShown(form) end
        local panel = kind == "info" and #block.items == 1 and not block.items[1].statusIcon
        card.shape:Set(not panel and "none" or nil)
        card.title:SetText(UI.Highlight(block.title or "", O.searchQuery))
        card.note:SetText(block.note or "")
        card:SetWidth(width)
        card:ClearAllPoints()
        card:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)

        local offset = 0
        for index, item in ipairs(block.items) do
            rowCount = rowCount + 1
            local row = rows[rowCount]
            if not row then
                row = CreateRow(content)
                rows[rowCount] = row
            end
            RowSetItem(row, item, index, width)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -(y + offset))
            row:Show()
            offset = offset + row.height
        end
        card:SetHeight(math.max(1, offset))
        card:Show()
        y = y + offset + (form and UI.formGap or searching and UI.space.panel or BLOCK_GAP)
    end
    for index = rowCount + 1, #rows do
        rows[index]:Hide()
    end
    for index = #blocks + 1, #cards do
        cards[index]:Hide()
    end

    -- A tab that tells a story lays its book out below its cards.
    local chapters, footer, onFooter
    if not searching and not off and tab.book then
        chapters, footer, onFooter = tab.book()
    end
    if chapters then
        if not window.book then
            window.book = UI.ZigzagBook(content, BOOK_W)
        end
        window.book:ClearAllPoints()
        window.book:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
        -- One person's events (My journey, a friend chosen) read top to
        -- bottom in one column; everyone's alternate in the zigzag. One book
        -- for both, so the cards are made once.
        window.book:SetLayout((tab.single or O.chronicleWho ~= nil) and "singleRow" or "zigzag")
        y = y + window.book:SetChapters(chapters, footer, onFooter)
        window.book:Show()
    elseif window.book then
        window.book:Hide()
    end

    -- A fellow's story or the overview of them all.
    y = O.DrawFellows(content, y, width, top, storyPerson, storyChapters, overview)

    if nearby then
        if not window.nearby then
            window.nearby = UI.NearbyList(content)
        end
        window.nearby:ClearAllPoints()
        window.nearby:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
        y = y + window.nearby:SetModel(nearby, width)
        window.nearby:Show()
    elseif window.nearby then
        window.nearby:Hide()
    end

    window.scroll:SetContentHeight(y)
    -- Rows that fold or unfold on the same tab must not make it jump.
    if key ~= renderedKey then
        renderedKey = key
        window.scroll:ScrollToTop()
    elseif exchangeOffset then
        window.scroll:ScrollTo(exchangeOffset)
    end

    -- The rail scrolls by itself, if it is longer than the window.
    if railCards then
        if not window.rail then
            local railLeft = SIDEBAR + PAD + BOOK_W + RAIL_GAP
            -- Leave the main scrollbar's mouse target clear in the 28-unit gap.
            local edge = UI.VLine(window, "mainDivider")
            edge:SetPoint("TOPLEFT", window, "TOPLEFT", railLeft - 8, -O.TAB_TOP - TABS)
            edge:SetPoint("BOTTOMLEFT", window, "BOTTOMLEFT", railLeft - 8, UI.Pixel(window))
            window.railDivider = edge
            window.railScroll = UI.Scroll(window)
            window.railScroll:SetPoint("TOPLEFT", window, "TOPLEFT", railLeft, -HEADER)
            window.railScroll:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -PAD, 18)
            window.railScroll.content:SetWidth(RAIL_W)
            window.rail = UI.Rail(window.railScroll.content, RAIL_W)
            window.rail:SetPoint("TOPLEFT")
        end
        window.railDivider:Show()
        window.railScroll:Show()
        window.railScroll:SetContentHeight(window.rail:SetCards(railCards))
        local where = page.id .. ":" .. tab.id
        if where ~= railKey then
            railKey = where
            window.railScroll:ScrollToTop()
        end
    elseif window.rail then
        railKey = nil
        window.railScroll:SetContentHeight(1) -- its thumb lies outside it
        window.railDivider:Hide()
        window.railScroll:Hide()
    end

    RenderSplit(page, tab, split)

    window.search.placeholder:SetText(L.ui_search)
    O.LayoutBrand()
    RefreshNav()
    RefreshTabs()
end

function SelectPage(id, action)
    if pages[id].open then return pages[id].open() end
    O.ResetViews()
    O.chronicleKind = action == "new" and "new" or nil
    O.openHelp = action == "help"
    O.settingsPage = action == "settings" and id or nil
    O.currentPage = id
    local searching = O.searchText ~= ""
    if window.search.edit:GetText() ~= "" then
        window.search.edit:SetText("")
        window.search.edit:ClearFocus()
    end
    if not searching and window:IsShown() then Render() end
end

-- The other files of the window call these once it is built.
O.Render, O.SelectPage, O.RefreshState = Render, SelectPage, RefreshState

local function SelectTab(id)
    O.ResetViews()
    -- Returning via the sidebar restores the last content tab.
    O.settingsPage = id == "settings" and O.currentPage or nil
    if not O.settingsPage then selectedTabs[O.currentPage] = id end
    Render()
end

local function ResetTab(tab)
    local sections, seen = {}, {}
    for _, item in ipairs(tab.settings) do
        if item.section and item.key then
            ns:SetOption(item.section, item.key, ns:GetDefault(item.section, item.key))
        elseif item.section and not seen[item.section] then
            seen[item.section] = true
            sections[#sections + 1] = item.section
        end
    end
    ns:ResetSections(sections)
end

local function ResetClicked()
    local tab, page = CurrentTab(), pages[O.currentPage]
    UI.Confirm("ui_reset_confirm", function()
        local where = page.title()
        if tab.label and tab.label() ~= where then where = where .. "  ·  " .. tab.label() end
        return L.ui_reset_scope:format(where)
    end, "ui_reset_page", function()
        if tab ~= CurrentTab() then return end
        ResetTab(tab)
        UI.Feedback("success", "ui_feedback_reset")
    end)
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------

-- The chosen page's tabs, at the top of the content: small buttons with the
-- accent stroke on the line below them. RefreshTabs fills them.
local function CreateContentTabs()
    local pixel = UI.Pixel(window)
    local bar = CreateFrame("Frame", nil, window)
    bar:SetPoint("TOPLEFT", window, "TOPLEFT", SIDEBAR + PAD - 12, -O.TAB_TOP - pixel)
    bar:SetPoint("TOPRIGHT", window, "TOPRIGHT", -PAD + 12, -O.TAB_TOP - pixel)
    bar:SetHeight(TABS)
    local line = UI.Line(window, "mainDivider")
    line:SetPoint("TOPLEFT", window, "TOPLEFT", SIDEBAR, -O.TAB_TOP - TABS)
    line:SetPoint("TOPRIGHT", window, "TOPRIGHT", -pixel, -O.TAB_TOP - TABS)

    bar.buttons = {}
    function bar.NewTab(index)
        local button = CreateFrame("Button", nil, bar)
        button:SetHeight(TABS)
        button.caption = CreateFrame("Frame", nil, button)
        button.caption:SetHeight(18)
        button.gear = UI.Icon(button.caption, "gear", UI.iconSize.inline, "textDim")
        button.gear:SetPoint("LEFT")
        button.label = UI.Text(button.caption, UI.fontSize.tab, "textDim")
        button.labelSize = UI.fontSize.tab
        button.label:SetJustifyV("MIDDLE")
        button.bar = UI.Surface(button, "tab", { label = button.caption }) -- the skin places the label on its art
        -- A tab's number beside its name (tab.count), in the accent.
        button.count = UI.Text(button.caption, UI.fontSize.metadata, "accent", "medium")
        button.count:SetPoint("LEFT", button.label, "RIGHT", UI.space.action, 0)
        button.count:SetJustifyV("MIDDLE")
        function button:Paint(over)
            local token = (over or self.selected) and "text" or "textDim"
            UI.Ink(self.label, token)
            if self.gear:IsShown() then UI.Tint(self.gear, self.selected and "accent" or token) end
        end
        button:SetScript("OnEnter", function(self)
            self:Paint(true)
        end)
        button:SetScript("OnLeave", function(self)
            self:Paint(false)
        end)
        button:SetScript("OnClick", function(self)
            SelectTab(self.id)
        end)
        bar.buttons[index] = button
        return button
    end

    -- A story can also be opened from a filtered list at the campfire.
    bar.back = UI.Button(bar, CloseStory, "secondary", "chevron")
    bar.back.icon:SetTexCoord(0, 1, 1, 1, 0, 0, 1, 0) -- the chevron turned to point left
    bar.back:SetPoint("LEFT", 2, 0)
    bar.back:Hide()

    window.resetButton = UI.Button(bar, ResetClicked, "ghost", "reset")
    window.resetButton:SetPoint("RIGHT", bar, "RIGHT", 0, 0)
    bar.line = line
    window.tabs = bar
end

-- The sparks move only while the window is open and the player wants them.
-- wanted: false to stop them regardless of the option.
-- While the welcome or the news page lies over the window, only its own sparks move.
function PlayEmbers(wanted)
    local playing = wanted ~= false and window ~= nil and window:IsVisible() and ns:GetOption("general", "embers") == true
        and not UI.skins[UI.skin].still
    for _, set in ipairs(embers) do
        set:SetPlaying(playing and not welcoming and not newsShown)
    end
    if window and window.area then
        window.area.sparks:SetShown(playing and not welcoming and not newsShown)
    end
    if welcomePage then
        welcomePage:SetPlaying(playing and welcoming and not newsShown)
    end
    if newsPage then
        newsPage.embers:SetPlaying(playing and newsShown)
        newsPage.sparks:SetPlaying(playing and newsShown)
    end
end

local function SavePosition()
    local point, _, relativePoint, x, y = window:GetPoint(1)
    ns.global.window = { point = point, relativePoint = relativePoint, x = x, y = y }
end

local function HeaderBackground(area)
    local wash = window:CreateTexture(nil, "BACKGROUND", nil, 4)
    wash:SetPoint("TOPLEFT", SIDEBAR, -4)
    wash:SetPoint("TOPRIGHT", -4, -4)
    UI.Shade(wash, "VERTICAL", "headerLight", "headerFade")

    local art, glow = O.HeaderEngraving(area, window)

    -- Still pinpoints flanking the seal. Keep its centre, the close button
    -- and the row of tabs clear even with the compact introduction.
    local sparks = CreateFrame("Frame", nil, window)
    sparks:SetFrameLevel(area:GetFrameLevel()) -- BACKGROUND stays behind long descriptions
    sparks:SetAllPoints(art)
    sparks:EnableMouse(false)
    sparks:Hide()
    area.sparks = sparks
    local function Spark(x, y, size, intensity)
        local dot = sparks:CreateTexture(nil, "BACKGROUND")
        dot:SetTexture(UI.media.ember)
        dot:SetPoint("CENTER", sparks, "CENTER", x, y)
        dot:SetSize(size, size)
        UI.Tint(dot, "ember", intensity)
    end
    Spark(-171, 21, 6, 0.18)
    Spark(-129, 4, 8, 0.26)
    Spark(-112, 11, 5, 0.22)
    Spark(-88, -15, 7, 0.34)
    Spark(-73, 23, 10, 0.44)
    Spark(-66, 17, 5, 0.25)
    Spark(-55, -22, 6, 0.21)
    Spark(56, 22, 7, 0.32)
    Spark(68, -8, 9, 0.42)
    Spark(77, -13, 5, 0.24)
    Spark(98, 12, 6, 0.23)
    Spark(127, 21, 9, 0.34)
    Spark(142, -9, 6, 0.2)

    function area:FitArt(searching, reset)
        local height = searching and HEAD or O.ART_SIZE + 8
        local size = height - 8
        if self.artHeight ~= height then
            self.artHeight = height
            wash:SetHeight(height - 4)
            glow:SetHeight(height - 4)
            art:SetSize(size, size)
        end
        -- Long introductions and the Reset control take precedence over the art.
        local crowded = reset or UI.TextWidth(self.desc) + SIDEBAR + PAD + 60 > WIDTH - O.ART_X - size / 2
        UI.SetLevel(art, crowded and 0.35 or 1)
        sparks:SetAlpha(crowded and 0.35 or 1)
    end
end

-- The close button and toggle ask about all outstanding edits.
local closing, restoring

local function Ask(ids, action, close)
    UI.Confirm(nil, nil, nil, action, ids, close)
end

local function Close()
    closing = true
    window:Hide()
    closing = nil
end

local function DirtyAreas()
    local ids = {}
    if O.PlanChanged() then ids[#ids + 1] = "readiness" end
    if window.exchange and window.exchange:Changed() then ids[#ids + 1] = "exchange" end
    if O.aliasEditor and O.aliasEditor:Changed() then ids[#ids + 1] = "aliases" end
    return ids
end

local function RequestClose()
    if window.linkDialog and window.linkDialog:IsShown() then window.linkDialog:Hide() return end
    if window.prompt and window.prompt:IsShown() then
        window.prompt:Hide()
        return
    end
    local ids = DirtyAreas()
    if #ids > 0 then Ask(ids, Close, true) else Close() end
end

-- UISpecialFrames hides its target directly. Restore only when Escape has
-- a nearer destination. Keep the current tab, scroll position and drafts.
local function Restore()
    restoring = true
    window:Show()
    restoring = nil
end

local function HandleEscape()
    if window.linkDialog and window.linkDialog:IsShown() then
        window.linkDialog:Hide()
        Restore()
        return true
    end
    local prompt = window.prompt
    if prompt and prompt:IsShown() then
        Restore()
        prompt:Hide()
        return true
    end
    if UI.menu and UI.menu:IsShown() then
        Restore()
        UI.CloseMenu()
        return true
    end
    if window.search.edit:GetText() ~= "" then
        Restore()
        window.search.edit:SetText("")
        return true
    end
    local function Cancel(id, changed, action)
        Restore()
        if changed then Ask({ id }, action, false) else action() end
        return true
    end
    if not welcoming and not newsShown then
        local tab = CurrentTab()
        if tab.id == "exchange" and window.exchange and window.exchange:IsShown() then
            local view = window.exchange
            if not view:IsEditing() and view.search.edit:GetText() ~= "" then
                Restore()
                view.search.edit:SetText("")
                return true
            end
            if view:IsEditing() then
                return Cancel("exchange", view:Changed(), function() view:CancelEdit() end)
            end
        elseif tab.readiness and O.readinessDraft and window.readiness and window.readiness:IsShown() then
            return Cancel("readiness", O.PlanChanged(), function()
                O.readinessDraft = nil
                Render()
            end)
        elseif tab.id == "names" and O.aliasEditor and O.aliasEditor:IsShown() and O.aliasEditor.cancel:IsShown() then
            return Cancel("aliases", O.aliasEditor:Changed(), function()
                O.aliasEditor:Clear()
                Render()
            end)
        end
    end
    local ids = DirtyAreas()
    if #ids == 0 then return false end
    Restore()
    Ask(ids, Close, true)
    return true
end

-- Keep the page identity visible across content tabs and local settings.
local function BuildHead()
    local area = CreateFrame("Frame", nil, window)
    area:SetPoint("TOPLEFT", window, "TOPLEFT", SIDEBAR + PAD, -4)
    area:SetSize(CONTENT_W - 44, HEAD)
    HeaderBackground(area)
    area.tile, area.icon = O.AreaTile(area, 44)
    area.tile:SetPoint("LEFT")
    UI.Tint(area.icon, "gameArt")
    area.symbol = UI.Icon(area.tile, "gear", 24, "accent")
    area.symbol:SetPoint("CENTER")
    area.name = UI.Text(area, UI.fontSize.pageTitle, "text", "heading")
    area.desc = UI.Text(area, UI.fontSize.pageDescription, "textDim")
    area.desc:SetPoint("TOPLEFT", area.name, "BOTTOMLEFT", 0, -4)
    area.desc:SetWidth(area:GetWidth() - 60)
    function area:Set(name, desc, icon, symbol, pageId)
        self:SetHeight(pageId == "about" and O.ART_SIZE or HEAD)
        O.SetEngraving(self, pageId)
        self.icon:SetShown(icon ~= nil)
        self.symbol:SetShown(icon == nil)
        if icon then
            self.icon:SetTexture(icon)
        else
            self.symbol:SetTexture(UI.media[symbol])
        end
        self.name:SetText(name)
        self.desc:SetText(desc)
        self.desc:SetWordWrap(symbol ~= "search")
        local height = self.name:GetStringHeight() + 4 + self.desc:GetStringHeight()
        self.name:SetPoint("TOPLEFT", self.tile, "LEFT", 60, math.floor(height / 2))
    end
    window.area = area

    window.close = UI.CloseButton(window, RequestClose, CLOSE, -CLOSE_X, -(TABS - CLOSE) / 2, 110) -- over the welcome and news pages (+100)
end

-- Shown instead of the content while the page's main feature is off; the
-- button opens its tab in the settings, where the switch is.
local function BuildNotice()
    local notice = UI.Status(window.scroll.content)
    notice:SetPoint("TOPLEFT")
    notice.text = notice.label
    function notice.open()
        O.OpenSetting(notice.category)
    end
    function notice.clear()
        window.search.edit:SetText("")
        window.search.edit:ClearFocus()
    end
    window.offNotice = notice
end

local function Build()
    BuildPages()
    O.currentPage = pageOrder[1]

    window = CreateFrame("Frame", "FamulusOptionsFrame", UIParent)
    O.window = window
    window.drawn = {}
    window:SetSize(WIDTH, HEIGHT)
    window:SetFrameStrata("HIGH")
    window:SetToplevel(true)
    window:SetClampedToScreen(true)
    window:EnableMouse(true)
    window:SetMovable(true)
    window:RegisterForDrag("LeftButton")
    window:Hide()
    ApplyScale()
    UI.Surface(window, "window")

    -- The content's ground: a little darker towards the bottom, and sparks
    -- that rise behind the cards.
    local dusk = window:CreateTexture(nil, "BACKGROUND", nil, 3)
    dusk:SetPoint("TOPLEFT", window, "TOPLEFT", SIDEBAR, -HEIGHT * 0.45)
    dusk:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -4, 4)
    UI.Shade(dusk, "VERTICAL", "clear", "dusk")
    -- Fine grain over the whole window, cards and the welcome page (level
    -- +100) included, as on the website. It takes no mouse.
    local veil = CreateFrame("Frame", nil, window)
    veil:SetAllPoints()
    veil:SetFrameLevel(window:GetFrameLevel() + 250)
    window.grain = UI.Grain(veil, 1, 1, 1, 1, WIDTH, HEIGHT, true)
    embers[#embers + 1] = UI.Embers(window, 12, SIDEBAR, WIDTH - SIDEBAR, HEIGHT, 23)
    embers[#embers + 1] = UI.Embers(window, 10, WIDTH - 410, 340, O.TAB_TOP + TABS, 73)

    local saved = ns.global.window
    if saved and saved.point then
        window:SetPoint(saved.point, UIParent, saved.relativePoint or saved.point, saved.x or 0, saved.y or 0)
    else
        window:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    end
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        SavePosition()
    end)
    table.insert(UISpecialFrames, "FamulusOptionsFrame") -- Escape closes it

    BuildSidebar()
    BuildHead()
    CreateContentTabs()
    window.scroll = UI.Scroll(window)
    BuildNotice()

    UI.WatchViewport(window, ApplyScale)

    window:SetScript("OnShow", function(self)
        if restoring then
            PlayEmbers()
            return
        end
        ApplyScale()
        -- Until the player has chosen, the window opens on the welcome page;
        -- closing it is no choice.
        welcoming = not holdWelcome and UI.Welcome.Wanted()
        PlayEmbers()
        Render()
        UI.RetryFonts()
        self:SetAlpha(0)
        UI.Tween(self, 0.15, function(progress)
            self:SetAlpha(progress)
        end)
    end)
    window:SetScript("OnHide", function()
        -- A hidden parent (for example Alt+Z) pauses effects but keeps drafts.
        PlayEmbers(false)
        UI.CancelTween(window)
        window:SetAlpha(1)
        if window:IsShown() then return end
        if not closing and UIParent:IsVisible() and HandleEscape() then return end
        -- Release the visible-plan clock even when the parent hides first.
        if window.readyGrid then window.readyGrid:Hide() end
        O.readinessDraft = nil
        if window.exchange then window.exchange:CancelEdit(true) end
        if O.aliasEditor then O.aliasEditor:Clear() end
        UI.ClearTip()
        if window.feedback then window.feedback:Dismiss() end
        window.tabs.page = nil
        O.LeaveFriends()
        UI.CloseMenu()
        if window.linkDialog then window.linkDialog:Hide() end
        -- The news page was asked for once; the next opening shows the window.
        newsShown = false
        if newsPage then
            newsPage:Hide()
        end
        wipe(window.drawn)
        O.ResetViews()
        renderedKey, railKey = nil, nil
        O.listKey, O.detailKey = nil, nil
        window.search:FlushSearch()
        window.search.edit:ClearFocus()
    end)
end

function O.OpenShortcut(id, action)
    if not window then Build() end
    welcoming, newsShown = false, false
    selectedTabs[id] = id == "general" and action or id == "chronicle" and "friends" or id
    SelectPage(id, action)
    if window:IsShown() then
        PlayEmbers()
    else
        -- OnShow renders the requested tab directly, without marking the previous one read.
        holdWelcome = true
        window:Show()
        holdWelcome = false
    end
end

function ns:ToggleOptions()
    if not window then
        Build()
    end
    if window:IsShown() then RequestClose() else window:Show() end
end

-- Opens the window with the news page over it (the news card's button,
-- Core/NewsService.lua); asked for, it wins over the welcome page, which comes
-- again at the next opening.
function ns:ShowNews()
    if not window then
        Build()
    end
    ns.NewsService.MarkRead()
    holdWelcome = true
    if not window:IsShown() then
        window:Show()
    end
    holdWelcome = false
    welcoming = false
    newsShown = true
    RefreshNav()
    PlayEmbers()
    Render()
end

-- Opens the aliases page with the character or BattleTag in the input row,
-- so that only the alias is left to type. Used by the context menu and the
-- list itself.
function ns:EditAlias(name)
    if not window then
        Build()
    end
    -- The alias asked for wins over the welcome page; it comes again at the
    -- next opening.
    holdWelcome = true
    if not window:IsShown() then
        window:Show()
    end
    holdWelcome = false
    -- It wins over the news page too; either page lay over the one below.
    local covered = welcoming or newsShown
    welcoming, newsShown = false, false
    PlayEmbers()
    if covered or O.currentPage ~= "aliases" or O.searchText ~= "" or CurrentTab().id ~= "names" then
        selectedTabs.aliases = "names"
        SelectPage("aliases")
    end
    window.scroll:ScrollToTop()
    local editor = O.aliasEditor
    if editor then
        local function Load()
            editor:Load(name, ns.AliasService.GetOwn(name))
        end
        if editor:Changed() then
            if editor.name.edit:GetText() == name then
                editor.alias.edit:SetFocus()
            else
                Ask({ "aliases" }, Load, false)
            end
        else
            Load()
        end
    end
end

---------------------------------------------------------------------------
-- Keeping the open window in sync. Several changes in one frame (for
-- example "reset") are folded into a single refresh.
---------------------------------------------------------------------------

local function FlushRefresh()
    local mode = pendingRefresh
    pendingRefresh, refreshScheduled = nil, nil
    if not mode or not window or not window:IsVisible() then
        return -- OnShow renders from scratch anyway
    end
    if mode == "layout" then
        Render()
    elseif mode == "state" then
        RefreshState(true)
    else
        RefreshNav(mode)
    end
end

function RequestRefresh(mode)
    if not window or not window:IsVisible() then return end
    if not refreshScheduled then
        refreshScheduled = true
        C_Timer.After(0, FlushRefresh)
    end
    if not pendingRefresh or mode == "layout" then
        pendingRefresh = mode
    elseif pendingRefresh ~= "layout" and pendingRefresh ~= mode then
        -- Different badges or a full state change share one refresh.
        pendingRefresh = "state"
    end
end

local function RefreshText()
    UI.ClearTip()
    if window and window.feedback and window.feedback:IsShown() then window.feedback:Fit() end
    if window and window.prompt and window.prompt:IsShown() then window.prompt:Relabel() end
    RequestRefresh("layout")
end
ns:On("LOCALE_CHANGED", RefreshText)
ns:On("FONTS_LOADED", RefreshText)

ns:On("OPTION_CHANGED", function(section, key)
    if section == "general" and key == "font" then
        RefreshText()
        return
    elseif section == "general" and key == "windowScale" then
        ApplyScale()
    elseif section == "general" and (key == "embers" or key == "skin") then
        PlayEmbers()
    end
    -- Switching a feature greys its options and says why, which moves what
    -- follows; a main feature's switch swaps its page for a notice; the
    -- chronicle names people anew, or shows reactions or not; times and dates
    -- are written anew.
    local feature = ns.features[section]
    if (key == "enabled" and feature and (welcoming or #feature.options > 0)) or section == "categories"
        or (section == "general" and (key == "chronicleNames" or key == "timeFormat" or key == "dateFormat"
            or key == "skin")) -- text widths can change
        or (section == "sharing" and key == "reactions") then
        RequestRefresh("layout")
    else
        RequestRefresh("state")
    end
end)
ns:On("FEATURE_STATE", function()
    RequestRefresh("state")
end)
ns:On("THEME_CHANGED", function()
    if window and window.prompt and window.prompt:IsShown() then window.prompt:Relabel() end
    RequestRefresh((newsShown or O.searchQuery) and "layout" or "state")
end)
-- Data changed (an entry, an alias, a fellow; the guild roster came,
-- so tidying up can count again). Only what shows it is laid out anew: an
-- area's page, a settings tab that counts data (`live`) or the search. Other
-- tabs only refresh their numbers and keep what is open on them.
for _, message in ipairs({ "CHRONICLE_CHANGED", "ALIASES_CHANGED", "FELLOWS_CHANGED", "SOCIAL_CHANGED" }) do
    ns:On(message, function()
        if not window or not window:IsVisible() then return end
        local page = pages[O.currentPage]
        local tab = CurrentTab(page)
        if O.searchText == "" and not O.fellowStory then
            -- Only the chronicle badge changes on unrelated activity pages.
            local independent = tab.id == "exchange" or tab.id == "names"
            -- Nearby and Readiness also display bond progress from Fellows.
            if message == "CHRONICLE_CHANGED" and (independent or tab.id == "nearby" or tab.id == "readiness") then
                RequestRefresh("chronicle")
                return
            end
            if message == "FELLOWS_CHANGED" and independent then return end
        end
        local shows = tab and (tab.live or (page.area and not tab.split))
        RequestRefresh((O.searchText ~= "" or shows) and "layout" or "state")
    end)
end
-- Who is where, or who is up for what, changed: only the tabs that show it
-- are drawn again. Other pages only refresh the sidebar counts.
ns:On("NEARBY_CHANGED", function()
    local shown = window and window:IsShown() and O.searchText == "" and CurrentTab().id
    if shown == "readiness" or shown == "nearby" or (shown == "fellows" and not O.fellowStory) then
        RequestRefresh("layout")
    elseif window and window:IsVisible() then
        RequestRefresh("readiness")
    end
end)
ns:On("EXCHANGE_CHANGED", function()
    RequestRefresh(window and window.exchange and window.exchange:IsVisible() and "layout" or "exchange")
end)
ns:On("PROFILE_CHANGED", function()
    ApplyScale()
    PlayEmbers()
    RequestRefresh("layout")
end)

-- On a new account, open Setup once after the loading screen.
ns:On("LOGIN", function(first)
    if not first then
        return
    end
    C_Timer.After(3, function()
        -- shortcut: in combat it stays closed for good, the chat line names /fam; open after combat if players miss it.
        if UI.Welcome.Wanted() and not (window and window:IsShown()) and not InCombatLockdown() then
            ns:ToggleOptions()
        end
    end)
end)

---------------------------------------------------------------------------
-- Entry in the game's own options (Options > AddOns): one button that
-- opens the real window.
---------------------------------------------------------------------------

ns:On("LOGIN", function()
    if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then
        return
    end
    local panel = CreateFrame("Frame")
    panel:Hide()
    -- Callbacks the game's options window may call on any category panel.
    panel.OnCommit = function() end
    panel.OnDefault = function() end
    panel.OnRefresh = function() end

    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Famulus")

    local button = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    button:SetSize(240, 26)
    button:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -16)
    button:SetScript("OnClick", function()
        -- Close(true) skips the way back to the game menu: that path calls the
        -- protected ToggleGameMenu, which the game blocks from addon code.
        if SettingsPanel and SettingsPanel.Close and not InCombatLockdown() then
            SettingsPanel:Close(true)
        end
        if not (window and window:IsShown()) then
            ns:ToggleOptions()
        end
    end)
    panel:SetScript("OnShow", function()
        button:SetText(L.ui_open_settings)
    end)

    local ok, category = pcall(Settings.RegisterCanvasLayoutCategory, panel, "Famulus")
    if ok and category then
        pcall(Settings.RegisterAddOnCategory, category)
    end
end)

