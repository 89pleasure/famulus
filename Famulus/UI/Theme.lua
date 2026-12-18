-- Look of the settings window: colour schemes, fonts, media paths and a tiny
-- tween driver.
--
-- Colours are named tokens ("card", "text", "accent", ...). Widgets never
-- set a colour directly; they paint a region with a token (UI.Paint,
-- UI.Tint, UI.Ink) or shade it between two tokens (UI.Shade). The regions
-- are remembered in weak tables, so picking another scheme repaints the open
-- window at once, without a reload.

local ADDON_NAME, ns = ...

local UI = {}
ns.UI = UI

-- The live sidebar and both previews share the same symbols.
UI.areaIcons = { chronicle = "flag", campfire = "people", readiness = "fire", exchange = "chest", aliases = "tag" }

local MEDIA = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Media\\"
-- Icons of the game, for the pictures of the chronicle: one per kind of
-- event, used where an event brings no icon of its own (an item's, a
-- spell's, a profession's). The self-test checks that the client has them.
local ICONS = "Interface\\Icons\\"
UI.gameIcons = {
    level = ICONS .. "XP_Icon", -- the number stands on it
    -- Every tenth level has its own, with the number in the picture.
    level10 = ICONS .. "Achievement_Level_10",
    level20 = ICONS .. "Achievement_Level_20",
    level30 = ICONS .. "Achievement_Level_30",
    level40 = ICONS .. "Achievement_Level_40",
    level50 = ICONS .. "Achievement_Level_50",
    level60 = ICONS .. "Achievement_Level_60",
    death = ICONS .. "INV_Misc_Bone_HumanSkull_01",
    boss = ICONS .. "Ability_DualWield",
    instance = ICONS .. "INV_Misc_Key_03",
    pvpRank = ICONS .. "INV_BannerPVP_01", -- the number stands on it
    zone = ICONS .. "INV_Misc_Map02",
    achievement = ICONS .. "Spell_Holy_ChampionsBond",
    profession = ICONS .. "Trade_BlackSmithing",
    ability = ICONS .. "Spell_Nature_Swiftness",
    item = ICONS .. "INV_Misc_Bag_08",
    mount = ICONS .. "Ability_Mount_RidingHorse",
    joined = ICONS .. "Spell_Fire_Fire", -- a campfire to gather round
    milestone = ICONS .. "INV_Scroll_03", -- a statistic's mark; a row may name another icon here
    gold = ICONS .. "INV_Misc_Coin_02", -- no kind: the milestones of money (Data/Milestones.lua)
    -- The three areas on their tiles in the sidebar (UI/Window/Sidebar.lua).
    area_chronicle = ICONS .. "INV_Misc_Book_09",
    area_campfire = ICONS .. "Spell_Fire_Fire", -- the campfire, as joined
    area_readiness = ICONS .. "Ability_Warrior_RallyingCry",
    area_exchange = ICONS .. "INV_Box_01",
    area_aliases = ICONS .. "INV_Misc_Note_01",
}

-- The game icon of a dungeon or raid by its map ID (ChronicleService.instanceIcons), or nil.
function UI.InstanceIcon(map)
    local icon = ns.ChronicleService.instanceIcons[tonumber(map) or false]
    return type(icon) == "string" and ICONS .. icon or icon
end

