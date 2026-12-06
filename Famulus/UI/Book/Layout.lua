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
--       events = { {
--           content = UI.ChronicleCard, -- builds what the card holds, see below
--           kind = "level",             -- for its picture, see PICTURES
--           weight = "low" or "medium" or "high", -- optional: how wide the card
--                                       -- is, see WIDTHS; without, as wide as can be
--           big = true,                 -- a milestone: accent border and mark
--           onClick = function() end,   -- optional: what a click on the card does
--           note = true,                -- optional: a value rather than a story (gold
--                                       -- put into the guild bank): one line on the
--                                       -- book's line, no card; it shows texture,
--                                       -- title and when, the book's own look
--           ...                       -- whatever its content reads
--       } },
--   } }
--
-- The book sets the design: chapters, the line, the dots and the cards'
-- look. What a card holds is up to each feature: story.content(part,
-- story, width) builds it into `part`, a frame of the card's width that
-- belongs to this content alone, and returns the height it needs; the card
-- grows with it. Use the same function for every card of one kind (not a
-- new closure per story), so that its frames are used again. Shared parts
-- of the book's look: the room inside a card's edge (UI.BookPad), and the
-- picture (UI.BookPicture and UI.SetBookPicture).
--
-- Frames are created as needed and reused; nothing runs per frame.

local _, ns = ...
local UI = ns.UI

local AXIS = 44 -- width of the column the line runs through
local GAP = 14 -- between two events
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
-- How wide a card is, by its weight: a share of its side of the book. A
-- narrower card keeps to the line.
local WIDTHS = { low = 0.8, medium = 0.9, high = 1 }
-- In a single column every card has one width, at most this, centred on the
-- line, which runs behind the cards; the dots sit in the gaps between them,
-- all of one size. Shares by weight would only fray the edges there.
local SINGLE_W = 400
local SINGLE_GAP = 26 -- room for a dot and its glow between two cards
local SINGLE_REACH = 14 -- how far the line fades out above the first card and below the last
-- The room between a card's edge and what it holds, the same on every card:
-- UI.BookPad. Measured from the outer edge; the frame's hairline takes a
-- pixel of it.
local PAD = 14
UI.BookPad = PAD
local HEAD_TOP, HEAD_BOTTOM = 6, 16 -- room above and below a chapter's heading
local HEAD_GAP = 16 -- between the place and the words beside it
local CHAPTER_GAP = 16 -- below a chapter's last card
local NOTE_H, NOTE_ICON, NOTE_PAD, NOTE_GAP = 24, 16, 8, 6 -- a note: one line on the book's line
local ROUTE_GAP, ROUTE_H, ROUTE_PAD = 8, 22, 9 -- the route below a heading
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
    UI.SetDisplayFont(head.title, 22)
    UI.Ink(head.title, "accent2")
    head.title:SetWordWrap(false)
    head.title:SetPoint("TOP", head, "TOP", 0, -HEAD_TOP)
    head.small = UI.Text(head, 11, "textMuted", "medium")
    head.small:SetWordWrap(false)
    head.small:SetJustifyV("MIDDLE")
    head.small:SetPoint("RIGHT", head.title, "LEFT", -HEAD_GAP, 0)
    head.sub = UI.Text(head, 12, "textDim")
    head.sub:SetWordWrap(false)
    head.sub:SetJustifyV("MIDDLE")
    head.sub:SetPoint("LEFT", head.title, "RIGHT", HEAD_GAP, 0)

    head.left = head:CreateTexture(nil, "BORDER")
    head.left:SetHeight(UI.Pixel(head))
    UI.Shade(head.left, "HORIZONTAL", "accentNone", "accentLine")
    head.right = head:CreateTexture(nil, "BORDER")
    head.right:SetHeight(UI.Pixel(head))
    UI.Shade(head.right, "HORIZONTAL", "accentLine", "accentNone")
    head.plates, head.arrows = {}, {} -- the route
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
            plate.text = UI.Text(plate, 11, "textDim", "medium")
            plate.text:SetPoint("CENTER")
            plate.text:SetJustifyH("CENTER")
            plate.text:SetJustifyV("MIDDLE")
            plate.text:SetWordWrap(false)
            head.plates[index] = plate
        end
        plate.text:SetText(name)
        plate:SetWidth(math.floor(plate.text:GetStringWidth() + ROUTE_PAD * 2 + 0.5))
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
    local taken = head.title:GetStringWidth() / 2 + HEAD_GAP
    local left = chapter.small and head.small:GetStringWidth() + 12 or 0
    local right = chapter.sub and head.sub:GetStringWidth() + 12 or 0
    HeadLine(head.left, chapter.small, chapter.small and head.small or head.title, "LEFT", head.half - taken - left)
    HeadLine(head.right, chapter.sub, chapter.sub and head.sub or head.title, "RIGHT", head.half - taken - right)
    local titleBottom = math.floor(HEAD_TOP + head.title:GetStringHeight() + 0.5)
    local route = HeadRoute(head, chapter.route, titleBottom + ROUTE_GAP)
    head.height = titleBottom + route + HEAD_BOTTOM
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
    part.badgeText = UI.Text(part.badge, 11, "deathInk", "semibold")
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
        UI.SetDisplayFont(part.number, numberSize or 24)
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
    -- ground and light on the top edge, the same glow under the mouse, an
    -- accent border and a mark on the left for what stands out (there a
    -- feature that is on, here a milestone).
    local pixel = UI.Pixel(card)
    event.shape = UI.Card(card, "card", "cardBorder")
    event.hover = UI.Rect(card, "hover", { inset = 4, sublevel = 2 })
    event.hover:Hide()
    local sheen = UI.Line(card, "sheenSoft")
    sheen:SetPoint("TOPLEFT", 10, -pixel)
    sheen:SetPoint("TOPRIGHT", -10, -pixel)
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

