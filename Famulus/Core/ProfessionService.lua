local _, ns = ...
local ProfessionService = {}
ns.ProfessionService = ProfessionService
local IsPlainText = ns.ChatService.IsPlainText

-- The professions of the character that is playing, as the client lists
-- them: { name = <or nil>, icon = <file ID or nil>, rank, max = <or nil>,
-- skill = <skill line> }. OwnJourney looks for milestones in them; the
-- window shows them.
local function Indices(...)
    local list = {}
    for i = 1, select("#", ...) do
        local index = select(i, ...)
        if not ns.IsSecret(index) and index then
            list[#list + 1] = index
        end
    end
    return list
end

function ProfessionService.List()
    if ns.demoMode then
        local names = ns.ChronicleService.DEMO_NAMES
        local sample = names[ns:GetLocaleCode()] or names.enUS
        return {
            { skill = 197, name = sample.tailoring, rank = 180, max = 225 },
            { skill = 186, name = sample.mining, rank = 225, max = 300 },
        }
    end
    local list = {}
    if not (GetProfessions and GetProfessionInfo) then
        return list
    end
    for _, index in ipairs(Indices(GetProfessions())) do
        local name, icon, rank, max, _, _, skillLine = GetProfessionInfo(index)
        if not ns.IsSecret(rank) and type(rank) == "number" and not ns.IsSecret(skillLine) and type(skillLine) == "number" then
            list[#list + 1] = {
                name = IsPlainText(name) and name or nil,
                icon = not ns.IsSecret(icon) and type(icon) == "number" and icon or nil,
                rank = rank,
                max = not ns.IsSecret(max) and type(max) == "number" and max > 0 and max or nil,
                skill = skillLine,
            }
        end
    end
    return list
end
