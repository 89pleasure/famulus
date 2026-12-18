-- Exchange editor and guild notice board.
local _, ns = ...
local UI, L, Service = ns.UI, ns.L, ns.ExchangeService
local exchange = ns.features.exchange
local Search = ns.ItemSearchService
local GAP, PAD = UI.space.action, UI.space.card

local function Refresh()
    ns:Fire("EXCHANGE_CHANGED", "view")
end

local function Place(frame, parent, x, y, width)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    frame:SetWidth(width)
    frame:Show()
    return frame
end

local function Click(button)
    button.action()
end

local STRIP_WIDTH = UI.loadingWidth
UI.exchangeBullet = "|T" .. UI.media.bullet .. ":12:12|t "

-- Both tooltip types use the same fixed-width texture regardless of font.
function UI.RecommendationStar()
    local r, g, b = UI.Color("accent")
    return string.format("|T%s:12:12:0:0:64:64:0:64:0:64:%d:%d:%d|t ",
        UI.media.star, math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
end

-- Resolve only the short list under the pointer, never the entire inventory.
local function RecipeTip(ids)
    local heading = UI.RecommendationStar() .. UI.Colored("accent", L.ui_exchange_recommended_for)
    local lines = { L.ui_exchange_recipe_desc, "", heading }
    for i = 1, math.min(5, #ids) do
        local id = ids[i]
        local name
        if C_Item.GetItemNameByID then name = C_Item.GetItemNameByID(id) end
        if not ns.ChatService.IsPlainText(name) then name = C_Item.GetItemInfo(id) end
        lines[#lines + 1] = UI.exchangeBullet .. (ns.ChatService.IsPlainText(name) and name or ("#" .. id))
    end
    if #ids > 5 then lines[#lines + 1] = ns.Plural("ui_exchange_more", #ids - 5):format(#ids - 5) end
    return table.concat(lines, "\n")
end

local function ItemButton(parent, compact, qualityColor)
    local button = CreateFrame("Button", nil, parent)
    if compact then
        button.ground = UI.Surface(button, "control")
        button.hover = UI.Rect(button, "hover", { layer = "BORDER" })
        button.hover:Hide()
    end
    button.icon = button:CreateTexture(nil, "ARTWORK")
    local size = compact and UI.iconSize.item or UI.iconSize.boardItem
    button.icon:SetSize(size, size)
    button.iconEdge = UI.ItemIconEdge(button, button.icon)
    button.icon:SetPoint("LEFT", compact and GAP or 0, 0)
    button.label = UI.Text(button, UI.fontSize.control, "text")
    button.label:SetPoint("LEFT", button.icon, "RIGHT", UI.iconGap, 0)
    button.mark = UI.Text(button, UI.fontSize.symbol, "accent")
    button.mark:SetPoint("RIGHT", -GAP, 0)
    if compact then
        button.ground.opts.dangerLabel, button.ground.opts.restInk = button.mark, "textMuted"
    end
    function button:Fill(item, mark, action, highlighted)
        self.id, self.skill = item.id, item.skill
        self.loading = item.pending and not item.failed
        self.action = not self.loading and action or nil
        if compact then
            self.disabled = not self.action
            self.ground.opts.danger = mark == "×"
            self.ground:Set(highlighted and "chosen" or nil)
            UI.Ink(self.mark, self.ground.opts.danger and (self.ground.opts.hovered and "danger" or "textMuted") or "accent")
            if self.disabled then self:ResetFeedback() end
        end
        self.iconEdge:SetShown(not self.loading and item.icon ~= nil)
        self.icon:SetShown(not self.loading)
        self.label:SetShown(not self.loading)
        self.mark:SetShown(not self.loading)
        if self.loading then
            exchange.WatchItem(item.id)
            if not self.strip then
                self.strip = UI.LoadingStrip(self)
                self.strip:SetPoint("LEFT", 6, 0)
            end
            self.strip:Show()
        else
            if self.strip then self.strip:Hide() end
            local inset = item.icon and 0.08 or 0
            self.icon:SetTexCoord(inset, 1 - inset, inset, 1 - inset)
            self.icon:SetTexture(item.icon or UI.media.chest)
            self.label:SetText((compact or qualityColor) and UI.QuestRewardName(item.name, item.quality) or item.name)
            self.mark:SetText(mark or "")
        end
    end
    button:SetScript("OnEnter", function(self)
        if self.loading then return end
        if self.hover and self.action then self.hover:Fade(true) end
        if self.skill then
            local note = self.recommendation and RecipeTip(self.recommendation) or L.ui_exchange_recipe_desc
            UI.ShowTip(self, note, L["ui_exchange_recipe_" .. self.skill])
        elseif GameTooltip and GameTooltip.SetItemByID then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetItemByID(self.id)
            if self.demoMail then exchange.DemoRecipeTooltip(GameTooltip, self.id) end
            if self.recommendation then
                local r, g, b = UI.Color("accent")
                GameTooltip:AddLine(UI.RecommendationStar() .. L.ui_exchange_legend_recommended_desc, r, g, b, true)
            end
            if self.action and self.actionHint then
                local r, g, b = UI.Color("accent")
                GameTooltip:AddLine(self.actionHint, r, g, b, true)
            end
            GameTooltip:Show()
        end
    end)
    local function HideTip(self)
        UI.HideTip(self)
        if self.hover then self.hover:Fade(false) end
        if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end
    button:SetScript("OnLeave", HideTip)
    button:SetScript("OnHide", function(self)
        HideTip(self)
        if self.strip then self.strip:Hide() end
    end)
    button:SetScript("OnShow", function(self)
        if self.loading then self.strip:Show() end
    end)
    button:SetScript("OnClick", function(self)
        if self.action then self.action() end
    end)
    if compact then UI.ControlFeedback(button, button.hover, button.ground) end
    return button
end

UI.ExchangeItemButton = ItemButton

-- Break between professions before the client can orphan a rank.
function UI.SetExchangeJobs(label, jobs, width)
    label:SetWidth(0)
    label:SetText(jobs)
    if UI.TextWidth(label) > width then
        label:SetText((jobs:gsub(" · ", "\n")))
    end
    label:SetWidth(width)
end

local function Panel(parent)
    local panel = CreateFrame("Frame", nil, parent)
    panel.surface = UI.Surface(panel, "panel", { board = true })
    return panel
end

local function Name(member)
    local name = member.class and UI.Colored("class" .. member.class, member.name) or member.name
    return Service.DisplayName(member, name)
end

-- Only personal matches have a direction. Search and stock are independent.
local function Marker(parent, x, height)
    local mark = parent:CreateTexture(nil, "ARTWORK")
    mark:SetSize(2, height)
    mark:SetPoint("LEFT", x, 0)
    return mark
end

local function Explain(self)
    UI.ShowTip(self, L[self.key .. "_desc"], L[self.key])
end

local function Legend(parent)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetHeight(38)
    -- Match the tab divider without moving the centred legend entries.
    local rule = UI.Line(bar, "mainDivider")
    rule:SetPoint("TOPLEFT", -UI.Options.PAD, 0)
    rule:SetPoint("TOPRIGHT", UI.Options.PAD - UI.Pixel(parent), 0)
    local entries = {}
    bar.entries = entries
    local function Entry(key, media, token)
        local entry = CreateFrame("Frame", nil, bar)
        entry.key = "ui_exchange_legend_" .. key
        entry:EnableMouse(true)
        entry:SetScript("OnEnter", Explain)
        entry:SetScript("OnLeave", UI.HideTip)
        entry:SetScript("OnHide", UI.HideTip)
        local icon
        if media then
            icon = UI.Icon(entry, media, UI.iconSize.action, token)
            icon:SetPoint("LEFT")
        else
            entry.marker = Marker(entry, 0, UI.iconSize.inline)
            UI.Paint(entry.marker, token)
            icon = entry.marker
        end
        entry.symbolWidth = icon:GetWidth()
        entry.label = UI.Text(entry, UI.fontSize.metadata, "textDim")
        entry.label:SetPoint("LEFT", icon, "RIGHT", UI.iconGap, 0)
        entry.label:SetWordWrap(false)
        entries[#entries + 1] = entry
    end
    Entry("want", nil, "accent")
    Entry("offer", nil, "success")
    Entry("stock", "backpack", "textMuted")
    Entry("search", nil, "textMuted")
    function bar:Layout(width, searching)
        local locale = ns:GetLocaleCode()
        if self.locale == locale and self.fonts == UI.fonts and self.searching == searching
            and self.width == width then
            self:Show()
            return
        end
        self.locale, self.fonts, self.searching, self.width = locale, UI.fonts, searching, width
        local total, count = 0, 0
        entries[4]:SetShown(searching)
        for _, entry in ipairs(entries) do
            if entry:IsShown() then
                entry.label:SetText(L[entry.key])
                local w = entry.symbolWidth + UI.iconGap + math.ceil(UI.TextWidth(entry.label))
                entry:SetSize(w, self:GetHeight())
                total, count = total + w, count + 1
            end
        end
        local gap = math.min(UI.space.section, math.floor((width - total) / (count - 1)))
        local x = math.floor((width - total - gap * (count - 1)) / 2)
        for _, entry in ipairs(entries) do
            if entry:IsShown() then
                entry:SetPoint("LEFT", self, "LEFT", x, 0)
                x = x + entry:GetWidth() + gap
            end
        end
        self:Show()
    end
    return bar
end

-- The release preview and the live board share the same stock feedback.
function UI.ExchangeStockFeedback(target, icon, count)
    local hovered
    local function Rest()
        if not hovered then return end
        hovered = nil
        UI.Tint(icon, "textMuted")
        UI.Ink(count, "textMuted")
    end
    target:HookScript("OnEnter", function()
        hovered = true
        UI.Tint(icon, "accent")
        UI.Ink(count, "accent")
    end)
    target:HookScript("OnLeave", Rest)
    target:HookScript("OnHide", Rest)
end

function UI.Exchange(parent, scroll)
    local view = CreateFrame("Frame", nil, parent)
    local ownPanel = CreateFrame("Frame", nil, view)
    ownPanel.formDivider = UI.FormDivider(ownPanel)
    ownPanel:SetPoint("TOPLEFT")
    local words = CreateFrame("Frame", nil, view)
    words:SetAllPoints()
    words:SetFrameLevel(view:GetFrameLevel() + 2)
    local pools, used, previous = {}, {}, {}
    local function Take(kind, create, option)
        local pool = pools[kind] or {}
        pools[kind] = pool
        local i = (used[kind] or 0) + 1
        used[kind] = i
        pool[i] = pool[i] or create(view, option)
        return pool[i]
    end
    local function Text(_, heading)
        return UI.Text(words, heading and UI.fontSize.featuredTitle or UI.fontSize.body,
            heading and "text" or "textDim", heading and "medium" or "regular")
    end
    local function Label(text, x, y, width, heading, tone)
        local label = Take(heading and "heading" or "text", Text, heading)
        if not heading then UI.Ink(label, tone or "textDim") end
        Place(label, view, x, y, width)
        label:SetText(text)
        return label:GetStringHeight(), label
    end
    local function NewButton(parent, primary)
        return UI.Button(parent, Click, primary and "primary" or "secondary")
    end
    local function Button(text, action, primary)
        local button = Take(primary and "primary" or "button", NewButton, primary)
        button.label:SetWidth(0)
        button:SetHeight(UI.controlHeight)
        button.action = action
        button:SetDisabled(false)
        button:SetLabel(text)
        return button
    end
    local query, filter = "", 1
    local LIMIT, expanded = 3, { {}, {} }
    -- Measure each distinct visible total once before wrapping the item names.
    local totals, measure, bagWidth = {}, nil, 0
    local function MeasureStock(stock)
        local total = stock and stock.total
        if not total or totals[total] then return end
        if not measure then
            measure = UI.Text(view, UI.fontSize.metadata, "accent", "medium")
            measure:Hide()
        end
        totals[total] = ns.Plural("ui_exchange_count", total):format(total)
        measure:SetText(totals[total])
        bagWidth = math.max(bagWidth, UI.iconSize.action + 4 + math.ceil(UI.TextWidth(measure)))
    end
    local function MeasureBags(cards)
        wipe(totals)
        bagWidth = 0
        for _, card in ipairs(cards) do
            local count = #card[1]
            if count > LIMIT and query == "" and not expanded[1][card.id] then
                card.hiddenStock = Service.HiddenStock(card[1], LIMIT)
                MeasureStock(card.hiddenStock)
                count = LIMIT
            end
            for i = 1, count do MeasureStock(card[1][i].stock) end
        end
    end
    local function Bag(parent)
        local badge = CreateFrame("Frame", nil, parent)
        badge:SetHeight(UI.controlHeight)
        badge:SetPoint("RIGHT")
        badge:EnableMouse(true)
        badge.icon = UI.Icon(badge, "backpack", UI.iconSize.action, "textMuted")
        badge.icon:SetPoint("LEFT")
        badge.count = UI.Text(badge, UI.fontSize.metadata, "textMuted", "medium")
        badge.count:SetPoint("RIGHT")
        badge.count:SetWordWrap(false)
        function badge:SetStock(stock, recipe)
            self.count:SetText(totals[stock.total])
            self:SetWidth(bagWidth)
            self.tip = ns.Plural("ui_exchange_bags", stock.bags):format(stock.bags) .. "\n"
                .. ns.Plural("ui_exchange_bank", stock.bank):format(stock.bank)
            if recipe then self.tip = L.ui_exchange_recipe_stock .. "\n" .. self.tip end
            for _, part in ipairs(stock) do
                self.tip = self.tip .. "\n" .. part.name .. "  " .. ns.Plural("ui_exchange_count", part.count):format(part.count)
            end
            if UI.tip and UI.tip.owner == self then UI.ShowTip(self) end
        end
        badge:SetScript("OnEnter", function(self) UI.ShowTip(self) end)
        badge:SetScript("OnLeave", UI.HideTip)
        badge:SetScript("OnHide", UI.HideTip)
        UI.ExchangeStockFeedback(badge, badge.icon, badge.count)
        return badge
    end
    local function Item(panel, item, x, y, width, wanted)
        local button = Place(Take("item", ItemButton), view, x, y, width)
        button:SetFrameLevel(view:GetFrameLevel() + 2)
        UI.CardFeedback(panel, button)
        button:Fill(item)
        -- The same item can appear as both an offer and a request on different cards.
        local outgoing = wanted and item.offeredByMe
        local incoming = not wanted and item.requestedByMe
        local searching = not panel.preview and query ~= ""
        local token = outgoing and "success" or incoming and "accent" or searching and "textMuted" or nil
        if token and not button.match then button.match = Marker(button, -6, UI.iconSize.boardItem) end
        if token and token ~= button.matchToken then
            UI.Paint(button.match, token)
            button.matchToken = token
        end
        if button.match then button.match:SetShown(token ~= nil) end
        local stock = wanted and item.stock
        if stock then
            button.bag = button.bag or Bag(button)
            UI.CardFeedback(panel, button.bag)
            button.bag:SetStock(stock, item.skill)
            button.bag:Show()
        elseif button.bag then
            button.bag:Hide()
        end
        local inset = stock and button.bag:GetWidth() + GAP or 0
        button.recommendation = wanted and item.recommendedRecipes
        button.label:SetWidth(width - UI.iconSize.boardItem - UI.iconGap - inset)
        local height = button.loading and UI.controlHeight or math.max(UI.controlHeight, button.label:GetStringHeight() + GAP)
        button:SetHeight(height)
        return height
    end

    local function Compact(parent) return ItemButton(parent, true) end
    local function SummaryIcon(parent)
        local chip = ItemButton(parent)
        chip.icon:SetSize(UI.iconSize.item, UI.iconSize.item)
        chip.icon:ClearAllPoints()
        chip.icon:SetPoint("CENTER")
        chip:SetSize(UI.controlHeight, UI.controlHeight)
        return chip
    end
    local function Summary(ids, resolve, left, top, width)
        local x, y, size = 0, top, UI.controlHeight
        for _, id in ipairs(ids) do
            local chip = Take("summary", SummaryIcon)
            chip:Fill(resolve(id))
            chip.label:Hide()
            chip.mark:Hide()
            if chip.loading then chip.strip:SetWidth(size - 12) end
            if x + size > width then x, y = 0, y + size + GAP end
            Place(chip, view, left + x, y, size)
            x = x + size + GAP
        end
        return y + size
    end
    local function Items(ids, resolve, left, top, width, mark, action, highlights)
        local x, y, height = 0, top, 0
        for i, id in ipairs(ids) do
            local item, chip = resolve(id), Take("compact", Compact)
            chip:Fill(item, mark, action and function() action(id, i) end, highlights and highlights[id])
            chip.label:SetWidth(0)
            local padding = UI.iconSize.item + UI.iconGap + GAP * 2 + (mark and UI.fontSize.symbol or 0)
            local w = math.min(width, chip.loading and STRIP_WIDTH + 12 or math.ceil(UI.TextWidth(chip.label)) + padding)
            if x + w > width then x, y, height = 0, y + height + GAP, 0 end
            chip.label:SetWidth(w - padding)
            local h = chip.loading and UI.controlHeight or math.max(UI.controlHeight, chip.label:GetStringHeight() + 10)
            Place(chip, view, left + x, y, w):SetHeight(h)
            x, height = x + w + GAP, math.max(height, h)
        end
        return y + height
    end

    local search = UI.SearchBox(view, function(text)
        query = text
        Refresh()
    end)
    view.search = search
    local status = UI.Status(view)
    view.status, view.empty = status, status.desc
    local function ClearSearch()
        search.edit:ClearFocus()
        search.edit:SetText("")
    end
    local function AllPosts()
        filter = 1
        Refresh()
    end
    local function Settings()
        UI.Options.OpenSetting("exchange", "exchange")
    end
    local draft, owner, focusOnOpen, boardOffset, pendingOffset
    local inputs = {}
    local function Edit(post, quiet)
        Search.Stop()
        if draft then expanded[1][draft], expanded[2][draft] = nil, nil end
        if post then
            boardOffset, pendingOffset = scroll:GetVerticalScroll(), 0
            -- Hiding the search cancels its debounce timer.
            query = strtrim(search.edit:GetText() or "")
            search.edit:ClearFocus()
        else
            pendingOffset = not quiet and boardOffset or nil
            boardOffset = nil
        end
        focusOnOpen = post ~= nil
        draft = nil
        for _, box in ipairs(inputs) do
            box.duplicateID, box.notice = nil, nil
            box:SetError(nil)
            box.edit:SetText("")
            box.edit:ClearFocus()
        end
        if post then draft = { { unpack(post[1]) }, { unpack(post[2]) }, recipes = { unpack(post.recipes or {}) } } end
        if not quiet then Refresh() end
    end

    function view:IsEditing()
        return draft ~= nil
    end

    function view:Changed()
        if not draft then return false end
        for _, input in ipairs(inputs) do
            if strtrim(input.edit:GetText()) ~= "" then return true end
        end
        return exchange.PostChanged(draft, owner.own)
    end

    function view:CancelEdit(quiet)
        if not draft then return false end
        Edit(nil, quiet)
        return true
    end

    local function Publish()
        local saved, changed = exchange.Save(draft, owner)
        if not saved then
            UI.Feedback("error", "ui_feedback_save_failed")
            return
        end
        if changed then
            local removed = not exchange.HasPost(draft)
            UI.Feedback("success", removed and "ui_feedback_post_removed" or "ui_feedback_post_saved")
        else
            UI.Feedback("info", "ui_feedback_unchanged")
        end
        Edit(nil)
    end
    local function Save()
        if not draft then return end
        for _, box in ipairs(inputs) do
            local text = box.edit:GetText()
            if ns.ChatService.IsPlainText(text) and strtrim(text) ~= "" then
                if not box.notice then box:SetError(box.problem or "ui_exchange_select") end
                box.edit:SetFocus()
                Refresh()
                return
            end
        end
        if not exchange.HasPost(draft) and exchange.PostChanged(draft, owner.own) then
            local pending, original, source = draft, owner.own, owner
            UI.Confirm("ui_post_remove_title", function()
                return L.ui_post_remove_desc
            end, "ui_action_remove", function()
                if owner == source and draft == pending and owner.own == original then Publish() end
            end)
        else
            Publish()
        end
    end
    local function StartPost()
        if owner and not draft then
            Edit(owner.own)
        end
    end
    local function Add(side, id)
        if not draft then return end
        local list, box = draft[side], inputs[side]
        box.duplicateID = nil
        box:SetError(nil)
        if not id then
            box:SetError("ui_exchange_invalid")
        elseif Service.Contains(list, id) then
            box.duplicateID = id
            box.edit:SetFocus()
            Refresh()
            return false
        elseif #list >= exchange.LIMIT then
            box:SetError("ui_exchange_full")
        else
            local other = draft[3 - side]
            local index = Service.Contains(other, id)
            if index then
                table.remove(other, index)
                inputs[3 - side]:SetError(nil)
            end
            list[#list + 1] = id
        end
        if box.problem then box.edit:SetFocus() else box.edit:SetText("") end
        Refresh()
        return not box.problem
    end
    -- Enter can precede the next suggestions refresh. Check the small draft
    -- directly when the client cannot resolve an item by name.
    local function DraftItemID(text)
        if not draft or text == "" then return end
        local query = ns.Lower(text)
        for _, list in ipairs(draft) do
            for _, id in ipairs(list) do
                local name = C_Item.GetItemInfo(id)
                if ns.ChatService.IsPlainText(name) and ns.Lower(name) == query then return id end
            end
        end
    end
    local function ItemOnCursor()
        local kind, id = GetCursorInfo()
        if not ns.IsSecret(kind) and kind == "item" and not ns.IsSecret(id) and type(id) == "number" then
            return id
        end
    end
    for side = 1, 2 do
        local box = UI.Input(ownPanel, 512)
        inputs[side] = box
        box.onEnter = function()
            local text = box.edit:GetText()
            if not draft or ns.IsSecret(text) then return end
            if strtrim(text) ~= "" then
                text = strtrim(text)
                local id = Service.ItemID(text) or box.exact or DraftItemID(text)
                if not id then
                    local ids, exact, loading, duplicate = Search.Find(owner, text, side, draft[side])
                    if not exact and (loading or duplicate or #ids > 0) then
                        box.submitted = true
                        Refresh()
                        return
                    end
                    id = exact
                end
                Add(side, id)
            elseif exchange.HasPost(draft) then
                -- Empty posts remove an entry. Leave that to the explicit button.
                Save()
            end
        end
        box.edit:HookScript("OnTextChanged", function()
            box:SetError(nil)
            box.exact, box.submitted = nil, nil
            box.duplicateID, box.notice = nil, nil
            if not ns.ChatService.IsPlainText(box.edit:GetText()) then Search.Clear(side) end
            if draft then Refresh() end
        end)
        box.edit:HookScript("OnEscapePressed", function() box.edit:SetText("") end)
        if GetCursorInfo and ClearCursor then
            box.acceptsItem = ItemOnCursor
            local function Drop()
                local id = ItemOnCursor()
                if not id then return end
                if Add(side, Service.ItemID(tostring(id))) then ClearCursor() end
                box:RefreshField()
            end
            box:SetScript("OnReceiveDrag", Drop)
            box.edit:SetScript("OnReceiveDrag", Drop)
        end
    end
    view.inputs = inputs
    UI.FocusOrder(inputs[1], inputs[2])
    ns:On("EXCHANGE_CURSOR", function()
        if draft and view:IsVisible() then
            for _, box in ipairs(inputs) do box:RefreshField() end
        end
    end)
    view:SetScript("OnHide", function()
        Search.Stop()
        focusOnOpen = false
        status:Hide()
        for _, kind in ipairs({ "compact", "item" }) do
            for _, button in ipairs(pools[kind] or {}) do
                if button.strip then button.strip:Hide() end
            end
        end
        if not draft then
            filter = 1
            if search.edit:GetText() ~= "" then search.edit:SetText("") end
        end
        search.edit:ClearFocus()
        for _, box in ipairs(inputs) do box.edit:ClearFocus() end
        wipe(exchange.waiting)
    end)
    ns:On("EXCHANGE_LINK", function(link)
        if not draft or not view:IsVisible() then return end
        for side, box in ipairs(inputs) do
            if box.edit:HasFocus() then Add(side, Service.ItemID(link)) end
        end
    end)

    local function InfoIcon()
        return UI.Icon(words, "info", UI.iconSize.inline, "warning")
    end
    local function InfoText()
        return UI.Text(words, UI.fontSize.body, "warning")
    end
    local function DuplicateNotice(key, x, y, width)
        local size = UI.iconSize.inline
        local inset = size + UI.iconGap
        local label = Take("duplicateText", InfoText)
        Place(label, view, x + inset, y, width - inset)
        label:SetText(L[key])
        local height = math.max(size, label:GetStringHeight())
        Place(Take("duplicateIcon", InfoIcon), view, x, y + (height - size) / 2, size)
        return y + height
    end

    local function Field(data, side, resolve, x, y, width)
        local box = inputs[side]
        local text = box.edit:GetText()
        text = ns.ChatService.IsPlainText(text) and strtrim(text) or ""
        box.placeholder:SetText(L.ui_exchange_input)
        Place(box, ownPanel, x, y, width)
        local ids, loading, matches = {}
        box.notice, box.exact = nil, nil
        local exact = text ~= "" and Service.ItemID(text)
        if text == "" or exact then
            Search.Clear(side)
            if exact then
                box.exact = exact
                if Service.Contains(draft[side], exact) then
                    matches = { [exact] = true }
                else
                    ids[1] = exact
                end
            end
        else
            ids, box.exact, loading, matches = Search.Find(data, text, side, draft[side])
        end
        -- A duplicate can also come from a drop or a shift-click without typing.
        if box.duplicateID and not Service.Contains(draft[side], box.duplicateID) then box.duplicateID = nil end
        if box.duplicateID then
            box.notice = "ui_exchange_duplicate"
        elseif matches and #ids == 0 and (not loading or box.exact) then
            local first = next(matches)
            box.notice = next(matches, first) and "ui_exchange_duplicates" or "ui_exchange_duplicate"
        end
        if box.notice then
            box.submitted = nil
            box:SetError(nil)
            return DuplicateNotice(box.notice, x, y + box:GetHeight() + GAP, width), false, matches
        end
        if box.submitted and (#ids > 0 or not loading) then
            box.submitted = nil
            if not box.exact then box:SetError(#ids > 0 and "ui_exchange_select" or "ui_exchange_invalid") end
        end
        if #ids > 0 and box.problem == "ui_exchange_invalid" then box:SetError(nil) end
        y = y + box:GetHeight() + box:SetError(box.problem)
        if #ids > 0 then
            y = Items(ids, resolve, x, y + PAD, width, "+", function(id) Add(side, id) end)
        elseif text ~= "" and not box.problem then
            y = y + GAP + Label(loading and L.ui_state_searching or L.ui_exchange_invalid, x, y + GAP, width)
        end
        return y, #ids > 0, matches
    end

    local function Selected(post, side)
        local list = post[side]
        if side ~= 1 or not post.recipes or #post.recipes == 0 then return list end
        local selected = { unpack(list) }
        for _, skill in ipairs(post.recipes) do selected[#selected + 1] = -skill end
        return selected
    end

    local function SideTitle(side, x, y, width)
        return y + Label(side == 1 and L.ui_exchange_seek or L.ui_exchange_give, x, y, width,
            false, side == 1 and "accent" or "success") + GAP
    end

    local function Own(data, width, resolve)
        ownPanel:SetWidth(width)
        local button = Button(L.ui_action_edit, function() Edit(data.own) end, true)
        local right = width - button:GetWidth()
        Place(button, view, right, 0, button:GetWidth())
        local caption = data.demo and L.ui_exchange_demo:format(L.ui_exchange_own) or L.ui_exchange_own
        local title, heading = Label(caption, 0, 0, right - GAP, true)
        local band = math.max(button:GetHeight(), title)
        heading:SetPoint("TOPLEFT", view, "TOPLEFT", 0, -(band - title) / 2)
        local column, bottom = (width - UI.formGap) / 2, 0
        for side = 1, 2 do
            local x = (side - 1) * (column + UI.formGap)
            local y = SideTitle(side, x, band + PAD, column)
            local selected = Selected(data.own, side)
            if #selected > 0 then
                y = Summary(selected, resolve, x, y, column)
            else
                y = y + Label("—", x, y, column)
            end
            bottom = math.max(bottom, y)
        end
        ownPanel:SetHeight(bottom + UI.formGap)
        return ownPanel:GetHeight() + UI.formGap
    end

    local function Separate(y, width)
        local line = Take("editorRule", UI.Line)
        Place(line, view, 0, y + UI.formGap, width)
        return y + UI.formGap * 2 + line:GetHeight()
    end

    local function EditSide(data, side, selected, resolve, y, width)
        y = SideTitle(side, 0, y, width)
        local bottom, results, highlights = Field(data, side, resolve, 0, y, width)
        if #selected == 0 then return bottom end
        if results then
            local line = Take("resultDivider", UI.Line)
            Place(line, view, 0, bottom + PAD, width)
            bottom = bottom + PAD + line:GetHeight()
        end
        return Items(selected, resolve, 0, bottom + PAD, width, "×", function(id, index)
            if id < 0 then
                table.remove(draft.recipes, index - #draft[1])
            else
                table.remove(draft[side], index)
                inputs[side]:SetError(nil)
            end
            Refresh()
        end, highlights)
    end

    local function SuggestionTitle()
        return UI.Text(words, UI.fontSize.caption, "textMuted", "medium")
    end
    local function Suggestions(post, professions, resolve, bottom, width)
        local column = (width - UI.formGap) / 2
        local suggestions, incomplete = {}, false
        for _, group in ipairs(Service.Suggestions(post, professions)) do
            for i = #group.ids, 1, -1 do
                if resolve(group.ids[i]).failed then
                    incomplete = true
                    table.remove(group.ids, i)
                end
            end
            if #group.ids > 0 then suggestions[#suggestions + 1] = group end
        end
        if #suggestions > 0 then
            bottom = bottom + UI.formGap
            local heading = Place(Take("suggestionTitle", SuggestionTitle), view, 0, bottom, width)
            heading:SetText(L.ui_exchange_hints)
            bottom = bottom + heading:GetStringHeight() + PAD
            local row = bottom
            for i, group in ipairs(suggestions) do
                local profession = group.profession
                local x = ((i - 1) % 2) * (column + UI.formGap)
                if i > 1 and i % 2 == 1 then row = bottom + UI.formGap end
                local icon = Take("profession", function() return words:CreateTexture(nil, "ARTWORK") end)
                Place(icon, words, x, row, 18):SetHeight(18)
                icon:SetTexture(profession.icon or UI.media.hammer)
                local title = (profession.name or L.ui_exchange_hints) .. " · " .. profession.rank
                local h = Label(title, x + 24, row + 2, column - 24)
                local y = Items(group.ids, resolve, x, row + math.max(18, h + 2) + GAP, column, "+",
                    function(id)
                        if id > 0 then return Add(1, id) end
                        post.recipes[#post.recipes + 1] = -id
                        table.sort(post.recipes)
                        Refresh()
                    end)
                bottom = math.max(bottom, y)
            end
        end
        if incomplete then
            bottom = bottom + 10 + Label(L.ui_state_suggestions, 0, bottom + 10, width)
        end

        return bottom
    end

    local function Whisper(self)
        ns.ChatService.Whisper(self.recipient)
    end
    local function NewWhisper(parent)
        local button = UI.Button(parent, Whisper, "secondary", "chat")
        button:SetFrameLevel(view:GetFrameLevel() + 2)
        return button
    end
    local function Envelope()
        return UI.Icon(words, "envelope", UI.iconSize.action, "textMuted")
    end
    local function Contact(panel, member, wanted, x, y, width)
        if not member.online then
            local size = UI.iconSize.action
            local inset = size + UI.iconGap
            local height, label = Label(wanted and L.ui_exchange_mail or L.ui_exchange_ask_mail,
                x + inset, y, width - inset)
            local room = math.max(UI.controlHeight, height)
            Place(Take("envelope", Envelope), view, x, y + (room - size) / 2, size)
            label:SetPoint("TOPLEFT", view, "TOPLEFT", x + inset, -y - (room - height) / 2)
            return room
        end
        local button = Take("boardWhisper", NewWhisper)
        UI.CardFeedback(panel, button)
        button.recipient = member.name
        button:SetLabel(L.ui_action_whisper)
        button.tip = L.ui_near_whisper_to:format(member.name)
        button:SetDisabled(member.demo or not ns.ChatService.CanWhisper(), member.demo and L.ui_tip_demo or L.ui_tip_whisper)
        local w = math.min(button:GetWidth(), width)
        Place(button, view, x + width - w, y, w)
        return button:GetHeight()
    end

    local function ProfessionLabel()
        return UI.Text(words, UI.fontSize.caption, "textMuted")
    end
    local function NewSection(parent)
        local button = UI.Button(parent, function(self)
            local state = expanded[self.side]
            state[self.key] = not state[self.key] or nil
            Refresh()
        end, "ghost", "chevron")
        button.alignLeft = true
        UI.SetFont(button.label, UI.fontSize.caption, "medium")
        button:SetFrameLevel(view:GetFrameLevel() + 2)
        return button
    end
    local function Section(panel, card, side, list, x, y, width)
        local title = side == 1 and L.ui_exchange_want or L.ui_exchange_offer
        local tone = side == 1 and "success" or "accent"
        y = y + Label(title, x, y, width, false, tone) + GAP
        local foldable = #list > LIMIT and (panel.preview or query == "")
        local open = expanded[side][card.id]
        local count = foldable and not open and LIMIT or #list
        for i = 1, count do y = y + Item(panel, list[i], x, y, width, side == 1) end
        if foldable then
            local toggle = Take("section", NewSection)
            toggle.side, toggle.key = side, card.id
            toggle.tip = open and L.ui_exchange_collapse or L.ui_exchange_expand
            local stock = side == 1 and not open and card.hiddenStock
            local more = #list - LIMIT
            toggle.label:SetWidth(width - UI.iconSize.inline - UI.iconGap - (stock and bagWidth + GAP or 0))
            toggle:SetLabel(open and L.ui_exchange_collapse or ns.Plural("ui_exchange_more", more):format(more))
            toggle:SetHeight(math.max(UI.controlHeight, toggle.label:GetStringHeight() + UI.space.text))
            toggle.icon:SetTexCoord(0, 1, open and 1 or 0, open and 0 or 1)
            UI.CardFeedback(panel, toggle)
            Place(toggle, view, x, y, width)
            if stock then
                toggle.bag = toggle.bag or Bag(toggle)
                UI.CardFeedback(panel, toggle.bag)
                toggle.bag:SetStock(stock)
                toggle.bag:Show()
            elseif toggle.bag then toggle.bag:Hide() end
            y = y + toggle:GetHeight()
        end
        return y
    end
    local function NewPanel(parent)
        local frame = Panel(parent)
        UI.CampfireHeader(frame)
        UI.CardFeedback(frame)
        frame.divider = UI.Line(frame, "divider")
        return frame
    end
    local function DrawCard(card, x, top, w)
        local y = top
        local panel = Place(Take("board", NewPanel), view, x, y, w)
        panel.preview = card.preview
        panel.divider:SetShown(not card.preview)
        local member = card.member
        local crest = Take("crest", UI.Crest, UI.iconSize.boardCrest)
        crest:SetPerson(member.name, member.class)
        local inner = w - PAD * 2
        local left = x + PAD * 2 + crest:GetWidth()
        local room = inner - crest:GetWidth() - PAD
        local h, name = Label(Name(member), left, y, room, true)
        local jobs = Service.ProfessionText(card.professions)
        if jobs then
            local sub = Take("professions", ProfessionLabel)
            sub:ClearAllPoints()
            sub:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -UI.space.text)
            UI.SetExchangeJobs(sub, jobs, room)
            sub:Show()
            h = h + UI.space.text + sub:GetStringHeight()
        end
        local header = UI.FitCampfireHeader(panel, crest, h, GAP)
        Place(crest, view, x + PAD, y + (header - crest:GetHeight()) / 2, crest:GetWidth())
        name:SetPoint("TOPLEFT", view, "TOPLEFT", left, -y - (header - h) / 2)
        y = y + header + GAP
        local split = #card[1] > 0 and #card[2] > 0
        if not split and panel.sectionRule then panel.sectionRule:Hide() end
        for side, list in ipairs(card) do
            if #list > 0 then
                y = Section(panel, card, side, list, x + PAD, y, inner)
                if side == 1 and split then
                    panel.sectionRule = panel.sectionRule or UI.Line(panel, "divider")
                    Place(panel.sectionRule, panel, PAD, y + GAP - top, inner)
                    y = y + GAP * 2 + panel.sectionRule:GetHeight()
                else
                    y = y + PAD
                end
            end
        end
        if card.preview then
            if #card[1] + #card[2] == 0 then
                y = y + Label(L.ui_exchange_preview_empty, x + PAD, y, inner) + PAD
            end
        else
            Place(panel.divider, panel, 0, y - top, w)
            y = y + GAP
            y = y + Contact(panel, member, #card[1] > 0, x + PAD, y, inner) + GAP
        end
        panel:SetHeight(y - top)
        return y
    end

    local function NoticeIcon()
        return UI.Icon(words, "info", UI.iconSize.inline, "accent")
    end
    local function SharingNotice(text, x, y, width)
        local size = UI.iconSize.inline
        local inset = size + UI.iconGap
        local iconY = y + (UI.fontSize.body - size) / 2 - 1
        Place(Take("sharingInfo", NoticeIcon), view, x, iconY, size)
        local h = Label(text, x + inset, y, width - inset)
        return y + math.max(size, h) + PAD
    end

    local function Preview(data, professions, selected, resolve, x, width)
        local demo = data.demo or ns.demoMode
        local member = { name = L.ui_preview_you, demo = true }
        if not demo then
            member.name = ns.SocialService.FullName(UnitName("player")) or member.name
            member.class = UnitClass and ns.SocialService.ClassFile(select(2, UnitClass("player")))
        end
        local ranks = Service.PrimarySkills(professions)
        local card = { {}, {}, id = draft, member = member, professions = ranks, preview = true }
        for side, list in ipairs(selected) do
            for i, id in ipairs(list) do card[side][i] = resolve(id) end
            table.sort(card[side], Service.ByName)
        end
        local y = Label(L.ui_exchange_preview, x, 0, width, true) + UI.formGap
        y = DrawCard(card, x, y, width) + UI.formGap
        if demo then return SharingNotice(L.ui_exchange_local, x, y, width) end
        y = SharingNotice(L.ui_exchange_visibility, x, y, width)
        if ranks ~= "" then y = SharingNotice(L.ui_exchange_share_jobs, x, y, width) end
        if #draft.recipes > 0 then y = SharingNotice(L.ui_exchange_recipe_share, x, y, width) end
        return y
    end

    local function Editor(data, width, availableHeight)
        ownPanel:SetWidth(width)
        local left = math.floor(width * 0.7)
        local x = left + PAD
        local room, fields = width - x, left - PAD
        local split = Take("editorSplit", UI.VLine, "accentLine")
        split:ClearAllPoints()
        split:SetPoint("TOPLEFT", ownPanel, "TOPLEFT", left, 0)
        split:SetPoint("BOTTOMLEFT", ownPanel, "BOTTOMLEFT", left, 0)
        split:Show()
        local existing = exchange.HasPost(data.own)
        local caption = existing and L.ui_exchange_edit or L.ui_exchange_create
        if data.demo then caption = L.ui_exchange_demo:format(caption) end
        local y = Label(caption, 0, 0, fields, true) + UI.formGap
        local resolve = Service.ItemResolver()
        local professions = ns.ProfessionService.List()
        local selected = { Selected(draft, 1), Selected(draft, 2) }
        y = EditSide(data, 1, selected[1], resolve, y, fields)
        y = Suggestions(draft, professions, resolve, y, fields)
        y = EditSide(data, 2, selected[2], resolve, Separate(y, fields), fields)
        local right = Preview(data, professions, selected, resolve, x, room)
        local save = Button(existing and L.ui_action_save or L.ui_exchange_publish, Save, true)
        local cancel = Button(L.ui_action_cancel, function() Edit(nil) end)
        for _, button in ipairs({ save, cancel }) do
            button.label:SetWidth(room - PAD * 2)
            button.label:SetJustifyH("CENTER")
            button:SetHeight(math.max(UI.controlHeight, button.label:GetStringHeight() + GAP))
        end
        local actions = save:GetHeight() + GAP + cancel:GetHeight()
        -- Fill the viewport on short drafts. Longer columns scroll together.
        local bottom = math.max(availableHeight, y, right + GAP + actions)
        Place(save, view, x, bottom - actions, room)
        Place(cancel, view, x, bottom - cancel:GetHeight(), room)
        ownPanel:SetHeight(bottom)
        return ownPanel:GetHeight()
    end

    local heights = {}
    local function Board(cards, width, top)
        MeasureBags(cards)
        local w = UI.StartBoard(heights, width, top)
        for _, card in ipairs(cards) do
            local slot, x, y = UI.BoardSlot(heights, w)
            heights[slot] = DrawCard(card, x, y, w) + PAD
        end
        return math.max(unpack(heights))
    end

    view.reset = UI.ResetFilter(view, AllPosts)
    local filters = {
        { "ui_exchange_all", "globe" }, { "ui_exchange_want", "search" },
        { "ui_exchange_offer", "chest" }, { "ui_exchange_mine", "heart" },
        { "ui_exchange_help", "wave" },
    }
    local function SelectFilter(chip)
        if filter == chip.index then return end
        filter = chip.index
        Refresh()
    end
    local function Toolbar(width, y, counts)
        local x = 0
        for i, spec in ipairs(filters) do
            local chip = Take("chip", UI.Chip, SelectFilter)
            chip.index = i
            local length = UI.FilterChip(chip, L[spec[1]], counts[i], spec[2], filter == i)
            if x + length > width then x, y = 0, y + UI.controlHeight + GAP end
            Place(chip, view, x, y, length)
            x = x + length + GAP
        end
        -- Reserve the reset slot so activating a filter never moves the field.
        if x + UI.controlHeight > width then x, y = 0, y + UI.controlHeight + GAP end
        if filter ~= 1 then
            Place(view.reset, view, x, y, UI.controlHeight)
        else
            view.reset:Hide()
        end
        x = x + UI.controlHeight + GAP
        -- Leave room for translated filters and a usable search field.
        if width - x < 200 then x, y = 0, y + UI.controlHeight + GAP end
        local size = math.min(320, width - x)
        search.placeholder:SetText(L.ui_exchange_search)
        Place(search, view, width - size, y, size)
        return y + UI.controlHeight + PAD
    end

    function view:Footer(window, left, width)
        if not self.hasCards then
            if self.legend then self.legend:Hide() end
            return 18
        end
        if not self.legend then
            self.legend = Legend(window)
            self.legend:SetPoint("BOTTOMLEFT", window, "BOTTOMLEFT", left, 4)
        end
        self.legend:SetWidth(width)
        self.legend:Layout(width, query ~= "")
        return self.legend:GetHeight() + 4 + GAP
    end

    function view:Layout(width, openHelp, availableHeight)
        self:SetWidth(width)
        used, previous = previous, used
        wipe(used)
        local data, members = exchange.View()
        self.hasCards = false
        ownPanel:SetShown(data ~= nil)
        if data and owner ~= data then
            wipe(expanded[1])
            wipe(expanded[2])
            filter = 1
            if search.edit:GetText() ~= "" then search.edit:SetText("") end
            owner = data
            Edit(nil, true)
        end
        if openHelp then
            filter = 5
            if search.edit:GetText() ~= "" then search.edit:SetText("") end
        end
        for _, input in ipairs(inputs) do input:SetShown(data ~= nil and draft ~= nil) end
        local y = 0
        search:SetShown(data ~= nil and not draft)
        ownPanel.formDivider:SetShown(not draft)
        if not data or draft then view.reset:Hide() end
        local function Notice(icon, title, text, caption, action, loading)
            status:SetPoint("TOPLEFT", view, "TOPLEFT", 0, -y)
            y = y + UI.SetStatus(status, width, icon, title, text, caption, action, loading)
            status:Show()
        end
        if not data then
            Search.Stop()
            local joined = exchange.enabled and IsInGuild()
            if not exchange.enabled then
                Notice("gear", L.f_exchange, L.ui_exchange_off, L.ui_off_enable, Settings)
            elseif ns.IsSecret(joined) then
                Notice("clock", L.ui_state_unavailable, L.ui_state_wait)
            elseif joined then
                Notice("people", L.ui_state_players, L.ui_fellow_tidy_wait_guild, nil, nil, "exchange")
            else
                Notice("people", L.area_exchange, L.ui_exchange_guild)
            end
        elseif draft then
            status:Hide()
            y = Editor(data, width, availableHeight)
        else
            local cards, resolve, loading, failed, counts = Service.Model(data, members, filter, query, true)
            y = Own(data, width, resolve)
            y = Toolbar(width, y, counts)
            self.hasCards = #cards > 0
            if self.hasCards then y = Board(cards, width, y) end
            if not data.demo and not next(members) then
                Notice("people", L.ui_state_players, L.ui_fellow_tidy_wait_guild, nil, nil, "exchange")
            elseif loading then
                Notice("search", L.ui_state_items, L.ui_state_searching, nil, nil, true)
            elseif failed then
                Notice("info", L.ui_exchange_failed, L.ui_state_partial, L.ui_state_clear, ClearSearch)
            elseif #cards > 0 then
                status:Hide()
            elseif query ~= "" and filter ~= 1 and counts[1] > 0 then
                Notice("search", L.ui_state_no_hits, L.ui_exchange_filtered:format(query), L.ui_state_reset, AllPosts)
            elseif query ~= "" then
                Notice("search", L.ui_state_no_hits, L.ui_exchange_no_results:format(query), L.ui_state_clear, ClearSearch)
            elseif filter ~= 1 then
                local message = filter == 2 and L.ui_exchange_no_want or filter == 3 and L.ui_exchange_no_offer
                    or filter == 4 and L.ui_exchange_no_mine or L.ui_exchange_no_help
                Notice(filter == 4 and "heart" or filter == 5 and "wave" or "chest",
                    L.ui_state_no_hits, message, L.ui_state_reset, AllPosts)
            elseif exchange.HasPost(data.own) then
                Notice("chest", L.ui_state_other_posts, L.ui_state_no_others)
            else
                Notice("chest", L.ui_exchange_empty, L.ui_state_offer, L.ui_state_post, StartPost)
            end
        end
        -- Only retire controls that were still in use on the previous draw.
        for kind, count in pairs(previous) do
            local pool = pools[kind]
            for i = (used[kind] or 0) + 1, count do
                local control = pool[i]
                control:Hide()
                control.action = nil
            end
        end
        self:SetHeight(y)
        if focusOnOpen and draft and self:IsVisible() then
            focusOnOpen = false
            inputs[1].edit:SetFocus()
        end
        local offset = pendingOffset
        pendingOffset = nil
        return y, offset
    end
    return view
end
