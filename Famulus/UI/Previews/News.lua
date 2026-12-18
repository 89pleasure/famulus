-- Release examples use local samples only, even when sharing is disabled.
local _, ns = ...
local UI, L = ns.UI, ns.L
local Scenes, Shared = UI.Previews.scenes, UI.Previews.Shared

local function Label(parent, x, y, width, token, size)
    local text = UI.Text(parent, size or UI.fontSize.body, token or "text")
    text:SetPoint("TOPLEFT", x, -y)
    text:SetWidth(width)
    text:SetJustifyH("LEFT")
    return text
end

-- Wool Cloth, using the same artwork even before the item cache is ready.
local WOOL_ICON = 132911
local function ItemLabel(parent, x, y, width, size, texture)
    size = size or UI.iconSize.item
    local icon = parent:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(texture or WOOL_ICON)
    icon:SetSize(size, size)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon:SetPoint("TOPLEFT", x, -y)
    UI.ItemIconEdge(parent, icon)
    return Label(parent, x + size + UI.iconGap, y + 2, width)
end

-- Both stories use the same local sample. Never query real bags or guild members.
local requesters = { 3, 4, 1 }
local BAGS, BANK = 5, 12
local function SampleName(i)
    return UI.exchangeBullet .. ns.FellowService.SamplePerson(requesters[i]).name
end

local function StockText(key, n)
    return ns.Plural(key, n):format(n)
end

