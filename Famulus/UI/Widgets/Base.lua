-- Shared shapes and controls. Frames and regions are created on demand.
--
-- Shapes have sharp corners (since 2026-11-30): each is one plain texture
-- that follows the theme through UI.Paint.

local _, ns = ...
local UI = ns.UI

---------------------------------------------------------------------------
-- Shapes
---------------------------------------------------------------------------

local Shape = {}
Shape.__index = Shape

function Shape:SetColor(token, alpha)
    self.token, self.alpha = token, alpha or 1
    for _, part in ipairs(self.parts) do
        UI.Paint(part, token, self.alpha)
    end
end

-- Shades the shape from one colour token into another ("HORIZONTAL": left
-- to right, "VERTICAL": top to bottom).
function Shape:SetGradient(orientation, fromToken, toToken, alpha)
    for _, part in ipairs(self.parts) do
        UI.Shade(part, orientation, fromToken, toToken, { alpha = alpha })
    end
end

local FADE = 0.12

function Shape:SetShown(shown)
    UI.CancelTween(self)
    self.level = shown and 1 or 0
    self.target = self.level
    for _, part in ipairs(self.parts) do
        part:SetAlpha(1)
        part:SetShown(shown)
    end
end

-- Fade the texture itself so gradients keep their colour endpoints during
-- animation. A rapid reversal can arrive before the first driver tick.
function Shape:Fade(shown)
    local from, to = self.level or 1, shown and 1 or 0
    if self.target == to then return end
    -- A pooled row may already have left the screen when OnLeave fires.
    if from == to or not self.parts[1]:GetParent():IsVisible() then
        self:SetShown(shown)
        return
    end
    self.target = to
    for _, part in ipairs(self.parts) do
        part:SetAlpha(from)
        part:Show()
    end
    UI.Tween(self, FADE, function(progress)
        local level = from + (to - from) * progress
        self.level = level
        for _, part in ipairs(self.parts) do
            part:SetAlpha(level)
            if progress >= 1 and to == 0 then
                part:Hide()
            end
        end
    end)
end

function Shape:Show()
    self:SetShown(true)
end

function Shape:Hide()
    self:SetShown(false)
end

-- A filled rectangle covering `frame`, one texture that follows the theme.
-- opts: layer, sublevel, inset (distance from the frame's edges).
function UI.Rect(frame, token, opts)
    opts = opts or {}
    local inset = opts.inset or 0
    local texture = frame:CreateTexture(nil, opts.layer or "BACKGROUND", nil, opts.sublevel or 0)
    texture:SetPoint("TOPLEFT", frame, "TOPLEFT", inset, -inset)
    texture:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -inset, inset)
    local shape = setmetatable({ parts = { texture } }, Shape)
    shape:SetColor(token)
    return shape
end

-- Image-backed shapes share the fade driver with rectangular fills.
function UI.ImageShape(frame, media, token, width, height, layer, sublevel)
    local texture = frame:CreateTexture(nil, layer, nil, sublevel)
    texture:SetTexture(UI.media[media])
    texture:SetSize(width, height)
    texture:SetPoint("CENTER")
    UI.Tint(texture, token)
    return setmetatable({ parts = { texture } }, Shape)
end

-- A card with a hairline border: the border colour fills the whole frame
-- and the (opaque) fill sits one pixel inside it.
function UI.Card(frame, fillToken, borderToken, opts)
    opts = opts or {}
    local sublevel = opts.sublevel or 0
    local border = UI.Rect(frame, borderToken, { layer = opts.layer, sublevel = sublevel })
    local fill = UI.Rect(frame, fillToken, { layer = opts.layer, sublevel = sublevel + 1, inset = UI.Pixel(frame) })
    return { border = border, fill = fill }
end

---------------------------------------------------------------------------
-- Surfaces: the parts of the window a skin draws in its own way. A surface
-- names its kind instead of colours, and the skin in use draws it
-- (UI.skins[UI.skin][kind], see UI/Skins/). Each skin's look of a surface
-- is made the first time that skin draws it and then kept; on a change of
-- skin the old look hides and the new one shows, without /reload. A skin
-- changes only the look, never where things stand or how large they are.
---------------------------------------------------------------------------

-- window: a whole window; card: a framed card; panel: information, board posts or selectable rows;
-- inset: a box sunk into a card; control: a button or chip;
-- field: an input or dropdown; tab: the mark of the chosen tab; close: a window's
-- close button; toggle: a switch; scrollbar: the scroll position's thumb.
UI.SURFACE_KINDS = { "window", "card", "panel", "inset", "control", "field", "tab", "close", "toggle", "scrollbar" }
-- skin -> kind -> { Draw = function(frame, opts) -> look, Set = function(look, state, animate) }
-- A look is a table with the regions and shapes it drew in `parts`.
UI.skins = {}
-- The skins in the order they are offered; each file in UI/Skins/ adds its
-- own. A skin's table may also say: Available() (whether the client can draw
-- it), scheme (colours of its own, UI/Theme.lua), gameFont (the game's font
-- for every text), still (no sparks), atlases and layouts (asked of the
-- client by /fam test). Its name is the text g_skin_<id>.
UI.SKINS = {}
UI.skin = "modern"
local surfaces = {} -- every surface, to draw them again on a change of skin
UI.surfaces = surfaces -- (read by the tests)

local Surface = {}
Surface.__index = Surface

-- The skin in use's look of the surface, drawn on first need.
function Surface:Look()
    local look = self.looks[UI.skin]
    if not look then
        local drawer = UI.skins[UI.skin][self.kind]
        look = drawer.Draw(self.frame, self.opts)
        look.drawer = drawer
        self.looks[UI.skin] = look
    end
    return look
end

-- state: one its kind knows ("chosen", "on", "focus", "none" ...); nil is
-- its rest. animate: blend over instead of switching, where the look can.
function Surface:Set(state, animate)
    self.state = state
    local look = self:Look()
    if look.drawer.Set then
        look.drawer.Set(look, state, animate)
    end
end

local function ShowLook(look, shown)
    for _, part in ipairs(look.parts) do
        part:SetShown(shown)
    end
end

function Surface:Draw()
    for skin, look in pairs(self.looks) do
        if skin ~= UI.skin then
            ShowLook(look, false)
        end
    end
    ShowLook(self:Look(), true)
    self:Set(self.state)
end

