-- The hall of fame (the chronicle's tab "Hall of fame"): per category the
-- leader on a card and five places below it, two categories to a row.
-- UI/Window/Areas/Chronicle.lua builds its model.
--
--   local board = UI.RankingBoard(parent)
--   local height = board:SetModel(model, width)
--   model = {
--       note = "..." or nil, -- above the categories
--       categories = { { title, icon,
--           leader = { name, class, value, title, own },
--           rows = { { place, name, value, own }, ... } } }, -- five at most
--   }

local _, ns = ...
local UI = ns.UI

local PAD, GAP = 16, 16
local HEAD = 24 -- the category's name
local LEADER, AVATAR = 64, 40
local ROW, ROWS = 28, 5
local ROWS_TOP = PAD + HEAD + LEADER + 8
local CELL = ROWS_TOP + ROW * ROWS + 10

-- One line of text that is cut off at its right end.
local function Line(parent, size, token, weight)
    local text = UI.Text(parent, size, token, weight)
    text:SetWordWrap(false)
    text:SetJustifyV("MIDDLE")
    return text
end

local function Leader(cell)
    local leader = CreateFrame("Frame", nil, cell)
    leader:SetPoint("TOPLEFT", PAD, -(PAD + HEAD))
    leader:SetPoint("TOPRIGHT", -PAD, -(PAD + HEAD))
    leader:SetHeight(LEADER)
    leader.shape = UI.Surface(leader, "inset")
    leader.disc = UI.Icon(leader, "circle", AVATAR, "chip")
    leader.disc:SetPoint("LEFT", 12, 0)
    leader.class = UI.ClassIcon(leader, AVATAR - 4)
    leader.class:SetPoint("CENTER", leader.disc)
    leader.initial = UI.Text(leader, 15, "textDim", "semibold")
    leader.initial:SetPoint("CENTER", leader.disc)
    leader.initial:SetJustifyH("CENTER")
    leader.initial:SetJustifyV("MIDDLE")
    leader.value = Line(leader, 18, "accent", "semibold")
    leader.value:SetPoint("RIGHT", -14, 0)
    leader.value:SetJustifyH("RIGHT")
    leader.name = Line(leader, 14, "text", "semibold")
    leader.name:SetPoint("TOPLEFT", leader.disc, "TOPRIGHT", 12, 0)
    leader.name:SetPoint("RIGHT", leader.value, "LEFT", -10, 0)
    leader.name:SetHeight(20)
    leader.title = Line(leader, 12, "textMuted")
    leader.title:SetPoint("TOPLEFT", leader.name, "BOTTOMLEFT", 0, 0)
    leader.title:SetPoint("RIGHT", leader.value, "LEFT", -10, 0)
    leader.title:SetHeight(18)
    return leader
end

local function Row(cell, index)
    local row = CreateFrame("Frame", nil, cell)
    local top = ROWS_TOP + (index - 1) * ROW
    row:SetPoint("TOPLEFT", PAD, -top)
    row:SetPoint("TOPRIGHT", -PAD, -top)
    row:SetHeight(ROW)
    row.line = UI.Line(row, "divider")
    row.line:SetPoint("TOPLEFT")
    row.line:SetPoint("TOPRIGHT")
    row.place = Line(row, 12, "textMuted", "medium")
    row.place:SetPoint("TOPLEFT", 4, 0)
    row.place:SetSize(24, ROW)
    row.value = Line(row, 13, "textDim")
    row.value:SetPoint("TOPRIGHT", -4, 0)
    row.value:SetHeight(ROW)
    row.value:SetJustifyH("RIGHT")
    row.name = Line(row, 13, "text")
    row.name:SetPoint("TOPLEFT", 32, 0)
    row.name:SetPoint("RIGHT", row.value, "LEFT", -8, 0)
    row.name:SetHeight(ROW)
    return row
end

local function Cell(board)
    local cell = CreateFrame("Frame", nil, board)
    cell.shape = UI.Surface(cell, "card")
    cell.icon = UI.Icon(cell, "skull", 16, "textMuted")
    cell.icon:SetPoint("TOPLEFT", PAD, -PAD)
    cell.title = Line(cell, 12, "textDim", "medium")
    cell.title:SetPoint("LEFT", cell.icon, "RIGHT", 8, 0)
    cell.title:SetPoint("RIGHT", cell, "RIGHT", -PAD, 0)
    cell.leader = Leader(cell)
    cell.rows = {}
    for index = 1, ROWS do
        cell.rows[index] = Row(cell, index)
    end
    return cell
end

local function Fill(cell, category)
    cell.icon:SetTexture(UI.media[category.icon] or UI.media.star)
    cell.title:SetText(category.title)
    local leader, first = cell.leader, category.leader
    leader.name:SetText(first.name)
    UI.Ink(leader.name, first.own and "accent" or "text")
    leader.title:SetText(first.title or "")
    leader.value:SetText(first.value)
    local known = UI.SetClass(leader.class, first.class)
    leader.initial:SetShown(not known)
    leader.initial:SetText(UI.Initial(first.name))
    for index, row in ipairs(cell.rows) do
        local place = category.rows[index]
        row:SetShown(place ~= nil)
        if place then
            row.place:SetText(place.place)
            row.name:SetText(place.name)
            row.value:SetText(place.value)
            -- The player stands out where they stand: "here".
            UI.Ink(row.name, place.own and "accent" or "text")
            UI.Ink(row.value, place.own and "accent" or "textDim")
        end
    end
end

function UI.RankingBoard(parent)
    local board = CreateFrame("Frame", nil, parent)
    board.note = UI.Text(board, 12, "textMuted")
    board.note:SetPoint("TOPLEFT")
    board.cells = {}

    function board:SetModel(model, width)
        local y = 0
        self.note:SetShown(model.note ~= nil)
        if model.note then
            self.note:SetWidth(width)
            self.note:SetText(model.note)
            y = math.ceil(self.note:GetStringHeight()) + 14
        end
        local cellWidth = math.floor((width - GAP) / 2)
        for index, category in ipairs(model.categories) do
            local cell = self.cells[index]
            if not cell then
                cell = Cell(self)
                self.cells[index] = cell
            end
            local column, line = (index - 1) % 2, math.floor((index - 1) / 2)
            cell:SetSize(cellWidth, CELL)
            cell:ClearAllPoints()
            cell:SetPoint("TOPLEFT", self, "TOPLEFT", column * (cellWidth + GAP), -(y + line * (CELL + GAP)))
            Fill(cell, category)
            cell:Show()
        end
        for index = #model.categories + 1, #self.cells do
            self.cells[index]:Hide()
        end
        local lines = math.ceil(#model.categories / 2)
        local height = y + lines * CELL + math.max(0, lines - 1) * GAP
        self:SetSize(width, math.max(1, height))
        return height
    end

    return board
end
