-- The picture book: how the chronicle is told. Chapters with a heading,
-- and below each a line down the middle on which its events hang, each
-- card with a small picture. Two layouts share everything but where the
-- cards and their dots stand:
--
--   local book = UI.ZigzagBook(parent, width)    -- cards alternate left and right of the line
--   local book = UI.SingleRowBook(parent, width) -- one column of cards centred on the line
--   local height = book:SetChapters(chapters, footer, onFooter)
--   book:SetLayout("singleRow") -- or "zigzag": a book that shows both keeps one set of cards
--
--   chapters = { {
--       small = "19:58 – 23:20",        -- left of the heading, or nil
--       title = "This evening",
--       sub = "Level 20 to 24  ·  5 events", -- right of the heading
--       route = { "Redridge Mountains", "Duskwood" }, -- optional: below the
--                                       -- heading, the zones in the order of time
--       content = UI.GroupHead,         -- optional: builds more below the heading, as a
--                                       -- card's content does: (part, chapter, width) -> height
--       events = { {
--           content = UI.ChronicleCard, -- builds what the card holds, see below
--           kind = "level",             -- for its picture, see PICTURES
--           weight = "low" or "medium" or "high", -- optional: the dot's size (DOTS)
--           big = true,                 -- a milestone: accent border and mark
--           line = true,                -- optional: no card, only what its content draws
--                                       -- (a light event, UI.ChronicleLine)
--           center = true,              -- optional: in the zigzag, a card of its own on
--                                       -- the line, wider, below both sides (a dungeon cleared)
--           mark = "21:00",             -- optional: a full hour across the book above
--                                       -- this story (not the chapter's first)
--           onClick = function() end,   -- optional: what a click on the card does
--           ...                       -- whatever its content reads
--       } },
--   } }
--
-- The book sets the design: chapters, the line, the dots and the cards'
-- look. What a card holds is up to each feature: story.content(part,
-- story, width) builds it into `part`, a frame of the card's width that
-- belongs to this content alone, and returns the height it needs; the card
-- grows with it. It may return the width it needs as well (the card is then
-- no wider), and how much of its height stands above the card (whose and
-- when, outside it: the card's look begins below). Use the same function for every card of one kind (not a
-- new closure per story), so that its frames are used again. Shared parts
-- of the book's look: the room inside a card's edge (UI.BookPad), and the
-- picture (UI.BookPicture and UI.SetBookPicture).
--
-- Frames are created as needed and reused; nothing runs per frame.

local _, ns = ...
local UI = ns.UI

local AXIS = 44 -- width of the column the line runs through
local GAP = 14 -- between two events
local CARD_GAP = 32 -- above and below a card (weight medium or high), more than between two lines
-- The dot on the line, by the card's weight (without one: medium, a
-- milestone high). Only what is big glows (since 2026-11-30, as the window
-- keeps its accent for what matters): a heavy event's dot in the accent with
-- its halo, three times as large; a medium one in the accent without it; a
-- light one muted.
local DOTS = { low = 5, medium = 7, high = 9 }
local function DotLook(dot, story)
    local weight = story.weight or (story.big and "high") or "medium"
    dot.glow:SetShown(weight == "high" and dot:IsShown())
    UI.Paint(dot, weight == "low" and "textMuted" or "accent")
end
local PHOTO_INSET = 2 -- an icon of the game fills its frame but for a fine line
local DOT_GAP = 34 -- between the dots of two events on the line
-- Every card is as wide as its side of the book, whatever its weight (since
-- 2026-12-06, the owner: shares by weight frayed the edges; picture, title and
-- accent tell the weight).
-- In a single column every card has one width, at most this, centred on the
-- line, which runs behind the cards; the dots sit in the gaps between them,
-- all of one size. Shares by weight would only fray the edges there.
local SINGLE_W = 400
local SINGLE_GAP = 26 -- room for a dot and its glow between two lines
local SINGLE_CARD_GAP = 44 -- the same above and below a card
local SINGLE_REACH = 14 -- how far the line fades out above the first card and below the last
-- A full hour across the book (story.mark): its time in the middle, where the
-- line breaks for it, and a faint line to each side that fades out.
local MARK_H = 16
local MARK_GAP = 20 -- above and below it
local DASH = 6 -- a dash and the gap after it, half each
-- The room between a card's edge and what it holds, the same on every card:
-- UI.BookPad. Measured from the outer edge; the frame's hairline takes a
-- pixel of it.
local PAD = 14
UI.BookPad = PAD
local HEAD_TOP, HEAD_BOTTOM = 6, 16 -- room above and below a chapter's heading
local HEAD_GAP = UI.space.panel -- between the place and the words beside it
local CHAPTER_GAP = UI.space.panel -- below a chapter's last card
local ROUTE_GAP, ROUTE_H, ROUTE_PAD = UI.space.action, 22, 9 -- the route below a heading
local ROUTE_ARROW = 10 -- the arrow between two zones of the route
local ROUTE_STEP = 6 -- between a plate and an arrow

