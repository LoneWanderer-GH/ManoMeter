-- Pure spell/rank resolution (docs/CONTEXTS_AND_SPELLS.md section 4).
-- Precedence: per-context override > global rank cap > auto (highest learned rank).
local _, ns = ...
ns = ns or {}

local Resolver = {}
ns.Resolver = Resolver

-- ranks: array of { id = spellID, rank = number } for one spell family, any order.
-- known: function(spellID) -> boolean (learned).
-- Returns the learned ranks sorted ascending by rank.
function Resolver.LearnedRanks(ranks, known)
    local out = {}
    for i = 1, #ranks do
        if known(ranks[i].id) then out[#out + 1] = ranks[i] end
    end
    table.sort(out, function(a, b) return a.rank < b.rank end)
    return out
end

-- Picks the rank entry to use among the learned ones.
-- cap: nil (auto) | { rank = n } (highest learned rank <= n) | { minus = n } (n ranks below the highest).
-- Returns entry, or nil when nothing learned. A cap lower than every learned rank falls back to the lowest learned.
function Resolver.PickRank(learned, cap)
    local n = #learned
    if n == 0 then return nil end
    if not cap then return learned[n] end
    if cap.minus then
        local index = n - cap.minus
        if index < 1 then index = 1 end
        return learned[index]
    end
    if cap.rank then
        local pick = learned[1]
        for i = 1, n do
            if learned[i].rank <= cap.rank then pick = learned[i] end
        end
        return pick
    end
    return learned[n]
end

-- Parses a `/mano spell` argument: a spell hyperlink or a number (-> { id }), or a name, optionally in [brackets] and
-- with a trailing "(Rank n)" / "(Rang n)" (-> { name }). Returns nil for an empty argument.
function Resolver.ParseSpellArg(text)
    text = (text or ""):match("^%s*(.-)%s*$")
    if text == "" then return nil end
    local linkId = text:match("|Hspell:(%d+)")
    if linkId then return { id = tonumber(linkId) } end
    if text:match("^%d+$") then return { id = tonumber(text) } end
    local name = text:match("%[(.-)%]") or text
    name = (name:gsub("%s*%b()%s*$", "")):match("^%s*(.-)%s*$")
    if name == "" then return nil end
    return { name = name }
end

-- Parses a rank argument: "auto" -> nil cap, "5" -> { rank = 5 }, "-2" -> { minus = 2 }. Returns cap, ok.
function Resolver.ParseCap(text)
    text = (text or ""):lower()
    if text == "auto" then return nil, true end
    local minus = text:match("^%-(%d+)$")
    if minus then return { minus = tonumber(minus) }, true end
    local rank = text:match("^(%d+)$")
    if rank and tonumber(rank) >= 1 then return { rank = tonumber(rank) }, true end
    return nil, false
end

-- Effective spell family and rank cap for one context (F09).
-- profile.mode "mono" (default): one dominant spell for every context: profile.mono.family (nil = the seed's primary)
-- with profile.mono.cap (nil = highest learned rank); per-context overrides are ignored.
-- profile.mode "advanced": the mono selection, except where an enabled per-context override applies.
-- override: the resolved per-context entry { enabled, family, cap } or nil. Returns familyName (nil when none), cap.
function Resolver.Select(profile, seedPrimary, override)
    local mono = profile.mono or {}
    local family, cap = mono.family or seedPrimary, mono.cap
    if profile.mode == "advanced" and override and override.enabled then
        family = override.family or family
        cap = override.cap
    end
    return family, cap
end

-- override: { enabled = bool, family = name, cap = <cap> } or nil. globalCap: <cap> or nil.
-- families: map name -> ranks array. seedFamily: name from the seed table (may be nil).
-- Returns entry, familyName.
function Resolver.Resolve(families, known, seedFamily, globalCap, override)
    local family, cap = seedFamily, globalCap
    if override and override.enabled then
        family = override.family or family
        cap = override.cap or cap
    end
    local ranks = family and families[family]
    if not ranks then return nil, family end
    return Resolver.PickRank(Resolver.LearnedRanks(ranks, known), cap), family
end
