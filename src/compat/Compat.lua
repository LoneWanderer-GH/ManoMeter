-- The only file that touches client API (docs/API_COMPATIBILITY.md). Every call is feature-tested so a missing
-- or secret API degrades a feature instead of raising. Unverified on Forever until the in-game probe is run.
local _, ns = ...
ns = ns or {}

local Compat = {}
ns.Compat = Compat

local MANA = (Enum and Enum.PowerType and Enum.PowerType.Mana) or 0
local GCD = 1.5

function Compat.IsSecret(value)
    return issecretvalue ~= nil and issecretvalue(value) or false
end

-- Current and maximum mana are separate secrecy cases (SecretWhenUnitPowerRestricted / ...MaxRestricted).
-- Returns mana, maxMana, manaWhy, maxWhy: a value is nil when secret or unavailable, with its reason.
function Compat.GetPower()
    local function read(getter, predicate)
        local secrets = C_Secrets
        if secrets and secrets[predicate] and secrets[predicate]("player", MANA) then return nil, "secret" end
        local value = getter("player", MANA)
        if Compat.IsSecret(value) then return nil, "secret" end
        if type(value) ~= "number" then return nil, "unavailable" end
        return value
    end
    local mana, manaWhy = read(UnitPower, "ShouldUnitPowerBeSecret")
    local maxMana, maxWhy = read(UnitPowerMax, "ShouldUnitPowerMaxBeSecret")
    if maxMana and maxMana <= 0 then maxMana, maxWhy = nil, "unavailable" end
    return mana, maxMana, manaWhy, maxWhy
end

-- One line of facts for `/mano probe`: why mana is (not) secret on this client.
function Compat.SecrecyReport()
    local function try(fn, ...)
        if not fn then return "n/a" end
        local ok, value = pcall(fn, ...)
        if not ok then return "error" end
        if Compat.IsSecret(value) then return "SECRET" end
        return tostring(value)
    end
    local s = C_Secrets
    return ("restrictions=%s secrecy(mana)=%s powerSecret=%s maxSecret=%s | UnitPower=%s UnitPowerMax=%s percent=%s"):format(
        try(s and s.HasSecretRestrictions), try(s and s.GetPowerTypeSecrecy, MANA),
        try(s and s.ShouldUnitPowerBeSecret, "player", MANA), try(s and s.ShouldUnitPowerMaxBeSecret, "player", MANA),
        try(UnitPower, "player", MANA), try(UnitPowerMax, "player", MANA),
        try(UnitPowerPercent, "player", MANA))
end

-- Casting regen per second (the five-second-rule value, second return of GetManaRegen).
function Compat.GetCastingRegen()
    if not GetManaRegen then return nil, "unavailable" end
    local _, casting = GetManaRegen()
    if Compat.IsSecret(casting) then return nil, "secret" end
    if not casting then return nil, "unavailable" end
    return casting
end

-- Mana cost of one cast, from the game's resolved cost (never recomputed from costPercent).
function Compat.GetSpellCost(spellID)
    if not (C_Spell and C_Spell.GetSpellPowerCost) then return nil, "unavailable" end
    local costs = C_Spell.GetSpellPowerCost(spellID)
    if not costs then return nil, "unavailable" end
    for i = 1, #costs do
        if costs[i].type == MANA then
            if Compat.IsSecret(costs[i].cost) then return nil, "secret" end
            return costs[i].cost
        end
    end
    return nil, "no-mana-cost"
end

-- Stacks of the player's buff with this (localized) name: a number, or nil, reason when it cannot be read (aura queries
-- are restricted in some contexts, SecretWhenUnitAuraRestricted). No buff means 0 stacks.
function Compat.GetBuffStacks(name)
    local auras = C_UnitAuras
    if not (name and auras and auras.GetAuraDataBySpellName) then return nil, "unavailable" end
    local ok, data = pcall(auras.GetAuraDataBySpellName, "player", name, "HELPFUL")
    if not ok then return nil, "unavailable" end
    if data == nil then return 0 end
    if Compat.IsSecret(data) or Compat.IsSecret(data.applications) then return nil, "secret" end
    local stacks = data.applications
    if type(stacks) ~= "number" then return nil, "unavailable" end
    return stacks > 0 and stacks or 1
end

-- Seconds per cast: max(cast time, GCD). Haste handling beyond the game's own cast time is not done in v1.
function Compat.GetCastSeconds(spellID)
    local info = C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(spellID)
    local castMs = info and info.castTime
    if not castMs or Compat.IsSecret(castMs) then return GCD end
    return math.max(castMs / 1000, GCD)
end

function Compat.GetPlayerClass()
    local _, token = UnitClass("player")
    return token
end

