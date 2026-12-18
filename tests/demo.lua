-- Simulate UI reloads with fresh event handlers, keeping both saved tables.
return function(check)
    local account = { dataVersion = 10, seen = true, welcome = true, profile = {},
        aliases = { private = { name = "Private", alias = "Secret" } } }
    local general = { language = "deDE", accent = "mint", font = "inter", windowScale = 95 }
    local character = { dataVersion = 10, useCharacter = true, profile = { general = general },
        exchange = { guild = "Private", own = { { 123 }, {} }, posts = {} }, zones = { private = true } }
    local function Login()
        local client = dofile("tests/wowmock.lua")
        client.state = {
            units = { player = { name = "Private", surname = "Player" } },
            level = 17, zone = "Private Zone", playerGUID = "Player-1-PRIVATE",
            friends = { { name = "Private Friend", connected = true } },
            guildName = "Private", guild = { { name = "Private Guildmate", online = true } },
            bnFriends = { { battleTag = "Private#1234" } },
            owned = { [4306] = 123 }, bank = { [4306] = 456 },
        }
        FamulusDB, FamulusCharDB = account, character
        local addon = client.LoadAddon("Famulus", "Famulus")
        client.Fire("ADDON_LOADED", "Famulus")
        client.Fire("PLAYER_LOGIN")
        return addon, client
    end
    local original, initial = Login()
    check(not initial.errors, table.concat(initial.errors or {}, "\n"))
    local function snapshot(t)
        local copy = {}
        for key, value in pairs(t) do
            copy[key] = type(value) == "table" and snapshot(value) or value
        end
        return copy
    end
    local function unchanged(t, copy)
        if type(t) ~= "table" then return t == copy end
        if type(copy) ~= "table" then return false end
        for k, v in pairs(t) do if not unchanged(v, copy[k]) then return false end end
        for k in pairs(copy) do if t[k] == nil then return false end end
        return true
    end
    local savedAccount, savedCharacter = snapshot(account), snapshot(character)
    SlashCmdList.FAMULUS("demo")
    check(character.demoNext and not original.demoMode, "demo is armed only for the next load")
    SlashCmdList.FAMULUS("demo")
    check(not character.demoNext, "a second command cancels the request")
    SlashCmdList.FAMULUS("demo")
    local ns, client = Login()
    check(client.ActiveTimers() == 0 and client.CountOnUpdateFrames() == 0,
        "demo login schedules no idle work")
    check(ns.demoMode and not character.demoNext and ns.global ~= account and ns.character ~= character
        and FamulusDB == account and FamulusCharDB == character, "saved globals never point at demo tables")
    check(ns:GetLocaleCode() == "deDE" and ns:GetOption("general", "accent") == "mint"
        and ns:GetOption("general", "font") == "inter" and ns:GetOption("general", "windowScale") == 95,
        "demo copies appearance from the active character profile")
    check(not ns.AliasService.Get("Private") and ns.AliasService.Count() == 4 and not ns.character.exchange
        and not ns.character.zones and #ns.ChronicleService.Entries() > 0 and #ns.FellowService.Groups() > 0,
        "only sample aliases, chronicle and fellows are loaded")
    local ready, exchange = ns.features.readiness, ns.features.exchange
    local zone, level = ns.NearbyService.Here()
    check(zone == "Tanaris" and level == 40 and ready.Own().owner ~= client.state.playerGUID,
        "nearby and readiness use only the demo character")
    local stage = ns.UI.Previews.Stage(UIParent, 520, 200)
    ns.UI.Previews.Show(stage, "profile")
    check(stage.scenes.profile.boxes[2].label:GetText():find("Rowan", 1, true),
        "profile preview hides the real player name")
    stage:Hide()
    ns.AliasService.Set("Test#1234", "Test")
    check(not ns.features.accountAliases.events.BN_FRIEND_INFO_CHANGED and GuildyAPI.refreshes == 0,
        "demo aliases do not wake Battle.net listeners or refresh Guildy")
    ns.AliasService.Set("Test#1234", nil)
    local online = ns.SocialService.Online()
    local circle = ns.SocialService.Circle()
    check(not online("Private Friend") and not online("Private Guildmate") and not circle(nil, nil, "Private#1234")
        and online(ns.FellowService.SamplePerson(1).name) and not ns.SocialService.GuildName(),
        "only fictional contacts are visible")
    check(ns.ChronicleService.Character() == "Rowan Oakheart" and ns.ProfessionService.List()[1].skill == 197,
        "demo uses a fictional character and professions")
    check(ready.CountOthers() == 5 and ready.Own() and ready.Own().dungeon == 34, "sample plan has a match")
    local data, people = exchange.View()
    local function hoverItem(bag, id, args)
        id = id or 4306
        local lines, add = {}, rawget(GameTooltip, "AddLine")
        local info, indices = C_Container.GetContainerItemInfo, Enum.BagIndex
        Enum.BagIndex = { CharacterBankTab_1 = 6, CharacterBankTab_9 = 14, AccountBankTab_1 = 15 }
        C_Container.GetContainerItemInfo = function(container, slot)
            assert(container == bag and slot == 1)
            return { itemID = id, isBound = false }
        end
        GameTooltip.AddLine = function(_, line) lines[#lines + 1] = line end
        client.state.tooltipInfo = { getterName = "GetBagItem", getterArgs = args or { bag, 1 } }
        for _, hook in ipairs(TooltipDataProcessor.postCalls) do
            if hook.dataType == Enum.TooltipDataType.Item then hook.fn(GameTooltip, { id = id }) end
        end
        client.state.tooltipInfo = nil
        GameTooltip.AddLine, C_Container.GetContainerItemInfo, Enum.BagIndex = add, info, indices
        return table.concat(lines, "\n")
    end
    local silkTip = hoverItem(0)
    check(not silkTip:find(ns.L.tt_exchange_wanted, 1, true) and silkTip:find(ns.L.tt_exchange_offered, 1, true)
        and silkTip:find(people[3].name, 1, true) and not silkTip:find("Private", 1, true),
        "isolated demo bag tooltips only show fictional offers for requested cloth")
    check(hoverItem(6) == silkTip and hoverItem(15) == "", "demo bank tooltips exclude account tabs")
    local original = data.own
    local wanted = ns.L.tt_exchange_wanted .. "\n" .. ns.UI.exchangeBullet .. people[2].name
    check(hoverItem(0, 3575) == wanted, "only Borin appears before requesting iron bars")
    check(exchange.Save({ { 2592, 4306, 3575 }, { 2450 }, recipes = { 197 } }, data),
        "move iron bars from offers to requests in the isolated demo")
    local iron = ns.L.tt_exchange_offered .. "\n" .. ns.UI.exchangeBullet .. people[5].name
    check(hoverItem(0, 3575) == iron, "only Tomas appears immediately after saving")
    ns:SetOption("exchange", "offersOnly", false)
    check(hoverItem(0, 3575) == wanted .. "\n" .. iron, "disabling the filter restores Borin")
    ns:SetOption("exchange", "offersOnly", true)
    local packed, previous = newproxy(), SafeUnpack
    SafeUnpack = function(args)
        assert(args == packed)
        return 0, 1
    end
    local tip = hoverItem(0, 3575, packed)
    SafeUnpack = previous
    check(tip == iron, "opaque bag arguments still show Tomas")
    exchange.Save(original, data)
    local recipe = hoverItem(6, 2598)
    check(recipe == hoverItem(0, 2598) and recipe:find(ns.UI.media.star, 1, true)
        and recipe:find(ns.L.tt_exchange_offered, 1, true),
        "profession requests keep the recommendation and offer in both containers")
    exchange.Save({ { 2598 }, {} }, data)
    check(hoverItem(6, 2598) == recipe, "an exact pattern request retains the same recommendation")
    exchange.Save(original, data)
    local winners = { [2881] = 6, [2882] = 1, [2408] = 3, [4299] = 4, [4301] = 4, [2598] = 2 }
    client.state.itemNames, client.state.itemIcons = {}, {}
    for id, stock in pairs(data.stock) do
        if stock.skill then
            client.state.itemNames[id], client.state.itemIcons[id] = "Recipe " .. id, 132905
            check(ns.RecipeService.RequiredRank(stock.skill, id) ~= nil, "demo recipe matches the catalog " .. id)
        end
    end
    local cards, item = ns.ExchangeService.Model(data, people, 1, "")
    check(#cards == 6 and item(4306).stock.total == 20, "sample exchange includes simulated bag and bank counts")
    MailFrame = CreateFrame("Frame", nil, UIParent)
    MailFrame.GetLeft = function() return 20 end
    MailFrame.GetRight = function() return 440 end
    ns:SetOption("exchange", "mail", true)
    client.Fire("MAIL_SHOW")
    client.Advance(0.1)
    local assistant
    for _, frame in ipairs(client.frames) do
        if frame.mockPoint and frame.mockPoint[2] == MailFrame then assistant = frame end
    end
    check(assistant and assistant:IsVisible(), "mail can be enabled in the isolated demo")
    ns:SetOption("exchange", "tooltips", false)
    client.Advance(0.1)
    local previewLines = 0
    exchange.DemoItemTooltip({ AddLine = function() previewLines = previewLines + 1 end }, 2598)
    check(previewLines == 0 and hoverItem(0, 2598) == "" and hoverItem(6, 2598) == ""
        and assistant:IsVisible() and exchange.events.MAIL_SHOW and #exchange.MailRows() > 0,
        "turning off demo tooltip additions leaves the mail assistant and its recipients active")
    ns:SetOption("exchange", "tooltips", true)
    check(hoverItem(6, 2598) == recipe, "demo recipe recommendations return on the next hover")
    client.Fire("PLAYER_ENTERING_WORLD")
    client.Fire("GUILD_ROSTER_UPDATE")
    client.Fire("FRIENDLIST_UPDATE")
    client.Fire("CHAT_MSG_ADDON", "FamulusTrade", "1H~4306~", "GUILD", "Private Guildmate")
    ns:ToggleOptions()
    for i, code in ipairs(ns:GetLocaleCodes()) do
        ns:SetOption("general", "language", code)
        ns:SetOption("general", "accent", ns.UI.accents[i])
        ns:SetOption("general", "font", i % 2 == 0 and "inter" or "openSans")
        for _, page in ipairs({ "chronicle", "exchange", "readiness", "campfire", "aliases" }) do
            ns.UI.Options.SelectPage(page)
            client.Advance(0.1)
        end
        check(ready.CountOthers() == 5 and ready.Of(ns.FellowService.SamplePerson(1).name)
            and ns.AliasService.Count() == 4, "localized samples stay distinct in " .. code)
        local sample, silk = false, false
        for _, row in ipairs(assistant.rows) do
            if row.name == ns.FellowService.SamplePerson(1).name then sample = true end
            if row.id == 4306 then silk = row.count == 8 end
        end
        check(assistant.title:GetText() == ns.L.ui_mail_demo and assistant.note:GetText() == ns.L.ui_mail_bags
            and sample and silk, "localized mail uses sample names and only carried demo stock in " .. code)
        local _, localized = exchange.View()
        local stars, mailStars = 0, 0
        for _, card in ipairs(ns.ExchangeService.Model(data, localized, 1)) do
            for _, request in ipairs(card[1]) do
                for _, id in ipairs(request.recommendedRecipes or {}) do
                    check(card.member == localized[winners[id]], "correct demo board recipient for " .. id .. " in " .. code)
                    stars = stars + 1
                end
            end
        end
        for index, row in ipairs(assistant.rows) do
            if row.id == 4301 then error("bank-only recipe in demo mail") end
            if row.recommended and row.recommended == assistant.rows.recipients[index] then
                check(row.recommended == localized[winners[row.id]], "matching mail recipient in " .. code)
                mailStars = mailStars + 1
            end
        end
        check(stars == 6 and mailStars == 5, "only the board recommends the bank pattern in " .. code)
        local item
        for _, row in ipairs(client.frames) do
            if row.parent == assistant.scroll.content and row.index and row:IsVisible()
                and assistant.rows[row.index].id == 2598 then item = row.item end
        end
        local lines, ink, setItem, add = {}, {}, rawget(GameTooltip, "SetItemByID"), rawget(GameTooltip, "AddLine")
        GameTooltip.SetItemByID = function() end
        GameTooltip.AddLine = function(_, line, r, g, b)
            lines[#lines + 1] = line
            ink[#lines] = { r, g, b }
        end
        item.scripts.OnEnter(item)
        item.scripts.OnLeave(item)
        GameTooltip.SetItemByID, GameTooltip.AddLine = setItem, add
        check(#lines == 4 and lines[3] == ns.L.tt_exchange_offered
            and lines[4]:find(localized[3].name, 1, true), "demo recipe offers follow the selected language in " .. code)
        for channel = 1, 3 do
            check(ink[1][channel] == ns.UI.colors.success[channel] and ink[3][channel] == ns.UI.colors.accent[channel],
                "request and offer headings follow " .. ns.UI.accents[i])
        end
        check(lines[2]:find(":12:12:", 1, true)
            and lines[4]:find("|T" .. ns.UI.media.bullet .. ":12:12|t ", 1, true) == 1,
            "mail shows equal marker widths without a second recommendation explanation in " .. code)
        item.star.scripts.OnEnter(item.star)
        client.Advance(0.2)
        check(ns.UI.tip.owner == item.star and ns.UI.tip.note:GetText() == ns.L.ui_exchange_legend_recommended_desc
            and ns.UI.tip.text:GetText() == ns.L.ui_exchange_legend_recommended, "localized star hover in " .. code)
        item.star.scripts.OnLeave(item.star)
        check(item.star:IsVisible() and not item.action and lines[1] == ns.L.tt_exchange_wanted
            and lines[2]:find(localized[winners[item.id]].name, 1, true) and lines[2]:find(ns.UI.media.star, 1, true)
            and lines[2]:find(ns.L["ui_exchange_job_" .. data.stock[item.id].skill], 1, true),
            "read-only mail previews the localized bag recommendation without real inventory in " .. code)
    end
    ns:SetUseCharacterProfile(true)
    client.Advance(0.1)
    check(assistant:IsVisible() and exchange.events.MAIL_SHOW, "first character profile copies the mail preference")
    ns:SetOption("exchange", "mail", false)
    ns:SetUseCharacterProfile(false)
    client.Advance(0.1)
    check(assistant:IsVisible(), "returning to the account restores the enabled assistant")
    ns:SetUseCharacterProfile(true)
    client.Advance(0.1)
    check(not assistant:IsShown() and not exchange.events.MAIL_SHOW, "existing character profile keeps mail disabled")
    MailFrame = nil
    ns:SetOption("general", "language", "enUS")
    local englishTip = hoverItem(0)
    check(englishTip:find("Offered by:", 1, true) and englishTip ~= silkTip, "demo bag tooltips follow language changes")
    ns:SetOption("exchange", "enabled", false)
    check(hoverItem(0) == "", "disabled demo exchange leaves tooltips alone")
    ns:SetOption("exchange", "enabled", true)
    check(hoverItem(0) == englishTip and englishTip ~= "", "re-enabling the demo restores exactly one tooltip block")
    ready.End()
    ns.UI.Options.SelectPage("readiness")
    client.Advance(0.1)
    check(ready.ticker ~= nil, "the age clock runs for visible sample plans")
    ns:ToggleOptions()
    client.Advance(12)
    check(client.ActiveTimers() == 0 and client.CountOnUpdateFrames() == 0,
        "closing all five demo views leaves no timers or visible update handlers")
    client.Fire("PLAYER_LOGOUT")
    client.Advance(10)
    check(#client.attempts == 0 and #client.said == 0 and not ns.features.sharing.events.CHAT_MSG_ADDON
        and not exchange.events.CHAT_MSG_ADDON and client.count("BNGetNumFriends") == 0
        and client.count("C_ChatInfo.RegisterAddonMessagePrefix") == 0,
        "no addon messages, live roster requests or network listeners in demo mode")
    check(not client.errors, table.concat(client.errors or {}, "\n"))
    check(unchanged(account, savedAccount) and unchanged(character, savedCharacter),
        "demo edits and logout leave both saved tables alone")
    local restored, final = Login()
    check(not final.errors, table.concat(final.errors or {}, "\n"))
    check(not restored.demoMode and restored.global == account and restored.character == character
        and restored.AliasService.Get("Private") == "Secret" and restored.AliasService.Count() == 1
        and restored:UsesCharacterProfile(), "next reload restores the real account and character")
end
