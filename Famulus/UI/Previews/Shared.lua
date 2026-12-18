-- Drawing helpers and components used by more than one preview area.

local _, ns = ...
local UI = ns.UI
local TextWidth = UI.TextWidth

local Shared = {
    PAD = 12, -- room inside the picture for what is made smaller to fit
    FAINT = 0.38, -- what is switched off
}
UI.Previews.Shared = Shared

function Shared.Samples()
    return ns.ChronicleService
end

-- Whether the scene shows the feature as running: it does, or the stage is
-- lit (the welcome page shows what a feature would do before it is on).
function Shared.On(scene, id)
    return scene.lit or ns.features[id].enabled
end

-- A round spot centred on a point of the scene, measured from its top
-- left: a disc (circle.tga) or a soft glow (shadow.tga).
function Shared.Spot(scene, media, token, size, x, y, sublevel)
    local spot = scene:CreateTexture(nil, "BACKGROUND", nil, sublevel)
    spot:SetTexture(UI.media[media])
    spot:SetSize(size, size)
    spot:SetPoint("CENTER", scene, "TOPLEFT", x, -y)
    UI.Tint(spot, token)
    return spot
end

-- Own little generator, as for the sparks: the stars stand in the same
-- places every time.
local function Random(seed)
    local state = seed
    return function()
        state = (state * 16807) % 2147483647
        return state / 2147483647
    end
end

local STARS, STAR_SEED, TWINKLE = 46, 4111, 5
-- The moons stand beside the feed's cards, which take the middle at the top.
local MOON = { x = -62, y = 62, r = 26 } -- x from the right edge
local SMALL_MOON = { x = 58, y = 32, r = 5 } -- x from the left edge