-- Per kind: the picture's icon (none: the number) and its colours. Used by
-- the cards' contents and the live feed (UI/Feed.lua) as UI.BookPictures.
local PICTURES = {
    level = { fill = "accentDeep", border = "accentLine", ink = "accent2" },
    achievement = { icon = "star", fill = "accentDeep", border = "accentLine", ink = "accent2" },
    zone = { icon = "peaks", fill = "control", border = "controlBorder", ink = "textDim" },
    profession = { icon = "hammer", fill = "control", border = "controlBorder", ink = "textDim" },
    skill = { fill = "accentDeep", border = "accentLine", ink = "accent2" },
    pvpRank = { fill = "accentDeep", border = "accentLine", ink = "accent2" },
    -- An item or an ability may name its own picture (story.icon).
    item = { icon = "chest", fill = "accentDeep", border = "accentLine", ink = "accent2" },
    mount = { icon = "horseshoe", fill = "accentDeep", border = "accentLine", ink = "accent2" },
    ability = { icon = "sparkle", fill = "accentDeep", border = "accentLine", ink = "accent2" },
    death = { icon = "skull", fill = "deathGround", border = "deathLine", ink = "deathInk", title = "deathInk" },
    boss = { icon = "swords", fill = "bossGround", border = "bossLine", ink = "bossInk" },
    instance = { icon = "shield", fill = "bossGround", border = "bossLine", ink = "bossInk" },
    joined = { icon = "people", fill = "accentDeep", border = "accentLine", ink = "accent2" },
    milestone = { icon = "sparkle", fill = "accentDeep", border = "accentLine", ink = "accent2" },
    -- A friend's reaction, in the live feed; story.icon names it ("cheer").
    reaction = { icon = "cheer", fill = "accentDeep", border = "accentLine", ink = "accent2" },
    -- News after an update, in the live feed: the logo as its picture (Core/NewsService.lua).
    news = { fill = "accentDeep", border = "accentLine", ink = "accent2" },
    -- The story of a fellow: time together, and the bond's milestones.
    fellow = { icon = "people", fill = "control", border = "controlBorder", ink = "textDim" },
    bond = { icon = "people", fill = "accentDeep", border = "accentLine", ink = "accent2" },
}

---------------------------------------------------------------------------
-- Chapter heading
---------------------------------------------------------------------------

-- One line: when, the title in the game's book font, and what happened,
-- between two lines that fade out towards the edges; below it, if the
-- chapter has one, the route through the zones.
local function CreateHead(book)
    local head = CreateFrame("Frame", nil, book)
    head:SetWidth(book.width)
    head.width = book.width -- SetWidth sets no field of that name
    head.half = book.width / 2

    head.title = head:CreateFontString(nil, "OVERLAY")
    UI.SetDisplayFont(head.title, UI.fontSize.chapter)
    UI.Ink(head.title, "accent2")
    head.title:SetWordWrap(false)
    head.title:SetPoint("TOP", head, "TOP", 0, -HEAD_TOP)
    head.small = UI.Text(head, UI.fontSize.caption, "textMuted", "medium")
    head.small:SetWordWrap(false)
    head.small:SetJustifyV("MIDDLE")
    head.small:SetPoint("RIGHT", head.title, "LEFT", -HEAD_GAP, 0)
    head.sub = UI.Text(head, UI.fontSize.body, "textDim")
    head.sub:SetWordWrap(false)
    head.sub:SetJustifyV("MIDDLE")
    head.sub:SetPoint("LEFT", head.title, "RIGHT", HEAD_GAP, 0)

    head:EnableMouseMotion(true)
    UI.OverflowTip(head, head.title, head.small, head.sub)
    head.left = head:CreateTexture(nil, "BORDER")
    head.left:SetHeight(UI.Pixel(head))
    UI.Shade(head.left, "HORIZONTAL", "accentNone", "accentLine")
    head.right = head:CreateTexture(nil, "BORDER")
    head.right:SetHeight(UI.Pixel(head))
    UI.Shade(head.right, "HORIZONTAL", "accentLine", "accentNone")
    head.plates, head.arrows = {}, {} -- the route
    head.parts = {} -- per content builder, the frame it fills
    return head
end

