-- The chronicle's page: its tabs, the book and the rail beside it.

local _, ns = ...
local L = ns.L
local UI = ns.UI
local O = UI.Options

local Sessions = UI.BookSessions
local Initial = UI.Initial
local layouts, GeneralItem, CategoryTab = O.layouts, O.GeneralItem, O.CategoryTab

---------------------------------------------------------------------------
-- Chronicle: the story of the player and their friends. Three tabs
-- tell it as a picture book; the switches that record it are in the settings.
---------------------------------------------------------------------------

-- Whether anything writes into the chronicle right now.
local function ChronicleRecording()
    local features = ns.features
    return features.ownJourney.enabled or features.friends.enabled or features.sharing.enabled
end

local function ClearBookFilters()
    if O.CurrentTab().journey then O.journeyCharacter, O.journeyAll = nil, true end
    O.chronicleKind, O.chronicleWho, O.chroniclePages = nil, nil, nil
    O.Render()
end

-- An empty book says whether it waits for the first event or for a switch.
local CHRONICLE_EMPTY_ITEM = {
    kind = "info", statusIcon = "flag", settings = "chronicle",
    label = function()
        return ChronicleRecording() and L.c_empty_on or L.c_empty
    end,
    desc = function()
        return ChronicleRecording() and L.c_empty_on_desc or L.c_empty_desc
    end,
}
-- The book narrowed to a friend who has nothing in it yet.
local CHRONICLE_EMPTY_WHO_ITEM = {
    kind = "info", statusIcon = "people", caption = "ui_state_reset", action = ClearBookFilters,
    label = function()
        return L.c_empty_who:format(ns.ChronicleService.Label({ who = O.chronicleWho }))
    end,
    desc = function()
        return L.c_empty_who_desc
    end,
}
-- The book narrowed to a kind of event that is not in it.
local CHRONICLE_EMPTY_KIND_ITEM = {
    kind = "info", statusIcon = "search", caption = "ui_state_reset", action = ClearBookFilters,
    label = function()
        return L.c_empty_kind
    end,
    desc = function()
        return L.c_empty_kind_desc
    end,
}

local EMPTY_CHARACTER = {
    kind = "info", statusIcon = "search", caption = "ui_state_reset", action = ClearBookFilters,
    label = function() return L.ui_state_no_hits end,
    desc = function() return L.ui_state_character end,
}

-- The kinds of event the book can be narrowed to, in the dropdown's order;
-- texts c_kind_<id>. Players tell "skill" from "profession" poorly, so kinds
-- come in groups.
local KIND_GROUPS = {
    { id = "progress", kinds = { "level", "friendLevel", "ability", "mount", "profession", "skill", "milestone", "achievement", "pvpRank", "joined" } },
    { id = "dungeons", kinds = { "instance", "boss" } },
    { id = "deaths", kinds = { "death" } },
    { id = "travel", kinds = { "zone" } },
    { id = "items", kinds = { "item" } },
}
local GROUP_OF = {} -- kind -> group id
for _, group in ipairs(KIND_GROUPS) do
    for _, kind in ipairs(group.kinds) do
        GROUP_OF[kind] = group.id
    end
end

-- The dropdown chooses a group; "all" lifts the filter.
local function ChooseKind(id)
    O.chronicleKind, O.chroniclePages = id ~= "all" and id or nil, nil
    O.Render()
end

