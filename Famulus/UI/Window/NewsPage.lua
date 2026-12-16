-- The news page: what is new in this release, over the window on the splash
-- frame the welcome page shares (UI/Window/Splash.lua). It never opens by
-- itself; only the news card's button does (ns:ShowNews in
-- UI/Window/Options.lua, which also decides when it shows). At the left the
-- release, a heading, a lede and a row per piece of news (Core/NewsService.lua)
-- with its kind, title and a short line, to skim; a click chooses one
-- (pointing does not, so the right side does not flicker as the mouse
-- passes). At the right the chosen one in full: its picture with the whole
-- text below, or without a picture its title and text. One button at the
-- foot closes it. Built the first time it is shown.

local _, ns = ...
local L = ns.L
local UI = ns.UI

local NewsPage = {}
UI.NewsPage = NewsPage

local Splash = UI.Splash
local DETAIL_GAP = UI.space.panel -- between the picture and the text below it

-- Builds the page over `window`. size: { width, height } of the
-- window. actions: done() (the button at the foot). Returns the page;
-- page:Refresh() lays it out anew (language, look); page.embers are its
-- sparks, to play while it is shown.
function NewsPage.Build(window, size, actions)
    local page = Splash.Build(window, size)
    page.newsRows = true
    page.chosen = 1
    local head = Splash.Head(page)
    page.eyebrow, page.title, page.lede = head.eyebrow, head.title, head.lede

    page.rows = {}
    for index = 1, ns.NewsService.COUNT do
        page.rows[index] = Splash.Row(page, function()
            if page.chosen ~= index then
                page.chosen = index
                page:Refresh()
            end
        end)
    end

    -- The chosen news in full, below the picture or in its place.
    local stage = page.stage
    local detail = CreateFrame("Frame", nil, page)
    detail:SetSize(stage.width, 1)
    detail.title = UI.Text(detail, UI.fontSize.pageTitle, "text", "heading")
    detail.title:SetPoint("TOPLEFT")
    detail.title:SetWidth(stage.width)
    detail.title:SetJustifyH("LEFT")
    detail.text = UI.Text(detail, UI.fontSize.body, "textDim")
    detail.text:SetWidth(stage.width)
    detail.text:SetJustifyH("LEFT")
    detail.text:SetSpacing(4)
    page.detail = detail

    page.done = Splash.FootButton(page, function()
        actions.done()
    end, "primary", 48)
    page.done:SetPoint("BOTTOMRIGHT", -Splash.SIDE, (Splash.FOOT_H - Splash.FOOT_BUTTON) / 2)

    function page:Refresh()
        local model = ns.NewsService.Model()
        -- "NEW IN v0.6.0": the words in upper case, the version as the website names it.
        self.eyebrow:SetText((string.gsub(ns.Upper(L.ui_news_title:format("\001")), "\001", "v" .. model.release)))
        self.title:SetText(L.ui_news_heading)
        self.lede:SetText(L.ui_news_lede)
        local anchor, gap = self.lede, UI.space.section
        for index, row in ipairs(self.rows) do
            local item = model.items[index]
            Splash.FillRow(row, {
                icon = item.icon, name = item.title, line = item.short, lit = true, pill = item.kind,
            })
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -gap)
            anchor, gap = row, 4
        end
        Splash.Choose(self.rows, self.chosen)

        local item = model.items[self.chosen]
        self:PlaceStage(Splash.START_TOP)
        local pictured = UI.Previews.Show(stage, item.preview)
        if pictured and item.focus then
            UI.Previews.Focus(stage, item.focus)
        end
        detail:ClearAllPoints()
        detail:SetPoint("TOPLEFT", stage, pictured and "BOTTOMLEFT" or "TOPLEFT", 0, pictured and -DETAIL_GAP or 0)
        detail.title:SetShown(not pictured)
        detail.title:SetText(item.title)
        detail.text:ClearAllPoints()
        if pictured then
            detail.text:SetPoint("TOPLEFT")
        else
            detail.text:SetPoint("TOPLEFT", detail.title, "BOTTOMLEFT", 0, -UI.space.action)
        end
        detail.text:SetText(item.text)
        self.done:SetLabel(L.ui_news_done)
    end

    -- It starts again at the first row when it closes.
    page:SetScript("OnHide", function()
        page.chosen = 1
    end)
    return page
end