UI.media = {
    switch = MEDIA .. "switch.tga",
    circle = MEDIA .. "circle.tga",
    bullet = MEDIA .. "bullet.tga",
    ring = MEDIA .. "ring.tga",
    arrow = MEDIA .. "arrow.tga",
    chevron = MEDIA .. "chevron.tga",
    close = MEDIA .. "close.tga",
    check = MEDIA .. "check.tga",
    search = MEDIA .. "search.tga",
    info = MEDIA .. "info.tga",
    reset = MEDIA .. "reset.tga",
    gear = MEDIA .. "gear.tga",
    sparkle = MEDIA .. "sparkle.tga",
    tag = MEDIA .. "tag.tga",
    flag = MEDIA .. "flag.tga",
    people = MEDIA .. "people.tga",
    tiles = MEDIA .. "tiles.tga", -- a list shown as tiles
    skull = MEDIA .. "skull.tga",
    swords = MEDIA .. "swords.tga",
    peaks = MEDIA .. "peaks.tga",
    star = MEDIA .. "star.tga",
    crown = MEDIA .. "crown.tga",
    sunburst = MEDIA .. "sunburst.tga",
    hammer = MEDIA .. "hammer.tga",
    horseshoe = MEDIA .. "horseshoe.tga",
    chest = MEDIA .. "chest.tga",
    backpack = MEDIA .. "backpack.tga",
    envelope = MEDIA .. "envelope.tga",
    -- Reactions to a friend's event (ChronicleService.REACTION_SETS).
    sad = MEDIA .. "sad.tga",
    cheer = MEDIA .. "cheer.tga",
    strong = MEDIA .. "strong.tga",
    clap = MEDIA .. "clap.tga",
    heart = MEDIA .. "heart.tga",
    fire = MEDIA .. "fire.tga",
    help = MEDIA .. "help.tga", -- offering help instead (ChronicleService.HELP)
    wave = MEDIA .. "wave.tga", -- up for a group (who is nearby, Sharing.lua)
    invite = MEDIA .. "invite.tga", -- invite into the group: an answer to an offer
    -- Icons of the entries in the settings tabs (feature.icon and others).
    share = MEDIA .. "share.tga",
    bell = MEDIA .. "bell.tga",
    discord = MEDIA .. "discord.tga",
    chat = MEDIA .. "chat.tga",
    shield = MEDIA .. "shield.tga",
    tooltip = MEDIA .. "tooltip.tga",
    menu = MEDIA .. "menu.tga",
    link = MEDIA .. "link.tga",
    trash = MEDIA .. "trash.tga",
    globe = MEDIA .. "globe.tga",
    compass = MEDIA .. "compass.tga",
    person = MEDIA .. "person.tga",
    drop = MEDIA .. "drop.tga",
    resize = MEDIA .. "resize.tga",
    clock = MEDIA .. "clock.tga",
    calendar = MEDIA .. "calendar.tga",
    shadow = MEDIA .. "shadow.tga",
    corner = MEDIA .. "corner.tga",
    headers = MEDIA .. "headers.tga",
    ember = MEDIA .. "ember.tga",
    grain = MEDIA .. "grain.tga",
    dash = MEDIA .. "dash.tga",
    logo = MEDIA .. "logo.tga",
    logoRound = MEDIA .. "logo-round.tga",
}

---------------------------------------------------------------------------
-- The modern window uses the selected family in three weights.
-- Game lettering stays in the storybook and on clients needing CJK glyphs.
---------------------------------------------------------------------------

-- Layout roles in UI units. Hairlines follow UI.Pixel at the current scale.
UI.space = { text = 4, action = 8, card = 12, panel = 16, section = 24 }
UI.controlHeight = 28
UI.iconGap = UI.space.action
UI.formGap = UI.space.panel

-- Sizes in UI units. Layout and measurement use the same role, including
-- when a widget reuses a label for another kind of content.
UI.fontSize = {
    wordmark = 22, tagline = 10, pageTitle = 20, pageDescription = 12,
    navigation = 13, secondaryNavigation = 12, tab = 12, fitMinimum = 11,
    splash = 24, releaseTitle = 28, detailTitle = 16, section = 12,
    featuredTitle = 13, cardTitle = 12, player = 12,
    body = 12, control = 12, metadata = 12, caption = 11,
    badge = 10, initial = 9, symbol = 15,
    statistic = 18, compactStatistic = 15,
    -- Storybook lettering and numbers inside pictures have their own scale.
    chapter = 22, chapterMark = 14, groupNames = 16, fellowName = 17,
    numeral = 18, portraitName = 22, pictureNumber = 24,
    eventNumber = 18, milestoneNumber = 26, lineNumber = 14, feedNumber = 22,
}

local FONT_DIR = MEDIA .. "Fonts\\"
local function Family(file, label)
    return {
        label = label,
        paths = {
            regular = FONT_DIR .. file .. "-Regular.ttf",
            medium = FONT_DIR .. file .. "-Medium.ttf",
            semibold = FONT_DIR .. file .. "-SemiBold.ttf",
        },
    }
end

UI.fontFamilies = {
    openSans = Family("OpenSans", "Open Sans"),
    inter = Family("Inter", "Inter"),
}
UI.fonts = UI.fontFamilies.openSans.paths

local GAME_FONT_LOCALES = { koKR = true, zhCN = true, zhTW = true }

UI.useClientFont = GAME_FONT_LOCALES[GetLocale and GetLocale() or ""]

