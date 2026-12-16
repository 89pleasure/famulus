-- The splash frame: what the welcome page (UI/Window/Welcome.lua) and the
-- news page (UI/Window/NewsPage.lua) share, so both keep one look. A page that
-- lies over the whole window, sidebar and content, only its close above it, on a
-- ground of its own with sparks; a column at the left (logo, eyebrow, title,
-- lede, rows), a picture at the right (the settings' pictures, UI/Previews/),
-- buttons at the foot below a line. Nothing here knows a feature.

local _, ns = ...
local UI = ns.UI

local Splash = {}
UI.Splash = Splash

Splash.LOGO = 36 -- the column's logo, beside its eyebrow
Splash.SIDE = 48 -- room left and right of the column and the picture
Splash.TEXT_W = 440 -- the column
Splash.STAGE_GAP, Splash.STAGE_H = 40, 340 -- the picture right of it
Splash.START_TOP, Splash.STEP_TOP = 76, 100 -- where column and picture begin
Splash.FOOT_H, Splash.FOOT_BUTTON = 76, 40 -- the row of buttons at the foot

local LOGO, SIDE, TEXT_W = Splash.LOGO, Splash.SIDE, Splash.TEXT_W
local ROW_PAD, BADGE = UI.space.card, 30 -- a row of the column
local ROW_TEXT = ROW_PAD + BADGE + UI.space.card -- where a row's text begins

-- Builds the page over `window`, hidden. size: { width, height } of the
-- window. The page has its sparks (page.embers, to play while it is shown),
-- its picture (page.stage, placed by page:PlaceStage(top)) and the line
-- above its foot (page.foot).
function Splash.Build(window, size)
    local pixel = UI.Pixel(window)
    local width = size.width - pixel * 2
    local height = size.height - pixel * 2

    local page = CreateFrame("Frame", nil, window)
    page:SetPoint("TOPLEFT", window, "TOPLEFT", pixel, -pixel)
    page:SetSize(width, height)
    page.width, page.height = width, height
    -- Above everything the window holds but its close button.
    page:SetFrameLevel(window:GetFrameLevel() + 100)
    page:EnableMouse(true)
    page:EnableMouseWheel(true)
    page:SetScript("OnMouseWheel", function() end)
    -- Dragging it moves the window, as dragging the window does.
    page:RegisterForDrag("LeftButton")
    page:SetScript("OnDragStart", function()
        window:StartMoving()
    end)
    page:SetScript("OnDragStop", function()
        local stop = window:GetScript("OnDragStop")
        if stop then
            stop(window)
        else
            window:StopMovingOrSizing()
        end
    end)
    page:Hide()

    -- The window's ground: darker
    -- towards the bottom, a glow behind the logo and sparks rising through it
    -- all. The window's grain lies over the page.
    UI.Rect(page, "window")
    local dusk = page:CreateTexture(nil, "BACKGROUND", nil, 3)
    dusk:SetPoint("TOPLEFT", page, "TOPLEFT", 3, -math.floor(size.height * 0.45))
    dusk:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -3, 3)
    UI.Shade(dusk, "VERTICAL", "clear", "dusk")
    page.embers = UI.Embers(page, 16, 0, width, height, 37)

    -- The picture at the right; it shows what a feature does, before it is on.
    local stage = UI.Previews.Stage(page, width - SIDE * 2 - TEXT_W - Splash.STAGE_GAP, Splash.STAGE_H)
    stage.lit = true
    page.stage = stage
    function page:PlaceStage(top)
        stage:ClearAllPoints()
        stage:SetPoint("TOPLEFT", page, "TOPLEFT", SIDE + TEXT_W + Splash.STAGE_GAP, -top)
    end

    -- The line above the buttons at the foot.
    local foot = UI.Line(page, "divider")
    foot:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 0, Splash.FOOT_H)
    foot:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, Splash.FOOT_H)
    page.foot = foot
    return page
end

