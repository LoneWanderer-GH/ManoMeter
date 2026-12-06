-- Manometer's options inside ElvUI's configuration (/ec > Manometer), through LibElvUIPlugin. The settings are the same
-- table as in the game's options window (ManometerOptions-1.0, from Manometer_Options), plus a "Tags" page listing the
-- ElvUI tags of Tags.lua so that they can be copied into ElvUI's text fields.
local _, ns = ...

local function tagsGroup()
    local args = {
        intro = {
            type = "description", order = 0, fontSize = "medium",
            name = "Type these tags in any ElvUI text field that takes tags, for example Unit Frames > Player > Power > "
                .. "Text Format, or a custom text. They describe the player and are empty on other units. Click a field "
                .. "and press Ctrl+C to copy it.",
        },
    }
    for order, tag in ipairs(ns.TAGS) do
        local label = "[" .. tag[1] .. "]"
        args[tag[1]] = {
            type = "input", order = order * 2 - 1, width = "double", name = label, desc = tag[2],
            get = function() return label end,
            set = function() end, -- read-only: copy it
        }
        args[tag[1] .. ":info"] = { type = "description", order = order * 2, name = tag[2], fontSize = "medium" }
    end
    return { type = "group", order = 10, name = "Tags", args = args }
end

-- Called by ElvUI when its options load (/ec): adds the page.
local function insert()
    local Opts = LibStub("ManometerOptions-1.0", true)
    local E = _G.ElvUI and _G.ElvUI[1]
    if not (Opts and E and E.Options and E.Options.args) then return end
    local group = Opts:GetOptions({ profiles = false })
    group.order = 6000
    group.args.tags = tagsGroup()
    E.Options.args.manometer = group
end

local registered = false

-- Idempotent. Without Manometer_Options (the options table) there is no page, but the tags still work.
function ns.RegisterOptions()
    if registered then return end
    local plugin = LibStub("LibElvUIPlugin-1.0", true)
    if not (plugin and LibStub("ManometerOptions-1.0", true)) then return end
    registered = true
    plugin:RegisterPlugin("Manometer_ElvUI", insert)
end
