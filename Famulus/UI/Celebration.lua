-- One reusable milestone picture for the feed and its silent settings preview.
local _, ns = ...
local UI = ns.UI
local HEIGHT = 148
-- Times are seconds relative to PlaySound. The swell, impact and tail
-- belong to the game sound, independent of the card's entrance.
local kits = { [40] = 171878, [60] = 171877 }
local function Progress(t, start, duration)
    return math.max(0, math.min(1, (t - start) / duration))
end

local function Particles(sparks, high, age, width)
    for i, spark in ipairs(sparks) do
        local dot, delay = spark.dot, spark.delay
        local p, x, y, alpha
        if age < 0 and not high then
            -- Silver motes spiral into the two horseshoes.
            p = Progress(age, -0.75 + delay, 0.75 - delay)
            local r = (1 - p)^1.5
            local side = i % 2 == 0 and 1 or -1
            x = side * 44 + r * (spark.x + side * 20)
            y = r * (spark.y - 20) + 10 * math.sin(p * math.pi * 2)
            alpha = math.sin(p * math.pi)
        elseif high then
            -- Stagger the shower across the full width of the card.
            p = Progress(age, delay * 4, 1.65 + i % 7 * 0.21)
            x = ((i * 0.618 % 1) - 0.5) * (width - 18) + 9 * math.sin(i + p * 5)
            y = 40 - 154 * p^1.35
            alpha = math.sin(p * math.pi)^0.6 * (0.66 + 0.32 * math.cos(i + p * 16))
        else
            p = Progress(age, delay * 3, 1.5 + i % 6 * 0.24)
            x = spark.x * (0.5 + p * 0.45) + 10 * math.sin(i + p * 4)
            y = spark.y * 0.5 - 60 + p * 104
            alpha = math.sin(p * math.pi) * (0.66 + 0.32 * math.cos(i + p * 13))
        end
        dot:SetShown(p > 0 and p < 1)
        if p > 0 and p < 1 then
            dot:SetPoint("CENTER", dot:GetParent(), "TOP", x, y - 36)
            dot:SetAlpha(alpha)
        end
    end
end

local function Centered(parent, size, y)
    local text = UI.Text(parent, size, "text", "semibold")
    text:SetJustifyH("CENTER")
    text:SetWidth(264)
    text:SetWordWrap(false)
    text:SetPoint("TOP", parent, "TOP", 0, -y)
    return text
end

-- Count up from the displayed value, even when new replies arrive mid-pulse.
function UI.PulseCount(badge, label, count, flares)
    local from = tonumber(label:GetText()) or 0
    UI.Tween(badge, 0.46, function(progress)
        label:SetText(tostring(math.floor(from + (count - from) * progress + 0.5)))
        local pulse = math.sin(math.pi * progress)
        badge:SetScale(1 + 0.32 * pulse)
        if flares then
            for i, flare in ipairs(flares) do
                flare:SetPoint("CENTER", badge, "CENTER", (i == 1 and -1 or 1) * (22 + 15 * progress), 5 * pulse)
                flare:SetAlpha(count > from and pulse or 0)
            end
        end
    end)
end

