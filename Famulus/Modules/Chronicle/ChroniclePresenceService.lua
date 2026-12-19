-- Private group evidence. Campfire owns the recording filters. Personal
-- events keep working independently, including their legacy party labels.
local _, ns = ...
local Presence = {}
ns.ChroniclePresenceService = Presence

local Library = ns.ChronicleLibraryService
local Group = ns.GroupService
local previous, previousID, owner, paused
local function Enabled()
    return not ns.demoMode and ns.features.ownJourney.enabled and ns.features.rememberFellows.enabled
end

-- Keep only evidence from the unit itself. Visibility inside a dungeon
-- supports proximity. It says nothing about a particular fight or quest.
local function Snapshot(members, scope, partial)
    local place = ns.ZoneKey()
    local roster, maps = {}, {}
    for _, member in ipairs(members) do
        local row = { guid = member.guid, name = member.name, online = member.online }
        if member.online then
            if place and place:sub(1, 1) == "i" then
                local visible = UnitIsVisible and UnitIsVisible(member.unit)
                if not ns.IsSecret(visible) and visible == true then row.visible = true end
            else
                row.place = ns.UnitZoneKey(member.unit, maps)
            end
        end
        roster[#roster + 1] = row
    end
    table.sort(roster, function(a, b) return a.guid < b.guid end)
    return { scope = scope, partial = partial or nil, place = place, roster = roster }
end

local function Same(a, b)
    if a.scope ~= b.scope or a.partial ~= b.partial or a.place ~= b.place
        or #a.roster ~= #b.roster then return false end
    for i, member in ipairs(a.roster) do
        local other = b.roster[i]
        if member.guid ~= other.guid or member.name ~= other.name or member.online ~= other.online
            or member.place ~= other.place or member.visible ~= other.visible then return false end
    end
    return true
end

local function Read()
    local feature = ns.features.rememberFellows
    local _, members, scope, partial = Group.Roster(feature:Get("raids"), feature:Get("friendsOnly"), true)
    return members, scope, partial
end

-- Store a change once, including a confirmed empty group after a party.
-- A restricted or excluded roster interrupts observation without asserting
-- that anyone left. Reordering unit tokens has no historical meaning.
function Presence.Observe(source, members, scope, partial)
    if not Enabled() then return end
    if not members then members, scope, partial = Read() end
    if #members == 0 then
        if not previous and not paused then return end
        if scope ~= "solo" then scope, partial = "unknown", true end
    end
    local book = Library.CurrentBook()
    if not book then return end
    local lib = Library.Get()
    if paused and (paused.book ~= book or not lib.facts[paused.id]) then paused = nil end
    if #members == 0 and not paused and (owner ~= book or not lib.facts[previousID]) then
        Presence.Clear()
        return
    end
    -- On resuming, the current roster cannot close an interval from
    -- before opt-out. No observation is written while recording is off.
    if paused then
        source = "resumed"
        if #members == 0 then scope, partial = "unknown", true end
    end
    local snapshot = Snapshot(members, scope, partial)
    if owner == book and previous and lib.facts[previousID] and Same(previous, snapshot) then return end
    local now = time()
    local entry = { k = "group", c = lib.books[book].name, t = now }
    local id = Library.AddFact(lib, book, entry, source or "scan", now, snapshot)
    if id then
        paused = nil
        previous, previousID, owner = snapshot, id, book
        if #members == 0 then Presence.Clear() end
    end
end

-- Re-read at the event itself. A cached roster cannot prove attendance.
-- The compact dictionary reuses identical line-ups across observations.
local contexts = { login = true, reload = true, logout = true,
    level = true, item = true, zone = true, instance = true, boss = true, death = true,
    visit = true, instanceSeen = true, encounterStart = true, encounterEnd = true }
function Presence.Samples(kind)
    return contexts[kind] == true
end
function Presence.ForEvent(kind)
    if not contexts[kind] or not Enabled() then return end
    local members, scope, partial = Read()
    if #members > 0 then return Snapshot(members, scope, partial) end
end

function Presence.Clear()
    if previous and not Enabled() then paused = { book = owner, id = previousID } end
    previous, previousID, owner = nil, nil, nil
end

-- A cleanup of older contacts must not discard the current group's
-- baseline. Otherwise a later disband would go unrecorded.
function Presence.Forget(gone)
    if not previous then return end
    for i = #previous.roster, 1, -1 do
        if gone[previous.roster[i].guid] then
            table.remove(previous.roster, i)
            previous.partial = true
        end
    end
    if #previous.roster == 0 then Presence.Clear() end
end

ns:On("FEATURE_STATE", function(feature)
    if feature.id ~= "ownJourney" and feature.id ~= "rememberFellows" then return end
    if not Enabled() then
        Presence.Clear()
    elseif feature.id == "ownJourney" then
        Presence.Observe("enabled")
    end
end)