-- A note's line, made the first time a frame shows one: picture, title and
-- time on a narrow card that sits across the book's line. The card follows
-- picture and time, which follow the title, so a font that loads late
-- (docs/window.md, "Font") still fits.
local function CreateNote(event)
    local note = CreateFrame("Frame", nil, event)
    note:SetHeight(NOTE_H)
    note.title = UI.Text(note, 12, "textDim", "medium")
    note.title:SetWordWrap(false)
    note.picture = note:CreateTexture(nil, "ARTWORK")
    note.picture:SetSize(NOTE_ICON, NOTE_ICON)
    note.picture:SetTexCoord(0.1, 0.9, 0.1, 0.9) -- without the game icon's own frame
    note.picture:SetPoint("RIGHT", note.title, "LEFT", -NOTE_GAP, 0)
    note.when = UI.Text(note, 11, "textMuted")
    note.when:SetPoint("LEFT", note.title, "RIGHT", NOTE_GAP + 2, 0)
    note:SetPoint("LEFT", note.picture, "LEFT", -NOTE_PAD, 0)
    note:SetPoint("RIGHT", note.when, "RIGHT", NOTE_PAD, 0)
    UI.Card(note, "card", "cardBorder") -- colours only: the book's cards keep theirs
    event.note = note
    return note
end

-- Fills the frame with a note, its line centred on the book's line at
-- `center`. Sets event.cardHeight, as EventSet does.
local function NoteSet(event, story, center)
    event.story = story
    local note = event.note or CreateNote(event)
    event.card:Hide()
    UI.SetDot(event.dot, DOTS.low, false)
    event.tick:Hide()
    note.picture:SetTexture(story.texture)
    note.title:SetText(story.title or "")
    note.when:SetText(story.when or "")
    -- The title stands off the middle by half of what time and picture add on
    -- either side, so that the whole line is centred.
    local shift = (UI.TextWidth(note.when) + 2 - NOTE_ICON) / 2
    note.title:ClearAllPoints()
    note.title:SetPoint("CENTER", event, "TOPLEFT", math.floor(center - shift + 0.5), -NOTE_H / 2)
    note:Show()
    event.cardHeight = NOTE_H
    event:SetHeight(NOTE_H)
end

-- Fills the card `column` wide; the layout places card, dot and stroke.
-- Sets event.cardHeight.
local function EventSet(event, story, column)
    event.story = story
    local card = event.card
    card:Show()
    if event.note then
        event.note:Hide()
    end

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
    local cardHeight = math.floor(build(part, story, column) + 0.5)
    part:SetHeight(cardHeight)

    card:SetSize(column, cardHeight)
    card:ClearAllPoints()
    local big = story.big and true or false
    event.borderColor = big and "cardActive" or "cardBorder"
    event.shape.border:SetColor(event.borderColor)
    card:EnableMouse(story.onClick ~= nil)
    event.hover:Hide()
    event.bar:SetShown(big)
    event.cardHeight = cardHeight
    event:SetHeight(cardHeight)
end

-- The book's next event frame, filled with `story` `column` wide, or with
-- its note on the line at `center`.
local function NextEvent(book, story, column, center)
    book.used = book.used + 1
    local event = book.events[book.used]
    if not event then
        event = CreateEvent(book)
        book.events[book.used] = event
    end
    if story.note then
        NoteSet(event, story, center)
    else
        EventSet(event, story, column)
    end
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

