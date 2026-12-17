-- Exercise the assistant through the rendered rows, including callbacks from
-- another mail add-on between checking a draft and picking up a stack.
return function(ns, mock, check, panel, stacks, message)
    local attachments, money, cod, pickups, sent = {}, 0, false, 0, 0
    local onTab, onPickup, reject, delay
    local pickup = C_Container.PickupContainerItem
    local kind, cursor = mock.state.cursorKind, mock.state.cursorID
    ClearCursor()
    SendMailFrame = CreateFrame("Frame", nil, MailFrame)
    SendMailFrame:Hide()
    local name = CreateFrame("EditBox", nil, SendMailFrame)
    MailFrame.SendMail, SendMailFrame.NameEditBox, SendMailNameEditBox = SendMailFrame, name, name
    SendMailSubjectEditBox = CreateFrame("EditBox", nil, SendMailFrame)
    SendMailBodyEditBox = CreateFrame("EditBox", nil, SendMailFrame)
    SendMailMoney = {}
    SendMailCODButton = { GetChecked = function() return cod end }
    MoneyInputFrame_GetCopper = function() return money end
    ATTACHMENTS_MAX_SEND = 2
    HasSendMailItem = function(i) return attachments[i] ~= nil end
    GetSendMailItem = function(i)
        local stack = attachments[i]
        if stack then return "Item", stack.itemID, nil, stack.stackCount end
    end
    MailFrameTab_OnClick = function(_, tab)
        check(tab == 2, "assistant selects the compose tab")
        SendMailFrame:Show()
        if onTab then onTab() end
    end
    SendMail = function() sent = sent + 1 end
    C_Container.PickupContainerItem = function(bag, slot)
        check(bag == 0 and slot == 1, "pick the first eligible carried stack")
        pickups = pickups + 1
        mock.state.cursorKind, mock.state.cursorID = "item", stacks[slot].itemID
        if onPickup then onPickup() end
    end
    ClickSendMailItemButton = function(slot, remove)
        check(not remove and not attachments[slot], "never replace an occupied attachment")
        if reject then return end
        attachments[slot] = stacks[1]
        ClearCursor()
        if not delay then mock.Fire("MAIL_SEND_INFO_UPDATE") end
    end
    local function row(index)
        for _, frame in ipairs(mock.frames) do
            if frame.parent == panel.scroll.content and frame.index == index and frame:IsVisible() then return frame end
        end
        error("missing mail row " .. index)
    end
    local colors, info = ColorManager, C_Item.GetItemInfo
    ColorManager = { GetColorDataForItemQuality = function(quality)
        if quality == 2 then return { r = 0, g = 1, b = 0 } end
    end }
    C_Item.GetItemInfo = function(id)
        if id == 4306 then return "Silk Cloth", nil, 2 end
        return info(id)
    end
    ns.AliasService.Set("Mira Dawn", "Sunny")
    mock.Advance(0.1)
    local person, item = row(1), row(2).item
    check(item.label:GetText() == "|cff00ff00Silk Cloth|r" and panel.mockPoint[5] == 8,
        "mail uses client quality colors and aligns with the visible trim")
    ColorManager, C_Item.GetItemInfo = colors, info
    message("1D~~")
    mock.Click(item)
    check(not SendMailFrame:IsVisible() and pickups == 0, "withdrawn request blocks clicks before a queued refresh")
    message("1D~3575,4306~2592")
    check(person.fullName:find("Sunny", 1, true) and item.actionHint:find("3x", 1, true)
        and item.mark:GetText() == "6x", "recipient alias and next stack size are separate from total stock")
    SendMailBodyEditBox:SetText("Unfinished")
    mock.Click(person)
    check(not SendMailFrame:IsVisible() and name:GetText() == "", "preserve an unaddressed draft")
    SendMailBodyEditBox:SetText("")
    onTab = function() name:SetText("Other Player") end
    mock.Click(item)
    check(name:GetText() == "Other Player" and pickups == 0, "respect another add-on filling the recipient")
    onTab = nil
    SendMailFrame:Hide()
    name:SetText("")
    mock.Click(person)
    check(SendMailFrame:IsVisible() and name:GetText() == "Mira Dawn" and pickups == 0,
        "name opens compose with the roster name only")
    mock.Click(row(3))
    mock.Click(row(4).item)
    check(name:GetText() == "Mira Dawn" and pickups == 0, "a second recipient cannot take over a draft")
    money = 1
    mock.Click(item)
    money, cod = 0, true
    mock.Click(item)
    cod = false
    mock.state.cursorKind, mock.state.cursorID = "item", 999
    mock.Click(item)
    check(mock.state.cursorID == 999 and pickups == 0, "money, COD and an occupied cursor block attachment")
    ClearCursor()
    stacks[1].stackCount = 1
    mock.Click(item)
    stacks[1].stackCount = 3
    stacks[1].isLocked = true
    mock.Click(item)
    stacks[1].isLocked = false
    mock.state.inCombat = true
    mock.Click(item)
    mock.state.inCombat = false
    check(pickups == 0, "refuse stale, locked and combat clicks")
    onPickup = function() name:SetText("Someone Else") end
    mock.Click(item)
    check(not GetCursorInfo() and not next(attachments), "return the held stack if the recipient changes")
    name:SetText("")
    onPickup, reject = nil, true
    mock.Click(item)
    check(not GetCursorInfo() and name:GetText() == "Mira Dawn" and not next(attachments),
        "item click fills the recipient and recovers a rejected stack")
    reject, delay = false, true
    attachments[1] = { itemID = 123, stackCount = 1 }
    SendMailSubjectEditBox:SetText("Existing subject")
    SendMailBodyEditBox:SetText("Existing body")
    mock.Click(item)
    check(attachments[1].itemID == 123 and attachments[2] == stacks[1]
        and SendMailSubjectEditBox:GetText() == "Existing subject" and SendMailBodyEditBox:GetText() == "Existing body",
        "attach one stack to the first free slot and preserve the matching draft")
    local before = pickups
    attachments[1] = nil
    mock.Click(item)
    check(pickups == before, "no double pickup while waiting for confirmation")
    mock.Fire("MAIL_SEND_INFO_UPDATE")
    delay = false
    mock.Click(item)
    mock.Click(item)
    check(pickups == before + 1 and sent == 0, "confirmation releases the lock, a full draft blocks, mail is never sent")
    ns.AliasService.Set("Mira Dawn", nil)
    mock.state.cursorKind, mock.state.cursorID = kind, cursor
    MailFrame.SendMail, SendMailFrame, SendMailNameEditBox, SendMailSubjectEditBox, SendMailBodyEditBox = nil
    SendMailMoney, SendMailCODButton, MoneyInputFrame_GetCopper, ATTACHMENTS_MAX_SEND = nil
    HasSendMailItem, GetSendMailItem, MailFrameTab_OnClick, ClickSendMailItemButton, SendMail = nil
    C_Container.PickupContainerItem = pickup
    mock.Advance(0.1)
end
