-- Turns chronicle entries into stories for the book, live feed and previews.

local _, ns = ...
local L = ns.L
local UI = ns.UI
local Sessions = UI.BookSessions

local CHRONICLE_ROWS = 50 -- events on a page of the book; older ones stay in the saved data
-- Pages the button below the book may add up to: card frames are never freed,
-- so every page shown is kept until /reload.
local MAX_PAGES = 4

-- A function that opens the profession window of a skill line, or nil if
-- this client cannot.
local function OpenProfession(skillLine)
    skillLine = tonumber(skillLine)
    if not skillLine or not (C_TradeSkillUI and C_TradeSkillUI.OpenTradeSkill) then
        return nil
    end
    return function()
        -- Not in combat: the game does not open its panels for addons then.
        if InCombatLockdown and InCombatLockdown() then
            return
        end
        C_TradeSkillUI.OpenTradeSkill(skillLine)
    end
end

-- A function that opens a friend's recipe book in the game's window, or
-- nil if the profession has none. The game shows it only while they are
-- online; otherwise the click says so.
local function OpenBook(entry)
    local Chronicle = ns.ChronicleService
    if not entry.who or not Chronicle.HasBook(entry.skill) or not SetItemRef then
        return nil
    end
    return function()
        if InCombatLockdown and InCombatLockdown() then
            return
        end
        local link = Chronicle.BookLink(entry.who, entry.skill)
        if not link then
            ns:Print(L.msg_book_offline:format((Chronicle.Friend(entry))))
            return
        end
        pcall(SetItemRef, link, "[" .. (entry.name or "") .. "]", "LeftButton")
    end
end

-- The game's icon of an item (a texture the client knows), or nil.
local function ItemIcon(itemID)
    itemID = tonumber(itemID)
    local icon = itemID and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(itemID)
    if ns.IsSecret(icon) or (type(icon) ~= "number" and type(icon) ~= "string") then
        return nil
    end
    return icon
end

-- The picture of an entry: an icon of the game. Its own, where it has one
-- (written down with the entry, or the item's or the spell's), else the one
-- of its kind. A level and a profession's milestone show their number on it.
local function EntryTexture(entry, kind, special)
    local recorded = tonumber(entry.icon)
    if recorded then
        return recorded
    end
    -- The first time in an instance and clearing it show the instance's own icon.
    if kind == "instance" or kind == "boss" and entry.instance then
        local icon = UI.InstanceIcon(entry.map)
        if icon then
            return icon
        end
    end
    if kind == "item" then
        local icon = ItemIcon(entry.item)
        if icon then
            return icon
        end
    elseif kind == "ability" and special and C_Spell and C_Spell.GetSpellTexture then
        local icon = C_Spell.GetSpellTexture(special.spell)
        if not ns.IsSecret(icon) and type(icon) == "number" then
            return icon
        end
    elseif kind == "milestone" and special and special.picture then
        return UI.gameIcons[special.picture]
    end
    return UI.gameIcons[kind == "skill" and "profession" or kind]
end

-- The card data shared by the chronicle, live feed and campfire boss cards.
function UI.ChronicleEvent(entry)
    local Chronicle = ns.ChronicleService
    -- The card says whose event it is in its head (the chip), so its
    -- headline does not; in the book as on the live feed.
    local title, detail = Chronicle.Text(entry, true)
    local kind = entry.k == "friendLevel" and "level" or entry.k
    local own, other = Chronicle.IsOwn(entry), Chronicle.OtherCharacter(entry)
    -- An ability or an item from the service's tables may bring a picture.
    local special = kind == "ability" and Chronicle.Ability(entry.ability)
        or kind == "item" and Chronicle.Item(entry.item)
        or kind == "milestone" and Chronicle.Milestone(entry.milestone) or nil
    -- Every tenth level has an icon of its own with the number in it, so none stands on it.
    local round = kind == "level" and UI.gameIcons["level" .. tostring(tonumber(entry.level))] or nil
    local chip
    if not own then
        chip = { text = Chronicle.Label(entry) }
    elseif other then
        chip = { text = other }
    end
    return {
        kind = kind,
        title = title,
        detail = detail,
        when = ns.FormatTime(entry.t),
        number = kind == "level" and not round and tonumber(entry.level) or (kind == "skill" or kind == "pvpRank") and tonumber(entry.rank) or nil,
        -- The player's own level-ups and what the tables mark as great are the milestones of the book.
        icon = kind ~= "milestone" and special and special.picture or nil, -- a milestone's names a game icon
        -- The picture is an icon of the game.
        texture = round or EntryTexture(entry, kind, special),
        -- A profession opens on a click: the player's own, or the recipe
        -- book of a friend. Not those of the player's other characters.
        onClick = (kind == "profession" or kind == "skill")
            and (own and not other and OpenProfession(entry.skill) or not own and OpenBook(entry)) or nil,
        -- For the game's tooltip on the picture.
        item = kind == "item" and tonumber(entry.item) or nil,
        spell = kind == "ability" and special and special.spell or nil,
        big = own and not other and (kind == "level" or (special and special.big) or false),
        chip = chip,
    }
