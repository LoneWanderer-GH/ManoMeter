-- Counts from hidden mana (F71, docs/FORMULAS.md C10). On Forever the player's current mana is a secret value: addons
-- cannot read, compare or calculate with it, but may hand it to the engine. UnitPowerPercent(unit, powerType,
-- unmodified, curve) does exactly that: the engine evaluates a curve on the hidden percent and returns a secret result,
-- which may only go to a widget (SetAlpha, SetText) or to the C_StringUtil formatters.
-- So each count (raw casts, extra casts from regen, total) is a step curve built from the same formulas as the readable
-- path: the curve of a count steps up at the mana value where that count is reached.
-- A secret result must never be tested, compared, counted or concatenated here: availability is a plain boolean.
local _, ns = ...
local Calc = ns.Calc

local Percent = {}
ns.Percent = Percent

local MANA = (Enum and Enum.PowerType and Enum.PowerType.Mana) or 0
local CAP = 999 -- a count shown at most; "infinite" (sustainable) casting is drawn as this
local TICK_ALPHA = { lit = 0.9, dim = 0.35 }
Percent.TICK_ALPHA = TICK_ALPHA

-- Reason the curve path was given up (an API error), nil while it works. /mano probe retries it.
Percent.failure = nil

function Percent.Supported()
    return Percent.failure == nil and C_CurveUtil ~= nil and C_CurveUtil.CreateCurve ~= nil
        and Enum ~= nil and Enum.LuaCurveType ~= nil and UnitPowerPercent ~= nil
        and C_StringUtil ~= nil and C_StringUtil.TruncateWhenZero ~= nil and C_StringUtil.WrapString ~= nil
end

local function newCurve(points)
    local curve = C_CurveUtil.CreateCurve()
    curve:SetType(Enum.LuaCurveType.Step)
    for i = 1, #points do curve:AddPoint(points[i][1], points[i][2]) end
    return curve
end

-- Count functions of a snapshot: whole mana -> raw casts, and -> total casts with regen (nil when regen is unknown).
local function countFunctions(snap)
    local regen, castTime, model = snap.regenPerSecond, snap.castTime, snap.stackModel
    local hasTotal = regen ~= nil and castTime ~= nil
    if model then
        local raw = function(mana) return Calc.StackRaw(model, mana) end
        local total = hasTotal and function(mana) return Calc.StackCastsRegen(model, mana, castTime, regen) end or nil
        return raw, total
    end
    local cost = snap.cost
    local raw = function(mana) return Calc.CastsRaw(mana, cost) end
    local total = hasTotal and function(mana) return Calc.CastsRegen(mana, cost, castTime, regen) end or nil
    return raw, total
end

local function keyOf(snap)
    local model = snap.stackModel
    return table.concat({
        tostring(snap.maxMana), tostring(snap.cost), tostring(snap.castTime),
        snap.regenPerSecond and ("%.2f"):format(snap.regenPerSecond) or "-",
        model and tostring(model.base) or "-", model and tostring(model.perStack) or "-",
        model and tostring(model.maxStacks) or "-",
    }, "|")
end

local cached = { key = nil, set = nil }

-- The curves for a partial snapshot (current mana hidden), or nil when the curve path is unavailable. One set is kept:
-- the inputs change rarely (cost, max mana, regen, stack model), and a new key rebuilds it.
-- set.raw, set.total (nil without regen), set.regen, set.sum (total where regen added something, else 0), set.ticks[k].
function Percent.Get(snap)
    if not (snap and snap.valid and snap.partial and snap.cost and snap.maxMana and snap.maxMana > 0
        and Percent.Supported()) then
        return nil
    end
    local key = keyOf(snap)
    if cached.key == key then return cached.set end

    local rawFn, totalFn = countFunctions(snap)
    local maxMana = snap.maxMana
    local set = { maxMana = maxMana, ticks = {} }
    set.raw = newCurve(Calc.StepPoints(rawFn, maxMana, nil, CAP))
    if totalFn then
        local both = { rawFn, totalFn }
        set.total = newCurve(Calc.StepPoints(totalFn, maxMana, nil, CAP))
        set.regen = newCurve(Calc.StepPoints(function(mana) return totalFn(mana) - rawFn(mana) end, maxMana, both, CAP))
        set.sum = newCurve(Calc.StepPoints(function(mana)
            local total = totalFn(mana)
            return total > rawFn(mana) and total or 0
        end, maxMana, both, CAP))
    end
    cached.key, cached.set = key, set
    return set
end

-- Forget the cached curves (tests; a changed rule).
function Percent.Reset()
    cached.key, cached.set = nil, nil
end

-- ok, value: the curve evaluated on the hidden mana percent. value is secret: hand it to a widget or a formatter, never
-- look at it. ok is false (and the path is given up) when the API raised.
function Percent.Evaluate(curve)
    if Percent.failure then return false end
    local ok, value = pcall(UnitPowerPercent, "player", MANA, false, curve)
    if not ok then
        Percent.failure = tostring(value)
        return false
    end
    return true, value
end

-- ok, alpha of tick k (1-based): dim below the mana value of the tick, lit from there. fraction: C8 position of the tick.
function Percent.TickAlpha(set, k, fraction)
    local curve = set.ticks[k]
    if not curve then
        curve = newCurve(Calc.TickStepPoints(fraction, set.maxMana, TICK_ALPHA.dim, TICK_ALPHA.lit))
        set.ticks[k] = curve
    end
    return Percent.Evaluate(curve)
end

-- ok, string of the curve's count; the string is empty at zero (C_StringUtil.TruncateWhenZero).
local function numberText(curve)
    local ok, value = Percent.Evaluate(curve)
    if not ok then return false end
    return true, C_StringUtil.TruncateWhenZero(value)
end

-- The text of one count: "raw", "regen", "total", "casts" (total, else raw) or "summary" ("7+2=9", like the bar's text
-- when mana is readable). "" when unavailable. The result may be secret: only pass it on.
function Percent.Text(set, which)
    if not set then return "" end
    if which == "summary" then
        local ok, raw = numberText(set.raw)
        if not ok then return "" end
        local plus, equal = "", ""
        if set.regen then
            local okRegen, regen = numberText(set.regen)
            if okRegen then plus = C_StringUtil.WrapString(regen, "+") end
            local okSum, sum = numberText(set.sum)
            if okSum then equal = C_StringUtil.WrapString(sum, "=") end
        end
        return C_StringUtil.WrapString(C_StringUtil.WrapString(raw, nil, plus), nil, equal)
    end
    local curve = which == "casts" and (set.total or set.raw) or set[which]
    if not curve then return "" end
    local ok, text = numberText(curve)
    if not ok then return "" end
    return text
end

-- States of the addon restrictions, for /mano probe: what the client says makes mana secret. 0 inactive, 2 active.
function Percent.RestrictionReport()
    local api, types = C_RestrictedActions, Enum and Enum.AddOnRestrictionType
    if not (api and api.GetAddOnRestrictionState and types) then return "addon restrictions: API unavailable" end
    local list = {}
    for name, value in pairs(types) do list[#list + 1] = { name = name, value = value } end
    table.sort(list, function(a, b) return a.value < b.value end)
    local parts = {}
    for i = 1, #list do
        local ok, state = pcall(api.GetAddOnRestrictionState, list[i].value)
        parts[#parts + 1] = list[i].name .. "=" .. tostring(ok and state or "?")
    end
    return "addon restrictions (0 off, 2 on): " .. table.concat(parts, " ")
end