-- The column's head: the logo with its glow, the eyebrow beside it, the
-- title and the lede below.
function Splash.Head(parent)
    local head = {}
    local logo = parent:CreateTexture(nil, "ARTWORK")
    logo:SetTexture(UI.media.logo)
    logo:SetSize(LOGO, LOGO)
    logo:SetPoint("TOPLEFT", SIDE, -Splash.START_TOP)
    UI.Halo(parent, logo, LOGO * 3.4, "accentHaze")
    head.logo = logo
    head.eyebrow = UI.Text(parent, UI.fontSize.body, "accent", "medium")
    head.eyebrow:SetPoint("LEFT", logo, "RIGHT", 12, 0)
    head.title = UI.Text(parent, UI.fontSize.splash, "text", "heading")
    head.title:SetPoint("TOPLEFT", logo, "BOTTOMLEFT", 0, -16)
    head.title:SetWidth(TEXT_W)
    head.title:SetJustifyH("LEFT")
    head.lede = UI.Text(parent, UI.fontSize.body, "textDim")
    head.lede:SetPoint("TOPLEFT", head.title, "BOTTOMLEFT", 0, -UI.space.action)
    head.lede:SetWidth(TEXT_W)
    head.lede:SetJustifyH("LEFT")
    head.lede:SetSpacing(4)
    return head
end

-- A row of the column, as an entry of a settings tab: the chosen one lies on
-- a card with the accent mark at its left (Splash.Choose). A click chooses
-- it; with hover, pointing at it does too.
function Splash.Row(parent, choose, hover)
    local row = CreateFrame("Button", nil, parent)
    row:SetWidth(TEXT_W)
    row.ground = UI.Surface(row, "panel")
    row.divider = UI.RowDivider(row, ROW_PAD)
    row.mark = row:CreateTexture(nil, "BORDER")
    row.mark:SetPoint("TOPLEFT", 0, -ROW_PAD)
    row.mark:SetPoint("BOTTOMLEFT", 0, ROW_PAD)
    row.mark:SetWidth(2)
    UI.Paint(row.mark, "accent")

    local badge = CreateFrame("Frame", nil, row)
    badge:SetSize(BADGE, BADGE)
    badge:SetPoint("TOPLEFT", ROW_PAD, -ROW_PAD)
    row.badge = UI.Rect(badge, "control")
    row.icon = UI.Icon(badge, "flag", UI.iconSize.action, "textMuted")
    row.icon:SetPoint("CENTER")
    row.pill = UI.Pill(row)
    row.pill:SetPoint("TOPRIGHT", -ROW_PAD, -ROW_PAD)

    row.name = UI.Text(row, UI.fontSize.cardTitle, "text", "medium")
    row.name:SetPoint("TOPLEFT", ROW_TEXT, -ROW_PAD - 2)
    row.line = UI.Text(row, UI.fontSize.body, "textDim")
    row.line:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -4)
    row.line:SetWidth(TEXT_W - ROW_TEXT - ROW_PAD)
    row.line:SetSpacing(3)
    if hover then
        row:SetScript("OnEnter", choose)
    end
    row:SetScript("OnClick", choose)
    return row
end

-- Fills a row and sets its height. spec: { icon, name, line (nil: none),
-- lit (badge and icon on the accent), pill (a text, or nil: none) }.
function Splash.FillRow(row, spec)
    local lit = spec.lit
    row.badge:SetColor(lit and "accentSoft" or "control")
    row.icon:SetTexture(UI.media[spec.icon])
    UI.Tint(row.icon, lit and "accent" or "textMuted")
    row.pill:SetShown(spec.pill ~= nil)
    if spec.pill then
        row.pill:Set(spec.pill, true)
    end
    -- Name and line both end before the pill, so neither runs under it.
    local textWidth = TEXT_W - ROW_TEXT - ROW_PAD - (spec.pill and row.pill:GetWidth() + 8 or 0)
    row.name:SetWidth(textWidth)
    row.line:SetWidth(textWidth)
    row.name:SetText(spec.name)
    row.line:SetShown(spec.line ~= nil)
    row.line:SetText(spec.line or "")
    local height = ROW_PAD + 2 + row.name:GetStringHeight() + (spec.line and 4 + row.line:GetStringHeight() or 0) + ROW_PAD
    row:SetHeight(math.max(height, ROW_PAD * 2 + BADGE))
    return row:GetHeight()
end

-- Tint only the chosen row.
function Splash.Choose(rows, index)
    for number, row in ipairs(rows) do
        local chosen = number == index
        row.ground:Set(chosen and "chosen" or "none")
        row.divider:SetShown(number > 1)
        row.mark:SetShown(chosen)
    end
end

function Splash.FootButton(parent, onClick, variant, padding)
    local button = UI.Button(parent, onClick, variant)
    button:SetHeight(Splash.FOOT_BUTTON)
    button.padding = padding
    return button
end
