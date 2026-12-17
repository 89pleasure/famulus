-- What a card of the chronicle's book holds (UI/Book/Layout.lua): above the
-- card, outside it, whose event it is and when; in the card the picture, and
-- beside that the text, the place quiet below the title, and the reaction at
-- the right in the middle. The card is as high as its picture or its text. The book sets the room inside the card's edge (UI.BookPad),
-- the same on every side; the event's weight sets the picture and the
-- headline. The text keeps the same distance from the picture.
--
--   story = {
--       content = UI.ChronicleCard,
--       weight = "medium" or "high", -- see WEIGHTS; a light event is UI.ChronicleLine
--       kind, texture, icon, number, count, item, spell, -- the picture (UI.SetBookPicture)
--       chip = { text = "Friend" },        -- whose it is
--       when = "21:14" or "20:02 – 21:14", -- above the card, at the right
--       kicker = "Ability learned" or nil, -- optional: a quiet line above the title
--       title = "Fallen", detail = "at level 13" or nil,
--       place = "Duskwood" or nil, -- joins the detail line
--       reaction = {               -- or nil: a button at the right in the middle, as
--           icon = "cheer",        -- on the live feed's cards (UI.ReactionButton);
--           second = "clap",       -- optional: the second most given, half behind
--           lit = true,            -- in the accent once given or received,
--           count = 3,             -- and how many there are
--           onClick = function() end,    -- optional: what a click on it does
--           tooltip = function(tip) end, -- optional: what the mouse on it shows
--           choices = { "cheer", "clap" }, -- optional, with pick: the bar
--           current = "clap",              -- that holding the button opens
--           pick = function(reaction) end, -- (UI.ReactionPicker)
--       },
--   }

local _, ns = ...
local UI = ns.UI

local HEAD_GAP = UI.space.action -- between whose and when, above the card, and the card below them
local TIME_GAP = UI.space.action -- between the name and the time at the head's right
local TEXT_GAP = UI.space.card -- between the picture and the text, whatever its size
local KICKER_GAP = 2 -- between the quiet line above a title and the title
local REACT, REACT_ICON = 26, 16 -- the reaction's button at the card's right, and its icon
local REACT_GAP = UI.space.action -- between the text and the reaction

