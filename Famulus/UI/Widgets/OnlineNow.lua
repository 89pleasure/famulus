-- Who of the player's friends and guild is playing right now: a short list
-- for the room the sidebar leaves below the three areas. UI/Window/Sidebar.lua
-- fills it from NearbyService. A click anywhere on it calls onClick.
--
--   local block = UI.OnlineNow(parent, width, onClick)
--   block:Set({ title = "Online now", count = "4",
--       people = { { label = "Lena", class = "MAGE", place = "Duskwood", here = true,
--                    ready = true } },  -- ready: up for something (a flame)
--       more = "+2 more" })
--   block:Set({ title = "Online now", note = "Nobody is playing right now." })
--
-- At most UI.ONLINE_MOST people; rows are made when first needed.

local _, ns = ...
local UI = ns.UI

local TITLE = 22 -- the title's row
local ROW = 26 -- a person
local ICON = 18
local PAD = 10 -- left and right inside the block
local FIRE = 12 -- the flame of someone up for something
UI.ONLINE_MOST = 5

local function Row(block, index)
    local row = block.rows[index]
    if row then
        return row
    end
    row = CreateFrame("Frame", nil, block)
    row:SetSize(block.width, ROW)
    row.icon = UI.ClassIcon(row, ICON)
    row.icon:SetPoint("LEFT", PAD, 0)
    row.initial = UI.Text(row, 11, "textMuted", "semibold")
    row.initial:SetPoint("CENTER", row, "LEFT", PAD + ICON / 2, 0)
    row.initial:SetJustifyH("CENTER")
    row.label = UI.Text(row, 12, "text", "medium")
    row.label:SetPoint("LEFT", PAD + ICON + 8, 0)
    row.label:SetWordWrap(false)
    row.place = UI.Text(row, 11, "textMuted")
    row.place:SetPoint("RIGHT", -PAD, 0)
    row.place:SetJustifyH("RIGHT")
    row.place:SetWordWrap(false)
    -- Up for something (readiness): a small flame before the place.
    row.ready = UI.Icon(row, "fire", FIRE, "accent")
    row.ready:SetPoint("RIGHT", row.place, "LEFT", -4, 0)
    block.rows[index] = row
    return row
end

function UI.OnlineNow(parent, width, onClick)
    local block = CreateFrame("Button", nil, parent)
    block:SetWidth(width)
    block.width = width
    block.rows = {}
    block.hover = UI.Rect(block, "hover")
    block.hover:Hide()
    block:SetScript("OnEnter", function(self)
        self.hover:Fade(true)
    end)
    block:SetScript("OnLeave", function(self)
        self.hover:Fade(false)
    end)
    block:SetScript("OnClick", function()
        onClick()
    end)

    block.head = UI.Text(block, 11, "textMuted", "medium")
    block.head:SetPoint("TOPLEFT", PAD, -6)
    block.count = UI.Text(block, 11, "textMuted", "medium")
    block.count:SetPoint("TOPRIGHT", -PAD, -6)
    block.count:SetJustifyH("RIGHT")
    block.line = UI.Text(block, 11, "textMuted")
    block.line:SetPoint("TOPLEFT", PAD, -TITLE)
    block.line:SetWidth(width - PAD * 2)
    block.line:SetSpacing(2)
    block.more = UI.Text(block, 11, "textMuted")
    block.more:SetWordWrap(false)

    function block:Set(spec)
        self.head:SetText(spec.title or "")
        self.count:SetText(spec.count or "")
        local people = spec.people or {}
        local y = TITLE
        for index = 1, math.max(#people, #self.rows) do
            local person = people[index]
            if person then
                local row = Row(self, index)
                local known = UI.SetClass(row.icon, person.class)
                row.initial:SetShown(not known)
                row.initial:SetText(known and "" or UI.Initial(person.label))
                row.label:SetText(person.label)
                row.place:SetText(person.place or "")
                UI.Ink(row.place, person.here and "accent" or "textMuted")
                -- The place takes what it needs, at most half; the name the rest.
                local room = self.width - PAD * 2 - ICON - 8
                row.place:SetWidth(0)
                local placeWidth = math.min(UI.TextWidth(row.place), room / 2)
                row.place:SetWidth(placeWidth)
                row.ready:SetShown(person.ready == true)
                row.label:SetWidth(room - placeWidth - 8 - (person.ready and FIRE + 4 or 0))
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", 0, -y)
                row:Show()
                y = y + ROW
            elseif self.rows[index] then
                self.rows[index]:Hide()
            end
        end
        self.line:SetShown(spec.note ~= nil)
        self.line:SetText(spec.note or "")
        if spec.note then
            y = y + self.line:GetStringHeight() + 4
        end
        self.more:SetShown(spec.more ~= nil)
        self.more:SetText(spec.more or "")
        if spec.more then
            self.more:ClearAllPoints()
            self.more:SetPoint("TOPLEFT", PAD + ICON + 8, -(y + 2))
            y = y + 20
        end
        self:SetHeight(y + 6)
    end
    return block
end