-- kind: one of UI.SURFACE_KINDS; opts: what the kind's looks take.
function UI.Surface(frame, kind, opts)
    assert(UI.skins.modern[kind], "unknown kind of surface: " .. tostring(kind))
    local surface = setmetatable({ frame = frame, kind = kind, opts = opts or {}, looks = {} }, Surface)
    surfaces[#surfaces + 1] = surface
    surface:Set(nil)
    return surface
end

-- Draws everything in another skin: its surfaces, its colours, its fonts.
function UI.SetSkin(skin)
    if skin == UI.skin or not UI.skins[skin] then
        return
    end
    UI.skin = skin
    for _, surface in ipairs(surfaces) do
        surface:Draw()
    end
    UI.RefreshFonts()
    UI.ApplyTheme()
end

-- Whether the client can draw a skin.
function UI.SkinAvailable(skin)
    local drawers = UI.skins[skin]
    return drawers ~= nil and (drawers.Available == nil or drawers.Available())
end

-- The skin the player chose (general.skin), if the client can draw it.
function UI.ApplySkin()
    local skin = ns:GetOption("general", "skin")
    skin = UI.SkinAvailable(skin) and skin or "modern"
    local family = UI.fontFamilies[ns:GetOption("general", "font")] or UI.fontFamilies.openSans
    local changed = UI.fonts ~= family.paths
    UI.fonts = family.paths
    if skin ~= UI.skin then
        UI.SetSkin(skin)
    elseif changed and not UI.useClientFont and not UI.skins[skin].gameFont then
        UI.RefreshFonts()
    end
end

ns:On("OPTION_CHANGED", function(section, key)
    if section == "general" and (key == "skin" or key == "font") then
        UI.ApplySkin()
    end
end)
ns:On("PROFILE_CHANGED", UI.ApplySkin)
ns:On("DATABASE_READY", UI.ApplySkin)

-- Soft shadow around a frame, in eight pieces of shadow.tga. The frame
-- itself covers the middle. spread: how far it reaches beyond the edges.
-- With an accent token instead of "shadow" it is a glow. Returns a shape, so
-- it can be shown, hidden and faded.
function UI.Shadow(frame, spread, drop, token, noTop)
    -- The corners reach `drop` inside, or a strip under the frame stays bare.
    local size = spread + (drop or 0)
    local pieces = {}
    local function Piece(l, r, t, b)
        local texture = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
        texture:SetTexture(UI.media.shadow)
        texture:SetTexCoord(l, r, t, b)
        UI.Tint(texture, token or "shadow")
        pieces[#pieces + 1] = texture
        return texture
    end
    local y = -(drop or 0)

    -- With no upper edge, let the side shadows fade in from the top corners.
    local upper = noTop and 0 or spread + y
    local tl = Piece(0, 0.5, 0, 0.5)
    tl:SetSize(size, size)
    tl:SetPoint("TOPLEFT", frame, "TOPLEFT", -spread, upper)
    local tr = Piece(0.5, 1, 0, 0.5)
    tr:SetSize(size, size)
    tr:SetPoint("TOPRIGHT", frame, "TOPRIGHT", spread, upper)
    local bl = Piece(0, 0.5, 0.5, 1)
    bl:SetSize(size, size)
    bl:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", -spread, -spread + y)
    local br = Piece(0.5, 1, 0.5, 1)
    br:SetSize(size, size)
    br:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", spread, -spread + y)

    if not noTop then
        local top = Piece(0.49, 0.51, 0, 0.5)
        top:SetPoint("TOPLEFT", tl, "TOPRIGHT")
        top:SetPoint("BOTTOMRIGHT", tr, "BOTTOMLEFT")
    end
    local bottom = Piece(0.49, 0.51, 0.5, 1)
    bottom:SetPoint("TOPLEFT", bl, "TOPRIGHT")
    bottom:SetPoint("BOTTOMRIGHT", br, "BOTTOMLEFT")
    local left = Piece(0, 0.5, 0.49, 0.51)
    left:SetPoint("TOPLEFT", tl, "BOTTOMLEFT")
    left:SetPoint("BOTTOMRIGHT", bl, "TOPRIGHT")
    local right = Piece(0.5, 1, 0.49, 0.51)
    right:SetPoint("TOPLEFT", tr, "BOTTOMLEFT")
    right:SetPoint("BOTTOMRIGHT", br, "TOPRIGHT")
    return setmetatable({ parts = pieces }, Shape)
end

-- A round soft spot of light in a colour token, centred on `anchor`.
function UI.Halo(parent, anchor, size, token, layer)
    local halo = parent:CreateTexture(nil, layer or "BORDER")
    halo:SetTexture(UI.media.shadow)
    halo:SetSize(size, size)
    halo:SetPoint("CENTER", anchor, "CENTER")
    UI.Tint(halo, token)
    return halo
end

-- A glowing dot in the accent, as the window marks what is alive or worth a
-- look: the dots on the book's line, the head of a card of the live feed. The
-- dot (`size` across) with its glow, three times as large; both are textures
-- of `parent`, the glow a layer below the dot. Place the dot, and the glow
-- follows. UI.SetDot changes the size or shows and hides both.
local DOT_GLOW = 3
local DOT_LAYERS = { BACKGROUND = "BACKGROUND", BORDER = "BACKGROUND", ARTWORK = "BORDER", OVERLAY = "ARTWORK" }

function UI.GlowDot(parent, size, layer)
    layer = layer or "ARTWORK"
    -- Square like every shape since the sharp corners; only its glow is soft.
    local dot = parent:CreateTexture(nil, layer)
    dot:SetSize(size, size)
    UI.Paint(dot, "accent")
    dot.glow = UI.Halo(parent, dot, size * DOT_GLOW, "accentGlow", DOT_LAYERS[layer] or "BORDER")
    return dot
end

-- size: a new size, or nil to keep it; shown: true or false, or nil to leave it.
function UI.SetDot(dot, size, shown)
    if size then
        dot:SetSize(size, size)
        dot.glow:SetSize(size * DOT_GLOW, size * DOT_GLOW)
    end
    if shown ~= nil then
        dot:SetShown(shown)
        dot.glow:SetShown(shown)
    end
end

-- Fine noise over a ground, so that large plain areas do not look flat.
-- The texture repeats, one of its texels per screen pixel, so the grain is
-- crisp at every UI scale. left, top, right, bottom: distances from the
-- frame's edges; width, height: size of the frame.
local GRAIN_TEXELS = 128

-- One pixel of the screen in the frame's units. Not UI.Pixel, which rounds a
-- whole UI unit to pixels for lines (about three at 4K): grain sized by it
-- came out in blocks of three by three.
function UI.ScreenPixel(frame)
    local factor = PixelUtil and PixelUtil.GetPixelToUIUnitFactor and PixelUtil.GetPixelToUIUnitFactor()
    if factor then
        return factor / frame:GetEffectiveScale()
    end
    return UI.Pixel(frame)
end

-- The grain thins out towards the bottom of its area, unless `even`.
-- NEAREST keeps each texel one sharp pixel; filtered, neighbours blur into
-- coarser specks. grain:Fit() again after a change of scale.
function UI.Grain(frame, left, top, right, bottom, width, height, even)
    local grain = frame:CreateTexture(nil, "BACKGROUND", nil, 4)
    grain:SetTexture(UI.media.grain, "REPEAT", "REPEAT", "NEAREST")
    grain:SetPoint("TOPLEFT", frame, "TOPLEFT", left, -top)
    grain:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -right, bottom)
    function grain:Fit()
        local tile = GRAIN_TEXELS * UI.ScreenPixel(frame)
        self:SetTexCoord(0, (width - left - right) / tile, 0, (height - top - bottom) / tile)
    end
    grain:Fit()
    if even then
        UI.Tint(grain, "grain")
    else
        UI.Shade(grain, "VERTICAL", "grain", "grainEnd", { textured = true })
    end
    return grain
end

-- Sparks: small glowing dots that rise, drift a little and fade, each in
-- its own rhythm. They are textures of `frame` (so they lie behind its
-- child frames) and are moved by the client's own animations; no Lua runs
-- per frame. left, width, height: the area they spread over, measured from
-- the frame's top left corner. Returns an object with :SetPlaying(bool).
function UI.Embers(frame, count, left, width, height, seed)
    local embers = { dots = {}, playing = false }
    -- Own little generator: the sparks sit in the same places every time.
    local state = seed
    local function Random()
        state = (state * 16807) % 2147483647
        return state / 2147483647
    end

    for i = 1, count do
        local dot = frame:CreateTexture(nil, "BORDER")
        dot:SetTexture(UI.media.ember)
        local size = 7 + Random() * 8
        local rise = math.min(88, height * 0.62) * (0.45 + Random() * 0.55)
        local drift = (Random() - 0.5) * 24
        -- Allow for the entire flight, even in the shallow header.
        local x = left + 22 + Random() * (width - 44)
        local y = rise + 12 + Random() * (height - rise - 24)
        dot:SetSize(size, size * 1.18)
        dot:SetPoint("CENTER", frame, "TOPLEFT", x, -y)
        UI.Tint(dot, "ember")
        dot:Hide()

        local duration = 5 + Random() * 6
        local peak = 0.48 + Random() * 0.42

        local group = dot:CreateAnimationGroup()
        group:SetLooping("REPEAT")
        -- A pause of its own length first, so the sparks do not start together.
        local rest = group:CreateAnimation("Alpha")
        rest:SetFromAlpha(0)
        rest:SetToAlpha(0)
        rest:SetDuration(0.2 + Random() * 5)
        rest:SetOrder(1)
        -- Then it lights up quickly and dies away slowly while it rises.
        local function Phase(order, share, from, to, sway)
            local fade = group:CreateAnimation("Alpha")
            fade:SetFromAlpha(from)
            fade:SetToAlpha(to)
            fade:SetDuration(duration * share)
            fade:SetOrder(order)
            local move = group:CreateAnimation("Translation")
            move:SetOffset(drift * sway, rise * share)
            move:SetDuration(duration * share)
            move:SetOrder(order)
        end
        Phase(2, 0.24, 0, peak, 0.55)
        Phase(3, 0.32, peak, peak * 0.7, -0.35)
        Phase(4, 0.44, peak * 0.7, 0, 0.8)

        embers.dots[i] = { texture = dot, group = group }
    end

    function embers:SetPlaying(playing)
        playing = playing and true or false
        if playing == self.playing then
            return
        end
        self.playing = playing
        for _, dot in ipairs(self.dots) do
            dot.texture:SetShown(playing)
            if playing then
                dot.group:Play()
            else
                dot.group:Stop()
            end
        end
    end

    return embers
end

---------------------------------------------------------------------------
-- Fills, lines, text, icons
---------------------------------------------------------------------------

function UI.Fill(frame, token, layer, sublevel)
    local texture = frame:CreateTexture(nil, layer or "BACKGROUND", nil, sublevel or 0)
    texture:SetAllPoints(frame)
    UI.Paint(texture, token)
    return texture
end

-- UIParent already includes the game UI scale. Keep the saved preference
-- intact so a larger viewport can restore it automatically.
function UI.FitWindow(frame)
    local scale = (tonumber(ns:GetOption("general", "windowScale")) or 90) / 100
    local width, height = UIParent:GetWidth(), UIParent:GetHeight()
    local margin = 2 * UI.space.card
    if width > margin and height > margin then
        scale = math.min(scale, (width - margin) / frame:GetWidth(), (height - margin) / frame:GetHeight())
    end
    frame:SetScale(scale)
end

-- Observe the unscaled bounds even when the report opens on its own.
function UI.WatchViewport(frame, fit)
    local viewport = CreateFrame("Frame", nil, UIParent)
    viewport:SetAllPoints(UIParent)
    viewport:SetScript("OnSizeChanged", function()
        if frame:IsShown() then fit() end
    end)
    frame.viewport = viewport
end

local rules = setmetatable({}, { __mode = "k" })
function UI.RefreshRules()
    for line, size in pairs(rules) do
        if type(size) == "function" then
            line:SetWidth(size(line:GetParent()))
        elseif size then
            line:SetHeight(size * UI.ScreenPixel(line:GetParent()))
        else
            line:SetHeight(UI.Pixel(line:GetParent()))
        end
    end
end

-- Optional physical pixel count for thin rules independent of UI scale.
function UI.Line(frame, token, pixels)
    local line = frame:CreateTexture(nil, "BORDER")
    UI.Paint(line, token or "divider")
    rules[line] = pixels or false
    line:SetHeight(pixels and pixels * UI.ScreenPixel(frame) or UI.Pixel(frame))
    return line
end

function UI.RowDivider(frame, inset)
    local line = UI.Line(frame, "divider")
    inset = inset or UI.space.card
    line:SetPoint("TOPLEFT", inset, 0)
    line:SetPoint("TOPRIGHT", -inset, 0)
    return line
end

-- Form heights include the space above this rule. The following section
-- starts another formGap below it, even when validation adds extra lines.
function UI.FormDivider(frame)
    local line = UI.Line(frame, "mainDivider")
    line:SetPoint("BOTTOMLEFT")
    line:SetPoint("BOTTOMRIGHT")
    return line
end

function UI.VLine(frame, token, width)
    local line = frame:CreateTexture(nil, "BORDER")
    UI.Paint(line, token or "divider")
    rules[line] = width or UI.Pixel
    line:SetWidth(rules[line](frame))
    return line
end

-- Sets one of the window's fonts. SetFont returns false when the client
-- cannot load the file or has not loaded it yet (see below); a font string
-- without a font would raise errors on SetText, so it then gets the game's
-- font instead.
-- Fonts load lazily (as FlareUI found out): the client reads a font file
-- only when visible text asks for it; until then SetFont returns false and
-- the string keeps its old font (a new one has none, and SetText on it
-- throws). Once the file is in, the string switches by itself, but text
-- drawn before can stay blank; setting the same font again does nothing, a
-- size change and back draws it anew. So a string waits on the game's font
-- and is asked again until the client says yes, then redrawn.
local RETRY_SECONDS, RETRY_TICKS = 0.5, 120
local pending = setmetatable({}, { __mode = "k" }) -- font string -> { path, size }
local retryTicker, retryTicks
-- path -> true once the client said yes, false while strings wait (self-test)
UI.fontLoaded = {}

local function RetryFonts()
    local loaded = false
    retryTicks = retryTicks + 1
    for region, want in pairs(pending) do
        if region:SetFont(want.path, want.size, "") ~= false then
            pending[region] = nil
            loaded = true
            UI.fontLoaded[want.path] = true
            region:SetFont(want.path, want.size + 1, "")
            region:SetFont(want.path, want.size, "")
        end
    end
    if loaded then ns:Fire("FONTS_LOADED") end
    if not next(pending) or retryTicks >= RETRY_TICKS then
        retryTicker:Cancel()
        retryTicker = nil
    end
end

-- Asks again for strings still waiting, e.g. when the window opens after
-- the retries gave up (a hidden string's request loads nothing).
function UI.RetryFonts()
    if next(pending) and not retryTicker then
        retryTicks = 0
        retryTicker = C_Timer.NewTicker(RETRY_SECONDS, RetryFonts)
    end
end

local function ApplyFont(region, path, size)
    pending[region] = nil
    if region:SetFont(path, size, "") ~= false then
        UI.fontLoaded[path] = true
        return
    end
    region:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size, "")
    region:SetFont(path, size, "")
    pending[region] = { path = path, size = size }
    UI.fontLoaded[path] = UI.fontLoaded[path] or false
    UI.RetryFonts()
end

-- What each string asked UI.SetFont for, so that a skin with other fonts
-- can set them again: one shared record per size and weight, as the colours
-- keep theirs (see "Memory" in docs/window.md).
local fonted = setmetatable({}, { __mode = "k" }) -- font string -> { size, weight }
local fontRecords = {}

function UI.SetFont(region, size, weight)
    weight = weight or "regular"
    local bySize = fontRecords[size]
    if not bySize then
        bySize = {}
        fontRecords[size] = bySize
    end
    local record = bySize[weight]
    if not record then
        record = { size = size, weight = weight }
        bySize[weight] = record
    end
    fonted[region] = record
    ApplyFont(region, UI.FontPath(weight), size)
end

-- Reapply existing sizes and weights after a skin or family change.
function UI.RefreshFonts()
    for region, record in pairs(fonted) do
        ApplyFont(region, UI.FontPath(record.weight), record.size)
    end
end

-- The game's own storybook font (the one of quest titles), for headings of
-- the chronicle. Taken from the client's font object, so every language gets
-- the file that has its glyphs; without it, the window's font.
function UI.SetDisplayFont(region, size)
    fonted[region] = nil
    local source = QuestTitleFont
    local path = source and source.GetFont and source:GetFont()
    if type(path) == "string" then
        ApplyFont(region, path, size)
    else
        UI.SetFont(region, size, "semibold")
    end
end

-- One of the game's fonts, named by its font object ("ChatFontNormal",
-- "GameTooltipText"), for pictures of the game (UI/Previews/); the
-- client has them loaded from the start. Without it, the window's font.
function UI.SetGameFont(region, object, size)
    fonted[region] = nil
    local source = _G[object]
    local path = type(source) == "table" and source.GetFont and source:GetFont()
    if type(path) == "string" then
        ApplyFont(region, path, size)
    else
        UI.SetFont(region, size, "medium")
    end
