-- The update page opens on request. Only the selected example is built.
-- Navigation uses the regular page actions and never changes sharing options.
local _, ns = ...
local L = ns.L
local UI = ns.UI

local NewsPage = {}
UI.NewsPage = NewsPage

local Splash = UI.Splash
local DETAIL_GAP = UI.space.panel -- between the picture and the text below it

-- Builds the page over `window`. size: { width, height } of the
-- window. done() returns to the previous view. open(target, filter) follows
-- an optional destination. Full refreshes handle language and font changes.
function NewsPage.Build(window, size, actions)
    local page = Splash.Build(window, size)
    page.newsRows = true
    page.chosen = 1
    local stageTop = Splash.Sky(page)
    local head = Splash.Head(page)
    page.eyebrow, page.title, page.lede = head.eyebrow, head.title, head.lede

    page.rows = {}
    for index = 1, ns.NewsService.COUNT do
        page.rows[index] = Splash.Row(page, function()
            if page.chosen ~= index then
                page.chosen = index
                page:SelectStory(true)
            end
        end, nil, ns.NewsService.ITEMS[index].kind == "highlight")
        page.rows[index].mark:SetWidth(3)
    end

    -- The chosen news in full, below the picture or in its place.
    local stage = page.stage
    stage.news = true
    local detail = Splash.Detail(page, stage.width)
    page.detail = detail
    page.open = Splash.FootButton(page, function()
        local item = page.model.items[page.chosen]
        actions.open(item.target, item.filter)
    end, "primary", 40)
    page.open:SetPoint("BOTTOMRIGHT", -Splash.SIDE, (Splash.FOOT_H - Splash.FOOT_BUTTON) / 2)
    page.thanks = UI.Text(page, UI.fontSize.body, "text", "medium")
    page.thanks:SetPoint("BOTTOM", page, "BOTTOM", 0, Splash.FOOT_H / 2 + 2)
    page.adventure = UI.Text(page, UI.fontSize.body, "textDim")
    page.adventure:SetPoint("TOP", page, "BOTTOM", 0, Splash.FOOT_H / 2 - 2)
    page.hint = UI.Text(detail, UI.fontSize.caption, "textDim")
    page.hint:SetPoint("TOPRIGHT")
    page.hint:SetWidth(stage.width / 2)
    page.hint:SetJustifyH("RIGHT")
    page.hint:SetJustifyV("MIDDLE")
    page.done = Splash.FootButton(page, function()
        actions.done()
    end, "secondary", 40)
    page.done:SetPoint("BOTTOMLEFT", Splash.SIDE, (Splash.FOOT_H - Splash.FOOT_BUTTON) / 2)

    function page:Refresh()
        local model = ns.NewsService.Model()
        self.model = model
        -- Keep the version prefix lowercase in the uppercase eyebrow.
        self.eyebrow:SetText((string.gsub(ns.Upper(L.ui_news_title:format("\001")), "\001", "v" .. model.release)))
        self.title:SetText(L.ui_news_heading)
        self.lede:SetText(L.ui_news_lede)
        local anchor, gap = self.lede, UI.space.section
        local mixed = false
        for i = 2, #model.items do
            if model.items[i].kind ~= model.items[1].kind then mixed = true break end
        end
        for index, row in ipairs(self.rows) do
            local item = model.items[index]
            Splash.FillRow(row, {
                icon = item.icon, name = item.title, line = item.short, lit = item.highlight,
                pill = mixed and item.kind or nil, pillLit = item.highlight,
            })
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -gap)
            anchor, gap = row, 4
        end
        self.thanks:SetText(L.ui_news_thanks)
        self.adventure:SetText(L.ui_news_adventure)
        self.done:SetLabel(L.ui_news_done)
        self:SelectStory()
    end

    local function Fade(progress)
        stage:SetAlpha(0.65 + 0.35 * progress)
    end

    function page:SelectStory(animate)
        Splash.Choose(self.rows, self.chosen)
        local item = self.model.items[self.chosen]
        self:PlaceStage(stageTop)
        local pictured = UI.Previews.Show(stage, item.preview)
        if pictured and item.focus then
            UI.Previews.Focus(stage, item.focus)
        end
        detail:ClearAllPoints()
        detail:SetPoint("TOPLEFT", stage, pictured and "BOTTOMLEFT" or "TOPLEFT", 0, pictured and -DETAIL_GAP or 0)
        detail.icon:SetTexture(UI.media[item.icon])
        detail.kind:SetText(ns.Upper(item.kind))
        detail.title:SetText(item.title)
        detail.text:SetText(item.text)
        self:RefreshAction()
        if animate and pictured and self:IsVisible() and not UI.skins[UI.skin].still then
            Fade(0)
            UI.Tween(stage, 0.16, Fade)
        else
            UI.CancelTween(stage)
            Fade(1)
        end
    end

    function page:RefreshAction()
        local item = self.model.items[self.chosen]
        self.open:SetShown(item.target ~= nil)
        local feature = item.target and ns.features[item.target]
        local off = feature and not feature.enabled
        self.hint:SetShown(off or false)
        if item.target then
            self.open:SetLabel((off or item.filter == "mail") and L.ui_off_enable or L["ui_news_open_" .. (item.filter or item.target)])
            if off then
                self.hint:SetText(L.ui_off_notice:format(L["area_" .. item.target]))
            end
        end
    end

    -- It starts again at the first row when it closes.
    page:SetScript("OnHide", function()
        UI.CancelTween(stage)
        Fade(1)
        page.chosen = 1
        local palette = stage.scenes.palette
        if palette then palette.selected = nil end
        local plans = stage.scenes.setupPlans
        if plans then
            for _, card in ipairs(plans.cards) do card.action:Set(L.ui_ready_interest, "wave", false) end
        end
    end)
    return page
end
