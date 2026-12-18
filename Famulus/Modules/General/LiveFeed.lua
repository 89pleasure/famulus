-- Shows what friends have just experienced as a card on screen
-- (UI/Feed.lua), each kind of event with its own switch. The player's own
-- events appear only if asked for (option "own", off from the start): the
-- feed is about the others. A friend's card has a button to react to it, as
-- a click on their card in the chronicle does, while reactions are on
-- (option "reactions" of Sharing.lua); the card then closes.
--
-- With "keep" the last cards ("count", 2 to 8) stay on screen as rows:
-- "delayed" for LINGER seconds more, "always" until newer ones push them out;
-- "hide" (from the start) lets them fade out. The same event of several friends at about the same
-- time (a boss defeated together, a wipe, the same challenge) shares a card.
--
-- It listens to the chronicle, not to the game: no event, no timer of its
-- own. The cards can be moved in the game's Edit Mode or with /fam feed.

local _, ns = ...

-- The kinds of events with a switch, in the order of the window. An arrival
-- in a zone is off from the start: it happens often and is rarely news.
-- "reaction": a friend reacted to one of the player's events (Sharing.lua).
-- "joined": someone is new on Famulus (Sharing.lua).
-- "readiness": a friend's new readiness, and an interest in the player's
-- (Modules/Readiness/Readiness.lua).
local KINDS = { "level", "death", "boss", "pvpRank", "instance", "achievement", "ability", "mount", "item", "profession", "skill", "milestone", "joined", "readiness", "zone", "reaction" }
local OFF_BY_DEFAULT = { zone = true }
-- The widget settings show event chips under "kinds", each with the
-- icon of its kind (a name from UI.media, as the chronicle's cards use).
local ICONS = {
    level = "flag",
    death = "skull",
    boss = "swords",
    instance = "shield",
    pvpRank = "shield",
    achievement = "star",
    ability = "horseshoe",
    mount = "horseshoe",
    item = "chest",
    profession = "hammer",
    skill = "hammer",
    milestone = "sparkle",
    joined = "people",
    readiness = "fire",
    zone = "peaks",
    reaction = "cheer",
}

local options = {
    { key = "display", type = "select", default = "both", values = { "both", "bar", "cards" }, heading = "look" },
    { key = "quiet", type = "toggle", default = false },
    { key = "duration", type = "select", default = "normal", values = { "short", "normal", "long" }, heading = "look" },
    { key = "keep", type = "select", default = "hide", values = { "hide", "delayed", "always" }, heading = "look" },
    { key = "count", type = "select", default = 3, values = { 2, 3, 4, 5, 6, 7, 8 }, heading = "look" },
    { key = "sound", type = "toggle", default = true },
    { key = "celebrate", type = "toggle", default = true, heading = "celebrations" },
    { key = "celebratePaused", type = "toggle", default = false, heading = "celebrations", dependsOn = "celebrate" },
    { key = "own", type = "toggle", default = false, heading = "whose" },
    { key = "group", type = "select", default = "away", values = { "show", "away", "hide" }, heading = "whose" },
    { key = "bosses", type = "select", default = "first", values = { "first", "all", "cleared" }, heading = "which" },
}
for _, kind in ipairs(KINDS) do
    options[#options + 1] = { key = kind, type = "toggle", default = not OFF_BY_DEFAULT[kind], group = "kinds", icon = ICONS[kind] }
end

local feed = ns:NewFeature({
    id = "liveFeed",
    category = "general",
    icon = "bell", -- its entry in the settings (UI.media)
    preview = "feed", -- its picture there (UI/Previews/Chronicle.lua)
    default = true,
    options = options,
})

feed.KINDS = KINDS
feed.SECONDS = { short = 4, normal = 7, long = 12 }
-- Seconds a row stays with "delayed" once its time is up; the texts
-- o_liveFeed_keep_desc name the number in every language.
feed.LINGER = 30

-- How many cards stay, and how long (UI.Feed.SetKeep); none with "hide".
function feed:Keep()
    local Feed = ns.UI and ns.UI.Feed
    if not Feed then
        return
    end
    local keep = self.enabled and self:Get("keep")
    if keep == "delayed" or keep == "always" then
        Feed.SetKeep(tonumber(self:Get("count")) or 3, keep == "delayed" and self.LINGER or nil)
    else
        Feed.SetKeep(nil)
    end
end

local listening = false

-- A soft double click comes with a card (UI.Feed.Chime), unless switched off.
function feed:Chime()
    local Feed = ns.UI and ns.UI.Feed
    if self:Get("sound") == true and Feed then
        Feed.Chime()
    end
end

-- Shows the card story() makes. In developer mode the log says whether it
-- came up, waits its turn or joined another card, so that "it did not
-- appear" can be told from "it was overlooked".
local function Show(kind, story)
    local UI = ns.UI
    if not (UI and UI.Feed) or UI.Feed.blocked then
        return
    end
    local state
    local ok, problem = pcall(function()
        local _, how = UI.Feed.Show(story(), feed.SECONDS[feed:Get("duration")] or feed.SECONDS.normal)
        state = how or "shown"
    end)
    ns:DevLog("FEED", ok and (state .. ": " .. tostring(kind)) or ("failed: " .. tostring(kind) .. ": " .. tostring(problem)))
    if not ok then
        error(problem, 0)
    end
    feed:Chime()
end

-- The buttons of a friend's card: one to react (a click gives the default of
-- its kind, the bar that holding it opens one of the kind's set) and, where
-- help can be offered (ChronicleService.HELP: a death), one for that, left of
-- it. One or the other: the entry keeps one reaction, so once either is
-- given both are done, and only the one given is lit. get and set read and
-- give the player's choice.
local function Buttons(entry, get, set)
    local Chronicle = ns.ChronicleService
    local reaction = Chronicle.Reaction(entry)
    if not reaction or not Chronicle.ReactionsOn() then
        return nil
    end
    local react = {
        icon = reaction,
        tip = "c_reaction_" .. reaction,
        choices = Chronicle.ReactionChoices(entry),
        given = get,
        lit = function()
            local mine = get()
            return mine ~= "help" and mine or nil
        end,
        give = function(choice)
            set(choice or reaction)
        end,
    }
    if not Chronicle.CanHelp(entry) then
        return react
    end
    return react, {
        icon = "help",
        tip = "c_action_help",
        given = get,
        lit = function()
            return get() == "help" and "help" or nil
        end,
        give = function()
            set("help")
        end,
    }
end

-- A friend's real event: given as a click in the chronicle gives it
-- (ChronicleService.React), and Sharing.lua tells the friend. Taking it back
-- is the chronicle's.
local function Reaction(entry)
    if entry.demo then
        return nil
    end
    local Chronicle = ns.ChronicleService
    return Buttons(entry, function()
        return entry.mine
    end, function(choice)
        -- Reactions may have been switched off since the card came.
        if Chronicle.ReactionsOn() then
            Chronicle.React(entry, choice)
        end
    end)
end

-- The same event of several friends at about the same time shares a card
-- (UI.Feed joins them): a boss they defeated together, deaths in one place
-- (a wipe), the same challenge. The player's own events stay on their own.
local function BundleKey(entry, kind)
    if not entry.who then
        return nil
    end
    local id = tonumber(entry.id) or (type(entry.name) == "string" and entry.name) or nil
    if (kind == "boss" or kind == "achievement") and id then
        return kind .. ":" .. tostring(id)
    elseif kind == "death" and type(entry.zone) == "string" and entry.zone ~= "" then
        return "death:" .. entry.zone
    end
    return nil
end

-- A friend as a bundle names them: the alias (a sample may bring its own),
-- else the first name.
local function Short(entry)
    return entry.sampleAlias or ns.AliasService.Short(entry.who or ns.L.c_someone)
end

local MAX_NAMES = 3 -- beyond that, "and 2 more"

-- "Papa and Mira", "Papa, Mira and Tom", "Papa, Mira and 2 more"
local function Names(list)
    return ns.NameList(list, MAX_NAMES, function(more)
        return ns.Plural("c_feed_others", more):format(more)
    end)
end

-- One more friend with the same event joins a card: all of them in its head
-- and their number in the crest's corner, the place alone below it (who was
-- with whom belongs to one of them), and no button to react or offer help, as
-- it would not say to whom.
local function Join(story, other)
    local names = story.names
    names[#names + 1] = other.names[1]
    story.count = #names
    story.chip = { text = Names(names) }
    story.detail = story.place
    story.reaction, story.actions = nil, nil
end

-- A made-up friend's card (/fam feed test) has the buttons too; they only
-- light up and send nothing.
local function SampleReaction(entry)
    local given = nil
    return Buttons(entry, function()
        return given
    end, function(choice)
        given = choice
    end)
end

-- The card of an entry, as the book tells it, with the buttons to react or
-- offer help and, for a friend's event others may share, what lets theirs
-- join it. sample: a made-up entry, whose buttons send nothing.
local function Story(entry, kind, sample)
    local story = ns.UI.FeedStory(entry)
    local help
    if sample then
        story.reaction, help = SampleReaction(entry)
    else
        story.reaction, help = Reaction(entry)
    end
    story.actions = help and { help } or nil
    local bundle = BundleKey(entry, kind)
    if bundle then
        story.bundle, story.join = bundle, Join
        story.names = { Short(entry) }
        story.place = type(entry.zone) == "string" and entry.zone ~= "" and entry.zone or nil
    end
    return story
end

-- A group member's event the player most likely saw brings no card: with
-- "group" on "away" only while both are in the same zone (a dungeon names
-- itself in `instance`), on "hide" wherever they are. Read only when a card
-- would come.
local function SeenTogether(entry)
    local group = feed:Get("group")
    if group ~= "away" and group ~= "hide" then
        return false
    end
    local Social = ns.SocialService
    local key = Social.Key(entry.who)
    for _, member in ipairs(ns.GroupService.Members(true)) do
        if Social.Key(member.name) == key then
            return group == "hide" or (entry.zone or entry.instance) == ns.Zone()
        end
    end
    return false
end

local function Milestone(entry)
    if entry.k ~= "level" and entry.k ~= "friendLevel" then return end
    local level = tonumber(entry.level)
    if level == 40 or level == 60 then return level end
end

local function Celebration(entry, level)
    local chronicle = ns.ChronicleService
    local who = entry.who or chronicle.Character()
    return {
        entry = entry, level = level, class = chronicle.Class(who),
        name = entry.who and chronicle.Label(entry) or who or ns.L.c_someone,
        reaction = entry.who and Reaction(entry) or nil,
    }
end

function feed.TestCelebration(level)
    local story = Celebration({}, level)
    story.sample, story.entry = true, nil
    ns.UI.Feed.Celebrate(story)
end

local function OnChronicleChanged(entry)
    local Feed = ns.UI and ns.UI.Feed
    if not entry and Feed and Feed.celebrating and Feed.celebrating.entry and feed:Get("reaction") then
        Feed.RefreshCheers(Feed.celebrating.entry)
    end
    if not feed.enabled or not ns:IsCategoryEnabled("chronicle") or type(entry) ~= "table" or entry.demo then
        return
    end
    -- Older news (caught up on, passed on) is not announced.
    if time() - (tonumber(entry.t) or 0) > ns.ChronicleService.FRESH then
        return
    end
    local kind = entry.k == "friendLevel" and "level" or entry.k
    -- A kind without a switch (from a newer version) stays off screen.
    if feed:Get(kind) ~= true then
        return
    end
    -- Every kill on screen was too much (the guild, 2026-12-03): by default only a first one,
    -- or only the last boss of an instance; the book keeps them all.
    local bosses = kind == "boss" and feed:Get("bosses")
    if bosses == "first" and not (entry.first or entry.firstEver) or bosses == "cleared" and not entry.instance then
        return
    end
    if type(entry.who) == "string" and SeenTogether(entry) then
        return
    end
    local level = Milestone(entry)
    if level and Feed and feed:Get("celebrate") and feed:Get("display") ~= "bar" then
        if not feed.paused or feed:Get("celebratePaused") then
            Feed.Celebrate(Celebration(entry, level))
        end
        return
    end
    if not entry.who and not feed:Get("own") then
        return
    end
    -- The player's own level-up is announced by the game itself, even with
    -- the player's own events switched on.
    if kind == "level" and not entry.who then
        return
    end
    local UI = ns.UI
    if not (UI and UI.Feed and UI.FeedStory) then
        return
    end
    Show(kind, function()
        return Story(entry, kind)
    end)
end

-- The answers to a friend's offer (help, a group), right to left: invite
-- them into the group, once (the card then goes, as after a reaction), and
-- a whisper (never "given", so the card stays after a click).
local function Answers(who)
    local actions, invited = {}, false
    if ns.GroupService.CanInvite() then
        actions[1] = {
            icon = "invite",
            tip = "c_action_invite",
            given = function()
                return invited
            end,
            give = function()
                invited = ns.GroupService.Invite(who)
            end,
        }
    end
    if ns.ChatService.CanWhisper() then
        actions[#actions + 1] = {
            icon = "chat",
            tip = "ui_action_whisper",
            given = function()
                return false
            end,
            give = function()
                ns.ChatService.Whisper(who)
            end,
        }
    end
    return actions
end

-- Seconds in which more friends' same reaction to the same event joins its
-- card: they mourn or cheer as they see the news, not within the BUNDLE of a
-- wipe.
local REACTION_WITHIN = 60

-- One more friend with the same reaction: all of them in the head, their number
-- in the crest's corner, the plural sentence ("Mourn with you").
local function JoinReaction(story, other)
    local names = story.names
    names[#names + 1] = other.names[1]
    story.count = #names
    story.chip = { text = Names(names) }
    story.title = ns.L["c_reacted_" .. story.icon .. "_several"]
end

-- The card of a friend's reaction to one of the player's events: who in its
-- head, the reaction, and below it the event. Also the picture of the feed in
-- its settings (UI/Previews/Chronicle.lua). An offer of help needs an
-- answer: its actions invite them into the group, or open a whisper; it is
-- for one person, so it stays on its own card, while the same reaction of
-- others joins.
function feed.ReactionStory(entry, who, reaction)
    local Chronicle, L = ns.ChronicleService, ns.L
    local story = {
        kind = "reaction",
        celebrationReplies = Milestone(entry) ~= nil,
        icon = reaction,
        chip = { text = Chronicle.Label({ who = who }) },
        title = L["c_reacted_" .. reaction],
        detail = (Chronicle.Text(entry)),
    }
    if reaction == "help" then
        story.actions = Answers(who)
    else
        story.bundle = "reaction:" .. reaction .. ":" .. tostring(entry)
        story.join, story.within = JoinReaction, REACTION_WITHIN
        story.names = { ns.AliasService.Short(who) }
    end
    return story
end

-- How old a death may be for help offered to it to come as a card: one that
-- waited for the friend's next login is no offer any more (the book keeps it).
local HELP_FRESH = 300

local function OnReaction(entry, who, reaction)
    if not feed.enabled or not ns:IsCategoryEnabled("chronicle") or type(entry) ~= "table" or feed:Get("reaction") ~= true then
        return
    end
    if Milestone(entry) and ns.UI.Feed.RefreshCheers(entry) then return end
    if reaction == "help" and time() - (tonumber(entry.t) or 0) > HELP_FRESH then
        return
    end
    Show("reaction", function()
        return feed.ReactionStory(entry, who, reaction)
    end)
end

-- The card of a friend nearby who is up for a group (Sharing.lua, from a card
-- of who is nearby): who in its head, the player's zone below, and the
-- actions to answer: invite them, or a whisper.
function feed.GroupOfferStory(who)
    local story = {
        kind = "reaction",
        icon = "wave",
        chip = { text = ns.ChronicleService.Label({ who = who }) },
        title = ns.L.c_group_offer,
        detail = ns.Zone(),
    }
    story.actions = Answers(who)
    return story
end

local function OnGroupOffer(who)
    if not feed.enabled or feed:Get("reaction") ~= true or not ns.ChatService.IsPlainText(who) then
        return
    end
    Show("reaction", function()
        return feed.GroupOfferStory(who)
    end)
end

-- A friend's new readiness (Modules/Readiness/Readiness.lua): who in its head,
-- "Up for The Deadmines", and the actions: say the player
-- would come along (once; the card then goes, as after a reaction), or a
-- whisper. interest: what the click does, nil for none (a sample's lights up).
function feed.ReadinessStory(who, r, interest)
    local readiness = ns.features.readiness
    local story = {
        kind = "reaction",
        icon = "fire",
        chip = { text = ns.ChronicleService.Label({ who = who }) },
        title = ns.L.c_ready_offer:format(readiness.Text(r)),
        actions = {},
    }
    local given = false
    story.actions[1] = {
        icon = "wave",
        tip = "ui_ready_interest",
        given = function()
            return given or readiness.Interested(who)
        end,
        give = function()
            given = interest == nil and true or interest(who)
        end,
    }
    if ns.ChatService.CanWhisper() then
        story.actions[2] = {
            icon = "chat",
            tip = "ui_action_whisper",
            given = function()
                return false
            end,
            give = function()
                ns.ChatService.Whisper(who)
            end,
        }
    end
    return story
end

-- Someone would come along with the player's readiness: who, "Would come
-- along", the readiness below, and the answers: invite them, or whisper.
function feed.InterestStory(who, r)
    local story = {
        kind = "reaction",
        icon = "wave",
        chip = { text = ns.ChronicleService.Label({ who = who }) },
        title = ns.L.c_ready_interest,
        detail = r and ns.features.readiness.Text(r) or nil,
    }
    story.actions = Answers(who)
    return story
end

local function OnReadinessNew(who, r)
    if not feed.enabled or feed:Get("readiness") ~= true or not ns.ChatService.IsPlainText(who) then
        return
    end
    Show("readiness", function()
        return feed.ReadinessStory(who, r, ns.features.readiness.Interest)
    end)
end

local function OnReadinessInterest(who)
    if not feed.enabled or feed:Get("readiness") ~= true or not ns.ChatService.IsPlainText(who) then
        return
    end
    Show("readiness", function()
        return feed.InterestStory(who, ns.features.readiness.Own())
    end)
end

-- /fam feed test: a burst of sample cards, to see place, look, timing and
-- sound with one account. First the player's own level with all three rows
-- (the player's name and zone; its button lights up and sends nothing), then
-- at the same moment the samples' friends: a boss two of them defeated (one
-- card for both), a death (with the button to offer help) and an item,
-- Mira's offer of help after a death of the player's, Mira arriving nearby
-- (with the offer of a group), Borin's offer of a group to the player,
-- Mira's readiness and Borin's interest in the player's.
-- They wait as a stack behind the first,
-- come in one after another, and the older ones shrink to rows; with "keep"
-- they stay. Nothing is stored or sent, and the switches of the kinds do not
-- apply. One sound, as for news that comes together.
function feed.Test()
    local UI = ns.UI
    local Feed = UI and UI.Feed
    if not (Feed and UI.FeedStory) then
        return
    end
    local L, Chronicle = ns.L, ns.ChronicleService
    local IsPlainText = ns.ChatService.IsPlainText
    local seconds = feed.SECONDS[feed:Get("duration")] or feed.SECONDS.normal
    local level = ns.PlayerLevel() or 1
    local who = Chronicle.Character() or (UnitName and UnitName("player"))
    Feed.Show({
        kind = "level",
        chip = IsPlainText(who) and { text = who } or nil,
        title = L.c_level:format(level),
        detail = ns.Zone(),
        number = level,
        big = true,
        reaction = SampleReaction({ k = "level", who = who or true }),
    }, seconds)
    local mira, borin = Chronicle.SamplePeople()
    local boss, alsoBoss = Chronicle.Sample("boss"), Chronicle.Sample("boss")
    alsoBoss.who, alsoBoss.with = mira, { borin }
    for _, entry in ipairs({ boss, alsoBoss, Chronicle.Sample("death"), Chronicle.Sample("item") }) do
        Feed.Show(Story(entry, entry.k, true), seconds)
    end
    -- Help offered after a death of the player's: the card the dead player
    -- sees, its button opening a whisper to the made-up friend (nothing sent).
    Feed.Show(feed.ReactionStory(Chronicle.Sample("death", true), mira, "help"), seconds)
    -- Mira arriving in the player's zone, as who is nearby shows her, with the
    -- offer of a group (it only lights up) and the whisper beside it; and
    -- Borin's offer to the player.
    local offered = false
    Feed.Show({
        kind = "nearby",
        people = { { name = mira, class = Chronicle.SampleClass(mira), progress = 0.4 } },
        chip = { text = mira },
        title = L.ui_near_came:format(ns.Zone()),
        actions = { { icon = "wave", tip = "c_action_assist", given = function()
            return offered
        end, give = function()
            offered = true
        end }, ns.ChatService.CanWhisper() and { icon = "chat", tip = "ui_action_whisper", given = function()
            return false
        end, give = function()
            ns.ChatService.Whisper(mira)
        end } or nil },
    }, seconds)
    Feed.Show(feed.GroupOfferStory(borin), seconds)
    -- Mira's readiness (its button only lights up), and Borin would come
    -- along with the player's.
    local sample = { kinds = { "dungeon", "quest" }, dungeon = 36 }
    Feed.Show(feed.ReadinessStory(mira, sample), seconds)
    Feed.Show(feed.InterestStory(borin, sample), seconds)
    feed:Chime()
end

local function Inside()
    local inside = IsInInstance and IsInInstance()
    return not ns.IsSecret(inside) and inside or false
end

function feed:UpdateWidget()
    local Feed = ns.UI.Feed
    local display = self:Get("display")
    local auto = self:Get("quiet") and display ~= "bar"
    local inside = (auto or self.pause == "instance") and Inside()
    if not inside then
        if self.pause == "instance" then self.pause = nil end
        self.resumeInside = nil
    end
    if auto or self.pause == "instance" then
        if not self.events.PLAYER_ENTERING_WORLD then
            self:RegisterEvent("PLAYER_ENTERING_WORLD", self.UpdateWidget)
        end
    else
        self:UnregisterEvent("PLAYER_ENTERING_WORLD")
    end
    -- nil marks the initial sync. A new duration replaces the previous notice.
    local status = self.pause or (auto and inside and not self.resumeInside and "instance") or false
    local changed = self.pauseStatus ~= nil and self.pauseStatus ~= status
    self.pauseStatus, self.paused = status, status ~= false
    Feed.blocked = self.paused or display == "bar"
    if changed or display == "bar" then Feed.Clear() end
    Feed.SetToolbar(display ~= "cards")
    if Feed.widget then Feed.widget:Refresh() end
    if changed and display ~= "bar" then
        local title = self.paused and ns.L.ui_widget_paused or ns.L.ui_widget_resumed
        local duration = status and ns.L["ui_widget_" .. status] or nil
        Feed.PauseNotice(title, duration, self.SECONDS.short)
    end
end

function feed:Pause(mode)
    if not self.enabled then return end
    self.pause = mode
    self.resumeInside = not mode and self:Get("quiet") and Inside()
    self.pauseTurn = (self.pauseTurn or 0) + 1
    if type(mode) == "number" then
        local turn = self.pauseTurn
        self:After(mode * 60, function()
            if turn == self.pauseTurn and self.pause == mode then
                -- A timer expiring is not an explicit override of the instance setting.
                self.pause = nil
                self:UpdateWidget()
            end
        end)
    end
    self:UpdateWidget()
end

function feed:OnEnable()
    self:UpdateWidget()
    if not listening then
        listening = true
        ns:On("CHRONICLE_CHANGED", OnChronicleChanged)
        ns:On("CHRONICLE_REACTION", OnReaction)
        ns:On("FRIEND_GROUP_OFFER", OnGroupOffer)
        ns:On("READINESS_NEW", OnReadinessNew)
        ns:On("READINESS_INTEREST", OnReadinessInterest)
    end
    self:Keep()
    -- In the game's Edit Mode the feed shows where it appears and can be
    -- dragged, like the game's own elements.
    self:HookScript(EditModeManagerFrame, "OnShow", function()
        ns.UI.Feed.SetMoving(true)
    end)
    self:HookScript(EditModeManagerFrame, "OnHide", function()
        ns.UI.Feed.SetMoving(false)
    end)
end

function feed:OnOptionChanged(key, value)
    local Feed = ns.UI.Feed
    if Feed.celebrating and not Feed.celebrating.sample then
        if key == "reaction" then
            Feed.RefreshCheers(Feed.celebrating.entry)
        elseif not value and (key == "celebrate" or key == "level" or (key == "celebratePaused" and self.paused)) then
            Feed.StopCelebrations()
        end
    end
    if key == "display" or key == "quiet" then
        if key == "display" and value ~= "both" then self.pause = nil end
        self.resumeInside = nil
        self:UpdateWidget()
    end
    if key == "keep" or key == "count" then
        self:Keep()
    end
end

function feed:OnDisable()
    local Feed = ns.UI and ns.UI.Feed
    if Feed then
        self.pause, self.paused, self.resumeInside, self.pauseStatus = nil, false, nil, nil
        Feed.blocked = false
        Feed.SetToolbar(false)
        Feed.SetMoving(false)
        Feed.SetKeep(nil)
        Feed.Clear()
    end
end
