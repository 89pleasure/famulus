-- Data of the chronicle: zones whose map shows parts uncovered for every
-- character. A plain table, read by ChronicleService at run time; a new zone
-- is one row here.

local _, ns = ...
local ChronicleService = ns.ChronicleService

-- [world map ID] = <parts uncovered without a visit>: only more parts than
-- these tell the pre-marking that the character was there. Seen in game
-- (2026-12-01, deDE): all four characters of one account, a bank character in
-- Stormwind among them, had one part of each.
ChronicleService.mapBaseline = {
    [1450] = 1, -- Moonglade
    [1416] = 1, -- Alterac Mountains
}
