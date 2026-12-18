-- Developer auditions only. Never stop or mute sounds started by other UI.
local _, ns = ...
local SoundService = {}
ns.SoundService = SoundService

local function Valid(id)
    return type(id) == "number" and id > 0 and id <= 2147483647 and id % 1 == 0
end

function SoundService.Favorites()
    if type(ns.global.soundFavorites) ~= "table" then ns.global.soundFavorites = {} end
    return ns.global.soundFavorites
end

local function Normalize(text)
    return (ns.Lower(text):gsub("[%s_%-]", ""))
end

function SoundService.Search(query, onlyFavorites)
    local favorites, byID, matches = SoundService.Favorites(), {}, {}
    local hidden = {}
    local short = ns.global.shortSounds or {}
    local direct = query:match("^%d+$") and tonumber(query)
    local needle = Normalize(query)
    local function Add(id, name)
        if not Valid(id) or (onlyFavorites and not favorites[id]) then return end
        if ns.global.hideShortSounds and (short[id] or name:find("CLICK", 1, true)) then
            hidden[id] = true
        end
        if direct then
            if direct ~= id then return end
        elseif needle ~= "" and not Normalize(name):find(needle, 1, true) then
            return
        end
        if not byID[id] or name < byID[id].name then
            byID[id] = { id = id, name = name }
        end
    end
    for id, name in pairs(SoundService.candidates) do Add(id, name) end
    if type(SOUNDKIT) == "table" then
        for name, id in pairs(SOUNDKIT) do
            if type(name) == "string" then Add(id, name) end
        end
    end
    for id in pairs(favorites) do
        if not byID[id] then Add(id, "SoundKit") end
    end
    if direct and not byID[direct] then Add(direct, "SoundKit") end
    for id, entry in pairs(byID) do
        if not hidden[id] then matches[#matches + 1] = entry end
    end
    table.sort(matches, function(a, b)
        local first, second = SoundService.candidates[a.id], SoundService.candidates[b.id]
        if (first ~= nil) ~= (second ~= nil) then return first ~= nil end
        return a.id < b.id
    end)
    return matches
end

local pending, handle, listener, started, current, refresh
local function Forget()
    if listener then listener:UnregisterEvent("SOUNDKIT_FINISHED") end
    handle, started, current, refresh = nil, nil, nil, nil
end

local function Finished(_, _, sound)
    if ns.IsSecret(sound) or sound ~= handle or not started then return end
    local id, elapsed, update = current, GetTime() - started, refresh
    Forget()
    local short = ns.global.shortSounds or {}
    short[id] = elapsed < 1 and true or nil
    ns.global.shortSounds = short
    if ns.global.hideShortSounds then update() end
end

function SoundService.Stop()
    if pending then pending:Cancel() end
    pending = nil
    local sound = handle
    Forget() -- StopSound can synchronously report a finish.
    if sound and StopSound then StopSound(sound) end
end

function SoundService.Preview(id, withClick, failed, update)
    SoundService.Stop()
    local function Play()
        pending = nil
        local ok, played, sound = pcall(PlaySound, id, "SFX", false, true)
        if not ok or not played then failed() return end
        handle = sound
        if not sound then return end
        if not listener then
            listener = CreateFrame("Frame")
            listener:SetScript("OnEvent", Finished)
        end
        started, current, refresh = GetTime(), id, update
        listener:RegisterEvent("SOUNDKIT_FINISHED")
    end
    if withClick and PlaySoundFile then
        local played, click = PlaySoundFile(ns.UI.Feed.SOUND, "SFX")
        if played then handle = click end
        pending = C_Timer.NewTimer(0.23, Play)
    else
        Play()
    end
end
