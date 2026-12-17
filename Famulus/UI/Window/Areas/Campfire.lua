-- The campfire's page: the tab "Fellows", a fellow's story, tidying up.

local _, ns = ...
local L = ns.L
local UI = ns.UI
local O = UI.Options

local Sessions = UI.BookSessions
local CONTENT_W, layouts, selectedTabs, CategoryTab = O.CONTENT_W, O.layouts, O.selectedTabs, O.CategoryTab
local fellowSort = "last" -- order of the fellows' list: "last" or "time"

---------------------------------------------------------------------------
-- Fellows: the players the player was in a group with. Two tabs
-- list them, by the last time together and by the time spent together; a
-- third holds the switches. A click on someone gives them an alias.
---------------------------------------------------------------------------

local FELLOW_ROWS = O.FELLOW_ROWS -- people in the list; the search finds all of them
local FELLOW_CARD_W, FELLOW_GAP = 320, 20 -- the person's card beside their story
-- A fellow's story: their card on the left, the book beside it.
local FELLOW_BOOK_W = CONTENT_W - FELLOW_CARD_W - FELLOW_GAP
local FELLOW_ACTIONS -- the card's buttons, see below

local FELLOW_EMPTY_ITEM = {
    kind = "info", statusIcon = "fire", settings = "campfire", setting = "rememberFellows",
    label = function()
        return L.ui_fellow_empty
    end,
    desc = function()
        return L.ui_fellow_empty_desc
    end,
}

-- "today", "yesterday" or "on <date>", to stand in a sentence.
local function When(timestamp, now)
    local key = Sessions.DayKey(timestamp)
    if key == Sessions.DayKey(now) then
        return L.ui_fellow_today
    elseif key == Sessions.DayKey(now - 86400) then
        return L.ui_fellow_yesterday
    end
    return L.ui_fellow_on:format(Sessions.DayTitle(key))
end

