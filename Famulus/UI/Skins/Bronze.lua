-- Forever's bronze: the window in the game client's own art, as the client
-- draws its big windows and its Settings panel. Only art the client ships
-- is used, by atlas name or file path; nothing is bundled. Its colours are a
-- scheme of their own (below: black, gold, no effects), and every text takes
-- the game's font (gameFont).
-- Frames, boxes and cards are laid out by the client's own NineSliceUtil
-- with its layouts (Blizzard_SharedXML/NineSlice.lua, NineSliceLayouts.lua;
-- Forever moves the metal's corners in Camelot/NineSliceLayoutOverrides.lua).
-- The atlas names follow Polestar's "forever" kit (Theme/Looks/GameSkins.lua)
-- and Forever's SharedUIPanelTemplates; /fam test (group "skin") names any the
-- client does not know.

local _, ns = ...
local UI = ns.UI

local PIECES = { "TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner", "TopEdge", "BottomEdge",
    "LeftEdge", "RightEdge", "Center" }
local EDGES = { "TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner", "TopEdge", "BottomEdge",
    "LeftEdge", "RightEdge" }

-- The client's layout `name` on `container`; -> its pieces.
local function NineSlice(container, name)
    NineSliceUtil.ApplyLayoutByName(container, name)
    local parts = {}
    for _, piece in ipairs(PIECES) do
        if container[piece] then
            parts[#parts + 1] = container[piece]
        end
    end
    return parts
end

-- UIPanelButtonTemplate's three pieces of UI-Panel-Button-Up (Forever's
-- SecureUIPanelTemplates.xml): ends 12 wide, the art 22 high in 32.
local BUTTON = "Interface\\Buttons\\UI-Panel-Button-Up"
local BUTTON_CUTS = { { 0, 0.09375 }, { 0.09375, 0.53125 }, { 0.53125, 0.625 } }

local function PanelButton(frame)
    local parts = {}
    for i, cut in ipairs(BUTTON_CUTS) do
        local piece = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
        piece:SetTexture(BUTTON)
        piece:SetTexCoord(cut[1], cut[2], 0, 0.6875)
        parts[i] = piece
    end
    parts[1]:SetPoint("TOPLEFT")
    parts[1]:SetPoint("BOTTOMLEFT")
    parts[1]:SetWidth(12)
    parts[3]:SetPoint("TOPRIGHT")
    parts[3]:SetPoint("BOTTOMRIGHT")
    parts[3]:SetWidth(12)
    parts[2]:SetPoint("TOPLEFT", parts[1], "TOPRIGHT")
    parts[2]:SetPoint("BOTTOMRIGHT", parts[3], "BOTTOMLEFT")
    return { parts = parts }
end

-- One atlas over the whole frame, `out` units past its edges; the client
-- cuts an atlas with slice margins as it draws it.
local function Atlas(frame, name, layer, sublevel, out)
    local texture = frame:CreateTexture(nil, layer or "BACKGROUND", nil, sublevel or 1)
    texture:SetAtlas(name)
    out = out or 0
    texture:SetPoint("TOPLEFT", -out, out)
    texture:SetPoint("BOTTOMRIGHT", out, -out)
    return texture
end

-- Three pieces of an atlas each across `host` (tabs): the ends `cap` wide.
local function Three(host, names, cap)
    local parts = {}
    for i = 1, 3 do
        parts[i] = host:CreateTexture(nil, "BACKGROUND", nil, 1)
    end
    parts[1]:SetPoint("TOPLEFT")
    parts[1]:SetPoint("BOTTOMLEFT")
    parts[1]:SetWidth(cap)
    parts[3]:SetPoint("TOPRIGHT")
    parts[3]:SetPoint("BOTTOMRIGHT")
    parts[3]:SetWidth(cap)
    parts[2]:SetPoint("TOPLEFT", parts[1], "TOPRIGHT")
    parts[2]:SetPoint("BOTTOMRIGHT", parts[3], "BOTTOMLEFT")
    function parts.Set(names)
        for i = 1, 3 do
            parts[i]:SetAtlas(names[i])
        end
    end
    parts.Set(names)
    return parts
end

local TAB = { "Options_Tab_Left", "Options_Tab_Middle", "Options_Tab_Right" }
local TAB_ACTIVE = { "Options_Tab_Active_Left", "Options_Tab_Active_Middle", "Options_Tab_Active_Right" }
-- The tabs' art stands at the foot of the tab; the label sits in the middle
-- of the art, one unit low, as the client sets it (Polestar: 4 and 6 above
-- the foot on art 23 and 26 high).
local TAB_H, TAB_ACTIVE_H = 31, 34

-- Where the metal reaches past the window's top right corner, and how far
-- above the window it lies.
local METAL_TOP, METAL_RIGHT, METAL_LEVEL = 21, 2, 300

local function TintEdges(container, token)
    for _, piece in ipairs(EDGES) do
        if container[piece] then
            UI.Tint(container[piece], token)
        end
    end
end

-- Its colours: near black, the game's gold, white text, headings and the main
-- button's label in gold, and no effects (grain, sheen, glow, sparks).
local GOLD = { 1, 0.82, 0, 1 }
UI.schemes.bronze = {
    hue = 35,
    saturation = 0.08,
    tones = { "ffd100", "ffe680", "2a1f00" },
    fixed = {
        title = GOLD,
        text = { 0.949, 0.946, 0.941, 1 },
        textDim = { 0.750, 0.742, 0.730, 1 },
        textMuted = { 0.609, 0.597, 0.581, 1 },
        primaryInk = GOLD, -- on the red panel button, as the game writes it
        grain = { 1, 1, 1, 0 },
        grainEnd = { 1, 1, 1, 0 },
        dusk = { 0, 0, 0, 0 },
        sheen = { 1, 1, 1, 0 },
        sheenSoft = { 1, 1, 1, 0 },
        ember = { 1, 1, 1, 0 },
        headerLight = { 0, 0, 0, 0 },
        headerGlow = { 0, 0, 0, 0 },
        headerArt = { 0, 0, 0, 0 },
        accentGlow = { 1, 0.82, 0, 0 },
        accentHaze = { 1, 0.82, 0, 0 },
    },
}

UI.SKINS[#UI.SKINS + 1] = "bronze"
UI.skins.bronze = {
    scheme = "bronze", -- its colours (UI.schemes.bronze above)
    gameFont = true, -- every text in the game's font
    still = true, -- no sparks

    -- ButtonFrameTemplateNoPortrait's metal round the window's flat black
    -- ground, as the Settings panel wears it. The metal reaches out past the
    -- window, its title bar above it (Polestar's offsets), and lies over
    -- everything in it.
    window = {
        Draw = function(frame)
            local shadow = UI.Shadow(frame, 32, 10)
            local ground = UI.Rect(frame, "window")
            local metal = CreateFrame("Frame", nil, frame)
            metal:EnableMouse(false)
            metal:SetFrameLevel(frame:GetFrameLevel() + METAL_LEVEL)
            metal:SetPoint("TOPLEFT", -7, METAL_TOP)
            metal:SetPoint("BOTTOMRIGHT", METAL_RIGHT, -2)
            NineSlice(metal, "ButtonFrameTemplateNoPortrait")
            return { parts = { shadow, ground, metal } }
        end,
    },

    -- The game's tooltip: its border round the card's ground, darkened
    -- (gameEdge). "chosen": the border in gold; "none": not drawn.
    card = {
        Draw = function(frame, opts)
            local look = { frame = frame, parts = NineSlice(frame, "TooltipDefaultLayout"),
                edge = opts.tooltip and "gameArt" or "gameEdge" }
            if frame.Center then
                UI.Tint(frame.Center, "card")
            end
            return look
        end,
        Set = function(look, state)
            for _, part in ipairs(look.parts) do
                part:SetShown(state ~= "none")
            end
            TintEdges(look.frame, state == "chosen" and "accent" or look.edge)
        end,
    },

    -- Keep lists and board posts free of the native tooltip frame.
    panel = UI.skins.modern.panel,

    -- InsetFrameTemplate: the inner frame round a sunken ground.
    inset = {
        Draw = function(frame)
            local parts = NineSlice(frame, "InsetFrameTemplate")
            parts[#parts + 1] = UI.Rect(frame, "inset")
            return { parts = parts }
        end,
    },

    -- opts.primary or a labelled button: the red panel button. Anything else
    -- (an icon button, a dropdown, a chip, a tile): the Settings panel's
    -- dropdown box; "chosen" lights it in gold.
    control = {
        Draw = function(frame, opts)
            if opts.primary or opts.button then
                return PanelButton(frame)
            end
            local box = Atlas(frame, "common-dropdown-c-button")
            return { parts = { box }, box = box }
        end,
        Set = function(look, state)
            if look.box then
                UI.Tint(look.box, state == "chosen" and "accent" or "gameArt")
            end
        end,
    },

    -- The red close button of the client's windows, over the icon, lit while
    -- the mouse is on it (the HIGHLIGHT layer shows only then). It sits where
    -- the client puts it (UIPanelCloseButtonDefaultAnchors: 24 square, at the
    -- metal's top right corner, 1 to the right), over the metal.
    close = {
        Draw = function(frame)
            local lit = Atlas(frame, "RedButton-Highlight", "HIGHLIGHT")
            lit:SetBlendMode("ADD")
            return { frame = frame, parts = { Atlas(frame, "RedButton-Exit", "OVERLAY", 1), lit } }
        end,
        Set = function(look)
            UI.PlaceClose(look.frame, 24, METAL_RIGHT + 1, METAL_TOP, METAL_LEVEL + 10)
        end,
    },

    -- No field of its own in the client's art that suits ours: the colours.
    field = UI.skins.modern.field,

    -- The Settings panel's tabs; "chosen" the active one, a little taller.
    tab = {
        Draw = function(frame, opts)
            local host = CreateFrame("Frame", nil, frame)
            host:SetFrameLevel(math.max(0, frame:GetFrameLevel() - 1))
            host:SetPoint("BOTTOMLEFT")
            host:SetPoint("BOTTOMRIGHT")
            host:SetHeight(TAB_H)
            return { parts = { host }, host = host, art = Three(host, TAB, 7), frame = frame, label = opts.label }
        end,
        Set = function(look, state)
            local height = state == "chosen" and TAB_ACTIVE_H or TAB_H
            look.art.Set(state == "chosen" and TAB_ACTIVE or TAB)
            look.host:SetHeight(height)
            if look.label then
                look.label:ClearAllPoints()
                look.label:SetPoint("CENTER", look.frame, "BOTTOM", 0, math.floor(height / 2) - 1)
            end
        end,
    },

    -- The Settings panel's check box (its art 26 x 25 on an 18 unit box),
    -- at the right of the switch's place.
    toggle = {
        Draw = function(frame)
            local box = frame:CreateTexture(nil, "ARTWORK", nil, 0)
            box:SetAtlas("checkbox-minimal")
            box:SetSize(26, 25)
            box:SetPoint("CENTER", frame, "RIGHT", -9, 0)
            local check = frame:CreateTexture(nil, "ARTWORK", nil, 1)
            check:SetAtlas("checkmark-minimal")
            check:SetAllPoints(box)
            return { parts = { box, check }, check = check }
        end,
        Set = function(look, state, animate)
            local on = state == "on"
            local check = look.check
            if animate and look.on ~= nil and on ~= look.on then
                local from = check:IsShown() and check:GetAlpha() or 0
                local to = on and 1 or 0
                check:SetAlpha(from)
                check:Show()
                UI.Tween(check, 0.12, function(progress)
                    check:SetAlpha(from + (to - from) * progress)
                    if progress == 1 and not on then check:Hide() end
                end)
            else
                UI.CancelTween(check)
                check:SetAlpha(1)
                check:SetShown(on)
            end
            look.on = on
        end,
    },

    -- MinimalScrollBar's small thumb, in three pieces 8 wide.
    scrollbar = {
        Draw = function(frame)
            local top = frame:CreateTexture(nil, "OVERLAY")
            top:SetAtlas("minimal-scrollbar-small-thumb-top")
            top:SetSize(8, 8)
            top:SetPoint("TOP")
            local bottom = frame:CreateTexture(nil, "OVERLAY")
            bottom:SetAtlas("minimal-scrollbar-small-thumb-bottom")
            bottom:SetSize(8, 8)
            bottom:SetPoint("BOTTOM")
            local middle = frame:CreateTexture(nil, "OVERLAY")
            middle:SetAtlas("minimal-scrollbar-small-thumb-middle")
            middle:SetWidth(8)
            middle:SetPoint("TOP", top, "BOTTOM")
            middle:SetPoint("BOTTOM", bottom, "TOP")
            return { parts = { top, middle, bottom } }
        end,
        Set = function(look, state)
            for _, part in ipairs(look.parts) do
                UI.Tint(part, state == "active" and "accent" or "gameArt")
            end
        end,
    },
}

-- What the self-test asks the client for: every atlas and layout used above.
UI.skins.bronze.atlases = { "common-dropdown-c-button", "RedButton-Exit", "RedButton-Highlight", "checkbox-minimal", "checkmark-minimal",
    "minimal-scrollbar-small-thumb-top", "minimal-scrollbar-small-thumb-middle", "minimal-scrollbar-small-thumb-bottom",
    TAB[1], TAB[2], TAB[3], TAB_ACTIVE[1], TAB_ACTIVE[2], TAB_ACTIVE[3] }
UI.skins.bronze.layouts = { "ButtonFrameTemplateNoPortrait", "TooltipDefaultLayout", "InsetFrameTemplate" }

-- The client has what this look draws with.
function UI.skins.bronze.Available()
    return NineSliceUtil ~= nil and NineSliceUtil.ApplyLayoutByName ~= nil and C_Texture ~= nil
        and C_Texture.GetAtlasInfo ~= nil
end
