-- Diagnostic witnesses only: recipe item, taught spell, expected subclass
-- and skill line. Compare these candidates against the running Forever build.
local _, ns = ...
ns.ProfessionService.recipeSamples = {
    { 2406, 2158, 1, 165 }, -- Leatherworking
    { 2598, 2389, 2, 197 }, -- Tailoring
    { 4408, 3928, 3, 202 }, -- Engineering
    { 2881, 2667, 4, 164 }, -- Blacksmithing
    { 5578, 2673, 4, 164 }, -- Silvered Bronze Breastplate
    { 251336, 1252233, 4, 164 }, -- Sterling Silver Leggings
    { 17200, 21143, 5, 185 }, -- Gingerbread Cookie
    { 6325, 7751, 5, 185 }, -- Cooking
    { 2553, 3230, 6, 171 }, -- Alchemy
    { 6454, 7935, 7, 129 }, -- First Aid
    { 6342, 7443, 8, 333 }, -- Enchanting
    { 253665, 1257013, 2, 197 }, -- Forever tailoring
}
