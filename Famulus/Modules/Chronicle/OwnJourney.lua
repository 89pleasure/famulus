-- Writes the milestones of the player's own character into the chronicle:
-- levels, deaths, bosses, PvP ranks, Legacy challenges, professions, abilities such as
-- riding, mounts, special items, zones discovered, the first time in a dungeon or
-- a raid, the game's statistics passing a mark (100 deaths, 100 hugs), and gold
-- put into the guild bank.

local _, ns = ...
local Chronicle = ns.ChronicleService

local journey = ns:NewFeature({
    id = "ownJourney",
    category = "chronicle",
    icon = "flag", -- its entry in the settings (UI.media)
    preview = "book", -- its picture there (UI/Previews/Chronicle.lua)
    default = true,
    requires = { "GetRealZoneText", "UnitLevel" },
    -- Gold put into the guild bank: each deposit in the book, its total's milestones for friends.
    options = { { key = "deposits", type = "toggle", default = true } },
})

local DEATH_PAUSE = 5 -- seconds; the client may report one death twice
local FELL_WINDOW = 15 -- seconds; who dies this soon after the player fell with them
local lastDeath = 0

local Zone = ns.Zone

local LANDING = 1 -- seconds after a flight until the character counts as arrived
local KILLS_DELAY = 2 -- seconds after a last boss until its kill count is read (the server may count it late)
local explored = false

