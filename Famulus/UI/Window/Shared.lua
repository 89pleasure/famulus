-- What the settings window's files share (UI/Window/, Options.lua last): its
-- measures, the tables they fill and the state more than one of them reads.
-- The state is a field of UI.Options (O.window, O.currentPage, ...): a file
-- that kept its own copy of a value would not see it change.

local _, ns = ...
local UI = ns.UI

local O = {}
UI.Options = O

O.WIDTH, O.HEIGHT = 1180, 730
O.SIDEBAR, O.PAD = 224, 28
O.CONTENT_W = O.WIDTH - O.SIDEBAR - O.PAD * 2
-- HEAD: the sidebar's top: logo, name and tagline. The content starts at the
-- window's top. TABS: the page's tabs there, close at their right; HEADER:
-- from the top to where the content begins.
O.HEAD, O.TABS = 76, 48
O.HEADER = O.TABS + 20
-- The chronicle's story tabs: the book, and beside it a rail that stays put
-- while the book scrolls.
O.BOOK_W, O.RAIL_GAP = 600, 28
O.RAIL_W = O.CONTENT_W - O.BOOK_W - O.RAIL_GAP
O.NAV_ROW = 34
O.BLOCK_GAP, O.BLOCK_TITLE = 22, 24

O.AREA_ICONS = { aliases = "tag", chronicle = "flag", campfire = "people" }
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
-- Layouts of main features. One returns the tabs of the area's page and its
-- tab in the settings.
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
-- O.readinessDraft: the readiness being set at the campfire ({ kinds, dungeon }), or nil.
-- O.readyFilter: activity on the Readiness tab, or nil for everyone.
-- O.storyReturn: campfire tab and scroll position to restore after a fellow's story.
O.tidyArmed = false -- the fellows' tidying up asks first, too
-- O.aliasEditor: input row of the aliases page, once it has been shown.

function O.CurrentTab(page)
    page = page or O.pages[O.currentPage]
    local wanted = O.selectedTabs[page.id]
    for _, tab in ipairs(page.tabs) do
        if tab.id == wanted then
            return tab
        end
    end
    return page.tabs[1]
end

-- Forgets what the areas' views were narrowed to or armed for: on another
-- page or tab, and when the window closes.
function O.ResetViews()
    O.tidyArmed = false
    O.chronicleWho, O.chronicleKind, O.chroniclePages, O.fellowStory = nil, nil, nil, nil
    O.journeyCharacter, O.journeyAll = nil, false
    O.readinessDraft = nil
    O.readyFilter, O.storyReturn = nil, nil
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