-- weight: "regular" (default), "medium", "semibold" or "heading".
function UI.FontPath(weight)
    if UI.useClientFont then
        return STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
    end
    local skin = UI.skins and UI.skins[UI.skin]
    if weight == "heading" or (skin and skin.gameFont) then
        -- From the client's font object, so a Russian client gets the file
        -- with Cyrillic letters.
        local path = GameFontNormal and GameFontNormal.GetFont and GameFontNormal:GetFont()
        return type(path) == "string" and path or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
    end
    return UI.fonts[weight or "regular"] or UI.fonts.regular
end

---------------------------------------------------------------------------
-- Colours. A colour scheme ("accent") is a whole concept, not just one
-- colour: it tints every ground with its own hue and brings an accent that
-- runs from a base tone into a brighter one. The window is dark; there is
-- no light version.
--
-- Grounds are opaque and come from one lightness ladder, in the scheme's
-- hue; "hover", "pressed" and the like are washes laid over them.
---------------------------------------------------------------------------

local function hex(value, alpha)
    local r = tonumber(value:sub(1, 2), 16) / 255
    local g = tonumber(value:sub(3, 4), 16) / 255
    local b = tonumber(value:sub(5, 6), 16) / 255
    return { r, g, b, alpha or 1 }
end

-- hue in degrees, saturation and lightness 0..1
local function hsl(hue, saturation, lightness)
    local function channel(n)
        local k = (n + hue / 30) % 12
        local a = saturation * math.min(lightness, 1 - lightness)
        return lightness - a * math.max(-1, math.min(k - 3, 9 - k, 1))
    end
    return { channel(0), channel(8), channel(4), 1 }
end

local function mix(from, to, amount)
    return {
        from[1] + (to[1] - from[1]) * amount,
        from[2] + (to[2] - from[2]) * amount,
        from[3] + (to[3] - from[3]) * amount,
        1,
    }
end

local function alpha(color, value)
    return { color[1], color[2], color[3], value }
end

local WHITE, BLACK = { 1, 1, 1, 1 }, { 0, 0, 0, 1 }

-- Lightness of each ground and text level, and how much of the scheme's
-- saturation it takes ({ lightness, share }).
-- Lines and borders are lighter than the grounds they part, as in the window
-- the website draws (--card-border, --control-border, --divider there).
local ladder = {
    sidebar = { 0.050, 1 },
    window = { 0.072, 1 },
    windowBorder = { 0.018, 0.45 },
    navGround = { 0.066, 0.85 },
    navBorder = { 0.102, 0.65 },
    card = { 0.112, 1 },
    cardBorder = { 0.168, 0.65 }, -- a card on the window
    control = { 0.145, 1 },
    controlBorder = { 0.235, 0.65 }, -- a button or picture on a card
    field = { 0.055, 1 },
    fieldBorder = { 0.160, 0.9 },
    inset = { 0.055, 1 },
    divider = { 0.152, 0.55 }, -- keep dividers subdued on the darker cards
    gameEdge = { 0.420, 0.5 }, -- the game's own border art round a card, darkened (UI/Skins/)
    track = { 0.240, 0.9 },
}