-- The zones of a route as plates with arrows between them, centred in a
-- row `top` below the heading's top. Returns the row's width; hides the
-- plates and arrows it does not need.
local function LayRoute(head, names, top)
    local width = 0
    for index, name in ipairs(names) do
        local plate = head.plates[index]
        if not plate then
            plate = CreateFrame("Frame", nil, head)
            plate:SetHeight(ROUTE_H)
            UI.Card(plate, "field", "fieldBorder")
            plate.text = UI.Text(plate, UI.fontSize.caption, "textDim", "medium")
            plate.text:SetPoint("CENTER")
            plate.text:SetJustifyH("CENTER")
            plate.text:SetJustifyV("MIDDLE")
            plate.text:SetWordWrap(false)
            plate:EnableMouseMotion(true)
            UI.OverflowTip(plate, plate.text)
            head.plates[index] = plate
        end
        plate.text:SetText(name)
        local room = head.width
        if index == 2 and #names == 2 and names[1] == "…" then
            room = room - width - ROUTE_ARROW - ROUTE_STEP * 2
        end
        local label = math.max(1, math.min(math.ceil(UI.TextWidth(plate.text)), room - ROUTE_PAD * 2))
        plate.text:SetWidth(label)
        plate:SetWidth(label + ROUTE_PAD * 2)
        width = width + plate:GetWidth() + (index > 1 and ROUTE_ARROW + ROUTE_STEP * 2 or 0)
    end
    local x = math.floor((head.width - width) / 2 + 0.5)
    for index = 1, #names do
        local plate = head.plates[index]
        if index > 1 then
            local arrow = head.arrows[index]
            if not arrow then
                arrow = UI.Icon(head, "chevron", ROUTE_ARROW, "accentLine")
                arrow:SetTexCoord(0, 0, 1, 0, 0, 1, 1, 1) -- the chevron turned to point right
                head.arrows[index] = arrow
            end
            arrow:ClearAllPoints()
            arrow:SetPoint("TOPLEFT", head, "TOPLEFT", x + ROUTE_STEP, -(top + (ROUTE_H - ROUTE_ARROW) / 2))
            arrow:Show()
            x = x + ROUTE_ARROW + ROUTE_STEP * 2
        end
        plate:ClearAllPoints()
        plate:SetPoint("TOPLEFT", head, "TOPLEFT", x, -top)
        plate:Show()
        x = x + plate:GetWidth()
    end
    for index = #names + 1, #head.plates do
        head.plates[index]:Hide()
    end
    -- The arrows start at index 2, so their table has no length to count on:
    -- with the first slot empty, Lua 5.1 says 0 for two or three of them.
    for index, arrow in pairs(head.arrows) do
        if index > #names then
            arrow:Hide()
        end
    end
    return width
end

