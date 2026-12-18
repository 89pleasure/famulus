-- Previews for the chronicle's book, sharing and live feed.

local _, ns = ...
local UI = ns.UI
local L = ns.L
local Previews = UI.Previews
local SCENES = Previews.scenes
local Shared = Previews.Shared

-- An entry of the samples, `minutes` ago.
local function Ago(entry, minutes)
    entry.t = time() - minutes * 60
    return entry
end

-- The chronicle's own book, with one chapter of samples, made smaller to
-- fit. entries(): the newest first. feature: faint while it is off.
local BOOK_W = 560

local function BookScene(feature, entries)
    return {
        Build = function(scene, width, height)
            Shared.Ground(scene)
            scene.holder = CreateFrame("Frame", nil, scene)
            scene.book = UI.ZigzagBook(scene.holder, BOOK_W)
            scene.book:SetPoint("TOPLEFT")
        end,
        Fill = function(scene)
            local chapter = UI.ChronicleChapter(entries())
            -- The picture is low: the chapter without its route.
            chapter.route = nil
            Shared.Fit(scene, scene.holder, BOOK_W, scene.book:SetChapters({ chapter }))
            local on = feature == nil or Shared.On(scene, feature)
            scene.holder:SetAlpha(on and 1 or Shared.FAINT)
        end,
    }
end

-- Record my journey: the player's own level-up and boss.
SCENES.book = BookScene("ownJourney", function()
    return { Ago(Shared.Samples().Sample("level", true), 12), Ago(Shared.Samples().Sample("boss", true), 70) }
end)

-- Follow my friends: friends' level-ups, with their class.
SCENES.friends = BookScene("friends", function()
    local _, borin = Shared.Samples().SamplePeople()
    local other = Ago(Shared.Samples().Sample("level"), 80)
    other.who, other.level = borin, 33
    return { Ago(Shared.Samples().Sample("level"), 15), other }
end)

-- Character name behind the alias: a friend under an alias, with or
-- without the name in brackets.
SCENES.names = BookScene(nil, function()
    local boss, death = Ago(Shared.Samples().Sample("boss"), 20), Ago(Shared.Samples().Sample("death"), 75)
    boss.sampleAlias, death.sampleAlias = L.ui_preview_alias, L.ui_preview_alias
    return { boss, death }
end)

-- Sharing preview: the player and a friend, and what goes between them.
local SHARE_CREST, SHARE_X = 56, 120

SCENES.share = {
    Build = function(scene, width, height)
        Shared.Ground(scene)
        scene.crests, scene.names = {}, {}
        -- Their middle a little above the picture's (74 at the settings' 196).
        local middle = math.floor(height / 2) - 24
        for index, x in ipairs({ SHARE_X, width - SHARE_X }) do
            local crest = UI.Crest(scene, SHARE_CREST)
            crest:SetPoint("CENTER", scene, "TOPLEFT", x, -middle)
            local name = Shared.Centered(scene, UI.fontSize.body, "textDim", "medium")
            name:SetPoint("TOP", crest, "BOTTOM", 0, -8)
            scene.crests[index], scene.names[index] = crest, name
        end
        -- Two ways between them, each a row of dots, and what travels on it:
        -- the player's news out, the friend's in.
        scene.from = SHARE_X + SHARE_CREST / 2 + 14
        scene.to = width - SHARE_X - SHARE_CREST / 2 - 14
        scene.pills = {}
        for index, y in ipairs({ middle - 14, middle + 14 }) do
            for x = scene.from, scene.to, 8 do
                Shared.Spot(scene, "circle", "accentLine", 2, x, y, 3)
            end
            local pill = UI.Pill(scene)
            pill:SetFrameLevel(scene:GetFrameLevel() + 4)
            local group = pill:CreateAnimationGroup()
            group:SetLooping("REPEAT")
            local show = group:CreateAnimation("Alpha")
            show:SetFromAlpha(0)
            show:SetToAlpha(1)
            show:SetDuration(0.3)
            show:SetOrder(1)
            pill.move = group:CreateAnimation("Translation")
            pill.move:SetDuration(2.4)
            pill.move:SetSmoothing("IN_OUT")
            pill.move:SetOrder(2)
            local hide = group:CreateAnimation("Alpha")
            hide:SetFromAlpha(1)
            hide:SetToAlpha(0)
            hide:SetDuration(0.3)
            hide:SetOrder(3)
            pill.y = y
            scene.animations[#scene.animations + 1] = group
            scene.pills[index] = pill
        end
        scene.caption = Shared.Caption(scene)
        scene.caption:SetPoint("BOTTOM", 0, 12)
    end,

    Fill = function(scene)
        local Chronicle = Shared.Samples()
        local on = Shared.On(scene, "sharing")
        local me, mira = Chronicle.Character(), Chronicle.SamplePeople()
        scene.crests[1]:SetPerson(me or L.ui_preview_you, me and Chronicle.Class(me))
        scene.crests[2]:SetPerson(mira, Chronicle.SampleClass(mira))
        scene.names[1]:SetText(L.ui_preview_you)
        scene.names[2]:SetText(mira)
        for index, pill in ipairs(scene.pills) do
            pill:Set(index == 1 and L.c_p_level:format(40) or L.ui_preview_share_back, index == 1)
            local travel = scene.to - scene.from - pill:GetWidth()
            pill:ClearAllPoints()
            pill:SetPoint("LEFT", scene, "TOPLEFT", index == 1 and scene.from or scene.to - pill:GetWidth(), -pill.y)
            pill.move:SetOffset(index == 1 and travel or -travel, 0)
            pill:SetShown(on)
        end
        for _, crest in ipairs(scene.crests) do
            crest:SetAlpha(on and 1 or Shared.FAINT)
        end
        scene.caption:Set(L.ui_preview_share_who)
    end,
}

