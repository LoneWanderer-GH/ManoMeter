-- Decorates ElvUI's player power bar with the cast-count ticks (F24). ElvUI is an optional dependency: without it, or
-- with its unit frames disabled (no ElvUF_Player), this addon does nothing. Reads the core through its public API only
-- and draws with the shared renderer the core ships (ManometerTicks-1.0).
local _, ns = ...
local Ticks = LibStub("ManometerTicks-1.0", true)
if not Ticks then return end

-- Inside the bar, right end: ElvUI's own power text sits at the left by default.
local TEXT_POINT = { "RIGHT", "RIGHT", -3, 0 }
local OVERLAY_LEVEL = 5

local decoration
local hooked = false

-- ElvUI's player frame is the global ElvUF_Player and its power bar is the oUF "Power" element, a plain StatusBar.
local function findPowerBar()
    local frame = _G.ElvUF_Player
    return frame and frame.Power
end

-- Idempotent: attaches to the player power bar, moves to a new bar object if ElvUI rebuilt it, else just refreshes.
local function attach()
    local bar = findPowerBar()
    if not bar then return end
    if decoration and decoration.bar ~= bar then
        decoration:Detach()
        decoration = nil
    end
    if not decoration then
        decoration = Ticks:Attach(bar, { textPoint = TEXT_POINT, textKey = "elvuiText" })
    end
    decoration.overlay:SetFrameLevel(bar:GetFrameLevel() + OVERLAY_LEVEL) -- ElvUI re-levels the bar when it configures it
    decoration:Refresh()
end

-- ElvUI repositions, resizes and re-levels the power bar in UF:Configure_Power (every settings change), so follow it.
local function hookElvUI()
    if hooked then return end
    local E = _G.ElvUI and _G.ElvUI[1]
    local UF = E and E.GetModule and E:GetModule("UnitFrames", true)
    if not (UF and UF.Configure_Power) then return end
    hooked = true
    hooksecurefunc(UF, "Configure_Power", function(_, frame)
        if frame == _G.ElvUF_Player then attach() end
    end)
end

local function start()
    hookElvUI()
    attach()
    -- Tags and the options page need ElvUI's own tables, which exist by now; both are idempotent.
    if ns.RegisterTags then ns.RegisterTags() end
    if ns.RegisterOptions then ns.RegisterOptions() end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:SetScript("OnEvent", start)
