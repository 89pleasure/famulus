-- Data of the chronicle: the categories of the hall of fame, in the order the
-- window shows them. A plain table, read by ChronicleService at run time; a
-- new category is one row here and its texts c_rank_<id> and c_rank_<id>_title
-- in every language.
--
--   id        the category's name in the texts
--   stat      the game's statistic it reads (friends send it with their stats), or
--   count     the key Famulus counts it under (ChronicleService.Counts); friends
--             send it with their stats under this key
--   money     optional: the number is copper, shown in gold
--   reaction  optional: the count is a reaction given; what friends gave the
--             player's own entries counts for them as well
--   icon      its picture (UI.media)

local _, ns = ...
local ChronicleService = ns.ChronicleService

ChronicleService.rankings = {
    { id = "deaths", stat = 60, icon = "skull" },
    { id = "bank", count = "bank", money = true, icon = "chest" },
    { id = "sad", count = "sad", reaction = true, icon = "sad" },
    { id = "cheer", count = "cheer", reaction = true, icon = "cheer" },
}
