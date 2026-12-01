-- The chronicle's page: its tabs, the book and the rail beside it.

local _, ns = ...
local L = ns.L
local UI = ns.UI
local O = UI.Options

local Sessions = UI.BookSessions
local Initial = UI.Initial
local layouts, GeneralItem, CategoryTab = O.layouts, O.GeneralItem, O.CategoryTab

---------------------------------------------------------------------------
-- Chronicle: the story of the player and their companions. Three tabs
-- tell it as a picture book; the switches that record it are in the settings.
---------------------------------------------------------------------------

-- Whether anything writes into the chronicle right now.
local function ChronicleRecording()
    local features = ns.features
    return features.ownJourney.enabled or features.companions.enabled or features.sharing.enabled
end

-- An empty book says whether it waits for the first event or for a switch.
local CHRONICLE_EMPTY_ITEM = {
    kind = "info",
    label = function()
        return ChronicleRecording() and L.c_empty_on or L.c_empty
    end,
    desc = function()
        return ChronicleRecording() and L.c_empty_on_desc or L.c_empty_desc
    end,
}
-- The book narrowed to a companion who has nothing in it yet.
local CHRONICLE_EMPTY_WHO_ITEM = {
    kind = "info",
    label = function()
        return L.c_empty_who:format(ns.ChronicleService.Label({ who = O.chronicleWho }))
    end,
    desc = function()
        return L.c_empty_who_desc
    end,
}

---------------------------------------------------------------------------
-- The rail beside the book (UI/Window/Rail.lua): the week in numbers, the
-- companions, the professions, the companions' profiles.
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

-- What the character that is playing did in the last seven days.
local function ChronicleWeek()
    local Chronicle = ns.ChronicleService
    local character = Chronicle.Character()
    local since = time() - WEEK
    local counts = { level = 0, death = 0, zone = 0, profession = 0, skill = 0 }
    local entries = Chronicle.Entries()
    for i = #entries, 1, -1 do
        local entry = entries[i]
        if entry.t < since then
            break
        end
        if Chronicle.IsOwn(entry) and (not character or entry.c == character) and counts[entry.k] then
            counts[entry.k] = counts[entry.k] + 1
        end
    end
    local level = UnitLevel and UnitLevel("player")
    level = not ns.IsSecret(level) and tonumber(level) or nil
    return {
        kind = "stats",
        title = L.c_week,
        note = character and string.match(character, "^%S+") or nil,
        stats = {
            { value = level and tostring(level) or "?", plus = counts.level > 0 and ("+" .. counts.level) or nil, label = L.c_week_level },
            { value = tostring(counts.death), label = L.c_week_deaths },
            { value = tostring(counts.zone), label = L.c_week_zones },
            { value = tostring(counts.profession + counts.skill), label = L.c_week_crafts },
        },
    }
end

-- A companion as the rail shows them; line: what stands below the name.
local function Person(companion, line)
    local Chronicle = ns.ChronicleService
    local person = { who = companion.who }
    return {
        key = companion.who,
        initial = Initial((Chronicle.Companion(person))),
        class = Chronicle.Class(companion.who),
        name = Chronicle.Label(person),
        line = line,
        level = companion.level and L.c_p_level:format(companion.level) or nil,
        selected = O.chronicleWho == companion.who,
    }
end

-- A click on a companion narrows the book to them; a second one widens it.
local function SelectCompanion(who)
    O.chronicleWho, O.chroniclePages = O.chronicleWho ~= who and who or nil, nil
    O.Render()
end

-- The own character My journey shows, or nil while it shows them all.
local function JourneyCharacter()
    if O.journeyAll then
        return nil
    end
    return O.journeyCharacter or ns.ChronicleService.Character()
end

-- The dropdown chooses a character; the filter above the book it or all.
local function ShowCharacters(name, all)
    O.journeyCharacter, O.journeyAll, O.chroniclePages = name, all, nil
    O.Render()
end

-- The own characters, once per drawing: the rail and the filter above the book ask.
local function DrawnCharacters()
    local drawn = O.window.drawn
    drawn.characters = drawn.characters or ns.ChronicleService.Characters()
    return drawn.characters
end

