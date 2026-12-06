local ADDON, ns = ...

local Calc, Context, Resolver, Seed, Compat, Percent = ns.Calc, ns.Context, ns.Resolver, ns.Seed, ns.Compat, ns.Percent

local Mano = LibStub("AceAddon-3.0"):NewAddon(ADDON, "AceEvent-3.0", "AceConsole-3.0")
ns.addon = Mano

-- Public API (D-006): LibStub object with a CallbackHandler registry and read-only getters.
local API = LibStub:NewLibrary("Manometer-1.0", 1) or LibStub("Manometer-1.0")
API.callbacks = API.callbacks or LibStub("CallbackHandler-1.0"):New(API)
Mano.api = API
API._ns = ns -- tests only: the pure modules (Calc, Context, Resolver, Seed)
function API:GetSnapshot() return Mano.snapshot end
function API:GetContext() return Mano.snapshot and Mano.snapshot.context end

-- For options UIs (Manometer_Options, the ElvUI page): the saved settings, the contexts, spell-argument resolution, and
-- a way to tell the core that settings changed. Display addons never write settings.
local DEFAULT_DISPLAY = { ticks = true, text = true, elvuiText = false, minSpacing = 3 }
function API:GetDB() return Mano.db end
function API:GetDisplay() return Mano.db and Mano.db.profile.display or DEFAULT_DISPLAY end
function API:GetContexts() return Context.KEYS end
-- A spell name, link or id -> the client's spell name, or nil, reason ("empty" | "unknown").
function API:ResolveSpell(text)
    local parsed = Resolver.ParseSpellArg(text)
    if not parsed then return nil, "empty" end
    local name = parsed.name or Compat.GetSpellName(parsed.id)
    if not name then return nil, "unknown" end
    return name
end
-- Call after changing settings: recomputes and fires MANOMETER_OPTIONS_CHANGED (displays re-read their options).
function API:Reconfigure()
    Mano:InvalidateSpells()
    Mano:MarkDirty()
    API.callbacks:Fire("MANOMETER_OPTIONS_CHANGED")
end
-- API:OpenOptions() is provided by the Manometer_Options addon when it is loaded.
-- Tick positions (fractions of the bar, k * cost / maxMana) for a snapshot; empty when invalid.
function API:GetTickFractions(snapshot)
    snapshot = snapshot or Mano.snapshot
    if not snapshot or not snapshot.valid then return {} end
    if snapshot.stackModel then return Calc.StackTickFractions(snapshot.stackModel, snapshot.maxMana) end
    return Calc.TickFractions(snapshot.cost, snapshot.maxMana)
end

-- Hidden mana (F71): while snapshot.partial is set, current mana is secret and the numbers below come from curves the
-- engine evaluates on it. Their results are secret too: pass them to widgets (SetText, SetAlpha) or return them from
-- tags; never test, compare, count or concatenate them. All of them are inert (false / "") when the curve path is
-- unavailable, then displays fall back to the max-only text.
API.TICK_ALPHA = Percent.TICK_ALPHA
function API:HasSecretCounts(snapshot)
    return Percent.Get(snapshot or Mano.snapshot) ~= nil
end
-- "raw" | "regen" | "total" | "casts" | "summary" -> a string ("" when unavailable).
function API:GetSecretText(which, snapshot)
    return Percent.Text(Percent.Get(snapshot or Mano.snapshot), which)
end
-- Sets the alpha of the first `count` tick textures from the game's curves (dim until the mana value of the tick is
-- reached); false, touching nothing further, when the curve path is unavailable or raised.
function API:SetSecretTickAlphas(textures, fractions, count, snapshot)
    local set = Percent.Get(snapshot or Mano.snapshot)
    if not set then return false end
    for k = 1, count do
        local ok, alpha = Percent.TickAlpha(set, k, fractions[k])
        if not ok then return false end
        textures[k]:SetAlpha(alpha)
    end
    return true
end

local broker = LibStub("LibDataBroker-1.1"):NewDataObject(ADDON, {
    type = "data source",
    label = ADDON,
    text = "--",
    icon = "Interface\\Icons\\Spell_Frost_ManaRecharge",
})

