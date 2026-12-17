-- Previews for the campfire and nearby friends.

local _, ns = ...
local UI = ns.UI
local L = ns.L
local Previews = UI.Previews
local SCENES = Previews.scenes
local Shared = Previews.Shared

-- A short list: per row a class icon or a small picture, a name,
-- a plate and, at the right, a word; a row can be struck out.
local LIST_W, LIST_ROW = 400, 34

local function List(scene, count)
    local list = CreateFrame("Frame", nil, scene)
    list:SetWidth(LIST_W)
    list.rows = {}
    for index = 1, count do
        local row = CreateFrame("Frame", nil, list)
        row:SetHeight(LIST_ROW)
        row:SetPoint("TOPLEFT", 0, -(6 + (index - 1) * LIST_ROW))
        row:SetPoint("TOPRIGHT", 0, -(6 + (index - 1) * LIST_ROW))
        if index > 1 then
            local line = UI.Line(row, "divider")
            line:SetPoint("TOPLEFT", 14, 0)
            line:SetPoint("TOPRIGHT", -14, 0)
        end
        row.class = UI.ClassIcon(row, 20)
        row.class:SetPoint("LEFT", 14, 0)
        row.glyph = UI.Icon(row, "flag", 16, "textMuted")
        row.glyph:SetPoint("LEFT", 16, 0)
        row.name = UI.Text(row, UI.fontSize.player, "text", "medium")
        row.name:SetPoint("LEFT", 44, 0)
        row.name:SetJustifyV("MIDDLE")
        row.name:SetWordWrap(false)
        row.pill = UI.Pill(row)
        row.pill:SetPoint("LEFT", row.name, "RIGHT", 10, 0)
        row.note = UI.Text(row, UI.fontSize.caption, "textMuted")
        row.note:SetPoint("RIGHT", -14, 0)
        row.note:SetJustifyH("RIGHT")
        row.note:SetJustifyV("MIDDLE")
        row.note:SetWordWrap(false)
        row.strike = UI.Line(row, "textDim")
        row.strike:SetPoint("LEFT", row.name, "LEFT", -2, 0)
        row.strike:SetPoint("RIGHT", row.name, "RIGHT", 2, 0)
        list.rows[index] = row
    end

    -- rows: { { class or glyph, name, pill, note, out }, ... }
    function list:Set(rows)
        for index, row in ipairs(self.rows) do
            local spec = rows[index]
            row:SetShown(spec ~= nil)
            if spec then
                row.class:Hide()
                if spec.class then
                    UI.SetClass(row.class, spec.class)
                end
                row.glyph:SetShown(spec.glyph ~= nil)
                if spec.glyph then
                    row.glyph:SetTexture(UI.media[spec.glyph])
                end
                row.name:SetText(spec.name)
                row.pill:Set(spec.pill, false)
                row.note:SetText(spec.note or "")
                row.out = spec.out and true or false
                row.strike:SetShown(row.out)
                row:SetAlpha(row.out and Shared.FAINT or 1)
            end
        end
        self:SetHeight(12 + #rows * LIST_ROW)
    end
    return list
end

SCENES.mailAssistant = {
    Build = function(scene)
        Shared.Ground(scene)
        scene.panel = UI.MailAssistantPreview(scene)
    end,
    Fill = function(scene)
        local person = ns.FellowService.SamplePerson(1)
        person.online = true
        scene.panel:Fill(person, { id = 2592, icon = 132911, name = L.ui_exchange_wool, count = 8 })
        Shared.Fit(scene, scene.panel, scene.panel:GetWidth(), scene.panel:GetHeight())
    end,
}

SCENES.exchangeProfessions = {
    Build = function(scene)
        Shared.Ground(scene)
        local card = Shared.Panel(scene, "board", "boardBorder")
        scene.card = card
        scene.crest = UI.Crest(card, UI.iconSize.boardCrest)
        scene.crest:SetPoint("LEFT", 16, 0)
        scene.name = UI.Text(card, UI.fontSize.featuredTitle, "text", "medium")
        scene.name:SetPoint("TOPLEFT", 72, -16)
        scene.jobs = UI.Text(card, UI.fontSize.caption, "textMuted")
        scene.jobs:SetPoint("TOPLEFT", scene.name, "BOTTOMLEFT", 0, -UI.space.text)
    end,
    Fill = function(scene)
        local person = ns.FellowService.SamplePerson(1)
        scene.crest:SetPerson(person.name, person.class)
        scene.name:SetText(UI.Colored("class" .. person.class, person.name))
        UI.SetExchangeJobs(scene.jobs, ns.ExchangeService.ProfessionText(ns.FellowService.DEMO_EXCHANGE.professions[1]), LIST_W - 88)
        Shared.Fit(scene, scene.card, LIST_W, 32 + math.max(UI.iconSize.boardCrest,
            scene.name:GetStringHeight() + UI.space.text + scene.jobs:GetStringHeight()))
    end,
}

SCENES.exchange = {
    Build = function(scene)
        Shared.Ground(scene)
        scene.list = List(scene, 2)
    end,
    Fill = function(scene)
        local a, b = ns.FellowService.SamplePerson(1), ns.FellowService.SamplePerson(2)
        scene.list:Set({
            { class = a.class, name = a.name, pill = L.ui_exchange_want, note = L.ui_exchange_wool },
            { class = b.class, name = b.name, pill = L.ui_exchange_offer, note = L.ui_exchange_wool },
        })
        Shared.Fit(scene, scene.list, LIST_W, scene.list:GetHeight())
    end,
}

-- Remember fellows: the closest fellows' tiles, as in the
-- overview. Pointed at "raids": which groups count; at "friendsOnly":
-- whom it remembers.
local TILE_W, TILE_GAP = 200, 12

SCENES.fellows = {
    Build = function(scene, width, height)
        Shared.Ground(scene)
        scene.holder = CreateFrame("Frame", nil, scene)
        scene.tiles = {}
        for index = 1, 3 do
            local tile = UI.FellowTile(scene.holder)
            tile:SetWidth(TILE_W)
            tile:SetPoint("TOPLEFT", (index - 1) * (TILE_W + TILE_GAP), 0)
            scene.tiles[index] = tile
        end
        scene.list = List(scene, 4)
        scene.list:SetPoint("TOP", 0, -Shared.PAD)
    end,

    Fill = function(scene, focus)
        local feature = ns.features.rememberFellows
        local Fellows = ns.FellowService
        local listed = focus == "raids" or focus == "friendsOnly"
        scene.holder:SetShown(not listed)
        scene.list:SetShown(listed)
        if focus == "raids" then
            local on = feature:Get("raids") == true
            scene.list:Set({
                { glyph = "swords", name = L.ui_preview_zone_dungeon, pill = L.ui_preview_fellows_dungeon, note = L.ui_preview_fellows_counts },
                { glyph = "skull", name = L.ui_preview_zone_raid, pill = L.ui_preview_fellows_raid,
                    note = on and L.ui_preview_fellows_counts or L.ui_preview_fellows_not, out = not on },
                { glyph = "flag", name = L.ui_preview_zone_bg, pill = L.ui_preview_fellows_bg, note = L.ui_preview_fellows_never, out = true },
            })
        elseif focus == "friendsOnly" then
            local only = feature:Get("friendsOnly") == true
            local rows = {}
            for index, circle in ipairs({ "friend", "guild", "bnet", "random" }) do
                local person = Fellows.SamplePerson(index)
                local out = only and circle == "random"
                rows[index] = { class = person.class, name = person.name, pill = L["ui_preview_fellows_" .. circle],
                    note = out and L.ui_preview_fellows_skipped or nil, out = out }
            end
            scene.list:Set(rows)
        else
            for index, tile in ipairs(scene.tiles) do
                UI.FillFellowTile(tile, UI.FellowSample(Fellows.SamplePerson(index)), index)
            end
            Shared.Fit(scene, scene.holder, 3 * TILE_W + 2 * TILE_GAP, UI.FELLOW_TILE_H)
        end
        local alpha = Shared.On(scene, "rememberFellows") and 1 or Shared.FAINT
        scene.holder:SetAlpha(alpha)
        scene.list:SetAlpha(alpha)
    end,
}

-- Tidy up: who goes, who stays.
SCENES.tidy = {
    Build = function(scene, width, height)
        Shared.Ground(scene)
        scene.list = List(scene, 4)
        scene.list:SetPoint("TOP", 0, -Shared.PAD)
        scene.caption = Shared.Caption(scene)
        scene.caption:SetPoint("BOTTOM", 0, 10)
    end,

    Fill = function(scene)
        local Fellows = ns.FellowService
        local rows = {}
        for _, each in ipairs({ { 1, "friend" }, { 2, "guild" }, { 4, "neither" }, { 5, "neither" } }) do
            local person = Fellows.SamplePerson(each[1])
            rows[#rows + 1] = { class = person.class, name = person.name, pill = L["ui_preview_fellows_" .. each[2]], out = each[2] == "neither" }
        end
        scene.list:Set(rows)
        scene.caption:Set(L.ui_preview_tidy)
    end,
}

-- Who is nearby: its cards on the feed's place, made by the feature itself
-- (nearbyFriends.Story): friends where the player arrives, and one who
-- came. Pointed at "guild": with or without the guild; at "cities": a card
-- in a city, faint while it would not come.
local function NearbyPerson(index, from)
    local person = ns.FellowService.SamplePerson(index)
    return { name = person.name, class = person.class, level = person.level, from = from }
end

SCENES.nearby = {
    Build = Shared.FeedCards,

    Fill = function(scene, focus)
        local feature = ns.features.nearbyFriends
        local Story = feature.Story
        local zone = Shared.Samples().Sample("zone").zone
        local on, guild = Shared.On(scene, "nearbyFriends"), feature:Get("guild") == true
        local here = { NearbyPerson(1, "friend") }
        if guild then
            here[2] = NearbyPerson(4, "guild")
        end
        if focus == "cities" then
            local cities = feature:Get("cities") == true
            Shared.LayFeed(scene, { Story({ NearbyPerson(1, "friend") }, L.ui_preview_city, true) }, not (on and cities),
                cities and L.ui_preview_nearby_cities or L.ui_preview_nearby_rest)
        elseif focus == "guild" then
            Shared.LayFeed(scene, { Story(here, zone, false) }, not on, guild and L.ui_preview_nearby_guild or L.ui_preview_nearby_friends)
        else
            local came = guild and NearbyPerson(2, "guild") or NearbyPerson(3, "battlenet")
            Shared.LayFeed(scene, { Story(here, zone, false), Story({ came }, zone, true) }, not on,
                on and Shared.SecondsText() or L.ui_preview_feed_off)
        end
    end,
}

-- Setup and news share local plans. Interest on a sample never calls Sharing.
SCENES.setupPlans = {
    Build = function(scene)
        Shared.Ground(scene)
        scene.cards = {}
        for i = 1, 2 do
            local card = Shared.Panel(scene, "board", "boardBorder")
            scene.cards[i] = card
            card:SetSize(264, 242)
            card:SetPoint("CENTER", i == 1 and -139 or 139, 0)
            UI.CampfireHeader(card)
            card.crest = UI.Crest(card, UI.iconSize.boardCrest)
            card.crest:SetPoint("TOPLEFT", 12, -12)
            UI.FitCampfireHeader(card, card.crest, 40)
            local function Text(x, y, width, token, size)
                local text = UI.Text(card, size or UI.fontSize.body, token, "medium")
                text:SetPoint("TOPLEFT", x, -y)
                text:SetWidth(width)
                return text
            end
            card.name = Text(64, 15, 188, "text", UI.fontSize.featuredTitle)
            card.activity = Text(64, 38, 188, "textDim")
            card.common = Text(14, 80, 236, "accent")
            card.first = Text(14, 109, 236, "text")
            card.second = Text(14, 145, 236, "text")
            card.action = UI.Chip(card, function(self)
                self:Set(L.ui_ready_interest, self.on and "wave" or "check", not self.on)
            end)
            card.action:SetWidth(236)
            card.action:SetPoint("BOTTOMLEFT", 14, 14)
        end
    end,
    Fill = function(scene)
        local samples = ns.FellowService.DEMO_QUESTS
        local titles = samples[ns:GetLocaleCode()] or samples.enUS
        for i, card in ipairs(scene.cards) do
            local person = ns.FellowService.SamplePerson(i)
            local kind = i == 2 and "dungeon" or "quest"
            card.crest:SetPerson(person.name, person.class)
            card.name:SetText(person.name)
            UI.Ink(card.name, "class" .. person.class)
            local inset = UI.ReadinessRoleStrip(card, kind == "dungeon" and "td" or nil)
            if inset > 0 then card.roleStrip:SetPoint("TOPRIGHT", -12, -36) end
            card.activity:SetWidth(188 - inset)
            card.activity:SetText(L["ui_ready_kind_" .. kind])
            card.common:SetText(L.ui_ready_common .. " (2)")
            card.first:SetText(titles[kind][1])
            card.second:SetText(titles[kind][2])
            card.action:Set(L.ui_ready_interest, card.action.on and "check" or "wave", card.action.on)
        end
    end,
}

-- The two live feed cards for Readiness settings.
SCENES.readiness = {
    Build = Shared.FeedCards,

    Fill = function(scene)
        local feed = ns.features.liveFeed
        local mira = NearbyPerson(1, "friend").name
        local borin = NearbyPerson(2, "guild").name
        local sample = { kinds = { "dungeon", "quest" } }
        local on = Shared.On(scene, "readiness")
        Shared.LayFeed(scene, { feed.ReadinessStory(mira, sample), feed.InterestStory(borin, sample) }, not on,
            on and Shared.SecondsText() or L.ui_preview_feed_off)
    end,
}

-- Who uses Famulus: rows of Campfire › Nearby as the tab draws them
-- (UI.NearbyList), the logo before the whisper lit for whoever's Famulus
-- answered and faint for who did not, framed in the accent. Shown by the
-- news page (Core/NewsService.lua).
local USERS_W = 520

local function Nothing() end

SCENES.famulus = {
    Build = function(scene)
        Shared.Ground(scene)
        scene.holder = CreateFrame("Frame", nil, scene)
        scene.list = UI.NearbyList(scene.holder)
        scene.list:SetPoint("TOPLEFT")
        scene.outline = Shared.Outline(scene.holder)
    end,

    Fill = function(scene)
        local people, zone = {}, nil
        for index, from in ipairs({ "friend", "guild", "battlenet" }) do
            local person = ns.FellowService.SamplePerson(index)
            zone = zone or person.zone
            people[index] = {
                name = person.name, class = person.class, sub = L["ui_near_from_" .. from],
                level = tostring(person.level), place = zone, here = true,
                famulus = index < 3 and { tip = L.ui_near_famulus_release:format(ns.NewsService.RELEASE) }
                    or { tip = L.ui_near_famulus_off, off = true },
            }
        end
        local height = scene.list:SetModel({
            sections = { { title = L.ui_near_section_here:format(zone), note = tostring(#people), people = people } },
            onWhisper = Nothing, onInterest = Nothing, onChoose = Nothing,
        }, USERS_W)
        Shared.Fit(scene, scene.holder, USERS_W, height)
        local rows = scene.list.rows
        Shared.Frame(scene.outline, rows[1].famulus, rows[#people].famulus, 6, 8)
    end,
}
