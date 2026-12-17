-- Setup shares the news stage. Only explicit switch clicks change settings.
local _, ns = ...
local UI, L = ns.UI, ns.L
local Welcome = {}
UI.Welcome = Welcome

-- Existing users who already configured social features can start Setup from About.
Welcome.FEATURES = { "friends", "rememberFellows", "nearbyFriends" }

-- Each page has an area switch and, where useful, individual preferences.
-- Switching the area off preserves those preferences. Single-feature areas
-- expose the feature itself and restore its category only on explicit opt-in.
local AREAS = {
    { key = "chronicle", preview = "book", primaryLabel = "ui_tab_mine", alternateIcon = "bell", alternate = "feed", alternateLabel = "f_liveFeed",
        audience = "ui_welcome_shares", controls = {
            { "sharing" }, { "ownJourney" }, { "friends" }, { "liveFeed" },
            { "sharing", "reactions" }, { "groupChat" },
        } },
    { key = "campfire", preview = "fellows", primaryLabel = "ui_tab_fellows", alternateIcon = "wave", alternate = "nearby", alternateLabel = "ui_tab_nearby",
        audience = "ui_welcome_local", controls = {
            { "rememberFellows" }, { "rememberFellows", "friendsOnly" },
            { "nearbyFriends" }, { "nearbyFriends", "guild" },
        } },
    { key = "readiness", preview = "setupPlans", audience = "ui_welcome_shares", single = true },
    { key = "exchange", preview = "guildBoard", primaryLabel = "area_exchange", alternateIcon = "backpack", alternate = "stock", alternateLabel = "ui_setup_stock",
        audience = "ui_setup_guild", single = true },
    { key = "aliases", preview = "chat", primaryLabel = "f_chatAliases", alternateIcon = "tooltip", alternate = "tooltip", alternateLabel = "f_tooltipAliases",
        audience = "ui_welcome_local", controls = { { "chatAliases" }, { "tooltipAliases" }, { "aliasMenu" }, { "accountAliases" } } },
}

local function Active(area)
    if area.single then
        return ns.features[area.key].enabled and (area.key ~= "readiness" or ns.features.sharing.enabled)
    end
    for _, control in ipairs(area.controls) do
        if not control[2] and ns.features[control[1]].enabled then return true end
    end
    return false
end

local function Defaults()
    if not ns:IsSectionDefault("categories") then return false end
    for _, area in ipairs(AREAS) do
        if area.single and not ns:IsSectionDefault(area.key) then return false end
        for _, control in ipairs(area.controls or {}) do
            if not ns:IsSectionDefault(control[1]) then return false end
        end
    end
    return true
end

local function Usable(feature)
    return feature and not feature.failed and feature:IsAvailable()
end

-- The window opens on the page until the player has chosen (FamulusDB.welcome)
-- and only while none of the three is switched on: whoever switched one on
-- already knows their way.
function Welcome.Wanted()
    if not ns.global or ns.global.welcome then
        return false
    end
    for _, id in ipairs(Welcome.FEATURES) do
        if ns:GetOption(id, "enabled") then
            return false
        end
    end
    return true
end

-- The player chose; the page no longer opens by itself.
function Welcome.Decide()
    if ns.global then
        ns.global.welcome = true
    end
end

