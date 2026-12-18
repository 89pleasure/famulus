-- A fixed row above the feed. Keep the three targets in place even at zero.
local _, ns = ...
local UI, L, feed = ns.UI, ns.L, ns.features.liveFeed
local O = UI.Options

local function Pause(button, mouse)
    UI.HideTip(button)
    if mouse == "RightButton" then
        local choices = {}
        local inside = IsInInstance and IsInInstance()
        for _, mode in ipairs({ 15, 30, 60, "instance" }) do
            if mode ~= "instance" or (not ns.IsSecret(inside) and inside) then
                choices[#choices + 1] = { value = mode, text = L["ui_widget_" .. mode] }
            end
        end
        UI.OpenMenu(button, choices, feed.pause, function(mode) feed:Pause(mode) end, L.ui_widget_pause)
    elseif feed.paused then
        feed:Pause(nil)
    else
        feed:Pause(30)
    end
end

local sampleCounts = { chronicle = 3, readiness = 0, exchange = 1 }

function UI.FamulusWidget(parent, width, height, preview)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetSize(width, height)
    bar:SetPoint("TOPLEFT")
    -- Use the reaction picker's floating card and the feed's grain.
    bar.surface = UI.Surface(bar, "card", { tooltip = true, topTrim = true })
    UI.Grain(bar, 3, 3, 3, 3, width, bar:GetHeight())

    local restAlpha = 0.80
    local function EnterBar()
        bar:SetAlpha(1)
    end
    local function LeaveBar()
        if not bar:IsMouseOver() then bar:SetAlpha(restAlpha) end
    end
    bar:SetAlpha(restAlpha)
    if not preview then
        bar:EnableMouseMotion(true)
        bar:SetScript("OnEnter", EnterBar)
        bar:SetScript("OnLeave", LeaveBar)
        bar:SetScript("OnHide", function() bar:SetAlpha(restAlpha) end)
    end

    local function Button(x, w, click)
        local button = CreateFrame("Button", nil, bar)
        button:SetSize(w, bar:GetHeight())
        button:SetPoint("LEFT", x, 0)
        if preview then
            button:EnableMouse(false)
            return button
        end
        button.hover = UI.Rect(button, "hover", { layer = "BORDER", inset = UI.Pixel(bar) })
        button.hover:Hide()
        button:SetScript("OnClick", click)
        button:SetScript("OnEnter", function(self)
            EnterBar()
            self.hovered = true
            self.hover:Fade(true)
            self:SetAlpha(1)
            UI.ShowTip(self, self.note)
        end)
        local function Leave(self)
            LeaveBar()
            self.hovered = false
            self.hover:Fade(self.open)
            self:SetAlpha(self.rest or 1)
            UI.HideTip(self)
        end
        button:SetScript("OnLeave", Leave)
        button:SetScript("OnHide", Leave)
        UI.ControlFeedback(button, button.hover)
        return button
    end

    -- Center the artwork below the trim without moving the click targets.
    local contentY = -2
    local logoWidth, actionWidth = 40, 32
    local cell = (width - logoWidth - 2 * actionWidth) / #O.shortcuts
    for i = 0, #O.shortcuts do
        local rule = UI.VLine(bar, "frameMetal", UI.ScreenPixel)
        rule:SetAlpha(0.60)
        rule:SetHeight(bar:GetHeight() / 2)
        rule:SetPoint("LEFT", logoWidth + i * cell, contentY)
    end

    bar.logo = Button(0, logoWidth, function(self)
        if not self.dragged then ns:ToggleOptions() end
    end)
    if not preview then bar.logo:HookScript("OnMouseDown", function(self) self.dragged = false end) end
    bar.logo.rest = 0.62
    bar.logo:SetAlpha(bar.logo.rest)
    bar.logo.icon = UI.Icon(bar.logo, "logo", UI.iconSize.action)
    bar.logo.icon:SetPoint("CENTER", 0, contentY)
    for i, spec in ipairs(O.shortcuts) do
        local id, action = spec.id, spec.action
        local button = Button(logoWidth + (i - 1) * cell, cell, function()
            O.OpenShortcut(id, action)
        end)
        button.icon = UI.Icon(button, spec.icon, UI.iconSize.inline, "accent")
        button.flash = button:CreateTexture(nil, "BACKGROUND")
        local pixel = UI.Pixel(bar)
        button.flash:SetPoint("TOPLEFT", pixel, -pixel)
        button.flash:SetPoint("BOTTOMRIGHT", -pixel, pixel)
        UI.Paint(button.flash, "accent", 0.18)
        button.flash:SetAlpha(0)
        button.count = UI.Text(button, UI.fontSize.badge, "text", "medium")
        button.count:SetPoint("LEFT", button.icon, "RIGHT", UI.iconGap, 0)
        bar[id] = button
    end
    local pause = Button(width - 2 * actionWidth, actionWidth, Pause)
    bar.pause = pause
    function pause:SetOpen(open)
        self.open = open
        self.hover:Fade(open or self.hovered)
    end
    pause:HookScript("OnHide", function(self)
        if self.open then UI.CloseMenu() end
    end)
    if not preview then pause:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    pause.lines = {}
    for _, offset in ipairs({ -3, 3 }) do
        local line = pause:CreateTexture(nil, "ARTWORK")
        table.insert(pause.lines, line)
        line:SetSize(2, 10)
        line:SetPoint("CENTER", offset, contentY)
        UI.Paint(line, "textMuted")
    end
    pause.active = UI.Icon(pause, "bell", UI.iconSize.inline, "accent")
    pause.active:SetPoint("CENTER", 0, contentY)
    bar.settings = Button(width - actionWidth, actionWidth, function() O.OpenShortcut("general", "widget") end)
    UI.Icon(bar.settings, "gear", UI.iconSize.inline, "textMuted"):SetPoint("CENTER", 0, contentY)

    function bar:Refresh(only, dimAlpha)
        if preview then self:SetAlpha(dimAlpha or restAlpha) end
        if not preview and (not feed.enabled or not UI.Feed.toolbar) then return end
        self.logo.tip, self.logo.note = L.ui_widget_open, L.ui_feed_mover
        self.settings.tip = L.ui_widget_settings
        local showPause = feed:Get("display") ~= "bar"
        if pause:IsShown() ~= showPause then
            pause:SetShown(showPause)
            self.settings:ClearAllPoints()
            self.settings:SetPoint("LEFT", width - (showPause and 1 or 1.5) * actionWidth, 0)
        end
        pause.tip = feed.paused and L.ui_widget_resume or (L.ui_widget_pause .. " · " .. L.ui_widget_30)
        pause.note = L.ui_widget_duration
        pause.active:SetShown(feed.paused)
        for _, line in ipairs(pause.lines) do line:SetShown(not feed.paused) end
        for _, spec in ipairs(O.shortcuts) do
            local id = spec.id
            if not only or only == id then
                local button = self[id]
                local on = ns:IsCategoryEnabled(id)
                local n = on and (preview and sampleCounts[id] or O.counts[id]()) or 0
                if not preview and button.last and n > button.last and self:IsVisible() and not feed.paused then
                    UI.Tween(button.flash, 0.8, function(t) button.flash:SetAlpha(1 - t) end)
                end
                button.last = n
                button.count:SetText(not on and "–" or n > 99 and "99+" or tostring(n))
                local content = button.icon:GetWidth() + UI.iconGap + UI.TextWidth(button.count)
                button.icon:ClearAllPoints()
                button.icon:SetPoint("LEFT", math.floor((cell - content) / 2 + 0.5), contentY)
                button.rest = n > 0 and 1 or 0.70
                button:SetAlpha(button.hovered and 1 or button.rest)
                button.tip = on and spec.label(n) or L.ui_paused_category:format(L["area_" .. id])
                button.note = on and L[spec.note] or nil
            end
        end
    end
    if preview then return bar end
    for signal, id in pairs({ CHRONICLE_CHANGED = "chronicle", NEARBY_CHANGED = "readiness",
        EXCHANGE_CHANGED = "exchange", SOCIAL_CHANGED = "exchange" }) do
        ns:On(signal, function()
            if not feed.enabled or not UI.Feed.toolbar then return end
            if id ~= "exchange" or not ns.features.exchange.enabled then return bar:Refresh(id) end
            -- Let a burst of bag events and the board share a single stock lookup.
            if bar.pending == feed.generation then return end
            bar.pending = feed.generation
            feed:After(0, function()
                bar.pending = nil
                bar:Refresh(id)
            end)
        end)
    end
    for _, signal in ipairs({ "FEATURE_STATE", "LOCALE_CHANGED", "PROFILE_CHANGED", "FONTS_LOADED", "THEME_CHANGED" }) do
        ns:On(signal, function() bar:Refresh() end)
    end
    ns:On("OPTION_CHANGED", function(section)
        if section == "categories" then bar:Refresh() end
    end)
    return bar
end
