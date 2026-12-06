# Formulas

Status: 📐 designed, to be implemented as pure functions in `calc/` and unit-tested without the game client.
All numbers are **expected values** unless stated. Spell mana cost, cast time and regen are read at recompute
time, so talents/buffs already applied by the game are included.

## Inputs

| Symbol | Meaning | Source |
|---|---|---|
| `M` | current mana | `UnitPower("player", mana)` |
| `Mmax` | max mana | `UnitPowerMax("player", mana)` |
| `C` | mana cost of one cast of the chosen spell and rank | `GetSpellPowerCost` (the `cost` of the mana entry) |
| `t` | effective seconds per cast = `max(castTime, GCD)`, haste-adjusted | spell info cast time, GCD |
| `r` | mana regeneration per second **while inside the five-second rule** ("casting" regen) | second return of `GetManaRegen` |
| `r0` | out-of-FSR regen per second | first return of `GetManaRegen` |
| `f` | free-cast probability per cast (clearcasting-like), `0 <= f < 1` | proc sources ([procs](#c4-free-cast-procs)) |
| `S` | list of consumable stacks with restore value, cooldown group, cooldown remaining | bag scan |

Free casts and regen only matter if `C > 0`; a zero-cost spell yields "unlimited" (no ticks).

## C1. Casts from max mana (total, full bar)

```text
casts_max = floor(Mmax / C)
```

## C2. Casts from current mana (raw remaining)

```text
casts_raw = floor(M / C)
```

## C3. Casts including regen while casting

You cast `N` times back to back. Each cast costs `C` and takes `t` seconds, during which you regenerate `r*t`.
Net loss per cast `d = C - r*t`. Cast `k` is possible if the mana before it, `M - (k-1)*d`, is at least `C`.

```text
if M < C:            casts_regen = 0
elif d <= 0:         casts_regen = INFINITE        -- sustainable, flagged "regen >= cost"
else:                casts_regen = floor((M - C) / d) + 1

regen_extra = casts_regen - casts_raw
```

Notes: a first-order reading of the request ("mana gained while casting the current mana's worth of casts,
converted to extra casts") is `floor(casts_raw * t * r / C)`; the formula above is its **fixed point** (it also
counts the regen of the extra casts) and is the one that is exposed. Mana is capped at `Mmax`, so when `d < 0` and
`M` is close to `Mmax` the cap is applied in the simulation used by tests.
`r` must be the *casting* regen; using `r0` overstates the result when the five-second rule is active
(it always is during a continuous cast chain).

## C4. Free-cast procs

A proc source makes a cast free with probability `p_i` per cast. Independent sources combine as
`f = 1 - Π(1 - p_i)`. The expected cost per cast becomes `C_eff = C * (1 - f)`; C2 and C3 are re-evaluated with
`C_eff`:

```text
casts_procs = casts_regen computed with C_eff
procs_extra = casts_procs - casts_regen
```

- Per-cast probability from a talent: `p` directly (flat chance) or `ppm * t / 60` (procs-per-minute model).
  Crit-gated sources (proc on a critical hit): `p = base_proc * crit_chance` (spell crit read from the game).
- Sources: talents (seed table, rank-dependent), later specific items, and **manual input** (`/mano proc`).
  Seed rates must be sourced; the UI labels the result **estimate**.
- Variance: with `N` casts the number of procs is binomial; the pessimistic display variant uses
  `f - sqrt(f*(1-f)/N)` (one sigma), optional.
- A free proc does not interact with the cost of an *active* debuff budget (F61).

## C5. Consumables

Restore value `v` of an item is the average of its min/max restore. Items belong to a **cooldown group**
(items that share a cooldown when one is used). Mana potions, mana gems and runes do not necessarily share a
group; the seed table lists the groups and, **at runtime, groups are also learned**: after any use, items whose
cooldown start/duration equal the used one's are in the same group.

```text
horizon H     = time to burn the mana pool, H = casts_total * t     (iterated, see below)
per group g:  best item i = the one with the highest v that the player can use (level, in stock, not on a
              longer cooldown than H)
              uses_g = min( stock_g , 1 + floor( (H - ready_in_g) / cooldown_g ) )   if ready_in_g <= H else 0
              mana_g = Σ over the uses of the g's items, best first (when the best stack runs out, the next best)
P = Σ mana_g
```

Then the result is `casts_total = casts_regen(M + P)` (with `C_eff` when procs apply). Because `H` depends on the
result, the computation iterates `H -> P -> casts_total -> H` until stable (max 5 iterations; it is monotone and
converges).

Assumptions to verify in game: using an item takes no cast time, items cannot be used while casting, the
cooldown does not restart on a failed use; potions and runes can have different cooldown behaviour in combat.
The addon never uses an item for you.

**Dynamic mode** (F16, optional dependency on *Full Mana Forever*): instead of the static seed table, read the
item list/values that addon maintains. Not studied yet (D-007).

## C6. Totals and breakdown

| Name | Definition |
|---|---|
| `raw` | C2 |
| `regen` | `casts_regen - casts_raw` |
| `procs` | `casts_procs - casts_regen` |
| `consumables` | `casts_total - casts_procs` |
| `total` | `casts_total` |
| `totalFull` | the same pipeline from `M = Mmax` (what a full bar is worth) |
| `max` | C1 |

The order raw -> regen -> procs -> consumables is a **presentation choice** so that the breakdown sums to the
total; the contributions are not independent.

**Degraded breakdown (current mana secret, max mana readable).** `Calc.BreakdownMax` returns only what the pool and the
cost give: `max` (C1), `totalFull` (C3 from `M = Mmax`, when casting regen is readable) and the ticks (C8). `raw`, `regen`,
`procs`, `consumables` and `total` are absent as numbers (`partial = true`). This is sound because C8 never uses `M`: the
fill edge of the bar itself shows where `M` sits among the ticks. The counts that need `M` are still shown on screen, by the
engine, through step curves: see C10.

## C7. Future: debuff duty budget (F61)

Reserve `B = n_apply * C_debuff + (H / refresh) * C_debuff` before computing casts, then
`M_avail = max(0, M - B)`. Per-spell data (apply count, refresh period) comes from the recorded statistics.
Not in the first releases.

## C8. Tick positions on the mana bar (owner requirement)

Ticks are placed at the **exact mana value of a cast**: tick `k` sits at mana value `k * C` on the bar, i.e. at
horizontal fraction `k * C / Mmax` of the bar width (`k = 1 .. casts_max`). The fill edge is at `M / Mmax`, so
`casts_raw` is the number of ticks at or left of the fill edge. A tick is never rounded to whole pixels
before the position is computed; only the final pixel snap is allowed. When `C` changes (rank, context, buff)
all ticks are repositioned. Extras (regen, procs, consumables) have no mana position inside the bar; they are
shown as count text or as a coloured overlay beyond the fill edge (presentation to design in M2).

## C9. Stacking-cost spells (F68, owner's idea: "ticks for the stacking, then ticks at the max stack value")

Some spells raise their own cost with every cast: Forever's **Arcane Blast** costs 15% of base mana, each cast adds **+100%**
of that base cost, up to **4 stacks** (Wowhead Forever tooltip, id 1239700, unverified in game). With base cost `b`, `p`
per stack and `s_max` stacks, the cost of cast `k` of a burst that starts at 0 stacks is

`cost(k) = b * (1 + min(k - 1, s_max) * p)`, that is `b, 2b, 3b, 4b, 5b, 5b, 5b, ...` for Arcane Blast.

- **Ticks (C8)**: tick `k` sits at the **cumulative cost** `S_k = cost(1) + ... + cost(k)`, at bar fraction `S_k / Mmax`, for
  every `k` with `S_k <= Mmax`. The first ticks are therefore spaced `b, 2b, 3b, 4b` apart and then at the constant max-stack
  spacing `(1 + s_max * p) * b`. `max` (C1) is the number of ticks.
- **Raw, regen, total (C2, C3, C6)** use the same fresh-burst sequence (`Calc.StackSequence`, `Calc.StackCastsRegen`):
  `raw` = casts from current mana, `regen` = the extra casts when `regen * castTime` is refunded after each cast, procs and
  consumables 0 for now. "Fresh burst" means the numbers answer "how many casts if I start a burst now at 0 stacks".
- **Base cost from the game's cost**: `GetSpellPowerCost` already includes the stacks you have now, so the base is
  `cost / (1 + stacks * p)` with `stacks` read from the buff of the same name (`C_UnitAuras.GetAuraDataBySpellName`, which
  can be restricted in combat). The lowest base ever seen is kept, so an unreadable or mis-matched stack count converges on
  the true base at the first cast of a burst (`Mano:StackBase`).
- **Degraded (secret current mana)**: `Calc.BreakdownMaxStacking`: ticks, `max`, `totalFull`.

Only the seed's own spell is a stacking spell: if the user picks another spell with `/mano spell`, C1-C8 apply.

## C10. Counts from hidden mana (F71, curves evaluated by the game)

When the game hides current mana (`partial = true`), an addon can neither compute with it nor read it, but it can hand it
to the engine: `UnitPowerPercent(unit, powerType, unmodified, curve)` evaluates a **curve** on the hidden percent
`M / Mmax` and returns a **secret** number that may go only to a widget (`SetAlpha`, `SetText`) or to `C_StringUtil`
formatters. A count is a non-decreasing step function of `M` (C2, C3, C9 for stacking spells), so it **is** a step curve:

- Each count function `f(M)` (`raw`, `total`; also `regen = total - raw` and `sum = total where regen > 0`) is sampled where
  it steps up: the smallest whole mana at which `f` reaches each next value (`Calc.StepMana`, a binary search per step, at
  most 200 steps). The curve (`Calc.StepPoints`) holds value `f(m)` from the fraction `(m - 0.5) / Mmax` on: half a mana
  below the threshold, so float noise cannot move a step, and every whole mana value `M` lands on exactly `f(M)`.
- **Tick `k`**: a two-point curve (`Calc.TickStepPoints`), dim below the mana value of the tick (C8 / C9), lit from it. The
  engine writes its alpha: ticks light up exactly like they do when mana is readable.
- **Text**: `C_StringUtil.TruncateWhenZero` turns a secret count into a string (empty at 0) and `C_StringUtil.WrapString`
  joins parts conditionally, so `7+2=9` is built without ever testing a secret value: raw, then `"+" .. regen` when regen
  is not 0, then `"=" .. total` when `total > raw`. A count of 0 is an empty string (nothing is shown when no cast is
  affordable).
- The curves depend only on `Mmax`, cost (or stack model), cast time and casting regen: one set is cached and rebuilt when
  one of them changes (`Percent.Get`). They are redrawn on `UNIT_POWER_UPDATE` (at most every 50 ms): ticks and text of
  `Manometer_Bar`, `Manometer_ElvUI` and the tags.
- Procs and consumables (C4, C5) are not part of the snapshot yet, so they are not in the curves either; when they are,
  they join `total` as one more monotone term.

Not a workaround of the restriction: nothing readable is derived from the secret value, the numbers only ever exist inside
the engine and on screen. An addon cannot use these counts for decisions (it cannot read them), only show them.

## Edge cases to handle

- Spell with percent cost vs flat cost: use the game's resolved `cost`, never recompute from `costPercent`.
- Shapeshift/stance changes the cost or the spell (druid forms).
- No mana class / no resource (warrior, rogue): `snapshot.valid = false, reason = "no-mana"`; energy/rage
  versions are a later question.
- Channelled spells: `costPerSec` and channel duration; excluded from the first version.
- Mana at 100%: regen cannot exceed `Mmax`; clamp in simulations.
- Secret values: an input that is secret invalidates the snapshot, except current mana alone, which yields the
  partial breakdown above; see [API_COMPATIBILITY.md](API_COMPATIBILITY.md).
- Stacking-cost spells (Forever Arcane Blast, +100% cost per stack, up to 4): modelled by C9 (fresh-burst sequence), not by
  the constant-cost C1-C3/C8.
