-- Shared stage for the live previews in the settings and welcome pages.
-- Scene definitions and drawing helpers live in UI/Previews/.
-- A scene is built on first use and kept on its stage. Its animations run
-- while it is visible.
--
--   feature.preview = "feed"                 -- the entry's scene
--   UI.Previews.Stage(parent, width, height) -- the frame scenes are drawn on
--   UI.Previews.Show(stage, name)            -- false if there is no such scene
--   UI.Previews.Focus(stage, key)            -- the option pointed at, or nil
--   UI.Previews.Refresh(stage)               -- after a setting changed
--   UI.Previews.Has(name)                    -- whether there is such a scene
--   stage.lit = true                         -- draw every feature as if it were on

local _, ns = ...
local SCENES = {}
local Previews = { scenes = SCENES }
ns.UI.Previews = Previews

local function Animate(scene, playing)
    for _, group in ipairs(scene.animations) do
        if playing then
            group:Play()
        else
            group:Stop()
        end
    end
    -- Things that play by themselves, like the sparks, and only if wanted.
    for _, player in ipairs(scene.players) do
        player:SetPlaying(playing and player.wanted)
    end
end

function Previews.Stage(parent, width, height)
    local stage = CreateFrame("Frame", nil, parent)
    stage:SetSize(width, height)
    -- Nothing of a scene reaches beyond the picture.
    stage:SetClipsChildren(true)
    stage.width, stage.height = width, height
    stage.scenes = {}
    stage:Hide()
    return stage
end

local function Draw(stage)
    local scene = stage.current and stage.scenes[stage.current]
    if not scene then
        return
    end
    scene.lit = stage.lit
    SCENES[stage.current].Fill(scene, stage.focus)
    -- From the start again, with what may be a new duration.
    if scene:IsVisible() then
        Animate(scene, false)
        Animate(scene, true)
    end
end

-- Shows the scene of that name, built the first time; hides the stage if
-- there is none.
function Previews.Show(stage, name)
    local definition = name and SCENES[name]
    for key, scene in pairs(stage.scenes) do
        if key ~= name then
            scene:Hide()
        end
    end
    stage.current, stage.focus = definition and name or nil, nil
    if not definition then
        stage:Hide()
        return false
    end
    local scene = stage.scenes[name]
    if not scene then
        scene = CreateFrame("Frame", nil, stage)
        scene:SetAllPoints(stage)
        scene.width, scene.height = stage.width, stage.height
        scene.animations, scene.players = {}, {}
        definition.Build(scene, stage.width, stage.height)
        -- What moves stops with the window, and goes on when it is back.
        scene:SetScript("OnShow", function(self)
            Animate(self, true)
        end)
        scene:HookScript("OnHide", function(self)
            Animate(self, false)
        end)
        stage.scenes[name] = scene
    end
    stage:Show()
    scene:Show()
    Draw(stage)
    return true
end

-- The option pointed at (its key), or nil; the scene may show it.
function Previews.Focus(stage, key)
    if stage.current and stage.focus ~= key then
        stage.focus = key
        Draw(stage)
    end
end

function Previews.Refresh(stage)
    Draw(stage)
end

function Previews.Has(name)
    return SCENES[name] ~= nil
end
