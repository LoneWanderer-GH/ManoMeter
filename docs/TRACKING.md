# Tracking boss-fight casts and FSR uptime

Status: 📐 designed, 🔬 recording APIs need in-game verification (secret values, [API_COMPATIBILITY.md](API_COMPATIBILITY.md)).
Goal: keep the **raw facts** now, so advice (F36, F60-F63) can be built later without having lost the data.

## What is recorded (per encounter)

A *fight* is segmented by `ENCOUNTER_START` / `ENCOUNTER_END` (dungeon bosses first). Fallback for non-encounter
pulls: combat enter/leave, flagged `kind = "trash"` and **not recorded by default**.

```text
fight = {
  v = 1,
  kind = "boss",  encounterID, name, instance, difficultyID, context,    -- context key from CONTEXTS_AND_SPELLS.md
  startedAt, duration, success,
  me = { class, race, spec, role, level, maxMana, manaStart, manaEnd },
  group = { size, avgLevel, levelFilterPassed = true|false },
  casts = { ... },            -- see below
  fsr = { activeSeconds, uptime },     -- healers (F34)
  snapshotAtStart = { spell, rank, cost, casts = {...} },   -- what the addon predicted
}
```

`snapshotAtStart` lets future versions compare **predicted vs actual** casts.

### Offensive spells: by target (F31)

```text
casts.offense[spellID] = { total = n, byTarget = { [npcID or name] = n }, manaSpent = m }
```

Target = the unit targeted at cast time (`UNIT_SPELLCAST_SENT` gives the target name; `UnitGUID("target")` gives the
npc ID). Key by npc ID when available, else name.

### Healing spells: by role and class (F32)

```text
casts.heal[spellID] = { total = n, byRole = { TANK=n, HEALER=n, DAMAGER=n },
                        byClass = { WARRIOR=n, ... }, manaSpent = m }
```

Target role from `UnitGroupRolesAssigned` (and the raid-roster main-tank flag when unassigned), class from
`UnitClass`. Self-heals counted under the player's own role/class.

### Healer FSR uptime (F34)

The five-second rule is not a readable state; it is **derived**:

```text
FSR starts when a mana-costing cast finishes successfully; it lasts 5 s from the last such cast
(each new mana-costing cast restarts the 5 s). Uptime = (Σ merged FSR intervals within the fight) / fight duration.
```

Per fight and accumulated per character ("total FSR uptime"). A high uptime means the healer is not regenerating
at the out-of-FSR rate; it is the ability-to-optimise-regen metric from the request. Details to verify in game:
the exact start moment for channelled and instant casts, and whether talents/items modify the 5 s window.

### Level-range filter (F35, option)

Record only if **the player and every party member** are at or below the instance/boss level range (upper bound
from `GetInstanceInfo`/dungeon level data; to verify). Fights that fail are stored with `levelFilterPassed =
false` and a flag, or dropped, according to the option `Only record in-range groups`. The aim is to avoid
power-levelling bias in the statistics.

## Storage strategies considered (F33)

| Strategy | Shape | Pros | Cons |
|---|---|---|---|
| **A. Per-fight log** (default) | one record per fight, bounded ring (for example last 200) | simple, exact, enables predicted vs actual | grows, needs pruning |
| **B. Rolling aggregate** | per (class, spec, context, encounterID, spell): running count/mean/sum of squares | tiny, fast | loses distribution and individual fights |
| **C. Hybrid** | A for the last N fights, B for everything older | bounded size, keeps long-term trends | two code paths |
| **D. Per-target histogram** | casts by target bucketed by fight-time decile | enables a timeline (F62) | more data per fight. **Premature: roadmap only.** |
| **E. Event log, compressed** | `(timeOffset, spellID, targetKey)` triples | maximum fidelity | largest. **Premature: roadmap only.** |
| **F. Export only** | no long-term store, serialise on demand | no growth | no history without user action. **Growth-potential idea.** |

**Decision (D-009):** v1 implements **A + B** (per-fight record above, bounded and schema-versioned, older fights
folded into rolling aggregates). D and E stay on the roadmap, F (export) is an idea for later.

**Source of casts (D-010):** the player's own spellcast events. The combat log is a growth-potential alternate
source (restricted on Forever).

## Derived data (future, F60-F63)

- Per boss: the **combat ratio** (time actually casting / fight time) and the distribution of spells by cast
  count => the 2nd and 3rd most cast spells when they differ from the primary => contextual texts such as
  "on this boss, X% of your mana goes to *Y*".
- Optimal mana burn advice from predicted vs actual, FSR uptime and consumable usage.
- Debuff duty (F61): initial apply count and refresh frequency per boss and spell, subtracted from the budget.
- Timeline of casts (F62): needs strategy D or E.

## Privacy and data hygiene

Data stays in SavedVariables on the player's machine. Other players are stored only as class and role counts
(no names). An in-game command wipes the store (`/mano stats wipe`).
