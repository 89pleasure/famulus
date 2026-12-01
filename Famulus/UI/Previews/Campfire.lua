-- Previews for the campfire and nearby friends.

local _, ns = ...
local UI = ns.UI
local L = ns.L
local Previews = UI.Previews
local SCENES = Previews.scenes
local Shared = Previews.Shared

-- A short list on a card: per row a class icon or a small picture, a name,
-- a plate and, at the right, a word; a row can be struck out.
local LIST_W, LIST_ROW = 400, 34

local function List(scene, count)
    local list = CreateFrame("Frame", nil, scene)
    list:SetWidth(LIST_W)
    UI.Card(list, "card", "cardBorder")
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
        row.name = UI.Text(row, 12, "text", "medium")
        row.name:SetPoint("LEFT", 44, 0)
        row.name:SetJustifyV("MIDDLE")
        row.name:SetWordWrap(false)
        row.pill = UI.Pill(row)
        row.pill:SetPoint("LEFT", row.name, "RIGHT", 10, 0)
        row.note = UI.Text(row, 11, "textMuted")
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

-- Remember companions: the closest companions' tiles, as in the
-- overview. Pointed at "raids": which groups count; at "friendsOnly":
-- whom it remembers.
local TILE_W, TILE_GAP = 200, 12

SCENES.companions = {
    Build = function(scene, width, height)
        Shared.Ground(scene)
        scene.holder = CreateFrame("Frame", nil, scene)
        scene.tiles = {}
        for index = 1, 3 do
            local tile = UI.CompanionTile(scene.holder)
            tile:SetWidth(TILE_W)
            tile:SetPoint("TOPLEFT", (index - 1) * (TILE_W + TILE_GAP), 0)
            scene.tiles[index] = tile
        end
        scene.list = List(scene, 4)
        scene.list:SetPoint("TOP", 0, -Shared.PAD)
    end,

    Fill = function(scene, focus)
        local feature = ns.features.rememberCompanions
        local Companions = ns.CompanionService
        local listed = focus == "raids" or focus == "friendsOnly"
        scene.holder:SetShown(not listed)
        scene.list:SetShown(listed)
        if focus == "raids" then
            local on = feature:Get("raids") == true
            scene.list:Set({
                { glyph = "swords", name = L.ui_preview_zone_dungeon, pill = L.ui_preview_companions_dungeon, note = L.ui_preview_companions_counts },
                { glyph = "skull", name = L.ui_preview_zone_raid, pill = L.ui_preview_companions_raid,
                    note = on and L.ui_preview_companions_counts or L.ui_preview_companions_not, out = not on },
                { glyph = "flag", name = L.ui_preview_zone_bg, pill = L.ui_preview_companions_bg, note = L.ui_preview_companions_never, out = true },
            })
        elseif focus == "friendsOnly" then
            local only = feature:Get("friendsOnly") == true
            local rows = {}
            for index, circle in ipairs({ "friend", "guild", "bnet", "random" }) do
                local person = Companions.SamplePerson(index)
                local out = only and circle == "random"
                rows[index] = { class = person.class, name = person.name, pill = L["ui_preview_companions_" .. circle],
                    note = out and L.ui_preview_companions_skipped or nil, out = out }
            end
            scene.list:Set(rows)
        else
            for index, tile in ipairs(scene.tiles) do
                UI.FillCompanionTile(tile, UI.CompanionSample(Companions.SamplePerson(index)), index)
            end
            Shared.Fit(scene, scene.holder, 3 * TILE_W + 2 * TILE_GAP, UI.COMPANION_TILE_H)
        end
        local alpha = Shared.On(scene, "rememberCompanions") and 1 or Shared.FAINT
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
        local Companions = ns.CompanionService
        local rows = {}
        for _, each in ipairs({ { 1, "friend" }, { 2, "guild" }, { 4, "neither" }, { 5, "neither" } }) do
            local person = Companions.SamplePerson(each[1])
            rows[#rows + 1] = { class = person.class, name = person.name, pill = L["ui_preview_companions_" .. each[2]], out = each[2] == "neither" }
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
    local person = ns.CompanionService.SamplePerson(index)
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

-- Readiness: its two cards on the feed's place, made by the live feed
-- (LiveFeed.lua): a friend's readiness with the button to come along, and
-- someone who would come along with the player's.
SCENES.readiness = {
    Build = Shared.FeedCards,

    Fill = function(scene)
        local feed = ns.features.liveFeed
        local mira = NearbyPerson(1, "friend").name
        local borin = NearbyPerson(2, "guild").name
        local sample = { kinds = { "dungeon", "quest" }, when = "evening", untilT = time() + 3600 }
        local on = Shared.On(scene, "readiness")
        Shared.LayFeed(scene, { feed.ReadinessStory(mira, sample), feed.InterestStory(borin, sample) }, not on,
            on and Shared.SecondsText() or L.ui_preview_feed_off)
    end,
}
