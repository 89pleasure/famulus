-- Writes the milestones of the player's own character into the chronicle:
-- levels, deaths, bosses, PvP ranks, Legacy challenges, professions, abilities such as
-- riding, mounts, special items, zones discovered, the first time in a dungeon or
-- a raid, and the game's statistics passing a mark (100 deaths, 100 hugs).

local _, ns = ...
local Chronicle = ns.ChronicleService
local Recording = ns.ChronicleRecordingService
local Instances = ns.ChronicleInstanceService

local journey = ns:NewFeature({
    id = "ownJourney",
    category = "chronicle",
    icon = "flag", -- its entry in the settings (UI.media)
    preview = "book", -- its picture there (UI/Previews/Chronicle.lua)
    default = true,
    requires = { "GetRealZoneText", "UnitLevel" },
})

local DEATH_PAUSE = 5 -- seconds; the client may report one death twice
local FELL_WINDOW = 15 -- seconds; who dies this soon after the player fell with them
local lastDeath

local Zone = ns.Zone

local LANDING = 1 -- seconds after a flight until the character counts as arrived
local KILLS_DELAY = 2 -- seconds after a last boss until its kill count is read (the server may count it late)
local explored = false

-- How many uncovered parts the map has. The client also lists parts it shows
-- only under the mouse (isShownByMouseOver, Blizzard's MapExplorationDataProvider);
-- they say nothing about exploring.
local function Uncovered(textures)
    if ns.IsSecret(textures) or type(textures) ~= "table" then return 0 end
    local count = 0
    for _, texture in ipairs(textures) do
        if not ns.IsSecret(texture) and type(texture) == "table"
            and not ns.IsSecret(texture.isShownByMouseOver) and not texture.isShownByMouseOver then
            count = count + 1
        end
    end
    return count
end

-- Marks the zones this character has explored before as seen, so that only
-- a zone discovered from now on is an arrival. Reads the world map: every
-- zone below the topmost map that has more uncovered parts than every
-- character has (ChronicleService.mapBaseline). A zone already known
-- by its name gets its key (ns.PlaceKey) too, so it stays known when the
-- client's language changes. Returns false if the map could not be read
-- (inside an instance, say); then it is tried again at the next change of zone.
local function KnowExplored()
    local map, exploration = C_Map, C_MapExplorationInfo
    if not (map and map.GetBestMapForUnit and map.GetMapInfo and map.GetMapChildrenInfo
        and exploration and exploration.GetExploredMapTextures) then
        return true -- this client cannot tell; nothing to wait for
    end
    local zones = ns.WorldZones()
    if type(zones) ~= "table" or #zones == 0 then
        return false
    end
    for _, info in ipairs(zones) do
        local id = not ns.IsSecret(info.mapID) and type(info.mapID) == "number" and info.mapID or nil
        if Chronicle.ZoneSeen(info.name)
            or (id and Uncovered(exploration.GetExploredMapTextures(id)) > (Chronicle.mapBaseline[id] or 0)) then
            Chronicle.SeeZone(info.name, ns.PlaceKey(id))
        end
    end
    return true
end

-- Professions: learning one is an event, and so is every SKILL_STEP points
-- of skill. A profession that turns up with more than a beginner's skill
-- was there before the chronicle began and is only taken note of.
local SKILL_STEP = 75

function journey:SKILL_LINES_CHANGED()
    self:CheckAbilities() -- some are known by a skill line
    for _, profession in ipairs(ns.ProfessionService.List()) do
        local rank, skillLine = profession.rank, profession.skill
        local before = Chronicle.SeeSkill(skillLine, rank)
        -- The profession's icon goes into the entry, for its picture.
        -- Login or opt-in establishes the current rank. A stored lower
        -- rank cannot tell us when the player crossed a threshold.
        if self.skillsKnown and (not before or rank < before) and rank < SKILL_STEP then
            Recording.Add("profession", { skill = skillLine, name = profession.name, icon = profession.icon }, "SKILL_LINES_CHANGED")
        elseif self.skillsKnown and before and math.floor(rank / SKILL_STEP) > math.floor(before / SKILL_STEP) then
            Recording.Add("skill", {
                skill = skillLine,
                name = profession.name,
                icon = profession.icon,
                rank = math.floor(rank / SKILL_STEP) * SKILL_STEP,
            }, "SKILL_LINES_CHANGED")
        end
    end
end

-- Abilities (ChronicleService.abilities): learning one is an event. What
-- the character can do when the chronicle begins is only taken note of.
-- Knows returns the spell it found the ability by (or true by its skill).
local function Knows(ability)
    local isSpellKnown = (C_SpellBook and C_SpellBook.IsSpellKnown) or IsPlayerSpell
    if isSpellKnown then
        local known = isSpellKnown(ability.spell)
        if not ns.IsSecret(known) and known then
            return ability.spell
        end
        for _, spell in ipairs(ability.also or {}) do
            known = isSpellKnown(spell)
            if not ns.IsSecret(known) and known then
                return spell
            end
        end
    end
    local skill = ability.skill
    local info = skill and C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID and C_SkillInfo.GetSkillLineInfoByID(skill.line)
    local rank = not ns.IsSecret(info) and type(info) == "table" and info.rank
    return type(rank) == "number" and not ns.IsSecret(rank) and rank >= skill.rank
end

-- The character's class as the game names it in code ("DRUID"), or nil.
-- Rows of another class are never asked for.
local function OwnClass()
    local _, classFile = UnitClass("player")
    if ns.IsSecret(classFile) or type(classFile) ~= "string" then
        return nil
    end
    return classFile
end

local function ForClass(row, class)
    return row.class == nil or class == nil or row.class == class
end

function journey:CheckAbilities()
    local class = OwnClass()
    for _, ability in ipairs(Chronicle.abilities) do
        if ForClass(ability, class) and not Chronicle.HasAbility(ability.id) then
            local spell = Knows(ability)
            if spell and Chronicle.SeeAbility(ability.id) and self.skillsKnown then
                local name = C_Spell and C_Spell.GetSpellName
                    and C_Spell.GetSpellName(type(spell) == "number" and spell or ability.spell)
                Recording.Add("ability", {
                    ability = ability.id,
                    name = ns.ChatService.IsPlainText(name) and name or nil,
                    level = UnitLevel("player"),
                }, "spellbook")
            end
        end
    end
end

-- Items (ChronicleService.items): the first time one lies in the bags or the
-- bank is an event. Only items not yet seen are asked for, so a character
-- that has them all costs nothing here.
function journey:CheckItems()
    if not (C_Item and C_Item.GetItemCount) then
        return
    end
    local class = OwnClass()
    for _, item in ipairs(Chronicle.items) do
        local id = item.item
        if ForClass(item, class) and not Chronicle.HasItem(id) then
            local count = C_Item.GetItemCount(id, true)
            if type(count) == "number" and not ns.IsSecret(count) and count > 0 and Chronicle.SeeItem(id) and self.skillsKnown then
                local name = C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
                Recording.Add("item", {
                    item = id,
                    name = ns.ChatService.IsPlainText(name) and name or nil,
                    level = UnitLevel("player"),
                    zone = Zone(),
                }, "inventory")
            end
        end
    end
end

-- Milestones (ChronicleService.milestones): a statistic of the game passing
-- one of its marks. The client tells no change of a statistic, so they are
-- read a while after what may change them; several such moments share one
-- reading. Marks passed before are only taken note of (PassMilestone).
local MILESTONE_DELAY = 5 -- seconds; the client counts a moment after the event

function journey:CheckMilestones()
    self.milestonesDue = false
    local wanted = {}
    for _, row in ipairs(Chronicle.milestones) do
        wanted[row.stat] = true
    end
    local texts = Chronicle.Statistics(wanted)
    for _, row in ipairs(Chronicle.milestones) do
        -- A statistic never counted reads "--": it is 0, so its first count is news.
        local value = texts[row.stat] and (Chronicle.StatisticValue(texts[row.stat]) or 0)
        if value then
            value = row.money and math.floor(value / 10000) or value
            local mark = 0
            for _, at in ipairs(row.at) do
                if value >= at then
                    mark = at
                end
            end
            if Chronicle.PassMilestone(row.id, mark) then
                Recording.Add("milestone", { milestone = row.id, count = mark, level = UnitLevel("player"), zone = Zone() }, "statistics")
            end
        end
    end
end

function journey:MilestonesSoon()
    if not self.milestonesDue then
        self.milestonesDue = true
        self:After(MILESTONE_DELAY, self.CheckMilestones)
    end
end

-- Only the player's own emotes count (hugs, facepalms ...).
function journey:CHAT_MSG_TEXT_EMOTE(_, ...)
    local guid = select(12, ...) -- text, sender, ..., the sender's GUID
    if not ns.IsSecret(guid) and guid ~= nil and guid == UnitGUID("player") then
        self:MilestonesSoon()
    end
end

function journey:BAG_UPDATE_DELAYED()
    self:CheckItems()
    self:MilestonesSoon() -- food eaten, a fish caught, an epic looted
end

function journey:OnEnable()
    self.guild = nil
    self.death, lastDeath = nil, nil
    Instances.Begin()
    self:RegisterEvent("PLAYER_ENTERING_WORLD")
    self:RegisterEvent("PLAYER_LOGOUT")
    self:RegisterEvent("PLAYER_GUILD_UPDATE")
    explored = KnowExplored()
    -- What the character can do already is no news.
    self.skillsKnown = false
    self:SKILL_LINES_CHANGED()
    self:CheckItems()
    self.skillsKnown = true
    -- A timer of the last time it was on has lapsed (Feature:After). The first
    -- look comes with the first event that reads them, not now: no timer while
    -- idle, and right after login the statistics may not be there yet.
    -- shortcut: if they read 0 then, old marks come later as news; check in game.
    self.milestonesDue = false
    self:RegisterEvent("BAG_UPDATE_DELAYED")
    self:RegisterEvent("PLAYER_MONEY", "MilestonesSoon")
    self:RegisterEvent("PLAYER_REGEN_ENABLED", "MilestonesSoon") -- creatures and critters killed
    self:RegisterEvent("QUEST_TURNED_IN", "MilestonesSoon")
    self:RegisterEvent("QUEST_REMOVED", "MilestonesSoon") -- a quest given up
    self:RegisterEvent("DUEL_FINISHED", "MilestonesSoon")
    self:RegisterEvent("CHAT_MSG_TEXT_EMOTE")
    self:RegisterEvent("SKILL_LINES_CHANGED")
    self:RegisterEvent("SPELLS_CHANGED", "CheckAbilities")
    -- Where the character stands now is no arrival.
    Chronicle.SeeZone(Zone(), ns.ZoneKey())
    self:RegisterEvent("PLAYER_LEVEL_UP")
    self:RegisterEvent("PLAYER_DEAD")
    self:RegisterEvent("PLAYER_ALIVE", "CheckAlive")
    self:RegisterEvent("PLAYER_UNGHOST", "CheckAlive")
    self:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    self:RegisterEvent("PLAYER_CONTROL_GAINED")
    self:RegisterEvent("NEW_MOUNT_ADDED")
    self:RegisterEvent("MAJOR_FACTION_RENOWN_LEVEL_CHANGED")
    if GetAchievementInfo then
        self:RegisterEvent("ACHIEVEMENT_EARNED")
    end
end

-- The two flags describe this UI load. Ordinary instance transfers set
-- neither. Do not derive a return, duration or disconnect from a time gap.
function journey:PLAYER_ENTERING_WORLD(_, initial, reload)
    if ns.IsSecret(initial) or ns.IsSecret(reload) or type(initial) ~= "boolean"
        or type(reload) ~= "boolean" or (initial and reload) then return end
    if not initial and not reload then
        Instances.Check(self, "PLAYER_ENTERING_WORLD")
        return
    end
    if self.entered then return end
    local guild = ns.SocialService.OwnGuild()
    if Recording.Observe(reload and "reload" or "login", guild) then
        self.entered, self.guild = true, guild
    end
    Instances.Check(self, "PLAYER_ENTERING_WORLD", true)
end

function journey:PLAYER_LOGOUT()
    -- Also fired on /reload. Only the next world entry can give context.
    if not self.loggedOut and Recording.Observe("logout") then self.loggedOut = true end
end

function journey:PLAYER_GUILD_UPDATE(_, unit)
    if not ns.SocialService.PlayerGuildUpdate(unit) then return end
    local guild = ns.SocialService.OwnGuild()
    if guild == nil or guild == self.guild then return end
    if Recording.Observe("guild", guild) then self.guild = guild end
end

function journey:PLAYER_LEVEL_UP(_, level)
    if ns.IsSecret(level) or type(level) ~= "number" or level <= 0 or level % 1 ~= 0 then return end
    Recording.Add("level", { level = level, zone = Zone() }, "PLAYER_LEVEL_UP")
end

-- Who was there goes into an entry: the names in a party, in a raid only
-- how many. Neither is shared with friends (Modules/Chronicle/Sharing.lua).
local function WithGroup(entry, original)
    local members = ns.GroupService.Members(true)
    if #members > 0 and ns.GroupService.InRaid() then
        entry.others = #members
    elseif #members > 0 then
        entry.with = {}
        for index, member in ipairs(members) do
            entry.with[index] = member.name
            if original then original[member.guid] = member.name end
        end
    end
    return entry
end

-- Who of the party lies dead beside the player goes into `fell` of the death.
-- shortcut: a member who died long before and is still a ghost counts too; exact
-- only with deaths of others as events, which addons do not get (combat log).
local function MarkFallen(entry, original)
    if not UnitIsDeadOrGhost then
        return
    end
    local fell, known = entry.fell or {}, {}
    for _, name in ipairs(fell) do
        known[name] = true
    end
    for _, member in ipairs(ns.GroupService.Members(false)) do
        local dead = UnitIsDeadOrGhost(member.unit)
        local name = original[member.guid]
        if name and not ns.IsSecret(dead) and dead and not known[name] then
            fell[#fell + 1] = name
            known[name] = true
        end
    end
    entry.fell = #fell > 0 and fell or nil
    ns.ChronicleLibraryService.UpdateFallen(entry)
end

function journey:CheckAlive()
    if not lastDeath or not UnitIsDeadOrGhost then return end
    local dead = UnitIsDeadOrGhost("player")
    if not ns.IsSecret(dead) and dead == false then lastDeath = nil end
end

function journey:PLAYER_DEAD()
    local now = GetTime()
    if lastDeath and now - lastDeath < DEATH_PAUSE then
        return
    end
    lastDeath = now
    self:MilestonesSoon()
    local original = {}
    local entry = WithGroup({ zone = Zone(), level = ns.PlayerLevel() }, original)
    -- Inside a dungeon, raid, battleground or arena friends offer no help
    -- (ChronicleService.CanHelp): the group or the match is there.
    local inside = IsInInstance and IsInInstance()
    entry.inside = not ns.IsSecret(inside) and inside and 1 or nil
    local context = Instances.Context()
    context.distinct = self.death and self.death.t == time()
    entry = Recording.Add("death", entry, "PLAYER_DEAD", context)
    self.death = entry
    if entry and entry.with then
        -- Who died just before is dead now; who follows is dead a moment later.
        MarkFallen(entry, original)
        self:After(FELL_WINDOW, function()
            if self.death == entry then MarkFallen(entry, original) end
        end)
    end
end

-- By the instance's map ID the book finds its picture (ChronicleService.instanceIcons)
-- whatever the language names it.
function journey:DiscoverInstance(place)
    Recording.Add("instance", WithGroup({ instance = place.instance, map = place.map,
        level = ns.PlayerLevel() }), "area", place)
end

function journey:OnEncounter(event, details)
    local place = Instances.Context()
    details.instanceType, details.map, details.instance = place.instanceType, place.map, place.instance
    Recording.Evidence(event == "ENCOUNTER_START" and "encounterStart" or "encounterEnd", details, event)
end

-- The last boss of an instance clears it; another one defeated for the
-- first time says so. ns.BossService tells each boss once.
function journey:OnBoss(encounterID, name, signal)
    local final = encounterID and Chronicle.finalBosses[encounterID]
    local context = Instances.Context()
    context.distinct = signal.distinct
    if signal.result then
        context.difficulty, context.size, context.success = signal.result.difficulty, signal.result.size, true
    end
    local values = WithGroup({ id = encounterID, name = name, zone = Zone() })
    if final then
        values.instance, values.map = context.instance or values.zone, context.map
    end
    local entry, fact = Recording.Capture("boss", values, signal.source, signal.t, context)
    if not entry then return end
    if not signal.result and fact.book then
        local id, book, generation = entry.factId, fact.book, self.generation
        signal.confirm = function(result)
            if self.enabled and self.generation == generation then
                ns.ChronicleLibraryService.ConfirmBoss(id, book, result)
            end
        end
    end
    -- Keep legacy firsts on the feed. The book can re-evaluate the evidence.
    if Chronicle.SeeBoss(encounterID) then entry.first = 1 end
    local function Publish()
        if signal.name then entry.name, fact.name = signal.name, signal.name end
        if type(final) == "number" then
            local kills = Chronicle.BossKills(final)
            if kills then
                fact.killCount, fact.statisticAt = kills, time()
                if kills == 1 then entry.firstEver = 1 end
                if kills > 1 then entry.first = nil end
            end
        end
        Chronicle.Publish(entry, fact, context.distinct)
    end
    local delay = type(final) == "number" and KILLS_DELAY or signal.wait
    if delay then self:After(delay, Publish) else Publish() end
end

-- A new mount. The class mounts are abilities already (warhorse, felsteed,
-- ChronicleService.abilities) and are not told twice.
function journey:NEW_MOUNT_ADDED(_, mountID)
    local journal = C_MountJournal
    if ns.IsSecret(mountID) or type(mountID) ~= "number" or not (journal and journal.GetMountInfoByID) then
        return
    end
    local name, spell, icon = journal.GetMountInfoByID(mountID)
    if not ns.IsSecret(spell) and Chronicle.AbilityBySpell(spell) then
        return
    end
    Recording.Add("mount", {
        mount = mountID,
        name = ns.ChatService.IsPlainText(name) and name or nil,
        icon = not ns.IsSecret(icon) and type(icon) == "number" and icon or nil,
        level = UnitLevel("player"),
        zone = Zone(),
    }, "NEW_MOUNT_ADDED")
end

-- Forever keeps the PvP ranks of old as a renown track of its own, faction
-- 2800 (Blizzard_UIPanels_Game/Camelot/PVPRankFrame.lua); a rank up is an
-- event, with its title as that window names it ("Knight").
local PVP_RANKS = 2800

local function RankTitle(rank)
    local first = Enum and Enum.PvPRanks and Enum.PvPRanks.Rank_1
    if not (first and GetText and UnitSex and UnitFactionGroup) then
        return nil
    end
    local alliance = UnitFactionGroup("player") == "Alliance" and 1 or 0
    local title = GetText("PVP_RANK_" .. (first + rank - 1) .. "_" .. alliance, UnitSex("player"))
    return ns.ChatService.IsPlainText(title) and title or nil
end

function journey:MAJOR_FACTION_RENOWN_LEVEL_CHANGED(_, factionID, rank, before)
    if ns.IsSecret(factionID) or ns.IsSecret(rank) or ns.IsSecret(before) or factionID ~= PVP_RANKS
        or type(rank) ~= "number" or rank <= (tonumber(before) or 0) then
        return
    end
    Recording.Add("pvpRank", { rank = rank, name = RankTitle(rank) }, "MAJOR_FACTION_RENOWN_LEVEL_CHANGED")
end

-- The Forever client shows achievements as "Legacy challenges".
function journey:ACHIEVEMENT_EARNED(_, achievementID, alreadyEarned)
    if ns.IsSecret(alreadyEarned) or alreadyEarned or ns.IsSecret(achievementID)
        or type(achievementID) ~= "number" or achievementID <= 0 or achievementID % 1 ~= 0 then
        return
    end
    local _, name, _, _, _, _, _, _, _, icon = GetAchievementInfo(achievementID)
    icon = not ns.IsSecret(icon) and type(icon) == "number" and icon or nil
    Recording.Add("achievement", { id = achievementID, name = name, icon = icon }, "ACHIEVEMENT_EARNED")
end

-- A zone is an arrival once per character: the first time it is entered on
-- the ground. Zones passed on a flight path are neither written down nor
-- marked as seen. A dungeon or a raid is such a zone too; the first time in
-- one is an event of its own, with who came along.
function journey:ZONE_CHANGED_NEW_AREA(event)
    local flying = UnitOnTaxi and UnitOnTaxi("player")
    if ns.IsSecret(flying) or flying then
        return
    end
    self:MilestonesSoon() -- a flight or the hearthstone brought the character here
    if not explored then
        explored = KnowExplored()
    end
    Instances.Check(self, event or "PLAYER_CONTROL_GAINED", false, event == nil)
end

-- The end of a flight brings no change of zone with it, so the landing
-- place is looked at here. (The event also follows a stun or a fear; then
-- the zone is long known and nothing happens.)
function journey:PLAYER_CONTROL_GAINED()
    self:After(LANDING, self.ZONE_CHANGED_NEW_AREA)
end