-- "2 h 10 min", "25 min", or nil below a minute.
local function Duration(seconds)
    local minutes = math.floor(seconds / 60)
    if minutes < 1 then
        return nil
    elseif minutes < 60 then
        return L.ui_fellow_minutes:format(minutes)
    end
    return L.ui_fellow_hours:format(math.floor(minutes / 60), minutes % 60)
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
local function FellowDesc(guid, person)
    local Fellows = ns.FellowService
    local now = time()
    local parts = {}
    if ns.AliasService.Get(person.name) then
        parts[#parts + 1] = person.name
    end
    local level, class = tonumber(person.level), ClassName(person.class)
    if level and class then
        parts[#parts + 1] = L.ui_fellow_level_class:format(level, class)
    elseif level then
        parts[#parts + 1] = L.c_p_level:format(level)
    end
    if Fellows.IsTogether(guid) then
        parts[#parts + 1] = L.ui_fellow_now
    elseif type(person.zone) == "string" then
        parts[#parts + 1] = L.ui_fellow_last:format(When(person.last, now), person.zone)
    else
        parts[#parts + 1] = L.ui_fellow_last_nowhere:format(When(person.last, now))
    end
    parts[#parts + 1] = L.ui_fellow_times:format(tonumber(person.times) or 1)
    parts[#parts + 1] = Duration(Fellows.Seconds(guid, person, now))
    local bosses = tonumber(person.bosses) or 0
    if bosses > 0 then
        parts[#parts + 1] = ns.Plural("ui_fellow_bosses", bosses):format(bosses)
    end
    -- Where it began, unless that was the same day.
    local first = tonumber(person.first)
    if first and Sessions.DayKey(first) ~= Sessions.DayKey(person.last) then
        if type(person.firstZone) == "string" then
            parts[#parts + 1] = L.ui_fellow_first:format(When(first, now), person.firstZone)
        else
            parts[#parts + 1] = L.ui_fellow_first_nowhere:format(When(first, now))
        end
    end
    return table.concat(parts, "  ·  ")
end

local function Forget(guid)
    local person = ns.FellowService.Person(guid)
    if not person then return end
    UI.Confirm("ui_forget_title", function()
        return L.ui_forget_history:format(person.name)
    end, "ui_fellow_forget", function()
        if ns.FellowService.Person(guid) ~= person then return end
        local name = ns.FellowService.Forget(guid)
        if name then
            ns:Notify(L.msg_fellow_forgotten:format(name))
            UI.Feedback("success", "ui_feedback_forgotten")
        end
    end)
end

local function FellowItem(guid, person)
    return {
        kind = "fellow",
        open = function()
            ns:EditAlias(person.name)
        end,
        remove = function()
            Forget(guid)
        end,
        label = function()
            return ns.AliasService.Get(person.name) or person.name
        end,
        desc = function()
            return FellowDesc(guid, person)
        end,
    }
end

-- Sort orders: the ones in the group now first, then the last time together;
-- or the time spent together. Ties go by name and GUID, so the order is stable.
local function Tiebreak(a, b)
    return (a.person.name .. a.guid) < (b.person.name .. b.guid)
end

local function ByLast(a, b)
    local Fellows = ns.FellowService
    local togetherA, togetherB = Fellows.IsTogether(a.guid), Fellows.IsTogether(b.guid)
    if togetherA ~= togetherB then
        return togetherA
    elseif a.person.last ~= b.person.last then
        return a.person.last > b.person.last
    end
    return Tiebreak(a, b)
end

local function ByTime(a, b, now)
    local Fellows = ns.FellowService
    local secondsA, secondsB = Fellows.Seconds(a.guid, a.person, now), Fellows.Seconds(b.guid, b.person, now)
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
local function FellowPerson(guid, person, now)
    local Fellows = ns.FellowService
    local seconds = Fellows.Seconds(guid, person, now)
    local tier, progress, toNext = Fellows.Tier(seconds)
    local alias = ns.AliasService.Get(person.name)
    local level, class = tonumber(person.level), ClassWord(person.class)
    local together = Fellows.IsTogether(guid)
    local times, bosses = tonumber(person.times) or 1, tonumber(person.bosses) or 0
    local timeText = Duration(seconds) or L.ui_fellow_minutes:format(0)

    local stats = { timeText, L.ui_fellow_times_short:format(times) }
    if bosses > 0 then
        stats[#stats + 1] = ns.Plural("ui_fellow_bosses", bosses):format(bosses)
    end
    local last
    if together then
        last = L.ui_fellow_now
    elseif type(person.zone) == "string" then
        last = L.ui_fellow_last:format(When(person.last, now), person.zone)
    else
        last = L.ui_fellow_last_nowhere:format(When(person.last, now))
    end
    local first = tonumber(person.first)
    local firstText
    if first and type(person.firstZone) == "string" then
        firstText = Capital(L.ui_fellow_first:format(When(first, now), person.firstZone))
    elseif first then
        firstText = Capital(L.ui_fellow_first_nowhere:format(When(first, now)))
    end
    return {
        guid = guid,
        person = person,
        seconds = seconds,
        name = alias or person.name,
        realName = alias and person.name or nil,
        classFile = person.class,
        levelClass = level and class and L.ui_fellow_level_class:format(level, class)
            or level and L.c_p_level:format(level) or class or "",
        tier = tier,
        progress = progress,
        nextText = toNext and L.ui_bond_next:format(Duration(toNext) or L.ui_fellow_minutes:format(1)),
        timeText = timeText,
        hours = math.floor(seconds / 3600),
        minutes = math.floor(seconds / 60) % 60,
        statsText = table.concat(stats, "  ·  "),
        times = times,
        bosses = bosses,
        together = together,
        lastText = Capital(last),
        lastShort = together and L.ui_fellow_now_short or Capital(When(person.last, now)),
        firstText = firstText,
        -- The card puts the player's level then on a line of its own: "at level 31".
        firstLevelText = first and tonumber(person.firstLevel) and L.ui_fellow_met_detail:format(tonumber(person.firstLevel)) or nil,
        sinceText = first and L.ui_fellow_since:format(Sessions.DayTitle(Sessions.DayKey(first))) or nil,
        whisper = ns.ChatService.CanWhisper(),
    }
end

-- A made-up person (FellowService.SamplePerson) as the overview shows them:
-- the picture of the fellows' settings (UI/Previews/).
function UI.FellowSample(person)
    return FellowPerson("sample:" .. person.name, person, time())
end

-- "10:40 to 12:50"
local function Span(from, to)
    return L.ui_fellow_span:format(ns.FormatTime(from), ns.FormatTime(to))
end

-- The fellows' books, one chapter per session of play as in the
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
        event.content = event.content or UI.FellowCard
        chapter.events[#chapter.events + 1] = event
        chapter.start = math.min(chapter.start, event.from)
        chapter.seconds = chapter.seconds + (event.seconds or 0)
    end
    for _, each in ipairs(chapters) do
        Sessions.SetHeading(each, each.start, each.finish, now)
        each.sub = each.seconds > 0 and L.ui_fellow_day_time:format(Duration(each.seconds) or L.ui_fellow_minutes:format(0)) or nil
        each.start, each.finish, each.seconds = nil, nil, nil
    end
    return chapters, limit ~= nil and #events > limit
end

-- A fellow's story as a book: one chapter per session of play,
-- the newest first, down to the first meeting. It tells only what you did
-- together, from the fellows' own records; what the person did
-- on their own is the chronicle's to tell. Returns the person (as in the
-- overview) and the chapters, or nil if they are gone.
local function FellowStory(guid)
    local Fellows = ns.FellowService
    local person = Fellows.Person(guid)
    if not person then
        return nil
    end
    local now = time()
    local milestones = Fellows.Milestones(guid, person, now)
    local events = {}
    local first = tonumber(person.first)
    if first then
        events[1] = {
            kind = "bond",
            big = true,
            title = L.ui_fellow_met,
            detail = person.firstLevel and L.ui_fellow_met_detail:format(person.firstLevel) or nil,
            when = ns.FormatTime(first),
            t = first,
            from = first,
        }
    end

    -- A stretch together per day; a session over midnight is one stretch.
    -- shortcut: the day log keeps only a day's first and last moment, so two sessions on one day stay one; read the groups (FellowService.Groups) to tell them apart.
    local stretch
    for _, day in ipairs(Fellows.Days(person)) do
        -- A boss counted before any time: noon of its day.
        local noon = time({ year = math.floor(day.key / 10000), month = math.floor(day.key / 100) % 100, day = day.key % 100, hour = 12 })
        local from, to = day.f or noon, day.l or noon
        -- Named bosses get a card each; the others (a raid, or more than a
        -- day keeps) are counted on the stretch's line.
        local unnamed = math.max(0, day.b - #day.k)
        if stretch and stretch.timed and day.l and stretch.from - day.l < Sessions.GAP then
            stretch.from, stretch.seconds, stretch.unnamed = from, stretch.seconds + day.s, stretch.unnamed + unnamed
        else
            stretch = { kind = "fellow", from = from, t = to, seconds = day.s, unnamed = unnamed, zone = day.z, timed = day.f ~= nil }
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
                title = L.ui_fellow_tier_up:format(ns.Lower(L["ui_bond_" .. tier])),
                t = to,
                from = to,
            }
        end
    end
    for _, event in ipairs(events) do
        if event.kind == "fellow" then
            local unnamed = event.unnamed
            local bosses = unnamed > 0 and ns.Plural("ui_fellow_bosses", unnamed):format(unnamed) or nil
            local span = event.timed and Span(event.from, event.t) or nil
            event.title = event.zone and L.ui_group_title:format(event.zone) or L.ui_fellow_together
            event.detail = span and bosses and (span .. "  ·  " .. bosses) or span or bosses
            event.unnamed, event.zone, event.timed = nil, nil, nil
        end
    end
    table.sort(events, function(a, b)
        return a.t > b.t
    end)
    local chapters = SessionChapters(events, now)
    local shown = FellowPerson(guid, person, now)
    -- Their own events are the chronicle's; the card leads there if it has any.
    shown.chronicle = ns:IsCategoryEnabled("chronicle") and ns.ChronicleService.Who(person.name) or nil
    return shown, chapters
end

-- A person has two books: their own events in the chronicle, and what you
-- did together among the fellows. These lead from one to the other.
local function ShowChronicleOf(who)
    O.SelectPage("chronicle")
    selectedTabs.chronicle = "friends"
    O.chronicleWho, O.chroniclePages = who, nil
    O.Render()
end

local function ShowStoryOf(guid)
    local tab = O.CurrentTab().id
    if tab == "readiness" or tab == "nearby" then
        -- Keep the filter and any unfinished plan while reading the story.
        local grid = tab == "readiness" and O.window.readyGrid
        O.storyReturn = {
            page = O.currentPage, tab = tab, scroll = O.window.scroll:GetVerticalScroll(),
            campfireTab = selectedTabs.campfire,
            guid = guid, offset = grid and grid.offsets[guid],
        }
        O.currentPage = "campfire"
    else
        O.SelectPage("campfire")
    end
    selectedTabs.campfire = "fellows"
    O.fellowStory = guid
    O.Render()
end

-- What the buttons on a fellow's card do, in the overview and
-- beside their story.
FELLOW_ACTIONS = {
    onChronicle = ShowChronicleOf,
    onStory = function(guid)
        O.fellowStory = guid
        O.Render()
    end,
    onAlias = function(guid)
        local person = ns.FellowService.Person(guid)
        if person then
            ns:EditAlias(person.name)
        end
    end,
    -- The chat box opens with a whisper to them; they may be offline, then
    -- the game says so when it is sent.
    onWhisper = function(guid)
        local person = ns.FellowService.Person(guid)
        if person then
            ns.ChatService.Whisper(person.name)
        end
    end,
    onForget = Forget,
}

-- The overview's model: the three with the most time together, everyone
-- else sorted by the chosen order, and the person on the card.
local function FellowModel()
    local list, now = ns.FellowService.List(), time()
    if #list == 0 then
        return nil
    end
    table.sort(list, function(a, b)
        return ByTime(a, b, now)
    end)
    local model = { top = {}, rest = {}, more = 0, sort = fellowSort }
    local others = {}
    for index, each in ipairs(list) do
        if index <= 3 then
            model.top[index] = FellowPerson(each.guid, each.person, now)
        else
            others[#others + 1] = each
        end
    end
    table.sort(others, function(a, b)
        if fellowSort == "time" then
            return ByTime(a, b, now)
        end
        return ByLast(a, b)
    end)
    for index, each in ipairs(others) do
        if index > FELLOW_ROWS then
            model.more = #others - FELLOW_ROWS
            break
        end
        model.rest[index] = FellowPerson(each.guid, each.person, now)
    end
    model.sortValues = {
        { value = "last", text = L.ui_fellow_sort_last },
        { value = "time", text = L.ui_fellow_sort_time },
    }
    model.onChoose = FELLOW_ACTIONS.onStory -- a click opens the person's story
    model.onSort = function(value)
        fellowSort = value
        O.Render()
    end
    for key, action in pairs(FELLOW_ACTIONS) do
        model[key] = action
    end
    return model
end

-- The tab "Fellows": tiles, list and card, drawn by UI.FellowOverview. The
-- search looks through everyone as plain person rows.
local function FellowsTab()
    return {
        id = "fellows",
        category = "campfire",
        label = function()
            return L.ui_tab_fellows
        end,
        settings = {},
        fellows = FellowModel,
        blocks = function()
            if ns.FellowService.Count() == 0 then
                return { { items = { FELLOW_EMPTY_ITEM } } }
            end
            return {}
        end,
        search = function()
            local list, items = ns.FellowService.List(), {}
            for _, each in ipairs(list) do
                items[#items + 1] = FellowItem(each.guid, each.person)
            end
            return { { items = items } }
        end,
    }
end

-- Tidying up: whoever on the list is neither a friend nor in the guild,
-- or no longer, goes in one go. The row names them; like reset, the button
-- asks first.
local TIDY_NAMES = 5 -- names the row lists; the others it counts
local function Tidy(tidyShown)
    -- A fresh look: the list on screen may be a while old. If a list has
    -- gone missing since (Battle.net lost, say), nobody goes, and the row
    -- says what it waits for. Otherwise only who was counted when asking
    -- goes, and only if still no friend: never someone the row did not
    -- count.
    local check, ready = ns.SocialService.Circle()
    if not ready then
        UI.Feedback("warning", "ui_state_unavailable")
        O.Render()
        return
    end
    local removed = ns.FellowService.RemoveOutsiders(check, tidyShown)
    if removed > 0 then
        ns:Notify(ns.Plural("msg_fellow_tidied", removed):format(removed))
        UI.Feedback("success", "msg_fellow_tidied", removed)
    else
        UI.Feedback("info", "ui_feedback_unchanged")
    end
    O.RefreshState(false)
end

-- What the row says while a list it compares with is not there yet.
local TIDY_WAIT = {
    friends = "ui_fellow_tidy_wait_friends",
    guild = "ui_fellow_tidy_wait_guild",
    battlenet = "ui_fellow_tidy_wait_battlenet",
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
            outsiders = ready and ns.FellowService.Outsiders(check) or {}
        end
        return outsiders
    end
    local item
    item = {
        kind = "action",
        id = "tidy",
        icon = "trash",
        preview = "tidy",
        summaryKey = "ui_fellow_tidy_short",
        waiting = function()
            Look()
            if not ready and waiting ~= "battlenet" then return waiting end
        end,
        label = function()
            return L.ui_fellow_tidy
        end,
        desc = function()
            Look()
            if not ready then
                return L[TIDY_WAIT[waiting]]
            elseif #outsiders == 0 then
                return L.ui_fellow_tidy_none
            end
            local names = {}
            for index = 1, math.min(#outsiders, TIDY_NAMES) do
                local person = outsiders[index].person
                names[index] = ns.AliasService.Get(person.name) or person.name
            end
            local list = table.concat(names, ", ")
            if #outsiders > TIDY_NAMES then
                local more = #outsiders - TIDY_NAMES
                list = ns.Plural("ui_fellow_tidy_more", more):format(list, more)
            end
            return ns.Plural("ui_fellow_tidy_some", #outsiders):format(#outsiders, list)
        end,
        -- The search looks for the deed, not for the names it lists.
        find = function()
            return L.ui_fellow_tidy .. " " .. L.ui_fellow_tidy_title .. " " .. L.ui_action_remove
        end,
        button = function()
            return L.ui_action_remove
        end,
        usable = function()
            return #Look() > 0
        end,
        click = function()
            local shown = {}
            for _, each in ipairs(Look()) do shown[each.guid] = true end
            UI.Confirm("ui_fellow_tidy_confirm", item.desc, "ui_action_remove", function()
                Tidy(shown)
            end)
        end,
    }
    return item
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
        blocks[#blocks + 1] = { title = L.ui_fellow_tidy_title, items = { TidyItem() } }
        return blocks
    end
    return { O.NearbyTab(), FellowsTab() }, record
end

-- Draws a fellow's story (their card at the left of the content,
-- `top` down from the window's top, the book beside it) or the overview, or
-- hides them. Returns where the content goes on.
function O.DrawFellows(content, y, width, top, storyPerson, storyChapters, overview)
    local window = O.window
    if storyPerson then
        if not window.fellowBook then
            window.fellowBook = UI.SingleRowBook(content, FELLOW_BOOK_W)
        end
        if not window.fellows then
            window.fellows = UI.FellowOverview(content, window, FELLOW_CARD_W)
        end
        window.fellowBook:ClearAllPoints()
        window.fellowBook:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
        y = y + window.fellowBook:SetChapters(storyChapters)
        window.fellowBook:Show()
        local card = window.fellows.card
        window.fellows:SetCard(storyPerson, FELLOW_ACTIONS)
        card:ClearAllPoints()
        card:SetPoint("TOPLEFT", window, "TOPLEFT", O.SIDEBAR + O.PAD, -top)
        card:SetPoint("BOTTOMLEFT", window, "BOTTOMLEFT", O.SIDEBAR + O.PAD, 18)
        card:Show()
    elseif window.fellowBook then
        window.fellowBook:Hide()
    end

    if overview then
        if not window.fellows then
            window.fellows = UI.FellowOverview(content, window, FELLOW_CARD_W)
        end
        local fellows = window.fellows
        fellows:ClearAllPoints()
        fellows:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
        y = y + fellows:SetModel(overview, width)
        fellows:Show()
        fellows.card:SetShown(storyPerson ~= nil)
    elseif window.fellows then
        window.fellows:Hide()
        window.fellows.card:SetShown(storyPerson ~= nil)
    end
    return y
end

O.FELLOW_ASIDE = FELLOW_CARD_W + FELLOW_GAP
O.Duration, O.Span, O.SessionChapters, O.ClassWord = Duration, Span, SessionChapters, ClassWord
O.FellowStory, O.ShowStoryOf = FellowStory, ShowStoryOf