function UI.Celebration(parent, width, skip)
    local frame = CreateFrame(skip and "Button" or "Frame", nil, parent)
    frame:SetSize(width, HEIGHT)
    if skip then
        frame:RegisterForClicks("RightButtonUp")
        frame:SetScript("OnClick", function(_, mouse)
            if mouse == "RightButton" then skip() end
        end)
    end
    local face = CreateFrame("Frame", nil, frame)
    face:SetSize(width, HEIGHT)
    face:SetPoint("CENTER")
    UI.Surface(face, "card", { tooltip = true, topTrim = true })
    local outline = { UI.Line(face), UI.Line(face), UI.VLine(face), UI.VLine(face) }
    outline[1]:SetPoint("TOPLEFT")
    outline[1]:SetPoint("TOPRIGHT")
    outline[2]:SetPoint("BOTTOMLEFT")
    outline[2]:SetPoint("BOTTOMRIGHT")
    outline[3]:SetPoint("TOPLEFT")
    outline[3]:SetPoint("BOTTOMLEFT")
    outline[4]:SetPoint("TOPRIGHT")
    outline[4]:SetPoint("BOTTOMRIGHT")
    UI.Grain(face, 3, 3, 3, 3, width, HEIGHT)
    local sky = CreateFrame("Frame", nil, face)
    sky:SetPoint("TOPLEFT", 3, -4)
    sky:SetPoint("BOTTOMRIGHT", -3, 3)
    sky:SetClipsChildren(true)
    local glow = UI.Icon(sky, "shadow", 240, nil, "BACKGROUND")
    glow:SetPoint("CENTER", sky, "TOP", 0, -36)
    local embers = UI.Embers(sky, 16, 0, width - 6, HEIGHT - 7, 4060)
    local sparks, ornaments = {}, {}
    local rays = UI.Icon(sky, "sunburst", 272, nil, "BACKGROUND")
    rays:SetPoint("CENTER", glow)
    local ripple = UI.Icon(sky, "ring", 52, "celebrationGold", "BORDER")
    ripple:SetPoint("CENTER", glow)
    for i = 1, 28 do
        local dot = UI.Icon(sky, i % 4 == 0 and "star" or "ember", 6 + i % 7)
        local angle = i * 2.4
        sparks[i] = { dot = dot, x = math.cos(angle) * (80 + i % 6 * 15),
            y = math.sin(angle) * 58, delay = (i % 5) * 0.045 }
    end
    local seal = CreateFrame("Frame", nil, sky)
    seal:SetSize(50, 50)
    seal:SetPoint("CENTER", glow)
    local rim = UI.Rect(seal, "frameLight")
    local badge = seal:CreateTexture(nil, "ARTWORK")
    badge:SetPoint("TOPLEFT", 2, -2)
    badge:SetPoint("BOTTOMRIGHT", -2, 2)
    for _, side in ipairs({ -1, 1 }) do
        local line = UI.Line(sky, "frameLight")
        line:SetWidth(56)
        line:SetPoint("CENTER", glow, "CENTER", side * 86, 0)
        local symbol = UI.Icon(sky, "star", 16)
        symbol:SetPoint("CENTER", glow, "CENTER", side * 44, 0)
        ornaments[#ornaments + 1] = symbol
    end
    local title = Centered(sky, UI.fontSize.pageTitle, 68)
    UI.SetDisplayFont(title, UI.fontSize.pageTitle)
    local name = Centered(sky, UI.fontSize.featuredTitle, 94)
    -- Only the slice of the gold duplicate inside the moving window is visible.
    local sheen = CreateFrame("Frame", nil, sky)
    sheen:SetSize(26, 28)
    sheen:SetClipsChildren(true)
    local reflection = UI.Text(sheen, UI.fontSize.featuredTitle, "celebrationGold", "semibold")
    reflection:SetJustifyH("CENTER")
    reflection:SetWordWrap(false)
    reflection:SetAllPoints(name)
    frame.sheen, frame.ripple, frame.rays = sheen, ripple, rays
    -- Scale around a fixed center. Offsets on a scaled frame grow with it.
    local pivot = CreateFrame("Frame", nil, sky)
    pivot:SetSize(1, 1)
    pivot:SetPoint("CENTER", sky, "TOP", 0, -124)
    local counter = CreateFrame("Frame", nil, pivot)
    counter:SetSize(58, 22)
    counter:SetPoint("CENTER")
    local cheer = UI.Icon(counter, "cheer", UI.iconSize.action)
    cheer:SetPoint("RIGHT", counter, "CENTER", -3, 0)
    local flares = { UI.Icon(counter, "sparkle", 11), UI.Icon(counter, "sparkle", 11) }
    local number = UI.Text(counter, UI.fontSize.statistic, "text", "semibold")
    number:SetPoint("LEFT", counter, "CENTER", 3, 0)
    frame.counter, frame.number, frame.name, frame.title = counter, number, name, title
    frame.seal = seal
    if skip then
        local react = UI.ReactionButton(sky, UI.controlHeight, UI.iconSize.action)
        react:SetPoint("BOTTOMRIGHT", -10, 10)
        frame.react = react
        local function Give(choice)
            local reaction = frame.reaction
            if reaction and not reaction.given() then
                reaction.give(choice)
                react:Set(reaction.lit() or reaction.icon, reaction.given())
            end
        end
        UI.ReactionPicker.Attach(react, function()
            local reaction = frame.reaction
            if reaction and not reaction.given() then
                return { choices = reaction.choices, pick = Give }
            end
        end)
        react:SetScript("OnClick", function(self, mouse)
            if not UI.ReactionPicker.Consumed(self, mouse) then Give() end
        end)
        react:SetScript("OnEnter", function(self)
            self.over = true
            self:Paint()
            UI.ShowTip(self, ns.L.c_react_more, ns.L[frame.reaction.tip])
        end)
        react:SetScript("OnLeave", function(self)
            self.over = false
            self:Paint()
            UI.HideTip(self)
        end)
        react:HookScript("OnHide", UI.HideTip)
    end

    function frame:SetCount(n)
        if self.total == n then return end
        self.total = n
        counter:SetShown(n > 0)
        if n > 0 then
            UI.PulseCount(counter, number, n, flares)
        else
            UI.CancelTween(counter)
            counter:SetScale(1)
            number:SetText("0")
        end
    end

    function frame:Stop()
        if self.react and UI.ReactionPicker.IsOpenFor(self.react) then UI.ReactionPicker.Close() end
        if self.soundHandle and StopSound then StopSound(self.soundHandle) end
        self.soundHandle = nil
        UI.CancelTween(face)
        UI.CancelTween(counter)
        embers:SetPlaying(false)
        self.total = nil
    end
    frame:SetScript("OnHide", frame.Stop)

    function frame:Play(story, preview)
        self:Stop()
        if self.react then
            self.reaction = story.reaction
            self.react:SetShown(self.reaction ~= nil)
            if self.reaction then
                self.react:Set(self.reaction.lit() or self.reaction.icon, self.reaction.given())
            end
        end
        local high = story.level == 60
        local light = high and "celebrationGold" or "celebrationSilver"
        local hue = high and "celebrationAmber" or "celebrationViolet"
        badge:SetTexture(UI.gameIcons["level" .. story.level])
        rim:SetColor(light)
        for _, edge in ipairs(outline) do UI.Paint(edge, light, 0.42) end
        UI.Tint(glow, hue)
        UI.Tint(cheer, light)
        for _, flare in ipairs(flares) do
            flare:SetAlpha(0)
            UI.Tint(flare, light)
        end
        UI.Ink(number, light)
        for _, symbol in ipairs(ornaments) do
            symbol:SetTexture(high and UI.media.crown or UI.media.horseshoe)
            UI.Tint(symbol, light)
        end
        UI.Tint(rays, light)
        for i, spark in ipairs(sparks) do
            UI.Tint(spark.dot, i % 2 == 0 and light or hue)
            spark.dot:Hide()
        end
        UI.Ink(title, light)
        title:SetText(ns.L.c_level:format(story.level))
        name:SetText(story.name)
        reflection:SetText(story.name)
        UI.Ink(name, story.class and "class" .. story.class or "text")
        counter:SetScale(1)
        number:SetText("0")
        counter:Hide()
        self:Show()
        embers:SetPlaying(ns:GetOption("general", "embers"))
        local started, musicStart = GetTime(), nil
        local impact = high and 0.48 or 0.54
        local span = math.min(264, UI.TextWidth(name)) + 36
        local particlesDone = false
        local function Animate()
            local now = GetTime()
            local t = now - started
            local rise = math.min(1, t / 0.5)
            face:SetScale(1 - 0.13 * (1 - rise)^3)
            face:SetAlpha(math.min(1, rise * 2, preview and 1 or math.max(0, 7.7 - t)))
            if t >= 0.5 and not musicStart then
                musicStart = now
                if not preview and ns.features.liveFeed:Get("sound") and PlaySound then
                    local played, handle = PlaySound(kits[story.level], "SFX")
                    if played then self.soundHandle = handle end
                end
            end
            local age = (musicStart and now - musicStart or t - 0.5) - impact
            local charge = Progress(age, -impact, impact)
            local flash = Progress(age, -0.10, 0.10) * (1 - Progress(age, 0, high and 0.72 or 1.1))^2
            local tail = charge * (1 - Progress(age, 0, high and 3.6 or 2.8))^2
            local breathe = 0.035 * math.sin(t * math.pi)
            seal:SetScale(1 + breathe + (high and 0.26 or 0.17) * flash)
            glow:SetAlpha(0.32 + 0.22 * tail + 0.42 * flash + 0.04 * math.sin(t * 3))
            rays:SetAlpha(0.22 + 0.32 * tail + 0.38 * flash + 0.06 * math.sin(t * 2))
            rays:SetRotation(high and (0.12 * t + 0.22 * charge) or 0)
            local diameter = (high and 326 or 248) + (high and 120 or 74) * tail
            rays:SetSize(diameter, diameter)
            local size = 16 + (high and 10 or 5) * flash + 2 * tail
            for _, symbol in ipairs(ornaments) do
                symbol:SetSize(size, size)
                symbol:SetAlpha(0.45 + 0.55 * charge)
            end
            local wave = Progress(age, -0.04, 0.85)
            ripple:SetShown(high and wave > 0 and wave < 1)
            if high and wave > 0 and wave < 1 then
                local radius = 52 + width * (1 - (1 - wave)^2)
                ripple:SetSize(radius, radius)
                ripple:SetAlpha(0.52 * (1 - wave)^2)
            end
            local sweep = Progress(age, 1.85, 1.12)
            sheen:SetShown(high and sweep > 0 and sweep < 1)
            if high and sweep > 0 and sweep < 1 then
                sheen:SetPoint("CENTER", name, "CENTER", (sweep - 0.5) * span, 0)
                sheen:SetAlpha(0.94 * math.sin(sweep * math.pi))
            end
            if not particlesDone then
                Particles(sparks, high, age, width)
                particlesDone = age > 3.7
            end
            if story.sample and t > 1 then
                self:SetCount(math.min(high and 42 or 16, math.floor((t - 1) * (high and 9 or 4))))
            end
        end
        Animate()
        UI.Tween(face, 7.7, Animate)
    end
    frame:Hide()
    return frame
end
