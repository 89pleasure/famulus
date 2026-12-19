-- Read a character's evidence once for all companions. Nothing here
-- reads account-wide Campfire counters or changes the saved book.
local _, ns = ...
local Relationships = {}
ns.ChronicleRelationshipService = Relationships
local floor = math.floor

-- Calendar anniversaries clamp to the last day of a shorter month.
local function Anniversary(day, months)
    local month = floor(day / 100) % 100 - 1 + months
    local year = floor(day / 10000) + floor(month / 12)
    month = month % 12 + 1
    local last = 31
    if month == 2 then
        local leap = year % 4 == 0 and (year % 100 ~= 0 or year % 400 == 0)
        last = leap and 29 or 28
    elseif month == 4 or month == 6 or month == 9 or month == 11 then
        last = 30
    end
    return year * 10000 + month * 100 + math.min(day % 100, last)
end

local function Totals()
    return { seconds = 0, zoneSeconds = 0, nearbySeconds = 0, days = 0,
        contacts = 0, outings = 0, raidDays = 0, dungeonFinals = 0 }
end

local function NewPair(event, ref)
    local pair = Totals()
    pair.first, pair.firstDay, pair.firstRef = event.id, event.day, ref
    pair.qualified, pair.hourIndex, pair.nextHour = {}, 1, Relationships.thresholds.hours.every
    pair.recent = Totals()
    pair.milestones, pair.anniversaries = {}, {}
    pair.dungeons, pair.raids, pair.bosses = {}, {}, {}
    pair.finishes, pair.levels, pair.raidFinals = {}, {}, {}
    pair.attempts, pair.items, pair.afterGuild = {}, {}, {}
    return pair
end

