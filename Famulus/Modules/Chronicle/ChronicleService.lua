-- ChronicleService: the story of the player's characters and of their
-- friends, one entry per event worth remembering.
--
-- The features of the category record events here; the window reads them.
-- Like the alias list this is account-wide data, not a setting: it lives in
-- FamulusDB.chronicle, outside the profiles. Entries hold a kind and its
-- values, never finished text, so the chronicle follows a change of language.
--
--   FamulusDB.chronicle = {
--       entries = { { t = <time>, k = "<kind>", c = "<own character>", ... }, ... },
--       -- an own boss defeated in a group also has `with` (names in a
--       -- party) or `others` (how many in a raid); neither is shared
--       friends = { ["<guid>"] = <last known level>, ... },
--       links = { ["<name key>"] = { name = ..., t = <time> }, ... },
--       classes = { ["<name>"] = "<class file>", ... },  -- of the people in the entries
--       given = { ["<own character>"] = { ["<reaction>"] = n, ... }, ... },
--       -- friends' entries each own character reacts to so (the hall of fame)
--   }
--   FamulusCharDB.zones = { ["<zone name>" or "<ns.ZoneKey>"] = true, ... }   -- seen by this character
--   FamulusCharDB.skills = { [<skill line>] = <last known rank>, ... }
--   FamulusCharDB.abilities = { ["<ability id>"] = true, ... }   -- learned by this character
--   FamulusCharDB.items = { [<item ID>] = true, ... }            -- owned once by this character
--   FamulusCharDB.bosses = { [<encounter ID>] = true, ... }      -- defeated by this character
--   FamulusCharDB.milestones = { ["<milestone id>"] = <highest mark passed>, ... }
--   FamulusCharDB.counts = { bank = <copper deposited in the guild bank> }
--
-- An entry about a friend carries `who` (their character name) instead
-- of `c`, and `via` (who passed it on) when it did not come from them.
-- Reactions (see REACTIONS): on a friend's entry the player's own is
-- `mine` (given by the character `mineBy`, for its counts), and `told`
-- what the friend was last told of it; on an own entry
-- `r` = { ["<character name>"] = "<reaction>" } holds those received, and
-- `heard` = { ["<character name>"] = true } whose were announced (the live
-- feed shows a person's reaction to an entry once, not again when changed).
-- Nothing is sent from here; Modules/Chronicle/Sharing.lua does that.

local _, ns = ...
local TextService = ns.ChronicleTextService

local ChronicleService = {
    Text = TextService.Text,
    TextRun = TextService.TextRun,
    Friend = TextService.Friend,
    Label = TextService.Label,
    AbilityName = TextService.AbilityName,
    ItemName = TextService.ItemName,
    Party = TextService.Party,
}
ns.ChronicleService = ChronicleService

local IsPlainText = ns.ChatService.IsPlainText

-- What a character did that the game keeps no statistic of, for the hall
-- of fame; friends hear the playing character's with the stats.
local function Add(counts, key, change)
    counts[key] = math.max(0, (tonumber(counts[key]) or 0) + change)
end

-- The guild bank's copper is the playing character's (FamulusCharDB.counts).
local function AddToCount(key, change)
    if type(FamulusCharDB) ~= "table" then
        return
    end
    if type(FamulusCharDB.counts) ~= "table" then
        FamulusCharDB.counts = {}
    end
    Add(FamulusCharDB.counts, key, change)
end

-- Reactions given are counted in the chronicle by who gave them: it is the
-- account's, so an alt taking back a reaction takes it from its giver.
local function AddGiven(chronicle, who, reaction, change)
    if not IsPlainText(who) or type(reaction) ~= "string" then
        return
    end
    if type(chronicle.given) ~= "table" then
        chronicle.given = {}
    end
    if type(chronicle.given[who]) ~= "table" then
        chronicle.given[who] = {}
    end
    Add(chronicle.given[who], reaction, change)
end

local MAX_ENTRIES = 2000
local MAX_OTHERS = 1000 -- of them, news of others
local CLOCK_SLACK = 300 -- seconds a friend's clock may run ahead of ours

-- Seconds for which an entry counts as fresh: the live feed announces only
-- such (older news was caught up on or passed on), and sharing takes only a
-- few of them at once from one sender.
ChronicleService.FRESH = 120

-- Seconds for which a direct answer vouches for a friend (links, see
-- Link): sharing takes passed-on news only about someone vouched for, and
-- older links are dropped when the saved data loads.
ChronicleService.LINK_AGE = 30 * 86400

local character -- "First Last" of the character that is playing
local characterClass -- its class as the game names it in code ("MAGE")

-- The abilities, items, last bosses and milestones the chronicle knows are
-- data: Modules/Chronicle/Data/ (Abilities.lua, Items.lua, FinalBosses.lua,
-- Milestones.lua).
function ChronicleService.Milestone(id)
    for _, milestone in ipairs(ChronicleService.milestones) do
        if milestone.id == id then
            return milestone
        end
    end
    return nil
end

function ChronicleService.Item(itemID)
    for _, item in ipairs(ChronicleService.items) do
        if item.item == itemID then
            return item
        end
    end
    return nil
end

function ChronicleService.Ability(id)
    for _, ability in ipairs(ChronicleService.abilities) do
        if ability.id == id then
            return ability
        end
    end
    return nil
end

-- The ability one of whose spells this is, or nil.
function ChronicleService.AbilityBySpell(spell)
    for _, ability in ipairs(ChronicleService.abilities) do
        if ability.spell == spell then
            return ability
        end
        for _, other in ipairs(ability.also or {}) do
            if other == spell then
                return ability
            end
        end
    end
    return nil
end

local function Store(create)
    local global = ns.global
    if not global then
        return nil
    end
    local chronicle = global.chronicle
    if type(chronicle) ~= "table" then
        if not create then
            return nil
        end
        chronicle = {}
        global.chronicle = chronicle
    end
    if type(chronicle.entries) ~= "table" then
        chronicle.entries = {}
    end
    if type(chronicle.friends) ~= "table" then
        chronicle.friends = {}
    end
    return chronicle
end

-- Keeps at most MAX_ENTRIES, of them at most MAX_OTHERS of others, dropping
-- the oldest: in a big guild the news of others would otherwise push the
-- player's own journey out within days.
local function Trim(entries)
    local others = 0
    for _, entry in ipairs(entries) do
        if entry.who then
            others = others + 1
        end
    end
    while #entries > MAX_ENTRIES or others > MAX_OTHERS do
        local oldest = 1
        if others > MAX_OTHERS then
            while not entries[oldest].who do
                oldest = oldest + 1
            end
        end
        if entries[oldest].who then
            others = others - 1
        end
        table.remove(entries, oldest)
    end
end

-- An entry that is there already arrived again; for Add, which returns what
-- this does. If it was passed on before (`via`) and now comes from the
-- friend themselves, it counts as theirs from here on: the mark for their
-- next hello moves with it (NewestFrom), and it is not sent again each time.
local function ToldAgain(old, entry)
    if old.via and not entry.via then
        old.via = nil
    end
    return false
end

-- Writes an event of a known kind. Secret values and empty strings are dropped.
-- An entry with `who` tells of a friend.
-- Returns true if it was written, false if it is known already or its time
-- cannot be (see below).
function ChronicleService.Add(kind, entry)
    if not TextService.IsKind(kind) then
        return
    end
    local chronicle = Store(true)
    if not chronicle then
        return
    end
    entry = entry or {}
    for key, value in pairs(entry) do
        if ns.IsSecret(value) or value == "" then
            entry[key] = nil
        end
    end
    entry.k = kind
    -- An entry a friend sent brings its own time and keeps it, however old:
    -- by it the same entry is known when it arrives again, and old news is
    -- not told as new. One from the future is not taken; it comes again with
    -- a later hello, once its time has come. Filed under "now" instead, it
    -- would be written anew with every hello.
    local now = time()
    local when = now
    if entry.t ~= nil then
        when = tonumber(entry.t)
        if not when or when ~= when or when <= 0 or when > now + CLOCK_SLACK then
            return false
        end
    end
    entry.t = when
    if not entry.who then
        entry.c = character
        -- The class of the character beside its events in the book.
        if character and characterClass then
            ChronicleService.Class(character, characterClass)
        end
    end

    -- A friend's level-up can be told twice: by the friend ("level") and by
    -- the friends list ("friendLevel"), at different times. One person
    -- reaches a level once. The friend's own account stays: it has the time
    -- it happened and can be reacted to.
    local entries = chronicle.entries
    local replaced = false
    if entry.who and entry.level ~= nil and (kind == "level" or kind == "friendLevel") then
        for i = #entries, 1, -1 do
            local old = entries[i]
            if old.who == entry.who and old.level == entry.level and (old.k == "level" or old.k == "friendLevel") then
                if kind == "friendLevel" then
                    return false
                elseif old.k == "level" then
                    return ToldAgain(old, entry)
                end
                table.remove(entries, i)
                replaced = true
            end
        end
    end

    -- Entries stay sorted by time; one that arrives late finds its place.
    local index = #entries + 1
    while index > 1 and entries[index - 1].t > when do
        index = index - 1
    end
    -- The same event may arrive twice (live and again when catching up).
    for i = index - 1, 1, -1 do
        local old = entries[i]
        if old.t < when then
            break
        end
        if old.k == kind and old.who == entry.who and old.c == entry.c and old.skill == entry.skill
            and old.rank == entry.rank and old.ability == entry.ability
            and old.item == entry.item and old.milestone == entry.milestone then
            return ToldAgain(old, entry)
        end
    end
    table.insert(entries, index, entry)
    Trim(entries)
    -- What took the place of a level seen on the friends list is no news:
    -- the live feed, which listens for the entry, showed that one.
    ns:Fire("CHRONICLE_CHANGED", not replaced and entry or nil)
    return true
end

-- The player's own entries newer than `since`, oldest first: the oldest
-- `limit`, and the rest of the last one's second. For friends who catch
-- up on what they missed: a call with the last one's time continues where
-- this one stopped, so nothing is skipped.
function ChronicleService.OwnSince(since, limit)
    local entries, found = ChronicleService.Entries(), {}
    local first = #entries + 1
    while first > 1 and entries[first - 1].t > since do
        first = first - 1
    end
    for i = first, #entries do
        local entry = entries[i]
        if #found >= limit and entry.t > found[#found].t then
            break
        end
        if entry.who == nil and entry.c == character and not entry.demo then
            found[#found + 1] = entry
        end
    end
    return found
end

-- Time of the playing character's own entry just before this one, in the
-- order of OwnSince, or 0 if it is the first. Sharing sends it along: a
-- friend who has nothing that new knows that something got lost.
function ChronicleService.OwnBefore(entry)
    local entries = ChronicleService.Entries()
    local found = false
    for i = #entries, 1, -1 do
        local each = entries[i]
        if found and each.who == nil and each.c == character and not each.demo then
            return each.t
        end
        found = found or each == entry
    end
    return 0
end

-- Time of the newest entry a friend told, or 0. Entries another
-- friend passed on (`via`) count only with withRelayed: the relay may
-- have missed some, so they must not move the mark the friend answers to.
-- A level seen on the friends list never counts: its time is this client's,
-- and the mark would pass over what the friend did before it.
function ChronicleService.NewestFrom(who, withRelayed)
    local entries = ChronicleService.Entries()
    for i = #entries, 1, -1 do
        local entry = entries[i]
        if entry.who == who and entry.k ~= "friendLevel" and (withRelayed or not entry.via) then
            return entry.t
        end
    end
    return 0
end

-- Friends whose addon answered this one directly, by name key:
-- { name = <character name>, t = <time> }. Such an answer comes only from
-- someone who has the player on their friends list or shares their guild.
-- Pass a name to record a contact now.
function ChronicleService.Link(key, name)
    local chronicle = Store(name ~= nil)
    if not chronicle then
        return nil
    end
    if type(chronicle.links) ~= "table" then
        if not name then
            return nil
        end
        chronicle.links = {}
    end
    if name then
        chronicle.links[key] = { name = name, t = time() }
    end
    return chronicle.links[key]
end

-- What a friend told about themselves: { t = <time>, level = ..., numbers =
-- { [<statistic id>] = <number> } }, by character name. Pass them to
-- store them.
function ChronicleService.Stats(who, stats)
    local chronicle = Store(stats ~= nil)
    if not chronicle or not IsPlainText(who) then
        return nil
    end
    if type(chronicle.stats) ~= "table" then
        if not stats then
            return nil
        end
        chronicle.stats = {}
    end
    if stats then
        stats.t = time()
        chronicle.stats[who] = stats
        ns:Fire("CHRONICLE_CHANGED")
    end
    return chronicle.stats[who]
end

-- Names of all friends with stats, sorted.
function ChronicleService.StatsNames()
    local chronicle = Store()
    local names = {}
    if chronicle and type(chronicle.stats) == "table" then
        for who, stats in pairs(chronicle.stats) do
            if type(who) == "string" and type(stats) == "table" then
                names[#names + 1] = who
            end
        end
        table.sort(names)
    end
    return names
end

---------------------------------------------------------------------------
-- Reactions: a friend celebrates an event of the player's, or mourns a
-- death with them. Each kind has a set to choose from (pictures in
-- UI.media), the first its default; a kind without one cannot be reacted
-- to, such as arriving in a zone, which happens all the time. The player
-- gives the default with a click on a friend's card, another from the
-- bar that holding the button or a right-click opens; Sharing.lua tells the
-- friend while both are online, else at their next hello. A death gets
-- no cheering or applause, only comfort and courage.
---------------------------------------------------------------------------

ChronicleService.REACTION_SETS = {
    level = { "cheer", "clap", "strong" },
    achievement = { "cheer", "clap", "fire" },
    ability = { "cheer", "clap", "fire" },
    item = { "cheer", "clap", "fire" },
    mount = { "cheer", "clap", "fire" },
    boss = { "strong", "cheer", "clap", "fire" },
    instance = { "cheer", "strong", "fire" },
    pvpRank = { "cheer", "strong", "fire" },
    death = { "sad", "strong", "heart" },
    skill = { "clap", "cheer" },
    profession = { "clap", "cheer" },
    joined = { "cheer", "heart", "clap" },
    milestone = { "clap", "cheer", "heart" },
}

-- Each kind's default: the first of its set.
ChronicleService.REACTIONS = {}
for kind, set in pairs(ChronicleService.REACTION_SETS) do
    ChronicleService.REACTIONS[kind] = set[1]
end

-- Kinds where the player can offer help instead of reacting: the reaction
-- "help", given by a button of its own on the live feed's card, never from
-- the bar. One or the other, as the entry keeps one reaction. Older versions
-- take it as the kind's default.
ChronicleService.HELP = { death = true }

-- What tells two entries of one kind in one second apart, as for the same
-- event twice in Add: field -> "n" (number) or "s" (text).
ChronicleService.MARKS = { skill = "n", rank = "n", ability = "s", item = "n", milestone = "s" }

-- Whether reactions are given and shown: sharing is on, and so is its
-- option (Modules/Chronicle/Sharing.lua). The book and the live feed ask.
function ChronicleService.ReactionsOn()
    local sharing = ns.features.sharing
    return sharing ~= nil and sharing.enabled and sharing:Get("reactions") == true
end

-- Whether a reaction is one this version knows; with `kind`, one of that
-- kind's set.
function ChronicleService.IsReaction(reaction, kind)
    if reaction == "help" then
        return ChronicleService.HELP[kind] == true
    end
    local sets = ChronicleService.REACTION_SETS
    if kind ~= nil then
        sets = { sets[kind] or {} }
    end
    for _, set in pairs(sets) do
        for _, known in ipairs(set) do
            if known == reaction then
                return true
            end
        end
    end
    return false
end

-- The reactions a friend's entry can get to choose from, the default
-- first, or nil (see Reaction).
function ChronicleService.ReactionChoices(entry)
    if not ChronicleService.Reaction(entry) then
        return nil
    end
    return ChronicleService.REACTION_SETS[entry.k]
end

-- The reaction a friend's entry can get, or nil. The player's own
-- entries get none from the player, and neither does a level seen on the
-- friends list: its time is this client's, the friend's own entry has another.
function ChronicleService.Reaction(entry)
    if type(entry) ~= "table" or not entry.who then
        return nil
    end
    return ChronicleService.REACTIONS[entry.k]
end

-- Whether the player can offer help to a friend's entry (see HELP): not
-- to a death inside an instance (`inside`: dungeon, raid, battleground,
-- arena), where the group or the match is there. An older version's death
-- does not say, and gets the offer.
function ChronicleService.CanHelp(entry)
    return ChronicleService.Reaction(entry) ~= nil and ChronicleService.HELP[entry.k] == true and not entry.inside
end

-- Gives or takes back the player's reaction to a friend's entry: `on`
-- is a reaction of the kind's set, true for its default, or false or nil
-- to take it back. Another than the one given replaces it.
function ChronicleService.React(entry, on)
    local default = ChronicleService.Reaction(entry)
    if not default then
        return
    end
    local reaction = nil
    if on == true then
        reaction = default
    elseif on then
        if not ChronicleService.IsReaction(on, entry.k) then
            return
        end
        reaction = on
    end
    if entry.mine == reaction then
        return
    end
    local chronicle = not entry.demo and Store(true)
    if chronicle then
        AddGiven(chronicle, entry.mineBy, entry.mine, -1)
        AddGiven(chronicle, character, reaction, 1)
    end
    entry.mine = reaction
    entry.mineBy = reaction and character or nil
    ns:Fire("CHRONICLE_CHANGED")
    ns:Fire("CHRONICLE_REACTED", entry)
end

-- Whether the friend has yet to be told the player's reaction as it is
-- now. Sample entries never are.
function ChronicleService.ReactionUntold(entry)
    return (entry.mine or "") ~= (entry.told or "") and not entry.demo
end

-- The friend was told `reaction` (nil: that there is none).
function ChronicleService.ReactionTold(entry, reaction)
    entry.told = reaction
end

-- A friend's reaction (nil: taken back) to one of the playing character's
-- entries: the one of `kind` at `when`, told apart by `marks` (see MARKS).
-- Returns the entry, or nil if there is none such.
function ChronicleService.Receive(when, kind, marks, who, reaction)
    if type(when) ~= "number" or not IsPlainText(who) then
        return nil
    end
    local entries = ChronicleService.Entries()
    for i = #entries, 1, -1 do
        local entry = entries[i]
        if entry.t < when then
            break
        end
        local same = entry.t == when and entry.k == kind and entry.who == nil and entry.c == character and not entry.demo
        for field in pairs(ChronicleService.MARKS) do
            if same and marks[field] ~= nil and marks[field] ~= entry[field] then
                same = false
            end
        end
        if same then
            local received = type(entry.r) == "table" and entry.r or {}
            local before = received[who]
            received[who] = reaction
            entry.r = next(received) and received or nil
            if before ~= reaction then
                ns:Fire("CHRONICLE_CHANGED")
                -- News once per person and entry: a reaction changed, or
                -- taken back and given again, is not announced again.
                local heard = type(entry.heard) == "table" and entry.heard or {}
                if reaction and not heard[who] then
                    heard[who] = true
                    entry.heard = heard
                    ns:Fire("CHRONICLE_REACTION", entry, who, reaction)
                end
            end
            return entry
        end
    end
    return nil
end

-- Who reacted to an own entry, by name, sorted.
function ChronicleService.Reactions(entry)
    local names = {}
    if type(entry.r) == "table" then
        for who, reaction in pairs(entry.r) do
            if type(who) == "string" and type(reaction) == "string" then
                names[#names + 1] = who
            end
        end
        table.sort(names)
    end
    return names
end

-- The reactions received to own entries, each person once (their newest,
-- the entries newest first): { { reaction = "cheer", names = { ... } }, ... },
-- the most given first, a tie in the order of the first entry's kind's set.
-- A reaction this version does not know counts as the entry's kind's default.
function ChronicleService.ReactionGroups(entries)
    local seen, groups, byReaction = {}, {}, {}
    local set = entries[1] and ChronicleService.REACTION_SETS[entries[1].k] or {}
    for _, entry in ipairs(entries) do
        for _, who in ipairs(ChronicleService.Reactions(entry)) do
            if not seen[who] then
                seen[who] = true
                local reaction = entry.r[who]
                if not ChronicleService.IsReaction(reaction, entry.k) then
                    reaction = ChronicleService.REACTIONS[entry.k] or reaction
                end
                local group = byReaction[reaction]
                if not group then
                    group = { reaction = reaction, names = {} }
                    byReaction[reaction] = group
                    groups[#groups + 1] = group
                end
                group.names[#group.names + 1] = who
            end
        end
    end
    local order = {}
    for index, reaction in ipairs(set) do
        order[reaction] = index
    end
    table.sort(groups, function(a, b)
        if #a.names ~= #b.names then
            return #a.names > #b.names
        end
        local oa, ob = order[a.reaction] or 99, order[b.reaction] or 99
        if oa ~= ob then
            return oa < ob
        end
        return a.reaction < b.reaction
    end)
    for _, group in ipairs(groups) do
        table.sort(group.names)
    end
    return groups
end

-- The friends the chronicle knows: whoever has an entry or stats, the
-- one heard of most recently first. Each { who = <character name>, last =
-- <newest entry, or nil>, level = <highest level known, or nil>, stats =
-- <stats, or nil> }.
function ChronicleService.Friends()
    local entries, found, list = ChronicleService.Entries(), {}, {}
    for i = #entries, 1, -1 do
        local entry = entries[i]
        local who = entry.who
        if type(who) == "string" then
            local friend = found[who]
            if not friend then
                friend = { who = who, last = entry }
                found[who] = friend
                list[#list + 1] = friend
            end
            if not friend.level and (entry.k == "level" or entry.k == "friendLevel") then
                friend.level = tonumber(entry.level)
            end
        end
    end
    for _, who in ipairs(ChronicleService.StatsNames()) do
        local friend = found[who]
        if not friend then
            friend = { who = who }
            found[who] = friend
            list[#list + 1] = friend
        end
        friend.stats = ChronicleService.Stats(who)
        local level = tonumber(friend.stats.level)
        if level and level > (friend.level or 0) then
            friend.level = level
        end
    end
    return list
end

-- The character's own statistics that friends see in their stats, by the
-- game's IDs: deaths, creatures killed, quests completed, dungeons entered.
-- Sharing sends them, the window shows them; a label is c_stat_<id>.
ChronicleService.STATISTICS = { 60, 107, 98, 932 }

-- The statistics category "Boss Kills": one kill count per last boss of a
-- dungeon (ChronicleService.finalBosses names their IDs).
ChronicleService.BOSS_KILLS = 14821

-- How often the character has defeated a boss, as the server counts it (kills
-- from before Famulus included), or nil when the client does not tell.
-- Forever reads a statistic by category and position, as Sharing.lua does.
function ChronicleService.BossKills(statistic)
    if not (GetCategoryNumAchievements and GetStatistic) then
        return nil
    end
    local category = ChronicleService.BOSS_KILLS
    for index = 1, GetCategoryNumAchievements(category) or 0 do
        local quantity, _, id = GetStatistic(category, index)
        if not ns.IsSecret(id) and id == statistic then
            if ns.IsSecret(quantity) then
                return nil
            end
            return ChronicleService.StatisticValue(tostring(quantity)) or 0 -- "--" for none
        end
    end
    return nil
end

-- True when the server counts a kill of the last boss of the instance with
-- this map ID (ChronicleService.instanceKills): the character was inside
-- before, whether Famulus ran then or not.
function ChronicleService.BeenInside(map)
    for _, statistic in ipairs(map and ChronicleService.instanceKills[map] or {}) do
        local kills = ChronicleService.BossKills(statistic)
        if kills and kills > 0 then
            return true
        end
    end
    return false
end

-- The game's statistics of the playing character as it prints them ("1,234",
-- "--", money with coin icons): { [id] = text } for the IDs in wanted
-- ({ [id] = true }). The client lists them by category only, so this walks
-- them all.
function ChronicleService.Statistics(wanted)
    local texts = {}
    if not (GetStatisticsCategoryList and GetCategoryNumAchievements and GetStatistic) then
        return texts
    end
    for _, category in ipairs(GetStatisticsCategoryList() or {}) do
        for index = 1, GetCategoryNumAchievements(category) or 0 do
            local quantity, _, id = GetStatistic(category, index)
            if not ns.IsSecret(id) and wanted[id] and not ns.IsSecret(quantity) and quantity ~= nil then
                texts[id] = tostring(quantity)
            end
        end
    end
    return texts
end

-- A statistic's text as a number, or nil ("--"). Money is written with the
-- client's coin letters ("13G 39S 58K" in German, seen in game 2026-11-29)
-- and comes back in copper; a letter that is no coin gives nil.
function ChronicleService.StatisticValue(text)
    if type(text) ~= "string" then
        return nil
    end
    if not string.find(text, "%d%s*[^%d%s%.,]") then
        return tonumber((string.gsub(text, "[^%d]", ""))) -- "1,234", "1.234"
    end
    local coins = {
        [ns.Lower(GOLD_AMOUNT_SYMBOL or "g")] = 10000,
        [ns.Lower(SILVER_AMOUNT_SYMBOL or "s")] = 100,
        [ns.Lower(COPPER_AMOUNT_SYMBOL or "c")] = 1,
    }
    local copper = 0
    for amount, coin in string.gmatch(text, "(%d[%d%.,]*)%s*([^%d%s%.,]+)") do
        local worth = coins[ns.Lower(coin)]
        if not worth then
            return nil
        end
        copper = copper + tonumber((string.gsub(amount, "[^%d]", ""))) * worth
    end
    return copper
end

-- The playing character's counts: { bank = <copper>, ["<reaction>"] = n },
-- the reactions it gave from the chronicle.
function ChronicleService.Counts()
    local counts = {}
    if type(FamulusCharDB) == "table" and type(FamulusCharDB.counts) == "table" then
        counts.bank = FamulusCharDB.counts.bank
    end
    local chronicle = Store()
    local given = chronicle and type(chronicle.given) == "table" and character and chronicle.given[character]
    if type(given) == "table" then
        for reaction, n in pairs(given) do
            counts[reaction] = n
        end
    end
    return counts
end

-- How often each friend gave `reaction` to the player's own entries, by name.
local function ReceivedFrom(reaction)
    local from = {}
    for _, entry in ipairs(ChronicleService.Entries()) do
        if entry.who == nil and type(entry.r) == "table" and not entry.demo then
            for who, given in pairs(entry.r) do
                if given == reaction then
                    from[who] = (from[who] or 0) + 1
                end
            end
        end
    end
    return from
end

-- The character deposited copper in the guild bank (Modules/Chronicle/OwnJourney.lua saw it leave).
function ChronicleService.Deposited(copper)
    if type(copper) == "number" and copper > 0 then
        AddToCount("bank", copper)
        ns:Fire("CHRONICLE_CHANGED")
    end
end

-- The playing character's number in a category of the hall of fame
-- (ChronicleService.rankings), or nil when the client does not tell.
function ChronicleService.OwnRank(category)
    if category.stat then
        local text = ChronicleService.Statistics({ [category.stat] = true })[category.stat]
        return ChronicleService.StatisticValue(text)
    end
    return tonumber(ChronicleService.Counts()[category.count]) or 0
end

-- The places of a category of the hall of fame: the playing character and
-- every friend with a number above 0 in it, highest first, by name within
-- the same number, which shares a place ("2, 2, 4"). Each
-- { who = <name>, value = <number or nil>, place = <number or nil>, own = <true or nil> };
-- the own one is always there, without a number last and without a place.
function ChronicleService.Ranking(category)
    local key = category.stat or category.count
    local values = {}
    for _, who in ipairs(ChronicleService.StatsNames()) do
        local numbers = ChronicleService.Stats(who).numbers
        values[who] = type(numbers) == "table" and tonumber(numbers[key]) or nil
    end
    -- A reaction a friend gave everyone counts where they tell it (their
    -- stats, since the hall of fame); what they gave the player's own entries
    -- is part of it, so the larger is nearer the truth, and it counts
    -- before they tell anything.
    if category.reaction then
        for who, n in pairs(ReceivedFrom(category.count)) do
            values[who] = math.max(values[who] or 0, n)
        end
    end
    local own = {}
    for _, name in ipairs(ChronicleService.Characters()) do
        own[name] = true
    end
    local list = {}
    for who, value in pairs(values) do
        if value > 0 and not own[who] and who ~= character then
            list[#list + 1] = { who = who, value = value }
        end
    end
    list[#list + 1] = { who = character, value = ChronicleService.OwnRank(category), own = true }
    table.sort(list, function(a, b)
        if (a.value or -1) ~= (b.value or -1) then
            return (a.value or -1) > (b.value or -1)
        end
        return tostring(a.who) < tostring(b.who)
    end)
    for index, place in ipairs(list) do
        local before = list[index - 1]
        if place.value then
            place.place = before and before.value == place.value and before.place or index
        end
    end
    return list
end

-- The places the window shows of a ranking: the first RANKING_SHOWN; the
-- player further down takes the last of them, so they always find themselves.
local RANKING_SHOWN = 6

function ChronicleService.RankingShown(list)
    local shown, ownShown = {}, false
    for index = 1, math.min(#list, RANKING_SHOWN) do
        shown[index] = list[index]
        ownShown = ownShown or list[index].own == true
    end
    if not ownShown then
        for _, place in ipairs(list) do
            if place.own then
                shown[RANKING_SHOWN] = place
            end
        end
    end
    return shown
end

-- Notes the highest mark a milestone has passed for this character. True if
-- that is news: the milestone was known with a lower mark. The first look
-- only takes note, so what was passed before the chronicle is no news.
function ChronicleService.PassMilestone(id, mark)
    if type(FamulusCharDB) ~= "table" or type(id) ~= "string" or type(mark) ~= "number" then
        return false
    end
    if type(FamulusCharDB.milestones) ~= "table" then
        FamulusCharDB.milestones = {}
    end
    local before = FamulusCharDB.milestones[id]
    if before ~= nil and mark <= before then
        return false
    end
    FamulusCharDB.milestones[id] = mark
    return before ~= nil
end

function ChronicleService.Character()
    return character
end

-- The name a friend's entries carry, for a character name in any
-- spelling ("First Last", "First-Last"), or nil if the chronicle has no
-- entry of theirs. The fellows link a person to their events.
function ChronicleService.Who(name)
    local Key = ns.SocialService.Key
    local key = IsPlainText(name) and Key(name)
    if not key then
        return nil
    end
    local entries = ChronicleService.Entries()
    for i = #entries, 1, -1 do
        local who = entries[i].who
        if type(who) == "string" and (who == name or Key(who) == key) then
            return who
        end
    end
    return nil
end

-- The entries, oldest first. The array is shared; callers must not change it.
function ChronicleService.Entries()
    local chronicle = Store()
    return chronicle and chronicle.entries or {}
end

local ClassFile = ns.SocialService.ClassFile

-- The class of a friend or of one of the player's characters, by the
-- name their entries carry: as the game names it in code ("MAGE"), or nil
-- while it is not known. Pass a class to remember it. Friends tell it
-- along with their stats (Sharing.lua), the friends list along with a
-- friend's level-up (Friends.lua), and the window takes it from the
-- guild roster and the friends list when it shows the chronicle
-- (LearnClasses).
function ChronicleService.Class(who, classFile)
    classFile = ClassFile(classFile)
    local chronicle = Store(classFile ~= nil)
    if not chronicle or not IsPlainText(who) then
        return nil
    end
    if type(chronicle.classes) ~= "table" then
        if not classFile then
            return nil
        end
        chronicle.classes = {}
    end
    if classFile then
        chronicle.classes[who] = classFile
    end
    return ClassFile(chronicle.classes[who])
end

-- Remembers the class of the character that is playing, for its entries.
local function RememberOwnClass()
    if character and characterClass then
        ChronicleService.Class(character, characterClass)
    end
end

-- Classes are kept only for the people the chronicle still tells of.
local function PruneClasses(chronicle)
    if type(chronicle.classes) ~= "table" then
        return
    end
    local known = {}
    for _, entry in ipairs(chronicle.entries) do
        known[entry.who or entry.c or false] = true
    end
    if type(chronicle.stats) == "table" then
        for who in pairs(chronicle.stats) do
            known[who] = true
        end
    end
    for who, classFile in pairs(chronicle.classes) do
        if not known[who] or not ClassFile(classFile) then
            chronicle.classes[who] = nil
        end
    end
end

-- True for the player's own characters, false for a friend's event.
function ChronicleService.IsOwn(entry)
    return entry.who == nil
end

-- The player's own characters with entries: the one playing first, the
-- others by their latest entry. My journey offers them to choose from.
function ChronicleService.Characters()
    local list, seen = {}, {}
    local playing = ChronicleService.Character()
    if playing then
        list[1], seen[playing] = playing, true
    end
    local entries = ChronicleService.Entries()
    for i = #entries, 1, -1 do
        local c = entries[i].who == nil and entries[i].c
        if c and not seen[c] then
            list[#list + 1], seen[c] = c, true
        end
    end
    return list
end

-- The character an own entry belongs to, if it is not the one playing.
function ChronicleService.OtherCharacter(entry)
    if entry.c and entry.c ~= character then
        return entry.c
    end
    return nil
end

-- Last known level of a friend (by GUID); pass a level to remember it.
function ChronicleService.FriendLevel(guid, level)
    local chronicle = Store(level ~= nil)
    if not chronicle or not IsPlainText(guid) then
        return nil
    end
    if level then
        chronicle.friends[guid] = level
    end
    return chronicle.friends[guid]
end

-- The zones and instances the chronicle's entries of the playing character
-- name: where it was before its saved data was lost. Features enable before
-- LOGIN sets `character`, so the name is read here too.
local function PlacesBefore()
    local me = character or ns.SocialService.FullName(UnitName("player"))
    local seen = {}
    for _, entry in ipairs(ChronicleService.Entries()) do
        if me and entry.c == me and not entry.demo then
            if IsPlainText(entry.zone) then
                seen[entry.zone] = true
            end
            if IsPlainText(entry.instance) then
                seen[entry.instance] = true
            end
            if type(entry.map) == "number" then
                seen[ns.PlaceKey(entry.map, true)] = true
            end
        end
    end
    return seen
end

-- The places this character has seen, by name and by key (ns.PlaceKey); the
-- first call takes the places of its entries in the chronicle as seen.
local function Zones()
    if type(FamulusCharDB.zones) ~= "table" then
        FamulusCharDB.zones = PlacesBefore()
    end
    return FamulusCharDB.zones
end

-- True if this character has seen a zone of this name.
function ChronicleService.ZoneSeen(zone)
    return IsPlainText(zone) and type(FamulusCharDB) == "table" and Zones()[zone] == true
end

-- Marks a zone as seen by this character by its name and its key (ns.ZoneKey,
-- the same in every language); true if neither was known.
function ChronicleService.SeeZone(zone, key)
    if not IsPlainText(zone) or type(FamulusCharDB) ~= "table" then
        return false
    end
    local zones = Zones()
    local known = zones[zone] or (key and zones[key])
    zones[zone] = true
    if key then
        zones[key] = true
    end
    return not known
end

-- The professions of the character that is playing, as the client lists
-- them: { name = <or nil>, icon = <file ID or nil>, rank, max = <or nil>,
-- skill = <skill line> }. OwnJourney looks for milestones in them; the
-- window shows them.
local function Indices(...)
    local list = {}
    for i = 1, select("#", ...) do
        local index = select(i, ...)
        if index then
            list[#list + 1] = index
        end
    end
    return list
end

function ChronicleService.Professions()
    local list = {}
    if not (GetProfessions and GetProfessionInfo) then
        return list
    end
    for _, index in ipairs(Indices(GetProfessions())) do
        local name, icon, rank, max, _, _, skillLine = GetProfessionInfo(index)
        if not ns.IsSecret(rank) and type(rank) == "number" and type(skillLine) == "number" then
            list[#list + 1] = {
                name = IsPlainText(name) and name or nil,
                icon = not ns.IsSecret(icon) and type(icon) == "number" and icon or nil,
                rank = rank,
                max = not ns.IsSecret(max) and type(max) == "number" and max > 0 and max or nil,
                skill = skillLine,
            }
        end
    end
    return list
end

-- Remembers the rank of one of this character's professions; returns the
-- rank known before, or nil if the profession is new here.
function ChronicleService.SeeSkill(skillLine, rank)
    if type(FamulusCharDB) ~= "table" or type(skillLine) ~= "number" or type(rank) ~= "number" then
        return nil
    end
    if type(FamulusCharDB.skills) ~= "table" then
        FamulusCharDB.skills = {}
    end
    local before = FamulusCharDB.skills[skillLine]
    FamulusCharDB.skills[skillLine] = rank
    return before
end

-- Marks a boss (its encounter ID) as defeated by this character; true the
-- first time. The first call takes the character's bosses in the chronicle
-- as known, so that a kill from before this version is no first.
function ChronicleService.SeeBoss(id)
    if type(FamulusCharDB) ~= "table" or ns.IsSecret(id) or type(id) ~= "number" then
        return false
    end
    local seen = FamulusCharDB.bosses
    if type(seen) ~= "table" then
        seen = {}
        for _, entry in ipairs(ChronicleService.Entries()) do
            if entry.k == "boss" and entry.c == character and not entry.demo and type(entry.id) == "number" then
                seen[entry.id] = true
            end
        end
        FamulusCharDB.bosses = seen
    end
    if seen[id] then
        return false
    end
    seen[id] = true
    return true
end

-- Marks an ability as learned by this character; true if it was new.
-- HasAbility asks without marking.
function ChronicleService.HasAbility(id)
    return type(FamulusCharDB) == "table" and type(FamulusCharDB.abilities) == "table" and FamulusCharDB.abilities[id] == true
end

function ChronicleService.SeeAbility(id)
    if type(FamulusCharDB) ~= "table" or type(id) ~= "string" then
        return false
    end
    if type(FamulusCharDB.abilities) ~= "table" then
        FamulusCharDB.abilities = {}
    end
    if FamulusCharDB.abilities[id] then
        return false
    end
    FamulusCharDB.abilities[id] = true
    return true
end

-- The recipe book of a friend. The game opens it from a profession link,
-- and such a link can be built: "trade:<guid>:<spell>:<skill line>" (the way
-- the addon Guildy does it). LINK_SPELL: the spell such a link carries, for
-- the professions that have a book; mining's is Smelting.
local LINK_SPELL = {
    [171] = 2259, -- Alchemy
    [164] = 2018, -- Blacksmithing
    [333] = 7411, -- Enchanting
    [202] = 4036, -- Engineering
    [165] = 2108, -- Leatherworking
    [197] = 3908, -- Tailoring
    [185] = 2550, -- Cooking
    [129] = 3273, -- First Aid
    [186] = 2656, -- Mining
}

-- Remembers the classes the friends list and the guild roster tell
-- (SocialService.Classes) of the people the chronicle tells of, so that
-- they stay when those people are gone from the lists. The window does
-- this when it shows the chronicle: nothing runs in the background for it.
function ChronicleService.LearnClasses()
    local find = ns.SocialService.Classes()
    for _, friend in ipairs(ChronicleService.Friends()) do
        local classFile = find(friend.who)
        if classFile and classFile ~= ChronicleService.Class(friend.who) then
            ChronicleService.Class(friend.who, classFile)
        end
    end
end

-- Whether a profession has a recipe book that can be shown.
function ChronicleService.HasBook(skillLine)
    return LINK_SPELL[tonumber(skillLine) or 0] ~= nil
end

-- The link that opens a friend's recipe book, or nil while they are not
-- online on the friends list or in the guild.
function ChronicleService.BookLink(name, skillLine)
    local spell = LINK_SPELL[tonumber(skillLine) or 0]
    local guid = spell and ns.SocialService.Online()(name)
    if type(guid) ~= "string" then
        return nil
    end
    return string.format("trade:%s:%d:%d", guid, spell, skillLine)
end

-- Marks an item as owned once by this character; true if it was new.
-- HasItem asks without marking.
function ChronicleService.HasItem(itemID)
    return type(FamulusCharDB) == "table" and type(FamulusCharDB.items) == "table" and FamulusCharDB.items[itemID] == true
end

function ChronicleService.SeeItem(itemID)
    if type(FamulusCharDB) ~= "table" or type(itemID) ~= "number" then
        return false
    end
    if type(FamulusCharDB.items) ~= "table" then
        FamulusCharDB.items = {}
    end
    if FamulusCharDB.items[itemID] then
        return false
    end
    FamulusCharDB.items[itemID] = true
    return true
end

-- Sample entries, to look at the book without playing for days:
-- /fam chronicle demo writes them, /fam chronicle demo clear removes them.
-- They carry `demo` and never leave this client (see OwnSince and
-- Modules/Chronicle/Sharing.lua). Returns how many were written or removed.
-- They speak the addon's language, not the client's, so a German client set
-- to English shows English samples; the friends are the same people as in
-- the fellows' samples (FellowService.Demo), in either language.

-- The samples' three people (Mira, Borin, Lysa) in the addon's language.
function ChronicleService.SamplePeople()
    return unpack(ChronicleService.DEMO_PEOPLE[ns:GetLocaleCode()] or ChronicleService.DEMO_PEOPLE.enUS)
end

-- The samples' zones, names and people per language: Data/Samples.lua.
-- The zones and names of the samples in a language, else in English.
local function SampleTexts(locale)
    local zones, names = ChronicleService.DEMO_ZONES, ChronicleService.DEMO_NAMES
    return zones[locale] or zones.enUS, names[locale] or names.enUS
end

-- Their classes, as the fellows' samples have them.
local DEMO_CLASSES = { "MAGE", "WARRIOR", "PRIEST" }

-- The class of one of the samples' people, in any language, or nil.
function ChronicleService.SampleClass(name)
    for _, people in pairs(ChronicleService.DEMO_PEOPLE) do
        for index, person in ipairs(people) do
            if person == name then
                return DEMO_CLASSES[index]
            end
        end
    end
    return nil
end

-- One made-up entry of a kind, a friend's (own: the player's), with the
-- samples' people, zones and names. Never stored: for the pictures of the
-- settings (UI/Previews/Chronicle.lua). nil for a kind without a sample.
function ChronicleService.Sample(kind, own)
    local locale = ns:GetLocaleCode()
    local zone, name = SampleTexts(locale)
    local mira, borin, lysa = ChronicleService.SamplePeople()
    local samples = {
        level = { level = 40, zone = zone[3], who = mira },
        death = { zone = zone[1], level = 31, who = borin },
        boss = { id = 1, name = name.boss, first = 1, zone = zone[2], who = borin, with = { mira } },
        achievement = { id = 1, name = name.challenge, who = lysa },
        ability = { ability = "riding", level = 40, who = mira },
        item = { item = 211527, name = name.bag, zone = zone[4], who = mira },
        mount = { mount = 6, name = name.mount, zone = zone[3], who = borin },
        profession = { skill = 186, name = name.mining, who = lysa },
        skill = { skill = 186, name = name.mining, rank = 225, who = lysa },
        zone = { zone = zone[4], level = 39, who = lysa },
        instance = { instance = zone[2], level = 38, who = borin, with = { mira } },
        pvpRank = { rank = 6, name = name.knight, who = borin },
        joined = { level = 12, who = lysa },
        milestone = { milestone = "hugs", count = 100, level = 40, zone = zone[3], who = mira },
    }
    local entry = samples[kind]
    if not entry then
        return nil
    end
    entry.k, entry.t, entry.demo = kind, time(), true
    if own then
        entry.who, entry.with = nil, nil
    end
    return entry
end

function ChronicleService.ClearDemo()
    local chronicle = Store(false)
    local removed = 0
    if chronicle then
        for index = #chronicle.entries, 1, -1 do
            if chronicle.entries[index].demo then
                table.remove(chronicle.entries, index)
                removed = removed + 1
            end
        end
        if type(chronicle.stats) == "table" then
            for who, stats in pairs(chronicle.stats) do
                if type(stats) == "table" and stats.demo then
                    chronicle.stats[who] = nil
                end
            end
        end
        PruneClasses(chronicle)
    end
    if removed > 0 then
        ns:Fire("CHRONICLE_CHANGED")
    end
    return removed
end

function ChronicleService.Demo()
    local chronicle = Store(true)
    if not chronicle then
        return 0
    end
    ChronicleService.ClearDemo()
    local locale = ns:GetLocaleCode()
    local zone, name = SampleTexts(locale)
    local mira, borin, lysa = unpack(ChronicleService.DEMO_PEOPLE[locale] or ChronicleService.DEMO_PEOPLE.enUS)
    local hour, day = 3600, 86400
    -- { seconds before now, kind, values }
    local samples = {
        { 2 * day + 5 * hour, "zone", { zone = zone[1], level = 37 } },
        { 2 * day + 4 * hour, "profession", { skill = 197, name = name.tailoring } },
        { 2 * day + 3.5 * hour, "death", { zone = zone[1], level = 37 } },
        -- Repeated right away, these share a card in the book.
        { 2 * day + 3.4 * hour, "death", { zone = zone[1], level = 37 } },
        { 2 * day + 3.2 * hour, "death", { zone = zone[1], level = 37, r = { [borin] = "heart" } } },
        { 2 * day + 3 * hour, "level", { level = 38, zone = zone[1], r = { [mira] = "cheer" } } },
        { 2 * day + 2.2 * hour, "level", { level = 39, zone = zone[3], who = mira } },
        { 2 * day + 2 * hour, "level", { level = 40, zone = zone[3], who = mira } },
        { 2 * day + 1 * hour, "achievement", { id = 1, name = name.challenge } },
        { 2 * day + 0.5 * hour, "zone", { zone = zone[1], level = 38, who = lysa } },
        { day + 8 * hour, "profession", { skill = 186, name = name.mining, who = lysa } },
        { day + 7 * hour, "level", { level = 32, zone = zone[3], who = borin } },
        { day + 6 * hour, "skill", { skill = 186, name = name.mining, rank = 225 } },
        { day + 5 * hour, "boss", { id = 1, name = name.boss, zone = zone[2], with = { mira, borin } } },
        { day + 4.5 * hour, "level", { level = 39, zone = zone[2] } },
        { day + 4 * hour, "death", { zone = zone[3], level = 31, who = borin } },
        { day + 3 * hour, "skill", { skill = 197, name = name.tailoring, rank = 75 } },
        { day + 2 * hour, "ability", { ability = "riding", level = 40, who = mira } },
        { day + 1 * hour, "milestone", { milestone = "hogger", count = 1, level = 32, zone = zone[3], who = borin } },
        { 3 * hour, "zone", { zone = zone[4], level = 39 } },
        { 2.8 * hour, "milestone", { milestone = "hugs", count = 100, level = 40, zone = zone[4] } },
        -- Friends reacted to some of the player's events, and the player to
        -- one of Borin's.
        { 2.5 * hour, "level", { level = 40, zone = zone[4], r = { [mira] = "cheer", [borin] = "strong", [lysa] = "cheer" } } },
        { 2 * hour, "ability", { ability = "riding", level = 40, r = { [lysa] = "cheer" } } },
        { 1.5 * hour, "item", { item = 211527, name = name.bag, level = 40, zone = zone[4] } },
        { 1 * hour, "boss", { id = 2, name = name.boss, zone = zone[2], who = borin, mine = "strong" } },
        { 0.5 * hour, "item", { item = 211527, name = name.bag, zone = zone[3], who = mira } },
        { 0.2 * hour, "achievement", { id = 1, name = name.challenge, who = lysa } },
    }
    local now = time()
    for _, sample in ipairs(samples) do
        local entry = sample[3]
        entry.t, entry.k, entry.demo = math.floor(now - sample[1]), sample[2], true
        if not entry.who then
            entry.c = character
        end
        -- Each finds its place by time; what is there keeps its order.
        local entries = chronicle.entries
        local index = #entries + 1
        while index > 1 and entries[index - 1].t > entry.t do
            index = index - 1
        end
        table.insert(entries, index, entry)
    end
    -- The friends' stats (level and the shared statistics), as the
    -- rail of the friends' tab shows them. Received data only; never sent.
    chronicle.stats = type(chronicle.stats) == "table" and chronicle.stats or {}
    local samples = {
        [mira] = { level = 40, numbers = { [60] = 14, [107] = 5230, [98] = 212, [932] = 31 } },
        [borin] = { level = 32, numbers = { [60] = 22, [107] = 3815, [98] = 167, [932] = 19 } },
        [lysa] = { level = 39, numbers = { [60] = 6, [107] = 4470, [98] = 238, [932] = 24 } },
    }
    for who, stats in pairs(samples) do
        if not chronicle.stats[who] then
            stats.t, stats.demo = now, true
            chronicle.stats[who] = stats
        end
    end
    -- Their classes, as the fellows' samples have them; a class
    -- known of a real person of the same name stays.
    for who, classFile in pairs({ [mira] = "MAGE", [borin] = "WARRIOR", [lysa] = "PRIEST" }) do
        if not ChronicleService.Class(who) then
            ChronicleService.Class(who, classFile)
        end
    end
    RememberOwnClass()
    ns:Fire("CHRONICLE_CHANGED")
    return #samples
end

ns:On("DATABASE_READY", function()
    local chronicle = Store()
    if not chronicle then
        return
    end
    -- The saved file can be edited by hand; drop what is not an entry.
    local entries, kept = chronicle.entries, {}
    for i = 1, #entries do
        local entry = entries[i]
        if type(entry) == "table" and type(entry.t) == "number" and TextService.IsKind(entry.k) then
            if type(entry.r) ~= "table" then
                entry.r = nil
            end
            if type(entry.heard) ~= "table" then
                entry.heard = nil
            end
            kept[#kept + 1] = entry
        end
    end
    Trim(kept)
    chronicle.entries = kept
    -- Neither list was ever tidied: a link too old vouches for nobody, and
    -- stats are kept only of people the chronicle tells of or still hears
    -- from. Whoever shares again brings theirs along with the hello.
    local now, heardFrom = time(), {}
    if type(chronicle.links) == "table" then
        for key, link in pairs(chronicle.links) do
            if type(link) ~= "table" or type(link.t) ~= "number" or now - link.t > ChronicleService.LINK_AGE then
                chronicle.links[key] = nil
            else
                heardFrom[link.name or false] = true
            end
        end
    end
    if type(chronicle.stats) == "table" then
        for _, entry in ipairs(kept) do
            heardFrom[entry.who or false] = true
        end
        for who in pairs(chronicle.stats) do
            if not heardFrom[who] then
                chronicle.stats[who] = nil
            end
        end
    end
    PruneClasses(chronicle)
end)

-- Reactions given before the chronicle noted their giver (`mineBy`) get one,
-- once: the own character with the entry nearest in time, as reactions are
-- mostly given in the live feed by whoever is playing.
-- shortcut: a guess for one given later in the book; fine for a ranking.
local function AssignGivers(chronicle)
    local own = {}
    for _, entry in ipairs(chronicle.entries) do
        if entry.who == nil and IsPlainText(entry.c) and not entry.demo then
            own[#own + 1] = entry
        end
    end
    for _, entry in ipairs(chronicle.entries) do
        if entry.who and entry.mine and not entry.mineBy and not entry.demo then
            local giver, gap = character, math.huge
            for _, mine in ipairs(own) do
                local apart = math.abs(mine.t - entry.t)
                if apart < gap then
                    giver, gap = mine.c, apart
                end
            end
            if giver then
                entry.mineBy = giver
                AddGiven(chronicle, giver, entry.mine, 1)
            end
        end
    end
end

ns:On("LOGIN", function()
    character = ns.SocialService.FullName(UnitName("player")) or character
    local _, classFile = UnitClass("player")
    characterClass = ClassFile(classFile)
    -- Only where the chronicle has begun: logging in writes nothing new.
    local chronicle = Store()
    if chronicle then
        RememberOwnClass()
        AssignGivers(chronicle)
    end
end)