end

-- weight: "regular" (default), "medium", "semibold" or "heading" (the game's
-- font). A heading in the text's colour takes the headings' ("title").
function UI.Text(parent, size, token, weight)
    local text = parent:CreateFontString(nil, "OVERLAY")
    UI.SetFont(text, size, weight)
    token = token or "text"
    UI.Ink(text, (weight == "heading" and token == "text") and "title" or token)
    text:SetJustifyH("LEFT")
    text:SetJustifyV("TOP")
    return text
end

-- Width a text would take on one line. GetStringWidth alone is the width as
-- shown, so no wider than a width set before.
function UI.TextWidth(text)
    return (text.GetUnboundedStringWidth or text.GetStringWidth)(text) or 0
end

-- Keep dense inline controls distinct from standalone icon buttons.
UI.iconSize = { inline = 14, action = 16, item = 20, boardItem = 18, boardCrest = 42 }
UI.disabledAlpha = 0.78

-- Both boards reuse one set of column offsets for the lifetime of the view.
local BOARD_COLUMNS = 3
function UI.StartBoard(offsets, width, top)
    for i = 1, BOARD_COLUMNS do offsets[i] = top end
    return (width - (BOARD_COLUMNS - 1) * UI.space.card) / BOARD_COLUMNS
end

function UI.BoardSlot(offsets, column)
    local slot = 1
    for i = 2, BOARD_COLUMNS do
        if offsets[i] < offsets[slot] then slot = i end
    end
    return slot, (slot - 1) * (column + UI.space.card), offsets[slot]
end

-- Shared by the readiness and exchange boards.
function UI.CampfireHeader(card)
    local edge = UI.Pixel(card)
    card.header = card:CreateTexture(nil, "BORDER", nil, -1)
    card.header:SetPoint("TOPLEFT", edge, -edge)
    card.header:SetPoint("TOPRIGHT", -edge, -edge)
    UI.Paint(card.header, "sheenSoft", 0.5)
    local divider = UI.Line(card, "divider")
    divider:SetPoint("TOPLEFT", card.header, "BOTTOMLEFT", -edge, 0)
    divider:SetPoint("TOPRIGHT", card.header, "BOTTOMRIGHT", edge, 0)
end

function UI.FitCampfireHeader(card, crest, textHeight, padding)
    local height = 2 * (padding or UI.space.card) + math.max(crest:GetHeight(), textHeight)
    card.header:SetHeight(height - UI.Pixel(card))
    return height
end

-- A single texture behind the cropped game icon gives it a physical pixel
-- of trim without changing its layout or tooltip hit area.
function UI.ItemIconEdge(parent, icon)
    local pixel = UI.Pixel(parent)
    local edge = parent:CreateTexture(nil, "BORDER")
    edge:SetPoint("TOPLEFT", icon, "TOPLEFT", -pixel, pixel)
    edge:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", pixel, -pixel)
    UI.Paint(edge, "controlBorder")
    return edge