local function Mark(pair, kind, value, event, timestamp)
    local list = pair.milestones
    list[#list + 1] = { kind = kind, value = value, id = event.id, t = timestamp or event.fact.t }
end

-- Keep the earliest qualifying day. Reaching a target later cannot
-- retroactively qualify an anniversary that already passed.
local function Qualify(pair, field, value, day)
    for _, rule in ipairs(Relationships.anniversaries) do
        if rule[field] == value and not pair.qualified[rule.months] then
            pair.qualified[rule.months] = day
        end
    end
end

local function Count(pair, field, recent, event)
    local value = pair[field] + 1
    pair[field] = value
    if recent then pair.recent[field] = pair.recent[field] + 1 end
    local limits = Relationships.thresholds[field]
    if not limits then return end
    if field == "days" then Qualify(pair, field, value, event.day) end
    if value % limits.every == 0 then return Mark(pair, field, value, event) end
    for _, n in ipairs(limits) do
        if n == value then return Mark(pair, field, value, event) end
    end
end

local function Hours(pair, start, event)
    local limits = Relationships.thresholds.hours
    local previous = pair.seconds
    pair.seconds = previous + event.fact.t - start
    local target = limits[pair.hourIndex] or pair.nextHour
    while target * 3600 <= pair.seconds do
        local t = start + target * 3600 - previous
        Mark(pair, "hours", target, event, t)
        Qualify(pair, "hours", target, tonumber(date("%Y%m%d", t)))
        if limits[pair.hourIndex] then pair.hourIndex = pair.hourIndex + 1
        else pair.nextHour = target + limits.every end
        target = limits[pair.hourIndex] or pair.nextHour
    end
end

local function Finish(pair, through)
    for _, rule in ipairs(Relationships.anniversaries) do
        local since = pair.qualified[rule.months]
        local months = rule.months
        while since do
            local day = Anniversary(pair.firstDay, months)
            if day > through then break end
            if day >= since then pair.anniversaries[months] = day end
            if not rule.annual then break end
            months = months + 12
        end
    end
    pair.qualified, pair.hourIndex, pair.nextHour = nil, nil, nil
end

local function Nearby(f, member)
    return member.visible and f.place and f.place:match("^i%d+$")
end

local function SameZone(f, member)
    return f.place and member.place == f.place and f.place:match("^m%d+$")
end

-- A complete change closes the previous roster. An unreadable slot
-- cannot tell us when someone disappeared. Visibility is sampled, so
-- require positive evidence on both sides for an instance interval.
local function Elapsed(active, event, current)
    local f = event.fact
    local dt = f.t - active.t
    if dt <= 0 or f.source == "resumed" or f.source == "enabled" or f.scope == "unknown" then return end
    for guid, prior in pairs(active.members) do
        local now = current[guid]
        if now and now.online ~= nil or not now and f.k == "group" and not f.partial then
            local pair = prior.pair
            Hours(pair, active.t, event)
            if active.recent then pair.recent.seconds = pair.recent.seconds + dt end
            local field
            if prior.zone then field = "zoneSeconds"
            elseif prior.near and now and now.online and Nearby(f, now) == prior.near then
                field = "nearbySeconds"
            end
            if field then
                pair[field] = pair[field] + dt
                if active.recent then pair.recent[field] = pair.recent[field] + dt end
            end
        end
    end
end

local function Contact(pair, event, outing, recent)
    pair.last = event.id
    if pair.lastDay ~= outing.day then
        pair.lastDay = outing.day
        Count(pair, "days", recent, event)
    end
    if pair.lastContact ~= outing.id then
        pair.lastContact = outing.id
        Count(pair, "contacts", recent, event)
    end
end

local function Encounter(index, event)
    local id = event.fact.id
    local record = index[id] or { first = event.id, count = 0 }
    index[id] = record
    record.count, record.last = record.count + 1, event.id
end

local function Progress(pair, event, outing, activity, guid, recent, near, zone, guildStart)
    local f = event.fact
    if f.k == "level" and f.level and (zone or near) then pair.levels[f.level] = event.id end
    if f.k == "item" and f.item and (zone or near) then pair.items[f.item] = event.id end
    local routes = activity.routes and activity.routes[guid]
    local travel = routes and #routes[#routes] > 1
    if not travel and not near then return end
    if pair.lastOuting ~= outing.id then
        pair.firstOuting = pair.firstOuting or event.id
        if guildStart then pair.afterGuild[guildStart] = pair.afterGuild[guildStart] or event.id end
        pair.previousOuting, pair.lastOuting = pair.lastOuting, outing.id
        Count(pair, "outings", recent, event)
    end
    if not near or not activity.map or near ~= "i" .. activity.map then return end
    local map, kind = activity.map, activity.instanceType
    if kind == "raid" then
        pair.raids[map] = pair.raids[map] or event.id
        if pair.lastRaidDay ~= outing.day then
            pair.lastRaidDay = outing.day
            Count(pair, "raidDays", recent, event)
        end
    elseif kind == "party" then
        pair.dungeons[map] = pair.dungeons[map] or event.id
    end

    -- Proximity at the player's victory, never a kill credit for the
    -- companion. Keep repeated wins separate from distinct maps.
    if not f.id then return end
    if f.k == "encounterStart" then return Encounter(pair.attempts, event) end
    if f.k ~= "boss" then return end
    Encounter(pair.bosses, event)
    if not ns.ChronicleService.finalBosses[f.id] then return end
    if kind == "raid" then
        pair.raidFinals[map] = pair.raidFinals[map] or event.id
    elseif kind == "party" and pair.lastFinish ~= activity.id then
        pair.lastFinish = activity.id
        pair.finishes[map] = pair.finishes[map] or event.id
        Count(pair, "dungeonFinals", recent, event)
    end
end

local function RecentStart(day)
    local remaining = 29
    while remaining >= day % 100 do
        remaining = remaining - day % 100
        day = Anniversary(day - day % 100 + 31, -1)
    end
    return day - remaining
end

local function HasCompanions(lib, book)
    for ref in pairs(book.companions) do
        local person = lib.people[ref]
        if person and person.guid and person.guid ~= book.guid then return true end
    end
end

-- The recent window defaults to 30 calendar days including the cutoff.
-- An incremental reader returns false for more work, nil for invalidated
-- evidence and the completed GUID map on success.
function Relationships.Begin(lib, bookId, throughDay, recentFromDay)
    local library = ns.ChronicleLibraryService
    if not library.Valid(lib) or lib.schema ~= 2 then return end
    local book = lib.books[bookId]
    if not book or not book.guid or type(book.companions) ~= "table" then return end
    if not HasCompanions(lib, book) then return function() return {} end end
    local through = throughDay or tonumber(date("%Y%m%d", time()))
    local from = recentFromDay or RecentStart(through)
    local result, active = {}, nil
    local guild, guildStart, outingGuild
    local function Visit(event, outing, activity, online)
        local f = event.fact
        -- Only an observed transition out of explicit non-membership
        -- supplies context. It says nothing about a companion's guild.
        if f.k == "login" or f.k == "reload" or f.k == "guild" then
            if f.k == "guild" and guild == false and f.guild then
                guildStart = event.id
            elseif f.guild ~= guild then
                guildStart, outingGuild = nil, nil
            end
            guild = f.guild
        end
        if outing and outing.id == event.id then outingGuild = guildStart end
        if not f.roster then
            if f.k == "exit" and active then
                for _, member in pairs(active.members) do member.near = nil end
            elseif ns.ChroniclePresenceService.Samples(f.k) then
                active = nil
            end
            return
        end
        local current = {}
        for _, member in ipairs(f.roster) do
            local person = lib.people[member.ref]
            if person and person.guid then current[person.guid] = member end
        end
        if f.k == "login" or f.k == "reload" then
            -- A loading-screen group scan may precede world entry. Only
            -- restart the clock for members confirmed again at entry.
            if active then
                active.t = f.t
                for guid, prior in pairs(active.members) do
                    local member = current[guid]
                    if member and member.online then
                        prior.near, prior.zone = Nearby(f, member), SameZone(f, member)
                    else
                        active.members[guid] = nil
                    end
                end
            end
            return
        end
        if active then Elapsed(active, event, current) end
        active = nil
        if not outing or not online or not next(online) then return end
        local recent = outing.day >= from
        active = { t = f.t, recent = recent, members = {} }
        for guid, member in pairs(online) do
            if guid ~= book.guid then
                local pair = result[guid]
                if not pair then
                    pair = NewPair(event, member.ref)
                    result[guid] = pair
                end
                local near, zone = Nearby(f, member), SameZone(f, member)
                Contact(pair, event, outing, recent)
                Progress(pair, event, outing, activity, guid, recent, near, zone, outingGuild)
                active.members[guid] = { pair = pair, near = near, zone = zone }
            end
        end
    end
    local step = ns.ChronicleAdventureService.Walk(lib, bookId, through, Visit)
    return function(limit)
        if not step or type(limit) ~= "number" or limit < 1 then return nil end
        local done = step(limit)
        if done == false then return false end
        step = nil
        if not done then return nil end
        for guid, pair in pairs(result) do
            local person = lib.people[pair.firstRef]
            if not person or person.guid ~= guid then return nil end
            Finish(pair, through)
        end
        return result
    end
end

function Relationships.Read(lib, bookId, throughDay, recentFromDay)
    local step = Relationships.Begin(lib, bookId, throughDay, recentFromDay)
    if step then return step(math.huge) end
end