-- Live feed: its cards at the top of the screen, as the feed draws them.
-- Without a focus two friends' events and how long a card stays; pointed at
-- a kind of event, a card of that kind, faint while the kind is off; at
-- "own", one of the player's own.

local function FeedStory(kind, own)
    local Chronicle = Shared.Samples()
    if kind == "reaction" then
        local mira = Chronicle.SamplePeople()
        return ns.features.liveFeed.ReactionStory(Chronicle.Sample("level", true), mira, "cheer")
    end
    local entry = Chronicle.Sample(kind, own)
    if not entry then
        return nil
    end
    local story = UI.FeedStory(entry)
    -- A friend's card brings the button to react while reactions are on,
    -- as in the feed (Modules/General/LiveFeed.lua); here it does nothing.
    local reaction = not own and Chronicle.ReactionsOn() and Chronicle.Reaction(entry)
    if reaction then
        story.reaction = {
            icon = reaction,
            given = function()
                return false
            end,
            give = function() end,
        }
        -- A death brings the button to offer help beside it.
        if Chronicle.CanHelp(entry) then
            story.actions = { { icon = "help", given = story.reaction.given, give = story.reaction.give } }
        end
    end
    return story
end

local function IsKind(feature, key)
    for _, kind in ipairs(feature.KINDS) do
        if kind == key then
            return true
        end
    end
    return false
end

-- Whether the last cards stay, and the caption that says so.
local function Keeping()
    local feature = ns.features.liveFeed
    local keep = feature:Get("keep")
    return feature.enabled and (keep == "delayed" or keep == "always")
end

local function KeepText()
    local seconds = Shared.FeedSeconds()
    return ns.Plural("ui_preview_feed_keep", seconds):format(seconds)
end

SCENES.feed = {
    Build = function(scene, width, height)
        Shared.FeedCards(scene, width, height)
        local stage = scene:GetParent()
        if not stage.news and not stage.setup then
            scene.toolbar = UI.Feed.CreateToolbar(scene, true)
        end
    end,

    Fill = function(scene, focus)
        local feature = ns.features.liveFeed
        local enabled = Shared.On(scene, "liveFeed")
        if scene.toolbar then
            if focus == "celebrate" or focus == "celebratePaused" then
                scene.toolbar:Hide()
                Shared.LayFeed(scene, {}, false, nil)
                if not scene.celebration then
                    scene.celebration = UI.Celebration(scene, scene.toolbar:GetWidth())
                    scene.celebration:SetPoint("CENTER")
                end
                local sample = ns.ChronicleService.Sample("level")
                scene.celebration:Play({ level = focus == "celebrate" and 40 or 60,
                    name = ns.ChronicleService.Label(sample), class = "MAGE", sample = true }, true)
                return
            end
            if scene.celebration then scene.celebration:Hide() end
            local display = feature:Get("display")
            scene.toolbar:SetShown(display ~= "cards")
            if display ~= "cards" then scene.toolbar:Refresh(nil, not enabled and Shared.FAINT) end
            if display == "bar" then
                Shared.LayFeed(scene, {}, false, nil)
                return
            end
        end
        if focus and IsKind(feature, focus) then
            local on = enabled and feature:Get(focus) == true
            Shared.LayFeed(scene, { FeedStory(focus) }, not on, on and L.ui_preview_feed_shown or L.ui_preview_feed_hidden)
        elseif focus == "own" then
            local on = enabled and feature:Get("own") == true
            Shared.LayFeed(scene, { FeedStory("ability", true) }, not on, on and L.ui_preview_feed_own_on or L.ui_preview_feed_own_off)
        else
            -- Kept, the older card rests below the new one.
            local keep = Keeping()
            Shared.LayFeed(scene, { FeedStory("level"), FeedStory("boss") }, not enabled,
                not enabled and L.ui_preview_feed_off or keep and KeepText() or Shared.SecondsText(), keep)
        end
    end,
}

-- Telling the group: a few lines of party chat, among them the player's
-- instance cleared with thanks to the group, as the feature sends
-- it, with the flame Famulus users see. Off, the line is not there.
SCENES.groupChat = {
    Build = function(scene, width, height)
        Shared.World(scene, width, height)
        scene.box = Shared.ChatBox(scene, 3)
    end,

    Fill = function(scene)
        local feature = ns.features.groupChat
        local mira, _, lysa = Shared.Samples().SamplePeople()
        local lines = { Shared.Said(L.ui_preview_chat_party, lysa, L.ui_preview_chat_3, "chatParty") }
        if feature.enabled then
            local me = ns.ChronicleService.Character() or mira
            local line = feature.Thanks(L.c_cleared:format(ns.ChronicleService.Sample("instance").instance), { lysa })
            local told = Shared.Said(L.ui_preview_chat_party, me, feature.LOGO .. " Famulus: " .. line, "chatParty")
            told.mark = 3
            lines[2] = told
        end
        scene.box:Set(lines)
    end,
}
