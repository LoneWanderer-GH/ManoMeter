-- Pure cast-economy formulas (docs/FORMULAS.md C1-C8). No _G access, no client API.
local _, ns = ...
ns = ns or {}

local Calc = {}
ns.Calc = Calc

local floor, sqrt, huge = math.floor, math.sqrt, math.huge

-- Guards floor() against float noise such as 0.3 / 0.1 = 2.9999999999999996.
local EPS = 1e-9
local function floorEps(x)
    return floor(x + EPS)
end

-- C1
function Calc.CastsMax(maxMana, cost)
    if cost <= 0 then return huge end
    return floorEps(maxMana / cost)
end

-- C2
function Calc.CastsRaw(mana, cost)
    if cost <= 0 then return huge end
    return floorEps(mana / cost)
end

-- C3: back-to-back casts of `castTime` seconds, regenerating `regen` mana per second (casting regen).
-- Returns math.huge when regen covers the cost (sustainable).
function Calc.CastsRegen(mana, cost, castTime, regen)
    if cost <= 0 then return huge end
    if mana + EPS < cost then return 0 end
    local netLoss = cost - regen * castTime
    if netLoss <= EPS then return huge end
    return floorEps((mana - cost) / netLoss) + 1
end

-- C4: independent proc sources combine as 1 - prod(1 - p_i). Result is clamped below 1.
function Calc.CombineProcChances(chances)
    local keep = 1
    for i = 1, #chances do
        local p = chances[i]
        if p > 0 then keep = keep * (1 - (p < 1 and p or 1)) end
    end
    local f = 1 - keep
    if f > 0.99 then f = 0.99 end
    return f
end

-- C4: expected cost once free casts are accounted for.
function Calc.EffectiveCost(cost, freeChance)
    return cost * (1 - freeChance)
end

-- C4 pessimistic variant: one binomial sigma below f over n casts.
function Calc.PessimisticFreeChance(freeChance, casts)
    if casts <= 0 or freeChance <= 0 then return 0 end
    local f = freeChance - sqrt(freeChance * (1 - freeChance) / casts)
    return f > 0 and f or 0
end

-- C6: the breakdown, summing to `total`.
-- in: mana, maxMana, cost, castTime, regen, freeChance (optional), extraMana (optional, consumables, C5)
function Calc.Breakdown(input)
    local cost = input.cost
    if not cost or cost <= 0 then
        return { valid = false, reason = "no-cost" }
    end
    local mana, maxMana = input.mana, input.maxMana
    local castTime, regen = input.castTime, input.regen
    local f = input.freeChance or 0
    local extra = input.extraMana or 0
    local effCost = Calc.EffectiveCost(cost, f)

    local raw = Calc.CastsRaw(mana, cost)
    local withRegen = Calc.CastsRegen(mana, cost, castTime, regen)
    local withProcs = Calc.CastsRegen(mana, effCost, castTime, regen)
    local total = Calc.CastsRegen(mana + extra, effCost, castTime, regen)
    local totalFull = Calc.CastsRegen(maxMana + extra, effCost, castTime, regen)

    return {
        valid = true,
        cost = cost,
        max = Calc.CastsMax(maxMana, cost),
        raw = raw,
        regen = withRegen - raw,
        procs = withProcs - withRegen,
        consumables = total - withProcs,
        total = total,
        totalFull = totalFull,
        sustainable = total == huge,
    }
end

-- C6 degraded: current mana is secret, so only what the pool and cost give. Ticks (C8) and the max cast count still
-- hold: the bar's own fill shows where the current mana sits among them.
-- in: maxMana, cost, castTime, regen (optional)
function Calc.BreakdownMax(input)
    local cost, maxMana = input.cost, input.maxMana
    if not cost or cost <= 0 then return { valid = false, reason = "no-cost" } end
    if not maxMana or maxMana <= 0 then return { valid = false, reason = "unavailable" } end
    local totalFull
    if input.regen and input.castTime then
        totalFull = Calc.CastsRegen(maxMana, cost, input.castTime, input.regen)
    end
    return {
        valid = true,
        partial = true,
        cost = cost,
        max = Calc.CastsMax(maxMana, cost),
        totalFull = totalFull,
    }
end

-- C8: horizontal fraction of the bar at which tick k (1-based) sits: mana value k * cost.
function Calc.TickFraction(k, cost, maxMana)
    return k * cost / maxMana
end

-- C8: all tick fractions for k = 1 .. CastsMax, in bar order. Empty when cost is 0 or exceeds the pool.
function Calc.TickFractions(cost, maxMana)
    local ticks = {}
    if cost <= 0 or maxMana <= 0 then return ticks end
    for k = 1, Calc.CastsMax(maxMana, cost) do
        ticks[k] = Calc.TickFraction(k, cost, maxMana)
    end
    return ticks
end

-- C9 (F68): stacking-cost spells, for example Arcane Blast on Forever (each cast adds +100% of the base cost, up to 4
-- stacks). Model m = { base, perStack, maxStacks }. Cast k (1-based) of a burst that starts at 0 stacks costs
-- base * (1 + min(k - 1, maxStacks) * perStack): it grows with every cast, then stays at the max-stack cost. Ticks,
-- raw casts and totals all follow this fresh-burst sequence; the cumulative cost is where each tick sits on the bar.
local MAX_SEQUENCE = 200

local function stackCost(m, k)
    local stacks = k - 1
    if stacks > m.maxStacks then stacks = m.maxStacks end
    return m.base * (1 + stacks * m.perStack)
end
Calc.StackCost = stackCost

-- Cumulative mana after each cast of a fresh burst, as long as it fits in `pool` (capped at MAX_SEQUENCE casts).
function Calc.StackSequence(m, pool)
    local sums, total = {}, 0
    for k = 1, MAX_SEQUENCE do
        total = total + stackCost(m, k)
        if total > pool + EPS then break end
        sums[k] = total
    end
    return sums