local defaults = {
    profile = {
        role = nil,        -- nil = seed default for the class
        mode = "mono",     -- "mono": one dominant spell everywhere; "advanced": per-context overrides on top (F09)
        mono = {
            family = nil,  -- nil = the seed's dominant spell for the spec
            cap = nil,     -- nil | { rank = n } | { minus = n }; nil = highest learned rank
        },
        overrides = {},    -- advanced mode only: [context] = { enabled, family, cap }
        display = {
            ticks = true,      -- draw the cast ticks on the bar
            text = true,       -- draw the count text on Blizzard's mana bar
            elvuiText = false, -- draw it on ElvUI's power bar too: off, ElvUI's own text fields take the tags instead
            minSpacing = 3,    -- px; ticks closer than this are not drawn
        },
    },
}

local function fmt(n)
    return n == math.huge and "inf" or tostring(n)
end

local function invalid(reason, extra)
    local snap = extra or {}
    snap.valid, snap.reason = false, reason
    return snap
end

-- Cost model (see /mano perf): the work is bounded, not repeated per event.
--  * spellbook results (including "not found") are cached until SPELLS_CHANGED;
--  * the spec and the picked rank are cached until a spec/spell/profile change;
--  * recomputes are rate-limited (MIN_INTERVAL) and power events are ignored while mana is secret, because the partial
--    snapshot does not depend on current mana;
--  * MANOMETER_UPDATE fires only when something the displays show has changed.
local MIN_INTERVAL = 0.2
local SPEC_TTL = 30
local SHOWN_FIELDS = { "valid", "partial", "reason", "family", "rank", "spellID", "cost", "maxMana", "max", "raw",
    "regen", "procs", "consumables", "total", "totalFull", "context", "spec", "class" }

local function sameShown(a, b)
    if not a or not b then return false end
    for i = 1, #SHOWN_FIELDS do
        local f = SHOWN_FIELDS[i]
        if a[f] ~= b[f] then return false end
    end
    return true
end

-- Spec key of the dominant talent tree, cached: reading the trees allocates, and talents change rarely.
function Mano:GetSpec(class)
    local now = GetTime()
    if self.specStamp and now - self.specStamp < SPEC_TTL then return self.spec end
    local trees = Compat.GetTalentTrees()
    self.spec = Seed.SpecKey(class, trees and Seed.DominantTree(trees))
    self.specStamp = now
    return self.spec
end

-- A stored family may be a spell id or a link typed by an older build: normalise to the client's spell name.
function Mano:NormalizeFamily(family)
    if not family then return nil end
    local cached = self.familyNames[family]
    if cached then return cached end
    local parsed = Resolver.ParseSpellArg(family)
    local name = parsed and (parsed.name or Compat.GetSpellName(parsed.id)) or family
    self.familyNames[family] = name
    return name
end

function Mano:SeedName(seed)
    local id = seed.primaryId
    local name = self.seedNames[id]
    if not name then
        name = Compat.GetSpellName(id) or seed.primary
        self.seedNames[id] = name
    end
    return name
end

-- The game's cost already includes the current stacks: recover the cost of a fresh cast. With readable stacks it is
-- cost / (1 + stacks * perStack); the lowest base seen is kept so that a wrong or unreadable stack count (restricted aura
-- queries, a buff named differently) still converges on the true base at the first cast of a burst.
function Mano:StackBase(spellID, name, cost, stacking)
    local stacks = Compat.GetBuffStacks(name)
    local candidate = stacks and cost / (1 + math.min(stacks, stacking.maxStacks) * stacking.perStack) or cost
    local known = self.baseCosts[spellID]
    if candidate > 0 and (not known or candidate < known) then
        self.baseCosts[spellID] = candidate
        known = candidate
    end
    return known or candidate, stacks
end

