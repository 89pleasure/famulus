-- Dates and session headings shared by the chronicle and fellowship books.

local _, ns = ...
local L = ns.L
local Sessions = {}
ns.UI.BookSessions = Sessions

function Sessions.DayKey(timestamp)
    return date("%Y-%m-%d", timestamp)
end

-- "Today", "Yesterday" or the date of a day key ("2026-11-19") in the
-- chosen format.
function Sessions.DayTitle(key, today, yesterday)
    if key == today then
        return L.c_today
    elseif key == yesterday then
        return L.c_yesterday
    end
    local year, month, day = string.match(key, "^(%d+)-(%d+)-(%d+)$")
    if not year then
        return key
    end
    return ns.FormatDate(year, month, day)
end

-- A chapter is a session of play: a pause this long begins the next one.
Sessions.GAP = 2 * 3600
-- Until five in the morning it is still the night of the day before.
local NIGHT_SHIFT = 5 * 3600

-- What a session that began at `timestamp` is called: "This evening",
-- "Yesterday afternoon", or for an older one "Sunday night" and its date.
local function SessionTitle(timestamp, now)
    local hour = tonumber(date("%H", timestamp)) or 12
    local part = hour < 5 and "night" or hour < 11 and "morning" or hour < 14 and "midday"
        or hour < 18 and "afternoon" or hour < 23 and "evening" or "night"
    local day = timestamp - NIGHT_SHIFT
    local key = Sessions.DayKey(day)
    if key == Sessions.DayKey(now - NIGHT_SHIFT) then
        return L["c_when_today_" .. part]
    elseif key == Sessions.DayKey(now - NIGHT_SHIFT - 86400) then
        return L["c_when_yesterday_" .. part]
    end
    return L["c_when_day_" .. part]:format(L["c_weekday_" .. date("%w", day)]), Sessions.DayTitle(key)
end

-- Names a chapter for the session from `from` to `to`: its title, and
-- left of it the date of an older one, else the times.
function Sessions.SetHeading(chapter, from, to, now)
    local title, day = SessionTitle(from, now)
    local first, last = ns.FormatTime(from), ns.FormatTime(to)
    chapter.title = title
    chapter.small = day or (first == last and first or L.c_ch_span:format(first, last))
end
