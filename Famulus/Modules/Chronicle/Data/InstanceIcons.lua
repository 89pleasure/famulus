-- Data of the chronicle: the game icon of each dungeon and raid. A plain
-- table, read by ChronicleService at run time; a new picture is one row here.

local _, ns = ...
local ChronicleService = ns.ChronicleService

-- The picture of the first time in an instance and of clearing it, by the
-- instance's map ID (GetInstanceInfo's eighth value; Forever's Map table,
-- build 1.60.1.71139 on wago.tools). An icon name below Interface\Icons, or a
-- file ID where Blizzard's file name is broken. Mostly the icons retail gives
-- the dungeon's achievement (its last boss); /fam test says whether this
-- client has each one. An instance without a row keeps the kind's picture
-- (Forever's own dungeons have no icon of their own).
ChronicleService.instanceIcons = {
    -- Dungeons
    [389] = "Racial_Orc_BerserkerStrength", -- Ragefire Chasm
    [43] = "Achievement_Boss_Mutanus_the_Devourer", -- Wailing Caverns
    [36] = "Achievement_Boss_EdwinVancleef", -- The Deadmines
    [33] = "Achievement_Boss_ArchmageArugal", -- Shadowfang Keep
    [34] = "Achievement_Boss_Bazil_Thredd", -- The Stockade
    [48] = "Achievement_Boss_Bazil_Akumai", -- Blackfathom Deeps
    [90] = 236424, -- Gnomeregan: Mekgineer Thermaplugg (the file's name has a space before ".blp")
    [47] = "Achievement_Boss_CharlgaRazorflank", -- Razorfen Kraul
    [189] = "Spell_Holy_Resurrection", -- Scarlet Monastery
    [129] = "Achievement_Boss_Amnennar_the_Coldbringer", -- Razorfen Downs
    [70] = "Achievement_Dungeon_Uldaman", -- Uldaman
    [209] = "Achievement_Boss_ChiefUkorzSandscalp", -- Zul'Farrak
    [349] = "Achievement_Boss_PrincessTheradras", -- Maraudon
    [109] = "Achievement_Boss_ShadeOfEranikus", -- Sunken Temple
    [230] = "Achievement_Boss_EmperorDagranThaurissan", -- Blackrock Depths
    [229] = "Achievement_Dungeon_UpperBlackrockSpire", -- Blackrock Spire, lower and upper (one map)
    [429] = "Ability_Warrior_DecisiveStrike", -- Dire Maul
    [289] = "INV_Stave_2H_Scholomance_D_01", -- Scholomance
    [329] = "Spell_DeathKnight_ArmyOfTheDead", -- Stratholme
    -- Raids
    [249] = "Achievement_Boss_Onyxia", -- Onyxia's Lair
    [409] = "Achievement_Boss_Ragnaros", -- Molten Core
    [469] = "Achievement_Boss_Nefarion", -- Blackwing Lair
    [309] = "Achievement_Boss_Hakkar", -- Zul'Gurub
    [509] = "Achievement_Boss_OssirianTheUnscarred", -- Ruins of Ahn'Qiraj
    [531] = "Achievement_Boss_CThun", -- Temple of Ahn'Qiraj
    [533] = "Achievement_Dungeon_Naxxramas", -- Naxxramas
}