function Mano:BuildSnapshot()
    local contextInput = Compat.GetContextInput()
    local context = Context.Detect(contextInput)
    if not context then return invalid("pvp") end

    local class = Compat.GetPlayerClass()
    local profile = self.db.profile
    local role = profile.role or Seed.defaultRole[class]
    local spec = self:GetSpec(class)
    local seed = role and Seed.Lookup(class, role, context, spec)
    -- The seed holds a spell id: its localized name is what the spellbook scan matches (English name as fallback).
    local seedName = seed and self:SeedName(seed)
    local override = Context.ResolveOverride(profile.overrides, context, contextInput.groupSize)
    local familyName, cap = Resolver.Select(profile, seedName, override)
    familyName = self:NormalizeFamily(familyName)
    if not familyName then return invalid("no-spell", { context = context, class = class, spec = spec }) end

    local entry, why = self:PickRank(familyName, cap)
    if why then return invalid(why, { context = context, class = class }) end
    if not entry then return invalid("spell-not-learned", { context = context, class = class, family = familyName }) end

    local cost, costWhy = Compat.GetSpellCost(entry.id)
    if not cost then return invalid(costWhy, { context = context, family = familyName }) end
    local mana, maxMana, manaWhy, maxWhy = Compat.GetPower()
    if not maxMana then return invalid(maxWhy, { context = context, family = familyName }) end
    local regen, regenWhy = Compat.GetCastingRegen()
    local castTime = Compat.GetCastSeconds(entry.id)

    -- A stacking-cost spell (Arcane Blast, F68) only counts as such when it is the seed's own spell.
    local stacking = seed and seed.stacking
    if stacking and familyName ~= seedName then stacking = nil end

    local b
    if stacking then
        local base, stacks = self:StackBase(entry.id, familyName, cost, stacking)
        local input = { base = base, perStack = stacking.perStack, maxStacks = stacking.maxStacks, maxMana = maxMana,
            castTime = castTime, regen = regen }
        if mana then
            if not regen then return invalid(regenWhy, { context = context, family = familyName }) end
            input.mana = mana
            b = Calc.BreakdownStacking(input)
        else
            b = Calc.BreakdownMaxStacking(input)
            b.manaWhy = manaWhy
        end
        b.stacks, b.baseCost = stacks, base
    elseif mana then
        if not regen then return invalid(regenWhy, { context = context, family = familyName }) end
        b = Calc.Breakdown({ mana = mana, maxMana = maxMana, cost = cost, castTime = castTime, regen = regen })
    else
        -- Current mana is secret: partial snapshot (ticks and max casts only), see Calc.BreakdownMax.
        b = Calc.BreakdownMax({ maxMana = maxMana, cost = cost, castTime = castTime, regen = regen })
        b.manaWhy = manaWhy
    end
    if not b.valid then return invalid(b.reason, { context = context, family = familyName }) end

    b.context, b.class, b.role, b.spec = context, class, role, spec
    b.family, b.spellID, b.rank = familyName, entry.id, entry.rank
    b.mana, b.maxMana, b.regenPerSecond, b.castTime = mana, maxMana, regen, castTime
    return b
end

-- Learned ranks of a family, scanned from the spellbook once per spell change. Misses and "API unavailable" are cached too.
function Mano:GetRanks(familyName)
    local cached = self.rankCache[familyName]
    if not cached then
        self.stats.scans = self.stats.scans + 1
        local ranks, why = Compat.FindRanks(familyName)
        cached = { ranks = ranks, why = why }
        self.rankCache[familyName] = cached
    end
    return cached.ranks, cached.why
end

-- The rank entry for a family and cap, cached with the spellbook result. Returns entry (nil when not learned) or nil, why.
function Mano:PickRank(familyName, cap)
    local key = familyName .. "|" .. (cap and (cap.rank and ("r" .. cap.rank) or ("m" .. tostring(cap.minus))) or "auto")
    local cached = self.pickCache[key]
    if cached ~= nil then return cached or nil end
    local ranks, why = self:GetRanks(familyName)
    if not ranks then return nil, why end
    local entry = Resolver.Resolve({ [familyName] = ranks }, function() return true end, familyName, cap, nil)
    self.pickCache[key] = entry or false
    return entry
end

-- Forget what depends on the spellbook, the spec or the profile selection.
function Mano:InvalidateSpells()
    self.rankCache, self.pickCache, self.specStamp, self.baseCosts = {}, {}, nil, {}
end

function Mano:Recompute()
    local started = debugprofilestop()
    self.dirty, self.lastRun = false, GetTime()
    local snap = self:BuildSnapshot()
    local previous = self.snapshot
    self.snapshot = snap

    local stats = self.stats
    stats.recomputes = stats.recomputes + 1
    if sameShown(previous, snap) then
        stats.unchanged = stats.unchanged + 1
    else
        stats.fired = stats.fired + 1
        if snap.valid then
            broker.text = snap.partial and ("max " .. fmt(snap.max)) or (fmt(snap.raw) .. " / " .. fmt(snap.total))
        else
            broker.text = "--"
        end
        API.callbacks:Fire("MANOMETER_UPDATE", snap)
        if snap.context ~= (previous and previous.context) then API.callbacks:Fire("MANOMETER_CONTEXT_CHANGED", snap.context) end
    end
    local elapsed = debugprofilestop() - started
    stats.ms, stats.maxMs = stats.ms + elapsed, math.max(stats.maxMs, elapsed)
