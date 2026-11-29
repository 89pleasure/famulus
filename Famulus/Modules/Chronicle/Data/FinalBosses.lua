-- Data of the chronicle: the last boss of every dungeon and raid. A plain
-- table, read by ChronicleService at run time; a new instance is one row here.

local _, ns = ...
local ChronicleService = ns.ChronicleService

-- The last boss of each instance, by encounter ID (what BOSS_KILL names):
-- defeating it clears the instance. One row per wing where an instance has
-- several. IDs from the client's DungeonEncounter table (Forever build
-- 1.60.1.71139 on wago.tools, the same as Classic Era but for Sunken Temple);
-- many dungeons have newer IDs than warcraft.wiki.gg lists. Not checked in game.
-- A number in place of true is the boss's kill statistic (category "Boss
-- Kills", ChronicleService.BOSS_KILLS): it tells a first clear, kills from
-- before Famulus included. IDs from the client's Achievement table, matched by
-- name (same build); the bosses without one have no statistic.
ChronicleService.finalBosses = {
    -- Dungeons
    [2735] = 15027, -- Ragefire Chasm: Bazzalan (no clear last boss)
    [592] = 15028, -- Wailing Caverns: Mutanus the Devourer
    [2747] = 63570, -- The Deadmines: Edwin VanCleef
    [2755] = 1092, -- Shadowfang Keep: Archmage Arugal
    [2910] = 6137, -- Blackfathom Deeps: Aku'mai
    [2760] = 15029, -- The Stockade: Bazil Thredd (no clear last boss)
    [2772] = 6140, -- Gnomeregan: Mekgineer Thermaplugg
    [2940] = 6140, -- Gnomeregan: Mekgineer Thermaplugg (his other row; BossService names him by it)
    [2778] = 6139, -- Razorfen Kraul: Charlga Razorflank
    [2779] = true, -- Scarlet Monastery, Graveyard: Bloodmage Thalnos
    [447] = true, -- Scarlet Monastery, Library: Arcanist Doan
    [448] = true, -- Scarlet Monastery, Armory: Herod
    [450] = 6786, -- Scarlet Monastery, Cathedral: High Inquisitor Whitemane
    [2785] = 6141, -- Razorfen Downs: Amnennar the Coldbringer
    [554] = 6142, -- Uldaman: Archaedas
    [600] = 1094, -- Zul'Farrak: Chief Ukorz Sandscalp
    [429] = 6143, -- Maraudon: Princess Theradras
    [3584] = 6144, -- Sunken Temple: Shade of Eranikus (Forever's own row)
    [493] = 6144, -- Sunken Temple: Shade of Eranikus (Classic Era's row)
    [2790] = 1095, -- Blackrock Depths: Emperor Dagran Thaurissan
    [275] = 6145, -- Lower Blackrock Spire: Overlord Wyrmthalak
    [3069] = 1096, -- Upper Blackrock Spire: General Drakkisath
    [346] = true, -- Dire Maul East: Alzzin the Wildshaper
    [361] = true, -- Dire Maul West: Prince Tortheldrin
    [368] = 6146, -- Dire Maul North: King Gordok
    [2801] = 15030, -- Scholomance: Darkmaster Gandling
    [478] = true, -- Stratholme, living side: Balnazzar
    [484] = 15031, -- Stratholme, undead side: Baron Rivendare
    -- Forever's own dungeons: the last boss is the one the client's table
    -- orders last (OrderIndex), as the guides confirm
    [3303] = 63572, -- City of Dalaran: Shade of the Archmage
    [3479] = true, -- The Drowned City: Min'loth the Serpent
    [3336] = true, -- Blackmaw Hold: Unbound Spirit
    [3409] = 63575, -- Alcaz Prison: Blazeroar
    [3482] = true, -- Excavation Site: Wetlands: Relic Guardian
    [3354] = 63571, -- Ruins of Lordaeron: Rath'mael
    [3502] = 63574, -- The Shaper's Terrace: Nanaya
    [3451] = true, -- Krol'dok Stronghold: Overseer Mugg
    [3496] = 63573, -- The Hall of Thanes: Durgen Dirgehammer
    -- Raids
    [672] = true, -- Molten Core: Ragnaros
    [1084] = 1098, -- Onyxia's Lair: Onyxia
    [617] = true, -- Blackwing Lair: Nefarian
    [793] = true, -- Zul'Gurub: Hakkar
    [723] = true, -- Ruins of Ahn'Qiraj: Ossirian the Unscarred
    [717] = true, -- Temple of Ahn'Qiraj: C'Thun
    [1114] = true, -- Naxxramas: Kel'Thuzad
}
