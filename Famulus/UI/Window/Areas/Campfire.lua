-- The campfire's page: the tab "Companions", a companion's story, tidying up.

local _, ns = ...
local L = ns.L
local UI = ns.UI
local O = UI.Options

local Sessions = UI.BookSessions
local CONTENT_W, layouts, selectedTabs, CategoryTab = O.CONTENT_W, O.layouts, O.selectedTabs, O.CategoryTab
local companionSort = "last" -- order of the companions' list: "last" or "time"
local tidyToken = 0

---------------------------------------------------------------------------
-- Companions: the players the player was in a group with. Two tabs
-- list them, by the last time together and by the time spent together; a
-- third holds the switches. A click on someone gives them an alias.
---------------------------------------------------------------------------

local COMPANION_ROWS = O.COMPANION_ROWS -- people in the list; the search finds all of them
local COMPANION_CARD_W, COMPANION_GAP = 320, 20 -- the person's card beside their story
-- A companion's story: their card on the left, the book beside it.
local COMPANION_BOOK_W = CONTENT_W - COMPANION_CARD_W - COMPANION_GAP
local COMPANION_ACTIONS -- the card's buttons, see below

local COMPANION_EMPTY_ITEM = {
    kind = "info",
    label = function()
        return L.ui_companion_empty
    end,
    desc = function()
        return L.ui_companion_empty_desc
    end,
}

-- "today", "yesterday" or "on <date>", to stand in a sentence.
local function When(timestamp, now)
    local key = Sessions.DayKey(timestamp)
    if key == Sessions.DayKey(now) then
        return L.ui_companion_today
    elseif key == Sessions.DayKey(now - 86400) then
        return L.ui_companion_yesterday
    end
    return L.ui_companion_on:format(Sessions.DayTitle(key))
end

-- "2 h 10 min", "25 min", or nil below a minute.
local function Duration(seconds)
    local minutes = math.floor(seconds / 60)
    if minutes < 1 then
        return nil
    elseif minutes < 60 then
        return L.ui_companion_minutes:format(minutes)
    end
    return L.ui_companion_hours:format(math.floor(minutes / 60), minutes % 60)
end

-- The class in the client's language, from the game's file name ("MAGE").
local function ClassName(file)
    local names = LOCALIZED_CLASS_NAMES_MALE
    local name = type(file) == "string" and type(names) == "table" and names[file]
    return type(name) == "string" and name or nil
end

-- The same in the class's colour, for a line that shows it. Not for what the
-- search reads: it would find the colour code.
local function ClassWord(file)
    return UI.Colored("class" .. tostring(file), ClassName(file))
end