-- Washes and fixed colours, the same in every scheme.
local washes = {
    title = hex("f0ede7"),
    text = hex("e5e2dc"),
    textDim = hex("ccc9c5"),
    textMuted = hex("afafb5"),
    discord = hex("5865f2"), -- Discord Blurple
    knob = hex("ffffff"),
    gameArt = { 1, 1, 1, 1 }, -- a picture of the game in its own colours
    pressed = { 0, 0, 0, 0.16 },
    hover = { 1, 1, 1, 0.045 },
    pressed = { 1, 1, 1, 0.08 },
    chip = { 1, 1, 1, 0.06 },
    thumb = { 1, 1, 1, 0.18 },
    sheen = { 1, 1, 1, 0.10 }, -- light catching the top edge of the window
    sheenSoft = { 1, 1, 1, 0.023 }, -- the same on a card
    sunken = { 0, 0, 0, 0.16 }, -- rows that lie deeper in their card
    grain = { 1, 1, 1, 0.02 }, -- noise over the grounds
    grainEnd = { 1, 1, 1, 0 }, -- where it fades out
    dusk = { 0, 0, 0, 0.22 }, -- the grounds grow darker towards the bottom
    clear = { 0, 0, 0, 0 },
    shadow = { 0, 0, 0, 0.55 },
    windowShadow = { 0, 0, 0, 0.40 },
    shadowSoft = { 0, 0, 0, 0.45 },
    -- Pictures of the chronicle: a death and a defeated foe have their own tones.
    deathGround = hex("2a2226"),
    deathLine = hex("40333a"),
    deathInk = hex("c8a9b3"),
    bossGround = hex("2e2416"),
    bossLine = hex("f2a93b", 0.5),
    bossInk = hex("f2c36a"),
    success = hex("83dc99"),
    warning = hex("f5b14c"),
    danger = hex("fa7878"),
    levelClose = hex("83dc99"),
    levelMedium = hex("f6d766"),
    shareInk = hex("7cc4ff"), -- what goes to other players (the welcome page)
    -- The pictures of the settings (UI/Previews/) show the game, not the
    -- window, in the game's own colours: chat, tooltip, menu, Battle.net,
    -- the minimap, the classes. Their night sky follows the scheme (see
    -- Compose).
    sceneCaption = { 0, 0, 0, 0.42 },
    chatBox = { 0, 0, 0, 0.38 },
    chatGuild = { 0.25, 1, 0.25, 1 },
    chatParty = { 0.667, 0.667, 1, 1 },
    chatSystem = { 1, 1, 0, 1 },
    chatWhite = { 1, 1, 1, 1 },
    chatFamulus = hex("ffb347"), -- the prefix of the addon's own lines (Core/Init.lua)
    tooltipFill = { 0.035, 0.04, 0.1, 0.95 },
    tooltipBorder = hex("5d6470"),
    tooltipLabel = { 0.61, 0.64, 0.73, 1 }, -- as Modules/Aliases/TooltipAliases.lua writes "Alias"
    tooltipGuild = hex("8ef08e"),
    tooltipOffline = hex("aaaaaa"),
    menuTitle = { 1, 0.82, 0, 1 },
    bnetBlue = { 0.51, 0.77, 1, 1 },
    bnetFill = { 0.04, 0.06, 0.1, 0.94 },
    bnetBorder = { 0.51, 0.77, 1, 0.25 },
    bnetChip = { 0.51, 0.77, 1, 0.12 },
    bnetGrey = { 0.54, 0.6, 0.66, 1 },
    guildyFill = { 0.055, 0.063, 0.08, 0.94 },
    guildyBorder = { 1, 1, 1, 0.12 },
    guildyHead = hex("e9d9a8"),
    minimapGround = hex("3a5246"),
    minimapLand = { 0.42, 0.49, 0.29, 0.7 },
    minimapWater = { 0.17, 0.26, 0.33, 0.8 },
    minimapRim = hex("8a7a55"),
    gameClassWARRIOR = hex("c69b6d"),
    gameClassPALADIN = hex("f48cba"),
    gameClassHUNTER = hex("aad372"),
    gameClassROGUE = hex("fff468"),
    gameClassPRIEST = hex("ffffff"),
    gameClassSHAMAN = hex("0070dd"),
    gameClassMAGE = hex("3fc7eb"),
    gameClassWARLOCK = hex("8788ee"),
    gameClassDRUID = hex("ff7c0a"),
    -- The window's own words for classes and factions (UI.Colored): the
    -- game's colours at about half their saturation and of like lightness,
    -- so that none outshines the accent. The priest's white would be the
    -- text's, so ivory.
    classWARRIOR = hex("b9a692"),
    classPALADIN = hex("d396b1"),
    classHUNTER = hex("adc093"),
    classROGUE = hex("d7d288"),
    classPRIEST = hex("dedacf"),
    classSHAMAN = hex("5f95ca"),
    classMAGE = hex("7fb9c9"),
    classWARLOCK = hex("9696cf"),
    classDRUID = hex("ce9a6c"),
    factionHorde = hex("c7837f"),
    factionAlliance = hex("829ac8"),
}

-- hue and saturation tint the grounds; tones are the accent's base tone, its
-- brighter end and the colour of text on it.
local accents = {
    lemon = { hue = 190, saturation = 0.19, tones = { "f2d640", "fff29a", "2a2404" } },
    mint = { hue = 226, saturation = 0.30, tones = { "35d3bf", "92f0a8", "04211d" } },
    rose = { hue = 330, saturation = 0.13, tones = { "f86991", "ff9d8c", "2b0711" } },
    lilac = { hue = 240, saturation = 0.19, tones = { "9985ff", "e08cff", "120b33" } },
    amber = { hue = 257, saturation = 0.13, tones = { "f2a93b", "ffd670", "1a1206" } },
}
-- A skin with colours of its own adds its scheme here (UI/Skins/); it is not
-- offered as a scheme. fixed: tokens it sets outright ({ r, g, b, a }), after
-- the rest is composed, so every token a scheme has, it has too.
UI.schemes = accents

