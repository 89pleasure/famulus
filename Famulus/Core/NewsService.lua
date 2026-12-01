-- What is new: no window after an update. Once per account a card in the
-- live feed says that there is news (its button opens it), and until the
-- player has looked, a dot on the minimap button and on "About" in the window.
-- The news itself is a card at the top of the About page (UI/Window/News.lua).
--
-- The texts (ui_news_<n>_t, ui_news_<n>) and their ICONS are written anew for
-- a release that brings news, and RELEASE names it; a release without news leaves them, and
-- whoever already looked sees nothing. Saved account-wide in FamulusDB.news:
-- { card = release, read = release }. A new install has seen it all (the
-- welcome page tells it), a build by hand ("dev") shows nothing by itself.

local _, ns = ...

local News = {}
ns.NewsService = News

News.RELEASE = "0.6.0"
-- One per piece of news, its icon (a name from UI.media): ui_news_1 … ui_news_<n>.
News.ICONS = { "help", "sparkle", "people" }
News.COUNT = #News.ICONS
local DELAY = 8 -- seconds after login, so the card does not go under in the loading screen
local SECONDS = 12 -- the card stays as long as the feed's longest

local function Saved()
    local db = ns.global
    if type(db.news) ~= "table" then
        db.news = {}
    end
    return db.news
end

function News.Unread()
    return ns.global ~= nil and ns.version ~= "dev" and Saved().read ~= News.RELEASE
end

function News.MarkRead()
    if News.Unread() then
        Saved().read = News.RELEASE
        ns:Fire("NEWS_READ")
    end
end

-- What the card on About shows (UI.NewsCard), in the language of the moment.
function News.Model()
    local L, items = ns.L, {}
    for index, icon in ipairs(News.ICONS) do
        items[index] = { icon = icon, title = L["ui_news_" .. index .. "_t"], text = L["ui_news_" .. index] }
    end
    return { release = News.RELEASE, items = items }
end

local function NotGiven()
    return false
end

-- A card of Famulus itself: whose (Famulus and the release) and what. Its
-- button opens the window on About; it is never "given", so the card stays.
local function Card(release, title, detail)
    return {
        kind = "news",
        texture = ns.UI.media.logoRound,
        chip = { text = "Famulus " .. release },
        title = title,
        detail = detail,
        reaction = { icon = "info", label = ns.L.ui_news_view, given = NotGiven, give = function()
            ns:ShowNews()
        end },
    }
end

-- The news card: how many, and where to find them.
function News.Story()
    local L = ns.L
    return Card(News.RELEASE, ns.Plural("ui_news_card", News.COUNT):format(News.COUNT),
        L.ui_news_card_detail:format(L.cat_about))
end

-- Shows the card (also /fam news), or story, even with the live feed off:
-- news of Famulus itself is no friend's event. Its options then do not apply
-- ("keep" is set only while it runs); only its sound switch is asked.
function News.ShowCard(story)
    local feed = ns.features.liveFeed
    local Feed = ns.UI and ns.UI.Feed
    if not (feed and Feed) then
        return false
    end
    Feed.Show(story or News.Story(), SECONDS)
    feed:Chime()
    return true
end

-- At login: the card once, if there is news the player has not seen.
function News.Check()
    if not News.Unread() or Saved().card == News.RELEASE then
        return
    end
    C_Timer.After(DELAY, function()
        if News.Unread() and News.ShowCard() then
            Saved().card = News.RELEASE
        end
    end)
end

---------------------------------------------------------------------------
-- A newer release. The client cannot reach the internet, so friends and guild
-- members with Famulus tell it: their greetings carry their release
-- (Modules/Chronicle/SharingCodecService.lua). Only plain releases count,
-- never an alpha, a beta or "dev"; a player who runs "dev" hears of none.
-- Announced once two different players tell the same one, so a single
-- changed addon cannot claim one; once per release per account
-- (FamulusDB.news.update).
---------------------------------------------------------------------------

local REPORTS = 2
-- This session only: release -> { [key] = true }, release -> how many keys,
-- and the newest release told by REPORTS.
local heard, voices, best = {}, {}, nil

-- The numbers of a release ("0.10.0" -> { 0, 10, 0 }); nil for anything else.
local function Parts(version)
    local a, b, c = string.match(type(version) == "string" and version or "", "^(%d+)%.(%d+)%.(%d+)$")
    return a and { tonumber(a), tonumber(b), tonumber(c) } or nil
end

local function Before(a, b)
    for i = 1, 3 do
        if a[i] ~= b[i] then
            return a[i] < b[i]
        end
    end
    return false
end

-- Whether release is newer than installed. A release is newer than its own
-- alphas and betas ("0.4.0" than "0.4.0-alpha.2"), not than an older release.
function News.IsNewer(release, installed)
    local new = Parts(release)
    local base, pre = string.match(type(installed) == "string" and installed or "", "^(%d+%.%d+%.%d+)(.*)$")
    local own = Parts(base)
    if not (new and own) then
        return false
    end
    return Before(own, new) or (pre ~= "" and not Before(new, own))
end

-- The newer release the card told of, while it is newer than what runs.
function News.Available()
    local saved = ns.global and ns.global.news
    local told = type(saved) == "table" and saved.update or nil
    if News.IsNewer(told, ns.version) then
        return told
    end
end

local function Told(release)
    local told = Saved().update
    return told ~= nil and not News.IsNewer(release, told)
end

-- The card of a newer release; About says where to get it.
function News.UpdateStory(release)
    local L = ns.L
    return Card(release, L.ui_update_card, L.ui_update_card_detail:format(ns.version, L.cat_about))
end

-- Shows the newest release told often enough, not the one whose timer
-- fired: after a release a guild runs several, which came in the same burst.
local function ShowUpdate()
    if not best or Told(best) then
        return
    end
    if InCombatLockdown() then
        C_Timer.After(DELAY, ShowUpdate)
        return
    end
    if News.ShowCard(News.UpdateStory(best)) then
        Saved().update = best
    end
end

-- A friend or guild member (key) runs release: untrusted, whatever they sent.
-- shortcut: key is a character, so one person's alt is a second voice; fine
-- while the worst a forger gets is one card with a wrong number.
function News.Heard(release, key)
    if not ns.global or not News.IsNewer(release, ns.version) or Told(release) then
        return
    end
    local who = heard[release] or {}
    heard[release] = who
    if who[key] then
        return
    end
    who[key], voices[release] = true, (voices[release] or 0) + 1
    if voices[release] == REPORTS and not (best and News.IsNewer(best, release)) then
        best = release
        -- Later, as the news card: greetings come at login, under the loading screen.
        C_Timer.After(DELAY, ShowUpdate)
    end
end

-- Before login: FamulusDB.seen is still missing on a new install.
ns:On("DATABASE_READY", function()
    if not ns.global.seen then
        Saved().card, Saved().read = News.RELEASE, News.RELEASE
    end
end)
ns:On("LOGIN", News.Check)

-- At every login and /reload one line: the version, a newer release friends
-- told of in an earlier session, and where to give feedback.
ns:On("LOGIN", function()
    local L, newer = ns.L, News.Available()
    local text = L.msg_login:format(ns.version)
    if newer then
        text = text .. " " .. L.msg_login_newer:format(newer)
    end
    ns:Notify(text)
end)
