-- What the settings consist of: an item per switch, option or line of text, and
-- the tabs of the Settings page built from them.

local _, ns = ...
local L = ns.L
local UI = ns.UI
local O = UI.Options

local WINDOW_SCALES = { 80, 90, 100, 110, 120, 130, 140 }
local AREA_ICONS = O.AREA_ICONS
-- Icons of the addon's own settings in their entries (features: feature.icon).
local GENERAL_ICONS = {
    language = "globe",
    timeFormat = "clock",
    dateFormat = "calendar",
    chatOutput = "chat",
    minimapButton = "compass",
    charProfile = "person",
    skin = "tooltip",
    font = "tag",
    accent = "drop",
    embers = "sparkle",
    windowScale = "resize",
    chronicleNames = "tag",
}
-- Their pictures (UI/Previews/; features: feature.preview).
local GENERAL_PREVIEWS = {
    language = "lang",
    timeFormat = "time",
    dateFormat = "date",
    chatOutput = "chatfam",
    minimapButton = "minimap",
    charProfile = "profile",
    skin = "skin",
    font = "font",
    accent = "accent",
    embers = "embers",
    windowScale = "scale",
    chronicleNames = "names",
}

---------------------------------------------------------------------------
-- Items
---------------------------------------------------------------------------

local function FeatureItem(feature)
    -- A paused feature only needs a persistent note if the player chose it.
    -- Hovering a disabled switch always explains the prerequisite.
    local function Reason(hover)
        if not feature:IsAvailable() then return L.ui_unavailable end
        if feature.failed then return L.ui_failed end
        if not ns:IsCategoryEnabled(feature.category) and (hover or ns:GetOption(feature.id, "enabled")) then
            return L.ui_paused_category:format(L["area_" .. feature.category])
        end
    end
    local function unusable()
        return feature.failed or not feature:IsAvailable()
    end
    return {
        kind = "toggle",
        id = feature.id,
        section = feature.id,
        icon = feature.icon or AREA_ICONS[feature.category] or "sparkle",
        -- A picture of what the feature does, shown above it in its
        -- settings tab: the name of its scene (UI/Previews/).
        preview = feature.preview,
        default = function()
            return ns:GetDefault(feature.id, "enabled")
        end,
        label = function()
            return L["f_" .. feature.id]
        end,
        desc = function()
            return L["f_" .. feature.id .. "_desc"]
        end,
        note = function()
            return Reason(false)
        end,
        reason = function()
            return Reason(true)
        end,
        disabled = function()
            return unusable() or not ns:IsCategoryEnabled(feature.category)
        end,
        -- Shows the player's own choice even while the category is off.
        get = function()
            return not unusable() and ns:GetOption(feature.id, "enabled")
        end,
        set = function(value)
            ns:SetOption(feature.id, "enabled", value)
        end,
    }
end