UI.accents = { "lemon", "mint", "rose", "lilac", "amber" }
local DEFAULT_ACCENT = "lemon"

local colors = {}
UI.colors = colors

-- Fills the colour table for a scheme; returns true if anything changed.
local currentAccent
local function Compose(accent)
    accent = accents[accent] and accent or DEFAULT_ACCENT
    if accent == currentAccent then
        return false
    end
    currentAccent = accent
    local scheme = accents[accent]

    for token, step in pairs(ladder) do
        colors[token] = hsl(scheme.hue, scheme.saturation * step[2], step[1])
    end
    for token, value in pairs(washes) do
        colors[token] = value
    end

    local base, bright = hex(scheme.tones[1]), hex(scheme.tones[2])
    -- Keep feedback distinct from the nearest scheme accent.
    if accent == "mint" then colors.success = hex("a2e77d") end
    if accent == "rose" then colors.danger = hex("ff8062") end
    if accent == "amber" then colors.warning = hex("ffe477") end
    colors.accent = base
    colors.accent2 = bright
    colors.onAccent = hex(scheme.tones[3])
    colors.accentSoft = alpha(base, 0.16)
    colors.accentLine = alpha(base, 0.55)
    colors.accentGlow = alpha(base, 0.25) -- halo around what is switched on
    colors.accentHaze = alpha(base, 0.20) -- the glow behind the logo
    colors.navFade = alpha(base, 0.14)
    colors.previewEdge = mix(colors.cardBorder, base, 0.16)
    colors.navEdge = mix(colors.navBorder, base, 0.26)
    colors.accentFade = alpha(base, 0.14) -- selected row in the rail ...
    colors.accentFadeEnd = alpha(base, 0.04) -- ... fading out to the right
    colors.accentEdge = mix(base, BLACK, 0.38) -- border of a filled button
    -- Keep dark lettering legible at the darker end of every gradient.
    colors.primaryFace = mix(base, BLACK, 0.04)
    colors.primaryEnd = mix(colors.primaryFace, bright, 0.46)
    colors.accentRim = mix(colors.primaryFace, WHITE, 0.16)
    colors.accentRim2 = mix(colors.primaryEnd, WHITE, 0.16)
    colors.knobEdge = alpha(colors.window, 0.55)
    colors.frameMetal = mix(colors.controlBorder, base, 0.22)
    colors.frameLight = mix(colors.frameMetal, WHITE, 0.34)
    colors.frameShade = mix(colors.frameMetal, BLACK, 0.58)
    colors.frameTrim = mix(colors.frameLight, bright, 0.19)
    colors.celebrationViolet = hex(accents.lilac.tones[1])
    colors.celebrationSilver = mix(colors.celebrationViolet, WHITE, 0.72)
    colors.celebrationAmber = hex(accents.amber.tones[1])
    colors.celebrationGold = hex(accents.amber.tones[2])
    -- Keep the glow in the scheme's hue, with a warmer core to the sparks.
    -- Fade alpha alone. Fading the RGB channels to black as well makes
    -- the wash drop off too quickly and darkens its lower edge.
    colors.headerLight = alpha(mix(colors.control, base, 0.41), 0.22)
    colors.headerFade = alpha(colors.headerLight, 0)
    colors.headerGlow = alpha(bright, 0.12)
    colors.headerArt = alpha(mix(bright, WHITE, 0.18), 0.17)
    colors.mainDivider = mix(colors.divider, base, 0.13)
    colors.ember = mix(bright, hex("ffd185"), 0.38)
    colors.accentDeep = mix(base, BLACK, 0.80) -- ground of a picture in the chronicle
    colors.accentTrail = alpha(base, 0.18) -- the line the chronicle's events hang on (0.28 until 2026-11-30)
    colors.accentNone = alpha(base, 0) -- where an accent line fades out
    colors.cardActive = alpha(base, 0.26) -- border of a card that stands out (a milestone, the chosen one)
    -- The night sky of the settings' pictures, as on the website (styles.css:
    -- --sky-top, --sky-low on a dusk, --moon-mid, --moon-rim, --moon-blue).
    local hue, saturation = scheme.hue, scheme.saturation
    colors.skyTop = hsl(hue, math.min(1, saturation * 1.9), 0.04)
    colors.skyLow = mix(hsl(hue, math.min(1, saturation * 2), 0.17), base, 0.12)
    colors.star = alpha(hsl(hue, math.min(1, saturation * 0.9), 0.945), 1) -- animations set its opacity
    colors.moonRim = mix(base, WHITE, 0.38)
    colors.moonMid = mix(bright, WHITE, 0.5)
    colors.moonCore = { 1, 1, 1, 0.75 }
    colors.moonHalo = alpha(bright, 0.3)
    colors.moonGlow = alpha(base, 0.16)
    colors.moonBlue = hsl(hue + 18, 0.46, 0.78)
    colors.moonBlueHalo = alpha(colors.moonBlue, 0.35)
    -- Every scheme in small, whichever is chosen: the picture of the choice.
    for id, each in pairs(accents) do
        colors["schemeWindow_" .. id] = hsl(each.hue, each.saturation, ladder.window[1])
        colors["schemeCard_" .. id] = hsl(each.hue, each.saturation, ladder.card[1])
        colors["schemeTrack_" .. id] = hsl(each.hue, each.saturation * ladder.track[2], ladder.track[1])
        colors["schemeAccent_" .. id] = hex(each.tones[1])
        colors["schemeAccent2_" .. id] = hex(each.tones[2])
    end
    colors.primaryInk = colors.onAccent -- the label of the main button
    for token, value in pairs(scheme.fixed or {}) do
        colors[token] = value
    end
    -- Keep button edges independent of picture borders and metal trim.
    colors.buttonBorder = mix(colors.control, colors.controlBorder, 0.68)
    colors.buttonHover = mix(colors.buttonBorder, colors.accent, 0.68)
    colors.secondaryInk = mix(colors.text, WHITE, 0.42)
    colors.secondaryEdge = mix(colors.buttonBorder, colors.textDim, 0.08)
    colors.settingSelected = alpha(colors.accent, 0.065)
    colors.input = mix(colors.window, BLACK, 0.40)
    -- Rows sit directly on the window. Only standalone posts rise above it.
    colors.infoPanel = mix(colors.window, BLACK, 0.22)
    colors.board = mix(colors.window, colors.card, 0.55)
    colors.panoramaTop = alpha(colors.board, 0)
    colors.panoramaBottom = alpha(colors.window, 0.89)
    colors.boardBorder = mix(colors.board, colors.cardBorder, 0.60)
    colors.rowSelected = alpha(colors.accent, 0.11)
    colors.cardHover = alpha(colors.accent, 0.045)
    colors.listHeading = mix(colors.textDim, colors.text, 0.22)
    colors.inputCard = mix(colors.board, BLACK, 0.48)
    -- Keep the same edge contrast against the background of each field.
    local fieldEdge = 0.13
    colors.inputBorder = mix(colors.window, WHITE, fieldEdge)
    colors.inputCardBorder = mix(colors.board, WHITE, fieldEdge)
    colors.inputHover = mix(colors.inputBorder, colors.accent, 0.45)
    colors.inputHint = mix(colors.textDim, colors.text, 0.1)
    return true