end

-- Rate-limited and coalesced: any burst of events costs at most one recompute per MIN_INTERVAL.
function Mano:MarkDirty()
    if self.dirty then return end
    self.dirty = true
    local wait = MIN_INTERVAL - (GetTime() - (self.lastRun or 0))
    C_Timer.After(wait > 0 and wait or 0, function() Mano:Recompute() end)
end

-- Power events fire at regen rate. With secret mana the snapshot does not depend on them (partial snapshot): it is
-- recomputed only now and then (the casting regen may have changed), and displays that read the hidden mana through
-- curves (F71) are told to redraw, at most every POWER_INTERVAL.
local SECRET_RECOMPUTE = 2
local POWER_INTERVAL = 0.05

function Mano:FireSecretRefresh()
    self.lastPower, self.powerPending = GetTime(), false
    self.stats.secretRefresh = self.stats.secretRefresh + 1
    API.callbacks:Fire("MANOMETER_POWER_CHANGED")
end

function Mano:OnPowerUpdate()
    local s = self.snapshot
    if s and s.valid and s.partial and Compat.IsManaSecret() then
        self.stats.powerSkipped = self.stats.powerSkipped + 1
        if GetTime() - (self.lastRun or 0) >= SECRET_RECOMPUTE then self:MarkDirty() end
        if Percent.Supported() and not self.powerPending then
            local wait = POWER_INTERVAL - (GetTime() - (self.lastPower or 0))
            if wait <= 0 then
                self:FireSecretRefresh()
            else
                self.powerPending = true
                C_Timer.After(wait, function() Mano:FireSecretRefresh() end)
            end
        end
        return
    end
    self:MarkDirty()
end

local function newStats()
    return { recomputes = 0, unchanged = 0, fired = 0, scans = 0, powerSkipped = 0, secretRefresh = 0, ms = 0, maxMs = 0,
        since = GetTime() }
end

function Mano:OnInitialize()
    self.db = LibStub("AceDB-3.0"):New("ManometerDB", defaults, true)
    self.rankCache, self.pickCache, self.familyNames, self.seedNames, self.baseCosts = {}, {}, {}, {}, {}
    self.stats = newStats()
    for _, event in ipairs({ "OnProfileChanged", "OnProfileCopied", "OnProfileReset" }) do
        self.db.RegisterCallback(self, event, function() API:Reconfigure() end)
    end
    self:RegisterChatCommand("mano", "OnSlash")
end

function Mano:OnEnable()
    local function dirty() self:MarkDirty() end
    local function respec()
        self.specStamp = nil
        self:MarkDirty()
    end
    self:RegisterEvent("PLAYER_ENTERING_WORLD", respec)
    self:RegisterEvent("ZONE_CHANGED_NEW_AREA", dirty)
    self:RegisterEvent("GROUP_ROSTER_UPDATE", dirty)
    self:RegisterEvent("SPELLS_CHANGED", function()
        self:InvalidateSpells()
        self:MarkDirty()
    end)
    self:RegisterEvent("UNIT_POWER_UPDATE", function(_, unit) if unit == "player" then self:OnPowerUpdate() end end)
    self:RegisterEvent("UNIT_MAXPOWER", function(_, unit) if unit == "player" then self:MarkDirty() end end)
    -- Mana may turn secret or readable with the combat state: re-evaluate then.
    self:RegisterEvent("PLAYER_REGEN_DISABLED", dirty)
    self:RegisterEvent("PLAYER_REGEN_ENABLED", dirty)
    -- Spec changes: the event names are unverified on Forever, so a failed registration must not break the addon.
    for _, event in ipairs({ "PLAYER_TALENT_UPDATE", "ACTIVE_TALENT_GROUP_CHANGED" }) do
        pcall(self.RegisterEvent, self, event, respec)
    end
end

