-- Feature registry. A feature is the unit the player switches on or off.
--
--   local feature = ns:NewFeature({
--       id = "friends",            -- settings section and locale key
--       category = "chronicle",       -- page in the settings window
--       default = false,              -- enabled on a fresh install?
--       requires = { "C_FriendList.GetNumFriends" },  -- client API the feature needs
--       addon = "Guildy",             -- optional: only for this other addon
--       options = { { key = "style", type = "select", default = "alias" } },
--   })
--   function feature:OnEnable() self:RegisterEvent("FRIENDLIST_UPDATE") end
--   function feature:FRIENDLIST_UPDATE() ... end
--
-- Every feature lives in its own file, Modules/<Category>/<Id>.lua. Code that
-- several features share is a service: a file <Name>Service.lua publishing
-- the table ns.<Name>Service, in Core/ when any category may use it, in the
-- category's folder when only that category does.
--
-- Rules that keep the addon cheap and predictable:
--   * OnEnable runs only while the feature is switched on. A feature that is
--     off has no events, no timers and no hooks.
--   * Events and tickers registered through the
--     feature are removed automatically when it is switched off; toggling
--     never needs a reload. Delayed calls (feature:After) are dropped.
--   * Hooks cannot be removed in WoW. Install them with feature:HookFunction,
--     feature:HookScript, or feature:Once plus feature:Guard; the hook then
--     does nothing while the feature is off.
--   * A feature whose required API is missing stays off and is shown as
--     unavailable instead of raising errors.
--   * A feature with `addon = "<folder name>"` works with another addon. It
--     stays off and the window does not list it while that addon is not
--     loaded (## OptionalDeps in the .toc makes it load first).
--   * Every category has a master switch. While it is off, none of its
--     features run, whatever their own setting says; the settings are kept.

local _, ns = ...
local L = ns.L

ns.categories = { "chronicle", "campfire", "readiness", "exchange", "aliases" }

-- Main features ("areas") each get an entry in the window's sidebar and a
-- page layout of their own (UI/Window/Areas/). Every category belongs to
-- exactly one area. The order is the sidebar's; the window opens on the
-- first. Aliases come last.
ns.areas = {
    { id = "chronicle", categories = { "chronicle" } },
    { id = "campfire", categories = { "campfire" } },
    { id = "readiness", categories = { "readiness" } },
    { id = "exchange", categories = { "exchange" } },
    { id = "aliases", categories = { "aliases" } },
}

-- Master switches are ordinary options (section "categories"), so they are
-- saved per profile and only while they differ from the default "on".
local categoryDefaults = {}
for _, category in ipairs(ns.categories) do
    categoryDefaults[category] = true
end
ns:RegisterDefaults("categories", categoryDefaults)

function ns:IsCategoryEnabled(category)
    return self:GetOption("categories", category) ~= false
end

local features = {}
local featureList = {}
ns.features = features
ns.featureList = featureList

local Feature = {}
Feature.__index = Feature

function ns:NewFeature(def)
    assert(type(def.id) == "string" and def.category, "feature needs id and category")
    assert(not features[def.id], "duplicate feature id")
    setmetatable(def, Feature)
    def.enabled = false
    def.options = def.options or {}
    def.events = {}
    def.generation = 0

    local values = { enabled = def.default and true or false }
    for _, option in ipairs(def.options) do
        values[option.key] = option.default
    end
    ns:RegisterDefaults(def.id, values)

    features[def.id] = def
    featureList[#featureList + 1] = def
    return def
end

-- handler: a function, a method name, or nil to use the method named like
-- the event. Handlers are called as handler(feature, event, ...).
function Feature:RegisterEvent(event, handler)
    if type(handler) ~= "function" then
        handler = self[handler or event]
    end
    assert(type(handler) == "function", "no handler for " .. event)
    self.events[event] = true
    ns:RegisterEvent(event, self, handler)
end

function Feature:UnregisterEvent(event)
    if self.events[event] then
        self.events[event] = nil
        ns:UnregisterEvent(event, self)
    end
end

function Feature:Get(key)
    return ns:GetOption(self.id, key)
end

-- Runs fn the first time it is called with this key and never again. Used
-- for one-time setup such as creating frames or installing hooks.
function Feature:Once(key, fn)
    local done = self.done
    if not done then
        done = {}
        self.done = done
    end
    if not done[key] then
        done[key] = true
        fn(self)
    end
end

-- Wraps a hook handler so that it does nothing while the feature is off.
function Feature:Guard(fn)
    return function(...)
        if self.enabled then
            return fn(...)
        end
    end
end

local function MarkHooked(feature, target, name)
    local hooks = feature.hooks
    if not hooks then
        hooks = {}
        feature.hooks = hooks
    end
    local names = hooks[target]
    if not names then
        names = {}
        hooks[target] = names
    end
    if names[name] then
        return false
    end
    names[name] = true
    return true
end

-- Secure post-hook, installed the first time it is asked for and active
-- only while the feature is on. hooksecurefunc never replaces the original.
--   feature:HookFunction("GameTooltip_SetDefaultAnchor", fn)
--   feature:HookFunction(someTable, "Method", fn)
function Feature:HookFunction(target, name, fn)
    if fn == nil then
        target, name, fn = _G, target, name
    end
    if MarkHooked(self, target, name) then
        if target == _G then
            hooksecurefunc(name, self:Guard(fn))
        else
            hooksecurefunc(target, name, self:Guard(fn))
        end
    end
end

-- Script hook on a frame, installed once per frame and script and active
-- only while the feature is on.
function Feature:HookScript(frame, script, fn)
    if frame and frame.HookScript and MarkHooked(self, frame, script) then
        frame:HookScript(script, self:Guard(fn))
    end
end

-- Calls fn(feature) after the given seconds, but only if the feature is still
-- on and was not switched off in the meantime.
function Feature:After(seconds, fn)
    local generation = self.generation
    C_Timer.After(seconds, function()
        if self.enabled and self.generation == generation then
            fn(self)
        end
    end)
end

-- Repeating timer that stops by itself when the feature is switched off.
function Feature:StartTicker(seconds, fn)
    self:StopTicker()
    self.ticker = C_Timer.NewTicker(seconds, fn)
end

function Feature:StopTicker()
    if self.ticker then
        self.ticker:Cancel()
        self.ticker = nil
    end
end

local IsAddOnLoaded = C_AddOns and C_AddOns.IsAddOnLoaded

-- False for a feature made for another addon while that addon is not loaded.
function Feature:IsShown()
    return self.addon == nil or (IsAddOnLoaded ~= nil and IsAddOnLoaded(self.addon) and true or false)
end

function Feature:IsAvailable()
    if self.available == nil then
        self.available = true
        if not self:IsShown() then
            self.available = false
            self.missing = "addon " .. self.addon
        elseif self.requires then
            for _, path in ipairs(self.requires) do
                if ns.Resolve(path) == nil then
                    self.available = false
                    self.missing = path
                    break
                end
            end
        end
    end
    return self.available
end

local function Disable(feature, restarting)
    feature.enabled = false
    local stop = feature.OnDisable
    if ns.demoMode then stop = feature.OnDemoDisable end
    if stop then
        xpcall(stop, geterrorhandler(), feature, restarting)
    end
    for event in pairs(feature.events) do
        ns:UnregisterEvent(event, feature)
    end
    wipe(feature.events)
    feature:StopTicker()
end

local function Enable(feature)
    feature.enabled = true
    feature.generation = feature.generation + 1
    -- Demo features opt into specific UI callbacks without starting live services.
    local start = feature.OnEnable
    if ns.demoMode then start = feature.OnDemoEnable end
    if start and not xpcall(start, geterrorhandler(), feature) then
        -- A broken feature must not take the rest of the addon down with it.
        Disable(feature)
        feature.failed = true
        ns:Print(L.msg_feature_error:format(L["f_" .. feature.id]))
    end
end

local loggedIn = false

local function Wanted(feature)
    return not feature.failed and feature:IsAvailable()
        and ns:IsCategoryEnabled(feature.category) and ns:GetOption(feature.id, "enabled")
end

function ns:SyncFeature(feature)
    if not loggedIn then
        return
    end
    local wanted = Wanted(feature)
    if wanted and not feature.enabled then
        Enable(feature)
    elseif not wanted and feature.enabled then
        Disable(feature)
    end
    self:Fire("FEATURE_STATE", feature)
end

function ns:CountActiveFeatures()
    local active = 0
    for i = 1, #featureList do
        if featureList[i].enabled then
            active = active + 1
        end
    end
    return active, #featureList
end

ns:On("OPTION_CHANGED", function(section, key, value)
    if section == "categories" then
        for i = 1, #featureList do
            if featureList[i].category == key then
                ns:SyncFeature(featureList[i])
            end
        end
        return
    end
    local feature = features[section]
    if not feature then
        return
    end
    if key == "enabled" then
        ns:SyncFeature(feature)
    elseif not ns.demoMode and feature.enabled and feature.OnOptionChanged then
        feature:OnOptionChanged(key, value)
    end
end)

ns:On("PROFILE_CHANGED", function()
    -- A different profile can differ in every option: restart what is running.
    for i = 1, #featureList do
        if featureList[i].enabled then
            -- Restarting an active feature must not withdraw its saved plan or post.
            Disable(featureList[i], Wanted(featureList[i]))
        end
    end
    for i = 1, #featureList do
        ns:SyncFeature(featureList[i])
    end
end)

local loader = {}

ns:RegisterEvent("PLAYER_LOGIN", loader, function()
    ns:UnregisterEvent("PLAYER_LOGIN", loader)
    loggedIn = true
    local first = not ns.global.seen
    -- Sharing may already start during this login.
    if first then ns.global.newcomer = true end
    for i = 1, #featureList do
        ns:SyncFeature(featureList[i])
    end
    if first then
        ns.global.seen = true
        ns:Print(L.msg_welcome)
    end
    -- first: the window opens by itself on the welcome page (UI/Window/Options.lua).
    ns:Fire("LOGIN", first)
    if ns.demoMode then
        ns:Print(L.msg_demo_active)
        local function Populate()
            ns.ChronicleService.Demo()
            ns.FellowService.Demo()
            ns.features.readiness.Demo()
        end
        Populate()
        -- Exchange localizes names on demand. Keep edits across language changes.
        ns.features.exchange.Demo()
        ns.features.readiness.Set({ "dungeon" }, ns.FellowService.DEMO_QUESTS.dungeon, nil, "t")
        for name, alias in pairs(ns.FellowService.DEMO_ALIASES) do
            ns.AliasService.Set(name, alias)
        end
        ns:On("LOCALE_CHANGED", Populate)
    end
end)

---------------------------------------------------------------------------
-- Slash commands and addon compartment
---------------------------------------------------------------------------

SLASH_FAMULUS1 = "/famulus"
SLASH_FAMULUS2 = "/fam"

SlashCmdList.FAMULUS = function(input)
    local command = string.lower(strtrim(input or ""))
    if command == "demo" then
        if ns.demoMode then
            ns:Print(L.msg_demo_active)
        else
            ns.character.demoNext = not ns.character.demoNext or nil
            ns:Print(ns.character.demoNext and L.msg_demo_pending or L.msg_demo_cancelled)
        end
    elseif command == "test recipes" then
        ns:ProbeRecipes()
    elseif command == "test" then
        ns:RunSelfTest()
    elseif command == "dev" then
        ns:SetDevMode(not ns:IsDevMode())
    elseif command == "news" then
        -- The card that tells of news after an update (Core/NewsService.lua).
        ns.NewsService.ShowCard()
    elseif command == "sounds" then
        ns.UI.SoundBrowser.Toggle()
    elseif command == "report" then
        -- What helps to find a bug, ready to copy into an issue (UI/Window/Report.lua).
        ns:ShowBugReport()
    elseif command == "feed test 40" or command == "feed test 60" then
        ns.features.liveFeed.TestCelebration(tonumber(command:match("%d+$")))
    elseif command == "feed" or command == "feed reset" or command == "feed test" then
        local Feed = ns.UI and ns.UI.Feed
        if not Feed then
            return
        end
        if command == "feed test" then
            -- A burst of sample cards (Modules/General/LiveFeed.lua).
            ns.features.liveFeed.Test()
        elseif command == "feed reset" then
            Feed.ResetPlace()
            ns:Print(L.msg_feed_reset)
        else
            Feed.SetMoving(not Feed.IsMoving())
            ns:Print(Feed.IsMoving() and L.msg_feed_moving or L.msg_feed_fixed)
        end
    elseif command == "chronicle demo" then
        local count = ns.ChronicleService.Demo()
        ns:Print(ns.Plural("msg_demo_added", count):format(count))
    elseif command == "chronicle demo clear" then
        local count = ns.ChronicleService.ClearDemo()
        ns:Print(ns.Plural("msg_demo_cleared", count):format(count))
    elseif command == "fellows demo" then
        local count = ns.FellowService.Demo()
        ns:Print(ns.Plural("msg_fellow_demo_added", count):format(count))
    elseif command == "fellows demo clear" then
        local count = ns.FellowService.ClearDemo()
        ns:Print(ns.Plural("msg_fellow_demo_cleared", count):format(count))
    elseif command == "exchange demo" then
        if ns.features.exchange.enabled then
            ns.features.exchange.Demo()
            ns:Print(L.msg_exchange_demo)
        else
            ns:Print(L.ui_exchange_off)
        end
    elseif command == "exchange demo clear" then
        ns.features.exchange.ClearDemo()
        ns:Print(L.msg_exchange_demo_clear)
    elseif command == "readiness demo" then
        local readiness, sharing = ns.features.readiness, ns.features.sharing
        if not (readiness and readiness.enabled) then
            ns:Print(L.ui_ready_off)
        elseif not (sharing and sharing.enabled) then
            ns:Print(L.ui_ready_needs_sharing)
        else
            local count = readiness.Demo()
            ns:Print(ns.Plural("msg_ready_demo_added", count):format(count))
        end
    elseif command == "readiness demo clear" then
        local readiness = ns.features.readiness
        local count = readiness and readiness.ClearDemo() or 0
        ns:Print(ns.Plural("msg_ready_demo_cleared", count):format(count))
    else
        ns:ToggleOptions()
    end
end

function Famulus_OnAddonCompartmentClick()
    ns:ToggleOptions()
end