-- The night sky of the website (website/scene.js): a sky that lightens
-- towards the horizon, stars, some of which twinkle, and Azeroth's two
-- moons, a large one lit from the top left in a wide glow and a small blue
-- one.
function Shared.World(scene, width, height)
    local sky = UI.Card(scene, "skyTop", "previewEdge").fill
    sky:SetGradient("VERTICAL", "skyTop", "skyLow")

    local random = Random(STAR_SEED)
    for _ = 1, STARS do
        -- More of them high up, as on the website.
        local x = 8 + random() * (width - 16)
        local y = 8 + random() ^ 1.5 * (height * 0.8)
        local star = Shared.Spot(scene, "circle", "star", 1 + random() * random() * 2, x, y, 1)
        UI.SetLevel(star, 0.15 + random() * 0.6)
        if random() < 0.2 then
            -- Fades almost out and back, each in its own rhythm.
            local group = star:CreateAnimationGroup()
            group:SetLooping("REPEAT")
            for order, ends in ipairs({ { 1, 0.15 }, { 0.15, 1 } }) do
                local fade = group:CreateAnimation("Alpha")
                fade:SetFromAlpha(ends[1])
                fade:SetToAlpha(ends[2])
                fade:SetDuration(TWINKLE / 2 + random() * 2)
                fade:SetSmoothing("IN_OUT")
                fade:SetOrder(order)
            end
            scene.animations[#scene.animations + 1] = group
        end
    end

    local mx, my, r = width + MOON.x, MOON.y, MOON.r
    Shared.Spot(scene, "shadow", "moonHalo", r * 6.4, mx, my, 2)
    Shared.Spot(scene, "shadow", "moonGlow", r * 3.2, mx, my, 2)
    local sx, sy, sr = SMALL_MOON.x, SMALL_MOON.y, SMALL_MOON.r
    Shared.Spot(scene, "shadow", "moonBlueHalo", sr * 5.2, sx, sy, 2)
    Shared.Spot(scene, "circle", "moonBlue", sr * 2, sx, sy, 3)
    -- The large moon: its rim, brighter towards the top left, a white core.
    Shared.Spot(scene, "circle", "moonRim", r * 2, mx, my, 4)
    Shared.Spot(scene, "shadow", "moonMid", r * 1.5, mx - r * 0.18, my - r * 0.2, 5)
    Shared.Spot(scene, "shadow", "moonCore", r * 0.9, mx - r * 0.24, my - r * 0.26, 6)
end

-- The window's own ground, for scenes of the window: a little darker
-- towards the bottom, with its hairline.
function Shared.Ground(scene)
    local ground = UI.Card(scene, "window", "previewEdge")
    ground.fill:SetGradient("VERTICAL", "window", "sidebar")
end

-- Lays `holder` (width x height in its own units) into the scene: smaller
-- if it must, never larger, in the middle.
function Shared.Fit(scene, holder, width, height)
    local scale = math.min(1, (scene.width - 2 * Shared.PAD) / width, (scene.height - 2 * Shared.PAD) / height)
    holder:SetScale(scale)
    holder:SetSize(width, height)
    holder:ClearAllPoints()
    holder:SetPoint("CENTER", scene, "CENTER")
    return scale
end

-- A short line on a dark pill: what the picture shows right now.
function Shared.Caption(scene)
    local caption = CreateFrame("Frame", nil, scene)
    caption:SetHeight(22)
    caption:SetFrameLevel(scene:GetFrameLevel() + 6)
    caption.ground = UI.Rect(caption, "sceneCaption")
    caption.text = UI.Text(caption, UI.fontSize.caption, "textDim", "medium")
    caption.text:SetPoint("CENTER")
    caption.text:SetJustifyV("MIDDLE")
    caption.text:SetWordWrap(false)
    function caption:Set(text)
        self:SetShown(text ~= nil)
        self.text:SetText(text or "")
        self:SetWidth(math.floor(TextWidth(self.text) + 20.5))
    end
    return caption
end

-- A fine frame around a piece of text: what the setting changes.
function Shared.Outline(parent, token)
    local outline = CreateFrame("Frame", nil, parent)
    token = token or "accent"
    local top, bottom = UI.Line(outline, token), UI.Line(outline, token)
    local left, right = UI.VLine(outline, token), UI.VLine(outline, token)
    top:SetPoint("TOPLEFT")
    top:SetPoint("TOPRIGHT")
    bottom:SetPoint("BOTTOMLEFT")
    bottom:SetPoint("BOTTOMRIGHT")
    left:SetPoint("TOPLEFT")
    left:SetPoint("BOTTOMLEFT")
    right:SetPoint("TOPRIGHT")
    right:SetPoint("BOTTOMRIGHT")
    return outline
end

function Shared.Frame(outline, from, to, x, y)
    outline:ClearAllPoints()
    outline:SetPoint("TOPLEFT", from, "TOPLEFT", -(x or 3), y or 2)
    outline:SetPoint("BOTTOMRIGHT", to or from, "BOTTOMRIGHT", x or 3, -(y or 2))
end

-- A panel of the game or the window: a ground with a hairline.
function Shared.Panel(parent, fill, border)
    local panel = CreateFrame("Frame", nil, parent)
    panel.shape = UI.Card(panel, fill, border)
    return panel
end

-- A line of text in one of the game's fonts.
function Shared.GameText(parent, object, size, token)
    local text = parent:CreateFontString(nil, "OVERLAY")
    UI.SetGameFont(text, object, size)
    text:SetJustifyH("LEFT")
    text:SetJustifyV("TOP")
    text:SetWordWrap(false)
    if token then
        UI.Ink(text, token)
    end
    return text
end

function Shared.Centered(parent, size, token, weight)
    local text = UI.Text(parent, size, token, weight)
    text:SetJustifyH("CENTER")
    text:SetWordWrap(false)
    return text
end

-- A line of the game's chat: up to three texts in a row (before a name, the
-- name, after it), each in its colour; one of them or all ("mark") framed.
local CHAT_LINE, CHAT_PAD = 18, 8

