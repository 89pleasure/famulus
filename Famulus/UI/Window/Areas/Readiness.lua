-- Readiness: the player's plan and replies, then activity filters and
-- three columns of cards. Sharing supplies the plans even without Nearby.

local _, ns = ...
local L = ns.L
local UI = ns.UI
local O = UI.Options
local Quests = ns.ReadinessQuestService

---------------------------------------------------------------------------
-- Readiness: the player's own plan at the top, set with chips
-- (O.readinessDraft while it is being set), and who would come along.
---------------------------------------------------------------------------

local function Readiness()
    local readiness = ns.features.readiness
    return readiness and readiness.enabled and readiness or nil
end

local function ReadinessLabels()
    return {
        what = L.ui_ready_what,
        which = L.ui_ready_which,
        edit = L.ui_action_edit,
        stop = L.ui_ready_stop,
        show = L.ui_ready_show,
        cancel = L.ui_action_cancel,
    }
end

local function Has(list, value)
    for _, each in ipairs(list) do
        if each == value then
            return true
        end
    end
    return false
end

local function LevelRange(low, high)
    if ns.IsSecret(low) or ns.IsSecret(high) or type(low) ~= "number" or type(high) ~= "number"
        or low < 1 or high < low then return end
    if low == high then return L.ui_ready_level:format(low) end
    return L.ui_near_range:format(low, high)
end

local function DestinationDetail(range, count)
    if count and count > 0 then
        if range then return range .. " · " .. ns.Plural("ui_ready_quests", count):format(count) end
        return ns.Plural("ui_ready_open_quests", count):format(count)
    end
    return range
end

function O.PlanChanged()
    local draft = O.readinessDraft
    if not draft then return false end
    local initial = draft.initial
    if draft.zone ~= initial.zone or draft.dungeon ~= initial.dungeon or #draft.kinds ~= #initial.kinds then
        return true
    end
    for i, kind in ipairs(draft.kinds) do
        if kind ~= initial.kinds[i] then return true end
    end
    return false
end