end
Compose(DEFAULT_ACCENT)

function UI.Color(name)
    local c = colors[name] or colors.text
    return c[1], c[2], c[3], c[4]
end

-- Colour of a scheme's swatch, independent of the chosen scheme.
function UI.AccentSwatch(accent)
    local scheme = accents[accent] or accents[DEFAULT_ACCENT]
    local c = hex(scheme.tones[1])
    return c[1], c[2], c[3], 1
end

---------------------------------------------------------------------------
-- Painting. mode: "fill" (SetColorTexture), "tint" (SetVertexColor on an
-- image) or "ink" (SetTextColor). alpha multiplies the token's alpha.
---------------------------------------------------------------------------

-- The window paints thousands of regions with a few dozen colours, so a
-- region does not get a record of its own: it points to the one record of its
-- mode, token and alpha, and a level for fading (UI.SetLevel) is kept apart,
-- only while it is not 1. A record per region would cost about 0.2 KB each,
-- a good part of the window's memory.
local painted = setmetatable({}, { __mode = "k" }) -- region -> shared record
local levels = setmetatable({}, { __mode = "k" }) -- painted region -> level other than 1
local shaded = setmetatable({}, { __mode = "k" }) -- textures with a gradient, see UI.Shade
local records = {} -- mode -> token -> alpha -> { mode, token, alpha }

local function Record(mode, token, alpha)
    local byToken = records[mode]
    if not byToken then
        byToken = {}
        records[mode] = byToken
    end
    local byAlpha = byToken[token]
    if not byAlpha then
        byAlpha = {}
        byToken[token] = byAlpha
    end
    local record = byAlpha[alpha]
    if not record then
        record = { mode = mode, token = token, alpha = alpha }
        byAlpha[alpha] = record
    end
    return record
