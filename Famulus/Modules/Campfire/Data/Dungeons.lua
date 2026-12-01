-- The dungeons a readiness may name (Readiness.lua): the instance's map ID,
-- which travels in the message, its English name for a client that does not
-- name the map itself (GetRealZoneText), and the levels it is made for, so
-- the window suggests those near the player's. A new dungeon is one row.
-- shortcut: Forever's nine own dungeons are missing, their levels are not known here; add their rows once they are.

local _, ns = ...

ns.CompanionService.dungeons = {
    { map = 389, name = "Ragefire Chasm", low = 13, high = 18 },
    { map = 43, name = "Wailing Caverns", low = 17, high = 24 },
    { map = 36, name = "The Deadmines", low = 17, high = 26 },
    { map = 33, name = "Shadowfang Keep", low = 22, high = 30 },
    { map = 48, name = "Blackfathom Deeps", low = 24, high = 32 },
    { map = 34, name = "The Stockade", low = 24, high = 32 },
    { map = 90, name = "Gnomeregan", low = 29, high = 38 },
    { map = 47, name = "Razorfen Kraul", low = 29, high = 38 },
    { map = 189, name = "Scarlet Monastery", low = 34, high = 45 },
    { map = 129, name = "Razorfen Downs", low = 37, high = 46 },
    { map = 70, name = "Uldaman", low = 41, high = 51 },
    { map = 209, name = "Zul'Farrak", low = 44, high = 54 },
    { map = 349, name = "Maraudon", low = 46, high = 55 },
    { map = 109, name = "Sunken Temple", low = 50, high = 56 },
    { map = 230, name = "Blackrock Depths", low = 52, high = 60 },
    { map = 229, name = "Blackrock Spire", low = 55, high = 60 },
    { map = 429, name = "Dire Maul", low = 55, high = 60 },
    { map = 329, name = "Stratholme", low = 58, high = 60 },
    { map = 289, name = "Scholomance", low = 58, high = 60 },
}
