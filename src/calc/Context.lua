-- Pure PvE context detection (docs/CONTEXTS_AND_SPELLS.md section 1). No client API: inputs are passed in.
local _, ns = ...
ns = ns or {}

local Context = {}
ns.Context = Context

Context.KEYS = { "solo", "party-world", "party-5", "raid-10", "raid-20", "raid-25", "raid-40", "raid-world" }

local RAID_SIZES = { 10, 20, 25, 40 }

-- Nearest supported raid bucket for a player count (ties go to the smaller bucket).
local function nearestRaidSize(n)
    local best, bestDist = RAID_SIZES[1], math.abs(n - RAID_SIZES[1])
    for i = 2, #RAID_SIZES do
        local d = math.abs(n - RAID_SIZES[i])
        if d < bestDist then best, bestDist = RAID_SIZES[i], d end
    end
    return best
end

-- in: inInstance, instanceType ("party"|"raid"|"pvp"|"arena"|"none"|...), maxPlayers, groupSize, inRaid
-- Returns the context key, or nil when the context is disabled (PvP), plus a note when a fallback bucket was used.
function Context.Detect(input)
    local itype = input.instanceType
    if itype == "pvp" or itype == "arena" then return nil end

    if input.inInstance and itype == "party" then return "party-5" end

    if input.inInstance and itype == "raid" then
        local maxPlayers = input.maxPlayers or 0
        for i = 1, #RAID_SIZES do
            if maxPlayers == RAID_SIZES[i] then return "raid-" .. maxPlayers end
        end
        local size = nearestRaidSize(input.groupSize or 0)
        return "raid-" .. size, "fallback-bucket"
    end

    if input.inRaid then return "raid-world" end
    if (input.groupSize or 1) > 1 then return "party-world" end
    return "solo"
end

-- Override lookup for a context. raid-world inherits the nearest raid bucket's override unless it has its own.
-- overrides: table keyed by context key. groupSize: used for the raid-world fallback.
function Context.ResolveOverride(overrides, context, groupSize)
    local own = overrides[context]
    if own ~= nil then return own end
    if context == "raid-world" then
        return overrides["raid-" .. nearestRaidSize(groupSize or 0)]
    end
    return nil
end
