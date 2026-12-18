-- Only explicit clicks may address a letter or attach one verified stack.
local _, ns = ...
local UI, L, exchange = ns.UI, ns.L, ns.features.exchange
local WIDTH, GAP, HEADER, ROW = 312, 10, 64, 30
local panel, visiting, pending, attaching
local Queue

local function Usable(frame)
    return frame and frame.IsVisible and not (frame.IsForbidden and frame:IsForbidden())
end

local function Available()
    return visiting and Usable(MailFrame) and MailFrame:IsVisible()
        and (not OpenMailFrame or (Usable(OpenMailFrame) and not OpenMailFrame:IsVisible()))
end

local function Read(box)
    if not Usable(box) or not box.GetText then return end
    local value = box:GetText()
    if not ns.IsSecret(value) and type(value) == "string" then return value end
end

-- Check the complete draft before changing tabs, then again after Blizzard
-- and any other mailbox add-ons have finished their tab callbacks.
local function Inspect(name, attach)
    local frame = SendMailFrame
    if not Available() or not Usable(frame) or not Usable(SendMailNameEditBox)
        or (MailFrame.SendMail and MailFrame.SendMail ~= frame)
        or (frame.NameEditBox and frame.NameEditBox ~= SendMailNameEditBox)
        or not SendMailNameEditBox.SetText or not HasSendMailItem
        or type(ATTACHMENTS_MAX_SEND) ~= "number" or not SendMailMoney
        or not MoneyInputFrame_GetCopper or not SendMailCODButton or not SendMailCODButton.GetChecked
        then return nil, L.msg_mail_unavailable end
    local busy = C_Mail and C_Mail.IsCommandPending and C_Mail.IsCommandPending()
    local combat = InCombatLockdown()
    if ns.IsSecret(busy) or busy or ns.IsSecret(combat) or combat then return nil, L.msg_mail_unavailable end
    local recipient = Read(SendMailNameEditBox)
    if recipient ~= "" and recipient ~= name then return nil, L.msg_mail_draft end
    local money = MoneyInputFrame_GetCopper(SendMailMoney)
    local cod = SendMailCODButton:GetChecked()
    if ns.IsSecret(money) or money ~= 0 or ns.IsSecret(cod) or cod or frame.sendMode == "reply" then
        return nil, L.msg_mail_draft
    end
    if recipient == "" and (Read(SendMailSubjectEditBox) ~= "" or Read(SendMailBodyEditBox) ~= "") then
        return nil, L.msg_mail_draft
    end
    local free
    for slot = 1, ATTACHMENTS_MAX_SEND do
        local used = HasSendMailItem(slot)
        if ns.IsSecret(used) then return nil, L.msg_mail_unavailable end
        if used and recipient == "" then return nil, L.msg_mail_draft end
        if not used and not free then free = slot end
    end
    if attach and not free then return nil, L.msg_mail_full end
    return free or true
end

local function CursorEmpty()
    local kind = GetCursorInfo()
    return not ns.IsSecret(kind) and kind == nil
end

local function Held(id)
    local kind, held = GetCursorInfo()
    return not ns.IsSecret(kind) and kind == "item" and not ns.IsSecret(held) and held == id
end

local function Confirm(ticket, expired)
    if attaching ~= ticket then return end
    local ok, _, id, _, count = pcall(GetSendMailItem, ticket.slot)
    if ok and not ns.IsSecret(id) and not ns.IsSecret(count) and id == ticket.id and count == ticket.count then
        attaching = nil
    elseif expired then
        attaching = nil
        ns:Notify(L.msg_mail_check)
    end
end