-- The route below the heading, `top` below its top; the oldest zones give
-- way to "…" where the row would be wider than the book. Returns the height
-- it takes, nothing without a route.
local function HeadRoute(head, route, top)
    local names = route or {}
    local first = 1
    local function From(index)
        local shown = {}
        if index > 1 then
            shown[1] = "…"
        end
        for each = index, #names do
            shown[#shown + 1] = names[each]
        end
        return shown
    end
    local width = LayRoute(head, From(first), top)
    while width > head.width and first < #names do
        first = first + 1
        width = LayRoute(head, From(first), top)
    end
    head.routeShown = #names > 0 and #From(first) or 0
    return #names > 0 and ROUTE_GAP + ROUTE_H or 0
end

-- A line from the edge to the words beside the place; none where there is
-- no room for it.
local function HeadLine(line, words, anchor, side, length)
    line:SetShown(length >= 16)
    line:ClearAllPoints()
    local offset = words and 12 or HEAD_GAP
    if side == "LEFT" then
        line:SetPoint("RIGHT", anchor, "LEFT", -offset, 0)
    else
        line:SetPoint("LEFT", anchor, "RIGHT", offset, 0)
    end
    line:SetWidth(math.max(1, length))
end

local function HeadSet(head, chapter)
    head.chapter = chapter
    head.title:SetText(chapter.title or "")
    head.small:SetShown(chapter.small ~= nil)
    head.small:SetText(chapter.small or "")
    head.sub:SetShown(chapter.sub ~= nil)
    head.sub:SetText(chapter.sub or "")
    local titleWidth = math.min(math.ceil(UI.TextWidth(head.title)), head.width - 2 * HEAD_GAP - 2)
    head.title:SetWidth(math.max(1, titleWidth))
    local taken = titleWidth / 2 + HEAD_GAP
    local room = math.max(1, head.half - taken)
    local left = chapter.small and math.ceil(UI.TextWidth(head.small)) + 12 or 0
    local right = chapter.sub and math.ceil(UI.TextWidth(head.sub)) + 12 or 0
    head.small:SetWidth(math.max(1, math.min(room, left - 12)))
    head.sub:SetWidth(math.max(1, math.min(room, right - 12)))
    HeadLine(head.left, chapter.small, chapter.small and head.small or head.title, "LEFT", head.half - taken - left)
    HeadLine(head.right, chapter.sub, chapter.sub and head.sub or head.title, "RIGHT", head.half - taken - right)
    local titleBottom = math.floor(HEAD_TOP + head.title:GetStringHeight() + 0.5)
    local route = HeadRoute(head, chapter.route, titleBottom + ROUTE_GAP)
    -- What the chapter adds below, built by its own function into a frame of its own.
    local build, extra = chapter.content, 0
    for builder, part in pairs(head.parts) do
        part:SetShown(builder == build)
    end
    if build then
        local part = head.parts[build]
        if not part then
            part = CreateFrame("Frame", nil, head)
            head.parts[build] = part
        end
        part:ClearAllPoints()
        part:SetPoint("TOPLEFT", head, "TOPLEFT", 0, -(titleBottom + route + ROUTE_GAP))
        part:SetWidth(head.width)
        local height = math.floor(build(part, chapter, head.width) + 0.5)
        part:SetHeight(math.max(1, height))
        part:Show()
        extra = height > 0 and ROUTE_GAP + height or 0
    end
    head.height = titleBottom + route + extra + HEAD_BOTTOM
    head:SetHeight(head.height)
end

---------------------------------------------------------------------------
-- Event
---------------------------------------------------------------------------

UI.BookPictures = PICTURES

-- A picture of the book on `part`: a frame with slightly round corners
-- for an icon of the book, an icon of the game, or a number on it; a
-- bundle's count in the corner. Sets part.picture, part.icon, part.photo,
-- part.dim, part.number, part.badge and part.badgeText.
function UI.BookPicture(part)
    local picture = CreateFrame("Frame", nil, part)
    part.picture = picture
    -- A picture that stands for an item or a spell shows the game's tooltip
    -- of it; the mouse is only caught where there is one.
    picture:SetScript("OnEnter", function(self)
        local item, spell = self.item, self.spell
        if item and GameTooltip.SetItemByID then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetItemByID(item)
            GameTooltip:Show()
        elseif spell and GameTooltip.SetSpellByID then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetSpellByID(spell)
            GameTooltip:Show()
        end
    end)
    picture:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    picture:SetScript("OnHide", function(self)
        if GameTooltip.IsOwned and GameTooltip:IsOwned(self) then
            GameTooltip:Hide()
        end
    end)
    part.pictureShape = UI.Card(picture, "control", "controlBorder")
    part.icon = picture:CreateTexture(nil, "ARTWORK")
    part.icon:SetPoint("CENTER")
    -- An icon of the game: in its own colours, its own dark border cut off.
    part.photo = picture:CreateTexture(nil, "ARTWORK")
    part.photo:SetPoint("CENTER")
    part.photo:SetTexCoord(0.1, 0.9, 0.1, 0.9)
    -- A number stands on its icon; the icon is dimmed for it.
    part.dim = picture:CreateTexture(nil, "ARTWORK", nil, 1)
    part.dim:SetAllPoints(part.photo)
    UI.Paint(part.dim, "shadow")
    part.number = picture:CreateFontString(nil, "OVERLAY")
    part.number:SetPoint("CENTER", 0, -1)
    part.number:SetJustifyH("CENTER")
    part.number:SetShadowOffset(1, -1)
    part.number:SetShadowColor(0, 0, 0, 0.9)
    -- How often a bundled event happened, in the picture's corner.
    part.badge = CreateFrame("Frame", nil, picture)
    part.badge:SetHeight(16)
    part.badge:SetPoint("BOTTOMRIGHT", -3, 3)
    part.badgeGround = UI.Rect(part.badge, "deathLine")
    part.badgeText = UI.Text(part.badge, UI.fontSize.caption, "deathInk", "medium")
    part.badgeText:SetPoint("CENTER")
    part.badgeText:SetJustifyH("CENTER")
    part.badgeText:SetJustifyV("MIDDLE")
    part.badge:Hide()
    return picture
end

-- Shows a story's picture (made by UI.BookPicture) at `size`: its game
-- icon (story.texture), else the icon of its kind or story.icon, else its
-- number (story.number, at `numberSize`); story.count in the corner;
-- story.item or story.spell for the tooltip.
function UI.SetBookPicture(part, story, size, numberSize)
    local look = PICTURES[story.kind] or PICTURES.zone
    local picture = part.picture
    picture.item, picture.spell = story.item, story.spell
    picture:SetSize(size, size)
    picture:EnableMouse(story.item ~= nil or story.spell ~= nil)
    part.pictureShape.border:SetColor(look.border)
    part.pictureShape.fill:SetColor(look.fill)
    local photo = story.texture
    local icon = not photo and look.icon and (story.icon or look.icon) or nil
    local number = not icon and story.number
    part.photo:SetShown(photo ~= nil)
    part.dim:SetShown(photo ~= nil and number ~= nil and number ~= false)
    if photo then
        part.photo:SetTexture(photo)
        part.photo:SetSize(size - PHOTO_INSET * 2, size - PHOTO_INSET * 2)
    end
    part.icon:SetShown(icon ~= nil)
    part.number:SetShown(number and true or false)
    if icon then
        part.icon:SetTexture(UI.media[icon] or UI.media[look.icon])
        part.icon:SetSize(size * 0.56, size * 0.56)
        UI.Tint(part.icon, look.ink)
    end
    if number then
        UI.SetDisplayFont(part.number, numberSize or UI.fontSize.pictureNumber)
        UI.Ink(part.number, photo and "text" or look.ink)
        part.number:SetText(tostring(number))
    end
    -- A bundle without a number counts its events in the corner.
    local counted = story.count ~= nil and not number
    part.badge:SetShown(counted)
    if counted then
        part.badgeText:SetText(tostring(story.count))
        part.badge:SetWidth(math.max(16, math.floor(part.badgeText:GetStringWidth() + 8 + 0.5)))
        part.badgeGround:SetColor(look.border)
        UI.Ink(part.badgeText, look.ink)
    end
end

local function CreateEvent(book)
    local event = CreateFrame("Frame", nil, book)
    event:SetWidth(book.width)

    -- The dot that sits on the line (the line itself belongs to the chapter).
    -- A glowing dot in the accent, like what is active elsewhere in the window.
    event.dot = UI.GlowDot(event, DOTS.medium)
    -- A short line from the dot to its card, so that with cards on both
    -- sides it is plain which dot belongs to which.
    event.tick = event:CreateTexture(nil, "BACKGROUND")
    UI.Paint(event.tick, "divider") -- neutral: the dot marks, the line only joins
    local card = CreateFrame("Frame", nil, event)
    event.card = card
    -- A story with onClick can be clicked; its card lights up under the
    -- mouse. The mouse is only caught where there is something to do.
    card:SetScript("OnEnter", function()
        local story = event.story
        if story and story.onClick then
            event.hover:Fade(true)
        end
    end)
    card:SetScript("OnLeave", function()
        event.hover:Fade(false)
    end)
    card:SetScript("OnMouseUp", function(_, button)
        local story = event.story
        if button == "LeftButton" and story and story.onClick then
            story.onClick()
        end
    end)
    -- The card is built like the card of an option in the window: the same
    -- ground, the same glow under the mouse, an accent border and a mark on
    -- the left for what stands out (there a feature that is on, here a
    -- milestone). No light on the top edge (the owner, 2026-12-06).
    event.shape = UI.Card(card, "card", "cardBorder")
    event.hover = UI.Rect(card, "hover", { inset = 4, sublevel = 2 })
    event.hover:Hide()
    -- A short mark at the top, beside the name, a little off the edge (as on
    -- the website, the owner's choice on 2026-11-30; before, it ran down the
    -- whole card but for 14 px at each end).
    event.bar = card:CreateTexture(nil, "BORDER")
    event.bar:SetPoint("TOPLEFT", 0, -6)
    event.bar:SetSize(2, 22)
    UI.Paint(event.bar, "accent")
    event.parts = {} -- per content builder, the frame it fills
    return event
end

-- The card's look (ground, border, glow, accent mark) from `top`
-- below the card's top down to its bottom; above it stands what the content
-- puts there.
local function FrameBelow(event, top)
    local card = event.card
    local pixel = UI.Pixel(card)
    local function Fit(shape, inset)
        local texture = shape.parts[1]
        texture:ClearAllPoints()
        texture:SetPoint("TOPLEFT", card, "TOPLEFT", inset, -(top + inset))
        texture:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -inset, inset)
    end
    Fit(event.shape.border, 0)
    Fit(event.shape.fill, pixel)
    Fit(event.hover, 4)
    event.bar:ClearAllPoints()
    event.bar:SetPoint("TOPLEFT", card, "TOPLEFT", 0, -(top + 6))