end

-- The body, actions and item tooltips share a wash. Pooled exchange
-- controls may move to another card on each layout.
local function CardEnter(frame)
    local card = frame.actionCard
    card.hoverSource = frame
    card.actionWash:Fade(true)
end
local function CardLeave(frame)
    local card = frame.actionCard
    if card.hoverSource == frame then
        card.hoverSource = nil
        card.actionWash:Fade(false)
    end
end
local function CardHide(frame)
    local card = frame.actionCard
    if card == frame or card.hoverSource == frame then
        card.hoverSource = nil
        card.actionWash:Hide()
    end
end

function UI.CardFeedback(card, frame)
    frame = frame or card
    if not card.actionWash then
        card.actionWash = UI.Rect(card, "cardHover", { sublevel = 2, inset = UI.Pixel(card) })
        card.actionWash:Hide()
        card:EnableMouse(true)
    end
    if not frame.actionCard then
        frame:HookScript("OnEnter", CardEnter)
        frame:HookScript("OnLeave", CardLeave)
        frame:HookScript("OnHide", CardHide)
    elseif frame.actionCard ~= card and frame.actionCard.hoverSource == frame then
        CardLeave(frame)
        frame.actionCard = card
        CardEnter(frame)
        return
    end
    frame.actionCard = card
end

function UI.Icon(parent, media, size, token, layer)
    local icon = parent:CreateTexture(nil, layer or "ARTWORK")
    icon:SetTexture(UI.media[media])
    icon:SetSize(size, size)
    if token then
        UI.Tint(icon, token)
    end
    return icon
end

-- Anchors and popup sizes share the owner's local coordinates.
local function Space(owner, frame)
    local scale = owner:GetEffectiveScale() / UIParent:GetEffectiveScale()
    frame:SetScale(scale)
    local _, y = owner:GetCenter()
    local height = UIParent:GetHeight() / scale
    if ns.IsSecret(y) or not y then y = height / 2 end
    local inset = owner:GetHeight() / 2 + 12
    return height - y - inset, y - inset, UIParent:GetWidth() / scale - 16
end

local TIP_PAD_X, TIP_PAD_Y, TIP_LINE_GAP = UI.space.card, UI.space.action, UI.space.text
local tip, pending, timer
local function CancelTip()
    if timer then timer:Cancel() end
    pending, timer = nil, nil
end

local function Tip()
    if not tip then
        tip = CreateFrame("Frame", nil, UIParent)
        tip:SetFrameStrata("TOOLTIP")
        tip:SetClampedToScreen(true)
        UI.Shadow(tip, 10, 3)
        UI.Surface(tip, "card", { border = "accentEdge", tooltip = true })
        tip.text = UI.Text(tip, UI.fontSize.body, "text", "medium")
        tip.text:SetPoint("TOPLEFT", TIP_PAD_X, -TIP_PAD_Y)
        tip.note = UI.Text(tip, UI.fontSize.body, "textDim")
        tip.note:SetSpacing(2)
        tip.text:SetSpacing(2)
        tip.note:SetPoint("TOPLEFT", tip.text, "BOTTOMLEFT", 0, -TIP_LINE_GAP)
        tip:Hide()
        UI.tip = tip -- (for the tests)
    end
    return tip
end

local function DisplayTip(button, title, note)
    local frame = Tip()
    frame.owner = button
    local above, below, room = Space(button, frame)
    local limit = math.max(40, math.min(294, room - TIP_PAD_X * 2))
    frame.text:SetText(title)
    UI.Ink(frame.text, note and "accent" or "text")
    local width = math.ceil(UI.TextWidth(frame.text)) + 1
    frame.note:SetShown(note ~= nil)
    if note then
        frame.note:SetText(note)
        width = math.max(width, math.ceil(UI.TextWidth(frame.note)) + 1)
    end
    width = math.min(limit, width)
    frame.text:SetWidth(width)
    frame.note:SetWidth(width)
    local height = frame.text:GetStringHeight() + TIP_PAD_Y * 2
    if note then height = height + TIP_LINE_GAP + frame.note:GetStringHeight() end
    frame:SetSize(width + TIP_PAD_X * 2, math.ceil(height))
    frame:ClearAllPoints()
    if height > above and below > above then
        frame:SetPoint("TOP", button, "BOTTOM", 0, -6)
    else
        frame:SetPoint("BOTTOM", button, "TOP", 0, 6)
    end
    frame:Show()
end

-- Keep icon names instant. Only explanatory and overflow text waits.
local function ShowTip(button, note, title, delay)
    title = title or button.tip
    if ns.IsSecret(title) or not title or ns.IsSecret(note) then return end
    CancelTip()
    if tip and tip.owner == button then
        DisplayTip(button, title, note)
        return
    end
    if tip then
        tip.owner = nil
        tip:Hide()
    end
    if note or delay then
        pending = button
        timer = C_Timer.NewTimer(0.18, function()
            pending, timer = nil, nil
            if button:IsVisible() then DisplayTip(button, title, note) end
        end)
    else
        DisplayTip(button, title)
    end
end

local function HideHelp(button)
    if pending == button then CancelTip() end
    if tip and tip.owner == button then
        tip.owner = nil
        tip:Hide()
    end
end

local function HideTip(button)
    HideHelp(button)
    if GameTooltip.IsOwned and GameTooltip:IsOwned(button) then
        GameTooltip:Hide()
    end
end

-- Shared by buttons that manage their own tooltips.
UI.ShowTip, UI.HideTip = ShowTip, HideTip

function UI.ClearTip()
    CancelTip()
    if tip and tip.owner then HideTip(tip.owner) end
end

-- Check actual font metrics only on hover, including after a locale switch.
function UI.OverflowTip(owner, ...)
    local labels = { ... }
    local function Check(self)
        if self.tip or pending == self or (tip and tip.owner == self) then return end
        local title, note
        for _, label in ipairs(labels) do
            if label:IsVisible() and label:IsTruncated() then
                local text = label:GetText()
                if ns.IsSecret(text) then return end
                if not title then
                    title = text
                else
                    note = note and (note .. "\n" .. text) or text
                end
            end
        end
        if title then ShowTip(self, note, title, true) end
    end
    owner:HookScript("OnEnter", Check)
    owner:HookScript("OnLeave", HideHelp)
    owner:HookScript("OnHide", HideHelp)
    return Check -- Recheck after an in-place layout change under the pointer.
end

---------------------------------------------------------------------------
-- Button. variant: "primary" (accent), "secondary" (outlined) or "ghost"
-- (no ground until hovered). Optional icon in front of the label.
-- button:SetIconOnly(size) makes it a square with the icon alone; the label
-- then names it in a tooltip under the mouse.
---------------------------------------------------------------------------

local ICON_SPACE = UI.iconSize.inline + UI.iconGap

-- Hover and press are temporary. Keep the owner's choice intact, including
-- when the button is hidden or disabled before mouse-up.
function UI.ControlFeedback(button, wash, ground)
    local token, alpha = wash.token, wash.alpha
    local function Refresh(self, over, down)
        local surface = ground or self.ground
        if surface and surface.opts and (surface.opts.hovered or false) ~= over then
            local opts = surface.opts
            opts.hovered = over
            surface:Set(surface.state)
            if opts.danger and not opts.confirming then
                local token = over and "danger" or opts.restInk
                if opts.dangerLabel then UI.Ink(opts.dangerLabel, token) end
                if opts.dangerIcon then UI.Tint(opts.dangerIcon, token) end
            end
        end
        if down then
            wash:SetColor("pressed")
            wash:Show()
        elseif wash.token == "pressed" then
            wash:SetColor(token, alpha)
        end
    end
    function button:ResetFeedback()
        Refresh(self, false, false)
        if wash.level ~= 0 then wash:Hide() end
    end
    button:HookScript("OnEnter", function(self)
        if not self.disabled and not self.loading then Refresh(self, true, false) end
    end)
    button:HookScript("OnLeave", function(self) Refresh(self, false, false) end)
    button:HookScript("OnMouseDown", function(self)
        if not self.disabled and not self.loading then Refresh(self, true, true) end
    end)
    button:HookScript("OnMouseUp", function(self)
        local over = self:IsMouseOver() and not self.disabled and not self.loading
        Refresh(self, over, false)
        wash:SetShown(over)
    end)
    button:HookScript("OnHide", button.ResetFeedback)
end