function ZIGZAG.Lay(book, stories, top, center)
    local columnY, lastDot = { top, top }, nil
    local half = (book.width - AXIS) / 2
    local cards = 0
    for _, story in ipairs(stories) do
        if story.note then
            -- Across the line, below both sides: the next card begins under it.
            local event = NextEvent(book, story, nil, center)
            event.onLeft = nil
            local y = PlaceEvent(book, event, math.max(columnY[1], columnY[2]))
            columnY[1], columnY[2] = y + NOTE_H + GAP, y + NOTE_H + GAP
            lastDot = y + NOTE_H
        else
            cards = cards + 1
            local onLeft = cards % 2 == 1
            local event = NextEvent(book, story, math.floor(half * (WIDTHS[story.weight] or 1) + 0.5))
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
            local y = columnY[side]
            if lastDot then
                y = math.max(y, lastDot + DOT_GAP - height / 2)
            end
            y = PlaceEvent(book, event, y)
            lastDot = y + height / 2
            columnY[side] = y + height + GAP
        end
    end
    return math.max(columnY[1], columnY[2]) - GAP
end

-- One column: every card one width, centred on the line, which runs
-- behind the cards and fades out above the first and below the last. The
-- dots sit in the gaps between the cards, all of one size, no stroke.
-- A note sits on the line like a card, without a dot of its own.
local SINGLE_ROW = { gap = SINGLE_GAP, fades = true }

function SINGLE_ROW.Lay(book, stories, top, center)
    local column = math.min(SINGLE_W, book.width)
    local y = top
    for position, story in ipairs(stories) do
        local event = NextEvent(book, story, column, center)
        event.onLeft = nil -- the frame may have stood in the zigzag before (SetLayout)
        if not story.note then
            event.card:SetPoint("TOPLEFT", event, "TOPLEFT", math.floor((book.width - column) / 2 + 0.5), 0)
            event.tick:Hide()
            -- The dot in the gap above the card; the first has none.
            UI.SetDot(event.dot, DOTS.low, position > 1)
            DotLook(event.dot, story)
            event.dot:ClearAllPoints()
            event.dot:SetPoint("CENTER", event, "TOPLEFT", center, SINGLE_GAP / 2)
        end
        y = PlaceEvent(book, event, y) + event.cardHeight + SINGLE_GAP
    end
    return y - SINGLE_GAP
end

local LAYOUTS = { zigzag = ZIGZAG, singleRow = SINGLE_ROW }

---------------------------------------------------------------------------

local function NewBook(parent, width, layout)
    local book = CreateFrame("Frame", nil, parent)
    book:SetWidth(width)
    book.width = width
    book.layout = layout
    book.heads, book.events, book.trails = {}, {}, {}
    book.footer = UI.Text(book, 12, "textMuted")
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
        self.used = 0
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
            local bottom = layout.Lay(self, chapter.events, start, center)
            y = bottom + layout.gap
            -- The chapter's line, from its first card to its last. Where it
            -- runs behind the cards (layout.fades), it reaches out above the
            -- first and below the last and fades out there.
            local trail = self.trails[index]
            if not trail then
                trail = self:CreateTexture(nil, "BACKGROUND")
                UI.Paint(trail, "accentTrail")
                trail.above = self:CreateTexture(nil, "BACKGROUND")
                UI.Shade(trail.above, "VERTICAL", "accentNone", "accentTrail")
                trail.below = self:CreateTexture(nil, "BACKGROUND")
                UI.Shade(trail.below, "VERTICAL", "accentTrail", "accentNone")
                self.trails[index] = trail
            end
            local shown = #chapter.events > 0
            trail:SetWidth(pixel)
            trail:ClearAllPoints()
            trail:SetPoint("TOPLEFT", self, "TOPLEFT", lineX, -start)
            trail:SetHeight(math.max(1, bottom - start))
            trail:SetShown(shown)
            local fades = shown and layout.fades or false
            for _, fade in ipairs({ trail.above, trail.below }) do
                fade:SetSize(pixel, SINGLE_REACH)
                fade:ClearAllPoints()
                fade:SetShown(fades)
            end
            trail.above:SetPoint("BOTTOMLEFT", trail, "TOPLEFT")
            trail.below:SetPoint("TOPLEFT", trail, "BOTTOMLEFT")
            y = y + CHAPTER_GAP
        end
        for index = #chapters + 1, #self.heads do
            self.heads[index]:Hide()
            local trail = self.trails[index]
            if trail then
                trail:Hide()
                trail.above:Hide()
                trail.below:Hide()
            end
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