end

-- Fills the card `column` wide; the layout places card, dot and stroke.
-- Sets event.cardHeight.
local function EventSet(event, story, column)
    event.story = story
    local card = event.card

    -- What the card holds is the feature's: its builder fills a frame of
    -- its own, and the card is as high as that needs.
    local build = story.content
    assert(type(build) == "function", "a story of the book needs a content builder")
    local part = event.parts[build]
    if not part then
        part = CreateFrame("Frame", nil, card)
        part:SetPoint("TOPLEFT")
        event.parts[build] = part
    end
    for _, other in pairs(event.parts) do
        other:SetShown(other == part)
    end
    event.content = part
    part:SetWidth(column)
    -- A builder may say it needs less than the column: the card is then that
    -- wide; and that what it draws first stands above the card (whose and
    -- when): the card's look then begins that far down.
    local height, used, above = build(part, story, column)
    local cardHeight = math.floor(height + 0.5)
    local cardWidth = used and math.min(math.floor(used + 0.5), column) or column
    part:SetSize(cardWidth, cardHeight)

    card:SetSize(cardWidth, cardHeight)
    card:ClearAllPoints()
    FrameBelow(event, math.floor((above or 0) + 0.5))
    local big = story.big and true or false
    event.borderColor = big and "cardActive" or "cardBorder"
    event.shape.border:SetColor(event.borderColor)
    -- A line (story.line) is no card: its ground alone, without border.
    event.shape.border:SetShown(not story.line)
    card:EnableMouse(story.onClick ~= nil)
    event.hover:Hide()
    event.bar:SetShown(big)
    event.cardHeight, event.cardWidth = cardHeight, cardWidth
    event:SetHeight(cardHeight)