-- Primary talent tree index (1..3 in the client's tab order) or nil, reason. Forever's own Camelot UI reads it with
-- C_SpecializationInfo.GetSpecialization(); GetPrimaryTalentTree is the deprecated alias. Observed on Forever to return
-- 1 for a frost mage, so it is only reported by the probe; the dominant tree comes from GetTalentTrees.
function Compat.GetSpecIndex()
    local getter = (C_SpecializationInfo and C_SpecializationInfo.GetSpecialization) or GetPrimaryTalentTree
    if not getter then return nil, "no-spec-api" end
    local ok, index = pcall(getter)
    if not ok or type(index) ~= "number" or index < 1 then return nil, "no-spec" end
    return index
end

-- Talent trees with the points spent in each: array of { index, name, points }, in the client's tree order, plus the API
-- used; or nil, reason. Forever groups the three class trees as C_Traits node groups of one class tree and its own
-- talent frame reads them that way: spec id -> tree id -> display groups -> group currency `spent`. The older
-- C_SpecializationInfo.GetSpecializationInfo list is a single pseudo-spec there ("Mage", 0 points, observed 2026-11-28).
local function treesFromTraits()
    local specInfo, classTalents, traits = C_SpecializationInfo, C_ClassTalents, C_Traits
    if not (specInfo and specInfo.GetSpecializationInfo and classTalents and classTalents.GetTraitTreeForSpec
        and traits and traits.GetGroupDisplayInfoByTreeID and traits.GetGroupCurrencyInfo) then
        return nil
    end
    local specId = specInfo.GetSpecializationInfo(1)
    local treeID = type(specId) == "number" and specId ~= 0 and classTalents.GetTraitTreeForSpec(specId)
    local configID = specInfo.GetCombatConfigIDForSpecGroup and specInfo.GetActiveSpecGroup
        and specInfo.GetCombatConfigIDForSpecGroup(specInfo.GetActiveSpecGroup())
    if not treeID or not configID then return nil end
    local displays = traits.GetGroupDisplayInfoByTreeID(treeID)
    if not displays or #displays == 0 then return nil end
    table.sort(displays, function(a, b) return (a.orderIndex or 0) < (b.orderIndex or 0) end)
    local groupIDs = {}
    for i = 1, #displays do groupIDs[i] = displays[i].groupID end
    local spentByGroup = {}
    for _, info in ipairs(traits.GetGroupCurrencyInfo(configID, groupIDs) or {}) do
        local spent = 0
        for _, currency in ipairs(info.currencyInfos or {}) do spent = spent + (currency.spent or 0) end
        spentByGroup[info.traitNodeGroupID] = spent
    end
    local trees = {}
    for i = 1, #displays do
        trees[i] = { index = i, name = displays[i].displayName, points = spentByGroup[displays[i].groupID] or 0 }
    end
    return trees
end

-- Classic-style talent tabs: GetNumTalentTabs / GetTalentTabInfo(tab) -> name, icon, pointsSpent, ...
local function treesFromTabs()
    if not (GetNumTalentTabs and GetTalentTabInfo) then return nil end
    local trees = {}
    for tab = 1, GetNumTalentTabs() do
        local name, _, points = GetTalentTabInfo(tab)
        trees[tab] = { index = tab, name = name, points = type(points) == "number" and points or 0 }
    end
    return #trees > 0 and trees or nil
end

function Compat.GetTalentTrees()
    for _, source in ipairs({ { "traits", treesFromTraits }, { "tabs", treesFromTabs } }) do
        local ok, trees = pcall(source[2])
        if ok and trees then return trees, source[1] end
    end
    return nil, "no-talent-api"
end

-- True when the player's mana would be returned as a secret value right now (one cheap predicate call).
function Compat.IsManaSecret()
    local secrets = C_Secrets
    return secrets ~= nil and secrets.ShouldUnitPowerBeSecret ~= nil and secrets.ShouldUnitPowerBeSecret("player", MANA) or false
end

-- The client's own (localized) name of a spell, from any of its ids. Seeds hold ids because names depend on the locale.
function Compat.GetSpellName(spellID)
    if not (C_Spell and spellID) then return nil end
    if C_Spell.GetSpellName then return C_Spell.GetSpellName(spellID) end
    local info = C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(spellID)
    return info and info.name
end

-- Inputs for Context.Detect.
function Compat.GetContextInput()
    local inInstance, instanceType = IsInInstance()
    local maxPlayers = select(5, GetInstanceInfo())
    return {
        inInstance = inInstance and true or false,
        instanceType = instanceType,
        maxPlayers = maxPlayers,
        groupSize = GetNumGroupMembers and GetNumGroupMembers() or 1,
        inRaid = IsInRaid and IsInRaid() or false,
    }
end

local function parseRank(subtext)
    local n = subtext and subtext:match("(%d+)")
    return n and tonumber(n) or 1
end

-- Learned ranks of a spell family by name: array of { id, rank } (unsorted).
-- Uses the retail-style spellbook API (Forever). Returns nil, reason when that API is missing.
function Compat.FindRanks(name)
    local book = C_SpellBook
    if not (book and book.GetNumSpellBookSkillLines and book.GetSpellBookSkillLineInfo
        and book.GetSpellBookItemInfo and Enum and Enum.SpellBookSpellBank) then
        return nil, "no-spellbook-api"
    end
    local out = {}
    for line = 1, book.GetNumSpellBookSkillLines() do
        local lineInfo = book.GetSpellBookSkillLineInfo(line)
        if lineInfo then
            for slot = lineInfo.itemIndexOffset + 1, lineInfo.itemIndexOffset + lineInfo.numSpellBookItems do
                local item = book.GetSpellBookItemInfo(slot, Enum.SpellBookSpellBank.Player)
                if item and item.name == name and item.spellID then
                    local subtext = C_Spell.GetSpellSubtext and C_Spell.GetSpellSubtext(item.spellID)
                    out[#out + 1] = { id = item.spellID, rank = parseRank(subtext) }
                end
            end
        end
    end
    return out
end