end

-- Whether two entries next to each other in the book tell the same thing
-- again: deaths in one place, zones one discovered, or levels of one
-- friend. They then share a card. The player's own level-ups stay
-- milestones of their own.
local function SameRun(a, b)
    local kindA = a.k == "friendLevel" and "level" or a.k
    local kindB = b.k == "friendLevel" and "level" or b.k
    if kindA ~= kindB or a.who ~= b.who or a.c ~= b.c then
        return false
    end
    if kindA == "death" then
        return a.zone == b.zone
    end
    if kindA == "zone" then
        return true
    end
    return kindA == "level" and a.who ~= nil
end

-- How much an event weighs in the chronicle's book: the size and look of
-- its card. Other kinds are "medium"; what the tables mark as great is "high".
-- A light one ("low") is no card but a line beside its dot (UI.ChronicleLine),
-- so what matters has the room; so far zones discovered. A death stays a card,
-- as friends react to it (the owner, 2026-12-06).
local WEIGHT = { death = "medium", zone = "low", skill = "medium", boss = "high", pvpRank = "high", instance = "high", mount = "high", level = "high", joined = "high" }

-- An entry as the chronicle's book tells it: the place is not in the text,
-- the foot of the card names it.
local function Placeless(entry)
    return setmetatable({ zone = false }, { __index = entry })
end

-- An entry as the live feed tells it (UI/Feed.lua), ordered like a card of
-- the book: whose it is in the head (the chip), what happened without name
-- and place, and below it the place first, then what else the line says.
function UI.FeedStory(entry)
    local story = UI.ChronicleEvent(entry)
    local title, detail = ns.ChronicleService.Text(Placeless(entry), true)
    local zone = type(entry.zone) == "string" and entry.zone ~= "" and entry.zone or nil
    story.title = title
    story.detail = zone and detail and (zone .. "  ·  " .. detail) or zone or detail
    return story
end