local function Prepare(member, item, attach)
    local name = exchange.MailRecipient(member, item.id)
    if not name or attaching then return L.msg_mail_unavailable end
    if attach then
        if not C_Container or not C_Container.PickupContainerItem or not ClickSendMailItemButton
            or not GetSendMailItem or not GetCursorInfo or not ClearCursor then return L.msg_mail_unavailable end
        if not CursorEmpty() then return L.msg_mail_cursor end
        if not ns.ExchangeService.MailStackCurrent(item) then return L.msg_mail_check end
    end
    local slot, reason = Inspect(name, attach)
    if not slot then return reason end
    if not SendMailFrame:IsVisible() then
        if not MailFrameTab_OnClick then return L.msg_mail_unavailable end
        MailFrameTab_OnClick(nil, 2)
        slot, reason = Inspect(name, attach)
        if not slot then return reason end
    end
    if not SendMailFrame:IsVisible() or not SendMailNameEditBox:IsVisible()
        or exchange.MailRecipient(member, item.id) ~= name then return L.msg_mail_unavailable end
    if Read(SendMailNameEditBox) == "" then SendMailNameEditBox:SetText(name) end
    if Read(SendMailNameEditBox) ~= name then return L.msg_mail_draft end
    if not attach then return end
    slot, reason = Inspect(name, true)
    if not slot then return reason end
    if not CursorEmpty() or not ns.ExchangeService.MailStackCurrent(item)
        or exchange.MailRecipient(member, item.id) ~= name then return L.msg_mail_check end
    local source = item.source
    local ticket = { id = item.id, slot = slot, count = source.count }
    attaching = ticket
    local ok, placed = pcall(function()
        C_Container.PickupContainerItem(source.bag, source.slot)
        if attaching ~= ticket or not Held(item.id) or not SendMailFrame:IsVisible() or Read(SendMailNameEditBox) ~= name
            or Inspect(name, true) ~= slot then return false end
        ClickSendMailItemButton(slot, false)
        return true
    end)
    if Held(item.id) then
        pcall(ClearCursor)
        ok = false
    end
    if not ok or not placed then
        attaching = nil
        return L.msg_mail_check
    end
    if attaching == ticket then
        exchange:After(1.5, function() Confirm(ticket, true) end)
    end
end

local function Act(row, attach)
    if not row.member or not row:IsVisible() then return end
    local ok, reason = pcall(Prepare, row.member, row.stock, attach)
    if not ok then reason = L.msg_mail_unavailable end
    if reason then ns:Notify(reason) end
    if attach then Queue() end
end

local function Hide()
    if panel then
        panel:Hide()
        panel.rows = nil
    end
end

local function Close()
    visiting, pending, attaching = nil, nil, nil
    Hide()
    if panel then panel.scroll:ScrollToTop() end
end

local function NewRow(parent)
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(WIDTH - 40, ROW)
    row.line = UI.Line(row)
    row.line:SetPoint("TOPLEFT")
    row.line:SetPoint("TOPRIGHT")
    row.name = UI.Text(row, UI.fontSize.player, "text")
    row.name:SetPoint("LEFT", 0, -2)
    row.name:SetWidth(WIDTH - 40)
    row.name:SetWordWrap(false)
    row.item = UI.ExchangeItemButton(row, false, true)
    row.item:SetPoint("LEFT", 6, 0)
    row.item:SetSize(WIDTH - 46, ROW)
    row.item.label:SetWordWrap(false)
    UI.Ink(row.item.mark, "textDim")
    UI.SetFont(row.item.mark, UI.fontSize.metadata)
    row.hover = UI.Rect(row, "hover")
    row.hover:Hide()
    row.item.hover = UI.Rect(row.item, "hover")
    row.item.hover:Hide()
    row.attach = function() Act(row, true) end
    row:SetScript("OnClick", function(self) Act(self, false) end)
    row:SetScript("OnEnter", function(self)
        if self.member and self.fullName then
            self.hover:Fade(true)
            UI.ShowTip(self, L.ui_mail_address, self.fullName)
        elseif self.fullName and self.name:IsTruncated() then UI.ShowTip(self, nil, self.fullName) end
    end)
    row:SetScript("OnLeave", function(self) self.hover:Fade(false) UI.HideTip(self) end)
    row:SetScript("OnHide", function(self)
        self.hover:Hide()
        UI.HideTip(self)
        self.member, self.stock = nil, nil
        self.item.action, self.item.actionHint = nil, nil
        self.version = nil
    end)
    return row
end

-- A separate mouse target keeps the explanation independent of the attachment button.
local function Recommendation(item, show, inset)
    if not show or item.loading then
        if item.star then item.star:Hide() end
        return inset
    end
    if not item.star then
        local star = CreateFrame("Frame", nil, item)
        star:SetSize(UI.iconSize.action + UI.iconGap, ROW)
        star:EnableMouse(true)
        UI.Icon(star, "star", UI.iconSize.action, "accent"):SetPoint("CENTER")
        star:SetScript("OnEnter", function(self)
            UI.ShowTip(self, L.ui_exchange_legend_recommended_desc, L.ui_exchange_legend_recommended)
        end)
        star:SetScript("OnLeave", UI.HideTip)
        star:SetScript("OnHide", UI.HideTip)
        item.star = star
    end
    item.star:SetPoint("RIGHT", -inset + UI.iconGap / 2, 0)
    item.star:Show()
    return inset + item.star:GetWidth()
