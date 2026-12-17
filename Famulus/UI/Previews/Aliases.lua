-- Previews for where aliases appear in the game.

local _, ns = ...
local UI = ns.UI
local L = ns.L
local Previews = UI.Previews
local SCENES = Previews.scenes
local Shared = Previews.Shared
local TextWidth = UI.TextWidth

-- A class's name as the client writes it, else the class itself.
local function ClassName(classFile)
    local names = LOCALIZED_CLASS_NAMES_MALE
    local name = type(names) == "table" and names[classFile]
    return type(name) == "string" and name or classFile
end

-- Aliases in chat: a few lines of chat; one friend there under their alias,
-- written as the feature writes it, also in the notice that they came
-- online. Switched off, the chat shows their name.
SCENES.chat = {
    Build = function(scene, width, height)
        Shared.World(scene, width, height)
        scene.box = Shared.ChatBox(scene, 4)
        scene.lines = scene.box.lines
    end,

    Fill = function(scene)
        local feature = ns.features.chatAliases
        local mira, borin, lysa = Shared.Samples().SamplePeople()
        local setup = scene:GetParent().setup
        local aliased = setup or feature.enabled
        local name = aliased and ns.AliasService.Format(L.ui_preview_alias, borin, feature:Get("style")) or borin
        scene.box:Set({
            Shared.Said(L.ui_preview_chat_guild, setup and borin or mira, setup and L.ui_preview_chat_2 or L.ui_preview_chat_1, "chatGuild"),
            Shared.Said(L.ui_preview_chat_guild, name, L.ui_preview_chat_2, "chatGuild", aliased),
            Shared.Said(L.ui_preview_chat_party, lysa, L.ui_preview_chat_3, "chatParty"),
            Shared.Said(L.ui_preview_chat_online, name, nil, "chatSystem", aliased),
        })
    end,
}

-- Alias in the tooltip: the game's tooltip of a friend, with the line the
-- feature adds below it.
SCENES.tooltip = {
    Build = function(scene, width, height)
        Shared.World(scene, width, height)
        local tip = Shared.Panel(scene, "tooltipFill", "tooltipBorder")
        tip:SetPoint("TOPLEFT", 150, -36)
        tip.title = Shared.GameText(tip, "GameTooltipHeaderText", 14)
        tip.guild = Shared.GameText(tip, "GameTooltipText", 12, "tooltipGuild")
        tip.level = Shared.GameText(tip, "GameTooltipText", 12, "chatWhite")
        tip.label = Shared.GameText(tip, "GameTooltipText", 12, "tooltipLabel")
        tip.alias = Shared.GameText(tip, "GameTooltipText", 12, "chatWhite")
        tip.outline = Shared.Outline(tip)
        scene.tip = tip
    end,

    Fill = function(scene)
        local tip = scene.tip
        local aliased = ns.features.tooltipAliases.enabled
        local _, borin = Shared.Samples().SamplePeople()
        tip.title:SetText(borin)
        UI.Ink(tip.title, "gameClassWARRIOR")
        tip.guild:SetText("<" .. L.ui_preview_guild .. ">")
        tip.level:SetText(L.ui_preview_tooltip_level)
        tip.label:SetText(L.tt_alias)
        tip.alias:SetText(L.ui_preview_alias)
        local y = 9
        for _, text in ipairs({ tip.title, tip.guild, tip.level, tip.label }) do
            text:ClearAllPoints()
            text:SetPoint("TOPLEFT", tip, "TOPLEFT", 10, -y)
            y = y + (text == tip.title and 18 or 15)
        end
        tip.alias:ClearAllPoints()
        tip.alias:SetPoint("TOPRIGHT", tip, "TOPRIGHT", -10, -(y - 15))
        for _, part in ipairs({ tip.label, tip.alias, tip.outline }) do
            part:SetShown(aliased)
        end
        Shared.Frame(tip.outline, tip.label, tip.alias, 4, 3)
        local wide = math.max(TextWidth(tip.title), TextWidth(tip.guild), TextWidth(tip.level),
            aliased and TextWidth(tip.label) + 24 + TextWidth(tip.alias) or 0)
        tip:SetSize(math.ceil(wide) + 20, (aliased and y or y - 15) + 7)
    end,
}