local function OwnPlan()
    local readiness = Readiness()
    local labels = ReadinessLabels()
    if not readiness then
        return { mode = "note", title = L.ui_ready_empty, text = L.ui_ready_off, labels = labels, settings = "readiness", setting = "readiness" }
    end
    local sharing = ns.features.sharing
    if not (sharing and sharing.enabled) then
        return { mode = "note", title = L.ui_ready_empty, text = L.ui_ready_needs_sharing, labels = labels, settings = "chronicle", setting = "sharing" }
    end
    local own, draft = readiness.Own(), O.readinessDraft
    labels.save = own and L.ui_action_save or L.ui_ready_show
    local function Edit()
        local from = readiness.Own()
        O.readinessDraft = {
            initial = from or { kinds = {} },
            kinds = from and { unpack(from.kinds) } or {},
            dungeon = from and from.dungeon,
            zone = from and from.zone,
        }
        O.Render()
    end
    if not draft then
        if own then
            return {
                mode = "view",
                title = L.ui_ready_title,
                text = readiness.Text(own),
                labels = labels,
                onEdit = Edit,
                onStop = function()
                    if readiness.Own() then
                        readiness.End()
                        UI.Feedback("success", "ui_feedback_plan_ended")
                    end
                end,
            }
        end
        return { mode = "empty", title = L.ui_ready_empty, text = L.ui_ready_empty_desc, labels = labels, onEdit = Edit }
    end

    local kinds = {}
    for index, kind in ipairs(readiness.KINDS) do
        kinds[index] = { id = kind, label = L["ui_ready_kind_" .. kind], icon = readiness.ICONS[kind], on = Has(draft.kinds, kind) }
    end
    local dungeons
    if Has(draft.kinds, "dungeon") then
        dungeons = { { id = 0, label = L.ui_ready_any, icon = "shield", on = not draft.dungeon } }
        local level = UnitLevel and UnitLevel("player")
        local list = readiness.Suggested(level)
        if draft.dungeon and not Has(list, draft.dungeon) then
            list[#list + 1] = draft.dungeon
        end
        for _, map in ipairs(list) do
            local quests = readiness.DungeonQuests(map)
            local range = LevelRange(readiness.DungeonRange(map))
            dungeons[#dungeons + 1] = {
                id = map, label = readiness.DungeonName(map) or tostring(map), icon = "shield", on = draft.dungeon == map,
                detail = DestinationDetail(range, quests and #quests),
            }
        end
    end
    local zones
    if Has(draft.kinds, "quest") then
        zones = { { id = 0, label = L.ui_ready_any_zone, icon = "flag", on = not draft.zone } }
        local found
        for _, zone in ipairs(Quests.Zones(readiness.QuestIndex())) do
            local range = LevelRange(ns.ReadinessLevelService.Zone(zone.id, zone.name))
            zones[#zones + 1] = { id = zone.id, label = zone.name, detail = DestinationDetail(range, zone.count),
                icon = "flag", on = draft.zone == zone.id }
            found = found or draft.zone == zone.id
        end
        if draft.zone and not found then
            draft.zone, zones[1].on = nil, true
        end
    end
    local summary = {}
    for i, kind in ipairs(draft.kinds) do
        summary[i] = { icon = readiness.ICONS[kind], label = readiness.Activity(kind, draft.dungeon, draft.zone) }
    end
    return {
        mode = "edit",
        zones = zones,
        onZone = function(id)
            draft.zone = id ~= 0 and id or nil
            O.Render()
        end,
        kinds = kinds,
        dungeons = dungeons,
        summary = summary,
        canSave = #draft.kinds > 0,
        labels = labels,
        onKind = function(kind)
            local list = {}
            for _, each in ipairs(draft.kinds) do
                if each ~= kind then
                    list[#list + 1] = each
                end
            end
            if not Has(draft.kinds, kind) then
                list[#list + 1] = kind
                -- The oldest choice gives way to a fourth.
                while #list > readiness.MAX do
                    table.remove(list, 1)
                end
            end
            draft.kinds = list
            if not Has(list, "quest") then draft.zone = nil end
            if not Has(list, "dungeon") then draft.dungeon = nil end
            O.Render()
        end,
        onDungeon = function(map)
            draft.dungeon = map ~= 0 and map or nil
            O.Render()
        end,
        onSave = function()
            if not readiness.Set(draft.kinds, draft.dungeon, draft.zone) then
                UI.Feedback("error", "ui_feedback_save_failed")
                return
            end
            O.readinessDraft = nil
            UI.Feedback("success", own and "ui_feedback_plan_updated" or "ui_feedback_plan_saved")
            O.Render()
        end,
        onCancel = function()
            O.readinessDraft = nil
            O.Render()
        end,
    }
end

-- Always lead with the character. An alias only qualifies the name.
local function Alias(plain)
    local alias = ns.AliasService.Get(plain)
    if alias and alias ~= plain then
        return "(" .. alias .. ")"
    end
end

-- Replies live inside the plan they refer to.
local function Replies(readiness, online)
    local people = {}
    for index, fan in ipairs(readiness.Fans()) do
        local plain = ns.SocialService.Plain(fan.name)
        local alias = Alias(plain)
        local label = alias and plain .. " " .. alias or plain
        local name = fan.name
        -- A sample's buttons do nothing: it is no one to write to or invite.
        local actions = {}
        if ns.ChatService.CanWhisper() then
            actions[#actions + 1] = { icon = "chat", tip = L.ui_action_whisper, give = function()
                if not fan.demo then
                    ns.ChatService.Whisper(name)
                end
            end }
        end
        if ns.GroupService.CanInvite() then
            actions[#actions + 1] = { icon = "invite", tip = L.c_action_invite, give = function()
                if not fan.demo then
                    ns.GroupService.Invite(name)
                end
            end }
        end
        -- A sample brings its own; else the lists, while they read them.
        local known = fan.demo and fan or online[ns.SocialService.Key(name)] or {}
        local parts = {}
        if known.level then
            parts[#parts + 1] = L.ui_ready_level:format(known.level)
        end
        if known.zone then
            parts[#parts + 1] = known.zone
        end
        people[index] = {
            key = name,
            initial = UI.Initial(label),
            class = known.class,
            name = label,
            -- Level and zone; without them, since when.
            line = #parts > 0 and table.concat(parts, "  ·  ") or L.ui_ready_fan_since:format(ns.FormatTime(fan.at)),
            actions = actions,
        }
    end
    return people
end

-- A generic dungeon choice is not a commitment to a specific destination.
local function Activities(readiness, plan, own)
    local activities, shared, priority = {}, 0, 0
    for _, kind in ipairs(plan.kinds) do
        local text = readiness.Activity(kind, plan.dungeon, plan.zone)
        local range
        if kind == "dungeon" and plan.dungeon then
            range = LevelRange(readiness.DungeonRange(plan.dungeon))
        elseif kind == "quest" and plan.zone then
            range = LevelRange(ns.ReadinessLevelService.Zone(plan.zone, Quests.ZoneName(plan.zone)))
        end
        local ids = kind == "quest" and plan.outdoor or kind == "dungeon" and plan.instance
        local quests = ids and Quests.Shared(readiness.QuestIndex(), ids)
        if plan.demo and not ids and (kind == "quest" or kind == "dungeon") then
            local samples = ns.FellowService.DEMO_QUESTS
            local titles = (samples[ns:GetLocaleCode()] or samples.enUS)[kind]
            quests = {}
            for i, title in ipairs(titles) do
                quests[i] = { title = title, level = samples.levels[kind][i] }
            end
        end
        local match = own and Has(own.kinds, kind) and (kind ~= "dungeon" or own.dungeon == plan.dungeon)
            and (kind ~= "quest" or own.zone == plan.zone)
        -- Keep the original order within both groups (at most three activities).
        if match then
            shared = shared + 1
            -- Two open dungeon choices are a shared activity, not a named destination.
            if kind == "dungeon" and plan.dungeon then
                priority = 2
            elseif priority == 0 then
                priority = 1
            end
        end
        table.insert(activities, match and shared or #activities + 1, {
            kind = kind, icon = readiness.ICONS[kind], shared = match,
            label = text, quests = quests, range = range,
        })
    end
    return activities, priority
end

local function PlanOrder(a, b)
    if a.priority ~= b.priority then
        return a.priority > b.priority
    end
    if a.apart ~= b.apart then
        return a.apart < b.apart
    end
    if a.updatedAt ~= b.updatedAt then
        return (a.updatedAt or 0) > (b.updatedAt or 0)
    end
    if a.label ~= b.label then
        return a.label < b.label
    end
    return a.full < b.full
end

local function ReadyPerson(readiness, name, plan, person, data, own)
    local plain = ns.SocialService.Plain(name)
    if plan.demo or (person and person.out) then
        person = nil
    end
    local tier, progress, seconds, guid, fellow = ns.NearbyService.Bond(person or { name = plain }, data and data.now or time())
    local class = person and person.class or plan.class or (fellow and fellow.class)
    local parts = {}
    local apart, diff = O.LevelApart(person, data)
    local playerLevel = plan.demo and plan.level or (person and person.level)
    local level = playerLevel and L.c_p_level:format(playerLevel)
    local gap
    if person and level and data and data.level then
        local tone, note
        if apart <= 3 then
            tone, note = "levelClose", L.ui_ready_close
        elseif apart <= 5 then
            tone, note = "levelMedium", L.ui_ready_medium
        else
            tone, note = "danger", L.ui_ready_far
        end
        gap = {
            text = diff or "±0", tone = tone,
            tip = L.ui_ready_your_level:format(data.level),
            note = note,
        }
    end
    parts[#parts + 1] = O.ClassWord(class)
    if person then
        parts[#parts + 1] = person.zone
    end
    local suggestion
    if own and own.dungeon and not plan.dungeon and Has(plan.kinds, "dungeon")
        and person and not person.bnet and readiness.FitsDungeon(own.dungeon, person.level)
        and ns.ChatService.CanDraftWhisper() then
        suggestion = readiness.DungeonName(own.dungeon)
    end
    local activities, priority = Activities(readiness, plan, own)
    return {
        full = name, label = plain, alias = Alias(plain), class = class, details = table.concat(parts, "  ·  "),
        guid = guid, progress = progress, bond = tier and L["ui_bond_" .. tier],
        together = seconds and L.ui_fellow_day_time:format(O.Duration(seconds) or L.ui_fellow_minutes:format(0)),
        apart = apart, level = level, gap = gap,
        source = person, demo = plan.demo, interested = readiness.Interested(name),
        activities = activities, priority = priority, suggestion = suggestion,
    }
end

-- The empty state and the grid share one snapshot per render.
local function ReadyPlans(readiness)
    local drawn = O.window.drawn
    drawn.readyPlans = drawn.readyPlans or readiness.Others()
    return drawn.readyPlans
end

-- One wake-up for the first visible plan whose displayed hour will change.
-- Repeated roster refreshes with the same deadline keep the existing timer.
local refreshAt
local function WatchAges(readiness, now, nextHour)
    if readiness.ticker and nextHour == refreshAt then
        return
    end
    refreshAt = nextHour
    if not nextHour then
        readiness:StopTicker()
        return
    end
    readiness:StartTicker(nextHour - now, function()
        readiness:StopTicker()
        if O.window.readyGrid:IsVisible() then
            O.Render()
        end
    end)
end

function O.ShowInterest(name)
    local readiness = Readiness()
    if readiness and readiness.Interested(name) then return end
    if not readiness or not readiness.Interest(name) then
        UI.Feedback("error", "ui_feedback_interest_failed")
    end
end

local function ReadinessModel()
    local model = OwnPlan()
    if model.mode == "note" then
        return model
    end
    local readiness = Readiness()
    local own, data, online = readiness.Own(), O.NearbyData(), {}
    for _, person in ipairs(data and data.people or {}) do
        online[ns.SocialService.Key(person.full or person.name)] = person
    end
    if model.mode == "view" then
        model.people = Replies(readiness, online)
        model.line = #model.people > 0 and L.ui_ready_fans_title or nil
    end

    local all, counts, total = ReadyPlans(readiness), {}, 0
    for _, plan in pairs(all) do
        total = total + 1
        for _, kind in ipairs(plan.kinds) do
            counts[kind] = (counts[kind] or 0) + 1
        end
    end
    -- Count all plans, even when a filter is active. Only offer choices
    -- that can narrow the list, and always leave a way back to Everyone.
    if not counts[O.readyFilter] or counts[O.readyFilter] == total then
        O.readyFilter = nil
    end
    if total == 0 then
        return model
    end
    local filters = {}
    for _, kind in ipairs(readiness.KINDS) do
        if counts[kind] and counts[kind] < total then
            if #filters == 0 then
                filters[1] = { label = L.ui_tab_everyone, count = total, icon = "people", on = not O.readyFilter }
            end
            filters[#filters + 1] = {
                id = kind, label = L["ui_ready_kind_" .. kind], count = counts[kind],
                icon = readiness.ICONS[kind], on = O.readyFilter == kind,
            }
        end
    end
    local rows, now, nextHour = {}, readiness.ServerNow()
    for name, plan in pairs(all) do
        if not O.readyFilter or Has(plan.kinds, O.readyFilter) then
            local row = ReadyPerson(readiness, name, plan, online[ns.SocialService.Key(name)], data, own)
            rows[#rows + 1] = row
            local stamp = readiness.ValidUpdate(plan.updatedAt, now)
            if stamp then
                row.updatedAt = stamp
                local hours = math.floor((now - stamp) / 3600)
                row.age = (hours == 0 and "< 1" or tostring(hours)) .. " " .. L.ui_unit_hours
                local change = stamp + (hours + 1) * 3600
                nextHour = math.min(nextHour or change, change)
            end
        end
    end
    WatchAges(readiness, now, nextHour)
    table.sort(rows, PlanOrder)
    model.grid = {
        filters = filters, rows = rows,
        onHide = function() readiness:StopTicker() end,
        onFilter = function(kind)
            O.readyFilter = kind
            O.Render()
        end,
        onToggleQuests = O.Render,
        onStory = O.ShowStoryOf,
        onInterest = O.ShowInterest,
        onWhisper = function(row)
            if row.demo then
                return
            elseif row.source then
                ns.NearbyService.Whisper(row.source)
            else
                ns.ChatService.Whisper(row.full)
            end
        end,
        onSuggest = function(row)
            if row.suggestion then
                ns.ChatService.Whisper(row.full, L.ui_ready_draft:format(row.suggestion))
            end
        end,
    }
    return model
end

local READY_EMPTY_ITEM = {
    kind = "info", statusIcon = "wave",
    label = function()
        return L.ui_ready_strip_none
    end,
    desc = function()
        return L.ui_ready_none_desc
    end,
}

-- The sidebar counts everyone, regardless of the current filter.
function O.ReadinessCount()
    local readiness, sharing = Readiness(), ns.features.sharing
    return readiness and sharing and sharing.enabled and readiness.CountOthers() or 0
end

function O.layouts.readiness()
    return { {
        id = "readiness",
        category = "readiness",
        label = function() return L.ui_tab_overview end,
        settings = {},
        readiness = ReadinessModel,
        -- While the player's readiness can run, a card says why nobody stands here.
        blocks = function()
            local readiness, sharing = Readiness(), ns.features.sharing
            if readiness and sharing and sharing.enabled and not next(ReadyPlans(readiness)) then
                return { { items = { READY_EMPTY_ITEM } } }
            end
            return {}
        end,
        -- The search finds the people on the tab "Fellows", not here.
        search = function()
            return {}
        end,
    } }, O.CategoryTab("readiness")
end
