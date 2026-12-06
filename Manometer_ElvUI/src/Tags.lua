-- ElvUI tags (oUF tags) carrying Manometer's numbers: usable in any ElvUI text field that takes tags, for example
-- Unit Frames > Player > Power > Text Format. They describe the player, and are empty on other units. ns.TAGS is also
-- the list shown on Manometer's ElvUI options page ("Tags"); E:AddTagInfo puts them in ElvUI's own tag browser too.
-- Tags that depend on current mana (casts, summary, raw, regen, total) work in two ways. With readable mana they use the
-- snapshot's numbers. While the game hides current mana (F71) the numbers come from curves the game evaluates on the
-- hidden mana: the tag returns a string that only the game can read, so it can go in a text field and nowhere else.
local _, ns = ...
local API = LibStub("Manometer-1.0", true)
local Ticks = LibStub("ManometerTicks-1.0", true)
if not (API and Ticks) then return end

local EVENTS = "UNIT_POWER_UPDATE UNIT_MAXPOWER PLAYER_ENTERING_WORLD SPELLS_CHANGED"
local CATEGORY = "Manometer"
local countText = Ticks.CountText

local function text(value)
    if value == nil then return "" end
    return value == math.huge and "inf" or tostring(value)
end

local HIDDEN = " Computed by the game while it hides your mana; empty at 0."

-- { tag name, description, function(snapshot) -> value or nil (empty tag), hidden-mana source or nil }
ns.TAGS = {
    { "manometer:casts", "Casts left: raw + regen + procs + items." .. HIDDEN,
        function(s) return s.total end, "casts" },
    { "manometer:summary", "The text of the bar decoration: 7+2=9." .. HIDDEN,
        function(s) return countText(s) end, "summary" },
    { "manometer:raw", "Casts your current mana affords." .. HIDDEN,
        function(s) return s.raw end, "raw" },
    { "manometer:regen", "Extra casts from the mana regenerated while casting." .. HIDDEN,
        function(s) return s.regen end, "regen" },
    { "manometer:total", "Total casts: raw + regen + procs + items." .. HIDDEN,
        function(s) return s.total end, "total" },
    { "manometer:max", "Casts a full mana bar affords.",
        function(s) return s.max end },
    { "manometer:full", "Total casts from a full bar, regen included.",
        function(s) return s.totalFull end },
    { "manometer:cost", "Mana cost of one cast (the first cast, for a spell whose cost stacks).",
        function(s) return s.cost end },
    { "manometer:spell", "Name of the spell the counts are about.",
        function(s) return s.family end },
    { "manometer:rank", "Rank of that spell.",
        function(s) return s.rank end },
    { "manometer:stacks", "Stacks of a stacking-cost spell such as Arcane Blast (empty for other spells).",
        function(s) return s.stacks end },
    { "manometer:context", "Detected circumstance: solo, party-5, raid-25, ...",
        function(s) return s.context end },
}

local registeredFor

-- Idempotent: registers every tag in ElvUI once ElvUI is there.
function ns.RegisterTags()
    local E = _G.ElvUI and _G.ElvUI[1]
    if not (E and E.AddTag) or registeredFor == E then return end
    registeredFor = E
    for order, tag in ipairs(ns.TAGS) do
        local name, description, value, hiddenKey = tag[1], tag[2], tag[3], tag[4]
        -- oUF runs this function in its own environment: it uses only upvalues.
        E:AddTag(name, EVENTS, function(unit)
            if unit ~= "player" then return "" end
            local snapshot = API:GetSnapshot()
            if not (snapshot and snapshot.valid) then return "" end
            if hiddenKey and snapshot.partial and API:HasSecretCounts(snapshot) then
                return API:GetSecretText(hiddenKey, snapshot)
            end
            return text(value(snapshot))
        end)
        if E.AddTagInfo then E:AddTagInfo(name, CATEGORY, description, order) end
    end
end

-- The tags re-read the snapshot on ElvUI's events, which can come before the core has recomputed: also push every
-- change of the snapshot (only fired when something shown changed) into the player frame's tagged texts.
API.RegisterCallback(ns, "MANOMETER_UPDATE", function()
    local frame = _G.ElvUF_Player
    if frame and frame.UpdateTags then frame:UpdateTags() end
end)

ns.RegisterTags()
