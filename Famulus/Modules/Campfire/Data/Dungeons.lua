-- The dungeons a readiness may name (Readiness.lua): the instance's map ID,
-- which travels in the message, its English name for a client that does not
-- name the map itself (GetRealZoneText), and the levels it is made for, so
-- the window suggests those near the player's. A new dungeon is one row.
-- Forever additions use the ranges observed in Group Finder on build 71346.

local _, ns = ...

ns.FellowService.dungeons = {
    { map = 389, name = "Ragefire Chasm", low = 13, high = 18 },
    { map = 3065, name = "Hall of Thanes", low = 13, high = 20 },
    { map = 2999, name = "Ruins of Lordaeron", low = 15, high = 22 },
    { map = 43, name = "Wailing Caverns", low = 17, high = 24 },
    { map = 36, name = "The Deadmines", low = 17, high = 26 },
    { map = 33, name = "Shadowfang Keep", low = 22, high = 30 },
    { map = 48, name = "Blackfathom Deeps", low = 24, high = 32 },
    { map = 34, name = "The Stockade", low = 24, high = 32, questHeader = { deDE = "Das Verlies" } },
    { map = 2998, name = "Excavation Site: Wetlands", low = 26, high = 33 },
    { map = 2959, name = "City of Dalaran", low = 28, high = 35 },
    { map = 90, name = "Gnomeregan", low = 29, high = 38 },
    { map = 47, name = "Razorfen Kraul", low = 29, high = 38 },
    { map = 189, name = "Scarlet Monastery", low = 34, high = 45 },
    { map = 2970, name = "The Drowned City", low = 35, high = 42 },
    { map = 129, name = "Razorfen Downs", low = 37, high = 46 },
    { map = 3039, name = "Krol'dok Stronghold", low = 40, high = 47 },
    { map = 70, name = "Uldaman", low = 41, high = 51 },
    { map = 209, name = "Zul'Farrak", low = 44, high = 54 },
    { map = 349, name = "Maraudon", low = 46, high = 55 },
    { map = 2994, name = "Alcaz Prison", low = 48, high = 55 },
    { map = 109, name = "Sunken Temple", low = 50, high = 56 },
    { map = 230, name = "Blackrock Depths", low = 52, high = 60 },
    { map = 2974, name = "Blackmaw Hold", low = 55, high = 60 },
    { map = 229, name = "Blackrock Spire", low = 55, high = 60 },
    { map = 429, name = "Dire Maul", low = 55, high = 60 },
    { map = 329, name = "Stratholme", low = 58, high = 60 },
    { map = 289, name = "Scholomance", low = 58, high = 60 },
    { map = 3001, name = "The Shaper's Terrace", low = 58, high = 60 },
}
