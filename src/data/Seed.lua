-- Seed table: class -> spec -> role -> context -> spell family (D-013: mage only, offensive only).
-- A family is its English name (for docs and logs) plus a spell id: the client's name for that id is the one matched
-- in the spellbook, so the seed works in every locale. Ids are NOT used for ranks (those come from the spellbook).
-- Ids come from Wowhead Forever (spell tooltips and the mage rotation guides, patch 1.60.1, read 2026-11-28) and stay
-- verified = false until checked in game with `/mano probe`. Some ids are a rank of the spell: any rank has the same name.
-- `secondary` lists the 2nd most-cast spells and why (F60/F61, not used by the numbers yet).
local _, ns = ...
ns = ns or {}

local Seed = {}
ns.Seed = Seed

Seed.classes = {
    MAGE = {
        -- Spec assumed when the client gives none (no spec API, no talent points spent).
        default = "frost",
        specs = {
            frost = {
                offense = {
                    -- "*" applies to every context without its own entry.
                    ["*"] = {
                        primary = "Frostbolt", primaryId = 116,
                        secondary = { { family = "Ice Lance", id = 1312002, use = "proc" } },
                        verified = false,
                    },
                },
            },
            fire = {
                offense = {
                    ["*"] = {
                        primary = "Fireball", primaryId = 10151,
                        secondary = { { family = "Scorch", id = 10207, use = "debuff" } },
                        verified = false,
                    },
                },
            },
            -- Arcane: Arcane Blast (id 1239700) is the stacking-cost filler of Wowhead Forever's arcane rotation guide
            -- (patch 1.60.1): its tooltip says each cast increases the mana cost by 100% and the effect stacks up to 4
            -- times, so the model is base * (1 + stacks) (Calc C9, F68). Arcane Missiles (10212) is the proc spell.
            -- Proposed by the agent after the owner suggested "ticks for the stacking, then at the max stack value".
            arcane = {
                offense = {
                    ["*"] = {
                        primary = "Arcane Blast", primaryId = 1239700,
                        secondary = { { family = "Arcane Missiles", id = 10212, use = "proc" } },
                        stacking = { perStack = 1.0, maxStacks = 4 },
                        verified = false,
                    },
                },
            },
        },
    },
}

-- Talent tree index (the client's tab order) -> spec key. Unverified on Forever: `/mano probe` prints every tree with
-- its name and points, and an unknown index falls back to the class default spec.
Seed.treeOrder = { MAGE = { "arcane", "fire", "frost" } }

-- Role per class is data too; the user can force the role in the profile.
Seed.defaultRole = { MAGE = "offense" }

function Seed.SpecKey(class, treeIndex)
    local order = Seed.treeOrder[class]
    return order and treeIndex and order[treeIndex] or nil
end

-- trees: array of { index, points }. Index of the tree with the most points; nil when none has points or two tie.
function Seed.DominantTree(trees)
    local best, bestPoints, tied = nil, 0, false
    for i = 1, #trees do
        local points = trees[i].points or 0
        if points > bestPoints then
            best, bestPoints, tied = trees[i].index, points, false
        elseif points == bestPoints and points > 0 then
            tied = true
        end
    end
    if tied then return nil end
    return best
end

-- spec: spec key, or nil for the class default spec.
function Seed.Lookup(class, role, context, spec)
    local byClass = Seed.classes[class]
    if not byClass then return nil end
    local bySpec = byClass.specs[spec or byClass.default] or byClass.specs[byClass.default]
    local byRole = bySpec and bySpec[role]
    if not byRole then return nil end
    return byRole[context] or byRole["*"]
end
