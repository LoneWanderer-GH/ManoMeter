-- ManometerOptions-1.0: builds the AceConfig options table of Manometer. The same table is shown in the game's options
-- window and the standalone window (Panel.lua) and embedded in other addons' option pages (ElvUI). It only reads and
-- writes the saved settings through the core's public API, then calls API:Reconfigure().
local API = LibStub("Manometer-1.0")
local Opts = LibStub:NewLibrary("ManometerOptions-1.0", 1)
if not Opts then return end

local RANK_MODES = {
    auto = "Highest learned rank",
    fixed = "Fixed rank",
    minus = "Ranks below the highest",
}

local CONTEXT_NAMES = {
    ["solo"] = "Solo",
    ["party-world"] = "Party, open world",
    ["party-5"] = "5-man dungeon",
    ["raid-10"] = "10-man raid",
    ["raid-20"] = "20-man raid",
    ["raid-25"] = "25-man raid",
    ["raid-40"] = "40-man raid",
    ["raid-world"] = "Raid group, open world",
}

local function profile() return API:GetDB().profile end

-- A rank cap is nil (highest learned) | { rank = n } | { minus = n }; the UI shows it as a mode and a number.
local function capMode(cap)
    if not cap then return "auto" end
    return cap.minus and "minus" or "fixed"
end
local function capNumber(cap) return cap and (cap.minus or cap.rank) or 1 end
local function makeCap(mode, n)
    if mode == "fixed" then return { rank = n } end
    if mode == "minus" then return { minus = n } end
    return nil
end
Opts.CapMode, Opts.CapNumber, Opts.MakeCap = capMode, capNumber, makeCap

local function isBlank(value) return value == nil or value:match("^%s*$") ~= nil or value:lower() == "auto" end

local function validateSpell(_, value)
    if isBlank(value) then return true end
    return API:ResolveSpell(value) and true or "Unknown spell: type its name, an id, or shift-click it from the spellbook."
end