function Shared.ChatBox(scene, count)
    local box = CreateFrame("Frame", nil, scene)
    box:SetPoint("BOTTOMLEFT", 20, 18)
    UI.Rect(box, "chatBox")
    box.lines = {}
    for index = 1, count do
        local line = {}
        for part = 1, 3 do
            local text = Shared.GameText(box, "ChatFontNormal", 14)
            text:SetShadowOffset(1, -1)
            text:SetShadowColor(0, 0, 0, 1)
            -- Top to top: an empty text in front (the online notice starts
            -- with the name) has no height, and its middle would pull the
            -- name up into the line above.
            if part == 1 then
                text:SetPoint("TOPLEFT", box, "TOPLEFT", 10, -(CHAT_PAD + (index - 1) * CHAT_LINE))
            else
                text:SetPoint("TOPLEFT", line[part - 1], "TOPRIGHT")
            end
            line[part] = text
        end
        line.outline = Shared.Outline(box)
        box.lines[index] = line
    end

    -- lines: { { { text, token }, ... , mark = <part> or "all" }, ... }
    function box:Set(lines)
        local widest = 0
        for index, line in ipairs(self.lines) do
            local spec = lines[index]
            local width = 0
            for part = 1, 3 do
                local piece = spec and spec[part]
                line[part]:SetShown(spec ~= nil)
                line[part]:SetText(piece and piece[1] or "")
                if piece then
                    UI.Ink(line[part], piece[2])
                end
                width = width + TextWidth(line[part])
            end
            local mark = spec and spec.mark
            line.outline:SetShown(mark ~= nil)
            if mark then
                Shared.Frame(line.outline, line[mark == "all" and 1 or mark], line[mark == "all" and #spec or mark])
            end
            widest = math.max(widest, width)
        end
        self:SetSize(math.min(scene.width - 40, math.ceil(widest) + 20), #lines * CHAT_LINE + 2 * CHAT_PAD)
    end
    return box
end

-- A line of chat from a channel: its template (with %s for the name and
-- then the message), the name, the message, its colour; mark: frame the name.
function Shared.Said(template, name, message, token, mark)
    local before, after = string.match(template, "^(.-)%%s(.*)$")
    after = after or ""
    return {
        { before or "", token },
        { name, token },
        { message and string.format(after, message) or after, token },
        mark = mark and 2 or nil,
    }
end

local FEED_TOP, FEED_GAP = 16, UI.Feed.GAP

-- How long the feed's cards stay, in seconds (the live feed's choice).
function Shared.FeedSeconds()
    local feature = ns.features.liveFeed
    return feature.SECONDS[feature:Get("duration")] or feature.SECONDS.normal
end

-- "Visible for 7 seconds", in the form the number wants.
function Shared.SecondsText()
    local seconds = Shared.FeedSeconds()
    return ns.Plural("ui_preview_feed_seconds", seconds):format(seconds)
end

-- Two of the feed's cards at the top of the night sky, and a caption.
function Shared.FeedCards(scene, width, height)
    Shared.World(scene, width, height)
    scene.cards = {}
    for index = 1, 2 do
        local card = UI.Feed.Card(scene)
        -- A picture: its buttons catch no mouse.
        card.react:EnableMouse(false)
        for _, button in ipairs(card.actionButtons) do
            button:EnableMouse(false)
        end
        -- The line along its foot that shows how long it stays runs out
        -- here again and again.
        card.barGroup:SetLooping("REPEAT")
        scene.animations[#scene.animations + 1] = card.barGroup
        scene.cards[index] = card
    end
    scene.caption = Shared.Caption(scene)
end

-- Fills the cards with up to two stories, faint if they would not come,
-- the caption below them. The older card is a slim row, as on screen; rest:
-- it rests, as one kept past its time does.
function Shared.LayFeed(scene, stories, faint, caption, rest)
    local seconds = Shared.FeedSeconds()
    local widest, stack = 0, 0
    for index, card in ipairs(scene.cards) do
        local story = stories[index]
        card:SetShown(story ~= nil)
        if story then
            UI.Feed.Fill(card, story, index > 1)
            widest = math.max(widest, card:GetWidth())
            stack = stack + card:GetHeight() + FEED_GAP
            local resting = rest and index > 1
            card:SetAlpha(faint and Shared.FAINT or 1)
            card.body:SetAlpha(resting and UI.Feed.REST or 1)
            card.bar:SetShown(not faint and not resting)
            card.barRun:SetDuration(seconds)
        end
    end
    -- Left edges in line, as on screen; the stack in the middle.
    local y = FEED_TOP
    if scene:GetParent().news or scene:GetParent().setup then
        y = math.max(Shared.PAD, math.floor((scene.height - stack + FEED_GAP) / 2))
        caption = nil
    end
    local toolbar = scene.toolbar
    if toolbar and toolbar:IsShown() then
        local height = toolbar:GetHeight() + stack
        if caption then height = height + FEED_GAP + 2 + scene.caption:GetHeight() end
        y = math.max(0, math.floor((scene.height - height) / 2))
        widest = toolbar:GetWidth()
        toolbar:ClearAllPoints()
        toolbar:SetPoint("TOP", scene, "TOP", 0, -y)
        y = y + toolbar:GetHeight() + FEED_GAP
    end
    local left = math.floor((scene.width - widest) / 2)
    for index, card in ipairs(scene.cards) do
        if stories[index] then
            card:ClearAllPoints()
            card:SetPoint("TOPLEFT", scene, "TOPLEFT", left, -y)
            y = y + card:GetHeight() + FEED_GAP
        end
    end
    scene.caption:Set(caption)
    scene.caption:ClearAllPoints()
    scene.caption:SetPoint("TOP", scene, "TOP", 0, -(y + 2))
end
