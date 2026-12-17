-- Previews for the addon's general settings.

local _, ns = ...
local UI = ns.UI
local L = ns.L
local Previews = UI.Previews
local SCENES = Previews.scenes
local Shared = Previews.Shared
local TextWidth = UI.TextWidth

-- The master switches: the main features in the sidebar, as the window
-- shows them; a switched-off one greyed out with "OFF".
SCENES.areas = {
    Build = function(scene, width, height)
        Shared.Ground(scene)
        local panel = Shared.Panel(scene, "sidebar", "cardBorder")
        local rowHeight = math.min(36, math.floor((height - Shared.PAD - 56) / #ns.categories))
        panel:SetSize(250, #ns.categories * rowHeight + 16)
        panel:SetPoint("TOP", 0, -Shared.PAD - 4)
        panel.rows = {}
        for index, category in ipairs(ns.categories) do
            local row = CreateFrame("Frame", nil, panel)
            row:SetHeight(rowHeight)
            row:SetPoint("TOPLEFT", 8, -(8 + (index - 1) * rowHeight))
            row:SetPoint("TOPRIGHT", -8, -(8 + (index - 1) * rowHeight))
            row.icon = UI.Icon(row, UI.areaIcons[category] or "sparkle", 16, "textMuted")
            row.icon:SetPoint("LEFT", 12, 0)
            row.label = UI.Text(row, UI.fontSize.body, "textDim", "medium")
            row.label:SetPoint("LEFT", 38, 0)
            row.label:SetJustifyV("MIDDLE")
            row.badge = UI.Pill(row)
            row.badge:SetPoint("RIGHT", -6, 0)
            row.category = category
            panel.rows[index] = row
        end
        scene.panel = panel
        scene.caption = Shared.Caption(scene)
        scene.caption:SetPoint("BOTTOM", 0, 10)
    end,

    Fill = function(scene)
        for _, row in ipairs(scene.panel.rows) do
            local on = ns:IsCategoryEnabled(row.category)
            row.label:SetText(L["area_" .. row.category])
            row.label:SetAlpha(on and 1 or UI.disabledAlpha)
            row.icon:SetAlpha(on and 1 or UI.disabledAlpha)
            row.badge:Set(L.ui_category_off, false)
            row.badge:SetShown(not on)
        end
        scene.caption:Set(L.ui_preview_areas)
    end,
}

-- Language: every language Famulus speaks, the one shown chosen, and the
-- window's tagline in it. The names stand in rows, as many as fit.
local PILL_H, PILL_GAP = 24, 6

SCENES.lang = {
    Build = function(scene, width, height)
        Shared.Ground(scene)
        scene.pills = {}
        for index, code in ipairs(ns:GetLocaleCodes()) do
            local pill = Shared.Panel(scene, "card", "cardBorder")
            pill:SetHeight(PILL_H)
            pill.code = code
            pill.label = Shared.Centered(pill, UI.fontSize.caption, "textMuted", "medium")
            pill.label:SetPoint("CENTER")
            scene.pills[index] = pill
        end
        local card = Shared.Panel(scene, "card", "accentLine")
        card:SetSize(300, 66)
        card.small = UI.Text(card, UI.fontSize.caption, "accent", "medium")
        card.small:SetPoint("TOPLEFT", 14, -12)
        card.tagline = UI.Text(card, UI.fontSize.featuredTitle, "text", "medium")
        card.tagline:SetPoint("TOPLEFT", card.small, "BOTTOMLEFT", 0, -8)
        card.tagline:SetWidth(272)
        card.tagline:SetWordWrap(false)
        scene.card = card
        scene.caption = Shared.Caption(scene)
        scene.caption:SetPoint("BOTTOM", 0, 14)
    end,

    Fill = function(scene)
        local shown = ns:GetLocaleCode()
        local auto = ns:GetOption("general", "language") == "auto"
        -- Measured here, not when built: a font answers only once it is loaded.
        local rows, row = {}, { width = 0 }
        for _, pill in ipairs(scene.pills) do
            local chosen = pill.code == shown
            pill.label:SetText(ns.locales[pill.code].lang_name or pill.code)
            UI.Ink(pill.label, chosen and "accent" or "textMuted")
            pill.shape.border:SetColor(chosen and "accentLine" or "cardBorder")
            pill.width = math.floor(TextWidth(pill.label) + 20.5)
            pill:SetWidth(pill.width)
            local wider = row.width + (#row > 0 and PILL_GAP or 0) + pill.width
            if #row > 0 and wider > scene.width - 2 * Shared.PAD then
                rows[#rows + 1] = row
                row, wider = { width = 0 }, pill.width
            end
            row[#row + 1], row.width = pill, wider
        end
        rows[#rows + 1] = row
        local y = 18
        for _, each in ipairs(rows) do
            local x = math.floor((scene.width - each.width) / 2)
            for _, pill in ipairs(each) do
                pill:ClearAllPoints()
                pill:SetPoint("TOPLEFT", x, -y)
                x = x + pill.width + PILL_GAP
            end
            y = y + PILL_H + PILL_GAP
        end
        local strings = ns.locales[shown]
        local name = strings.lang_name or shown
        scene.card:ClearAllPoints()
        scene.card:SetPoint("TOP", 0, -(y + 8))
        scene.card.small:SetText(auto and (name .. "  ·  " .. L.ui_preview_lang_auto) or name)
        scene.card.tagline:SetText(strings.ui_tagline or L.ui_tagline)
        scene.caption:Set(L.ui_preview_lang_now)
    end,
}

-- Time and date format: every format on a card with an example, two to a
-- row, the one in effect in the accent (as for the language).
local FORMAT_W, FORMAT_GAP = 220, 20

local function FormatCards(scene, width, count, height, top)
    scene.cards = {}
    for index = 1, count do
        local column, row = (index - 1) % 2, math.floor((index - 1) / 2)
        local card = Shared.Panel(scene, "card", "cardBorder")
        card:SetSize(FORMAT_W, height)
        card:SetPoint("TOPLEFT", width / 2 - FORMAT_W - FORMAT_GAP / 2 + column * (FORMAT_W + FORMAT_GAP), -(top + row * (height + 10)))
        card.small = UI.Text(card, UI.fontSize.caption, "textMuted", "medium")
        card.small:SetPoint("TOPLEFT", 14, -12)
        card.example = UI.Text(card, UI.fontSize.featuredTitle, "text", "medium")
        card.example:SetPoint("TOPLEFT", card.small, "BOTTOMLEFT", 0, -7)
        card.example:SetWidth(FORMAT_W - 28)
        card.example:SetWordWrap(false)
        scene.cards[index] = card
    end
    scene.caption = Shared.Caption(scene)
    scene.caption:SetPoint("BOTTOM", 0, 14)
end

local function MarkFormat(card, chosen)
    UI.Ink(card.small, chosen and "accent" or "textMuted")
    card.shape.border:SetColor(chosen and "accentLine" or "cardBorder")
end

-- An evening of play today, from 19:05 to 21:40.
local function Evening(hour, minute)
    local today = date("*t")
    return time({ year = today.year, month = today.month, day = today.day, hour = hour, min = minute })
end

SCENES.time = {
    Build = function(scene, width, height)
        Shared.Ground(scene)
        FormatCards(scene, width, #ns.TIME_FORMATS, 74, 40)
    end,

    Fill = function(scene)
        local twelve = ns:GetOption("general", "timeFormat") == "12h"
        local from, to = Evening(19, 5), Evening(21, 40)
        for index, format in ipairs(ns.TIME_FORMATS) do
            local card = scene.cards[index]
            card.small:SetText(L["ui_preview_time_" .. format])
            card.example:SetText(L.c_ch_span:format(ns.FormatTime(from, format), ns.FormatTime(to, format)))
            MarkFormat(card, (format == "12h") == twelve)
        end
        scene.caption:Set(L.ui_preview_dates_where)
    end,
}

SCENES.date = {
    Build = function(scene, width, height)
        Shared.Ground(scene)
        FormatCards(scene, width, #ns.DATE_FORMATS, 56, 22)
    end,

    Fill = function(scene)
        local auto = ns:GetOption("general", "dateFormat") == "auto"
        local shown = ns.DatePattern()
        local year, month, day = string.match(date("%Y-%m-%d"), "^(%d+)-(%d+)-(%d+)$")
        local letters = { y = L.ui_preview_date_y, m = L.ui_preview_date_m, d = L.ui_preview_date_d }
        for index, pattern in ipairs(ns.DATE_FORMATS) do
            local card = scene.cards[index]
            local chosen = pattern == shown
            local order = string.gsub(pattern, "{(%a)}", letters)
            card.small:SetText(chosen and auto and (order .. "  ·  " .. L.ui_preview_date_auto) or order)
            card.example:SetText(ns.FormatDate(year, month, day, pattern))
            MarkFormat(card, chosen)
        end
        scene.caption:Set(L.ui_preview_dates_where)
    end,
}

-- Feedback in chat: the addon's own line among the chat, as it writes it.
SCENES.chatfam = {
    Build = function(scene, width, height)
        Shared.World(scene, width, height)
        scene.box = Shared.ChatBox(scene, 4)
        scene.lines = scene.box.lines
    end,

    Fill = function(scene)
        local mira, borin, lysa = Shared.Samples().SamplePeople()
        local lines = {
            Shared.Said(L.ui_preview_chat_guild, mira, L.ui_preview_chat_1, "chatGuild"),
            Shared.Said(L.ui_preview_chat_party, lysa, L.ui_preview_chat_3, "chatParty"),
        }
        if ns:GetOption("general", "chatOutput") then
            lines[#lines + 1] = { { "Famulus", "chatFamulus" }, { ": " .. L.msg_alias_removed:format(borin), "chatWhite" }, mark = "all" }
        end
        lines[#lines + 1] = Shared.Said(L.ui_preview_chat_guild, borin, L.ui_preview_chat_2, "chatGuild")
        scene.box:Set(lines)
    end,
}

-- Minimap button: the minimap with the addon's button where the player put
-- it, drawn as UI/MinimapButton.lua draws it.
local MAP = 124

SCENES.minimap = {
    Build = function(scene, width, height)
        Shared.World(scene, width, height)
        local cx, cy = width / 2, height / 2
        Shared.Spot(scene, "ring", "minimapRim", MAP + 14, cx, cy, 6)
        local map = CreateFrame("Frame", nil, scene)
        map:SetSize(MAP, MAP)
        map:SetPoint("CENTER", scene, "TOPLEFT", cx, -cy)
        local ground = UI.Icon(map, "circle", MAP, "minimapGround", "BACKGROUND")
        ground:SetPoint("CENTER")
        for _, spot in ipairs({ { "minimapLand", 70, -22, 14 }, { "minimapLand", 56, 26, -18 }, { "minimapWater", 48, 20, 30 } }) do
            local land = UI.Icon(map, "shadow", spot[2], spot[1], "BORDER")
            land:SetPoint("CENTER", spot[3], spot[4])
        end
        local me = UI.Icon(map, "circle", 6, "chatWhite", "ARTWORK")
        me:SetPoint("CENTER")
        -- The button: a disc in the ground of the window with the round logo.
        local button = CreateFrame("Frame", nil, scene)
        button:SetSize(28, 28)
        button:SetFrameLevel(map:GetFrameLevel() + 2)
        local rim = UI.Icon(button, "circle", 28, "sidebar", "BACKGROUND")
        rim:SetAllPoints()
        local logo = button:CreateTexture(nil, "ARTWORK")
        logo:SetTexture(UI.media.logoRound)
        logo:SetPoint("TOPLEFT", 3, -3)
        logo:SetPoint("BOTTOMRIGHT", -3, 3)
        button.halo = UI.Halo(scene, button, 56, "accentGlow", "BORDER")
        scene.map, scene.button = map, button
        scene.caption = Shared.Caption(scene)
        scene.caption:SetPoint("BOTTOM", 0, 8)
    end,

    Fill = function(scene)
        local on = ns:GetOption("general", "minimapButton") == true
        local angle = math.rad(tonumber(ns:GetOption("general", "minimapAngle")) or 215)
        local radius = MAP / 2 + 8
        scene.button:ClearAllPoints()
        scene.button:SetPoint("CENTER", scene.map, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
        scene.button:SetShown(on)
        scene.button.halo:SetShown(on)
        scene.caption:Set(not on and L.ui_preview_minimap_off or nil)
    end,
}

-- Settings for this character only: which characters share the settings.
SCENES.profile = {
    Build = function(scene, width, height)
        Shared.Ground(scene)
        scene.boxes = {}
        for index = 1, 2 do
            local box = Shared.Panel(scene, "card", "cardBorder")
            box:SetSize(220, 92)
            box:SetPoint("TOPLEFT", width / 2 - 230 + (index - 1) * 240, -46)
            box.label = UI.Text(box, UI.fontSize.caption, "textMuted", "medium")
            box.label:SetPoint("TOPLEFT", 14, -12)
            box.empty = UI.Text(box, UI.fontSize.metadata, "textMuted")
            box.empty:SetPoint("TOPLEFT", 14, -40)
            box.pills = { UI.Pill(box), UI.Pill(box), UI.Pill(box) }
            scene.boxes[index] = box
        end
    end,

    Fill = function(scene)
        local own = ns:UsesCharacterProfile()
        local me
        if ns.demoMode then
            me = ns.ChronicleService.Character()
        elseif UnitName then
            me = UnitName("player")
        end
        me = ns.ChatService.IsPlainText(me) and me:match("^%S+") or L.ui_preview_you
        local all, only = scene.boxes[1], scene.boxes[2]
        all.label:SetText(L.ui_preview_profile_all)
        only.label:SetText(L.ui_preview_profile_only:format(me))
        only.shape.border:SetColor(own and "accentLine" or "cardBorder")
        local names = { { all, own and {} or { me }, { L.ui_preview_alt1, L.ui_preview_alt2 } }, { only, own and { me } or {}, {} } }
        for _, each in ipairs(names) do
            local box, lit, rest = each[1], each[2], each[3]
            local x, count = 14, 0
            for _, pill in ipairs(box.pills) do
                pill:Hide()
            end
            for _, group in ipairs({ { lit, true }, { rest, false } }) do
                for _, name in ipairs(group[1]) do
                    count = count + 1
                    local pill = box.pills[count]
                    pill:Set(name, group[2])
                    pill:ClearAllPoints()
                    pill:SetPoint("TOPLEFT", box, "TOPLEFT", x, -38)
                    pill:Show()
                    x = x + pill:GetWidth() + 6
                end
            end
            box.empty:SetShown(count == 0)
            box.empty:SetText(L.ui_preview_profile_none)
        end
    end,
}

-- Colour scheme: each scheme as a small window, the chosen one in its accent.
local SCHEME_W, SCHEME_H, SCHEME_GAP = 66, 86, 14

SCENES.accent = {
    Build = function(scene, width, height)
        Shared.Ground(scene)
        scene.schemes = {}
        local left = (width - #UI.accents * SCHEME_W - (#UI.accents - 1) * SCHEME_GAP) / 2
        for index, id in ipairs(UI.accents) do
            local window = Shared.Panel(scene, "schemeWindow_" .. id, "cardBorder")
            window:SetSize(SCHEME_W, SCHEME_H)
            window:SetPoint("TOPLEFT", left + (index - 1) * (SCHEME_W + SCHEME_GAP), -(height - SCHEME_H) / 2)
            local bar = CreateFrame("Frame", nil, window)
            bar:SetSize(SCHEME_W * 0.62, 7)
            bar:SetPoint("TOPLEFT", 9, -11)
            UI.Rect(bar, "schemeAccent_" .. id):SetGradient("HORIZONTAL", "schemeAccent_" .. id, "schemeAccent2_" .. id)
            for line, share in ipairs({ 0.8, 0.55 }) do
                local track = CreateFrame("Frame", nil, window)
                track:SetSize((SCHEME_W - 18) * share, 6)
                track:SetPoint("TOPLEFT", 9, -(24 + line * 11))
                UI.Rect(track, "schemeTrack_" .. id)
            end
            local card = CreateFrame("Frame", nil, window)
            card:SetSize(SCHEME_W - 18, 20)
            card:SetPoint("BOTTOMLEFT", 9, 9)
            UI.Rect(card, "schemeCard_" .. id)
            window.id = id
            scene.schemes[index] = window
        end
    end,

    Fill = function(scene)
        local chosen = ns:GetOption("general", "accent")
        for _, window in ipairs(scene.schemes) do
            window.shape.border:SetColor(window.id == chosen and "schemeAccent_" .. window.id or "cardBorder")
        end
    end,
}

-- Look: every skin the client can draw side by side, each drawn by its own
-- drawers whichever is in use (a tab, a chosen card, a switch that is on);
-- the one in use named in the accent.
local LOOK_W, LOOK_H, LOOK_GAP = 190, 112, 56

SCENES.skin = {
    Build = function(scene, width, height)
        Shared.Ground(scene)
        scene.looks = {}
        -- In the middle of a taller stage (the news page), with the names below.
        local top = math.max(34, math.floor((height - LOOK_H - 26) / 2))
        local ids = {}
        for _, id in ipairs(UI.SKINS) do
            if UI.SkinAvailable(id) then
                ids[#ids + 1] = id
            end
        end
        -- Narrower when more skins share the stage.
        local w = math.min(LOOK_W, (width - 40 - (#ids - 1) * LOOK_GAP) / #ids)
        local left = (width - #ids * w - (#ids - 1) * LOOK_GAP) / 2
        for index, id in ipairs(ids) do
            local drawers = UI.skins[id]
            local window = CreateFrame("Frame", nil, scene)
            window:SetSize(w, LOOK_H)
            window:SetPoint("TOPLEFT", left + (index - 1) * (w + LOOK_GAP), -top)
            drawers.window.Draw(window, {})
            local tab = CreateFrame("Frame", nil, window)
            tab:SetSize(64, 30)
            tab:SetPoint("TOPLEFT", 10, -2)
            drawers.tab.Set(drawers.tab.Draw(tab, {}), "chosen")
            local card = CreateFrame("Frame", nil, window)
            card:SetPoint("TOPLEFT", 12, -42)
            card:SetPoint("BOTTOMRIGHT", -12, 12)
            drawers.card.Set(drawers.card.Draw(card, {}), "chosen")
            local switch = CreateFrame("Frame", nil, card)
            switch:SetSize(34, 20)
            switch:SetPoint("RIGHT", -12, 0)
            drawers.toggle.Set(drawers.toggle.Draw(switch, {}), "on")
            window.name = UI.Text(scene, UI.fontSize.metadata, "textMuted", "medium")
            window.name:SetPoint("TOP", window, "BOTTOM", 0, -12)
            window.id = id
            scene.looks[index] = window
        end
    end,

    Fill = function(scene)
        for _, window in ipairs(scene.looks) do
            window.name:SetText(L["g_skin_" .. window.id])
            UI.Ink(window.name, window.id == UI.skin and "accent" or "textMuted")
        end
    end,
}

-- Embers: the window's sparks, rising while they are on.
SCENES.embers = {
    Build = function(scene, width, height)
        Shared.Ground(scene)
        scene.embers = UI.Embers(scene, 24, 0, width, height, 9341)
        scene.players[#scene.players + 1] = scene.embers
        scene.caption = Shared.Caption(scene)
        scene.caption:SetPoint("CENTER")
    end,

    Fill = function(scene)
        local on = ns:GetOption("general", "embers") == true
        scene.embers.wanted = on
        if not on then
            scene.embers:SetPlaying(false)
        end
        scene.caption:Set(not on and L.ui_preview_embers_off or nil)
    end,
}

SCENES.font = {
    Build = function(scene, width)
        Shared.Ground(scene)
        scene.title = UI.Text(scene, UI.fontSize.pageTitle, "text", "semibold")
        scene.title:SetPoint("CENTER", 0, 30)
        scene.sample = UI.Text(scene, UI.fontSize.body, "text", "medium")
        scene.sample:SetPoint("CENTER")
        scene.sample:SetWidth(width - 28)
        scene.sample:SetJustifyH("CENTER")
        scene.numbers = UI.Text(scene, UI.fontSize.body, "textDim")
        scene.numbers:SetPoint("CENTER", 0, -26)
        scene.numbers:SetText("Aa Bb Cc  ·  0123456789")
    end,
    Fill = function(scene)
        scene.title:SetText((UI.fontFamilies[ns:GetOption("general", "font")] or UI.fontFamilies.openSans).label)
        scene.sample:SetText(L.area_chronicle .. "  ·  " .. L.area_campfire .. "  ·  " .. L.area_exchange)
    end,
}

-- Window size: the window at a few sizes, the chosen one in the accent.
local SIZES = { 80, 100, 120, 140 }

SCENES.scale = {
    Build = function(scene, width, height)
        Shared.Ground(scene)
        scene.frames = {}
        for index = 1, #SIZES + 1 do
            local frame = CreateFrame("Frame", nil, scene)
            frame.fill = UI.Rect(frame, "accentSoft")
            frame.outline = Shared.Outline(frame, "controlBorder")
            frame.outline:SetAllPoints()
            frame.outlineOn = Shared.Outline(frame, "accent")
            frame.outlineOn:SetAllPoints()
            frame.label = UI.Text(frame, UI.fontSize.caption, "textMuted", "medium")
            frame.label:SetPoint("BOTTOMRIGHT", -6, 5)
            scene.frames[index] = frame
        end
    end,

    Fill = function(scene)
        local chosen = tonumber(ns:GetOption("general", "windowScale")) or 100
        local list = {}
        for _, percent in ipairs(SIZES) do
            list[#list + 1] = percent
        end
        local listed = false
        for _, percent in ipairs(list) do
            listed = listed or percent == chosen
        end
        if not listed then
            list[#list + 1] = chosen
        end
        table.sort(list, function(a, b)
            return a > b
        end)
        for index, frame in ipairs(scene.frames) do
            local percent = list[index]
            frame:SetShown(percent ~= nil)
            if percent then
                local wide = math.floor(1.25 * percent + 0.5)
                local on = percent == chosen
                frame:SetSize(wide, math.floor(wide / 1.6 + 0.5))
                frame:ClearAllPoints()
                frame:SetPoint("BOTTOM", scene, "BOTTOM", 0, 26)
                frame:SetFrameLevel(scene:GetFrameLevel() + 1 + index)
                frame.fill:SetShown(on)
                frame.outline:SetShown(not on)
                frame.outlineOn:SetShown(on)
                frame.label:SetText(percent .. "%")
                UI.Ink(frame.label, on and "accent" or "textMuted")
            end
        end
    end,
}
