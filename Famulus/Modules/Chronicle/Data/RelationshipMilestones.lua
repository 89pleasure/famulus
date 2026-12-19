-- Private thresholds from Chronicle concept 05.3.2. Narrative selection
-- and presentation are independent of reaching a threshold.
local _, ns = ...
ns.ChronicleRelationshipService.thresholds = {
    hours = { 1, 5, 10, 25, 50, 100, 250, every = 500 },
    days = { 3, 5, 10, 25, 50, 100, 250, 365, every = 500 },
    dungeonFinals = { 1, 5, 10, 25, 50, 100, 250, every = 500 },
    raidDays = { 1, 5, 10, 25, 50, every = 100 },
}
ns.ChronicleRelationshipService.anniversaries = {
    { months = 1, days = 5, hours = 10 },
    { months = 3, days = 10, hours = 25 },
    { months = 6, days = 15, hours = 50 },
    { months = 12, days = 25, hours = 100, annual = true },
}
