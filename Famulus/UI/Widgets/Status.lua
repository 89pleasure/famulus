-- Shared empty, unavailable and loading states. No idle animation driver.
local _, ns = ...
local UI = ns.UI

-- A soft highlight crosses the strip from left to right. Both ends are
-- outside the clipping frame when the animation loops.
local STRIP_WIDTH, SHINE_WIDTH = 156, 96
UI.loadingWidth = STRIP_WIDTH
function UI.LoadingStrip(parent)
    local strip = CreateFrame("Frame", nil, parent)
    strip:SetSize(STRIP_WIDTH, 12)
    strip:SetClipsChildren(true)
    UI.Rect(strip, "chip")
    local shine = CreateFrame("Frame", nil, strip)
    shine:SetSize(SHINE_WIDTH, 12)
    shine:SetPoint("RIGHT", strip, "LEFT")
    for i = 1, 2 do
        local half = CreateFrame("Frame", nil, shine)
        half:SetSize(SHINE_WIDTH / 2, 12)
        half:SetPoint(i == 1 and "LEFT" or "RIGHT")
        local edge = UI.Rect(half, "accentSoft")
        edge:SetGradient("HORIZONTAL", i == 1 and "accentNone" or "accentLine",
            i == 1 and "accentLine" or "accentNone", 0.6)
    end
    local group = shine:CreateAnimationGroup()
    group:SetLooping("REPEAT")
    local move = group:CreateAnimation("Translation")
    move:SetOffset(STRIP_WIDTH + SHINE_WIDTH, 0)
    move:SetDuration(1.45)
    strip:SetScript("OnShow", function() group:Play() end)
    strip:SetScript("OnHide", function() group:Stop() end)
    strip:Hide()
    strip.animation = group
    return strip
end

local function RunAction(button)
    if button.action then button.action() end
end

-- A list can reuse the same row for a normal entry on its next render.
function UI.ClearStatus(frame)
    frame.playerWait = nil
    if not frame.statusIcon then return end
    frame.statusIcon:Hide()
    if frame.button then
        frame.button.action = nil
        frame.button:Hide()
    end
    if frame.strip then frame.strip:Hide() end
end

-- One deadline per visible wait. Settings can wait for a list even while the
-- corresponding feature is off. A late roster event still updates the view.
function UI.WaitForPlayers(frame, key, feature)
    if not key then
        frame.playerWait = nil
        return false
    end
    local wait = frame.playerWait
    local generation = feature and feature.generation
    if not wait or wait.key ~= key or wait.generation ~= generation then
        if not frame.waitHook then
            frame:HookScript("OnHide", function(self) self.playerWait = nil end)
            frame.waitHook = true
        end
        wait = { key = key, generation = generation }
        frame.playerWait = wait
        local function Expire()
            if frame.playerWait == wait and frame:IsVisible() then
                wait.expired = true
                UI.Options.Render()
            end
        end
        if feature then feature:After(8, Expire) else C_Timer.After(8, Expire) end
    end
    return not wait.expired
end

function UI.SetStatus(frame, width, icon, title, text, caption, action, loading)
    -- Item requests have their own deadline. A roster has no failure event.
    if type(loading) == "string" then
        loading = UI.WaitForPlayers(frame, loading, ns.features[loading])
        if not loading then
            icon, title, text = "clock", ns.L.ui_state_unavailable, ns.L.ui_state_wait
        end
    else
        frame.playerWait = nil
    end
    frame:SetWidth(width)
    if not frame.statusIcon then
        frame.statusIcon = UI.Icon(frame, icon, 28, "accent")
        frame.statusIcon:SetPoint("TOP", 0, -22)
    end
    frame.statusIcon:SetTexture(UI.media[icon])
    frame.statusIcon:SetShown(not loading)
    if loading and not frame.strip then
        frame.strip = UI.LoadingStrip(frame)
        frame.strip:SetPoint("TOP", 0, -30)
        frame:HookScript("OnHide", function(self) self.strip:Hide() end)
    end
    if frame.strip then frame.strip:SetShown(loading == true) end
    local label, desc = frame.label, frame.desc
    local room = math.min(460, width - 32)
    label:ClearAllPoints()
    label:SetPoint("TOP", 0, -62)
    label:SetJustifyH("CENTER")
    label:SetWidth(room)
    label:SetText(title)
    desc:ClearAllPoints()
    desc:SetPoint("TOP", label, "BOTTOM", 0, -UI.space.action)
    desc:SetJustifyH("CENTER")
    desc:SetWidth(room)
    desc:SetText(text)
    desc:SetShown(text ~= "")
    local y = 62 + label:GetStringHeight() + (text ~= "" and UI.space.action + desc:GetStringHeight() or 0)
    if action then
        frame.button = frame.button or UI.Button(frame, RunAction, "secondary")
        frame.button.action = action
        frame.button:SetLabel(caption)
        frame.button:SetPoint("TOP", 0, -y - UI.space.panel)
        frame.button:Show()
        y = y + UI.space.panel + frame.button:GetHeight()
    elseif frame.button then
        frame.button.action = nil
        frame.button:Hide()
    end
    frame:SetHeight(y + 20)
    return y + 20