end

local function Bind(row, entry, index, member, stock, recipient)
    row:Hide()
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 0, -(index - 1) * ROW)
    row.line:SetShown(not entry.id and index > 1)
    row.name:SetShown(not entry.id)
    row.item:SetShown(entry.id ~= nil)
    row.member, row.stock = member, member and stock
    row.item.action, row.item.actionHint = nil, nil
    row:EnableMouse(not entry.id and member ~= nil)
    if entry.id then
        row.fullName = nil
        local count = ns.Plural("ui_exchange_count", entry.count):format(entry.count)
        row.item:Fill(entry, count, member and row.attach)
        row.item.demoMail = recipient and recipient.demo
        row.item.actionHint = member and ns.Plural("ui_mail_attach", entry.source.count):format(entry.source.count, member.name)
        local inset = Recommendation(row.item, recipient and entry.recommended == recipient, UI.TextWidth(row.item.mark) + 16)
        row.item.label:SetWidth(row.item:GetWidth() - UI.iconSize.boardItem - UI.iconGap - inset)
    else
        local name = ns.ExchangeService.DisplayName(entry)
        local status = entry.online and L.ui_mail_online or L.ui_mail_offline
        row.fullName = name .. " · " .. status
        row.name:SetText(row.fullName)
        UI.Ink(row.name, entry.online and "tooltipGuild" or "tooltipOffline")
    end
    row:Show()
end

local function Header(frame)
    UI.Surface(frame, "window", { border = "windowBorder" })
    local icon = UI.Icon(frame, "backpack", UI.iconSize.action, "accent")
    icon:SetPoint("TOPLEFT", 16, -15)
    frame.title = UI.Text(frame, UI.fontSize.detailTitle, "text", "heading")
    frame.title:SetPoint("LEFT", icon, "RIGHT", UI.iconGap, 0)
    frame.title:SetWidth(WIDTH - 86)
    frame.title:SetWordWrap(false)
    frame.note = UI.Text(frame, UI.fontSize.body, "textDim")
    frame.note:SetPoint("TOPLEFT", 16, -37)
    frame.note:SetWidth(WIDTH - 32)
    local line = UI.Line(frame)
    line:SetPoint("TOPLEFT", 1, -HEADER)
    line:SetPoint("TOPRIGHT", -1, -HEADER)
end

-- Draw the same recipient and item rows without a mailbox, scroll area or live controls.
function UI.MailAssistantPreview(parent)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetSize(WIDTH, HEADER + 2 * ROW + 10)
    Header(frame)
    UI.Icon(frame, "close", 12, "textMuted"):SetPoint("TOPRIGHT", -16, -16)
    local body = CreateFrame("Frame", nil, frame)
    body:SetPoint("TOPLEFT", 16, -HEADER)
    body:SetSize(WIDTH - 40, 2 * ROW)
    local member, stock = NewRow(body), NewRow(body)
    member:EnableMouse(false)
    stock:EnableMouse(false)
    stock.item:EnableMouse(false)
    function frame:Fill(person, sample)
        self.title:SetText(L.o_exchange_mail)
        self.note:SetText(L.ui_mail_bags)
        Bind(member, person, 1)
        Bind(stock, sample, 2)
    end
    return frame
end

