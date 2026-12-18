-- The window's own look: plain shapes in the colour scheme's tokens, sharp
-- corners, hairline borders, the accent for what is chosen or on (see
-- "Colours", "Shape" and "Accents and effects" in docs/window.md). One
-- drawer per kind of surface (UI.Surface in UI/Widgets/Base.lua).

local _, ns = ...
local UI = ns.UI

-- A card's two shapes as a look.
local function Card(frame, fill, border)
    local card = UI.Card(frame, fill, border)
    return { parts = { card.border, card.fill }, border = card.border, fill = card.fill }
end

-- Keep the trim above the sidebar and grain, clear of the mouse and controls.
local function WindowTrim(frame, topOnly)
    local trim = CreateFrame("Frame", nil, frame)
    trim:SetAllPoints(frame)
    trim:EnableMouse(false)
    trim:SetFrameLevel(frame:GetFrameLevel() + 260)
    local pixel = UI.Pixel(frame)
    local function Rim(inset, top, bottom)
        local upper = UI.Line(trim, top)
        upper:SetPoint("TOPLEFT", inset, -inset)
        upper:SetPoint("TOPRIGHT", -inset, -inset)
        if topOnly then return end
        for _, right in ipairs({ false, true }) do
            local side = right and "RIGHT" or "LEFT"
            local x = right and -inset or inset
            local edge = trim:CreateTexture(nil, "ARTWORK")
            edge:SetWidth(pixel)
            edge:SetPoint("TOP" .. side, x, -inset - pixel)
            edge:SetPoint("BOTTOM" .. side, x, inset + pixel)
            UI.Shade(edge, "VERTICAL", top, bottom)
        end
        local lower = UI.Line(trim, bottom)
        lower:SetPoint("BOTTOMLEFT", inset, inset)
        lower:SetPoint("BOTTOMRIGHT", -inset, inset)
    end
    Rim(0, "windowBorder", "windowBorder")
    Rim(pixel, "frameLight", "frameMetal")
    Rim(2 * pixel, "frameShade", "windowBorder")
    Rim(3 * pixel, "frameMetal", "frameShade")
    if topOnly then return trim end
    for _, point in ipairs({ "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }) do
        local u = point:find("RIGHT") and 1 or 0
        local v = point:find("BOTTOM") and 1 or 0
        for layer = 0, 1 do
            local corner = trim:CreateTexture(nil, "OVERLAY", nil, layer)
            corner:SetTexture(UI.media.corner)
            corner:SetTexCoord(u, 1 - u, v, 1 - v)
            corner:SetPoint(point, 0, layer == 0 and -pixel or 0)
            corner:SetSize(32, 32)
            UI.Tint(corner, layer == 0 and "windowBorder" or "frameTrim")
        end
    end
    return trim
end

local TOGGLE_W, KNOB = 34, 13
local KNOB_OFF, KNOB_ON = 2, TOGGLE_W - KNOB - 2

local function PlaceKnob(look, x)
    look.knobX = x
    look.knob:SetPoint("LEFT", look.frame, "LEFT", x, 0)
end

local control = {
    -- opts.primary: depth without a bulge: a soft shadow below, a darker
    -- border, a light line just inside it, and the accent running left to
    -- right.
    Draw = function(frame, opts)
        if not opts.primary then
            local look = Card(frame, "control", "buttonBorder")
            look.opts = opts
            return look
        end
        local pixel = UI.Pixel(frame)
        local shadow = UI.Shadow(frame, 4, 1, "shadowSoft")
        local ground = UI.Rect(frame, "accentEdge")
        local rim = UI.Rect(frame, "accentRim", { sublevel = 1, inset = pixel })
        local face = UI.Rect(frame, "accent", { sublevel = 2, inset = pixel * 2 })
        rim:SetGradient("HORIZONTAL", "accentRim", "accentRim2")
        face:SetGradient("HORIZONTAL", "primaryFace", "primaryEnd")
        return { parts = { shadow, ground, rim, face }, edge = ground, opts = opts }
    end,
    -- "chosen": a lit chip.
    Set = function(look, state)
        local opts = look.opts
        if look.edge then
            look.edge:SetColor(opts.hovered and "accent" or "accentEdge")
        elseif opts.danger and (opts.hovered or opts.confirming) then
            look.border:SetColor("danger")
        else
            local rest = opts.button and "secondaryEdge" or "buttonBorder"
            look.border:SetColor(opts.hovered and "buttonHover" or state == "chosen" and "accentLine" or rest)
        end
    end,
}

UI.SKINS[#UI.SKINS + 1] = "modern"
UI.skins.modern = {
    -- opts.border: the outer keyline, beyond the metal trim.
    window = {
        Draw = function(frame, opts)
            local look = Card(frame, "window", opts.border or "windowBorder")
            look.parts[3] = UI.Shadow(frame, 42, 12, "windowShadow")
            look.parts[4] = WindowTrim(frame)
            return look
        end,
    },

    -- opts.border: the border's colour at rest. States: "chosen" (the accent's
    -- border), "none" (not drawn: an entry that is not the chosen one).
    card = {
        Draw = function(frame, opts)
            if opts.navigation then
                local look = Card(frame, "navGround", "navBorder")
                look.rest, look.active = "navBorder", "navEdge"
                return look
            end
            local look = Card(frame, "card", opts.border or "cardBorder")
            if opts.topTrim then
                look.trim = WindowTrim(frame, true)
                look.parts[3] = look.trim
            else
                local pixel = UI.Pixel(frame)
                look.sheen = UI.Line(frame, "sheenSoft")
                look.sheen:SetPoint("TOPLEFT", pixel, -pixel)
                look.sheen:SetPoint("TOPRIGHT", -pixel, -pixel)
                look.parts[3] = look.sheen
            end
            look.rest = opts.border or "cardBorder"
            return look
        end,
        Set = function(look, state)
            local shown = state ~= "none"
            look.border:SetShown(shown)
            look.fill:SetShown(shown)
            if look.sheen then look.sheen:SetShown(shown) end
            if look.trim then look.trim:SetShown(shown) end
            look.border:SetColor(state == "chosen" and (look.active or "cardActive") or look.rest)
        end,
    },

    -- A pooled panel can switch between a note and a transparent list.
    -- The compact toolbar shares its flat panel with the website demo.
    panel = {
        Draw = function(frame, opts)
            if opts.toolbar then
                local fill = UI.Rect(frame, "sidebar")
                local top = UI.Line(frame, "accentLine", 2)
                local bottom = UI.Line(frame, "cardBorder", 1)
                local left = UI.VLine(frame, "cardBorder", UI.ScreenPixel)
                local right = UI.VLine(frame, "cardBorder", UI.ScreenPixel)
                top:SetPoint("TOPLEFT")
                top:SetPoint("TOPRIGHT")
                bottom:SetPoint("BOTTOMLEFT")
                bottom:SetPoint("BOTTOMRIGHT")
                left:SetPoint("TOPLEFT", top, "BOTTOMLEFT")
                left:SetPoint("BOTTOMLEFT", bottom, "TOPLEFT")
                right:SetPoint("TOPRIGHT", top, "BOTTOMRIGHT")
                right:SetPoint("BOTTOMRIGHT", bottom, "TOPRIGHT")
                return { parts = { fill, top, bottom, left, right }, fill = fill, accent = top }
            end
            if opts.board then return Card(frame, "board", "boardBorder") end
            local fill = UI.Rect(frame, "infoPanel")
            return { parts = { fill }, fill = fill, chosen = opts.settings and "settingSelected" or "rowSelected" }
        end,
        Set = function(look, state)
            if look.accent then
                for _, part in ipairs(look.parts) do part:SetShown(state ~= "none") end
                return
            end
            look.fill:SetShown(state ~= "none")
            if look.border then
                look.border:SetShown(state ~= "none")
                look.border:SetColor(state == "chosen" and "cardActive" or "boardBorder")
            else
                look.fill:SetColor(state == "chosen" and look.chosen or "infoPanel")
            end
        end,
    },

    -- Recessed: the window's ground inside a card.
    inset = {
        Draw = function(frame)
            return Card(frame, "window", "cardBorder")
        end,
    },

    control = control,
    -- The bare icon already provides hover and press feedback.
    close = {
        Draw = function(frame, opts)
            return { frame = frame, opts = opts, parts = {} }
        end,
        Set = function(look)
            UI.PlaceClose(look.frame, look.opts.size or 26, look.opts.x or 0, look.opts.y or 0, look.opts.above or 1)
        end,
    },

    -- Fields are recessed relative to their host.
    field = {
        Draw = function(frame, opts)
            local ring = UI.Rect(frame, "accentSoft", { sublevel = -1, inset = -2 })
            local border = opts.onCard and "inputCardBorder" or "inputBorder"
            local look = Card(frame, opts.onCard and "inputCard" or "input", border)
            look.rest = border
            look.tint = UI.Rect(frame, "clear", { sublevel = 2, inset = UI.Pixel(frame) })
            look.ring = ring
            look.parts[3], look.parts[4] = ring, look.tint
            return look
        end,
        Set = function(look, state, animate)
            local focus = state == "focus" or state == "drop"
            local border = state == "error" and "danger" or focus and "accent"
                or state == "hover" and "inputHover" or look.rest
            look.border:SetColor(border)
            if focus then
                look.tint:SetColor("accent", state == "drop" and 0.19 or 0.045)
            else
                look.tint:SetColor(state == "hover" and "hover" or "clear")
            end
            if animate then
                look.ring:Fade(focus)
            else
                look.ring:SetShown(focus)
            end
        end,
    },

    -- "chosen": a stroke with the accent's gradient on the line below the
    -- tab, glowing a little.
    tab = {
        Draw = function(frame, opts)
            local bar = CreateFrame("Frame", nil, frame)
            bar:SetHeight(2)
            bar:SetPoint("BOTTOMLEFT", 10, 0)
            bar:SetPoint("BOTTOMRIGHT", -10, 0)
            local stroke = bar:CreateTexture(nil, "OVERLAY")
            stroke:SetAllPoints(bar)
            UI.Shade(stroke, "HORIZONTAL", "accent", "accent2")
            UI.Shadow(bar, 7, 0, "accentGlow")
            return { parts = { bar }, bar = bar, label = opts.label, opts = opts }
        end,
        Set = function(look, state, animate)
            local bar, opts = look.bar, look.opts
            local chosen = state == "chosen"
            bar:SetShown(chosen)
            local motion = opts.motion
            if chosen and motion then
                -- Share the visible endpoints across tabs, even mid-transition.
                local x, right = opts.x, opts.x + opts.width
                if animate and motion.x then
                    local dx, dr = motion.x - x, motion.right - right
                    local function Slide(progress)
                        motion.x = x + dx * (1 - progress)
                        motion.right = right + dr * (1 - progress)
                        bar:SetPoint("BOTTOMLEFT", 10 + motion.x - x, 0)
                        bar:SetPoint("BOTTOMRIGHT", -10 + motion.right - right, 0)
                    end
                    Slide(0)
                    UI.Tween(motion, 0.16, Slide)
                elseif motion.bar ~= bar or motion.targetX ~= x or motion.targetRight ~= right then
                    UI.CancelTween(motion)
                    motion.x, motion.right = x, right
                    bar:SetPoint("BOTTOMLEFT", 10, 0)
                    bar:SetPoint("BOTTOMRIGHT", -10, 0)
                end
                motion.bar, motion.targetX, motion.targetRight = bar, x, right
            end
            if look.label then
                look.label:ClearAllPoints()
                look.label:SetPoint("CENTER")
            end
        end,
    },

    -- Keep the hit area intact while the thinner pill fades to the accent.
    toggle = {
        Draw = function(frame)
            local look = { frame = frame }
            look.base = UI.ImageShape(frame, "switch", "track", TOGGLE_W, 17, "ARTWORK", 0)
            look.track = UI.ImageShape(frame, "switch", "accent", TOGGLE_W, 17, "ARTWORK", 1)
            look.knob = frame:CreateTexture(nil, "OVERLAY", nil, 1)
            look.knob:SetTexture(UI.media.circle)
            look.knob:SetSize(KNOB, KNOB)
            UI.Tint(look.knob, "knob")
            -- Anchor the edge once so the knob's existing tween moves both circles.
            look.edge = frame:CreateTexture(nil, "OVERLAY", nil, 0)
            look.edge:SetTexture(UI.media.circle)
            look.edge:SetSize(KNOB + 2, KNOB + 2)
            look.edge:SetPoint("CENTER", look.knob, "CENTER")
            UI.Tint(look.edge, "knobEdge")
            look.parts = { look.base, look.track, look.edge, look.knob }
            return look
        end,
        Set = function(look, state, animate)
            local on = state == "on"
            local changed = look.on ~= on
            look.on = on
            local target = on and KNOB_ON or KNOB_OFF
            if animate and changed and look.knobX then
                local from = look.knobX
                UI.Tween(look, 0.14, function(progress)
                    PlaceKnob(look, from + (target - from) * progress)
                end)
                look.track:Fade(on)
            else
                UI.CancelTween(look)
                PlaceKnob(look, target)
                look.track:SetShown(on)
            end
        end,
    },

    scrollbar = {
        Draw = function(frame)
            return { parts = { UI.Rect(frame, "thumb", { layer = "OVERLAY" }) } }
        end,
        Set = function(look, state)
            look.parts[1]:SetColor(state == "active" and "accent" or "thumb")
        end,
    },
}