end

function UI.Status(parent)
    local frame = CreateFrame("Frame", nil, parent)
    frame.label = UI.Text(frame, UI.fontSize.featuredTitle, "text", "medium")
    frame.desc = UI.Text(frame, UI.fontSize.body, "textDim")
    frame.desc:SetSpacing(2)
    frame:Hide()
    return frame
end

-- One message over the content. The shared animation driver
-- sleeps during the hold. A replacement cancels both the fade and the timer.
local styles = {
    success = { icon = "check", ink = "success", seconds = 3 },
    info = { icon = "info", ink = "accent", seconds = 4 },
    warning = { icon = "info", ink = "warning", seconds = 5 },
    error = { icon = "close", ink = "danger", seconds = 6 },
}

local function BuildFeedback(window)
    local bar = CreateFrame("Frame", nil, window)
    bar:SetFrameLevel(window:GetFrameLevel() + 80)
    bar:SetPoint("BOTTOM", window, "BOTTOM", UI.Options.SIDEBAR / 2, 24)
    bar:EnableMouse(false)
    bar.ground = UI.Surface(bar, "panel", { board = true })
    bar.icon = UI.Icon(bar, "info", UI.iconSize.action, "accent")
    bar.icon:SetPoint("LEFT", 14, 0)
    bar.text = UI.Text(bar, UI.fontSize.body, "text")
    bar.text:SetPoint("LEFT", bar.icon, "RIGHT", UI.iconGap, 0)
    bar.text:SetSpacing(2)

    function bar:Fit()
        local extra = 0
        if self.undo then
            if not self.button then
                self.button = UI.Button(self, function()
                    local action = bar.undo
                    if not action then return end
                    bar:Dismiss()
                    action()
                end)
                self.button:SetPoint("RIGHT", -10, 0)
            end
            self.button:SetLabel(ns.L.ui_undo)
            extra = self.button:GetWidth() + 10
        end
        if self.button then self.button:SetShown(self.undo ~= nil) end
        local text = self.count and ns.Plural(self.key, self.count):format(self.count) or ns.L[self.key]
        self.text:SetText(self.name and text:format(self.name) or text)
        local width = math.min(460 - extra, math.ceil(UI.TextWidth(self.text)) + 2)
        self.text:SetWidth(width)
        self:SetSize(width + extra + 28 + UI.iconSize.action + UI.iconGap, math.max(38, self.text:GetStringHeight() + 20))
    end

    function bar:Dismiss()
        if self.timer then self.timer:Cancel() end
        self.timer, self.key, self.count = nil, nil, nil
        self.undo, self.name = nil, nil
        UI.CancelTween(self)
        self:Hide()
    end

    function bar.fadeIn(progress)
        bar:SetAlpha(progress)
    end
    function bar.fadeOut(progress)
        bar:SetAlpha(1 - progress)
        if progress == 1 then bar:Dismiss() end
    end
    function bar.expire()
        bar.timer = nil
        UI.Tween(bar, 0.16, bar.fadeOut)
    end
    bar:Hide()
    return bar
end

