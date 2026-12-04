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

local TOGGLE_W, KNOB = 34, 16
local KNOB_OFF, KNOB_ON = 2, TOGGLE_W - KNOB - 2

local function PlaceKnob(look, x)
    look.knobX = x
    look.knob:SetPoint("LEFT", look.frame, "LEFT", x, 0)
    look.knobShadow:SetPoint("CENTER", look.knob, "CENTER", 0, -1)
end

local control = {
    -- opts.primary: depth without a bulge: a soft shadow below, a darker
    -- border, a light line just inside it, and the accent running left to
    -- right.
    Draw = function(frame, opts)
        if not opts.primary then
            return Card(frame, "control", "controlBorder")
        end
        local pixel = UI.Pixel(frame)
        local shadow = UI.Shadow(frame, 6, 2, "shadowSoft")
        local ground = UI.Rect(frame, "accentEdge")
        local rim = UI.Rect(frame, "accentRim", { sublevel = 1, inset = pixel })
        local face = UI.Rect(frame, "accent", { sublevel = 2, inset = pixel * 2 })
        rim:SetGradient("HORIZONTAL", "accentRim", "accentRim2")
        face:SetGradient("HORIZONTAL", "accent", "accent2")
        return { parts = { shadow, ground, rim, face } }
    end,
    -- "chosen": a lit chip.
    Set = function(look, state)
        if look.border then
            look.border:SetColor(state == "chosen" and "accentLine" or "controlBorder")
        end
    end,
}

UI.SKINS[#UI.SKINS + 1] = "modern"
UI.skins.modern = {
    -- opts.border: the outline's colour, the darker accent unless given.
    window = {
        Draw = function(frame, opts)
            local shadow = UI.Shadow(frame, 32, 10)
            local look = Card(frame, "window", opts.border or "accentEdge")
            look.parts[3] = shadow
            return look
        end,
    },

    -- opts.border: the border's colour at rest. States: "chosen" (the accent's
    -- border), "none" (not drawn: an entry that is not the chosen one).
    card = {
        Draw = function(frame, opts)
            local look = Card(frame, "card", opts.border or "cardBorder")
            look.rest = opts.border or "cardBorder"
            return look
        end,
        Set = function(look, state)
            local shown = state ~= "none"
            look.border:SetShown(shown)
            look.fill:SetShown(shown)
            look.border:SetColor(state == "chosen" and "cardActive" or look.rest)
        end,
    },

    -- Recessed: the window's ground inside a card.
    inset = {
        Draw = function(frame)
            return Card(frame, "window", "cardBorder")
        end,
    },

    control = control,
    -- The close button: a control where its window puts it.
    close = {
        Draw = function(frame, opts)
            local look = control.Draw(frame, opts)
            look.frame, look.opts = frame, opts
            return look
        end,
        Set = function(look, state)
            control.Set(look, state)
            UI.PlaceClose(look.frame, look.opts.size or 26, look.opts.x or 0, look.opts.y or 0, 1)
        end,
    },

    -- "focus": the border in the accent and a soft ring around it.
    field = {
        Draw = function(frame)
            local ring = UI.Rect(frame, "accentSoft", { sublevel = -1, inset = -3 })
            local look = Card(frame, "field", "fieldBorder")
            look.ring = ring
            look.parts[3] = ring
            return look
        end,
        Set = function(look, state, animate)
            local focus = state == "focus"
            look.border:SetColor(focus and "accent" or "fieldBorder")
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
            return { parts = { bar }, bar = bar, label = opts.label }
        end,
        Set = function(look, state)
            look.bar:SetShown(state == "chosen")
            if look.label then
                look.label:ClearAllPoints()
                look.label:SetPoint("CENTER")
            end
        end,
    },

    -- A sliding knob. In a list (opts.quiet), the on track is flat and muted.
    toggle = {
        Draw = function(frame, opts)
            local look = {
                frame = frame,
                onTrack = opts.quiet and "accentLine" or "accent",
                onTrackEnd = opts.quiet and "accentLine" or "accent2",
            }
            look.track = UI.Rect(frame, "track", { layer = "ARTWORK" })
            look.knobShadow = frame:CreateTexture(nil, "OVERLAY", nil, 0)
            look.knobShadow:SetColorTexture(0, 0, 0, 0.18)
            look.knobShadow:SetSize(KNOB + 2, KNOB + 2)
            look.knob = frame:CreateTexture(nil, "OVERLAY", nil, 1)
            look.knob:SetSize(KNOB, KNOB)
            UI.Paint(look.knob, "knob")
            look.parts = { look.track, look.knobShadow, look.knob }
            if not opts.quiet then
                look.glow = UI.Shadow(frame, 6, 0, "accentGlow")
                look.parts[#look.parts + 1] = look.glow
            end
            return look
        end,
        Set = function(look, state, animate)
            local on = state == "on"
            local tween = animate and look.on ~= on and look.knobX
            look.on = on
            look.track:SetGradient("HORIZONTAL", on and look.onTrack or "track", on and look.onTrackEnd or "track")
            local target = on and KNOB_ON or KNOB_OFF
            if tween then
                local from = look.knobX
                UI.Tween(look, 0.14, function(progress)
                    PlaceKnob(look, from + (target - from) * progress)
                end)
            else
                UI.CancelTween(look)
                PlaceKnob(look, target)
            end
            if look.glow then
                if tween then
                    look.glow:Fade(on)
                else
                    look.glow:SetShown(on)
                end
            end
        end,
    },

    scrollbar = {
        Draw = function(frame)
            return { parts = { UI.Rect(frame, "thumb", { layer = "OVERLAY" }) } }
        end,
    },
}