end

-- The book's next event frame, filled with `story` `column` wide.
local function NextEvent(book, story, column)
    book.used = book.used + 1
    local event = book.events[book.used]
    if not event then
        event = CreateEvent(book)
        book.events[book.used] = event
    end
    EventSet(event, story, column)
    return event
end

-- Puts the event `top` below the book's top (on a whole pixel); returns that.
local function PlaceEvent(book, event, top)
    top = math.floor(top + 0.5)
    event:ClearAllPoints()
    event:SetPoint("TOPLEFT", book, "TOPLEFT", 0, -top)
    event:Show()
    event.top = top
    return top
end

-- A full hour across the book, MARK_GAP below `top`; returns where what
-- follows it starts. SetChapters breaks the line at it (mark.top).
local function PlaceMark(book, text, top)
    book.marksUsed = book.marksUsed + 1
    local mark = book.marks[book.marksUsed]
    if not mark then
        mark = CreateFrame("Frame", nil, book)
        mark:SetSize(book.width, MARK_H)
        mark.text = mark:CreateFontString(nil, "OVERLAY")
        UI.SetDisplayFont(mark.text, UI.fontSize.chapterMark) -- the chapters' book font
        UI.Ink(mark.text, "accent2") -- as the chapters' titles
        mark.text:SetWordWrap(false)
        mark.text:SetPoint("CENTER")
        -- Dashed: dash.tga tiled along the line, its dashes starting at the time.
        mark.left = mark:CreateTexture(nil, "BORDER")
        mark.left:SetTexture(UI.media.dash, "REPEAT", "REPEAT", "NEAREST")
        mark.left:SetHeight(UI.Pixel(mark))
        mark.left:SetPoint("LEFT")
        UI.Shade(mark.left, "HORIZONTAL", "accentNone", "accentTrail", { textured = true })
        mark.right = mark:CreateTexture(nil, "BORDER")
        mark.right:SetTexture(UI.media.dash, "REPEAT", "REPEAT", "NEAREST")
        mark.right:SetHeight(UI.Pixel(mark))
        mark.right:SetPoint("RIGHT")
        UI.Shade(mark.right, "HORIZONTAL", "accentTrail", "accentNone", { textured = true })
        book.marks[book.marksUsed] = mark
    end
    mark.text:SetText(text)
    local reach = math.max(1, math.floor(book.width / 2 - UI.TextWidth(mark.text) / 2 - HEAD_GAP))
    mark.left:SetWidth(reach)
    mark.right:SetWidth(reach)
    local tiles = reach / DASH
    mark.left:SetTexCoord(tiles, 0, 0, 1)
    mark.right:SetTexCoord(0, tiles, 0, 1)
    mark.top = math.floor(top + MARK_GAP + 0.5)
    mark:ClearAllPoints()
    mark:SetPoint("TOPLEFT", book, "TOPLEFT", 0, -mark.top)
    mark:Show()
    return mark.top + MARK_H + MARK_GAP
end

---------------------------------------------------------------------------
-- Layouts: where a chapter's cards and their dots stand. Lay(book, events,
-- top, center) lays the stories out from `top`, the line's middle at
-- `center`, and returns where the last card ends.
---------------------------------------------------------------------------

-- The cards alternate between the two sides, and each side runs on by
-- itself: a card begins where the one above it on its side ends, so the
-- sides reach into each other. Only the dots on the line keep their
-- distance, in the order of time. Each dot sits at the height of its
-- card's middle, a stroke leads to the card.
local ZIGZAG = { gap = GAP }

-- The room a story keeps above and below: a card more than a line. Two
-- neighbours stand the larger of their two rooms apart.
local function Room(story, line, card)
    return story.weight == "low" and line or card
end

-- Where `story` starts on `side`: below the last event there (columnY, its
-- bottom), the larger room of the two apart (rooms); at the top without room.
local function Below(columnY, rooms, side, story)
    local room = rooms[side]
    return columnY[side] + (room and math.max(room, Room(story, GAP, CARD_GAP)) or 0)
end

-- A story with `center` stands alone on the line, as in one column: below
-- both sides, SINGLE_W wide, without dot and stroke; the sides start again
-- below it, on the left.
local function LayCentered(book, story, columnY, rooms)
    local column = math.min(SINGLE_W, book.width)
    local event = NextEvent(book, story, column)
    event.onLeft = nil
    event.card:SetPoint("TOPLEFT", event, "TOPLEFT", math.floor((book.width - event.cardWidth) / 2 + 0.5), 0)
    event.tick:Hide()
    UI.SetDot(event.dot, DOTS.medium, false)
    local y = PlaceEvent(book, event, math.max(Below(columnY, rooms, 1, story), Below(columnY, rooms, 2, story)))
    local bottom = y + event.cardHeight
    columnY[1], columnY[2] = bottom, bottom
    rooms[1] = Room(story, GAP, CARD_GAP)
    rooms[2] = rooms[1]