function UI.Feedback(kind, key, count, undo, name)
    local window = UI.Options.window
    if not window or not window:IsVisible() then return end
    local style = styles[kind]
    window.feedback = window.feedback or BuildFeedback(window)
    local bar = window.feedback
    if bar.timer then bar.timer:Cancel() end
    bar.key, bar.count, bar.undo, bar.name = key, count, undo, name
    bar.icon:SetTexture(UI.media[style.icon])
    UI.Tint(bar.icon, style.ink)
    bar:Fit()
    bar:SetAlpha(0)
    bar:Show()
    UI.Tween(bar, 0.12, bar.fadeIn)
    bar.timer = C_Timer.NewTimer(undo and 10 or style.seconds, bar.expire)
end

-- One local prompt protects drafts and destructive actions. No Blizzard dialog or bindings.
function UI.ConfirmPrompt(window)
    local veil = CreateFrame("Frame", nil, window)
    veil:Hide()
    veil:SetAllPoints(window)
    veil:SetFrameLevel(window:GetFrameLevel() + 180)
    veil:EnableMouse(true)
    veil:EnableMouseWheel(true)
    UI.Rect(veil, "shadow")
    local panel = CreateFrame("Frame", nil, veil)
    panel:SetPoint("CENTER")
    UI.Surface(panel, "card", { border = "accentEdge", tooltip = true })
    UI.Shadow(panel, 14, 3)
    local pad, gap = UI.space.section, UI.space.action
    local title = UI.Text(panel, UI.fontSize.detailTitle, "text", "medium")
    title:SetPoint("TOPLEFT", pad, -pad)
    local areas = UI.Text(panel, UI.fontSize.body, "accent")
    areas:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -gap)
    areas:SetSpacing(3)
    local keep = UI.Button(panel, function() veil:Hide() end, "primary")
    local discard = UI.Button(panel, function()
        local action = veil.action
        veil.focus = nil
        veil:Hide()
        if action then action() end
    end)
    keep:SetPoint("BOTTOMRIGHT", -pad, pad)
    discard:SetPoint("RIGHT", keep, "LEFT", -gap, 0)
    veil.keep, veil.discard, veil.areas = keep, discard, areas
    function veil:Relabel()
        title:SetText(ns.L[self.titleKey or "ui_draft_title"])
        keep:SetLabel(ns.L[self.ids and "ui_draft_keep" or "ui_action_cancel"])
        discard:SetLabel(ns.L[self.acceptKey or (self.closing and "ui_draft_close" or "ui_draft_discard")])
        discard:SetTone("danger", true)
        UI.Ink(areas, self.detail and "text" or "accent")
        if self.detail then
            areas:SetText(self.detail())
        else
            local labels = {}
            for i, id in ipairs(self.ids) do labels[i] = ns.L["area_" .. id] end
            areas:SetText(table.concat(labels, "  ·  "))
        end
        local width = math.max(380, keep:GetWidth() + discard:GetWidth() + gap)
        title:SetWidth(width)
        areas:SetWidth(width)
        panel:SetSize(width + pad * 2, pad * 3 + title:GetStringHeight() + gap + areas:GetStringHeight() + UI.controlHeight)
    end
    function veil:Ask(ids, closing, action, titleKey, detail, acceptKey)
        UI.ClearTip()
        UI.CloseMenu()
        UI.ReactionPicker.Close()
        self.focus = UI.ReleaseField()
        self.titleKey, self.detail, self.acceptKey = titleKey, detail, acceptKey
        self.ids, self.closing, self.action = ids, closing, action
        self:Relabel()
        UI.PopupKeys(self)
        self:Show()
    end
    veil:SetScript("OnHide", function(self)
        if self:IsShown() then return end
        self:SetScript("OnKeyDown", nil)
        local focus = self.focus
        self.titleKey, self.detail, self.acceptKey = nil, nil, nil
        self.focus, self.action, self.ids = nil, nil, nil
        if focus and focus:IsVisible() then focus:SetFocus() end
    end)
    return veil
end

function UI.Confirm(titleKey, detail, acceptKey, action, ids, closing)
    local window = UI.Options.window
    if not window or not window:IsVisible() then return end
    window.prompt = window.prompt or UI.ConfirmPrompt(window)
    if not window.prompt:IsShown() then
        window.prompt:Ask(ids, closing, action, titleKey, detail, acceptKey)
    end
end