end

-- C8 for a stacking spell: tick k sits at the cumulative cost of the first k casts.
function Calc.StackTickFractions(m, maxMana)
    local ticks = {}
    if m.base <= 0 or maxMana <= 0 then return ticks end
    for k, total in ipairs(Calc.StackSequence(m, maxMana)) do ticks[k] = total / maxMana end
    return ticks
end

-- C3 for a stacking spell: casts of a fresh burst from `mana`, regenerating `regen` per second between casts.
function Calc.StackCastsRegen(m, mana, castTime, regen)
    local casts = 0
    for k = 1, MAX_SEQUENCE do
        local cost = stackCost(m, k)
        if mana + EPS < cost then break end
        mana = mana - cost + (regen or 0) * (castTime or 0)
        casts = k
    end
    return casts == MAX_SEQUENCE and huge or casts
end

-- C2 for a stacking spell: casts of a fresh burst that `mana` pays for, without building the sequence.
function Calc.StackRaw(m, mana)
    local total, casts = 0, 0
    for k = 1, MAX_SEQUENCE do
        total = total + stackCost(m, k)
        if total > mana + EPS then break end
        casts = k
    end
    return casts
end

local function stackModel(input)
    return { base = input.base, perStack = input.perStack, maxStacks = input.maxStacks }
end

-- C6 for a stacking spell. in: mana, maxMana, base, perStack, maxStacks, castTime, regen. Procs and consumables are 0.
function Calc.BreakdownStacking(input)
    if not input.base or input.base <= 0 then return { valid = false, reason = "no-cost" } end
    local m = stackModel(input)
    local raw = #Calc.StackSequence(m, input.mana)
    local total = Calc.StackCastsRegen(m, input.mana, input.castTime, input.regen)
    return {
        valid = true,
        stacking = true,
        cost = m.base,
        max = #Calc.StackSequence(m, input.maxMana),
        raw = raw,
        regen = total - raw,
        procs = 0,
        consumables = 0,
        total = total,
        totalFull = Calc.StackCastsRegen(m, input.maxMana, input.castTime, input.regen),
        sustainable = total == huge,
        stackModel = m,
    }
end

-- C6 degraded for a stacking spell (current mana secret): max casts, full-bar total and the ticks.
function Calc.BreakdownMaxStacking(input)
    if not input.base or input.base <= 0 then return { valid = false, reason = "no-cost" } end
    if not input.maxMana or input.maxMana <= 0 then return { valid = false, reason = "unavailable" } end
    local m = stackModel(input)
    local totalFull
    if input.regen and input.castTime then
        totalFull = Calc.StackCastsRegen(m, input.maxMana, input.castTime, input.regen)
    end
    return {
        valid = true,
        partial = true,
        stacking = true,
        cost = m.base,
        max = #Calc.StackSequence(m, input.maxMana),
        totalFull = totalFull,
        stackModel = m,
    }
end

-- C10 (F71): step curves for hidden mana. While the game hides current mana, the only way to turn it into a number on
-- screen is UnitPowerPercent(unit, powerType, unmodified, curve): the engine evaluates the curve on the hidden percent
-- and the result goes straight to a widget. These helpers compute the curve points; a count function takes a whole
-- mana value and returns a count.
local MAX_STEPS = 200

-- Smallest whole mana in [1, maxMana] at which the non-decreasing `fn` reaches `target`; nil when it never does.
local function firstReaching(fn, maxMana, target)
    if fn(maxMana) < target then return nil end
    local lo, hi = 1, maxMana
    while lo < hi do
        local mid = floor((lo + hi) / 2)
        if fn(mid) >= target then hi = mid else lo = mid + 1 end
    end
    return lo
end

-- The whole mana values (ascending, at most MAX_STEPS) at which a non-decreasing count function steps up.
function Calc.StepMana(fn, maxMana)
    maxMana = floor(maxMana)
    local steps, current, top = {}, fn(0), fn(maxMana)
    while current < top and #steps < MAX_STEPS do
        local mana = firstReaching(fn, maxMana, current + 1)
        if not mana then break end
        steps[#steps + 1] = mana
        current = fn(mana)
    end
    return steps
end

-- Step-curve points { { x, y }, ... } of `fn` over [0, maxMana]. x is a fraction of maxMana (what the percent query
-- feeds the curve), y the value from there on, capped at `cap` because infinity cannot be drawn. `monotone` lists the
-- non-decreasing functions whose steps are the breakpoints (default: fn itself); give several for something like
-- total - raw. A step sits half a mana below its whole-mana threshold, so float noise cannot move it.
function Calc.StepPoints(fn, maxMana, monotone, cap)
    maxMana = floor(maxMana)
    cap = cap or 999
    local marks = {}
    local sources = monotone or { fn }
    for i = 1, #sources do
        local steps = Calc.StepMana(sources[i], maxMana)
        for j = 1, #steps do marks[steps[j]] = true end
    end
    local list = {}
    for mana in pairs(marks) do list[#list + 1] = mana end
    table.sort(list)
    local function value(mana)
        local v = fn(mana)
        return v > cap and cap or v
    end
    local points = { { 0, value(0) } }
    for i = 1, #list do points[#points + 1] = { (list[i] - 0.5) / maxMana, value(list[i]) } end
    return points
end

-- Two-step curve of one tick: `low` below its mana value, `high` from there. fraction = mana value / maxMana (C8).
function Calc.TickStepPoints(fraction, maxMana, low, high)
    local mana = math.ceil(fraction * maxMana - 1e-6)
    return { { 0, low }, { (mana - 0.5) / maxMana, high } }
end