local function Build()
    local frame = CreateFrame("Frame", nil, UIParent)
    frame:Hide()
    frame:SetFrameStrata("DIALOG")
    frame:EnableMouse(true)
    Header(frame)
    frame.close = UI.CloseButton(frame, Close, 24, -10, -10, 4)
    local scroll = UI.Scroll(frame)
    scroll:SetPoint("TOPLEFT", 16, -HEADER)
    frame.scroll = scroll
    -- Recycle only the rows intersecting the viewport, even for large guilds.
    local pool = {}
    function frame:UpdateViewport(top, height)
        if not self.rows then return end
        local first = math.min(#self.rows, math.floor(top / ROW) + 1)
        local last = math.min(#self.rows, math.ceil((top + height) / ROW))
        for i = first, last do
            local slot = i - first + 1
            local row = pool[slot] or NewRow(scroll.content)
            pool[slot] = row
            if row.version ~= self.version or row.index ~= i then
                local entry = self.rows[i]
                local member = entry.id and self.rows.recipients[i] or entry
                Bind(row, entry, i, not member.demo and member or nil, entry.id and entry or self.rows[i + 1], member)
                row.version, row.index = self.version, i
            end
        end
        for i = last - first + 2, #pool do
            pool[i].version = nil
            pool[i]:Hide()
        end
    end
    scroll.viewport = frame
    return frame
end

local function Position()
    local mail = MailFrame
    if not Available() or not mail.GetRight or not mail.GetLeft then return end
    local left, right = mail:GetLeft(), mail:GetRight()
    if ns.IsSecret(left) or ns.IsSecret(right) or not left or not right then return end
    local scale = mail:GetEffectiveScale() / UIParent:GetEffectiveScale()
    if right * scale + GAP + WIDTH <= UIParent:GetWidth() then return "TOPLEFT", "TOPRIGHT", GAP end
    if left * scale >= WIDTH + GAP then return "TOPRIGHT", "TOPLEFT", -GAP end
end

local function Refresh()
    local point, anchor, offset = Position()
    if not point then return Hide() end
    local rows, sample = exchange.MailRows()
    if not rows then return Hide() end
    panel = panel or Build()
    local height = math.min(#rows * ROW, 10 * ROW, UIParent:GetHeight() - HEADER - 32)
    if height < ROW then return Hide() end
    panel:ClearAllPoints()
    -- The visible top trim extends above the logical MailFrame anchor.
    panel:SetPoint(point, MailFrame, anchor, offset, 8 * MailFrame:GetEffectiveScale() / UIParent:GetEffectiveScale())
    panel:SetClampedToScreen(true)
    panel:SetSize(WIDTH, HEADER + height + 10)
    panel.title:SetText(sample and L.ui_mail_demo or L.o_exchange_mail)
    panel.note:SetText(L.ui_mail_bags)
    panel.version, panel.rows = (panel.version or 0) + 1, rows
    panel.scroll:SetSize(WIDTH - 40, height)
    panel.scroll:SetContentHeight(#rows * ROW)
    panel:Show()
end

Queue = function()
    if not visiting or pending then return end
    local ticket = {}
    pending = ticket
    exchange:After(0.08, function()
        if pending ~= ticket then return end
        pending = nil
        if Usable(MailFrame) then
            exchange:HookScript(MailFrame, "OnHide", Hide)
            exchange:HookScript(MailFrame, "OnShow", Queue)
            exchange:HookScript(MailFrame, "OnDragStop", Queue)
            exchange:HookScript(MailFrame, "OnMouseUp", Queue)
        end
        if Usable(OpenMailFrame) then
            exchange:HookScript(OpenMailFrame, "OnShow", Hide)
            exchange:HookScript(OpenMailFrame, "OnHide", Queue)
        end
        Refresh()
    end)
end

local function AttachmentChanged()
    if attaching then Confirm(attaching) end
    Queue()
end

local function Open()
    visiting = true
    Queue()
end

local function Configure()
    Close()
    if not exchange.enabled then return end
    if exchange:Get("mail") then
        exchange:RegisterEvent("MAIL_SHOW", Open)
        exchange:RegisterEvent("MAIL_CLOSED", Close)
        exchange:RegisterEvent("MAIL_SEND_INFO_UPDATE", AttachmentChanged)
        if Usable(MailFrame) and MailFrame:IsVisible() then Open() end
    else
        exchange:UnregisterEvent("MAIL_SHOW")
        exchange:UnregisterEvent("MAIL_CLOSED")
        exchange:UnregisterEvent("MAIL_SEND_INFO_UPDATE")
    end
end

ns:On("FEATURE_STATE", function(feature)
    if feature == exchange then Configure() end
end)
ns:On("OPTION_CHANGED", function(section, key)
    if section == "exchange" and key == "mail" then Configure() end
end)
ns:On("EXCHANGE_CHANGED", function(change)
    if change ~= "view" then Queue() end
end)
ns:On("LOCALE_CHANGED", Queue)
ns:On("ALIASES_CHANGED", Queue)
