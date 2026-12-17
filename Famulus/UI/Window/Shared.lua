-- What the settings window's files share (UI/Window/, Options.lua last): its
-- measures, the tables they fill and the state more than one of them reads.
-- The state is a field of UI.Options (O.window, O.currentPage, ...): a file
-- that kept its own copy of a value would not see it change.

local _, ns = ...
local UI = ns.UI

local O = {}
UI.Options = O

-- Cell order in tools/make_media.py. Crop the 170-pixel cells to 160
-- so filtering cannot bleed between pages.
local HEADER_ART = {
    chronicle = 0, campfire = 1, readiness = 2, exchange = 3,
    aliases = 4, general = 5, about = 6, search = 7,
}

O.ART_X = 218

function O.HeaderEngraving(area, anchor)
    local glow = anchor:CreateTexture(nil, "BACKGROUND", nil, 5)
    glow:SetTexture(UI.media.shadow)
    glow:SetTexCoord(0, 1, 0.18, 1)
    glow:SetWidth(2 * (O.ART_X - 4))
    glow:SetPoint("TOPRIGHT", -4, -4)
    UI.Tint(glow, "headerGlow")

    local art = area:CreateTexture(nil, "BACKGROUND")
    art:SetPoint("TOP", anchor, "TOPRIGHT", -O.ART_X, -4)
    art:SetTexture(UI.media.headers)
    UI.Tint(art, "headerArt")
    area.art = art

    return art, glow
end

function O.SetEngraving(area, pageId)
    local cell = HEADER_ART[pageId]
    if area.artCell ~= cell then
        area.artCell = cell
        area.art:SetShown(cell ~= nil)
        if cell then
            local x, y = 6 + cell % 3 * 170, 6 + math.floor(cell / 3) * 170
            area.art:SetTexCoord(x / 512, (x + 160) / 512, y / 512, (y + 160) / 512)
        end
    end
end

O.WIDTH, O.HEIGHT = 1180, 800
O.SIDEBAR, O.PAD = 224, 28
O.CONTENT_W = O.WIDTH - O.SIDEBAR - O.PAD * 2
-- Align the sidebar logo and the page introduction above the tab row.
O.HEAD, O.TABS = 76, 48
O.TAB_TOP = O.HEAD - 12
O.ART_SIZE = O.TAB_TOP + O.TABS - 8
O.HEADER = O.TAB_TOP + O.TABS + 20
-- The chronicle's story tabs: the book, and beside it a rail that stays put
-- while the book scrolls.
O.BOOK_W, O.RAIL_GAP = 600, 28
O.RAIL_W = O.CONTENT_W - O.BOOK_W - O.RAIL_GAP
O.NAV_ROW = 34
O.BLOCK_GAP, O.BLOCK_TITLE = UI.space.section, UI.space.section

O.AREA_ICONS = UI.areaIcons
-- Rows that stand for a person: an avatar with an initial in front, a
-- button to remove them behind. A click calls item.open, the button
-- item.remove.
O.PERSON_ROWS = { alias = true, fellow = true }
-- People a list shows at most: the fellows' list, and the search
-- per tab (rows are never freed); the rest are counted.
O.FELLOW_ROWS = 60

O.pages, O.pageOrder = {}, {}
O.selectedTabs = {}
O.rows, O.cards, O.navButtons = {}, {}, {}
O.embers = {} -- the sparks in the background, one set per ground
-- Each layout returns its content tabs and its own Settings tab.
-- O.settingsPage keeps the content selection intact while configuring a feature.
O.layouts = {}

-- O.window: the window, once built.
O.searchText = ""
-- O.currentPage: the page shown.
-- O.listKey, O.detailKey: settings tab and entry the list and the detail were last laid out for.
-- O.chronicleWho: the friend the chronicle's book is narrowed to, or nil.
-- O.chronicleKind: the group of kinds the chronicle's book is narrowed to ("deaths"), or nil.
-- O.chroniclePages: how many pages of 50 events its book shows; nil: one.
-- O.journeyCharacter: the own character My journey is narrowed to; nil: the one playing.
O.journeyAll = false -- My journey shows every own character
-- O.fellowStory: the fellow whose story is open, or nil.
-- O.readinessDraft: the plan being edited in Readiness ({ kinds, dungeon }), or nil.
-- O.readyFilter: activity on the Readiness page, or nil for everyone.
-- O.storyReturn: page, Campfire tab and scroll position to restore after a fellow's story.
-- O.aliasEditor: input row of the aliases page, once it has been shown.

function O.CurrentTab(page)
    page = page or O.pages[O.currentPage]
    local wanted = O.settingsPage == page.id and "settings" or O.selectedTabs[page.id]
    for _, tab in ipairs(page.tabs) do
        if tab.id == wanted then
            return tab
        end
    end
    return page.tabs[1]
end

-- Forgets what the areas' views were narrowed to: on another
-- page or tab, and when the window closes.
function O.ResetViews()
    O.chronicleWho, O.chronicleKind, O.chroniclePages, O.fellowStory = nil, nil, nil, nil
    O.journeyCharacter, O.journeyAll = nil, false
    O.readyFilter, O.readyRoles, O.storyReturn = nil, nil, nil
end

-- Whether any of an area's categories is switched on.
function O.AreaOn(area)
    for _, category in ipairs(area.categories) do
        if ns:IsCategoryEnabled(category) then
            return true
        end
    end
    return false
end