end

-- A card on its side of the line, with its dot and stroke; returns where its dot sits.
local function LaySide(book, story, onLeft, columnY, rooms, lastDot, center)
    local half = (book.width - AXIS) / 2
    local event = NextEvent(book, story, math.floor(half + 0.5))
    event.onLeft = onLeft
    local height = event.cardHeight
    if onLeft then
        event.card:SetPoint("TOPRIGHT", event, "TOPLEFT", half, 0)
    else
        event.card:SetPoint("TOPLEFT", event, "TOPRIGHT", -half, 0)
    end
    local dot = DOTS[story.weight] or story.big and DOTS.high or DOTS.medium
    UI.SetDot(event.dot, dot, true)
    DotLook(event.dot, story)
    event.dot:ClearAllPoints()
    event.dot:SetPoint("CENTER", event, "TOPLEFT", center, -height / 2)
    event.tick:SetSize(AXIS / 2 - dot / 2, UI.Pixel(event))
    event.tick:ClearAllPoints()
    event.tick:SetPoint(onLeft and "RIGHT" or "LEFT", event.dot, onLeft and "LEFT" or "RIGHT", 0, 0)
    event.tick:Show()
    local side = onLeft and 1 or 2
    local y = Below(columnY, rooms, side, story)
    if lastDot then
        y = math.max(y, lastDot + DOT_GAP - height / 2)
    end
    y = PlaceEvent(book, event, y)
    columnY[side] = y + height
    rooms[side] = Room(story, GAP, CARD_GAP)
    return y + height / 2
end

function ZIGZAG.Lay(book, stories, top, center)
    local columnY, rooms, lastDot, onLeft = { top, top }, {}, nil, false
    for position, story in ipairs(stories) do
        if story.mark and position > 1 then
            -- Both sides end above the hour and start again below it.
            local below = PlaceMark(book, story.mark, math.max(columnY[1], columnY[2]))
            columnY, rooms, lastDot = { below, below }, {}, nil
        end
        if story.center then
            LayCentered(book, story, columnY, rooms)
            lastDot, onLeft = nil, false
        else
            onLeft = not onLeft
            lastDot = LaySide(book, story, onLeft, columnY, rooms, lastDot, center)
        end
    end
    return math.max(columnY[1], columnY[2])
end

-- One column: every card one width, centred on the line, which runs
-- behind the cards and fades out above the first and below the last. The
-- dots sit in the gaps between the cards, all of one size, no stroke.
local SINGLE_ROW = { gap = SINGLE_GAP, fades = true }

function SINGLE_ROW.Lay(book, stories, top, center)
    local column = math.min(SINGLE_W, book.width)
    local y, room = top, nil
    for position, story in ipairs(stories) do
        local event = NextEvent(book, story, column)
        event.onLeft = nil -- the frame may have stood in the zigzag before (SetLayout)
        event.card:SetPoint("TOPLEFT", event, "TOPLEFT", math.floor((book.width - event.cardWidth) / 2 + 0.5), 0)
        event.tick:Hide()
        -- The dot in the middle of the gap above the card; the first has none,
        -- nor has the first below an hour.
        local marked = story.mark and position > 1
        if marked then
            y, room = PlaceMark(book, story.mark, y), nil
        end
        local mine = Room(story, SINGLE_GAP, SINGLE_CARD_GAP)
        local gap = room and math.max(room, mine) or 0
        UI.SetDot(event.dot, DOTS.low, position > 1 and not marked)
        DotLook(event.dot, story)
        event.dot:ClearAllPoints()
        event.dot:SetPoint("CENTER", event, "TOPLEFT", center, gap / 2)
        y = PlaceEvent(book, event, y + gap) + event.cardHeight
        room = mine
    end
    return y
end

local LAYOUTS = { zigzag = ZIGZAG, singleRow = SINGLE_ROW }

---------------------------------------------------------------------------