-- The reaction on a card of the chronicle's book: its button at the foot's
-- right (UI/Book/ChronicleCard.lua), as on the live feed's cards. A friend's
-- event gets the player's with a click on the button, and loses it with
-- another; a click on the card does what it did before (a recipe book). The
-- player's own event shows how many reacted, and who on the mouse. For a
-- run: the reaction goes to its newest entry, and those received to any count.
local function CardReaction(event, run)
    local Chronicle = ns.ChronicleService
    if not Chronicle.ReactionsOn() then
        return
    end
    local newest = run[1]
    local reaction = Chronicle.Reaction(newest)
    if reaction then
        local given, untold = nil, false
        for _, entry in ipairs(run) do
            given = given or entry.mine
            untold = untold or Chronicle.ReactionUntold(entry)
        end
        local name = (Chronicle.Friend(newest))
        local choices = Chronicle.ReactionChoices(newest)
        -- One for the run: on its newest entry, none on the others.
        local function Give(choice)
            for _, entry in ipairs(run) do
                Chronicle.React(entry, entry == newest and choice or false)
            end
        end
        event.reaction = {
            icon = given or reaction,
            lit = given ~= nil,
            onClick = function()
                Give(given == nil)
            end,
            tooltip = function()
                local lines = {}
                if given and untold then lines[1] = L.c_react_waiting:format(name) end
                if choices and #choices > 1 then lines[#lines + 1] = L.c_react_more end
                return given and L.c_react_given or L.c_react, #lines > 0 and table.concat(lines, "\n") or nil
            end,
            choices = choices,
            current = given,
            -- The one given again from the bar takes it back, as a click does.
            pick = function(choice)
                Give(choice ~= given and choice)
            end,
        }
        return
    end
    if not Chronicle.IsOwn(newest) then
        return
    end
    local groups = Chronicle.ReactionGroups(run)
    if #groups == 0 then
        return
    end
    local count = 0
    for _, group in ipairs(groups) do
        count = count + #group.names
    end
    event.reaction = {
        icon = groups[1].reaction,
        second = groups[2] and groups[2].reaction or nil,
        lit = true,
        count = count,
        tooltip = function()
            local lines = {}
            for _, group in ipairs(groups) do
                local names = {}
                for index, who in ipairs(group.names) do
                    names[index] = Chronicle.Label({ who = who })
                end
                local icon = "|T" .. (UI.media[group.reaction] or UI.media.cheer) .. ":14:14|t "
                lines[#lines + 1] = icon .. table.concat(names, ", ")
            end
            return L.c_reactions_from, table.concat(lines, "\n")
        end,
    }
end

-- A run of entries as a card of the chronicle's book: the look of the
-- newest, one sentence for all; the time in the strip, the place in the
-- foot (UI/Book/ChronicleCard.lua).
local SPAN_MIN = 5 * 60 -- a bundle this long or longer names its first and last time
local function ChronicleRun(run, presented)
    local Chronicle = ns.ChronicleService
    local newest = run[1]
    local event = UI.ChronicleEvent(newest)
    local told, zone = {}, type(newest.zone) == "string" and newest.zone or nil
    -- A zone discovered is its place: the headline names it, the foot does not.
    local found = event.kind == "zone"
    for index, entry in ipairs(run) do
        told[index] = found and entry or Placeless(entry)
        if entry.unread then
            event.unread = true
            if presented then
                presented[entry] = true
            end
        end
        if found or entry.zone ~= zone then
            zone = nil
        end
    end
    if #run == 1 and event.kind == "ability" then
        -- An ability's card: quiet above, "Ability learned"; the ability is the title; no level (the owner).
        event.kicker, event.title, event.detail = L.c_learned_ability, Chronicle.AbilityName(newest), nil
    elseif #run == 1 and event.kind == "profession" then
        -- A profession learned the same way: "Profession learned", the profession as the title (the owner).
        event.kicker, event.title, event.detail = L.c_learned_profession, newest.name or L.c_a_craft, nil
    elseif #run == 1 and event.kind == "item" then
        -- A special item the same way: "Item received", the item as the title (the owner).
        event.kicker, event.title, event.detail = L.c_received_item, Chronicle.ItemName(newest), nil
    elseif #run == 1 then
        event.title, event.detail = Chronicle.Text(told[1], true)
    else
        event.title, event.detail = Chronicle.TextRun(told, true)
        event.count = #run
    end
    if #run > 1 then
        -- A bundle names the first and the last time; close together, only the first
        -- ("20:27 – 20:27" said nothing, seen in game).
        local first = ns.FormatTime(run[#run].t)
        event.when = newest.t - run[#run].t >= SPAN_MIN and L.c_ch_span:format(first, event.when) or first
    end
    event.place = not event.kicker and zone or nil -- where an ability or an item came does not matter
    if event.kind == "death" then
        -- "Fallen", below it where, and who was there only if anyone was: a
        -- line each, no level (the owner).
        local party = #run == 1 and Chronicle.Party(newest) or nil
        event.detail = event.place and party and event.place .. "\n" .. party or event.place or party
        event.place = nil
    end
    local special = event.kind == "ability" and Chronicle.Ability(newest.ability)
        or event.kind == "item" and Chronicle.Item(newest.item) or nil
    event.weight = special and special.big and "high" or WEIGHT[event.kind] or "medium"
    event.big = event.weight == "high"
    if event.weight == "low" then
        -- Every light event is a line instead of a card: whose and when, then
        -- what happened, its headline alone (a detail such as the level says
        -- nothing for something this small); a bundle names each entry on a
        -- line of its own, in the order of time. A line has no reaction button:
        -- a kind people react to is not light.
        event.line, event.content = true, UI.ChronicleLine
        event.whose = event.chip and event.chip.text or Chronicle.Character()
        event.detail = nil
        if #run > 1 then
            event.lines = {}
            for index = #told, 1, -1 do
                event.lines[#event.lines + 1] = (Chronicle.Text(told[index], true))
            end
        end
        return event
    end
    -- The strip names everyone, the player's own character too.
    local me = Chronicle.Character()
    event.chip = event.chip or { text = me }
    CardReaction(event, run)
    event.content = UI.ChronicleCard
    return event
end

-- Heading of a chapter: when the session was and from when to when, the
-- levels gained and the number of events, and below it the player's route
-- through the zones, in the order of time.
local function TitleChapter(chapter, now)
    local entries = chapter.entries -- the newest first
    local low, high, character
    local playing = ns.ChronicleService.Character()
    local route = {}
    -- Sample entries do not name a chapter that has real ones.
    local real = false
    for _, entry in ipairs(entries) do
        real = real or not entry.demo
    end
    for index = #entries, 1, -1 do
        local entry = entries[index]
        if not (real and entry.demo) and ns.ChronicleService.IsOwn(entry) then
            local who = entry.c or playing or false
            if character ~= nil and character ~= who then
                -- Two characters cannot share a route or a level progression.
                low, high, route = nil, nil, {}
                break
            end
            character = who
            local zone = entry.zone
            if type(zone) == "string" and zone ~= "" and route[#route] ~= zone then
                route[#route + 1] = zone
            end
            local level = tonumber(entry.level)
            if level then
                low, high = math.min(low or level, level), math.max(high or level, level)
            end
        end
    end
    Sessions.SetHeading(chapter, entries[#entries].t, entries[1].t, now)
    chapter.route = #route > 0 and route or nil
    local parts = {}
    if low and low ~= high then
        parts[#parts + 1] = L.c_ch_levels:format(low, high)
    elseif low then
        parts[#parts + 1] = L.c_ch_level:format(low)
    end
    local count = #chapter.entries
    parts[#parts + 1] = ns.Plural("c_ch_events", count):format(count)
    chapter.sub = table.concat(parts, "  ·  ")
    chapter.entries = nil
end

-- One chapter as the chronicle's book tells it, from entries (the newest
-- first), each on a card of its own: the picture of the chronicle's
-- settings (UI/Previews/Chronicle.lua). Its cards cannot be clicked and show no
-- tooltip.
function UI.ChronicleChapter(entries)
    local chapter = { entries = entries, events = {} }
    for index, entry in ipairs(entries) do
        local story = ChronicleRun({ entry })
        story.onClick, story.item, story.spell = nil, nil, nil
        if story.reaction then
            story.reaction.onClick, story.reaction.tooltip, story.reaction.pick = nil, nil, nil
        end
        chapter.events[index] = story
    end
    TitleChapter(chapter, time())
    return chapter
end

-- One chapter per session of play (Sessions.GAP), the newest event first;
-- what repeats right away shares a card (SameRun). The wanted(entry) filter
-- selects entries for the tab, and who optionally narrows them to one friend.
-- Returns nil for an empty book, or the chapters, a closing line if older
-- entries were left out, and whether another page may still be shown.
-- pages: how many pages of CHRONICLE_ROWS it shows (1).
function UI.ChronicleBook(wanted, who, pages, presented)
    local Chronicle = ns.ChronicleService
    local entries = Chronicle.Entries()
    local now = time()
    local chapters, chapter, shown, more = {}, nil, 0, false
    local limit = CHRONICLE_ROWS * (pages or 1)
    local run
    for i = #entries, 1, -1 do
        local entry = entries[i]
        if wanted(entry) and (not who or entry.who == who) then
            if shown == limit then
                more = true
                break
            end
            shown = shown + 1
            local previous = chapter and chapter.entries[#chapter.entries]
            if not previous or previous.t - entry.t >= Sessions.GAP then
                chapter = { runs = {}, entries = {} }
                chapters[#chapters + 1] = chapter
                run = nil
            end
            if run and SameRun(run[#run], entry) then
                run[#run + 1] = entry
            else
                run = { entry }
                chapter.runs[#chapter.runs + 1] = run
            end
            chapter.entries[#chapter.entries + 1] = entry
        end
    end
    if #chapters == 0 then
        return nil
    end
    -- The full hour `t` lies in, in local time (whole hours only would miss
    -- zones half an hour off).
    local function Hour(t)
        local clock = date("*t", t)
        clock.min, clock.sec = 0, 0
        return time(clock)
    end
    for _, each in ipairs(chapters) do
        each.events = {}
        local later -- the hour the card above began in
        for index, eachRun in ipairs(each.runs) do
            local event = ChronicleRun(eachRun, presented)
            -- A full hour passed between this card and the one above: its
            -- time stands across the book between them (the newest first).
            if later and Hour(eachRun[1].t) ~= later then
                event.mark = ns.FormatTime(later)
            end
            later = Hour(eachRun[#eachRun].t)
            each.events[index] = event
        end
        each.runs = nil
        TitleChapter(each, now)
    end
    if not more then
        return chapters
    end
    if (pages or 1) < MAX_PAGES then
        return chapters, L.c_more, true
    end
    return chapters, L.c_more_kept
end