-- How many uncovered parts the map has. The client also lists parts it shows
-- only under the mouse (isShownByMouseOver, Blizzard's MapExplorationDataProvider);
-- they say nothing about exploring.
local function Uncovered(textures)
    local count = 0
    for _, texture in ipairs(type(textures) == "table" and textures or {}) do
        if type(texture) == "table" and not texture.isShownByMouseOver then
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
    local id, root = map.GetBestMapForUnit("player"), nil
    for _ = 1, 8 do
        local info = id and map.GetMapInfo(id)
        if not info then
            break
        end
        root, id = info.mapID or id, info.parentMapID
        if not id or id == 0 then
            break
        end
    end
    local zoneType = Enum and Enum.UIMapType and Enum.UIMapType.Zone
    local zones = root and map.GetMapChildrenInfo(root, zoneType, true)
    if type(zones) ~= "table" or #zones == 0 then
        return false
    end
    for _, info in ipairs(zones) do
        local id = not ns.IsSecret(info.mapID) and type(info.mapID) == "number" and info.mapID or nil
        if Chronicle.ZoneSeen(info.name)
            or Uncovered(exploration.GetExploredMapTextures(info.mapID)) > (id and Chronicle.mapBaseline[id] or 0) then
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
    for _, profession in ipairs(Chronicle.Professions()) do
        local rank, skillLine = profession.rank, profession.skill
        local before = Chronicle.SeeSkill(skillLine, rank)
        -- The profession's icon goes into the entry, for its picture.
        if (not before or rank < before) and rank < SKILL_STEP then
            -- New, or given up and begun again.
            if self.skillsKnown then
                Chronicle.Add("profession", { skill = skillLine, name = profession.name, icon = profession.icon })
            end
        elseif before and math.floor(rank / SKILL_STEP) > math.floor(before / SKILL_STEP) then
            Chronicle.Add("skill", {
                skill = skillLine,
                name = profession.name,
                icon = profession.icon,
                rank = math.floor(rank / SKILL_STEP) * SKILL_STEP,
            })
        end
    end
end

-- Abilities (ChronicleService.abilities): learning one is an event. What
-- the character can do when the chronicle begins is only taken note of.
-- Knows returns the spell it found the ability by (or true by its skill).
local function Knows(ability)
    local isSpellKnown = (C_SpellBook and C_SpellBook.IsSpellKnown) or IsPlayerSpell
    if isSpellKnown then
        if isSpellKnown(ability.spell) then
            return ability.spell
        end
        for _, spell in ipairs(ability.also or {}) do
            if isSpellKnown(spell) then
                return spell
            end
        end
    end
    local skill = ability.skill
    local info = skill and C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID and C_SkillInfo.GetSkillLineInfoByID(skill.line)
    local rank = type(info) == "table" and info.rank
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
                Chronicle.Add("ability", {
                    ability = ability.id,
                    name = ns.ChatService.IsPlainText(name) and name or nil,
                    level = UnitLevel("player"),
                })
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
                Chronicle.Add("item", {
                    item = id,
                    name = ns.ChatService.IsPlainText(name) and name or nil,
                    level = UnitLevel("player"),
                    zone = Zone(),
                })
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
                Chronicle.Add("milestone", { milestone = row.id, count = mark, level = UnitLevel("player"), zone = Zone() })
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

-- Gold put into the guild bank. The hook comes with the call, before the
-- server takes the gold (or refuses it: too little money); only the money
-- leaving the bags soon after proves it. Each deposit stays in the player's
-- book (ChronicleService.PRIVATE); the total passing a mark
-- (ChronicleService.countedMilestones) is a milestone friends hear of.
local DEPOSIT_WAIT = 10 -- seconds

local function Donated(copper)
    if type(FamulusCharDB) ~= "table" then
        return
    end
    local total = (tonumber(FamulusCharDB.donated) or 0) + copper
    FamulusCharDB.donated = total
    local gold, mark = math.floor(total / 10000), 0
    for _, at in ipairs(Chronicle.Milestone("donated").at) do
        if gold >= at then
            mark = at
        end
    end
    -- Counted from the first deposit on: the first mark is news, not taken note of.
    FamulusCharDB.milestones = type(FamulusCharDB.milestones) == "table" and FamulusCharDB.milestones or {}
    FamulusCharDB.milestones.donated = FamulusCharDB.milestones.donated or 0
    if Chronicle.PassMilestone("donated", mark) then
        Chronicle.Add("milestone", { milestone = "donated", count = mark, level = UnitLevel("player") })
    end
end

function journey:Deposit(copper)
    if ns.IsSecret(copper) or type(copper) ~= "number" or copper <= 0 or not GetMoney
        or not ns:GetOption("ownJourney", "deposits") then
        return
    end
    self.deposit = { copper = copper, money = GetMoney(), at = GetTime() }
end

function journey:PLAYER_MONEY()
    self:MilestonesSoon()
    local deposit = self.deposit
    if not deposit then
        return
    end
    if GetTime() - deposit.at > DEPOSIT_WAIT then
        self.deposit = nil
    elseif GetMoney() <= deposit.money - deposit.copper then
        self.deposit = nil
        Chronicle.Add("deposit", { money = deposit.copper, level = UnitLevel("player") })
        Donated(deposit.copper)
    end
end

function journey:BAG_UPDATE_DELAYED()
    self:CheckItems()
    self:MilestonesSoon() -- food eaten, a fish caught, an epic looted
end

function journey:OnEnable()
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
    self.deposit = nil
    self:RegisterEvent("BAG_UPDATE_DELAYED")
    self:RegisterEvent("PLAYER_MONEY")
    if DepositGuildBankMoney then
        self:HookFunction("DepositGuildBankMoney", function(copper)
            journey:Deposit(copper)
        end)
    end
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
    self:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    self:RegisterEvent("PLAYER_CONTROL_GAINED")
    self:RegisterEvent("NEW_MOUNT_ADDED")
    self:RegisterEvent("MAJOR_FACTION_RENOWN_LEVEL_CHANGED")
    if GetAchievementInfo then
        self:RegisterEvent("ACHIEVEMENT_EARNED")
    end
end

function journey:PLAYER_LEVEL_UP(_, level)
    Chronicle.Add("level", { level = level, zone = Zone() })
end

-- Who was there goes into an entry: the names in a party, in a raid only
-- how many. Neither is shared with friends (Modules/Chronicle/Sharing.lua).
local function WithGroup(entry)
    local members = ns.GroupService.Members(true)
    if #members > 0 and ns.GroupService.InRaid() then
        entry.others = #members
    elseif #members > 0 then
        entry.with = {}
        for index, member in ipairs(members) do
            entry.with[index] = member.name
        end
    end
    return entry
end

-- Who of the party lies dead beside the player goes into `fell` of the death.
-- shortcut: a member who died long before and is still a ghost counts too; exact
-- only with deaths of others as events, which addons do not get (combat log).
local function MarkFallen(entry)
    if not UnitIsDeadOrGhost then
        return
    end
    local fell, known = entry.fell or {}, {}
    for _, name in ipairs(fell) do
        known[name] = true
    end
    for _, member in ipairs(ns.GroupService.Members(false)) do
        local dead = UnitIsDeadOrGhost(member.unit)
        if not ns.IsSecret(dead) and dead and not known[member.name] then
            fell[#fell + 1] = member.name
        end
    end
    entry.fell = #fell > 0 and fell or nil
end

function journey:PLAYER_DEAD()
    local now = GetTime()
    if now - lastDeath < DEATH_PAUSE then
        return
    end
    lastDeath = now
    self:MilestonesSoon()
    local entry = WithGroup({ zone = Zone(), level = UnitLevel("player") })
    -- Inside a dungeon, raid, battleground or arena friends offer no help
    -- (ChronicleService.CanHelp): the group or the match is there.
    local inside = IsInInstance and IsInInstance()
    entry.inside = not ns.IsSecret(inside) and inside and 1 or nil
    Chronicle.Add("death", entry)
    if entry.with then
        -- Who died just before is dead now; who follows is dead a moment later.
        MarkFallen(entry)
        self:After(FELL_WINDOW, function()
            MarkFallen(entry)
        end)
    end
end

-- By the instance's map ID the book finds its picture (ChronicleService.instanceIcons)
-- whatever the language names it.
local InstanceMap = ns.InstanceMap

-- The last boss of an instance clears it; another one defeated for the
-- first time says so. ns.BossService tells each boss once.
function journey:OnBoss(encounterID, name)
    local entry = { id = encounterID, name = name, zone = Zone() }
    if Chronicle.SeeBoss(encounterID) then
        entry.first = 1
    end
    local final = encounterID and Chronicle.finalBosses[encounterID]
    if final then
        entry.instance, entry.map = Zone(), InstanceMap()
    end
    WithGroup(entry)
    if type(final) ~= "number" then
        Chronicle.Add("boss", entry)
        return
    end
    -- `first` knows only kills since Famulus runs; the server's count knows them all, so one
    -- kill is a true first clear (`firstEver`).
    -- shortcut: one read KILLS_DELAY after the kill; should the server count it later still, a
    -- second clear passes for the first. Check in game (issue #146).
    self:After(KILLS_DELAY, function()
        local kills = Chronicle.BossKills(final)
        if kills and kills <= 1 then
            entry.firstEver = 1
        elseif kills then
            entry.first = nil -- killed before Famulus ran: no first for the live feed, here or at friends'
        end
        Chronicle.Add("boss", entry)
    end)
end

-- "party" or "raid" inside a dungeon or a raid, else nil.
local function Instance()
    if not IsInInstance then
        return nil
    end
    local inside, kind = IsInInstance()
    if ns.IsSecret(inside) or not inside or not ns.ChatService.IsPlainText(kind) then
        return nil
    end
    return (kind == "party" or kind == "raid") and kind or nil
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
    Chronicle.Add("mount", {
        mount = mountID,
        name = ns.ChatService.IsPlainText(name) and name or nil,
        icon = not ns.IsSecret(icon) and type(icon) == "number" and icon or nil,
        level = UnitLevel("player"),
        zone = Zone(),
    })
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
    Chronicle.Add("pvpRank", { rank = rank, name = RankTitle(rank) })
end

-- The Forever client shows achievements as "Legacy challenges".
function journey:ACHIEVEMENT_EARNED(_, achievementID, alreadyEarned)
    if alreadyEarned then
        return
    end
    local _, name, _, _, _, _, _, _, _, icon = GetAchievementInfo(achievementID)
    icon = not ns.IsSecret(icon) and type(icon) == "number" and icon or nil
    Chronicle.Add("achievement", { id = achievementID, name = name, icon = icon })
end

-- A zone is an arrival once per character: the first time it is entered on
-- the ground. Zones passed on a flight path are neither written down nor
-- marked as seen. A dungeon or a raid is such a zone too; the first time in
-- one is an event of its own, with who came along.
function journey:ZONE_CHANGED_NEW_AREA()
    if UnitOnTaxi and UnitOnTaxi("player") then
        return
    end
    self:MilestonesSoon() -- a flight or the hearthstone brought the character here
    if not explored then
        explored = KnowExplored()
    end
    local zone = Zone()
    if zone and Chronicle.SeeZone(zone, ns.ZoneKey()) then
        if Instance() then
            -- shortcut: only a kill of the last boss proves an earlier visit; a run that
            -- never reached it still comes as the first time once.
            if not Chronicle.BeenInside(InstanceMap()) then
                Chronicle.Add("instance", WithGroup({ instance = zone, map = InstanceMap(), level = UnitLevel("player") }))
            end
        else
            Chronicle.Add("zone", { zone = zone, level = UnitLevel("player") })
        end
    end
end

-- The end of a flight brings no change of zone with it, so the landing
-- place is looked at here. (The event also follows a stun or a fear; then
-- the zone is long known and nothing happens.)
function journey:PLAYER_CONTROL_GAINED()
    self:After(LANDING, self.ZONE_CHANGED_NEW_AREA)
end