local function NewBook(parent, width, layout)
    local book = CreateFrame("Frame", nil, parent)
    book:SetWidth(width)
    book.width = width
    book.layout = layout
    book.heads, book.events, book.trails = {}, {}, {}
    book.marks, book.segments = {}, {} -- full hours, and the pieces of line between them

    -- A piece of the line at `x`, from `top` down to `bottom` below the book's top.
    function book:Segment(x, top, bottom)
        self.segmentsUsed = self.segmentsUsed + 1
        local segment = self.segments[self.segmentsUsed]
        if not segment then
            segment = self:CreateTexture(nil, "BACKGROUND")
            UI.Paint(segment, "accentTrail")
            self.segments[self.segmentsUsed] = segment
        end
        segment:SetSize(UI.Pixel(self), math.max(1, bottom - top))
        segment:ClearAllPoints()
        segment:SetPoint("TOPLEFT", self, "TOPLEFT", x, -top)
        segment:Show()
    end
    book.footer = UI.Text(book, UI.fontSize.metadata, "textMuted")
    book.footer:SetWidth(width)
    book.footer:SetJustifyH("CENTER")

    -- Switches between "zigzag" and "singleRow"; the next SetChapters lays
    -- the same card frames out anew. One book that shows both keeps one set
    -- of cards instead of two (frames are never freed).
    function book:SetLayout(name)
        self.layout = assert(LAYOUTS[name], "unknown book layout")
    end

    -- Lays the chapters out and returns the height they take. footer: a
    -- closing line; with onFooter it is a button that does that on a click.
    function book:SetChapters(chapters, footer, onFooter)
        local y, layout = 0, self.layout
        self.used, self.marksUsed, self.segmentsUsed = 0, 0, 0
        -- The line on a whole screen pixel, the dots on its middle: centred
        -- on a half pixel, the client snaps the line aside and the dots not.
        local pixel = UI.Pixel(self)
        local lineX = math.floor(self.width / 2 / pixel) * pixel
        local center = lineX + pixel / 2
        for index, chapter in ipairs(chapters) do
            local head = self.heads[index]
            if not head then
                head = CreateHead(self)
                self.heads[index] = head
            end
            HeadSet(head, chapter)
            head:ClearAllPoints()
            head:SetPoint("TOPLEFT", self, "TOPLEFT", 0, -y)
            head:Show()
            y = y + head.height
            local start = y
            local firstMark = self.marksUsed + 1
            local bottom = layout.Lay(self, chapter.events, start, center)
            y = bottom + layout.gap
            -- The chapter's line, from its first card to its last, broken
            -- where a full hour stands on it. Where it runs behind the cards
            -- (layout.fades), it reaches out above the first and below the
            -- last and fades out there.
            local trail = self.trails[index]
            if not trail then
                trail = {}
                trail.above = self:CreateTexture(nil, "BACKGROUND")
                UI.Shade(trail.above, "VERTICAL", "accentNone", "accentTrail")
                trail.below = self:CreateTexture(nil, "BACKGROUND")
                UI.Shade(trail.below, "VERTICAL", "accentTrail", "accentNone")
                self.trails[index] = trail
            end
            local shown = #chapter.events > 0
            if shown then
                local from = start
                for each = firstMark, self.marksUsed do
                    local mark = self.marks[each]
                    -- As far from its time as the lines beside it.
                    self:Segment(lineX, from, mark.top - HEAD_GAP)
                    from = mark.top + MARK_H + HEAD_GAP
                end
                self:Segment(lineX, from, bottom)
            end
            local fades = shown and layout.fades or false
            for _, fade in ipairs({ trail.above, trail.below }) do
                fade:SetSize(pixel, SINGLE_REACH)
                fade:ClearAllPoints()
                fade:SetShown(fades)
            end
            trail.above:SetPoint("BOTTOMLEFT", self, "TOPLEFT", lineX, -start)
            trail.below:SetPoint("TOPLEFT", self, "TOPLEFT", lineX, -bottom)
            y = y + CHAPTER_GAP
        end
        for index = #chapters + 1, #self.heads do
            self.heads[index]:Hide()
            local trail = self.trails[index]
            if trail then
                trail.above:Hide()
                trail.below:Hide()
            end
        end
        for index = self.marksUsed + 1, #self.marks do
            self.marks[index]:Hide()
        end
        for index = self.segmentsUsed + 1, #self.segments do
            self.segments[index]:Hide()
        end
        for index = self.used + 1, #self.events do
            self.events[index]:Hide()
        end
        self.footer:SetShown(footer ~= nil and not onFooter)
        if self.more then
            self.more:SetShown(footer ~= nil and onFooter ~= nil)
        end
        if footer and onFooter then
            if not self.more then
                self.more = UI.Button(self, function()
                    self.onMore()
                end, "secondary")
            end
            self.onMore = onFooter
            self.more:SetLabel(footer)
            self.more:ClearAllPoints()
            self.more:SetPoint("TOP", self, "TOP", 0, -(y + 4))
            self.more:Show()
            y = y + 4 + self.more:GetHeight() + 10
        elseif footer then
            self.footer:SetText(footer)
            self.footer:ClearAllPoints()
            self.footer:SetPoint("TOP", self, "TOP", 0, -(y + 4))
            y = y + 4 + self.footer:GetStringHeight() + 10
        end
        self:SetHeight(math.max(1, y))
        return y
    end

    return book
end

function UI.ZigzagBook(parent, width)
    return NewBook(parent, width, ZIGZAG)
end

function UI.SingleRowBook(parent, width)
    return NewBook(parent, width, SINGLE_ROW)
end