-- How much an event weighs: its picture and headline. The book makes a
-- heavier card wider; a heavy one is also a milestone (story.big, the book's accent).
local WEIGHTS = {
    medium = { picture = 36, title = UI.fontSize.cardTitle, number = UI.fontSize.eventNumber },
    high = { picture = 56, title = UI.fontSize.featuredTitle, number = UI.fontSize.milestoneNumber },
}

-- The same small mark as in the sidebar, beside the timestamp on either kind of event.
local function MarkNew(part, stamp, unread)
    if unread and not part.spark then
        part.spark = UI.Icon(part, "sparkle", 13, "accent")
        part.spark:SetPoint("RIGHT", stamp, "LEFT", -3, 0)
    end
    if part.spark then
        part.spark:SetShown(unread == true)
    end
    UI.Ink(stamp, unread and "accent" or "textMuted")
    return unread and 16 or 0
end

local function Build(part)
    UI.BookPicture(part)
    -- Above the card, outside it: whose event it is, and as quiet at the
    -- right, when: as wide as its text, the name ends before it.
    part.chipText = UI.Text(part, UI.fontSize.caption, "textMuted")
    part.chipText:SetWordWrap(false)
    part.time = UI.Text(part, UI.fontSize.caption, "textMuted")
    part.time:SetWordWrap(false)
    part.time:SetPoint("TOPRIGHT", part, "TOPRIGHT", 0, 0)
    part.kicker = UI.Text(part, UI.fontSize.caption, "textMuted")
    part.kicker:SetWordWrap(false)
    part:EnableMouseMotion(true)
    UI.OverflowTip(part, part.chipText, part.kicker)
    part.title = UI.Text(part, UI.fontSize.cardTitle, "text", "medium")
    part.title:SetSpacing(1)
    part.detail = UI.Text(part, UI.fontSize.metadata, "textMuted")
    part.detail:SetSpacing(2)
    part.detail:SetPoint("TOPLEFT", part.title, "BOTTOMLEFT", 0, -4)
    -- The reaction at the card's right: the same button as on the live
    -- feed's cards. On a friend's card a click reacts or takes it back; on
    -- the player's own it shows on the mouse who reacted. Only the button
    -- reacts, not the card.
    local react = UI.ReactionButton(part, REACT, REACT_ICON)
    part.react = react
    local HideTip = UI.HideTip
    react:SetScript("OnEnter", function(self)
        local reaction = self.reaction
        if not reaction then
            return
        end
        self.over = true
        if reaction.onClick then
            self.hover:Fade(true)
        end
        self:Paint()
        if reaction.tooltip then
            local title, note = reaction.tooltip()
            UI.ShowTip(self, note, title)
        end
    end)
    react:SetScript("OnLeave", function(self)
        self.over = false
        self.hover:Fade(false)
        if self.reaction then
            self:Paint()
        end
        HideTip(self)
    end)
    react:SetScript("OnClick", function(self, mouseButton)
        if UI.ReactionPicker.Consumed(self, mouseButton) then
            HideTip(self)
            return
        end
        local reaction = self.reaction
        if reaction and reaction.onClick then
            -- What the tooltip said no longer holds after the click.
            HideTip(self)
            reaction.onClick()
        end
    end)
    react:SetScript("OnHide", function(self)
        self.over = false
        self.hover:Hide()
        HideTip(self)
    end)
    -- Holding it or a right-click opens the bar with the kind's other
    -- reactions (UI.ReactionPicker), on a friend's card only. After the
    -- scripts above, as it hooks them.
    UI.ReactionPicker.Attach(react, function(self)
        local reaction = self.reaction
        if not (reaction and reaction.choices and reaction.pick) then
            return nil
        end
        return { choices = reaction.choices, current = reaction.current, pick = reaction.pick }
    end)
end

function UI.ChronicleCard(part, story, width)
    if not part.title then
        Build(part)
    end
    local weight = WEIGHTS[story.weight] or WEIGHTS.medium
    local look = UI.BookPictures[story.kind] or UI.BookPictures.zone
    local pad, size = UI.BookPad, weight.picture
    local textWidth = width - pad * 2 - size - TEXT_GAP
    UI.SetBookPicture(part, story, size, weight.number)

    -- The head above the card: whose event it is, and when. The name runs up
    -- to the time and is cut off there; the time is never.
    local chip = story.chip or {}
    part.time:SetText(story.when or "")
    local mark = MarkNew(part, part.time, story.unread)
    part.chipText:ClearAllPoints()
    part.chipText:SetPoint("TOPLEFT", part, "TOPLEFT", 0, 0)
    part.chipText:SetPoint("RIGHT", part.time, "LEFT", -TIME_GAP - mark, 0)
    part.chipText:SetText(chip.text or "")
    local top = math.floor(math.max(part.chipText:GetStringHeight(), part.time:GetStringHeight()) + HEAD_GAP + 0.5)

    -- The reaction: muted until given or received. It stands at the right in
    -- the middle, and the text keeps clear of it.
    local reaction, reactionWidth = story.reaction, 0
    local react = part.react
    if react.over and react.reaction ~= reaction then UI.HideTip(react) end
    react.reaction = reaction
    react:SetShown(reaction ~= nil)
    if reaction then
        react.over = false
        react.hover:Hide()
        react:Set(reaction.icon, reaction.lit, reaction.count, reaction.second)
        react:EnableMouse(reaction.onClick ~= nil or reaction.tooltip ~= nil)
        reactionWidth = REACT_GAP + react:GetWidth()
    end
    local lineWidth = math.max(1, textWidth - reactionWidth)
    -- The place joins the detail line.
    local detail = story.detail
    if story.place then
        detail = detail and detail .. "  ·  " .. story.place or story.place
    end

    -- The text, as high as it is: a quiet line above the title if the story has one.
    part.kicker:SetShown(story.kicker ~= nil)
    part.kicker:SetWidth(lineWidth)
    part.kicker:SetText(story.kicker or "")
    local kicker = story.kicker and math.floor(part.kicker:GetStringHeight() + KICKER_GAP + 0.5) or 0
    part.title:SetWidth(lineWidth)
    part.title:SetText(story.title or "")
    UI.SetFont(part.title, weight.title, "medium")
    UI.Ink(part.title, look.title or "text")
    local textHeight = kicker + part.title:GetStringHeight()
    part.detail:SetShown(detail ~= nil)
    if detail then
        part.detail:SetWidth(lineWidth)
        part.detail:SetText(detail)
        textHeight = textHeight + 4 + part.detail:GetStringHeight()
    end

    -- The head above, then in the card picture and text side by side, as
    -- high as the taller, both in the middle. The room inside the edge is the book's.
    local body = top + pad
    -- Long stories can use the reaction column for text. Stack the button
    -- below the illustration only when both already fit the measured height.
    local stack = size + UI.space.action + REACT
    local stacked = reaction and textHeight > stack
    local mediaWidth = size
    if stacked then
        mediaWidth = math.max(size, react:GetWidth())
        local wider = textWidth - (mediaWidth - size)
        part.kicker:SetWidth(wider)
        part.title:SetWidth(wider)
        textHeight = kicker + part.title:GetStringHeight()
        if detail then
            part.detail:SetWidth(wider)
            textHeight = textHeight + 4 + part.detail:GetStringHeight()
        end
    end
    local mediaHeight = stacked and stack or size
    local bodyHeight = math.max(mediaHeight, textHeight)
    local height = math.floor(body + bodyHeight + pad + 0.5)
    local left = pad + mediaWidth + TEXT_GAP
    local textTop = body + math.floor((bodyHeight - textHeight) / 2 + 0.5)
    part.picture:ClearAllPoints()
    part.picture:SetPoint("TOPLEFT", part, "TOPLEFT", pad + (mediaWidth - size) / 2,
        -(body + math.floor((bodyHeight - mediaHeight) / 2 + 0.5)))
    part.kicker:ClearAllPoints()
    part.kicker:SetPoint("TOPLEFT", part, "TOPLEFT", left, -textTop)
    part.title:ClearAllPoints()
    part.title:SetPoint("TOPLEFT", part, "TOPLEFT", left, -(textTop + kicker))
    react:ClearAllPoints()
    if stacked then
        react:SetPoint("TOP", part.picture, "BOTTOM", 0, -UI.space.action)
    else
        react:SetPoint("RIGHT", part, "TOPRIGHT", -pad, -(body + bodyHeight / 2))
    end
    return height, nil, top
end

-- A light event (weight "low") is no card (the book draws nothing for
-- story.line) but built like one with its head outside: above, whose it is
-- (story.whose) and, faint at the right, when; below that, on a ground of the
-- card's colour without border, the card's picture made small and what
-- happened, a line each for a bundle (story.lines). Returns its height.
local LINE_ICON, LINE_SPACE, LINE_ROW = 28, UI.space.action, UI.space.text
local LINE_PAD_X, LINE_PAD_Y = 10, 7 -- the room inside the ground's edge
function UI.ChronicleLine(part, story, width)
    if not part.lineWho then
        UI.BookPicture(part)
        part.lineWho = UI.Text(part, UI.fontSize.caption, "textMuted") -- as quiet as the time
        part.lineWho:SetWordWrap(false)
        part.lineWho:SetPoint("TOPLEFT", part, "TOPLEFT", 0, 0)
        part.lineWhen = UI.Text(part, UI.fontSize.caption, "textMuted")
        part.lineWhen:SetWordWrap(false)
        part.lineWhen:SetPoint("TOPRIGHT", part, "TOPRIGHT", 0, 0)
        part.lineRows = {}
        part:EnableMouseMotion(true)
        UI.OverflowTip(part, part.lineWho)
    end
    UI.SetBookPicture(part, story, LINE_ICON, UI.fontSize.lineNumber)
    -- The head: the name runs up to the time and is cut off there.
    part.lineWhen:SetText(story.when or "")
    local mark = MarkNew(part, part.lineWhen, story.unread)
    local when = story.when and UI.TextWidth(part.lineWhen) + 1 or 0
    part.lineWho:SetText(story.whose or "")
    part.lineWho:SetWidth(math.max(1, width - mark - (when > 0 and LINE_SPACE + when or 0)))
    local head = math.max(part.lineWho:GetStringHeight(), part.lineWhen:GetStringHeight())
    local top = math.floor(head + HEAD_GAP + 0.5)
    part.picture:ClearAllPoints()
    part.picture:SetPoint("TOPLEFT", part, "TOPLEFT", LINE_PAD_X, -(top + LINE_PAD_Y))
    -- What happened: one line, or a line each for a bundle (story.lines).
    local left = LINE_PAD_X + LINE_ICON + LINE_SPACE
    local said = story.lines or { story.detail and (story.title or "") .. "  ·  " .. story.detail or story.title or "" }
    local rows = 0
    for index, words in ipairs(said) do
        local row = part.lineRows[index]
        if not row then
            row = UI.Text(part, UI.fontSize.body, "textDim")
            row:SetWordWrap(true)
            part.lineRows[index] = row
        end
        row:SetWidth(math.max(1, width - left - LINE_PAD_X))
        row:SetText(words)
        row:Show()
        rows = rows + row:GetStringHeight() + (index < #said and LINE_ROW or 0)
    end
    for index = #said + 1, #part.lineRows do
        part.lineRows[index]:Hide()
    end
    -- Text shorter than the picture stands in its middle.
    local y = top + LINE_PAD_Y + math.max(0, math.floor((LINE_ICON - rows) / 2 + 0.5))
    for index = 1, #said do
        local row = part.lineRows[index]
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", part, "TOPLEFT", left, -y)
        y = y + row:GetStringHeight() + LINE_ROW
    end
    return top + LINE_PAD_Y + math.max(rows, LINE_ICON) + LINE_PAD_Y, nil, top
end
