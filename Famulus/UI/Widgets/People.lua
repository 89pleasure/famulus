-- Person crests, class icons and bond tier indicators.

local _, ns = ...
local UI = ns.UI

-- The first letter of a name (UTF-8 aware), upper case.
function UI.Initial(text)
    local first = string.match(text or "", "^[%z\1-\127\194-\244][\128-\191]*") or "?"
    return ns.Upper(first)
end

local CLASS_ICONS = "Interface\\TargetingFrame\\UI-Classes-Circles"

-- The game's round class icon, hidden until a class is set (UI.SetClass).
function UI.ClassIcon(parent, size, layer)
    local icon = parent:CreateTexture(nil, layer or "ARTWORK")
    icon:SetTexture(CLASS_ICONS)
    icon:SetSize(size, size)
    icon:Hide()
    return icon
end

-- Shows a class ("MAGE") on such an icon. False, and the icon hidden, for a
-- class the client has no icon for or none at all: then the initial stands.
function UI.SetClass(icon, classFile)
    local coords = type(classFile) == "string" and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[classFile] or nil
    icon:SetShown(coords ~= nil)
    if coords then
        icon:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
    end
    return coords ~= nil
end

-- A person's crest: the game's class icon (else the initial) on a disc,
-- inside a ring that shows the way to the next bond tier. The ring is a
-- paused Cooldown swipe: drawn once, nothing runs per frame. Without
-- Cooldown:Pause it is a plain full ring.
function UI.Crest(parent, size)
    local crest = CreateFrame("Frame", nil, parent)
    crest:SetSize(size, size)
    local inner = math.floor(size * 0.74 + 0.5)

    local disc = UI.Icon(crest, "circle", inner, "chip", "BACKGROUND")
    disc:SetPoint("CENTER")
    crest.icon = UI.ClassIcon(crest, inner)
    crest.icon:SetPoint("CENTER")
    crest.initial = UI.Text(crest, math.floor(size * 0.36), "textDim", "semibold")
    crest.initial:SetPoint("CENTER")
    crest.initial:SetJustifyH("CENTER")
    crest.initial:SetJustifyV("MIDDLE")

    local track = UI.Icon(crest, "ring", size, "track", "BORDER")
    track:SetPoint("CENTER")
    local swipe = CreateFrame("Cooldown", nil, crest)
    swipe:SetAllPoints(crest)
    swipe.noCooldownCount = true -- OmniCC and the like: no countdown on the ring
    crest.ringShown = swipe.Pause ~= nil and swipe.SetSwipeTexture ~= nil
    if crest.ringShown then
        swipe:SetSwipeTexture(UI.media.ring)
        swipe:SetDrawEdge(false)
        swipe:SetDrawBling(false)
        swipe:SetHideCountdownNumbers(true)
        swipe:SetReverse(true) -- the swipe paints the part that has passed
        UI.Swipe(swipe, "accent")
    else
        swipe:Hide()
        UI.Tint(track, "accentLine")
    end
    crest.swipe = swipe

    function crest:SetPerson(name, classFile)
        local known = UI.SetClass(self.icon, classFile)
        self.initial:SetShown(not known)
        if not known then
            self.initial:SetText(UI.Initial(name))
        end
    end

    -- progress: 0..1 of the way to the next tier.
    function crest:SetProgress(progress)
        -- A cooldown at its end draws nothing; the top tier stays just short of it.
        progress = math.max(0, math.min(0.999, progress or 0))
        if not self.ringShown then
            return
        end
        self.swipe.progress = progress
        if progress <= 0 then
            self.swipe:Clear()
            return
        end
        -- 100 seconds of which `progress` have passed, then held still.
        self.swipe:SetCooldown(GetTime() - progress * 100, 100)
        self.swipe:Pause()
    end
    return crest
end

-- The bond tier's name on a small plate: accent from Trusted on, muted below.
function UI.TierBadge(parent)
    local badge = CreateFrame("Frame", nil, parent)
    badge:SetHeight(18)
    badge.plate = UI.Round(badge, "chip", 9)
    badge.text = UI.Text(badge, 10, "textMuted", "semibold")
    badge.text:SetPoint("CENTER")
    badge.text:SetJustifyV("MIDDLE")
    function badge:SetTier(tier)
        local high = tier >= 3
        self.text:SetText(ns.L["ui_bond_" .. tier])
        UI.Ink(self.text, high and "accent" or "textMuted")
        self.plate:SetColor(high and "accentSoft" or "chip")
        self:SetWidth(self.text:GetStringWidth() + 16)
    end
    return badge
end

-- The way to the next bond tier: the tier you stand at on the left, the next
-- one on the right, below them three segments for the three steps up,
-- filled as far as you have come. At the top tier all three are full.
local TIER_SEGMENT_H, TIER_SEGMENT_GAP = 6, 4

function UI.TierBar(parent, width)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetSize(width, 20 + TIER_SEGMENT_H)
    bar.current = UI.Text(bar, 12, "textDim", "semibold")
    bar.current:SetPoint("TOPLEFT")
    bar.next = UI.Text(bar, 12, "textMuted")
    bar.next:SetPoint("TOPRIGHT")
    bar.next:SetJustifyH("RIGHT")
    local segmentWidth = (width - TIER_SEGMENT_GAP * 2) / 3
    bar.segments = {}
    for index = 1, 3 do
        local segment = CreateFrame("Frame", nil, bar)
        segment:SetSize(segmentWidth, TIER_SEGMENT_H)
        segment:SetPoint("BOTTOMLEFT", (index - 1) * (segmentWidth + TIER_SEGMENT_GAP), 0)
        UI.Round(segment, "track", TIER_SEGMENT_H / 2)
        segment.fill = CreateFrame("Frame", nil, segment)
        segment.fill:SetPoint("TOPLEFT")
        segment.fill:SetPoint("BOTTOMLEFT")
        UI.Round(segment.fill, "accent", TIER_SEGMENT_H / 2)
        bar.segments[index] = segment
    end
    function bar:SetTier(tier, progress)
        self.current:SetText(ns.L["ui_bond_" .. tier])
        UI.Ink(self.current, tier >= 3 and "accent" or "textDim")
        self.next:SetText(tier < 4 and ns.L["ui_bond_" .. (tier + 1)] or "")
        for index, segment in ipairs(self.segments) do
            -- Segment n is the step from tier n to n + 1.
            local share = index < tier and 1 or index == tier and progress or 0
            segment.share = share
            -- A sliver keeps its round ends: never narrower than it is high.
            segment.fill:SetWidth(math.max(TIER_SEGMENT_H, segmentWidth * share))
            segment.fill:SetShown(share > 0)
        end
    end
    return bar
end
