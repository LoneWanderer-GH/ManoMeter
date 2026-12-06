-- Registers the options in the game's options window and as a standalone window (/mano options).
local API = LibStub("Manometer-1.0", true)
local Opts = LibStub("ManometerOptions-1.0", true)
local Registry = LibStub("AceConfigRegistry-3.0", true)
local Dialog = LibStub("AceConfigDialog-3.0", true)
if not (API and Opts and Registry and Dialog) then return end

local NAME = "Manometer"

-- A function, so the table is rebuilt when the dialog needs it (the profile may have changed).
Registry:RegisterOptionsTable(NAME, function() return Opts:GetOptions() end)
Dialog:SetDefaultSize(NAME, 640, 540)

-- Adding the entry to the game's options window makes the game build that window if it has not yet: do it a few seconds
-- after login, not while the addon loads, and never let a failure of the game's settings system break the addon.
-- `/mano options` adds it at once if it is not there yet.
local GAME_OPTIONS_DELAY = 10
local added = false
-- Returns pcall's result. `force` adds again even if it was added before (tests).
function Opts.AddToGameOptions(force)
    if added and not force then return true end
    added = true
    return pcall(Dialog.AddToBlizOptions, Dialog, NAME, NAME)
end
C_Timer.After(GAME_OPTIONS_DELAY, Opts.AddToGameOptions)

function API.OpenOptions()
    Opts.AddToGameOptions()
    Dialog:Open(NAME)
end

-- Keep an open window in step with changes made elsewhere (slash commands, profile changes).
API.RegisterCallback(Opts, "MANOMETER_OPTIONS_CHANGED", function() Registry:NotifyChange(NAME) end)
API.RegisterCallback(Opts, "MANOMETER_UPDATE", function() Registry:NotifyChange(NAME) end)
