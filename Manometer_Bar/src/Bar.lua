-- Decorates the Blizzard player mana bar (D-014: mana bar only). Reads the core through its public API only, and draws
-- with the shared renderer the core ships (ManometerTicks-1.0), which also honours the display options.
local Ticks = LibStub("ManometerTicks-1.0", true)
if not Ticks then return end

local function findManaBar()
    if PlayerFrame_GetManaBar then
        local ok, bar = pcall(PlayerFrame_GetManaBar)
        if ok and bar then return bar end
    end
    return _G.PlayerFrameManaBar
end

local decoration

local function attach()
    if decoration then return end
    local bar = findManaBar()
    if bar then decoration = Ticks:Attach(bar) end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", attach)
