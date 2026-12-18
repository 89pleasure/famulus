-- Read only the current player's spell book. Never infer knowledge from a
-- profession window, a use spell, a localized name or the output item.
local _, ns = ...
local Service = {}
ns.RecipeService = Service

function Service.Spell(skill, item)
    if ns.IsSecret(skill) or ns.IsSecret(item) then return end
    local catalog = Service.spells[skill]
    if catalog then return catalog[item] end
end

-- Skill alone does not establish eligibility (e.g. reputation or specialization).
function Service.RequiredRank(skill, item)
    if Service.Spell(skill, item) then return Service.requiredRanks[item] end
end

local function InBook(spell)
    if ns.demoMode then return false end
    local read = C_SpellBook and C_SpellBook.IsSpellKnown
    if type(read) ~= "function" then return end
    -- Player is the default spell bank, including builds without the enum.
    local ok, known = pcall(read, spell)
    if ok and not ns.IsSecret(known) and type(known) == "boolean" then return known end
end

local function Trained(skill, professions)
    for _, profession in ipairs(professions or ns.ProfessionService.List()) do
        if profession.skill == skill and profession.rank > 0 then return true end
    end
end

-- A negative spell book result is insufficient to prove a recipe is missing.
-- No retained positives across unlearning, character changes or reloads.
function Service.Known(skill, item, professions)
    local spell = Service.Spell(skill, item)
    if spell and Trained(skill, professions) and InBook(spell) then return true end
end

-- On demand for one profession only. Never call this from an item tooltip.
-- Missing entries remain unknown even if other reads succeeded.
function Service.Snapshot(skill)
    if ns.IsSecret(skill) or not Service.spells[skill] or not Trained(skill) then return end
    local items, checked, known, unreadable = {}, 0, 0, 0
    for item, spell in pairs(Service.spells[skill]) do
        local state = InBook(spell)
        checked = checked + 1
        if state then
            items[item] = true
            known = known + 1
        elseif state == nil then
            unreadable = unreadable + 1
        end
    end
    return items, checked, known, unreadable
end