end

local function Apply(region, entry)
    local r, g, b, a = UI.Color(entry.token)
    a = a * entry.alpha * (levels[region] or 1)
    if entry.mode == "fill" then
        region:SetColorTexture(r, g, b, a)
    elseif entry.mode == "tint" then
        region:SetVertexColor(r, g, b, a)
    elseif entry.mode == "swipe" then
        region:SetSwipeColor(r, g, b, a)
    else
        region:SetTextColor(r, g, b, a)
    end
end

local function Paint(mode, region, token, alpha)
    if shaded[region] then
        -- A gradient lives in the vertex colours; a plain fill must clear it.
        shaded[region] = nil
        levels[region] = nil
        region:SetVertexColor(1, 1, 1, 1)
    end
    -- A level set while it was painted stays.
    local entry = Record(mode, token, alpha or 1)
    painted[region] = entry
    Apply(region, entry)
end

function UI.Paint(texture, token, alpha)
    Paint("fill", texture, token, alpha)
end

function UI.Tint(texture, token, alpha)
    Paint("tint", texture, token, alpha)
end

-- The swipe of a Cooldown frame, which has no vertex colour of its own.
function UI.Swipe(cooldown, token, alpha)
    Paint("swipe", cooldown, token, alpha)
end

function UI.Ink(fontString, token, alpha)
    Paint("ink", fontString, token, alpha)
end

local function ColoredText(text, r, g, b)
    return string.format("|cff%02x%02x%02x%s|r", math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5), text)
end

-- A word in its own colour within a line ("Mage" in "Mage · Guild"), as the
-- game's colour code. Only for fixed tokens (classes, factions): a word
-- written this way does not follow a change of scheme. Without a word, nil.
function UI.Colored(token, text)
    if text == nil or text == "" then
        return text
    end
    return ColoredText(text, UI.Color(token))
end

function UI.QuestRewardName(name, quality)
    local color = quality and ColorManager and ColorManager.GetColorDataForItemQuality
        and ColorManager.GetColorDataForItemQuality(quality)
    if color then
        return ColoredText(name, color.r, color.g, color.b)
    end
    return name
end

-- Use the same player-relative difficulty as Forever's quest log. Fictional
-- demo quests have a level but no ID to look up.
function UI.QuestLevel(id, level)
    local text = string.format("[%d]", level)
    local color
    if id and C_PlayerInfo and C_PlayerInfo.GetContentDifficultyQuestForPlayer and GetDifficultyColor then
        local difficulty = C_PlayerInfo.GetContentDifficultyQuestForPlayer(id)
        if not ns.IsSecret(difficulty) and difficulty ~= nil then
            color = GetDifficultyColor(difficulty)
        end
    end
    if ns.IsSecret(color) then return text end
    if not color and GetQuestDifficultyColor then
        color = GetQuestDifficultyColor(level)
    end
    if not ns.IsSecret(color) and color and not ns.IsSecret(color.r) and not ns.IsSecret(color.g)
        and not ns.IsSecret(color.b) and color.r and color.g and color.b then
        return ColoredText(text, color.r, color.g, color.b)
    end
    return text
end

-- A path through the window in a text, written {Settings » Appearance} in the
-- locale files: shown in the accent, without the braces. ns.L does it for every
-- text it reads. Like UI.Colored it keeps the accent of the moment it is read.
-- At least two letters: c_date's {y}, {m} and {d} are no paths.
function UI.Breadcrumbs(text)
    return (string.gsub(text, "{([^{}][^{}]+)}", function(path)
        return UI.Colored("accent", path)
    end))
end

local function ApplyShade(texture, entry)
    local r1, g1, b1, a1 = UI.Color(entry.from)
    local r2, g2, b2, a2 = UI.Color(entry.to)
    local function At(position)
        return CreateColor(
            r1 + (r2 - r1) * position,
            g1 + (g2 - g1) * position,
            b1 + (b2 - b1) * position,
            (a1 + (a2 - a1) * position) * entry.alpha * (entry.level or 1)
        )
    end
    if entry.textured then
        texture:SetVertexColor(1, 1, 1, 1)
    else
        texture:SetColorTexture(1, 1, 1, 1)
    end
    if entry.vertical then
        -- The client shades from the bottom up; ours runs from the top down.
        texture:SetGradient("VERTICAL", At(entry.stop), At(entry.start))
    else
        texture:SetGradient("HORIZONTAL", At(entry.start), At(entry.stop))
    end