local function ShowSample(self)
    if self.recipe then
        UI.ShowTip(self, L.ui_exchange_recipe_desc, L.ui_exchange_recipe_164)
    elseif self.stock then
        UI.ShowTip(self, nil, StockText("ui_exchange_bags", BAGS) .. "\n" .. StockText("ui_exchange_bank", BANK))
    else
        local lines = { L.ui_exchange_wool, UI.Colored("success", L.tt_exchange_wanted) }
        for i = 1, #requesters do
            lines[#lines + 1] = UI.Colored(i == 3 and "tooltipOffline" or "tooltipGuild", SampleName(i))
        end
        UI.ShowTip(self, nil, table.concat(lines, "\n"))
    end
end

local function SampleTarget(card, left, width, stock, recipe)
    local target = CreateFrame("Frame", nil, card)
    target:SetPoint("TOPLEFT", left, recipe and -134 or -102)
    target:SetSize(width, 32)
    target.stock, target.recipe = stock, recipe
    target:EnableMouse(true)
    target:SetScript("OnEnter", ShowSample)
    target:SetScript("OnLeave", UI.HideTip)
    target:SetScript("OnHide", UI.HideTip)
    return target
end

Scenes.guildBoard = {
    Build = function(scene)
        Shared.Ground(scene)
        scene.cards = {}
        for i = 1, 2 do
            local card = Shared.Panel(scene, "board", "boardBorder")
            card:SetSize(252, 224)
            card:SetPoint("CENTER", (i == 1 and -1 or 1) * 132, 0)
            UI.CampfireHeader(card)
            card.crest = UI.Crest(card, UI.iconSize.boardCrest)
            card.crest:SetPoint("TOPLEFT", 12, -12)
            UI.FitCampfireHeader(card, card.crest, 40)
            card.name = Label(card, 64, 15, 176, "text", UI.fontSize.featuredTitle)
            card.class = Label(card, 64, 36, 176, "textMuted", UI.fontSize.metadata)
            card.side = Label(card, 14, 81, 220, "textMuted")
            card.item = ItemLabel(card, 14, 108, 148, UI.iconSize.boardItem)
            card.itemTarget = SampleTarget(card, 10, 180)
            if i == 1 then
                local bag = UI.Icon(card, "backpack", UI.iconSize.action, "textMuted")
                bag:SetPoint("TOPRIGHT", -42, -110)
                card.count = Label(card, 216, 110, 34, "textMuted", UI.fontSize.metadata)
                card.stockTarget = SampleTarget(card, 190, 60, true)
                UI.ExchangeStockFeedback(card.stockTarget, bag, card.count)
                local plans = ns.ExchangeService.RecipeItem(164)
                card.recipe = ItemLabel(card, 14, 140, 198, UI.iconSize.boardItem, plans.icon)
                card.recipeTarget = SampleTarget(card, 10, 232, false, true)
            end
            local line = UI.Line(card)
            line:SetPoint("TOPLEFT", 0, -176)
            line:SetPoint("TOPRIGHT", 0, -176)
            card.footer = Label(card, 14, 190, 224, "textDim")
            scene.cards[i] = card
        end
        scene.hint = Label(scene, 0, 294, scene.width, "textDim")
        scene.hint:SetJustifyH("CENTER")
        scene:HookScript("OnHide", function()
            for _, card in ipairs(scene.cards) do
                UI.HideTip(card.itemTarget)
                if card.stockTarget then UI.HideTip(card.stockTarget) end
                if card.recipeTarget then UI.HideTip(card.recipeTarget) end
            end
        end)
    end,
    Fill = function(scene)
        scene.hint:SetText(L.ui_news_tip_hint)
        for i, card in ipairs(scene.cards) do
            local person = ns.FellowService.SamplePerson(i)
            card.crest:SetPerson(person.name, person.class)
            card.name:SetText(person.name)
            UI.Ink(card.name, "class" .. person.class)
            card.class:SetText(LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[person.class] or "")
            card.side:SetText(i == 1 and L.ui_exchange_want or L.ui_exchange_offer)
            card.item:SetText(L.ui_exchange_wool)
            if card.recipe then card.recipe:SetText(L.ui_exchange_recipe_164) end
            if card.count then card.count:SetText(StockText("ui_exchange_count", BAGS + BANK)) end
            card.footer:SetText(i == 1 and L.ui_exchange_mail or L.ui_action_whisper)
        end
    end,
}

Scenes.stock = {
    Build = function(scene)
        Shared.Ground(scene)
        local tip = Shared.Panel(scene, "control", "accentLine")
        tip:SetSize(268, 166)
        tip:SetPoint("CENTER", -96, 0)
        scene.item = ItemLabel(tip, 18, 18, 194)
        scene.wanted = Label(tip, 18, 57, 230, "success")
        scene.names = {}
        for i = 1, 3 do
            scene.names[i] = Label(tip, 18, 58 + i * 22, 234, i == 3 and "tooltipOffline" or "tooltipGuild")
        end
        local bag = Shared.Panel(scene, "board", "boardBorder")
        bag:SetSize(170, 114)
        bag:SetPoint("LEFT", tip, "RIGHT", 16, 0)
        UI.Icon(bag, "backpack", 18, "accent"):SetPoint("TOPLEFT", 16, -16)
        scene.count = Label(bag, 42, 16, 104, "accent")
        scene.bags = Label(bag, 16, 49, 142)
        scene.bank = Label(bag, 16, 74, 142)
    end,
    Fill = function(scene)
        scene.item:SetText(L.ui_exchange_wool)
        scene.wanted:SetText(L.tt_exchange_wanted)
        for i, name in ipairs(scene.names) do
            name:SetText(SampleName(i))
        end
        scene.count:SetText(StockText("ui_exchange_count", BAGS + BANK))
        scene.bags:SetText(StockText("ui_exchange_bags", BAGS))
        scene.bank:SetText(StockText("ui_exchange_bank", BANK))
    end,
}

-- Only recolour this miniature. No profile writes or global theme changes.
local function Preview(scene, id)
    scene.selected = id
    local accent = "schemeAccent_" .. id
    scene.window.shape.fill:SetColor("schemeWindow_" .. id)
    scene.sidebar.shape.fill:SetColor("schemeCard_" .. id)
    scene.window.shape.border:SetColor(accent, 0.55)
    scene.rule:SetGradient("HORIZONTAL", accent, "schemeAccent2_" .. id)
    UI.Ink(scene.heading, accent)
    UI.Ink(scene.exchangeLabel, accent)
    for _, row in ipairs(scene.posts) do
        row.shape.fill:SetColor("schemeCard_" .. id)
        UI.Ink(row.note, accent)
    end
    for _, button in ipairs(scene.choices) do
        button.mark:SetShown(button.id == id)
    end
    scene.caption:SetText(L["g_accent_" .. id])
    UI.Ink(scene.caption, accent)
end

Scenes.palette = {
    Build = function(scene)
        Shared.Ground(scene)
        local window = Shared.Panel(scene, "window", "cardBorder")
        scene.window = window
        window:SetSize(540, 244)
        window:SetPoint("CENTER", 0, 24)
        scene.sidebar = Shared.Panel(window, "sidebar", "cardBorder")
        scene.sidebar:SetSize(164, 242)
        scene.sidebar:SetPoint("TOPLEFT", 1, -1)
        scene.nav = {}
        local search = Shared.Panel(scene.sidebar, "input", "inputBorder")
        search:SetSize(140, 28)
        search:SetPoint("TOPLEFT", 12, -12)
        UI.Icon(search, "search", 14, "textMuted"):SetPoint("LEFT", 8, 0)
        scene.search = Label(search, 30, 6, 104, "inputHint")
        for i, key in ipairs(ns.categories) do
            local top = 56 + (i - 1) * 38
            UI.Icon(scene.sidebar, UI.areaIcons[key], 15, "textDim"):SetPoint("TOPLEFT", 12, -top)
            scene.nav[i] = Label(scene.sidebar, 34, top, 126, "textDim")
            if key == "exchange" then scene.exchangeLabel = scene.nav[i] end
        end
        scene.heading = Label(window, 182, 15, 320, "accent", UI.fontSize.pageTitle)
        scene.desc = Label(window, 182, 45, 340, "textDim")
        scene.tab = Label(window, 182, 89, 150)
        UI.Icon(window, "gear", 14, "textDim"):SetPoint("TOPRIGHT", -18, -89)
        scene.settings = Label(window, 340, 89, 160, "textDim")
        scene.settings:SetJustifyH("RIGHT")
        local bar = CreateFrame("Frame", nil, window)
        bar:SetSize(74, 2)
        bar:SetPoint("TOPLEFT", 182, -110)
        scene.rule = UI.Rect(bar, "accent")
        scene.posts = {}
        for i = 1, 2 do
            local row = Shared.Panel(window, "card", "cardBorder")
            row:SetSize(340, 48)
            row:SetPoint("TOPLEFT", 182, -124 - (i - 1) * 56)
            row.crest = UI.Crest(row, 32)
            row.crest:SetPoint("LEFT", 8, 0)
            row.name = Label(row, 48, 15, 154)
            row.note = Label(row, 204, 15, 124)
            row.note:SetJustifyH("RIGHT")
            scene.posts[i] = row
        end
        scene.choices = {}
        for i, id in ipairs(UI.accents) do
            local button = CreateFrame("Button", nil, scene)
            button.id = id
            button:SetSize(30, 30)
            button:SetPoint("TOPLEFT", 31 + (i - 1) * 35, -278)
            UI.Icon(button, "circle", 14, "schemeAccent_" .. id):SetPoint("CENTER")
            button.mark = UI.Icon(button, "ring", 22, "schemeAccent_" .. id)
            button.mark:SetPoint("CENTER")
            button:SetScript("OnClick", function(self) Preview(scene, self.id) end)
            scene.choices[i] = button
        end
        scene.caption = Label(scene, 216, 285, 340)
    end,
    Fill = function(scene)
        scene.search:SetText(L.ui_search)
        scene.desc:SetText(L.area_exchange_desc)
        scene.tab:SetText(L.ui_tab_overview)
        scene.settings:SetText(L.cat_general)
        for i, key in ipairs(ns.categories) do scene.nav[i]:SetText(L["area_" .. key]) end
        scene.heading:SetText(L.area_exchange)
        for i, row in ipairs(scene.posts) do
            local person = ns.FellowService.SamplePerson(i)
            row.crest:SetPerson(person.name, person.class)
            row.name:SetText(person.name)
            row.note:SetText(i == 1 and L.ui_exchange_want or L.ui_exchange_offer)
        end
        Preview(scene, scene.selected or ns:GetOption("general", "accent"))
    end,
}