-- Who they are, when and where you were together, and how much.
local function CompanionDesc(guid, person)
    local Companions = ns.CompanionService
    local now = time()
    local parts = {}
    if ns.AliasService.Get(person.name) then
        parts[#parts + 1] = person.name
    end
    local level, class = tonumber(person.level), ClassName(person.class)
    if level and class then
        parts[#parts + 1] = L.ui_companion_level_class:format(level, class)
    elseif level then
        parts[#parts + 1] = L.c_p_level:format(level)
    end
    if Companions.IsTogether(guid) then
        parts[#parts + 1] = L.ui_companion_now
    elseif type(person.zone) == "string" then
        parts[#parts + 1] = L.ui_companion_last:format(When(person.last, now), person.zone)
    else
        parts[#parts + 1] = L.ui_companion_last_nowhere:format(When(person.last, now))
    end
    parts[#parts + 1] = L.ui_companion_times:format(tonumber(person.times) or 1)
    parts[#parts + 1] = Duration(Companions.Seconds(guid, person, now))
    local bosses = tonumber(person.bosses) or 0
    if bosses > 0 then
        parts[#parts + 1] = ns.Plural("ui_companion_bosses", bosses):format(bosses)
    end
    -- Where it began, unless that was the same day.
    local first = tonumber(person.first)
    if first and Sessions.DayKey(first) ~= Sessions.DayKey(person.last) then
        if type(person.firstZone) == "string" then
            parts[#parts + 1] = L.ui_companion_first:format(When(first, now), person.firstZone)
        else
            parts[#parts + 1] = L.ui_companion_first_nowhere:format(When(first, now))
        end
    end
    return table.concat(parts, "  ·  ")
end

local function CompanionItem(guid, person)
    return {
        kind = "companion",
        open = function()
            ns:EditAlias(person.name)
        end,
        remove = function()
            local name = ns.CompanionService.Forget(guid)
            if name then
                ns:Notify(L.msg_companion_forgotten:format(name))
            end
        end,
        label = function()
            return ns.AliasService.Get(person.name) or person.name
        end,
        desc = function()
            return CompanionDesc(guid, person)
        end,
    }
end

-- Sort orders: the ones in the group now first, then the last time together;
-- or the time spent together. Ties go by name and GUID, so the order is stable.
local function Tiebreak(a, b)
    return (a.person.name .. a.guid) < (b.person.name .. b.guid)
end

local function ByLast(a, b)
    local Companions = ns.CompanionService
    local togetherA, togetherB = Companions.IsTogether(a.guid), Companions.IsTogether(b.guid)
    if togetherA ~= togetherB then
        return togetherA
    elseif a.person.last ~= b.person.last then
        return a.person.last > b.person.last
    end
    return Tiebreak(a, b)
end

local function ByTime(a, b, now)
    local Companions = ns.CompanionService
    local secondsA, secondsB = Companions.Seconds(a.guid, a.person, now), Companions.Seconds(b.guid, b.person, now)
    if secondsA ~= secondsB then
        return secondsA > secondsB
    elseif a.person.times ~= b.person.times then
        return a.person.times > b.person.times
    end
    return Tiebreak(a, b)
end

-- "Kennengelernt ...": a sentence fragment as the start of a line.
local Capital = ns.Capital

-- One person as the overview shows them; all texts made here.
local function CompanionPerson(guid, person, now)
    local Companions = ns.CompanionService
    local seconds = Companions.Seconds(guid, person, now)
    local tier, progress, toNext = Companions.Tier(seconds)
    local alias = ns.AliasService.Get(person.name)
    local level, class = tonumber(person.level), ClassWord(person.class)
    local together = Companions.IsTogether(guid)
    local times, bosses = tonumber(person.times) or 1, tonumber(person.bosses) or 0
    local timeText = Duration(seconds) or L.ui_companion_minutes:format(0)

    local stats = { timeText, L.ui_companion_times_short:format(times) }
    if bosses > 0 then
        stats[#stats + 1] = ns.Plural("ui_companion_bosses", bosses):format(bosses)
    end
    local last
    if together then
        last = L.ui_companion_now
    elseif type(person.zone) == "string" then
        last = L.ui_companion_last:format(When(person.last, now), person.zone)
    else
        last = L.ui_companion_last_nowhere:format(When(person.last, now))
    end
    local first = tonumber(person.first)
    local firstText
    if first and type(person.firstZone) == "string" then
        firstText = Capital(L.ui_companion_first:format(When(first, now), person.firstZone))
    elseif first then
        firstText = Capital(L.ui_companion_first_nowhere:format(When(first, now)))
    end
    return {
        guid = guid,
        person = person,
        seconds = seconds,
        name = alias or person.name,
        realName = alias and person.name or nil,
        classFile = person.class,
        levelClass = level and class and L.ui_companion_level_class:format(level, class)
            or level and L.c_p_level:format(level) or class or "",
        tier = tier,
        progress = progress,
        nextText = toNext and L.ui_bond_next:format(Duration(toNext) or L.ui_companion_minutes:format(1)),
        timeText = timeText,
        hours = math.floor(seconds / 3600),
        minutes = math.floor(seconds / 60) % 60,
        statsText = table.concat(stats, "  ·  "),
        times = times,
        bosses = bosses,
        together = together,
        lastText = Capital(last),
        lastShort = together and L.ui_companion_now_short or Capital(When(person.last, now)),
        firstText = firstText,
        -- The card puts the player's level then on a line of its own: "at level 31".
        firstLevelText = first and tonumber(person.firstLevel) and L.ui_companion_met_detail:format(tonumber(person.firstLevel)) or nil,
        sinceText = first and L.ui_companion_since:format(Sessions.DayTitle(Sessions.DayKey(first))) or nil,
        whisper = ns.ChatService.CanWhisper(),
    }
end

-- A made-up person (CompanionService.SamplePerson) as the overview shows them:
-- the picture of the companions' settings (UI/Previews/).
function UI.CompanionSample(person)
    return CompanionPerson("sample:" .. person.name, person, time())
end

-- "10:40 to 12:50"
local function Span(from, to)
    return L.ui_companion_span:format(ns.FormatTime(from), ns.FormatTime(to))
end

-- The companions' books, one chapter per session of play as in the
-- chronicle. events: the newest first, each from `from` to `t`; their
-- `seconds` add up to the time together in the heading. Returns the
-- chapters and true if events beyond `limit` were left out.
local function SessionChapters(events, now, limit)
    local chapters, chapter = {}, nil
    for index, event in ipairs(events) do
        if limit and index > limit then
            break
        end
        if not chapter or chapter.start - event.t >= Sessions.GAP then
            chapter = { events = {}, start = event.from, finish = event.t, seconds = 0 }
            chapters[#chapters + 1] = chapter
        end
        event.content = event.content or UI.CompanionCard
        chapter.events[#chapter.events + 1] = event
        chapter.start = math.min(chapter.start, event.from)
        chapter.seconds = chapter.seconds + (event.seconds or 0)
    end
    for _, each in ipairs(chapters) do
        Sessions.SetHeading(each, each.start, each.finish, now)
        each.sub = each.seconds > 0 and L.ui_companion_day_time:format(Duration(each.seconds) or L.ui_companion_minutes:format(0)) or nil
        each.start, each.finish, each.seconds = nil, nil, nil
    end
    return chapters, limit ~= nil and #events > limit
end

-- A companion's story as a book: one chapter per session of play,
-- the newest first, down to the first meeting. It tells only what you did
-- together, from the companions' own records; what the person did
-- on their own is the chronicle's to tell. Returns the person (as in the
-- overview) and the chapters, or nil if they are gone.
local function CompanionStory(guid)
    local Companions = ns.CompanionService
    local person = Companions.Person(guid)
    if not person then
        return nil
    end
    local now = time()
    local milestones = Companions.Milestones(guid, person, now)
    local events = {}
    local first = tonumber(person.first)
    if first then
        events[1] = {
            kind = "bond",
            big = true,
            title = L.ui_companion_met,
            detail = person.firstLevel and L.ui_companion_met_detail:format(person.firstLevel) or nil,
            when = ns.FormatTime(first),
            t = first,
            from = first,
        }
    end

    -- A stretch together per day; a session over midnight is one stretch.
    -- shortcut: the day log keeps only a day's first and last moment, so two sessions on one day stay one; read the groups (CompanionService.Groups) to tell them apart.
    local stretch
    for _, day in ipairs(Companions.Days(person)) do
        -- A boss counted before any time: noon of its day.
        local noon = time({ year = math.floor(day.key / 10000), month = math.floor(day.key / 100) % 100, day = day.key % 100, hour = 12 })
        local from, to = day.f or noon, day.l or noon
        -- Named bosses get a card each; the others (a raid, or more than a
        -- day keeps) are counted on the stretch's line.
        local unnamed = math.max(0, day.b - #day.k)
        if stretch and stretch.timed and day.l and stretch.from - day.l < Sessions.GAP then
            stretch.from, stretch.seconds, stretch.unnamed = from, stretch.seconds + day.s, stretch.unnamed + unnamed
        else
            stretch = { kind = "companion", from = from, t = to, seconds = day.s, unnamed = unnamed, zone = day.z, timed = day.f ~= nil }
            events[#events + 1] = stretch
        end
        for _, kill in ipairs(day.k) do
            local event = UI.ChronicleEvent({ k = "boss", name = kill.n, zone = kill.z, t = kill.t })
            event.t, event.from = kill.t, kill.t
            events[#events + 1] = event
        end
        local tier = milestones[day.key]
        if tier then
            events[#events + 1] = {
                kind = "bond",
                big = true,
                title = L.ui_companion_tier_up:format(ns.Lower(L["ui_bond_" .. tier])),
                t = to,
                from = to,
            }
        end
    end
    for _, event in ipairs(events) do
        if event.kind == "companion" then
            local unnamed = event.unnamed
            local bosses = unnamed > 0 and ns.Plural("ui_companion_bosses", unnamed):format(unnamed) or nil
            local span = event.timed and Span(event.from, event.t) or nil
            event.title = event.zone and L.ui_group_title:format(event.zone) or L.ui_companion_together
            event.detail = span and bosses and (span .. "  ·  " .. bosses) or span or bosses
            event.unnamed, event.zone, event.timed = nil, nil, nil
        end
    end
    table.sort(events, function(a, b)
        return a.t > b.t
    end)
    local chapters = SessionChapters(events, now)
    local shown = CompanionPerson(guid, person, now)
    -- Their own events are the chronicle's; the card leads there if it has any.
    shown.chronicle = ns:IsCategoryEnabled("chronicle") and ns.ChronicleService.Who(person.name) or nil
    return shown, chapters
end

-- A person has two books: their own events in the chronicle, and what you
-- did together among the companions. These lead from one to the other.
local function ShowChronicleOf(who)
    O.SelectPage("chronicle")
    selectedTabs.chronicle = "friends"
    O.chronicleWho, O.chroniclePages = who, nil
    O.Render()
end

local function ShowStoryOf(guid)
    O.SelectPage("campfire")
    selectedTabs.campfire = "companions"
    O.companionStory = guid
    O.Render()
end

-- What the buttons on a companion's card do, in the overview and
-- beside their story.
COMPANION_ACTIONS = {
    onChronicle = ShowChronicleOf,
    onStory = function(guid)
        O.companionStory = guid
        O.Render()
    end,
    onAlias = function(guid)
        local person = ns.CompanionService.Person(guid)
        if person then
            ns:EditAlias(person.name)
        end
    end,
    -- The chat box opens with a whisper to them; they may be offline, then
    -- the game says so when it is sent.
    onWhisper = function(guid)
        local person = ns.CompanionService.Person(guid)
        if person then
            ns.ChatService.Whisper(person.name)
        end
    end,
    onForget = function(guid)
        local name = ns.CompanionService.Forget(guid)
        if name then
            ns:Notify(L.msg_companion_forgotten:format(name))
        end
    end,
}

-- The overview's model: the three with the most time together, everyone
-- else sorted by the chosen order, and the person on the card.
local function CompanionModel()
    local list, now = ns.CompanionService.List(), time()
    if #list == 0 then
        return nil
    end
    table.sort(list, function(a, b)
        return ByTime(a, b, now)
    end)
    local model = { top = {}, rest = {}, more = 0, sort = companionSort }
    local others = {}
    for index, each in ipairs(list) do
        if index <= 3 then
            model.top[index] = CompanionPerson(each.guid, each.person, now)
        else
            others[#others + 1] = each
        end
    end
    table.sort(others, function(a, b)
        if companionSort == "time" then
            return ByTime(a, b, now)
        end
        return ByLast(a, b)
    end)
    for index, each in ipairs(others) do
        if index > COMPANION_ROWS then
            model.more = #others - COMPANION_ROWS
            break
        end
        model.rest[index] = CompanionPerson(each.guid, each.person, now)
    end
    model.sortValues = {
        { value = "last", text = L.ui_companion_sort_last },
        { value = "time", text = L.ui_companion_sort_time },
    }
    model.onChoose = COMPANION_ACTIONS.onStory -- a click opens the person's story
    model.onSort = function(value)
        companionSort = value
        O.Render()
    end
    for key, action in pairs(COMPANION_ACTIONS) do
        model[key] = action
    end
    return model
end

-- The tab "Companions": tiles, list and card, drawn by UI.CompanionOverview. The
-- search looks through everyone as plain person rows.
local function CompanionsTab()
    return {
        id = "companions",
        category = "campfire",
        label = function()
            return L.ui_tab_companions
        end,
        settings = {},
        companions = CompanionModel,
        -- Who is at the campfire (UI/Window/Areas/Readiness.lua), above the rest.
        strip = function()
            return O.ReadinessStrip()
        end,
        blocks = function()
            if ns.CompanionService.Count() == 0 then
                return { { items = { COMPANION_EMPTY_ITEM } } }
            end
            return {}
        end,
        search = function()
            local list, items = ns.CompanionService.List(), {}
            for _, each in ipairs(list) do
                items[#items + 1] = CompanionItem(each.guid, each.person)
            end
            return { { items = items } }
        end,
    }
end

-- Tidying up: whoever on the list is neither a friend nor in the guild,
-- or no longer, goes in one go. The row names them; like reset, the button
-- asks first.
local TIDY_NAMES = 5 -- names the row lists; the others it counts
local tidyShown -- the GUIDs the row counted when its button was armed

-- shown: the outsiders the row counts right now.
local function TidyClicked(shown)
    if not O.tidyArmed then
        tidyShown = {}
        for _, each in ipairs(shown) do
            tidyShown[each.guid] = true
        end
        O.tidyArmed = true
        tidyToken = tidyToken + 1
        local token = tidyToken
        C_Timer.After(4, function()
            if token == tidyToken and O.tidyArmed then
                O.tidyArmed = false
                O.RefreshState(false)
            end
        end)
        O.RefreshState(false)
        return
    end
    O.tidyArmed = false
    -- A fresh look: the list on screen may be a while old. If a list has
    -- gone missing since (Battle.net lost, say), nobody goes, and the row
    -- says what it waits for. Otherwise only who was counted when asking
    -- goes, and only if still no friend: never someone the row did not
    -- count.
    local check, ready = ns.SocialService.Circle()
    if not ready then
        O.Render()
        return
    end
    local removed = ns.CompanionService.RemoveOutsiders(check, tidyShown or {})
    if removed > 0 then
        ns:Notify(ns.Plural("msg_companion_tidied", removed):format(removed))
    end
    O.RefreshState(false)
end

-- What the row says while a list it compares with is not there yet.
local TIDY_WAIT = {
    friends = "ui_companion_tidy_wait_friends",
    guild = "ui_companion_tidy_wait_guild",
    battlenet = "ui_companion_tidy_wait_battlenet",
}

local function TidyItem()
    -- Worked out once, when the row is shown: building the tab's blocks
    -- (the search does that for every tab, on every key) stays cheap and
    -- asks the client for no list.
    local ready, waiting, outsiders
    local function Look()
        if outsiders == nil then
            local check
            check, ready, waiting = ns.SocialService.Circle()
            outsiders = ready and ns.CompanionService.Outsiders(check) or {}
        end
        return outsiders
    end
    return {
        kind = "action",
        id = "tidy",
        icon = "trash",
        preview = "tidy",
        label = function()
            return L.ui_companion_tidy
        end,
        desc = function()
            Look()
            if not ready then
                return L[TIDY_WAIT[waiting]]
            elseif #outsiders == 0 then
                return L.ui_companion_tidy_none
            end
            local names = {}
            for index = 1, math.min(#outsiders, TIDY_NAMES) do
                local person = outsiders[index].person
                names[index] = ns.AliasService.Get(person.name) or person.name
            end
            local list = table.concat(names, ", ")
            if #outsiders > TIDY_NAMES then
                local more = #outsiders - TIDY_NAMES
                list = ns.Plural("ui_companion_tidy_more", more):format(list, more)
            end
            return ns.Plural("ui_companion_tidy_some", #outsiders):format(#outsiders, list)
        end,
        -- The search looks for the deed, not for the names it lists.
        find = function()
            return L.ui_companion_tidy .. " " .. L.ui_companion_tidy_title .. " " .. L.ui_companion_tidy_button
        end,
        button = function()
            return L.ui_companion_tidy_button
        end,
        confirm = function()
            return L.ui_companion_tidy_confirm
        end,
        armed = function()
            return O.tidyArmed
        end,
        usable = function()
            return #Look() > 0
        end,
        click = function()
            TidyClicked(Look())
        end,
    }
end

function layouts.campfire()
    local record = CategoryTab("campfire")
    record.live = true -- tidying up counts the campfire: laid out anew when it changes
    -- Below the switches, an entry to tidy the list up. It works on what is
    -- stored, so it stays while remembering is switched off.
    local switches = record.blocks
    record.blocks = function()
        local blocks = {}
        for index, block in ipairs(switches()) do
            blocks[index] = block
        end
        blocks[#blocks + 1] = { title = L.ui_companion_tidy_title, items = { TidyItem() } }
        return blocks
    end
    return {
        CompanionsTab(),
        O.GroupsTab(),
        O.ReadinessTab(),
    }, record
end

-- Draws a companion's story (their card at the left of the content,
-- `top` down from the window's top, the book beside it) or the overview, or
-- hides them. Returns where the content goes on.
function O.DrawCompanions(content, y, width, top, storyPerson, storyChapters, overview)
    local window = O.window
    if storyPerson then
        if not window.companionBook then
            window.companionBook = UI.SingleRowBook(content, COMPANION_BOOK_W)
        end
        if not window.companions then
            window.companions = UI.CompanionOverview(content, window, COMPANION_CARD_W)
        end
        window.companionBook:ClearAllPoints()
        window.companionBook:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
        y = y + window.companionBook:SetChapters(storyChapters)
        window.companionBook:Show()
        local card = window.companions.card
        window.companions:SetCard(storyPerson, COMPANION_ACTIONS)
        card:ClearAllPoints()
        card:SetPoint("TOPLEFT", window, "TOPLEFT", O.SIDEBAR + O.PAD, -top)
        card:SetPoint("BOTTOMLEFT", window, "BOTTOMLEFT", O.SIDEBAR + O.PAD, 18)
        card:Show()
    elseif window.companionBook then
        window.companionBook:Hide()
    end

    if overview then
        if not window.companions then
            window.companions = UI.CompanionOverview(content, window, COMPANION_CARD_W)
        end
        local companions = window.companions
        companions:ClearAllPoints()
        companions:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
        y = y + companions:SetModel(overview, width)
        companions:Show()
        companions.card:SetShown(storyPerson ~= nil)
    elseif window.companions then
        window.companions:Hide()
        window.companions.card:SetShown(storyPerson ~= nil)
    end
    return y
end

O.COMPANION_ASIDE = COMPANION_CARD_W + COMPANION_GAP
O.Duration, O.Span, O.SessionChapters, O.ClassWord = Duration, Span, SessionChapters, ClassWord
O.CompanionStory, O.ShowStoryOf = CompanionStory, ShowStoryOf