function UI.Button(parent, onClick, variant, icon)
    variant = variant or "secondary"
    local button = CreateFrame("Button", nil, parent)
    button:SetHeight(UI.controlHeight)
    button.variant = variant

    local ground
    if variant == "primary" or variant == "secondary" then
        ground = UI.Surface(button, "control", { primary = variant == "primary", button = true })
    end
    local hover = UI.Rect(button, variant == "primary" and "knob" or "hover", { layer = "ARTWORK" })
    hover:SetColor(variant == "primary" and "knob" or "hover", variant == "primary" and 0.08 or 1)
    hover:Hide()

    local textToken = variant == "primary" and "primaryInk" or (variant == "ghost" and "textDim" or "secondaryInk")
    local label = UI.Text(button, UI.fontSize.control, textToken, "medium")
    label:SetJustifyV("MIDDLE")
    button.label = label

    if icon then
        button.icon = UI.Icon(button, icon, UI.iconSize.inline, textToken)
    end

    local pushed = 0
    local function Layout()
        local labelWidth = label:GetStringWidth()
        local iconWidth = button.icon and ICON_SPACE or 0
        local width = labelWidth + iconWidth
        if button.iconOnly then
            button.icon:ClearAllPoints()
            button.icon:SetPoint("CENTER", 0, -pushed)
        elseif button.icon then
            button.icon:ClearAllPoints()
            if button.alignLeft then
                button.icon:SetPoint("LEFT", button, "LEFT", 0, -pushed)
            else
                button.icon:SetPoint("LEFT", button, "CENTER", -width / 2, -pushed)
            end
            label:ClearAllPoints()
            label:SetPoint("LEFT", button.icon, "RIGHT", UI.iconGap, 0)
        else
            label:ClearAllPoints()
            label:SetPoint("CENTER", 0, -pushed)
        end
    end

    -- button.padding: room left and right of the label together, for a
    -- larger button than the usual.
    function button:SetLabel(text)
        label:SetText(text)
        local padding = self.padding or (variant == "ghost" and 20 or UI.space.card * 2)
        local minimum = variant == "ghost" and 0 or 84
        local width = math.max(minimum, label:GetStringWidth() + (self.icon and ICON_SPACE or 0) + padding)
        if self.iconOnly then
            width, self.tip = self.iconOnly, text
        end
        self:SetWidth(width)
        Layout()
    end

    -- A square of `size` with the icon alone (the button needs one; iconSize
    -- 16 unless given); call it before SetLabel, which then names the button
    -- in its tooltip.
    function button:SetIconOnly(size, iconSize)
        self.iconOnly = size
        self:SetSize(size, size)
        iconSize = iconSize or UI.iconSize.action
        self.icon:SetSize(iconSize, iconSize)
        label:Hide()
    end

    -- Colour of label and icon, e.g. "danger" while asking for confirmation.
    function button:SetTone(token, confirming)
        token = token or textToken
        if ground then
            local opts = ground.opts
            local danger = token == "danger"
            if opts.danger ~= danger or opts.confirming ~= confirming then
                opts.danger, opts.confirming = danger, confirming
                if danger then
                    opts.dangerLabel, opts.dangerIcon, opts.restInk = label, self.icon, textToken
                end
                ground:Set(ground.state)
            end
            if danger and not confirming and not opts.hovered then token = textToken end
        end
        UI.Ink(label, token)
        if self.icon then
            UI.Tint(self.icon, token)
        end
    end

    -- A disabled button still explains why the action is unavailable.
    function button:SetDisabled(disabled, reason)
        disabled = disabled and true or false
        self.disabled = disabled
        local nextReason = disabled and reason or nil
        if self.reason ~= nextReason and (pending == self or (tip and tip.owner == self)) then HideTip(self) end
        self.reason = nextReason
        self:SetAlpha(disabled and UI.disabledAlpha or 1)
        if disabled then
            self:ResetFeedback()
            pushed = 0
            Layout()
        end
    end

    button:SetScript("OnEnter", function(self)
        if not self.disabled then
            hover:Fade(true)
        end
        ShowTip(self, self.reason, self.tip or (self.reason and label:GetText()))
    end)
    button:SetScript("OnLeave", function(self)
        hover:Fade(false)
        HideTip(self)
    end)
    -- A click that hides it (forget, a page change) takes its tooltip along.
    button:HookScript("OnHide", HideTip)
    button:SetScript("OnMouseDown", function(self)
        if not self.disabled then
            pushed = 1
            Layout()
        end
    end)
    button:SetScript("OnMouseUp", function()
        pushed = 0
        Layout()
    end)
    button:SetScript("OnClick", function(self, ...)
        if not self.disabled then
            onClick(self, ...)
        end
    end)
    button.ground = ground
    UI.ControlFeedback(button, hover, ground)
    button:HookScript("OnHide", function()
        if pushed ~= 0 then
            pushed = 0
            Layout()
        end
    end)
    return button
end

-- Small square button showing one of the media icons; button.tip names it in
-- a tooltip under the mouse. Framed like the other action buttons; bare (no
-- frame) only inside a field, such as the search's clear. kind: the
-- surface it stands on, "control" unless given.
function UI.IconButton(parent, media, onClick, size, bare, kind, danger)
    size = size or UI.controlHeight
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(size, size)
    if not bare then
        button.ground = UI.Surface(button, kind or "control", { danger = danger })
    end
    local hover = UI.Rect(button, "hover", { layer = "BORDER" })
    hover:Hide()
    local icon = UI.Icon(button, media, bare and UI.iconSize.inline or UI.iconSize.action, "textMuted")
    icon:SetPoint("CENTER")
    button.icon = icon
    if danger and button.ground then
        local opts = button.ground.opts
        opts.dangerIcon, opts.restInk = icon, "textMuted"
    end
    button:SetScript("OnEnter", function(self)
        hover:Fade(true)
        if not danger then UI.Tint(icon, "text") end
        if self.tipKey then self.tip = ns.L[self.tipKey] end
        ShowTip(self)
    end)
    button:SetScript("OnLeave", function(self)
        hover:Fade(false)
        UI.Tint(icon, "textMuted")
        HideTip(self)
    end)
    button:HookScript("OnHide", HideTip)
    button:SetScript("OnClick", onClick)
    UI.ControlFeedback(button, hover, button.ground)
    return button
end

-- The close button at a window's top right: `size` square, x and y from the
-- parent's top right corner. The skin places it (UI.PlaceClose), so a skin
-- may set it in its own frame's corner. above: levels over the parent (1).
function UI.CloseButton(parent, onClick, size, x, y, above)
    local button = UI.IconButton(parent, "close", onClick, size, true)
    button.ground = UI.Surface(button, "close", { size = size, x = x, y = y, above = above })
    return button
end

-- A close button `size` square, x and y from its parent's top right corner,
-- `above` levels over the parent.
function UI.PlaceClose(button, size, x, y, above)
    local parent = button:GetParent()
    button:SetSize(size, size)
    button:ClearAllPoints()
    button:SetPoint("TOPRIGHT", parent, "TOPRIGHT", x, y)
    button:SetFrameLevel(parent:GetFrameLevel() + above)
end