function Mano:PrintStatus()
    local s = self.snapshot
    if not s or not s.valid then
        local reason = tostring(s and s.reason or "not computed yet")
        local hint = reason == "no-spell" and " (no seed spell for this spec: /mano spell <name | link | id>)"
            or reason == "spell-not-learned" and (" (" .. tostring(s.family) .. " is not in the spellbook)") or ""
        self:Print("no snapshot: " .. reason .. hint)
        return
    end
    local tail = ("[%s, %s, %s]"):format(s.context, tostring(s.spec or "spec?"), self.db.profile.mode)
    if s.stacking then
        tail = tail .. (" stacking cost: first cast %s, stacks now %s"):format(fmt(s.baseCost), tostring(s.stacks or "unreadable"))
    end
    if s.partial then
        local shown = API:HasSecretCounts(s) and "the bar and the tags show the counts the game computes from it"
            or ("ticks only (curve API unavailable: " .. tostring(Percent.failure or "missing") .. ")")
        self:Printf("%s r%s cost %d | mana %s, max %d | max casts %s (full %s) %s | current mana is hidden by the game: %s",
            s.family, tostring(s.rank), s.cost, tostring(s.manaWhy or "?"), s.maxMana, fmt(s.max), fmt(s.totalFull), tail, shown)
        return
    end
    self:Printf("%s r%s cost %d | mana %d/%d | max %s raw %s +regen %s +procs %s +items %s = total %s (full %s) %s",
        s.family, tostring(s.rank), s.cost, s.mana, s.maxMana, fmt(s.max), fmt(s.raw), fmt(s.regen),
        fmt(s.procs), fmt(s.consumables), fmt(s.total), fmt(s.totalFull), tail)
end

-- API checklist items 1-6 of docs/API_COMPATIBILITY.md, printed for the owner to record.
function Mano:Probe()
    local ci = Compat.GetContextInput()
    self:Printf("probe: instance=%s type=%s maxPlayers=%s group=%s raid=%s",
        tostring(ci.inInstance), tostring(ci.instanceType), tostring(ci.maxPlayers), tostring(ci.groupSize), tostring(ci.inRaid))
    self:Print("probe: secrecy: " .. Compat.SecrecyReport())
    self:Print("probe: " .. Percent.RestrictionReport())
    local mana, maxMana, manaWhy, maxWhy = Compat.GetPower()
    self:Printf("probe: mana=%s max=%s", tostring(mana or manaWhy), tostring(maxMana or maxWhy))
    self:ProbeCurves()
    local regen, regenWhy = Compat.GetCastingRegen()
    self:Printf("probe: casting regen=%s", tostring(regen or regenWhy))

    local class = Compat.GetPlayerClass()
    local specIndex, specWhy = Compat.GetSpecIndex()
    self:Printf("probe: class=%s GetSpecialization=%s", tostring(class), tostring(specIndex or specWhy))
    local trees, treesSource = Compat.GetTalentTrees()
    for _, tree in ipairs(trees or {}) do
        self:Printf("probe: tree %d name=%s points=%s (via %s)", tree.index, tostring(tree.name), tostring(tree.points),
            tostring(treesSource))
    end
    if not trees then self:Print("probe: trees: " .. tostring(treesSource)) end
    local dominant = trees and Seed.DominantTree(trees)
    local spec = Seed.SpecKey(class, dominant)
    self:Printf("probe: dominant tree=%s spec key=%s", tostring(dominant), tostring(spec or "default"))

    local profile = self.db.profile
    local seed = Seed.Lookup(class, profile.role or Seed.defaultRole[class] or "offense", "*", spec)
    local seedName = seed and (Compat.GetSpellName(seed.primaryId) or seed.primary)
    local family = self:NormalizeFamily(profile.mono.family) or seedName
    if seed then
        self:Printf("probe: seed %s (id %s) is called %s by this client", seed.primary, tostring(seed.primaryId),
            tostring(seedName))
        if seed.stacking then
            local stacks, stacksWhy = Compat.GetBuffStacks(seedName)
            self:Printf("probe: stacking cost (+%d%% per stack, up to %d): buff '%s' stacks = %s", seed.stacking.perStack * 100,
                seed.stacking.maxStacks, tostring(seedName), tostring(stacks or stacksWhy))
        end
    end
    if not family then self:Print("probe: no seed row for " .. tostring(class) .. " " .. tostring(spec) .. " (use /mano spell)"); return end
    local ranks, why = Compat.FindRanks(family)
    if not ranks then self:Print("probe: spellbook: " .. tostring(why)); return end
    table.sort(ranks, function(a, b) return a.rank < b.rank end)
    for _, r in ipairs(ranks) do
        local cost, costWhy = Compat.GetSpellCost(r.id)
        self:Printf("probe: %s rank %s id %s cost %s", family, tostring(r.rank), tostring(r.id), tostring(cost or costWhy))
    end
    if #ranks == 0 then self:Print("probe: " .. family .. " not found in the spellbook") end
