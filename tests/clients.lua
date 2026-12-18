-- Snapshot Lua globals before the first mock installs the client API.
local base = {}
for k, v in pairs(_G) do base[k] = v end

local function login(name, locale, previous)
    local env = {}
    for k, v in pairs(base) do env[k] = v end
    env._G = env
    env.loadfile = function(path)
        return setfenv(assert(loadfile(path)), env)
    end
    local client = env.loadfile("tests/wowmock.lua")()
    client.name = name
    client.state = {
        locale = locale, units = { player = { name = name } },
        guild = { { name = "Mira", online = true }, { name = "Borin", online = true } },
        professions = { { name = "Tailoring", id = 197, rank = 150 } },
        spells = {}, owned = { [2598] = 15 }, bank = { [2598] = 12 },
    }
    if previous then
        env.FamulusDB, env.FamulusCharDB = previous.ns.global, previous.ns.character
        client.now = previous.now
    end
    env.C_EventUtils = { IsEventValid = function(event) return event == "NEW_RECIPE_LEARNED" end }
    env.C_Item.GetItemInfoInstant = function(id)
        if id == 2598 then return id, nil, nil, nil, nil, 9, 2 end
        return id
    end
    env.C_Container.GetContainerNumSlots = function(bag) return bag == 0 and 1 or 0 end
    env.C_Container.GetContainerItemID = function() return 2598 end
    client.LoadAddon("Famulus", "Famulus")
    client.Fire("ADDON_LOADED", "Famulus")
    client.Fire("PLAYER_LOGIN")
    client.Fire("PLAYER_ENTERING_WORLD")
    return client
end

return function(check)
    local a, b = login("Mira", "deDE"), login("Borin", "frFR")
    local function deliver(sender, receiver)
        for _, packet in ipairs(sender.sent) do
            if packet.prefix == "FamulusTrade" then
                check(packet.chatType == "GUILD" and not packet.target, "exchange stays on the guild channel")
                receiver.Fire("CHAT_MSG_ADDON", packet.prefix, packet.text, packet.chatType, sender.name)
            elseif packet.prefix == "Famulus" and (packet.chatType == "GUILD"
                or packet.chatType == "WHISPER" and packet.target == receiver.name) then
                receiver.Fire("CHAT_MSG_ADDON", packet.prefix, packet.text, packet.chatType, sender.name)
            end
        end
        sender.sent = {}
    end
    local function settle(steps)
        for _ = 1, steps or 50 do
            a.Advance(0.2)
            b.Advance(0.2)
            deliver(a, b)
            deliver(b, a)
        end
        for _, client in ipairs({ a, b }) do
            check(not client.errors, table.concat(client.errors or {}, "\n"))
        end
    end
    local exchange = a.ns.features.exchange
    local function post()
        return b.ns.features.exchange.Data().posts.mira
    end
    settle()
    check(a.ns:GetLocaleCode() == "deDE" and b.ns:GetLocaleCode() == "frFR", "independent client languages")
    exchange.Save({ {}, {}, recipes = { 197 } }, exchange.Data())
    settle()
    check(post() and post().recipes[1] == 197 and b.ns.ExchangeService.HelpCount() == 1,
        "a new recipe request matches the other client's inventory")
    a.state.spells[2389] = true
    a.Fire("NEW_RECIPE_LEARNED", 2389)
    settle()
    check(post() and b.ns.RecipeSyncService.Known(post(), 197, 2598) and b.ns.ExchangeService.HelpCount() == 0,
        "learning the recipe removes the helper match")
    b.Fire("PLAYER_LOGOUT")
    b = login("Borin", "frFR", b)
    settle()
    check(post() and b.ns.RecipeSyncService.Known(post(), 197, 2598), "knowledge survives a recipient reload")
    exchange.Save({ { 2598 }, {}, recipes = { 197 } }, exchange.Data())
    settle()
    check(b.ns.ExchangeService.HelpCount() == 1, "an exact request overrides recipe knowledge")
    exchange.Save({ {}, {} }, exchange.Data())
    settle()
    check(not post() and b.ns.ExchangeService.HelpCount() == 0, "withdrawal clears requests and knowledge")

    local function offerHelp(mode)
        if mode ~= "default" then
            a, b = login("Mira", "deDE"), login("Borin", "frFR")
            settle()
        end
        if mode == "bar" then a.ns:SetOption("liveFeed", "display", "bar") end
        if mode == "muted" then a.ns:SetOption("liveFeed", "reaction", false) end
        if mode == "off" then a.ns:SetOption("sharing", "reactions", false) end
        a.ns.UI.Feed.Clear()
        b.ns.UI.Feed.Clear()
        a.Fire("PLAYER_DEAD")
        settle(10)
        local card = b.ns.UI.Feed.Shown()[1]
        local help = card and card.actionButtons[1]
        check(help and help:IsVisible() and help.reactionIcon == "help", "Borin can offer help after Mira dies: " .. mode)
        if not help then return end
        b.Click(help)
        settle(20)
        local received
        for _, entry in ipairs(a.ns.ChronicleService.Entries()) do
            if entry.k == "death" and entry.r then received = entry.r.Borin end
        end
        check(received == (mode ~= "off" and "help" or nil), "Mira's chronicle records help according to sharing: " .. mode)
        local offer = a.ns.UI.Feed.Shown()[1]
        if mode == "default" then
            check(offer and offer.title:GetText() == a.ns.L.c_reacted_help and offer:IsVisible()
                and offer.actionButtons[1].reactionIcon == "invite" and offer.actionButtons[2].reactionIcon == "chat",
                "Mira sees Borin's offer with invite and whisper actions")
        else
            check(not offer, "Mira's settings suppress the help card: " .. mode)
        end
    end
    for _, mode in ipairs({ "default", "bar", "muted", "off" }) do offerHelp(mode) end
end