---------------------------------------------------------------------------
-- Toggle: a 34x20 switch (its look is the skin's). Purely visual; the row
-- that owns it handles the click, so the whole row is the hit target.
---------------------------------------------------------------------------

function UI.Toggle(parent)
    local toggle = CreateFrame("Frame", nil, parent)
    toggle:SetSize(34, 20)
    toggle.surface = UI.Surface(toggle, "toggle")

    function toggle:Set(on, animate)
        self.on = on and true or false
        self.surface:Set(self.on and "on" or nil, animate)
    end

    return toggle
end

---------------------------------------------------------------------------
-- Colour swatches: one dot per accent; the chosen one wears a ring.
---------------------------------------------------------------------------

local SWATCH, SWATCH_GAP = 18, 10

function UI.Swatches(parent, onSelect)
    local group = CreateFrame("Frame", nil, parent)
    group:SetHeight(SWATCH + 8)
    group.dots = {}

    function group:SetValues(values, current)
        for i, value in ipairs(values) do
            local dot = self.dots[i]
            if not dot then
                dot = CreateFrame("Button", nil, self)
                dot:SetSize(SWATCH + 8, SWATCH + 8)
                dot.ring = dot:CreateTexture(nil, "ARTWORK", nil, 0)
                dot.ring:SetTexture(UI.media.circle)
                dot.ring:SetAllPoints()
                dot.gap = dot:CreateTexture(nil, "ARTWORK", nil, 1)
                dot.gap:SetTexture(UI.media.circle)
                dot.gap:SetPoint("TOPLEFT", 2, -2)
                dot.gap:SetPoint("BOTTOMRIGHT", -2, 2)
                UI.Tint(dot.gap, "card")
                dot.fill = dot:CreateTexture(nil, "ARTWORK", nil, 2)
                dot.fill:SetTexture(UI.media.circle)
                dot.fill:SetPoint("TOPLEFT", 4, -4)
                dot.fill:SetPoint("BOTTOMRIGHT", -4, 4)
                dot:SetScript("OnClick", function(d)
                    onSelect(d.value)
                end)
                dot:SetScript("OnEnter", function(d)
                    ShowTip(d, nil, ns.L["g_accent_" .. d.value])
                    if not d.selected then
                        d.ring:SetVertexColor(UI.Color("track"))
                        d.ring:Show()
                    end
                end)
                dot:SetScript("OnHide", HideHelp)
                dot:SetScript("OnLeave", function(d)
                    HideHelp(d)
                    d.ring:SetShown(d.selected)
                    d.ring:SetVertexColor(UI.AccentSwatch(d.value))
                end)
                self.dots[i] = dot
            end
            dot.value = value
            dot.selected = value == current
            dot.fill:SetVertexColor(UI.AccentSwatch(value))
            dot.ring:SetVertexColor(UI.AccentSwatch(value))
            dot.ring:SetShown(dot.selected)
            dot:ClearAllPoints()
            dot:SetPoint("LEFT", self, "LEFT", (i - 1) * (SWATCH + SWATCH_GAP), 0)
            dot:Show()
        end
        self:SetWidth(#values * (SWATCH + SWATCH_GAP) - SWATCH_GAP + 8)
    end

    return group
end

---------------------------------------------------------------------------
-- Pill: a short label on a tinted ground, e.g. whether a setting is on and
-- what its default is. Lit, it takes the accent.
---------------------------------------------------------------------------

function UI.Pill(parent, starred)
    local pill = CreateFrame("Frame", nil, parent)
    pill:SetHeight(22)
    pill.ground = UI.Rect(pill, "chip")
    pill.text = UI.Text(pill, UI.fontSize.caption, "textDim", "medium")
    local extra = starred and 16 or 0
    if starred then
        pill.star = UI.Icon(pill, "star", 12, "accent")
        pill.star:SetPoint("LEFT", 8, 0)
    end
    pill.text:SetPoint("LEFT", 8 + extra, 0)
    pill.text:SetJustifyV("MIDDLE")
    pill.text:SetWordWrap(false)

    function pill:Set(text, lit)
        self.text:SetText(text)
        self.ground:SetColor(lit and "accentSoft" or "chip")
        UI.Ink(self.text, lit and "accent" or "textDim")
        self:SetWidth(math.floor(self.text:GetStringWidth() + extra + 16.5))
    end
    return pill
end

---------------------------------------------------------------------------
-- Chip: one switch of a group of alike switches (e.g. the kinds of events
-- the live feed shows), with an icon in front. Lit while on. The owner
-- sets chip.onEnter and chip.onLeave to explain it somewhere.
---------------------------------------------------------------------------


function UI.ResetFilter(parent, action)
    local reset = UI.IconButton(parent, "reset", action, UI.controlHeight, false, "control")
    reset.tipKey = "ui_state_reset"
    return reset
end

function UI.FilterChip(chip, label, count, icon, active)
    chip.filterLabel, chip.count = label, count
    chip:Set(label .. " · " .. count, icon, active)
    return math.ceil(UI.TextWidth(chip.label)) + ICON_SPACE + UI.space.action * 2 + UI.space.text
end

function UI.Chip(parent, onClick)
    local chip = CreateFrame("Button", nil, parent)
    chip:SetHeight(UI.controlHeight)
    local pixel = UI.Pixel(chip)
    chip.card = UI.Surface(chip, "control")
    chip.lit = UI.Rect(chip, "accentSoft", { sublevel = 2, inset = pixel })
    chip.lit:Hide()
    local hover = UI.Rect(chip, "hover", { sublevel = 3 })
    hover:Hide()

    chip.icon = UI.Icon(chip, "circle", UI.iconSize.inline, "textMuted")
    chip.icon:SetPoint("LEFT", UI.space.action, 0)
    chip.label = UI.Text(chip, UI.fontSize.control, "textDim", "medium")
    chip.label:SetPoint("LEFT", chip.icon, "RIGHT", UI.iconGap, 0)
    chip.label:SetPoint("RIGHT", -UI.space.action, 0)
    chip.label:SetWordWrap(false)
    chip.label:SetJustifyV("MIDDLE")

    -- icon: a name from UI.media.
    function chip:Set(label, icon, on, disabled)
        on, disabled = on and true or false, disabled and true or false
        self.label:SetText(label)
        self.icon:SetTexture(UI.media[icon] or UI.media.circle)
        local changed = self.on ~= on
        if self.on == nil or not self:IsVisible() or disabled then
            self.lit:SetShown(on)
        elseif changed then
            self.lit:Fade(on)
        end
        self.on, self.disabled = on, disabled
        self.card:Set(on and "chosen" or nil)
        UI.Tint(self.icon, on and "accent" or "textMuted")
        UI.Ink(self.label, on and "text" or "textDim")
        self:SetAlpha(disabled and UI.disabledAlpha or 1)
        if disabled then
            self:ResetFeedback()
        end
    end

    chip:SetScript("OnEnter", function(self)
        if not self.disabled then
            hover:Fade(true)
        end
        if self.onEnter then
            self.onEnter(self)
        end
    end)
    chip:SetScript("OnLeave", function(self)
        hover:Fade(false)
        if self.onLeave then
            self.onLeave(self)
        end
    end)
    chip:SetScript("OnClick", function(self)
        if not self.disabled then
            onClick(self)
        end
    end)
    UI.ControlFeedback(chip, hover, chip.card)
    UI.OverflowTip(chip, chip.label)
    return chip
end

---------------------------------------------------------------------------
-- Dropdown: a value box plus one shared popup menu.
---------------------------------------------------------------------------

local DROPDOWN_W, MENU_ROW, MENU_PAD = 160, UI.controlHeight + 2, 5
local menu, catcher, cursor, focusedField

local function CloseMenu()
    if menu then
        menu:Hide()
    end
end
UI.CloseMenu = CloseMenu
ns:On("LOCALE_CHANGED", function()
    if menu and menu.locale ~= ns:GetLocaleCode() then CloseMenu() end
end)

-- Only visible popups may consume Escape. All other keys go to the game.
local function PopupKey(self, key)
    if not InCombatLockdown() then self:SetPropagateKeyboardInput(key ~= "ESCAPE") end
    if key == "ESCAPE" then self:Hide() end
end

function UI.PopupKeys(frame)
    if InCombatLockdown() then return end
    frame:SetPropagateKeyboardInput(true)
    frame:SetScript("OnKeyDown", PopupKey)
end

local function BuildMenu()
    -- Invisible full-screen button underneath the menu: a click anywhere
    -- else closes the menu.
    catcher = CreateFrame("Button", nil, UIParent)
    catcher:SetAllPoints(UIParent)
    catcher:SetFrameStrata("DIALOG")
    catcher:Hide()
    catcher:RegisterForClicks("AnyDown")
    catcher:SetScript("OnClick", CloseMenu)

    menu = CreateFrame("Frame", nil, UIParent)
    menu:SetFrameStrata("DIALOG")
    menu:SetFrameLevel(catcher:GetFrameLevel() + 10)
    menu:EnableMouse(true)
    menu:Hide()
    UI.Shadow(menu, 14, 3)
    UI.Surface(menu, "card", { tooltip = true })
    menu:SetClampedToScreen(true)
    menu.scroll = UI.Scroll(menu)
    menu.title = UI.Text(menu, UI.fontSize.control, "accent", "medium")
    menu.title:SetPoint("TOPLEFT", 15, -12)
    menu.rows = {}
    UI.menu, menu.catcher = menu, catcher
    menu:SetScript("OnHide", function()
        menu:SetScript("OnKeyDown", nil)
        UI.CancelTween(menu)
        menu:SetAlpha(1)
        catcher:Hide()
        if menu.owner and menu.owner ~= cursor then menu.owner:SetOpen(false) end
        menu.owner, menu.onSelect = nil, nil
        for _, row in ipairs(menu.rows) do
            HideHelp(row)
            row.value = nil
            row.hover:Hide()
        end
    end)
end

local function MenuRow(index)
    local row = menu.rows[index]
    if row then
        return row
    end
    row = CreateFrame("Button", nil, menu.scroll.content)
    row:SetHeight(MENU_ROW)
    row.divider = UI.Line(row)
    row.divider:SetPoint("TOPLEFT", 10, 4)
    row.divider:SetPoint("TOPRIGHT", -10, 4)
    row.icon = UI.Icon(row, "info", UI.iconSize.inline, "textDim")
    row.icon:SetPoint("LEFT", 10, 0)
    row.selected = UI.Rect(row, "accentSoft")
    local hover = UI.Rect(row, "hover", { sublevel = 1 })
    hover:Hide()
    row.hover = hover
    row.text = UI.Text(row, UI.fontSize.control, "text", "medium")
    row.text:SetPoint("LEFT", 10, 0)
    row.text:SetJustifyV("MIDDLE")
    row.check = UI.Icon(row, "check", UI.iconSize.inline, "accent")
    row.check:SetPoint("RIGHT", -10, 0)
    row.text:SetPoint("RIGHT", row.check, "LEFT", -8, 0)
    row.text:SetWordWrap(false)
    row:SetScript("OnEnter", function()
        hover:Fade(true)
    end)
    row:SetScript("OnLeave", function()
        hover:Fade(false)
    end)
    row:SetScript("OnClick", function(self)
        local onSelect, value = menu.onSelect, self.value
        CloseMenu()
        onSelect(value)
    end)
    UI.OverflowTip(row, row.text)
    menu.rows[index] = row
    return row
end

-- values: array of { value = ..., text = "..." }
function UI.OpenMenu(owner, values, current, onSelect, title)
    if not menu then
        BuildMenu()
    end
    if menu:IsShown() and menu.owner == owner then
        CloseMenu()
        return
    end
    CloseMenu()
    if UI.ReactionPicker then UI.ReactionPicker.Close() end
    UI.ClearTip()
    if #values == 0 then return end
    if focusedField then focusedField:ClearFocus() end
    local above, below, room = Space(owner, menu)
    local width, height, chosen = owner:GetWidth(), 0, 0
    menu.owner, menu.onSelect = owner, onSelect
    menu.locale = ns:GetLocaleCode()
    if owner ~= cursor then owner:SetOpen(true) end
    local header = title and MENU_ROW or 0
    menu.title:SetShown(title ~= nil)
    if title then
        menu.title:SetText(title)
        width = math.max(width, UI.TextWidth(menu.title) + 32)
    end
    menu.scroll:ClearAllPoints()
    menu.scroll:SetPoint("TOPLEFT", MENU_PAD, -MENU_PAD - header)
    for i, choice in ipairs(values) do
        local row = MenuRow(i)
        local selected = choice.value == current
        local divider = i > 1 and choice.separator or false
        if divider then height = height + 9 end
        row.divider:SetShown(divider)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -height)
        row:SetPoint("TOPRIGHT", 0, -height)
        if selected then chosen = height end
        height = height + MENU_ROW
        local inset = 10
        row.icon:SetShown(choice.icon ~= nil)
        if choice.icon then
            row.icon:SetTexture(UI.media[choice.icon])
            UI.Tint(row.icon, choice.danger and "danger" or selected and "accent" or "textDim")
            inset = inset + UI.iconSize.inline + UI.iconGap
        end
        row.text:ClearAllPoints()
        row.text:SetPoint("LEFT", inset, 0)
        row.text:SetPoint("RIGHT", row.check, "LEFT", -UI.iconGap, 0)
        row.value = choice.value
        row.text:SetText(choice.text)
        UI.Ink(row.text, choice.danger and "danger" or selected and "accent" or "text")
        width = math.max(width, math.ceil(UI.TextWidth(row.text)) + inset + UI.iconSize.inline + UI.iconGap + 12 + MENU_PAD * 2)
        row.selected:SetShown(selected)
        row.check:SetShown(selected)
        row.hover:Hide() -- a fade from the last time the menu was open
        row:Show()
    end
    for i = #values + 1, #menu.rows do
        menu.rows[i]:Hide()
    end
    local up = height + header + MENU_PAD * 2 > below and above > below
    local available = (up and above or below) - MENU_PAD * 2 - header
    local view = math.min(height, math.max(MENU_ROW, math.floor(available / MENU_ROW) * MENU_ROW))
    local gutter = view < height and 18 or 0
    width = math.min(room, 420, width + gutter)
    menu:ClearAllPoints()
    if up then
        menu:SetPoint("BOTTOMRIGHT", owner, "TOPRIGHT", 0, 4)
    else
        menu:SetPoint("TOPRIGHT", owner, "BOTTOMRIGHT", 0, -4)
    end
    menu:SetSize(width, view + header + MENU_PAD * 2)
    local inner = width - MENU_PAD * 2 - gutter
    menu.scroll:SetSize(inner, view)
    menu.scroll.content:SetWidth(inner)
    menu.scroll:SetContentHeight(height)
    menu.scroll:ScrollTo(chosen - math.floor(view / 2) + MENU_ROW / 2)
    UI.PopupKeys(menu)
    catcher:Show()
    menu:SetAlpha(0)
    menu:Show()
    UI.Tween(menu, 0.10, function(progress) menu:SetAlpha(progress) end)
end

-- The feed may fade while the player is still choosing a recipient.
function UI.ContextMenu(title, choices, onSelect)
    local x, y = GetCursorPosition()
    if ns.IsSecret(x) or ns.IsSecret(y) then return end
    cursor = cursor or CreateFrame("Frame", nil, UIParent)
    cursor:SetSize(DROPDOWN_W, 1)
    cursor:ClearAllPoints()
    local scale = UIParent:GetEffectiveScale()
    cursor:SetPoint("RIGHT", UIParent, "BOTTOMLEFT", x / scale, y / scale)
    UI.OpenMenu(cursor, choices, nil, onSelect, title)
end

function UI.Dropdown(parent, onCard)
    local dropdown = CreateFrame("Frame", nil, parent)
    dropdown:SetSize(DROPDOWN_W, UI.controlHeight)
    dropdown.ground = UI.Surface(dropdown, "field", { onCard = onCard })
    local over, opened
    function dropdown:SetOpen(value)
        opened = value
        self.ground:Set(opened and "focus" or over and "hover" or nil, true)
    end
    function dropdown:TrackButton(button)
        UI.OverflowTip(button, self.text)
        button:HookScript("OnEnter", function()
            over = self:IsShown() and self:GetAlpha() == 1 and not button.disabled
            self:SetOpen(opened)
        end)
        button:HookScript("OnLeave", function()
            over = false
            self:SetOpen(opened)
        end)
    end
    dropdown:SetScript("OnHide", function(self)
        over = false
        if opened then CloseMenu() end
        self:SetOpen(false)
    end)

    local chevron = UI.Icon(dropdown, "chevron", UI.iconSize.inline, "textMuted")
    chevron:SetPoint("RIGHT", -10, 0)

    local text = UI.Text(dropdown, UI.fontSize.control, "text", "medium")
    text:SetPoint("LEFT", 10, 0)
    text:SetPoint("RIGHT", chevron, "LEFT", -UI.iconGap, 0)
    text:SetWordWrap(false)
    text:SetJustifyV("MIDDLE")
    dropdown.text = text
    function dropdown:SetFiltered(active)
        UI.Ink(text, active and "accent" or "text")
        UI.Tint(chevron, active and "accent" or "textMuted")
        if active and not self.filterTint then
            self.filterTint = UI.Rect(self, "accentSoft", { inset = UI.Pixel(self), sublevel = 2 })
        end
        if self.filterTint then self.filterTint:SetShown(active and true or false) end
    end
    return dropdown
end

---------------------------------------------------------------------------
-- Text fields
---------------------------------------------------------------------------

-- The scrollable report uses the same surface as single-line fields.
function UI.StyleField(box, edit, onCard)
    local ground = UI.Surface(box, "field", { onCard = onCard })
    box.ground = ground
    local over, focused
    function box:RefreshField()
        local drop = over and self.acceptsItem and self.acceptsItem()
        local state = drop and "drop" or self.problem and "error" or focused and "focus" or over and "hover" or nil
        if state ~= ground.state then ground:Set(state, true) end
    end
    function box:TrackMouse(child)
        child:HookScript("OnEnter", function()
            over = true
            box:RefreshField()
        end)
        child:HookScript("OnLeave", function()
            over = false
            box:RefreshField()
        end)
    end
    box:TrackMouse(box)
    box:TrackMouse(edit)
    edit:HookScript("OnEditFocusGained", function()
        focusedField = edit
        focused = true
        box:RefreshField()
    end)
    edit:HookScript("OnEditFocusLost", function()
        if focusedField == edit then focusedField = nil end
        focused = false
        box:RefreshField()
    end)
    box:HookScript("OnHide", function()
        if focusedField == edit then edit:ClearFocus() end
        over, focused = false, false
        box:RefreshField()
    end)
    local function PaintText()
        edit:SetTextColor(UI.Color("text"))
    end
    PaintText()
    ns:On("THEME_CHANGED", PaintText)
end

local function Field(parent, maxLetters, leftInset, rightInset, onCard)
    local box = CreateFrame("Frame", nil, parent)
    box:SetHeight(UI.controlHeight)

    local edit = CreateFrame("EditBox", nil, box)
    edit:SetPoint("TOPLEFT", leftInset, 0)
    edit:SetPoint("BOTTOMRIGHT", -rightInset, 0)
    edit:SetAutoFocus(false)
    UI.SetFont(edit, UI.fontSize.control, "regular")
    edit:SetMaxLetters(maxLetters or 40)
    box.edit = edit

    local placeholder = UI.Text(box, UI.fontSize.control, "inputHint")
    placeholder:SetPoint("LEFT", leftInset, 0)
    placeholder:SetPoint("RIGHT", -8, 0) -- a long hint is cut off inside the field
    placeholder:SetWordWrap(false)
    placeholder:SetJustifyV("MIDDLE")
    box.placeholder = placeholder

    UI.StyleField(box, edit, onCard)
    UI.OverflowTip(edit, placeholder)
    box:SetScript("OnMouseDown", function()
        edit:SetFocus()
    end)
    return box, edit, placeholder
end

-- Never insert a colour code inside an existing colour, link or texture.
-- Lower maps the supported alphabets byte for byte, preserving source offsets.
function UI.Highlight(text, query)
    if not text or not query or query == "" or text:find("|", 1, true) then return text end
    local folded = ns.Lower(text)
    local first, last = folded:find(query, 1, true)
    if not first then return text end
    local pieces, start = {}, 1
    repeat
        pieces[#pieces + 1] = text:sub(start, first - 1)
        pieces[#pieces + 1] = UI.Colored("accent", text:sub(first, last))
        start = last + 1
        first, last = folded:find(query, start, true)
    until not first
    pieces[#pieces + 1] = text:sub(start)
    return table.concat(pieces)
end

function UI.SearchBox(parent, onChange)
    local box, edit, placeholder = Field(parent, 40, 10 + ICON_SPACE, 28)

    local icon = UI.Icon(box, "search", UI.iconSize.inline, "textMuted")
    icon:SetPoint("LEFT", 10, 0)

    -- Clears the field and ends the search; only there while there is text.
    local clear = UI.IconButton(box, "close", function()
        edit:SetText("")
        edit:ClearFocus()
    end, 22, true)
    clear:SetPoint("RIGHT", -5, 0)
    clear:Hide()
    box.clear, box.lens = clear, icon
    box:TrackMouse(clear)
    local timer, focused
    local function Paint()
        UI.Tint(icon, focused and "accent" or clear:IsShown() and "accent2" or "textMuted")
    end
    local function Stop()
        if timer then timer:Cancel() end
        timer = nil
    end
    local function Apply()
        timer = nil
        onChange(strtrim(edit:GetText() or ""))
    end
    edit:HookScript("OnEditFocusGained", function()
        focused = true
        Paint()
    end)
    edit:HookScript("OnEditFocusLost", function()
        focused = false
        Paint()
    end)
    function box:FlushSearch()
        if timer then
            Stop()
            Apply()
        end
    end
    box:HookScript("OnHide", function()
        Stop()
        focused = false
        Paint()
    end)
    clear.tipKey = "ui_state_clear"

    edit:SetScript("OnTextChanged", function(self, userInput)
        local text = self:GetText() or ""
        placeholder:SetShown(text == "")
        clear:SetShown(text ~= "")
        Paint()
        Stop()
        if userInput and text ~= "" then
            timer = C_Timer.NewTimer(0.08, Apply)
        else
            Apply()
        end
    end)
    edit:SetScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
    end)
    edit:SetScript("OnEnterPressed", function(self)
        box:FlushSearch()
        self:ClearFocus()
    end)
    return box
end

-- A form owns its tab order. Hidden fields and unrelated searches stay out.
function UI.FocusOrder(...)
    local fields = { ... }
    for i, box in ipairs(fields) do
        box.edit:SetScript("OnTabPressed", function()
            local shift = IsShiftKeyDown()
            local direction = not ns.IsSecret(shift) and shift and -1 or 1
            for offset = 1, #fields - 1 do
                local nextBox = fields[(i - 1 + direction * offset) % #fields + 1]
                if nextBox:IsVisible() then
                    nextBox.edit:SetFocus()
                    return
                end
            end
        end)
    end
end

function UI.ReleaseField()
    local edit = focusedField
    if edit then edit:ClearFocus() end
    return edit
end

-- Text input with a placeholder. Escape returns focus to the game.
function UI.Input(parent, maxLetters)
    local box, edit, placeholder = Field(parent, maxLetters, 10, 10)

    function box:SetError(key)
        self.problem = key
        self:RefreshField()
        if key then
            if not self.errorText then
                self.errorText = UI.Text(self, UI.fontSize.body, "danger")
                self.errorText:SetPoint("TOPLEFT", self, "BOTTOMLEFT", 0, -5)
                self.errorText:SetPoint("TOPRIGHT", self, "BOTTOMRIGHT", 0, -5)
            end
            self.errorText:SetText(ns.L[key])
            self.errorText:Show()
            return self.errorText:GetStringHeight() + 5
        end
        if self.errorText then self.errorText:Hide() end
        return 0
    end

    edit:SetScript("OnTextChanged", function(self)
        placeholder:SetShown((self:GetText() or "") == "")
    end)
    edit:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    edit:SetScript("OnEnterPressed", function()
        if box.onEnter then
            box.onEnter()
        end
    end)
    return box
end

---------------------------------------------------------------------------
-- Scroll area with a slim thumb and a wider mouse target
---------------------------------------------------------------------------

local WHEEL_STEP = 48

function UI.Scroll(parent)
    local scroll = CreateFrame("ScrollFrame", nil, parent)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(1, 1)
    scroll:SetScrollChild(content)
    scroll.content = content

    -- Keep the track in the gutter, outside the clipped scroll child.
    local track = CreateFrame("Frame", nil, parent)
    scroll.track = track
    track:SetWidth(16)
    track:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 2, 0)
    track:EnableMouse(true)
    track:RegisterForDrag("LeftButton")
    track:Hide()
    local hover = UI.Rect(track, "hover")
    hover:Hide()
    local thumb = CreateFrame("Frame", nil, track)
    thumb:SetWidth(4)
    track.thumb = UI.Surface(thumb, "scrollbar")
    local travel, offset, grab, lastY

    local function Range()
        local overflow = content:GetHeight() - scroll:GetHeight()
        -- Anchors and explicit heights can round differently at the same scale.
        if overflow <= 0 or overflow < UI.ScreenPixel(scroll) then return 0 end
        return overflow
    end

    function scroll:UpdateThumb()
        local range, view = Range(), self:GetHeight()
        if self.viewport then self.viewport:UpdateViewport(self:GetVerticalScroll(), view) end
        if range <= 0 or view <= 0 or not self:IsShown() then
            track:Hide()
            return
        end
        local length = math.min(view, math.max(24, view * view / content:GetHeight()))
        travel = view - length
        offset = travel * (self:GetVerticalScroll() / range)
        track:SetHeight(view)
        thumb:SetHeight(length)
        thumb:ClearAllPoints()
        thumb:SetPoint("TOP", track, "TOP", 0, -offset)
        track:Show()
    end

    function scroll:SetContentHeight(height)
        content:SetHeight(math.max(1, height))
        self:SetVerticalScroll(math.min(self:GetVerticalScroll(), Range()))
        self:UpdateThumb()
    end

    function scroll:ScrollTo(offset)
        self:SetVerticalScroll(math.max(0, math.min(Range(), offset)))
        self:UpdateThumb()
    end

    function scroll:ScrollToTop()
        self:ScrollTo(0)
    end

    local function CursorOffset()
        local _, center = track:GetCenter()
        local _, y = GetCursorPosition()
        if ns.IsSecret(center) or ns.IsSecret(y) or not center or not y then return end
        return center + track:GetHeight() / 2 - y / track:GetEffectiveScale()
    end
    local function Drag()
        local y = CursorOffset()
        if y and y ~= lastY and travel > 0 then
            lastY = y
            local target = math.max(0, math.min(travel, y - grab)) * Range() / travel
            if target ~= scroll:GetVerticalScroll() then scroll:ScrollTo(target) end
        end
    end
    local function Highlight(active)
        hover:SetShown(active)
        track.thumb:Set(active and "active" or nil)
    end
    local function StopDrag()
        grab, lastY = nil, nil
        track:SetScript("OnUpdate", nil)
        Highlight(track:IsVisible() and track:IsMouseOver())
    end
    track:SetScript("OnEnter", function() Highlight(true) end)
    track:SetScript("OnLeave", function() if not grab then Highlight(false) end end)
    track:SetScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" or travel <= 0 then return end
        local y = CursorOffset()
        if not y then return end
        -- Preserve the grab point on the thumb. A track click centres it there.
        local length = thumb:GetHeight()
        grab = y - offset
        if grab < 0 or grab > length then
            grab = length / 2
            Drag()
        end
    end)
    track:SetScript("OnDragStart", function()
        if grab then
            Highlight(true)
            track:SetScript("OnUpdate", Drag)
        end
    end)
    track:SetScript("OnDragStop", StopDrag)
    track:SetScript("OnMouseUp", function(_, button)
        if button == "LeftButton" then StopDrag() end
    end)
    track:SetScript("OnHide", StopDrag)
    local function Wheel(_, delta)
        scroll:ScrollTo(scroll:GetVerticalScroll() - delta * WHEEL_STEP)
    end
    track:EnableMouseWheel(true)
    track:SetScript("OnMouseWheel", Wheel)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", Wheel)
    scroll:SetScript("OnHide", function() track:Hide() end)
    scroll:SetScript("OnShow", scroll.UpdateThumb)
    scroll:SetScript("OnSizeChanged", function(self, width)
        content:SetWidth(width)
        self:ScrollTo(self:GetVerticalScroll())
    end)
    return scroll
end