local function OptionItem(feature, option)
    local prefix = "o_" .. feature.id .. "_" .. option.key
    local item = {
        kind = option.type,
        id = feature.id .. "." .. option.key,
        child = not option.standalone,
        preview = option.preview,
        section = feature.id,
        -- Options of a group (option.group) are shown together as chips,
        -- each with its icon, below a heading of their own.
        group = option.group,
        icon = option.icon,
        -- Pointed at, the feature's picture may show what this option does.
        optionKey = option.key,
        default = function()
            return ns:GetDefault(feature.id, option.key)
        end,
        label = function()
            return L[prefix]
        end,
        desc = function()
            return L[prefix .. "_desc"]
        end,
        disabled = function()
            return not feature.enabled or (option.dependsOn ~= nil and not feature:Get(option.dependsOn))
        end,
        reason = function()
            if feature.enabled and option.dependsOn then
                return L.ui_tip_enable:format(L["o_" .. feature.id .. "_" .. option.dependsOn])
            end
            return L.ui_tip_enable:format(L["f_" .. feature.id])
        end,
        get = function()
            return ns:GetOption(feature.id, option.key)
        end,
        set = function(value)
            ns:SetOption(feature.id, option.key, value)
        end,
    }
    if option.type == "select" then
        item.values = function()
            local list = {}
            for i, value in ipairs(option.values) do
                -- A number names itself (the live feed's count).
                list[i] = { value = value, text = type(value) == "number" and tostring(value) or L[prefix .. "_" .. value] }
            end
            return list
        end
    end
    if option.heading then
        item.headingId = option.heading
        item.heading = function()
            return L["o_" .. feature.id .. "_" .. option.heading]
        end
    end
    if option.group then
        local group = "o_" .. feature.id .. "_" .. option.group
        item.groupLabel = function()
            return L[group]
        end
        item.groupDesc = function()
            return L[group .. "_desc"]
        end
    end
    return item
end

-- An option of the addon itself. Unlike feature rows, it resets on its own
-- (key) instead of with its whole section.
local function GeneralItem(key, kind, values)
    return {
        kind = kind,
        id = "general." .. key,
        summaryKey = kind ~= "toggle" and ("g_" .. key .. "_short") or nil,
        section = "general",
        icon = GENERAL_ICONS[key] or "gear",
        preview = GENERAL_PREVIEWS[key],
        key = key,
        default = function()
            return ns:GetDefault("general", key)
        end,
        label = function()
            return L["g_" .. key]
        end,
        desc = function()
            return L["g_" .. key .. "_desc"]
        end,
        get = function()
            return ns:GetOption("general", key)
        end,
        set = function(value)
            ns:SetOption("general", key, value)
        end,
        values = values,
    }
end

-- The master switch of a main feature, first on its tab in the settings.
local function CategoryItem(category)
    return {
        kind = "toggle",
        id = "categories." .. category,
        section = "categories",
        icon = AREA_ICONS[category] or "sparkle",
        preview = "areas",
        key = category,
        default = function()
            return ns:GetDefault("categories", category)
        end,
        label = function()
            return L["area_" .. category]
        end,
        desc = function()
            return L["area_" .. category .. "_desc"]
        end,
        get = function()
            return ns:IsCategoryEnabled(category)
        end,
        set = function(value)
            ns:SetOption("categories", category, value)
        end,
    }
end

local function InfoItem(key, value)
    return {
        kind = "info",
        label = function()
            return L["about_" .. key]
        end,
        desc = value,
    }
end

local function AppendFeature(items, feature)
    items[#items + 1] = FeatureItem(feature)
    for _, option in ipairs(feature.options) do
        items[#items + 1] = OptionItem(feature, option)
    end
end

local function FeatureItems(category)
    local items = {}
    for _, feature in ipairs(ns.featureList) do
        if feature.category == category and feature:IsShown() then
            AppendFeature(items, feature)
        end
    end
    return items
end

---------------------------------------------------------------------------
-- Pages and tabs
---------------------------------------------------------------------------

-- A main feature's settings tab: its master switch, then its
-- features, each followed by its options. Shown as entries with the chosen
-- one in full (split). No `category`: switched off, the tab still shows the
-- switch that turns it on again.
local function CategoryTab(category)
    local items = FeatureItems(category)
    table.insert(items, 1, CategoryItem(category))
    -- A list of its own: a layout may add to the settings (for reset)
    -- what it shows in a block of its own.
    local shown = {}
    for index, item in ipairs(items) do
        shown[index] = item
    end
    local blocks = { { items = shown } }
    return {
        id = "settings",
        split = true,
        label = function()
            return L.cat_general
        end,
        settings = items,
        blocks = function()
            return blocks
        end,
    }
end

-- A tab of the addon's own settings, shown like the features' (split). An
-- item with hidden() is left out while that says so.
local function SimpleTab(id, items)
    return {
        id = id,
        split = true,
        label = function()
            return L["ui_tab_" .. id]
        end,
        settings = items,
        blocks = function()
            local shown = {}
            for _, item in ipairs(items) do
                if not (item.hidden and item.hidden()) then
                    shown[#shown + 1] = item
                end
            end
            return { { items = shown } }
        end,
    }
end

-- Only addon-wide settings live on the global page.
local function SettingsTabs()
    local profileItem = GeneralItem("charProfile", "toggle")
    profileItem.section, profileItem.key = nil, nil -- not part of a profile; reset leaves it alone
    profileItem.get = function()
        return ns:UsesCharacterProfile()
    end
    profileItem.set = function(value)
        ns:SetUseCharacterProfile(value)
    end

    local general = SimpleTab("general", {
        GeneralItem("chatOutput", "toggle"),
        GeneralItem("minimapButton", "toggle"),
        profileItem,
    })
    local feed = ns.features.liveFeed
    local widgetSwitch = FeatureItem(feed)
    widgetSwitch.controls = { "ui_widget_expand", "ui_widget_dismiss", "ui_widget_dismissAll" }
    widgetSwitch.find = function()
        local words = { widgetSwitch.label(), widgetSwitch.desc(), L.ui_widget_controls }
        for _, key in ipairs(widgetSwitch.controls) do
            words[#words + 1] = L[key] .. " " .. L[key .. "_desc"]
        end
        return table.concat(words, " ")
    end
    local function WidgetSection(key, icon)
        local prefix = "o_liveFeed_" .. key
        return {
            kind = "info", id = "widget." .. key, icon = icon, preview = feed.preview,
            optionSwitch = widgetSwitch,
            label = function() return L[prefix] end,
            desc = function() return L[prefix .. "_desc"] end,
        }
    end
    local widgetItems = { widgetSwitch }
    local sections = {
        { WidgetSection("look", "tooltip") },
        { WidgetSection("events", "people") },
        { WidgetSection("cards", "sparkle") },
    }
    for _, option in ipairs(feed.options) do
        local item = OptionItem(feed, option)
        local target = widgetItems
        if option.group then
            target = sections[3]
        elseif option.heading == "look" then
            target = sections[1]
            item.heading, item.headingId = nil, nil
        elseif option.heading then
            target = sections[2]
        end
        target[#target + 1] = item
    end
    for _, section in ipairs(sections) do
        for _, item in ipairs(section) do widgetItems[#widgetItems + 1] = item end
    end
    local widget = SimpleTab("widget", widgetItems)
    widget.startAtTop = true -- Show the mouse instructions when entering the tab.

    -- The look: the window's own or the game's (UI/Skins/), as far as the
    -- client can draw it. A skin with colours of its own hides the scheme
    -- and the sparks; they keep their value.
    local skinItem = GeneralItem("skin", "select", function()
        local list = {}
        for _, id in ipairs(UI.SKINS) do
            if UI.SkinAvailable(id) then
                list[#list + 1] = { value = id, text = L["g_skin_" .. id] }
            end
        end
        return list
    end)
    local function ownColours()
        return UI.skins[UI.skin].scheme ~= nil
    end
    local fontItem = GeneralItem("font", "select", function()
        local list = {}
        for i, id in ipairs({ "openSans", "inter" }) do
            list[i] = { value = id, text = UI.fontFamilies[id].label }
        end
        return list
    end)
    fontItem.hidden = function()
        return UI.useClientFont or UI.skins[UI.skin].gameFont
    end
    local accentItem = GeneralItem("accent", "swatch", function()
        return UI.accents
    end)
    local embersItem = GeneralItem("embers", "toggle")
    accentItem.hidden, embersItem.hidden = ownColours, ownColours

    local appearance = SimpleTab("appearance", {
        skinItem,
        accentItem,
        fontItem,
        embersItem,
        GeneralItem("windowScale", "select", function()
            local list = {}
            for i, percent in ipairs(WINDOW_SCALES) do
                list[i] = { value = percent, text = percent .. "%" }
            end
            return list
        end),
    })

    -- How Famulus writes: its language, the clock and the order of a date.
    local languageItem = GeneralItem("language", "select", function()
        local list = { { value = "auto", text = L.lang_auto, icon = "globe" } }
        for _, code in ipairs(ns:GetLocaleCodes()) do
            list[#list + 1] = { value = code, text = ns.locales[code].lang_name or code, separator = #list == 1 }
        end
        return list
    end)
    -- A saved language that is not offered (yet) speaks the client's, so it reads so.
    local savedLanguage = languageItem.get
    languageItem.get = function()
        local code = savedLanguage()
        return ns:IsLocaleOffered(code) and code or "auto"
    end
    local language = SimpleTab("language", {
        languageItem,
        -- Each clock and order by an example: today at 21:40, today's date.
        GeneralItem("timeFormat", "select", function()
            local today = date("*t")
            local evening = time({ year = today.year, month = today.month, day = today.day, hour = 21, min = 40 })
            local list = {}
            for index, format in ipairs(ns.TIME_FORMATS) do
                list[index] = { value = format, text = ns.FormatTime(evening, format) }
            end
            return list
        end),
        GeneralItem("dateFormat", "select", function()
            local year, month, day = string.match(date("%Y-%m-%d"), "^(%d+)-(%d+)-(%d+)$")
            local list = { { value = "auto", text = L.g_dateFormat_auto, icon = "clock" } }
            for _, pattern in ipairs(ns.DATE_FORMATS) do
                list[#list + 1] = { value = pattern, text = ns.FormatDate(year, month, day, pattern) }
            end
            return list
        end),
    })
    return { general, widget, appearance, language }
end

O.GeneralItem, O.InfoItem, O.CategoryTab, O.SettingsTabs = GeneralItem, InfoItem, CategoryTab, SettingsTabs