-- Alias in the menu: the game's menu of a player, with the feature's entry.
SCENES.menu = {
    Build = function(scene, width, height)
        Shared.World(scene, width, height)
        local menu = Shared.Panel(scene, "tooltipFill", "tooltipBorder")
        menu:SetPoint("TOPLEFT", 170, -22)
        menu.title = Shared.GameText(menu, "GameFontNormal", 13, "menuTitle")
        menu.entries = {}
        for index = 1, 4 do
            menu.entries[index] = Shared.GameText(menu, "GameFontHighlight", 12, "chatWhite")
        end
        menu.divider = UI.Line(menu, "guildyBorder")
        menu.outline = Shared.Outline(menu)
        scene.menu = menu
    end,

    Fill = function(scene)
        local menu = scene.menu
        local aliased = ns.features.aliasMenu.enabled
        local _, borin = Shared.Samples().SamplePeople()
        menu.title:SetText(borin)
        menu.title:ClearAllPoints()
        menu.title:SetPoint("TOPLEFT", 12, -10)
        local texts = { L.ui_preview_menu_whisper, L.ui_preview_menu_invite }
        if aliased then
            texts[#texts + 1] = L.menu_alias_set
        end
        texts[#texts + 1] = L.ui_action_cancel
        local y, wide = 32, TextWidth(menu.title)
        for index, entry in ipairs(menu.entries) do
            local text = texts[index]
            entry:SetShown(text ~= nil)
            if text then
                -- The game's own entries, a line, then the addons' ones.
                if index == 3 then
                    menu.divider:ClearAllPoints()
                    menu.divider:SetPoint("TOPLEFT", 10, -(y + 2))
                    menu.divider:SetPoint("TOPRIGHT", -10, -(y + 2))
                    y = y + 7
                end
                entry:SetText(text)
                entry:ClearAllPoints()
                entry:SetPoint("TOPLEFT", 14, -y)
                wide = math.max(wide, TextWidth(entry))
                y = y + 19
            end
        end
        menu.outline:SetShown(aliased)
        if aliased then
            Shared.Frame(menu.outline, menu.entries[3], nil, 5, 3)
        end
        menu:SetSize(math.max(150, math.ceil(wide) + 30), y + 6)
    end,
}

-- An alias for a Battle.net account: the friend in the game's friends list,
-- under the alias, with the characters it covers.
SCENES.bnet = {
    Build = function(scene, width, height)
        Shared.World(scene, width, height)
        local card = Shared.Panel(scene, "bnetFill", "bnetBorder")
        card:SetSize(330, 104)
        card:SetPoint("CENTER", -40, 6)
        card.icon = UI.Icon(card, "circle", 28, "bnetBlue")
        card.icon:SetPoint("TOPLEFT", 14, -14)
        card.name = Shared.GameText(card, "GameFontNormal", 14, "bnetBlue")
        card.name:SetPoint("TOPLEFT", 52, -14)
        card.sub = Shared.GameText(card, "GameFontHighlightSmall", 11, "bnetGrey")
        card.sub:SetPoint("TOPLEFT", card.name, "BOTTOMLEFT", 0, -4)
        card.outline = Shared.Outline(card)
        card.chips = {}
        for index = 1, 3 do
            local chip = CreateFrame("Frame", nil, card)
            chip:SetHeight(20)
            UI.Rect(chip, "bnetChip")
            chip.text = Shared.GameText(chip, "GameFontHighlightSmall", 11, "chatWhite")
            chip.text:SetPoint("LEFT", 9, 0)
            chip.text:SetJustifyV("MIDDLE")
            card.chips[index] = chip
        end
        card.note = UI.Text(card, UI.fontSize.caption, "accent", "medium")
        card.note:SetPoint("BOTTOMLEFT", 14, 12)
        scene.card = card
    end,

    Fill = function(scene)
        local card = scene.card
        local aliased = ns.features.accountAliases.enabled
        local _, borin = Shared.Samples().SamplePeople()
        card.name:SetText(aliased and L.ui_preview_alias or L.ui_preview_bnet_account)
        card.sub:SetText(L.ui_preview_bnet_tag)
        card.outline:SetShown(aliased)
        Shared.Frame(card.outline, card.name)
        local x = 14
        for index, name in ipairs({ borin, L.ui_preview_alt1, L.ui_preview_alt2 }) do
            local chip = card.chips[index]
            chip.text:SetText(name)
            chip:SetWidth(math.floor(TextWidth(chip.text) + 18.5))
            chip:ClearAllPoints()
            chip:SetPoint("TOPLEFT", card, "TOPLEFT", x, -52)
            x = x + chip:GetWidth() + 6
        end
        card.note:SetText(aliased and L.ui_preview_bnet_note or "")
    end,
}

-- Aliases in Guildy: its list of the guild, a friend there under the alias.
SCENES.guildy = {
    Build = function(scene, width, height)
        Shared.World(scene, width, height)
        local list = Shared.Panel(scene, "guildyFill", "guildyBorder")
        list:SetPoint("CENTER", -40, 0)
        list.head = Shared.GameText(list, "GameFontNormal", 12, "guildyHead")
        list.head:SetPoint("TOPLEFT", 12, -9)
        list.online = Shared.GameText(list, "GameFontHighlightSmall", 11, "bnetGrey")
        list.online:SetPoint("TOPRIGHT", -12, -10)
        local line = UI.Line(list, "guildyBorder")
        line:SetPoint("TOPLEFT", 0, -28)
        line:SetPoint("TOPRIGHT", 0, -28)
        list.rows = {}
        for index = 1, 4 do
            local y = -(34 + (index - 1) * 21)
            local row = {
                name = Shared.GameText(list, "GameFontHighlight", 12),
                level = Shared.GameText(list, "GameFontHighlight", 12, "chatWhite"),
                class = Shared.GameText(list, "GameFontHighlight", 12, "bnetGrey"),
            }
            row.name:SetPoint("TOPLEFT", 12, y)
            row.level:SetPoint("TOPRIGHT", list, "TOPRIGHT", -110, y)
            row.class:SetPoint("TOPLEFT", list, "TOPRIGHT", -96, y)
            list.rows[index] = row
        end
        list.outline = Shared.Outline(list)
        scene.list = list
    end,

    Fill = function(scene)
        local list = scene.list
        local feature = ns.features.guildyAliases
        local aliased = feature.enabled
        list.head:SetText("Guildy  ·  " .. L.ui_preview_guild)
        list.online:SetText(L.ui_preview_guildy_online:format(12))
        local wide = 0
        for index, which in ipairs({ 2, 1, 3, 4 }) do
            local person = ns.FellowService.SamplePerson(which)
            local row = list.rows[index]
            local name = person.name
            if index == 1 and aliased then
                name = ns.AliasService.Format(L.ui_preview_alias, person.name, feature:Get("style"))
            end
            row.name:SetText(name)
            UI.Ink(row.name, "gameClass" .. person.class)
            row.level:SetText(tostring(person.level))
            row.class:SetText(ClassName(person.class))
            wide = math.max(wide, TextWidth(row.name))
        end
        list.outline:SetShown(aliased)
        Shared.Frame(list.outline, list.rows[1].name)
        list:SetSize(math.max(300, math.ceil(wide) + 150), 34 + 4 * 21 + 6)
    end,
}