-- The spell and rank pickers of one selection (the monospell, or one circumstance's override).
-- get() returns the selection table or nil; mutate(fn) applies fn to it (creating it) and reconfigures.
local function selectionArgs(get, mutate, disabled)
    return {
        spell = {
            type = "input", order = 1, width = "double", name = "Spell",
            desc = "A spell name, a spell id, or a spell shift-clicked from the spellbook. Empty: the spec's default spell.",
            get = function() local t = get(); return t and t.family or "" end,
            validate = validateSpell,
            set = function(_, value)
                local name = not isBlank(value) and API:ResolveSpell(value) or nil
                mutate(function(t) t.family = name end)
            end,
            disabled = disabled,
        },
        useDefault = {
            type = "execute", order = 2, name = "Spec's default spell",
            func = function() mutate(function(t) t.family = nil end) end,
            disabled = disabled,
        },
        rankMode = {
            type = "select", order = 3, name = "Rank", values = RANK_MODES,
            get = function() local t = get(); return capMode(t and t.cap) end,
            set = function(_, mode) mutate(function(t) t.cap = makeCap(mode, capNumber(t.cap)) end) end,
            disabled = disabled,
        },
        rank = {
            type = "range", order = 4, name = "Number", min = 1, max = 20, step = 1,
            desc = "Fixed rank: the highest learned rank not above it. Ranks below the highest: how many.",
            hidden = function() local t = get(); return capMode(t and t.cap) == "auto" end,
            get = function() local t = get(); return capNumber(t and t.cap) end,
            set = function(_, n) mutate(function(t) t.cap = makeCap(capMode(t.cap), n) end) end,
            disabled = disabled,
        },
    }
end

local function contextArgs(context)
    local function get() return profile().overrides[context] end
    local function mutate(fn)
        local overrides = profile().overrides
        if not overrides[context] then overrides[context] = {} end
        fn(overrides[context])
        API:Reconfigure()
    end
    local function off() local o = get(); return not (o and o.enabled) end
    local args = selectionArgs(get, mutate, off)
    args.enabled = {
        type = "toggle", order = 0, name = "Override in this circumstance", width = "double",
        get = function() local o = get(); return o and o.enabled or false end,
        set = function(_, value) mutate(function(o) o.enabled = value end) end,
    }
    return args
end

local function statusText()
    local s = API:GetSnapshot()
    if not s or not s.valid then return "No snapshot: " .. tostring(s and s.reason or "not computed yet") end
    local line = ("%s, rank %s, first cast costs %s, a full bar affords %s casts"):format(
        tostring(s.family), tostring(s.rank), tostring(s.cost), tostring(s.max))
    if s.partial then
        line = line .. " (the game hides your current mana: the counts on the bar and in the tags are computed by the game from it, so they are not available as numbers here)"
    end
    return ("Now: %s [%s, %s]"):format(line, tostring(s.context), tostring(s.spec or "spec unknown"))
end

local function displayToggle(key, order, name, desc)
    return {
        type = "toggle", order = order, name = name, desc = desc, width = "double",
        get = function() return API:GetDisplay()[key] end,
        set = function(_, value) API:GetDB().profile.display[key] = value; API:Reconfigure() end,
    }
end

-- flags.profiles = false leaves the profile tab out (ElvUI has its own profile system for its own page).
function Opts:GetOptions(flags)
    local args = {
        general = {
            type = "group", order = 1, name = "General",
            args = {
                intro = {
                    type = "description", order = 1, fontSize = "medium",
                    name = "Manometer counts how many casts of your main spell your mana affords, and shows it on the mana bar.",
                },
                status = { type = "description", order = 2, fontSize = "medium", name = statusText },
                mode = {
                    type = "select", order = 3, name = "Mode", width = "double",
                    desc = "Monospell: one spell (and rank) for every circumstance. Advanced: also a spell and rank per circumstance.",
                    values = {
                        mono = "Monospell: one spell for every circumstance",
                        advanced = "Advanced: a spell and rank per circumstance",
                    },
                    get = function() return profile().mode end,
                    set = function(_, value) profile().mode = value; API:Reconfigure() end,
                },
            },
        },
        spell = {
            type = "group", order = 2, name = "Spell",
            args = (function()
                local function mutate(fn) fn(profile().mono); API:Reconfigure() end
                local a = selectionArgs(function() return profile().mono end, mutate)
                a.intro = {
                    type = "description", order = 0, fontSize = "medium",
                    name = "The spell the counts are about, in every circumstance (or where no override applies, in Advanced mode).",
                }
                return a
            end)(),
        },
        contexts = {
            type = "group", order = 3, name = "Circumstances",
            disabled = function() return profile().mode ~= "advanced" end,
            args = {
                intro = {
                    type = "description", order = 0, fontSize = "medium",
                    name = "Only in Advanced mode: pick another spell or rank where you play differently.",
                },
            },
        },
        display = {
            type = "group", order = 4, name = "Display",
            args = {
                ticks = displayToggle("ticks", 1, "Show the ticks", "One tick per affordable cast, at the exact mana value of the cast."),
                text = displayToggle("text", 2, "Show the count on Blizzard's mana bar", "The number of casts, written on the bar."),
                elvuiText = displayToggle("elvuiText", 3, "Show the count on ElvUI's power bar",
                    "Off by default: ElvUI's own text fields show the numbers through the [manometer:...] tags (ElvUI > Manometer > Tags)."),
                minSpacing = {
                    type = "range", order = 4, name = "Smallest tick distance (px)", min = 1, max = 12, step = 1,
                    desc = "Ticks closer together than this are not drawn.",
                    get = function() return API:GetDisplay().minSpacing end,
                    set = function(_, value) API:GetDB().profile.display.minSpacing = value; API:Reconfigure() end,
                },
            },
        },
    }

    for i, context in ipairs(API:GetContexts()) do
        args.contexts.args[context] = {
            type = "group", order = i, name = CONTEXT_NAMES[context] or context, args = contextArgs(context),
        }
    end

    local DBOptions = LibStub("AceDBOptions-3.0", true)
    if not (flags and flags.profiles == false) and DBOptions then
        args.profiles = DBOptions:GetOptionsTable(API:GetDB())
        args.profiles.order = 90
    end

    return { type = "group", name = "Manometer", childGroups = "tab", args = args }
end