-- Which own character My journey shows, while there is more than one; the
-- one playing stands first and is chosen until another is.
local function JourneyChoice(characters)
    local values = {}
    for index, name in ipairs(characters) do
        values[index] = { value = name, text = name }
    end
    local chosen = O.journeyCharacter or characters[1]
    return {
        kind = "select",
        title = L.c_character,
        text = chosen,
        values = values,
        current = chosen,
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

-- The companions, the one heard of last first, each with their latest event.
-- The time comes first: a long event is cut off at the row's end, the time never.
local function ChronicleCompanions(companions)
    local people = {}
    for _, companion in ipairs(companions) do
        local last = companion.last
        local line = last and (TimeOrDay(last.t) .. "  ·  " .. ns.ChronicleService.Text(last, true)) or nil
        people[#people + 1] = Person(companion, line)
    end
    return {
        kind = "people",
        title = L.c_companions,
        note = tostring(#people),
        hint = L.c_rail_filter,
        people = people,
        onSelect = SelectCompanion,
    }
end

-- The professions of the character that is playing, or nil.
local function ChronicleCrafts()
    local bars = {}
    for _, profession in ipairs(ns.ChronicleService.Professions()) do
        if profession.name then
            bars[#bars + 1] = { label = profession.name, value = profession.rank, max = profession.max }
        end
    end
    if #bars == 0 then
        return nil
    end
    return { kind = "bars", title = L.c_crafts, bars = bars }
end

-- One card per companion: who they are, and what they told about themselves.
local function ChronicleBriefs(companions)
    local cards = {}
    for _, companion in ipairs(companions) do
        local card = Person(companion)
        card.kind, card.onSelect, card.empty = "brief", SelectCompanion, L.c_no_profile
        local profile = companion.profile
        if profile and type(profile.stats) == "table" then
            card.stats = {}
            for _, id in ipairs(ns.ChronicleService.STATISTICS) do
                local value = tonumber(profile.stats[id])
                card.stats[#card.stats + 1] = { value = value and Number(value) or "-", label = L["c_stat_" .. id] }
            end
        end
        cards[#cards + 1] = card
    end
    if #cards == 0 then
        return { { kind = "note", title = L.c_profiles, text = L.c_profiles_empty } }
    end
    return cards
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
                built = { UI.ChronicleBook(wanted, O.chronicleWho, O.chroniclePages) }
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
                return { { items = { O.chronicleWho and CHRONICLE_EMPTY_WHO_ITEM or CHRONICLE_EMPTY_ITEM } } }
            end,
            book = Book,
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
            local companions = Chronicle.Companions()
            local cards = { ChronicleWeek() }
            if #companions > 0 then
                cards[2] = ChronicleCompanions(companions)
            end
            return cards
        end, true),
        Tab("mine", function(entry)
            local character = JourneyCharacter()
            -- An entry from before characters were noted counts as the one playing.
            return Chronicle.IsOwn(entry) and (not character or (entry.c or Chronicle.Character()) == character)
        end, function()
            local characters = DrawnCharacters()
            local cards = {}
            if #characters > 1 then
                cards[1] = JourneyChoice(characters)
            end
            cards[#cards + 1] = ChronicleWeek()
            cards[#cards + 1] = ChronicleCrafts()
            return cards
        end),
        Tab("companions", function(entry)
            return not Chronicle.IsOwn(entry)
        end, function()
            return ChronicleBriefs(Chronicle.Companions())
        end, true),
    }, record
end

-- Above the chronicle's book (a tab with a rail): the companion it is
-- narrowed to, with the way back, and the choice of character on My journey.
-- Returns where the content goes on; without content it only hides the bars.
function O.ChronicleBars(content, tab)
    local window = O.window
    local y = 0
    -- Narrowed to a companion, the book says so above it, with the way back.
    if content and O.chronicleWho then
        local bar = window.bookFilter
        if not bar then
            bar = CreateFrame("Frame", nil, content)
            bar:SetSize(O.BOOK_W, 28)
            bar.text = UI.Text(bar, 12, "textDim", "medium")
            bar.text:SetPoint("LEFT", 2, 0)
            bar.text:SetJustifyV("MIDDLE")
            bar.clear = UI.Button(bar, function()
                SelectCompanion(O.chronicleWho)
            end, "secondary")
            bar.clear:SetPoint("LEFT", bar.text, "RIGHT", 6, 0)
            -- What you did together is the fellow travellers' to tell.
            bar.toStory = UI.Button(bar, function()
                O.ShowStoryOf(bar.guid)
            end, "secondary")
            bar.toStory:SetPoint("LEFT", bar.clear, "RIGHT", 4, 0)
            window.bookFilter = bar
        end
        bar.text:SetText(L.c_only_who:format(ns.ChronicleService.Label({ who = O.chronicleWho })))
        bar.clear:SetLabel(L.c_show_all)
        bar.guid = ns:IsCategoryEnabled("fellows") and ns.FellowService.Find(O.chronicleWho) or nil
        bar.toStory:SetLabel(L.ui_fellow_story)
        bar.toStory:SetShown(bar.guid ~= nil)
        bar:ClearAllPoints()
        bar:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)
        bar:Show()
        y = 40
    elseif window.bookFilter then
        window.bookFilter:Hide()
    end
    -- My journey with more than one character: one of them, or all.
    local characters = content and tab.journey and DrawnCharacters() or nil
    if characters and #characters > 1 then
        local bar = window.journeyFilter
        if not bar then
            bar = CreateFrame("Frame", nil, content)
            bar:SetSize(O.BOOK_W, 28)
            bar.all = UI.Button(bar, function()
                ShowCharacters(O.journeyCharacter, true)
            end, "secondary")
            bar.all:SetPoint("LEFT", 0, 0)
            bar.only = UI.Button(bar, function()
                ShowCharacters(O.journeyCharacter, false)
            end, "secondary")
            bar.only:SetPoint("LEFT", bar.all, "RIGHT", 4, 0)
            window.journeyFilter = bar
        end
        bar.only:SetLabel(L.c_only_character:format(O.journeyCharacter or characters[1]))
        bar.all:SetLabel(L.c_all_characters)
        bar.only:SetTone(not O.journeyAll and "accent" or nil)
        bar.all:SetTone(O.journeyAll and "accent" or nil)
        bar:ClearAllPoints()
        bar:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)
        bar:Show()
        y = 40
    elseif window.journeyFilter then
        window.journeyFilter:Hide()
    end
    return y
end

O.WEEK, O.JourneyCharacter = WEEK, JourneyCharacter
