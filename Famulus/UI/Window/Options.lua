-- The settings window. Built on first open, never before: a player who
-- does not open it pays nothing for it.
--
-- Layout: sidebar (logo, search, one entry per main feature, then the
-- addon's own pages) | tabs with Reset and close at their right, then cards
-- of rows.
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
local TABS, HEADER = O.TABS, O.HEADER
local CLOSE, CLOSE_X = 28, 12 -- the close button right of the tabs: its size, its room to the window's edge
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
local resetArmed, resetToken = false, 0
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

local function BuildPages()
    -- What an area's card in the sidebar counts.
    local counts = {
        chronicle = ns.ChronicleService.UnreadCount,
        campfire = O.ReadinessCount,
        aliases = ns.AliasService.Count,
    }
    local areaTabs = {}
    for _, area in ipairs(ns.areas) do
        local views, settings = layouts[area.id]()
        areaTabs[#areaTabs + 1] = settings
        AddPage({
            id = area.id,
            area = area,
            icon = AREA_ICONS[area.id] or "sparkle",
            count = counts[area.id],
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
        tabs = SettingsTabs(areaTabs),
    })

    local about = {
        InfoItem("version", function()
            return ns.version
        end),
        InfoItem("commands", function()
            return L.about_commands_value
        end),
        -- The news page once more (UI/Window/NewsPage.lua), as the news card's button opens it.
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
            confirm = function()
                return L.about_news_button
            end,
            armed = function()
                return false
            end,
            usable = function()
                return true
            end,
            click = function()
                ns:ShowNews()
            end,
        },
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
            confirm = function()
                return L.about_welcome_button
            end,
            armed = function()
                return false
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
            confirm = function()
                return L.about_report_button
            end,
            armed = function()
                return false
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
        dot = ns.NewsService.Unread, -- until the news page has been seen; its button is here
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
    query = ns.Lower(query)
    local blocks, total = {}, 0
    for _, id in ipairs(pageOrder) do
        local page = pages[id]
        local pageTitle = page.title()
        for _, tab in ipairs(page.tabs) do
            -- A switched-off feature is left out; its switch in the settings is not.
            if not tab.category or ns:IsCategoryEnabled(tab.category) then
                local where = pageTitle
                if #page.tabs > 1 then
                    where = pageTitle .. "  ·  " .. tab.label()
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
-- Reset at the right end. In a fellow's story the way back stands
-- there instead; while searching there are none. A page with a single tab
-- (Aliases, About) shows none, nor the line below them: its content moves
-- up, to just below the close button.
local function Bare(page)
    return O.searchText == "" and #page.tabs == 1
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
    local left = 0
    for index, tab in ipairs(shown and page.tabs or {}) do
        local button = bar.buttons[index] or bar.NewTab(index)
        button.id = tab.id
        button.label:SetText(tab.label and tab.label() or page.title())
        local count = tab.count and tab.count() or 0
        button.count:SetShown(count > 0)
        button.count:SetText(count > 0 and tostring(count) or "")
        local alpha = tab.category ~= nil and not ns:IsCategoryEnabled(tab.category) and 0.5 or 1
        button.label:SetAlpha(alpha)
        button.count:SetAlpha(alpha)
        button.selected = tab.id == current
        button.bar:Set(button.selected and "chosen" or nil)
        button:Paint(false)
        local width = button.label:GetStringWidth() + 24 + (count > 0 and button.count:GetStringWidth() + 6 or 0)
        button:SetWidth(width)
        button:ClearAllPoints()
        button:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", left, 0)
        left = left + width + 4
        button:Show()
    end
    for index = (shown and #page.tabs or 0) + 1, #bar.buttons do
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
    if not usable then
        resetArmed = false
    end
    button:SetDisabled(not usable)
    button:SetLabel(resetArmed and L.ui_reset_confirm or L.ui_reset_page)
    button:SetTone(resetArmed and "danger" or nil)
end

local function DisarmReset()
    if resetArmed then
        resetArmed = false
        UpdateResetButton()
    end
end

local function ApplyScale()
    if window then
        window:SetScale((tonumber(ns:GetOption("general", "windowScale")) or 100) / 100)
        if window.grain then
            window.grain:Fit() -- one texel per screen pixel at the new size
        end
    end
end

-- Refreshes switches and counters without touching the layout.
function RefreshState(animate)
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

-- The news page lies over the window as the welcome page does; its button
-- leaves the window on the page it showed.
local function ShowNewsPage()
    if not newsPage then
        newsPage = UI.NewsPage.Build(window, {
            width = WIDTH,
            height = HEIGHT,
        }, {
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
    DisarmReset()
    O.tidyArmed = false
    PlayEmbers()
    Render()
end

-- A friend may have moved to another row while the story was open.
local function CloseStory()
    local origin = O.storyReturn
    O.fellowStory, O.storyReturn = nil, nil
    if origin then
        selectedTabs.campfire = origin.tab
    end
    Render()
    if origin then
        local grid = window.readyGrid
        local offset = origin.offset and grid:IsShown() and grid.offsets[origin.guid]
        window.scroll:ScrollTo(origin.scroll + (offset and offset - origin.offset or 0))
    end
end

function Render()
    window.drawn = {}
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
    window.area:SetShown(searching)
    local page = pages[O.currentPage]
    local tab = CurrentTab(page)
    local blocks, key
    -- A switched-off main feature shows a notice instead of its content.
    local off = not searching and tab.category ~= nil and not ns:IsCategoryEnabled(tab.category)

    if searching then
        local total
        blocks, total = SearchBlocks(O.searchText)
        window.area:Set(L.ui_search_title, total > 0 and ns.Plural("ui_search_results", total):format(total)
            or L.ui_search_none:format(O.searchText))
        key = "search:" .. O.searchText
    else
        blocks = off and {} or tab.blocks()
        key = page.id .. ":" .. tab.id .. ":" .. (O.chronicleWho or "") .. ":" .. (O.chronicleKind or "") .. ":" .. (O.fellowStory or "")
            .. ":" .. (tab.journey and (O.JourneyCharacter() or "*") or "")
    end
    -- The notice names the main feature the tab belongs to: the chronicle's tab "Groups" is the campfire's.
    window.offNotice:SetShown(off)
    window.offNotice.category = tab.category
    window.offNotice.text:SetText(L.ui_off_notice:format(tab.category and L["cat_" .. tab.category] or page.title()))
    window.offNotice.button:SetLabel(L.ui_off_enable)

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
    local left, contentWidth, top = SIDEBAR + PAD, CONTENT_W, Bare(page) and TABS or HEADER
    if storyPerson then
        left, contentWidth = left + O.FELLOW_ASIDE, contentWidth - O.FELLOW_ASIDE
    end
    window.scroll:SetPoint("TOPLEFT", window, "TOPLEFT", left, -top)
    window.scroll.content:SetWidth(contentWidth)

    -- Reset where the tab has settings, at the right end of the tabs.
    window.resetButton:SetShown(not searching and not off and not storyPerson and HasSettings(tab))
    UpdateResetButton()

    -- A tab with a rail leaves it the right part of the content.
    local railCards = not searching and not off and tab.rail and tab.rail() or nil
    local overview = not searching and not off and not storyPerson and tab.fellows and tab.fellows() or nil
    local nearby = not searching and not off and tab.nearby and tab.nearby() or nil
    local aside = railCards and RAIL_GAP + RAIL_W or 0
    local width = railCards and BOOK_W or contentWidth
    window.scroll:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -(PAD + aside), 18)

    local content = window.scroll.content
    local y, rowCount = 0, 0
    -- Above the chronicle's book: whom or which character it is narrowed to.
    if railCards then
        y = O.ChronicleBars(content, tab)
    else
        O.ChronicleBars(nil)
    end
    -- The player's readiness, above the campfire's people.
    local readiness = not searching and not off and tab.readiness and tab.readiness() or nil
    if readiness then
        window.readiness = window.readiness or UI.ReadinessCard(content)
        window.readiness:ClearAllPoints()
        window.readiness:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
        y = y + window.readiness:SetModel(readiness, width) + BLOCK_GAP
        window.readiness:Show()
    elseif window.readiness then
        window.readiness:Hide()
    end
    if readiness and readiness.grid then
        window.readyGrid = window.readyGrid or UI.ReadinessGrid(content)
        local grid = window.readyGrid
        grid:ClearAllPoints()
        grid:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
        y = y + grid:SetModel(readiness.grid, width, y)
        grid:Show()
    elseif window.readyGrid then
        window.readyGrid:Hide()
    end
    for blockIndex, block in ipairs(blocks) do
        local card = cards[blockIndex]
        if not card then
            card = CreateCard(content)
            cards[blockIndex] = card
        end
        if block.title then
            y = y + BLOCK_TITLE
        end
        card.title:SetText(block.title or "")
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
        y = y + offset + BLOCK_GAP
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
    end

    -- The rail scrolls by itself, if it is longer than the window.
    if railCards then
        if not window.rail then
            window.railScroll = UI.Scroll(window)
            window.railScroll:SetPoint("TOPLEFT", window, "TOPLEFT", SIDEBAR + PAD + BOOK_W + RAIL_GAP, -HEADER)
            window.railScroll:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -PAD, 18)
            window.railScroll.content:SetWidth(RAIL_W)
            window.rail = UI.Rail(window.railScroll.content, RAIL_W)
            window.rail:SetPoint("TOPLEFT")
        end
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
        window.railScroll:Hide()
    end

    RenderSplit(page, tab, split)

    window.search.placeholder:SetText(L.ui_search)
    RefreshNav()
    RefreshTabs()
end

function SelectPage(id, kind)
    DisarmReset()
    O.ResetViews()
    O.chronicleKind = kind
    O.currentPage = id
    if O.searchText ~= "" then
        window.search.edit:SetText("") -- triggers Render through the search callback
        window.search.edit:ClearFocus()
    else
        Render()
    end
end

-- The other files of the window call these once it is built.
O.Render, O.SelectPage, O.RefreshState = Render, SelectPage, RefreshState

local function SelectTab(id)
    DisarmReset()
    O.ResetViews()
    selectedTabs[O.currentPage] = id
    Render()
end

local function ResetTab()
    local tab = CurrentTab()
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

-- The first click asks, the second one within a few seconds resets.
local function ResetClicked()
    if resetArmed then
        resetArmed = false
        UpdateResetButton()
        ResetTab()
        return
    end
    resetArmed = true
    resetToken = resetToken + 1
    local token = resetToken
    UpdateResetButton()
    C_Timer.After(4, function()
        if token == resetToken then
            DisarmReset()
        end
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
    bar:SetPoint("TOPLEFT", window, "TOPLEFT", SIDEBAR + PAD - 12, -pixel)
    bar:SetPoint("TOPRIGHT", window, "TOPRIGHT", -(CLOSE_X + CLOSE + 8), -pixel) -- Reset left of close
    bar:SetHeight(TABS)
    local line = UI.Line(window, "divider")
    line:SetPoint("TOPLEFT", window, "TOPLEFT", SIDEBAR, -TABS)
    line:SetPoint("TOPRIGHT", window, "TOPRIGHT", -pixel, -TABS)

    bar.buttons = {}
    function bar.NewTab(index)
        local button = CreateFrame("Button", nil, bar)
        button:SetHeight(TABS)
        button.label = UI.Text(button, 13, "textDim", "medium")
        button.label:SetJustifyV("MIDDLE")
        button.bar = UI.Surface(button, "tab", { label = button.label }) -- the skin places the label on its art
        -- A tab's number beside its name (tab.count), in the accent.
        button.count = UI.Text(button, 12, "accent", "semibold")
        button.count:SetPoint("LEFT", button.label, "RIGHT", 6, 0)
        button.count:SetJustifyV("MIDDLE")
        function button:Paint(over)
            UI.Ink(self.label, (over or self.selected) and "text" or "textDim")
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
    local playing = wanted ~= false and window ~= nil and window:IsShown() and ns:GetOption("general", "embers") == true
        and not UI.skins[UI.skin].still
    for _, set in ipairs(embers) do
        set:SetPlaying(playing and not welcoming and not newsShown)
    end
    if welcomePage then
        welcomePage.embers:SetPlaying(playing and welcoming and not newsShown)
    end
    if newsPage then
        newsPage.embers:SetPlaying(playing and newsShown)
    end
end

local function SavePosition()
    local point, _, relativePoint, x, y = window:GetPoint(1)
    ns.global.window = { point = point, relativePoint = relativePoint, x = x, y = y }
end

-- What stands in the tabs' row besides them: the search's title (no page
-- names itself; the sidebar shows which one is chosen) and the close button
-- at the far right.
local function BuildHead()
    local area = CreateFrame("Frame", nil, window)
    area:SetPoint("LEFT", window, "TOPLEFT", SIDEBAR + PAD, -TABS / 2)
    area:SetSize(CONTENT_W - 60, 40)
    area.name = UI.Text(area, 17, "text", "heading")
    area.desc = UI.Text(area, 12, "textMuted")
    area.desc:SetPoint("TOPLEFT", area.name, "BOTTOMLEFT", 0, -6)
    area.desc:SetWidth(CONTENT_W - 60)
    area.desc:SetWordWrap(false)
    -- Only the search names itself, with a line below (how many hits).
    function area:Set(name, desc)
        self.name:SetText(name)
        self.desc:SetText(desc or "")
        self.name:ClearAllPoints()
        self.name:SetPoint(desc and "TOPLEFT" or "LEFT")
    end
    window.area = area

    UI.CloseButton(window, function()
        window:Hide()
    end, CLOSE, -CLOSE_X, -(TABS - CLOSE) / 2, 110) -- over the welcome and news pages (+100)
end

-- Shown instead of the content while the page's main feature is off; the
-- button opens its tab in the settings, where the switch is.
local function BuildNotice()
    local notice = CreateFrame("Frame", nil, window)
    notice:SetSize(CONTENT_W, 90)
    notice:SetPoint("TOP", window, "TOPLEFT", SIDEBAR + PAD + CONTENT_W / 2, -HEADER - 60)
    notice.text = UI.Text(notice, 14, "textDim", "medium")
    notice.text:SetPoint("TOP")
    notice.text:SetJustifyH("CENTER")
    notice.button = UI.Button(notice, function()
        selectedTabs.general = notice.category or pages[O.currentPage].area.categories[1]
        SelectPage("general")
    end, "primary")
    notice.button:SetPoint("TOP", notice.text, "BOTTOM", 0, -18)
    notice:Hide()
    window.offNotice = notice
end

local function Build()
    BuildPages()
    O.currentPage = pageOrder[1]

    window = CreateFrame("Frame", "FamulusOptionsFrame", UIParent)
    O.window = window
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

    -- Light catching the top edge, across sidebar and content alike. Its
    -- own frame, so that it lies above the sidebar's ground.
    local pixel = UI.Pixel(window)
    local gloss = CreateFrame("Frame", nil, window)
    gloss:SetFrameLevel(window:GetFrameLevel() + 30)
    gloss:SetPoint("TOPLEFT", pixel, -pixel)
    gloss:SetPoint("TOPRIGHT", -pixel, -pixel)
    gloss:SetHeight(pixel)
    UI.Fill(gloss, "sheen")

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
    BuildNotice()

    window.scroll = UI.Scroll(window)

    window:SetScript("OnShow", function(self)
        self.grain:Fit() -- the game's UI scale may have changed while it was closed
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
        O.LeaveFriends()
        UI.CloseMenu()
        -- The news page was asked for once; the next opening shows the window.
        newsShown = false
        if newsPage then
            newsPage:Hide()
        end
        PlayEmbers(false)
        DisarmReset()
        O.ResetViews()
        renderedKey, railKey = nil, nil
        O.listKey, O.detailKey = nil, nil
        window.search.edit:ClearFocus()
        if O.aliasEditor then
            O.aliasEditor:ClearFocus()
        end
    end)
end

function ns:ToggleOptions()
    if not window then
        Build()
    end
    window:SetShown(not window:IsShown())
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
    if O.aliasEditor then
        O.aliasEditor:Load(name, ns.AliasService.GetOwn(name))
    end
end

---------------------------------------------------------------------------
-- Keeping the open window in sync. Several changes in one frame (for
-- example "reset") are folded into a single refresh.
---------------------------------------------------------------------------

local pendingRefresh -- nil, "state" or "layout"

local function FlushRefresh()
    local mode = pendingRefresh
    pendingRefresh = nil
    if not window or not window:IsShown() then
        return -- OnShow renders from scratch anyway
    end
    if mode == "layout" then
        Render()
    else
        RefreshState(true)
    end
end

local function RequestRefresh(mode)
    if not window or not window:IsShown() then
        return
    end
    if not pendingRefresh then
        C_Timer.After(0, FlushRefresh)
    end
    if mode == "layout" or not pendingRefresh then
        pendingRefresh = mode
    end
end

ns:On("OPTION_CHANGED", function(section, key)
    if section == "general" and key == "windowScale" then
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
            or key == "skin")) -- another skin's fonts are wider or narrower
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
    RequestRefresh("state")
end)
ns:On("LOCALE_CHANGED", function()
    RequestRefresh("layout")
end)
-- Data changed (an entry, an alias, a fellow; the guild roster came,
-- so tidying up can count again). Only what shows it is laid out anew: an
-- area's page, a settings tab that counts data (`live`) or the search. Other
-- tabs only refresh their numbers and keep what is open on them.
for _, message in ipairs({ "CHRONICLE_CHANGED", "ALIASES_CHANGED", "FELLOWS_CHANGED", "SOCIAL_CHANGED" }) do
    ns:On(message, function()
        local page = pages[O.currentPage or ""] -- (no page before the window is built)
        local shows = page and (page.area or CurrentTab(page).live)
        RequestRefresh((O.searchText ~= "" or shows) and "layout" or "state")
    end)
end
-- Who is where, or who is up for what, changed: only the tabs that show it
-- are drawn again (the campfire, the overview's strip), and the sidebar's
-- "Online now".
ns:On("NEARBY_CHANGED", function()
    local shown = window and window:IsShown() and O.searchText == "" and O.currentPage == "campfire" and CurrentTab().id
    if shown == "readiness" or shown == "nearby" or (shown == "fellows" and not O.fellowStory) then
        RequestRefresh("layout")
    elseif window and window:IsShown() then
        RequestRefresh("state")
    end
end)
ns:On("PROFILE_CHANGED", function()
    ApplyScale()
    PlayEmbers()
    RequestRefresh("layout")
end)

-- New on the account: the window opens by itself, once, on the welcome
-- page. A new player waited for something to happen and never typed /fam,
-- so sharing stayed off. A moment after login, not under the loading screen.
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