end

-- Checks the hidden-mana path end to end (F71): the curve evaluates on the player's mana, and its results are accepted
-- by the widgets that show them. Secret results are never printed or compared, only passed on inside pcall.
function Mano:ProbeCurves()
    Percent.failure = nil
    if not Percent.Supported() then
        self:Print("probe: percent curves: API missing (C_CurveUtil, UnitPowerPercent, C_StringUtil)")
        return
    end
    local snap = self.snapshot
    if not (snap and snap.valid) then
        self:Print("probe: percent curves: no valid snapshot to build them from")
        return
    end
    local sample = {}
    for key, value in pairs(snap) do sample[key] = value end
    sample.partial = true
    local set = Percent.Get(sample)
    if not set then
        self:Print("probe: percent curves: could not be built")
        return
    end
    local ok, value = Percent.Evaluate(set.raw)
    self:Printf("probe: percent curves: evaluated=%s type=%s secret=%s %s", tostring(ok), ok and type(value) or "-",
        ok and tostring(issecretvalue ~= nil and issecretvalue(value)) or "-", Percent.failure or "")
    local holder = UIParent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    local shown, err = pcall(holder.SetText, holder, Percent.Text(set, "summary"))
    self:Printf("probe: percent curves: summary text accepted by a FontString=%s %s", tostring(shown), shown and "" or tostring(err))
    local fractions = API:GetTickFractions(sample)
    local texture = UIParent:CreateTexture(nil, "OVERLAY")
    local called, applied = pcall(API.SetSecretTickAlphas, API, { texture }, fractions, 1, sample)
    self:Printf("probe: percent curves: tick alpha accepted by a Texture=%s", tostring(called and applied == true))
    if not called then self:Print("probe: percent curves: " .. tostring(applied)) end
end

function Mano:PrintPerf()
    local s = self.stats
    local seconds = math.max(GetTime() - s.since, 1)
    self:Printf("perf: %.0f s | recomputes %d (%.2f/s), unchanged %d, displays notified %d, power events without recompute %d, hidden-mana redraws %d, spellbook scans %d",
        seconds, s.recomputes, s.recomputes / seconds, s.unchanged, s.fired, s.powerSkipped, s.secretRefresh, s.scans)
    self:Printf("perf: recompute time total %.1f ms, avg %.3f ms, max %.3f ms | Lua memory of this addon is shown by /wl or an addon profiler",
        s.ms, s.recomputes > 0 and s.ms / s.recomputes or 0, s.maxMs)
end

function Mano:OnSlash(input)
    local cmd, arg = (input or ""):match("^(%S*)%s*(.-)%s*$")
    local profile = self.db.profile
    if cmd == "probe" then
        self:Probe()
    elseif cmd == "perf" then
        if arg == "reset" then self.stats = newStats() end
        self:PrintPerf()
    elseif cmd == "" or cmd == "status" then
        self:Recompute()
        self:PrintStatus()
    elseif cmd == "options" or cmd == "config" then
        if API.OpenOptions then
            API.OpenOptions()
        else
            self:Print("options: enable the Manometer_Options addon")
        end
    elseif cmd == "mode" and (arg == "mono" or arg == "advanced") then
        profile.mode = arg
        self:Print("mode: " .. arg)
        self:OnSlash("status")
    elseif cmd == "spell" and arg ~= "" then
        local name
        if arg:lower() ~= "auto" then
            local parsed = Resolver.ParseSpellArg(arg)
            name = parsed and (parsed.name or Compat.GetSpellName(parsed.id))
            if not name then self:Print("unknown spell: " .. arg); return end
        end
        profile.mono.family = name
        self:Print("monospell: " .. (name or "auto (seed)"))
        self:OnSlash("status")
    elseif cmd == "rank" and arg ~= "" then
        local cap, ok = Resolver.ParseCap(arg)
        if not ok then self:Print("usage: /mano rank <auto | n | -n>"); return end
        profile.mono.cap = cap
        self:Print("monospell rank: " .. arg)
        self:OnSlash("status")
    else
        self:Print("usage: /mano [status | options | probe | perf [reset] | mode mono|advanced | spell <name | link | id | auto> | rank <auto|n|-n>]")
    end
end
