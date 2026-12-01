-- Data of the chronicle: the kill statistics of each instance's last boss, by
-- the instance's map ID. A plain table, read by ChronicleService at run time.

local _, ns = ...
local ChronicleService = ns.ChronicleService

-- [map ID] = { <statistic ID>, ... }: a kill the server counts proves the
-- character was inside before, so entering is no first time
-- (ChronicleService.BeenInside). The statistics are those of
-- ChronicleService.finalBosses; the map IDs are their encounters' MapID in the
-- client's DungeonEncounter table (Forever build 1.60.1.71139 on wago.tools),
-- GetInstanceInfo's eighth value. Instances whose last boss has no statistic
-- are missing. Not checked in game.
ChronicleService.instanceKills = {
    -- Dungeons
    [389] = { 15027 }, -- Ragefire Chasm
    [43] = { 15028 }, -- Wailing Caverns
    [36] = { 63570 }, -- The Deadmines
    [33] = { 1092 }, -- Shadowfang Keep
    [48] = { 6137 }, -- Blackfathom Deeps
    [34] = { 15029 }, -- The Stockade
    [90] = { 6140 }, -- Gnomeregan
    [47] = { 6139 }, -- Razorfen Kraul
    [189] = { 6786 }, -- Scarlet Monastery (the Cathedral; one map for all wings)
    [129] = { 6141 }, -- Razorfen Downs
    [70] = { 6142 }, -- Uldaman
    [209] = { 1094 }, -- Zul'Farrak
    [349] = { 6143 }, -- Maraudon
    [109] = { 6144 }, -- Sunken Temple
    [230] = { 1095 }, -- Blackrock Depths
    [229] = { 6145, 1096 }, -- Blackrock Spire, lower and upper (one map)
    [429] = { 6146 }, -- Dire Maul (North; one map for all wings)
    [289] = { 15030 }, -- Scholomance
    [329] = { 15031 }, -- Stratholme (the undead side; one map for both)
    -- Forever's own dungeons
    [2959] = { 63572 }, -- City of Dalaran
    [2994] = { 63575 }, -- Alcaz Prison
    [2999] = { 63571 }, -- Ruins of Lordaeron
    [3001] = { 63574 }, -- The Shaper's Terrace
    [3065] = { 63573 }, -- The Hall of Thanes
    -- Raids
    [249] = { 1098 }, -- Onyxia's Lair
}