local function KindValues()
    local values = { { value = "all", text = L.c_kind_all } }
    if O.CurrentTab().id == "friends" and (O.chronicleKind == "new" or ns.ChronicleService.UnreadCount() > 0) then
        values[#values + 1] = { value = "new", text = L.c_kind_new, icon = "star" }
    end
    for _, group in ipairs(KIND_GROUPS) do
        values[#values + 1] = { value = group.id, text = L["c_kind_" .. group.id], separator = group == KIND_GROUPS[1] }
    end
    return values
end

---------------------------------------------------------------------------
-- The rail beside the book (UI/Window/Rail.lua): the week in numbers, the
-- friends, the professions, the friends' stats.
---------------------------------------------------------------------------

local WEEK = 7 * 86400

-- When an entry happened, briefly: the time today, else the day.
local function TimeOrDay(timestamp)
    local now = time()
    local key, today = Sessions.DayKey(timestamp), Sessions.DayKey(now)
    if key == today then
        return ns.FormatTime(timestamp)
    end
    return Sessions.DayTitle(key, today, Sessions.DayKey(now - 86400))
end

local function Number(value)
    if BreakUpLargeNumbers then
        return BreakUpLargeNumbers(value)
    end
    return tostring(value)
end

-- Only the character being played has a live level.
local function ChronicleWeek(character, all)
    local Chronicle = ns.ChronicleService
    local playing = Chronicle.Character()
    local since = time() - WEEK
    local counts = { level = 0, death = 0, zone = 0, profession = 0, skill = 0 }
    local entries = Chronicle.Entries()
    for i = #entries, 1, -1 do
        local entry = entries[i]
        if entry.t < since then
            break
        end
        if Chronicle.IsOwn(entry) and (all or (entry.c or playing) == character) and counts[entry.k] then
            counts[entry.k] = counts[entry.k] + 1
        end
    end
    local levels = { value = tostring(counts.level), label = L.o_liveFeed_level }
    if not all and character == playing then
        local level = UnitLevel and UnitLevel("player")
        level = not ns.IsSecret(level) and tonumber(level) or nil
        levels = { value = level and tostring(level) or "?", plus = counts.level > 0 and ("+" .. counts.level) or nil, label = L.c_week_level }
    end
    return {
        kind = "stats",
        title = L.c_week,
        note = all and L.c_all_characters or (character and string.match(character, "^%S+")),
        stats = {
            levels,
            { value = tostring(counts.death), label = L.c_week_deaths },
            { value = tostring(counts.zone), label = L.c_week_zones },
            { value = tostring(counts.profession + counts.skill), label = L.c_week_crafts },
        },
    }
end

-- A friend as the rail shows them; line: what stands below the name.
local function Person(friend, line)
    local Chronicle = ns.ChronicleService
    local person = { who = friend.who }
    return {
        key = friend.who,
        initial = Initial((Chronicle.Friend(person))),
        class = Chronicle.Class(friend.who),
        name = Chronicle.Label(person),
        line = line,
        level = friend.level and L.c_p_level:format(friend.level) or nil,
        selected = O.chronicleWho == friend.who,
    }
end

-- A click on a friend narrows the book to them; a second one widens it.
local function SelectFriend(who)
    O.chronicleWho, O.chroniclePages = O.chronicleWho ~= who and who or nil, nil
    O.Render()
end

-- The rail and the filter share one character list per drawing.
local function DrawnCharacters()
    local drawn = O.window.drawn
    drawn.characters = drawn.characters or ns.ChronicleService.Characters()
    return drawn.characters
end

-- Prefer the character playing, or the latest known one if the client has no name yet.
local function JourneyCharacter()
    if O.journeyAll then
        return nil
    end
    return O.journeyCharacter or ns.ChronicleService.Character() or DrawnCharacters()[1]
end

-- The dropdown chooses a character; the filter above the book it or all.
local function ShowCharacters(name, all)
    O.journeyCharacter, O.journeyAll, O.chroniclePages = name, all, nil
    O.Render()
end

-- Which own character My journey shows, while there is more than one; the
-- one playing stands first and is chosen until another is.
local function JourneyChoice(characters)
    local values = {}
    for index, name in ipairs(characters) do
        values[index] = { value = name, text = name }
    end
    local chosen = JourneyCharacter()
    return {
        kind = "select",
        title = L.c_character,
        text = chosen or L.c_all_characters,
        values = values,
        current = chosen,
        reset = function() ShowCharacters(O.journeyCharacter, true) end,
        onSelect = function(name)
            ShowCharacters(name, false)
        end,
    }
end

-- The button below the chronicle's book: the next page of older events. The
-- page stays where it is scrolled (the drawing's key does not change).
local function ShowOlder()
    O.chroniclePages = (O.chroniclePages or 1) + 1
    O.Render()
end

-- The friends, the one heard of last first, each with their latest event.
-- The time comes first: a long event is cut off at the row's end, the time never.
local function ChronicleFriends(friends)
    local people = {}
    for _, friend in ipairs(friends) do
        local last = friend.last
        local line = last and (TimeOrDay(last.t) .. "  ·  " .. ns.ChronicleService.Text(last, true)) or nil
        people[#people + 1] = Person(friend, line)
    end
    return {
        kind = "people",
        title = L.c_friends,
        note = tostring(#people),
        hint = L.c_rail_filter,
        people = people,
        onSelect = SelectFriend,
    }
end

-- The professions of the character that is playing, or nil.
local function ChronicleCrafts()
    local bars = {}
    for _, profession in ipairs(ns.ProfessionService.List()) do
        if profession.name then
            bars[#bars + 1] = { label = profession.name, value = profession.rank, max = profession.max }
        end
    end
    if #bars == 0 then
        return nil
    end
    return { kind = "bars", title = L.c_crafts, bars = bars }
end

-- One card per friend: who they are, and what they told about themselves.
local function ChronicleBriefs(friends)
    local cards = {}
    for _, friend in ipairs(friends) do
        local card = Person(friend)
        card.kind, card.onSelect, card.empty = "brief", SelectFriend, L.c_no_stats
        local told = friend.stats
        if told and type(told.numbers) == "table" then
            card.stats = {}
            for _, id in ipairs(ns.ChronicleService.STATISTICS) do
                local value = tonumber(told.numbers[id])
                card.stats[#card.stats + 1] = { value = value and Number(value) or "-", label = L["c_stat_" .. id] }
            end
        end
        cards[#cards + 1] = card
    end
    if #cards == 0 then
        return { { kind = "note", title = L.c_stats, text = L.c_stats_empty } }
    end
    return cards
end

-- A visit can span multiple filters, pages and redraws. Only acknowledge
-- entries actually included in a Friends book during that visit.
local presented
function O.LeaveFriends()
    if presented then
        ns.ChronicleService.MarkRead(presented)
        presented = nil
        if O.chronicleKind == "new" then
            O.chronicleKind = nil
        end
    end
end

function layouts.chronicle()
    local Chronicle = ns.ChronicleService
    -- people: a tab with friends. Each time it is shown, the friends list and
    -- the guild roster tell the classes of the people in the book, before
    -- the book and the rail are laid out (blocks come first).
    local function Tab(id, wanted, rail, people)
        -- The book of this drawing: the cards ask whether there is one, then
        -- it is laid out.
        local function Book()
            local built = O.window.drawn["chronicle:" .. id]
            if not built then
                local group = O.chronicleKind
                local function shown(entry)
                    return wanted(entry) and (not group or GROUP_OF[entry.k] == group or group == "new" and entry.unread)
                end
                if id == "friends" then
                    presented = presented or {}
                end
                built = { UI.ChronicleBook(shown, O.chronicleWho, O.chroniclePages, id == "friends" and presented) }
                O.window.drawn["chronicle:" .. id] = built
            end
            return built[1], built[2], built[3] and ShowOlder or nil
        end
        return {
            id = id,
            category = "chronicle",
            label = function()
                return L["ui_tab_" .. id]
            end,
            settings = {},
            -- The events are told as a book; cards only say that it is empty.
            blocks = function()
                if people then
                    Chronicle.LearnClasses()
                end
                if Book() then
                    return {}
                end
                local empty = O.chronicleKind and CHRONICLE_EMPTY_KIND_ITEM
                    or O.chronicleWho and CHRONICLE_EMPTY_WHO_ITEM
                    or id == "mine" and not O.journeyAll and #DrawnCharacters() > 1 and EMPTY_CHARACTER
                    or CHRONICLE_EMPTY_ITEM
                return { { items = { empty } } }
            end,
            book = Book,
            -- The book can be narrowed to a kind of event.
            kinds = true,
            -- One person's events read top to bottom: one column, no zigzag.
            single = id == "mine",
            -- The player's own characters can be told apart.
            journey = id == "mine",
            rail = rail,
            -- The search finds nothing in a book; asked for its cards instead,
            -- the tab would build one with every key.
            search = function()
                return {}
            end,
        }
    end
    local record = CategoryTab("chronicle")
    -- How the chronicle names people records nothing: an entry of its own
    -- below the features, under a heading.
    local names = GeneralItem("chronicleNames", "toggle")
    record.settings[#record.settings + 1] = names
    local featureBlocks = record.blocks()
    record.blocks = function()
        local blocks = {}
        for index, block in ipairs(featureBlocks) do
            blocks[index] = block
        end
        blocks[#blocks + 1] = { title = L.c_display, items = { names } }
        return blocks
    end
    return {
        Tab("everyone", function()
            return true
        end, function()
            local friends = Chronicle.Friends()
            local cards = {}
            if not O.chronicleWho then
                cards[1] = ChronicleWeek(Chronicle.Character())
            end
            if #friends > 0 then
                cards[#cards + 1] = ChronicleFriends(friends)
            end
            return cards
        end, true),
        Tab("mine", function(entry)
            local character = JourneyCharacter()
            -- An entry from before characters were noted counts as the one playing.
            return Chronicle.IsOwn(entry) and (O.journeyAll or (entry.c or Chronicle.Character()) == character)
        end, function()
            local characters = DrawnCharacters()
            local cards = {}
            if #characters > 1 then
                cards[1] = JourneyChoice(characters)
            end
            local character = JourneyCharacter()
            cards[#cards + 1] = ChronicleWeek(character, O.journeyAll)
            if not O.journeyAll and character == Chronicle.Character() then
                cards[#cards + 1] = ChronicleCrafts()
            end
            return cards
        end),
        Tab("friends", function(entry)
            return not Chronicle.IsOwn(entry)
        end, function()
            return ChronicleBriefs(Chronicle.Friends())
        end, true),
        -- Who was out together, from the campfire's record: its switch and its main switch decide.
        O.GroupsTab(),
    }, record
end

-- Above the chronicle's book (a tab with a rail): the friend it is
-- narrowed to, with the way back, and the choice of character on My journey.
-- Returns where the content goes on; without content it only hides the bars.
function O.ChronicleBars(content, tab)
    local window = O.window
    local y = 0
    -- Narrowed to a friend, the book says so above it, with the way back.
    if content and O.chronicleWho then
        local bar = window.bookFilter
        if not bar then
            bar = CreateFrame("Frame", nil, content)
            bar:SetSize(O.BOOK_W, UI.controlHeight)
            bar.text = UI.Text(bar, UI.fontSize.body, "textDim", "medium")
            bar.text:SetPoint("LEFT", 0, 0)
            bar.text:SetJustifyV("MIDDLE")
            bar.clear = UI.Button(bar, function()
                SelectFriend(O.chronicleWho)
            end, "secondary")
            bar.clear:SetPoint("LEFT", bar.text, "RIGHT", UI.space.action, 0)
            -- What you did together is the fellows' to tell.
            bar.toStory = UI.Button(bar, function()
                O.ShowStoryOf(bar.guid)
            end, "secondary")
            bar.toStory:SetPoint("LEFT", bar.clear, "RIGHT", UI.space.action, 0)
            window.bookFilter = bar
        end
        bar.text:SetText(L.c_only_who:format(ns.ChronicleService.Label({ who = O.chronicleWho })))
        bar.clear:SetLabel(L.c_show_all)
        bar.guid = ns:IsCategoryEnabled("campfire") and ns.FellowService.Find(O.chronicleWho) or nil
        bar.toStory:SetLabel(L.ui_fellow_story)
        bar.toStory:SetShown(bar.guid ~= nil)
        bar:ClearAllPoints()
        bar:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)
        bar:Show()
        y = UI.controlHeight + UI.space.card
    elseif window.bookFilter then
        window.bookFilter:Hide()
    end
    -- My journey with more than one character: one of them, or all.
    local characters = content and tab.journey and DrawnCharacters() or nil
    if characters and #characters > 1 then
        local bar = window.journeyFilter
        if not bar then
            bar = CreateFrame("Frame", nil, content)
            bar:SetSize(O.BOOK_W, UI.controlHeight)
            bar.all = UI.Button(bar, function()
                ShowCharacters(O.journeyCharacter, true)
            end, "secondary")
            bar.all:SetPoint("LEFT", 0, 0)
            bar.only = UI.Button(bar, function()
                ShowCharacters(O.journeyCharacter, false)
            end, "secondary")
            bar.only:SetPoint("LEFT", bar.all, "RIGHT", UI.space.action, 0)
            window.journeyFilter = bar
        end
        bar.only:SetLabel(L.c_only_character:format(O.journeyCharacter or characters[1]))
        bar.all:SetLabel(L.c_all_characters)
        bar.only:SetTone(not O.journeyAll and "accent" or nil)
        bar.all:SetTone(O.journeyAll and "accent" or nil)
        bar:ClearAllPoints()
        bar:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)
        bar:Show()
        y = UI.controlHeight + UI.space.card
    elseif window.journeyFilter then
        window.journeyFilter:Hide()
    end
    -- Every book of events: one kind of them, or all; at the right of the same row.
    if content and tab.kinds then
        local box = window.kindFilter
        if not box then
            box = CreateFrame("Button", nil, content)
            box:SetSize(180, UI.controlHeight)
            box.reset = UI.ResetFilter(box, function() ChooseKind("all") end)
            box.reset:SetPoint("RIGHT", box, "LEFT", -UI.space.action, 0)
            box.dropdown = UI.Dropdown(box)
            box.dropdown:TrackButton(box)
            box.dropdown:SetAllPoints(box)
            box.choose = ChooseKind
            box:SetScript("OnClick", function(self)
                UI.OpenMenu(self.dropdown, KindValues(), O.chronicleKind or "all", ChooseKind)
            end)
            window.kindFilter = box
        end
        local group = O.chronicleKind
        box.dropdown.text:SetText(group and L["c_kind_" .. group] or L.c_kind_all)
        -- Narrowed, it stands in the accent, as the chosen character does.
        box.dropdown:SetFiltered(group)
        box.reset:SetShown(group ~= nil)
        box:ClearAllPoints()
        local used = 0
        if window.bookFilter and window.bookFilter:IsShown() then
            local bar = window.bookFilter
            used = UI.TextWidth(bar.text) + bar.clear:GetWidth() + 2 * UI.space.action
                + (bar.guid and bar.toStory:GetWidth() + UI.space.action or 0)
        elseif window.journeyFilter and window.journeyFilter:IsShown() then
            used = window.journeyFilter.all:GetWidth() + window.journeyFilter.only:GetWidth() + 2 * UI.space.action
        end
        local top = used + box:GetWidth() + (group and UI.controlHeight + UI.space.action or 0) > O.BOOK_W and UI.controlHeight + UI.space.action or 0
        box:SetPoint("TOPRIGHT", content, "TOPLEFT", O.BOOK_W, -top)
        box:Show()
        y = top + UI.controlHeight + UI.space.card
    elseif window.kindFilter then
        window.kindFilter:Hide()
    end
    return y
end

O.JourneyCharacter = JourneyCharacter