local COLUMN = 960 -- width of the end's title
local BIG_H = 46 -- the end's large button
local CHOICE_H = UI.controlHeight -- the row to choose the look and its colours in (a chip's height)
local Splash = UI.Splash
local SIDE, TEXT_W = Splash.SIDE, Splash.TEXT_W
local FOOT_H, FOOT_BUTTON = Splash.FOOT_H, Splash.FOOT_BUTTON
local DONE_W, DONE_ROW = 720, 48 -- the end's list

-- A large button: the page's main actions.
local function BigButton(parent, onClick, variant)
    local button = UI.Button(parent, onClick, variant)
    button:SetHeight(BIG_H)
    button.padding = 56
    UI.SetFont(button.label, UI.fontSize.control, "medium")
    if variant == "primary" then
        UI.Shadow(button, 18, 8, "accentHaze")
    end
    return button
end

-- Centred text of the page.
local function Centered(parent, size, token, weight, width)
    local text = UI.Text(parent, size, token, weight)
    text:SetWidth(width)
    text:SetJustifyH("CENTER")
    return text
end

-- Puts regions one below the other, centred; parts: { region, height, gap
-- above }. Each part keeps where it starts (part.y).
local function Stack(view, parts, top)
    local y = top
    for _, part in ipairs(parts) do
        y = y + part[3]
        part.y = y
        part[1]:ClearAllPoints()
        part[1]:SetPoint("TOP", view, "TOP", 0, -y)
        y = y + part[2]
    end
end

local function SumHeight(parts)
    local total = 0
    for _, part in ipairs(parts) do
        total = total + part[2] + part[3]
    end
    return total
end

-- Builds the page over `window`. size: { width, height,
-- grain } of the window. finish() opens the chronicle.
-- Returns the page; page:Refresh() lays it out anew (language, state);
-- page.embers are its sparks, to play while it is shown.
function Welcome.Build(window, size, finish)
    local page = Splash.Build(window, size)
    local width, height = page.width, page.height
    local stageTop = Splash.Sky(page)
    page.stageTop = stageTop
    local stage, foot, FootButton = page.stage, page.foot, Splash.FootButton
    stage.setup = true
    page.view = "start"

    local function Go(view)
        page.view, page.alternate = view, false
        page:Refresh()
    end
    local function Finish()
        Welcome.Decide()
        finish()
    end
    local function Fade(progress)
        stage:SetAlpha(0.65 + 0.35 * progress)
    end
    local function Picture(scene)
        local changed = stage:IsVisible() and stage.current ~= scene
        UI.Previews.Show(stage, scene)
        if changed and not UI.skins[UI.skin].still then
            Fade(0)
            UI.Tween(stage, 0.16, Fade)
        end
    end

    local start = CreateFrame("Frame", nil, page)
    start:SetAllPoints(page)
    page.start = start
    page.area = "chronicle"

    local head = Splash.Head(start)
    local eyebrow, title, lede = head.eyebrow, head.title, head.lede
    page.eyebrow, page.title, page.lede = eyebrow, title, lede

    -- The chosen area: its row on a card, its picture on the stage.
    local rows
    local function ShowArea()
        local area
        for index, candidate in ipairs(AREAS) do
            if candidate.key == page.area then
                area = candidate
                Splash.Choose(rows, index)
            end
        end
        page:PlaceStage(stageTop)
        Picture(area.preview)
    end
    rows = {}
    for index = 1, #AREAS do
        rows[index] = Splash.Row(start, function()
            if page.area ~= AREAS[index].key then
                page.area = AREAS[index].key
                ShowArea()
            end
        end, true)
    end
    page.areas = rows

    -- The look and its colours, below the picture, chosen right here: the
    -- window follows at once. A look with colours of its own offers no
    -- scheme, as under Settings › Appearance.
    local choice = CreateFrame("Frame", nil, start)
    choice:SetHeight(CHOICE_H)
    choice:SetPoint("TOPLEFT", stage, "BOTTOMLEFT", 0, -16)
    page.choice = choice
    local looks = CreateFrame("Frame", nil, choice)
    looks:SetHeight(CHOICE_H)
    looks:SetPoint("TOPLEFT")
    looks.label = UI.Text(looks, UI.fontSize.metadata, "textMuted", "medium")
    looks.label:SetPoint("LEFT")
    looks.chips = {}
    page.looks = looks
    local scheme = CreateFrame("Frame", nil, choice)
    scheme:SetHeight(UI.controlHeight)
    scheme.label = UI.Text(scheme, UI.fontSize.metadata, "textMuted", "medium")
    scheme.label:SetPoint("LEFT")
    scheme.swatches = UI.Swatches(scheme, function(value)
        ns:SetOption("general", "accent", value)
        page:Refresh()
    end)
    scheme.swatches:SetPoint("LEFT", scheme.label, "RIGHT", UI.space.action, 0)
    page.scheme = scheme

    local footY = (FOOT_H - FOOT_BUTTON) / 2
    page.setup = FootButton(start, function()
        Go(1)
    end, "primary", 48)
    page.setup:SetPoint("BOTTOMRIGHT", -SIDE, footY)
    page.chronicle = FootButton(start, Finish, "secondary", 32)
    page.chronicle:SetPoint("BOTTOMLEFT", SIDE, footY)
    local channels = UI.Text(start, UI.fontSize.body, "textDim")
    channels:SetPoint("LEFT", page.chronicle, "RIGHT", 14, 0)
    channels:SetJustifyH("LEFT")
    channels:SetSpacing(2)
    page.channels = channels

    local notice = UI.Text(start, UI.fontSize.body, "textDim")
    notice:SetWidth(stage.width)
    notice:SetPoint("TOPLEFT", choice, "BOTTOMLEFT", 0, -22)
    notice:SetSpacing(3)
    page.notice = notice

    local function Channels()
        return L.ui_welcome_channels:format(ns.features.sharing.enabled and L.ui_state_on or L.ui_state_off,
            ns.features.groupChat.enabled and L.ui_state_on or L.ui_state_off)
    end

    local function RefreshStart()
        eyebrow:SetText(ns.Upper(L.ui_welcome_eyebrow))
        title:SetText(L.ui_welcome_title)
        lede:SetText(L.ui_welcome_lede)
        local anchor, gap = lede, UI.space.section
        for index, row in ipairs(rows) do
            local area = AREAS[index]
            local on = Active(area)
            Splash.FillRow(row, {
                icon = UI.areaIcons[area.key], name = L["area_" .. area.key],
                line = L["ui_setup_" .. area.key], lit = on,
                pill = on and L.ui_state_on or L.ui_state_off, pillLit = on,
            })
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -gap)
            anchor, gap = row, 4
        end
        ShowArea()
        -- One chip per look the client can draw, the one in use lit.
        looks.label:SetText(L.g_skin)
        local x, count = UI.TextWidth(looks.label) + UI.space.action, 0
        for _, id in ipairs(UI.SKINS) do
            if UI.SkinAvailable(id) then
                count = count + 1
                local chip = looks.chips[count]
                if not chip then
                    chip = UI.Chip(looks, function(self)
                        ns:SetOption("general", "skin", self.skin)
                        page:Refresh()
                    end)
                    looks.chips[count] = chip
                end
                chip.skin = id
                chip:Set(L["g_skin_" .. id], UI.skin == id and "check" or "circle", UI.skin == id)
                chip:SetWidth(math.ceil(UI.TextWidth(chip.label)) + 45)
                chip:ClearAllPoints()
                chip:SetPoint("LEFT", looks, "LEFT", x, 0)
                chip:Show()
                x = x + chip:GetWidth() + UI.space.action
            end
        end
        for index = count + 1, #looks.chips do
            looks.chips[index]:Hide()
        end
        looks:SetWidth(x - UI.space.action)
        looks:SetShown(count > 1)
        scheme.label:SetText(L.g_accent)
        scheme.swatches:SetValues(UI.accents, ns:GetOption("general", "accent"))
        scheme:SetWidth(scheme.label:GetStringWidth() + UI.space.action + scheme.swatches:GetWidth())
        scheme:SetShown(UI.skins[UI.skin].scheme == nil)
        local before = looks:IsShown() and looks:GetWidth() + 28 or 0
        -- Beside the looks, or below them where both do not fit under the picture.
        local below = scheme:IsShown() and before > 0 and before + scheme:GetWidth() > stage.width
        if below then
            before = 0
        end
        scheme:ClearAllPoints()
        scheme:SetPoint("LEFT", choice, "TOPLEFT", before, -(below and CHOICE_H + 8 or 0) - CHOICE_H / 2)
        choice:SetHeight(below and CHOICE_H * 2 + 8 or CHOICE_H)
        local looksWidth = looks:IsShown() and looks:GetWidth() or 0
        choice:SetWidth(math.max(1, looksWidth, scheme:IsShown() and before + scheme:GetWidth() or 0))
        page.setup:SetLabel(L.ui_welcome_setup)
        notice:SetText(L.ui_setup_default_info)
        page.chronicle:SetLabel(Defaults() and L.ui_setup_defaults or L.ui_setup_keep)
        channels:SetWidth(width - 2 * SIDE - page.chronicle:GetWidth() - page.setup:GetWidth() - 28)
        channels:SetText(Channels())
    end

    local step = CreateFrame("Frame", nil, page)
    step:SetAllPoints(page)
    page.step = step
    local count = UI.Text(step, UI.fontSize.metadata, "accent", "medium")
    count:SetWidth(TEXT_W)
    count:SetPoint("TOPLEFT", SIDE, -stageTop)
    page.count, page.progress, page.visited = count, {}, {}
    local dotSize = 42
    local stride = (TEXT_W - dotSize) / (#AREAS - 1)
    for i, area in ipairs(AREAS) do
        local dot = CreateFrame("Button", nil, step)
        dot:SetSize(dotSize, dotSize)
        dot:SetPoint("TOPLEFT", SIDE + (i - 1) * stride, -40)
        dot.mark = UI.Rect(dot, "accentSoft")
        dot.icon = UI.Icon(dot, UI.areaIcons[area.key], 23, "textMuted")
        dot.icon:SetPoint("CENTER")
        dot.hover = UI.Rect(dot, "hover")
        dot.hover:Hide()
        if i > 1 then
            dot.link = UI.Line(step)
            dot.link:SetPoint("RIGHT", dot, "LEFT", -7, 0)
            dot.link:SetWidth(stride - dotSize - 14)
        end
        dot:SetScript("OnClick", function() Go(i) end)
        dot:SetScript("OnEnter", function(self)
            self.hover:Show()
            UI.ShowTip(self)
        end)
        local function Leave(self)
            self.hover:Hide()
            UI.HideTip(self)
        end
        dot:SetScript("OnLeave", Leave)
        dot:SetScript("OnHide", Leave)
        page.progress[i] = dot
    end
    local name = UI.Text(step, UI.fontSize.splash, "title", "heading")
    name:SetPoint("TOPLEFT", count, "BOTTOMLEFT", 0, -9)
    name:SetWidth(TEXT_W)
    page.name = name
    local body = UI.Text(step, UI.fontSize.body, "textDim")
    body:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -12)
    body:SetWidth(TEXT_W)
    body:SetSpacing(3)
    page.body = body
    page.back = FootButton(step, function() Go(page.view == 1 and "start" or page.view - 1) end, "secondary", 32)
    page.back:SetPoint("BOTTOMLEFT", SIDE, footY)
    page.on = FootButton(step, function() Go(page.view == #AREAS and "done" or page.view + 1) end, "primary", 48)
    page.on:SetPoint("BOTTOMRIGHT", -SIDE, footY)
    local immediate = UI.Text(step, UI.fontSize.body, "textDim")
    immediate:SetPoint("CENTER", step, "BOTTOM", 0, FOOT_H / 2)
    immediate:SetJustifyH("CENTER")

    local function ChoosePreview(alternate)
        if page.alternate ~= alternate then
            page.alternate = alternate
            page:Refresh()
        end
    end
    local primary = UI.Chip(step, function() ChoosePreview(false) end)
    local change = UI.Chip(step, function() ChoosePreview(true) end)
    primary:SetPoint("TOPLEFT", stage, "BOTTOMLEFT", 0, -14)
    change:SetPoint("LEFT", primary, "RIGHT", UI.space.action, 0)
    page.primary, page.change = primary, change

    local detail = Splash.Detail(step, stage.width)
    local audience, privacy = detail.title, detail.text
    page.detail, page.audience, page.privacy = detail, audience, privacy
    local dependency = UI.Button(step, function() Go(1) end, "secondary")
    local reason = UI.Text(step, UI.fontSize.body, "textDim")
    reason:SetWidth(TEXT_W)
    reason:SetSpacing(3)
    page.reason = reason
    dependency:SetPoint("TOPLEFT", reason, "BOTTOMLEFT", 0, -12)
    page.dependency = dependency

    local function Switch(row)
        if row.locked then return end
        local area = AREAS[page.view]
        local value = not row.toggle.on
        if row.feature then
            ns:SetOption(row.feature.id, row.option, value)
        elseif area.single then
            -- Do not wake an explicitly paused feature until its switch is clicked.
            ns:SetOption(area.key, "enabled", value)
            if value then ns:SetOption("categories", area.key, true) end
        else
            ns:SetOption("categories", area.key, value)
        end
        row.toggle:Set(value, true)
        page:Refresh()
    end

    -- The two areas with a single switch have room for concrete examples.
    local guide = CreateFrame("Frame", nil, step)
    guide:SetWidth(TEXT_W)
    page.guide = guide
    guide.points = {}
    for i = 1, 2 do
        local point = {}
        point.icon = UI.Icon(guide, "flag", 20, "accent")
        point.heading = UI.Text(guide, UI.fontSize.featuredTitle, "text", "medium")
        point.heading:SetWidth(TEXT_W - 32)
        point.text = UI.Text(guide, UI.fontSize.body, "textDim")
        point.text:SetWidth(TEXT_W - 32)
        point.text:SetSpacing(3)
        guide.points[i] = point
    end
    local note = UI.Text(guide, UI.fontSize.metadata, "textMuted")
    note:SetWidth(TEXT_W)
    note:SetSpacing(2)
    local rule = UI.Line(guide)
    rule:SetWidth(TEXT_W)
    page.note = note
    local function Guide(area, anchor)
        guide:SetShown(area.single == true)
        if not area.single then return end
        guide:ClearAllPoints()
        guide:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -22)
        local board = area.key == "exchange"
        local y = 0
        for i, point in ipairs(guide.points) do
            local first = i == 1
            point.icon:SetTexture(UI.media[first and UI.areaIcons[area.key] or (board and "backpack" or "flag")])
            point.heading:SetText(first and L["f_" .. area.key] or (board and L.ui_exchange_help or L.ui_ready_common))
            point.text:SetText(first and L["f_" .. area.key .. "_desc"] or L["ui_setup_" .. area.key .. "_example"])
            point.icon:ClearAllPoints()
            point.icon:SetPoint("TOPLEFT", 0, -y)
            point.heading:ClearAllPoints()
            point.heading:SetPoint("TOPLEFT", 32, -y)
            point.text:ClearAllPoints()
            point.text:SetPoint("TOPLEFT", point.heading, "BOTTOMLEFT", 0, -6)
            y = y + point.heading:GetStringHeight() + 6 + point.text:GetStringHeight() + 20
        end
        rule:ClearAllPoints()
        rule:SetPoint("TOPLEFT", 0, -y)
        note:ClearAllPoints()
        note:SetPoint("TOPLEFT", 0, -y - 12)
        note:SetText(L["ui_setup_" .. area.key .. "_off"])
        guide:SetHeight(y + 12 + note:GetStringHeight())
    end

    local controls = {}
    page.controls = controls
    local function Control(index, anchor, label, on, locked, feature, option)
        local row = controls[index]
        if not row then
            row = CreateFrame("Button", nil, step)
            row:SetWidth(TEXT_W)
            row.label = UI.Text(row, index == 1 and UI.fontSize.featuredTitle or UI.fontSize.body, "text", "medium")
            row.label:SetPoint("LEFT", index == 1 and 14 or 6, 0)
            row.label:SetWidth(TEXT_W - 80)
            row.toggle = UI.Toggle(row)
            row.toggle:SetPoint("RIGHT", -12, 0)
            if index == 1 then
                UI.Surface(row, "panel")
            else
                local line = UI.Line(row, "divider")
                line:SetPoint("BOTTOMLEFT")
                line:SetPoint("BOTTOMRIGHT")
            end
            row:SetScript("OnClick", Switch)
            row:SetScript("OnEnter", function(self)
                if self.desc then UI.ShowTip(self, self.desc, self.label:GetText()) end
            end)
            row:SetScript("OnLeave", UI.HideTip)
            row:SetScript("OnHide", UI.HideTip)
            controls[index] = row
        end
        row.feature, row.option, row.locked = feature, option, locked
        row.desc = nil
        if feature then
            local key = option == "enabled" and ("f_" .. feature.id) or ("o_" .. feature.id .. "_" .. option)
            row.desc = L[key .. "_desc"]
        end
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, index == 1 and -22 or 0)
        row.label:SetText(label)
        row:SetHeight(math.max(index == 1 and 54 or 44, row.label:GetStringHeight() + 16))
        row.toggle:Set(on)
        row:EnableMouse(not locked)
        row:SetAlpha(locked and UI.disabledAlpha or 1)
        UI.Ink(row.label, locked and "textMuted" or "text")
        row:Show()
        return row
    end

    local function RefreshStep()
        local index = page.view
        local area = AREAS[index]
        page.visited[index] = true
        count:SetText(ns.Upper(L.ui_welcome_step:format(index, #AREAS) .. "  ·  " .. L["area_" .. area.key]))
        for i, dot in ipairs(page.progress) do
            dot.tip = L["area_" .. AREAS[i].key]
            dot.mark:SetShown(i == index)
            UI.Tint(dot.icon, page.visited[i] and "accent" or "textMuted", i == index and 1 or 0.78)
            if dot.link then
                UI.Paint(dot.link, page.visited[i - 1] and page.visited[i] and "accentLine" or "divider")
            end
        end
        name:SetText(L["ui_setup_" .. area.key])
        body:SetText(L["area_" .. area.key .. "_desc"])
        local feature = area.single and ns.features[area.key]
        local enabled = ns:IsCategoryEnabled(area.key) and (not feature or feature.enabled)
        local available = not feature or Usable(feature)
        local anchor = Control(1, body, L["area_" .. area.key], enabled, not available)
        Guide(area, anchor)
        local used = 1
        for _, spec in ipairs(area.controls or {}) do
            local child = ns.features[spec[1]]
            if Usable(child) then
                local option = spec[2] or "enabled"
                local label = spec[2] and L["o_" .. child.id .. "_" .. option] or L["f_" .. child.id]
                used = used + 1
                anchor = Control(used, anchor, label, child:Get(option),
                    not enabled or (spec[2] and not child.enabled), child, option)
            end
        end
        for i = used + 1, #controls do controls[i]:Hide() end

        page:PlaceStage(stageTop)
        Picture(page.alternate and area.alternate or area.preview)
        primary:SetShown(area.alternate ~= nil)
        change:SetShown(area.alternate ~= nil)
        if area.alternate then
            primary:Set(L[area.primaryLabel], UI.areaIcons[area.key], not page.alternate)
            change:Set(L[area.alternateLabel], area.alternateIcon, page.alternate)
            local room = stage.width - UI.space.action
            local first = math.min(room / 2, math.ceil(UI.TextWidth(primary.label)) + 48)
            primary:SetWidth(first)
            change:SetWidth(math.min(room - first, math.ceil(UI.TextWidth(change.label)) + 48))
        end
        detail:ClearAllPoints()
        detail:SetPoint("TOPLEFT", stage, "BOTTOMLEFT", 0, area.alternate and -68 or -24)
        detail.icon:SetTexture(UI.media[area.audience == "ui_welcome_local" and "person" or "share"])
        detail.kind:SetText(ns.Upper(L.ui_setup_visibility))
        audience:SetText(L[area.audience])
        local text = L["ui_setup_" .. area.key .. "_info"]
        local blocked = area.key == "readiness" and not ns.features.sharing.enabled
        reason:SetShown(blocked or not available)
        if blocked or not available then
            reason:ClearAllPoints()
            reason:SetPoint("TOPLEFT", guide, "BOTTOMLEFT", 0, -16)
            reason:SetText(available and L.ui_ready_needs_sharing or L.ui_unavailable)
        end
        privacy:SetText(text)
        dependency:SetShown(blocked and available)
        dependency:SetLabel(L.area_chronicle)
        page.back:SetLabel(L.ui_welcome_back)
        page.on:SetLabel(index == #AREAS and L.ui_setup_summary or L.ui_welcome_continue)
        immediate:SetWidth(width - 2 * SIDE - 2 * math.max(page.back:GetWidth(), page.on:GetWidth()) - 32)
        immediate:SetText(L.ui_setup_immediate)
    end

    local done = CreateFrame("Frame", nil, page)
    done:SetAllPoints(page)
    page.done = done

    local mark = CreateFrame("Frame", nil, done)
    mark:SetSize(72, 72)
    local logo = mark:CreateTexture(nil, "ARTWORK")
    logo:SetAllPoints(mark)
    logo:SetTexture(UI.media.logo)
    UI.Halo(mark, logo, 206, "accentHaze", "BACKGROUND")
    page.logoSparks = UI.Embers(mark, 6, -52, 176, 76, 79)
    function page:SetPlaying(playing)
        self.embers:SetPlaying(playing)
        self.sparks:SetPlaying(playing and self.view ~= "done")
        self.logoSparks:SetPlaying(playing and self.view == "done")
    end
    local doneTitle = Centered(done, UI.fontSize.splash, "text", "heading", COLUMN)
    local doneLede = Centered(done, UI.fontSize.body, "textDim", nil, 560)
    doneLede:SetSpacing(4)

    local list = CreateFrame("Frame", nil, done)
    local y = 0
    local function SummaryRow(index, child)
        local row = CreateFrame("Button", nil, list)
        local h = child and 36 or DONE_ROW
        row:SetSize(DONE_W, h)
        row:SetPoint("TOPLEFT", 0, -y)
        y = y + h
        local line = UI.Line(row, "divider")
        line:SetPoint("BOTTOMLEFT", child and 52 or 0, 0)
        line:SetPoint("BOTTOMRIGHT")
        local hover = UI.Rect(row, "hover")
        hover:Hide()
        row:SetScript("OnEnter", function() hover:Show() end)
        row:SetScript("OnLeave", function() hover:Hide() end)
        row:SetScript("OnHide", function() hover:Hide() end)
        local icon = child and ns.features[child].icon or UI.areaIcons[AREAS[index].key]
        row.icon = UI.Icon(row, icon, child and 16 or 24, "accent")
        row.icon:SetPoint("LEFT", child and 52 or 12, 0)
        row.name = UI.Text(row, child and UI.fontSize.body or UI.fontSize.featuredTitle,
            child and "textDim" or "text", "medium")
        row.name:SetPoint("LEFT", row.icon, "RIGHT", 12, 0)
        row.badge = UI.Pill(row)
        row.badge:SetPoint("RIGHT", -42, 0)
        row.note = row.badge.text
        local arrow = UI.Icon(row, "chevron", 14, "textDim")
        arrow:SetPoint("RIGHT", -12, 0)
        arrow:SetTexCoord(1, 0, 0, 0, 1, 1, 0, 1)
        row:SetScript("OnClick", function() Go(index) end)
        return row
    end
    page.rows = {}
    for i = 1, #AREAS do
        page.rows[i] = SummaryRow(i)
        if AREAS[i].key == "chronicle" then
            page.sharing = SummaryRow(i, "sharing")
            page.party = SummaryRow(i, "groupChat")
        end
    end
    list:SetSize(DONE_W, y)
    local function Status(row, label, on)
        row.name:SetText(label)
        row.badge:Set(on and L.ui_state_on or L.ui_state_off, on)
        UI.Tint(row.icon, on and "accent" or "textMuted")
    end
    page.thanks = Centered(done, UI.fontSize.body, "textDim", nil, DONE_W)
    page.open = BigButton(done, Finish, "primary")
    page.again = UI.Button(done, function() Go(#AREAS) end, "secondary")

    local function RefreshDone()
        doneTitle:SetText(L.ui_welcome_done_title)
        doneLede:SetText(L.ui_welcome_done_lede)
        for i, row in ipairs(page.rows) do
            Status(row, L["area_" .. AREAS[i].key], Active(AREAS[i]))
        end
        Status(page.sharing, L.f_sharing, ns.features.sharing.enabled)
        Status(page.party, L.f_groupChat, ns.features.groupChat.enabled)
        page.thanks:SetText(L.ui_news_thanks)
        page.open:SetLabel(L.ui_welcome_done_open)
        page.again:SetLabel(L.ui_welcome_back)
        local parts = {
            { mark, mark:GetHeight(), 0 },
            { doneTitle, doneTitle:GetStringHeight(), 18 },
            { doneLede, doneLede:GetStringHeight(), 10 },
            { list, list:GetHeight(), 28 },
            { page.open, BIG_H, 24 },
            { page.again, page.again:GetHeight(), 8 },
            { page.thanks, page.thanks:GetStringHeight(), 20 },
        }
        Stack(done, parts, math.max(16, math.floor((height - SumHeight(parts)) * 0.45)))
    end

    local function StopFade()
        UI.CancelTween(stage)
        Fade(1)
    end
    function page:Refresh()
        local view = self.view
        start:SetShown(view == "start")
        step:SetShown(type(view) == "number")
        done:SetShown(view == "done")
        foot:SetShown(view ~= "done")
        self:SetPlaying(self.embers.playing)
        if view == "start" then
            RefreshStart()
        elseif view == "done" then
            StopFade()
            stage:Hide()
            RefreshDone()
        else
            RefreshStep()
        end
    end

    local function Reset()
        StopFade()
        if not page:IsShown() or not window:IsShown() then
            wipe(page.visited)
            page.view, page.alternate, page.area = "start", false, "chronicle"
            local plans = stage.scenes.setupPlans
            if plans then
                for _, card in ipairs(plans.cards) do card.action:Set(L.ui_ready_interest, "wave", false) end
            end
        end
    end
    page:SetScript("OnHide", Reset)
    window:HookScript("OnHide", Reset)
    return page
end