end

-- Shades a texture from one colour token into another: "HORIZONTAL" from
-- left to right, "VERTICAL" from top to bottom. Follows the theme like
-- UI.Paint does.
-- opts: start, stop (the part of the whole gradient this texture shows,
-- 0..1; for shapes made of several textures), alpha, textured (an image
-- instead of a plain fill).
function UI.Shade(texture, orientation, fromToken, toToken, opts)
    opts = opts or {}
    if not (texture.SetGradient and CreateColor) then
        -- No gradient support: the base tone alone.
        Paint(opts.textured and "tint" or "fill", texture, fromToken, opts.alpha)
        return
    end
    painted[texture], levels[texture] = nil, nil
    local entry = shaded[texture]
    if not entry then
        entry = {}
        shaded[texture] = entry
    end
    entry.vertical = orientation == "VERTICAL"
    entry.from, entry.to = fromToken, toToken
    entry.start, entry.stop = opts.start or 0, opts.stop or 1
    entry.alpha = opts.alpha or 1
    entry.textured = opts.textured and true or false
    ApplyShade(texture, entry)
end

-- Opacity of a painted or shaded region on top of its colour's own alpha,
-- for fading. Not SetAlpha: on a texture that shares the vertex alpha with
-- SetVertexColor, so it would overwrite the alpha of a tinted image.
function UI.SetLevel(region, level)
    local entry = painted[region]
    if entry then
        if (levels[region] or 1) ~= level then
            levels[region] = level ~= 1 and level or nil
            Apply(region, entry)
        end
        return
    end
    entry = shaded[region]
    if entry and (entry.level or 1) ~= level then
        entry.level = level
        ApplyShade(region, entry)
    end
end

-- Follows the saved scheme; repaints everything that was painted.
function UI.ApplyTheme()
    -- A skin with colours of its own (UI/Skins/) wins over the chosen scheme.
    local skin = UI.skins and UI.skins[UI.skin]
    if not Compose(skin and skin.scheme or ns:GetOption("general", "accent")) then
        return
    end
    for region, entry in pairs(painted) do
        Apply(region, entry)
    end
    for texture, entry in pairs(shaded) do
        ApplyShade(texture, entry)
    end
    ns:Fire("THEME_CHANGED")
end

ns:On("OPTION_CHANGED", function(section, key)
    if section == "general" and key == "accent" then
        UI.ApplyTheme()
    end
end)
ns:On("PROFILE_CHANGED", UI.ApplyTheme)
ns:On("DATABASE_READY", UI.ApplyTheme)

-- Size of one physical screen pixel in the frame's coordinates, so hairlines
-- stay crisp at every UI scale.
function UI.Pixel(frame)
    if PixelUtil and PixelUtil.GetNearestPixelSize then
        return PixelUtil.GetNearestPixelSize(1, frame:GetEffectiveScale(), 1)
    end
    return 1
end

---------------------------------------------------------------------------
-- Tweens. The driver frame is hidden (and therefore costs nothing) whenever
-- no animation is running.
---------------------------------------------------------------------------

local driver = CreateFrame("Frame")
driver:Hide()
local tweens = {}

driver:SetScript("OnUpdate", function(_, elapsed)
    for i = #tweens, 1, -1 do
        -- A tween that ends may cancel others (a feed card that goes takes
        -- its slide and resize along); then the list is shorter than i.
        local tween = tweens[i]
        if tween then
            tween.elapsed = tween.elapsed + elapsed
            local progress = tween.elapsed / tween.duration
            if progress >= 1 then
                progress = 1
                table.remove(tweens, i)
            end
            local rest = 1 - progress
            tween.fn(1 - rest * rest * rest) -- ease out
        end
    end
    if #tweens == 0 then
        driver:Hide()
    end
end)

-- fn(progress) is called every frame with progress easing from 0 to 1.
-- A new tween for the same key replaces the running one.
function UI.CancelTween(key)
    for i = #tweens, 1, -1 do
        if tweens[i].key == key then
            table.remove(tweens, i)
            if #tweens == 0 then driver:Hide() end
            return
        end
    end
end

function UI.Tween(key, duration, fn)
    for i = #tweens, 1, -1 do
        local tween = tweens[i]
        if tween.key == key then
            tween.elapsed, tween.duration, tween.fn = 0, duration, fn
            return
        end
    end
    tweens[#tweens + 1] = { key = key, elapsed = 0, duration = duration, fn = fn }
    if #tweens == 1 then driver:Show() end
end
