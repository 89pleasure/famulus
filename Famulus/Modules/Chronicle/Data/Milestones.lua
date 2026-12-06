-- Data of the chronicle: milestones read from the game's statistics. A plain
-- table, read by ChronicleService at run time; a new milestone is one row
-- here and its text c_ms_<id> in every language ("Hugs given: %s").
--
-- The statistic IDs are those of the Forever client's Achievement table
-- (wago.tools, build 1.60.1.71139, rows flagged as statistics). /fam test
-- shows each one's name and value as this client reports it (group
-- "chronicle", "milestone statistics").

local _, ns = ...
local ChronicleService = ns.ChronicleService

-- A statistic passing one of its marks is an event; marks already passed when
-- the chronicle first looks are only taken note of. Modules/Chronicle/OwnJourney.lua
-- does the looking.
--   id       the milestone's name in the entry and in c_ms_<id>
--   stat     the game's statistic ID
--   at       the marks, rising
--   money    optional: the statistic is money; the marks are gold
--   picture  optional name in UI.gameIcons for the book (default: milestone)
ChronicleService.milestones = {
    { id = "deaths", stat = 60, at = { 100, 250, 500, 1000 }, picture = "death" },
    { id = "falling", stat = 114, at = { 10, 50, 100 }, picture = "death" },
    { id = "drowning", stat = 112, at = { 10, 25, 50 }, picture = "death" },
    { id = "hogger", stat = 594, at = { 1, 5, 10 }, picture = "death" },
    { id = "kills", stat = 107, at = { 1000, 5000, 10000, 25000 }, picture = "boss" },
    { id = "critters", stat = 108, at = { 50, 250, 1000 } },
    { id = "quests", stat = 98, at = { 100, 250, 500, 1000 }, picture = "achievement" },
    { id = "abandoned", stat = 94, at = { 25, 100, 250 } },
    { id = "hugs", stat = 1042, at = { 10, 100, 500 } },
    { id = "facepalms", stat = 1047, at = { 25, 100, 500 } },
    { id = "lol", stat = 1066, at = { 100, 500, 1000 } },
    { id = "violin", stat = 1067, at = { 10, 50, 100 } },
    { id = "hearth", stat = 353, at = { 100, 500, 1000 } },
    { id = "flights", stat = 349, at = { 50, 250, 1000 }, picture = "zone" },
    { id = "food", stat = 347, at = { 100, 500, 1000 } },
    { id = "fish", stat = 1518, at = { 100, 500, 1000 } },
    { id = "duelsWon", stat = 319, at = { 10, 50, 100 }, picture = "boss" },
    { id = "duelsLost", stat = 320, at = { 10, 50, 100 } },
    { id = "epics", stat = 341, at = { 1, 10, 50 }, picture = "item" },
    { id = "goldEarned", stat = 328, at = { 100, 1000, 5000, 10000 }, money = true, picture = "gold" },
    { id = "goldOwned", stat = 334, at = { 100, 500, 1000, 5000 }, money = true, picture = "gold" },
    { id = "goldTravel", stat = 1146, at = { 10, 50, 100 }, money = true, picture = "gold" },
}

-- Milestones Famulus counts itself, as the game keeps no statistic of them:
-- the same fields but `stat`. Counted from the first time on, so the first
-- mark passed is news. "donated": gold put into the guild bank
-- (Modules/Chronicle/OwnJourney.lua, FamulusCharDB.donated in copper).
ChronicleService.countedMilestones = {
    { id = "donated", at = { 1, 10, 100, 200, 500, 1000, 2000, 5000, 10000 }, money = true, picture = "gold" },
}
