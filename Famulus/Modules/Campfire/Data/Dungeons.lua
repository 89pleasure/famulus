-- The dungeons a readiness may name (Readiness.lua): the instance's map ID,
-- which travels in the message, its English name for a client that does not
-- name the map itself (GetRealZoneText), and the levels it is made for, so
-- the window suggests those near the player's. A new dungeon is one row.
-- Optional load screens are client FileDataIDs. Wide screens use 16:9 instead of 4:3.
-- Forever additions use the ranges observed in Group Finder on build 71346.

local _, ns = ...

ns.FellowService.dungeons = {
    { map = 389, screen = 131862, name = "Ragefire Chasm", low = 13, high = 18 },
    { map = 3065, screen = 7963781, wide = true, name = "Hall of Thanes", low = 13, high = 20 },
    { map = 2999, screen = 7963782, wide = true, name = "Ruins of Lordaeron", low = 15, high = 22 },
    { map = 43, screen = 131882, name = "Wailing Caverns", low = 17, high = 24 },
    { map = 36, screen = 131833, name = "The Deadmines", low = 17, high = 26 },
    { map = 33, screen = 131869, name = "Shadowfang Keep", low = 22, high = 30 },
    { map = 48, screen = 131823, name = "Blackfathom Deeps", low = 24, high = 32 },
    { map = 34, screen = 131870, name = "The Stockade", low = 24, high = 32, questHeader = { deDE = "Das Verlies" } },
    { map = 2998, screen = 7963777, wide = true, name = "Excavation Site: Wetlands", low = 26, high = 33 },
    { map = 2959, screen = 7963775, wide = true, name = "City of Dalaran", low = 28, high = 35 },
    { map = 90, screen = 131841, name = "Gnomeregan", low = 29, high = 38 },
    { map = 47, screen = 131865, name = "Razorfen Kraul", low = 29, high = 38 },
    { map = 189, screen = 131852, name = "Scarlet Monastery", low = 34, high = 45 },
    { map = 2970, screen = 7963741, wide = true, name = "The Drowned City", low = 35, high = 42 },
    { map = 129, screen = 131864, name = "Razorfen Downs", low = 37, high = 46 },
    { map = 3039, screen = 7963780, wide = true, name = "Krol'dok Stronghold", low = 40, high = 47 },
    { map = 70, screen = 131876, name = "Uldaman", low = 41, high = 51 },
    { map = 209, screen = 131885, name = "Zul'Farrak", low = 44, high = 54 },
    { map = 349, screen = 131850, name = "Maraudon", low = 46, high = 55 },
    { map = 2994, screen = 7963734, wide = true, name = "Alcaz Prison", low = 48, high = 55 },
    { map = 109, screen = 131872, name = "Sunken Temple", low = 50, high = 56 },
    { map = 230, screen = 131824, name = "Blackrock Depths", low = 52, high = 60 },
    { map = 2974, screen = 7963784, wide = true, name = "Blackmaw Hold", low = 55, high = 60 },
    { map = 229, screen = 131825, name = "Blackrock Spire", low = 55, high = 60 },
    { map = 429, screen = 131835, name = "Dire Maul", low = 55, high = 60 },
    { map = 329, screen = 131871, name = "Stratholme", low = 58, high = 60 },
    { map = 289, screen = 131868, name = "Scholomance", low = 58, high = 60 },
    { map = 3001, screen = 7963783, wide = true, name = "The Shaper's Terrace", low = 58, high = 60 },
}
