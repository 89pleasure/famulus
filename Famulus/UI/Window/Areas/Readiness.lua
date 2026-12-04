-- The campfire's tab "Readiness": what the player is up for today, who of
-- friends and guild is up for something, and who would come along. The rows
-- are those of "Nearby" (UI/Window/Areas/Nearby.lua).

local _, ns = ...
local L = ns.L
local UI = ns.UI
local O = UI.Options

---------------------------------------------------------------------------
-- Readiness: the player's own at the top of the campfire, set with chips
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
        edit = L.ui_ready_edit,
        stop = L.ui_ready_stop,
        show = L.ui_ready_show,
        save = L.ui_ready_show,
        cancel = L.ui_ready_cancel,
    }
end

-- "Borin and Kael would come along."
local function FansLine(fans)
    if #fans == 0 then
        return nil
    end
    local names = {}
    for index, fan in ipairs(fans) do
        names[index] = ns.AliasService.Short(fan.name)
    end
    return L.ui_ready_fans_line:format(ns.NameList(names, 3, function(more)
        return ns.Plural("ui_near_others", more):format(more)
    end))
end

local function Has(list, value)
    for _, each in ipairs(list) do
        if each == value then
            return true
        end
    end
    return false
end

local function ReadinessModel()
    local readiness = Readiness()
    local labels = ReadinessLabels()
    if not readiness then
        return { mode = "note", title = L.ui_ready_empty, text = L.ui_ready_off, labels = labels }
    end
    local sharing = ns.features.sharing
    if not (sharing and sharing.enabled) then
        return { mode = "note", title = L.ui_ready_empty, text = L.ui_ready_needs_sharing, labels = labels }
    end
    local own, draft = readiness.Own(), O.readinessDraft
    local function Edit()
        local from = readiness.Own()
        O.readinessDraft = {
            kinds = from and { unpack(from.kinds) } or {},
            dungeon = from and from.dungeon,
        }
        O.Render()
    end
    if not draft then
        if own then
            return {
                mode = "view",
                title = L.ui_ready_title,
                text = readiness.Text(own),
                line = FansLine(readiness.Fans()),
                labels = labels,
                onEdit = Edit,
                onStop = function()
                    readiness.End()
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
            dungeons[#dungeons + 1] = { id = map, label = readiness.DungeonName(map) or tostring(map), icon = "shield", on = draft.dungeon == map }
        end
    end
    return {
        mode = "edit",
        kinds = kinds,
        dungeons = dungeons,
        summary = #draft.kinds > 0 and readiness.Text(draft) or L.ui_ready_pick,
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
            O.Render()
        end,
        onDungeon = function(map)
            draft.dungeon = map ~= 0 and map or nil
            O.Render()
        end,
        onSave = function()
            O.readinessDraft = nil
            readiness.Set(draft.kinds, draft.dungeon)
            O.Render()
        end,
        onCancel = function()
            O.readinessDraft = nil
            O.Render()
        end,
    }
end

-- The rail's card of who would come along: a click invites them.
local function FansCard()
    local readiness = Readiness()
    if not readiness then
        return nil
    end
    if not readiness.Own() then
        return { kind = "note", title = L.ui_ready_fans_title, text = L.ui_ready_fans_none }
    end
    -- Class, level and zone as the lists name them, while they are online.
    local online, data = {}, O.NearbyData()
    for _, person in ipairs(data and data.people or {}) do
        online[ns.SocialService.Key(person.full or person.name)] = person
    end
    local people = {}
    for index, fan in ipairs(readiness.Fans()) do
        local label = ns.AliasService.Get(fan.name) or fan.name
        local name = fan.name
        -- A sample's buttons do nothing: it is no one to write to or invite.
        local actions = {}
        if ns.ChatService.CanWhisper() then
            actions[#actions + 1] = { icon = "chat", tip = L.ui_near_whisper, give = function()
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
            parts[#parts + 1] = L.c_p_level:format(known.level)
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
    if #people == 0 then
        return { kind = "note", title = L.ui_ready_fans_title, text = L.ui_ready_fans_wait }
    end
    return {
        kind = "people",
        title = L.ui_ready_fans_title,
        note = tostring(#people),
        people = people,
    }
end

-- Who is up for something: everyone whose readiness runs, as rows of the
-- tab "Nearby". Sharing brings it, so it needs no "Nearby"; while that reads
-- the lists, a row has their class, level and zone too.
local function ReadyModel()
    local readiness = Readiness()
    local sharing = ns.features.sharing
    if not (readiness and sharing and sharing.enabled) then
        return nil
    end
    local data, online = O.NearbyData(), {}
    for _, person in ipairs(data and data.people or {}) do
        online[ns.SocialService.Key(person.full or person.name)] = person
    end
    local rows = {}
    for name, r in pairs(readiness.Others()) do
        local person = online[ns.SocialService.Key(name)]
        if person and not person.out then
            rows[#rows + 1] = O.NearPerson(person, data)
        else
            -- Sharing names them with their realm; the row, as the lists do, without.
            local plain = ns.SocialService.Plain(name)
            rows[#rows + 1] = {
                name = plain,
                full = name,
                label = ns.AliasService.Get(plain) or plain,
                class = r.class,
                sub = readiness.Text(r),
                ready = true,
                interest = {
                    lit = readiness.Interested(name),
                    give = function()
                        readiness.Interest(name)
                    end,
                },
                progress = 0,
                seconds = -1,
                level = "",
                place = "",
                apart = 1000,
            }
        end
    end
    if #rows == 0 then
        return nil
    end
    table.sort(rows, O.NearOrder)
    return O.NearbyAnswers({
        sections = { { title = L.ui_near_section_ready, note = tostring(#rows) .. "  ·  " .. L.ui_near_ready_note, people = rows } },
    })
end

local READY_EMPTY_ITEM = {
    kind = "info",
    label = function()
        return L.ui_ready_strip_none
    end,
    desc = function()
        return L.ui_ready_none_desc
    end,
}

-- The campfire's tab "Readiness": the player's own at the top, then only who
-- is up for something, and in the rail who would come along with the player.
function O.ReadinessTab()
    return {
        id = "readiness",
        category = "campfire",
        label = function()
            return L.ui_tab_readiness
        end,
        settings = {},
        -- How many are up for something right now, beside the tab's name.
        count = function()
            local readiness, sharing, count = Readiness(), ns.features.sharing, 0
            if readiness and sharing and sharing.enabled then
                for _ in pairs(readiness.Others()) do
                    count = count + 1
                end
            end
            return count
        end,
        readiness = ReadinessModel,
        nearby = ReadyModel,
        -- While the player's readiness can run, a card says why nobody stands here.
        blocks = function()
            local readiness, sharing = Readiness(), ns.features.sharing
            if readiness and sharing and sharing.enabled and not ReadyModel() then
                return { { items = { READY_EMPTY_ITEM } } }
            end
            return {}
        end,
        rail = function()
            local fans = FansCard()
            return fans and { fans } or nil
        end,
        -- The search finds the people on the tab "Fellows", not here.
        search = function()
            return {}
        end,
    }
end
