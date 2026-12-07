# Feature register (master list)

Every feature and idea the owner stated or implied. **Origin**: `E` explicit request, `I` implied or needed to make
an explicit request work, `F` explicitly flagged "future / growth potential". **Maturity** legend in
[README.md](../README.md#maturity-legend). Nothing is implemented yet; update this table with each change. **Current focus (owner): Forever client, mage
class, mana bar decoration.**

## A. Core: situation, spell, rank

| ID | Feature | Origin | Maturity | Notes |
|---|---|---|---|---|
| F01 | **PvE context detection** ("pve detection module"): solo, 5-man party in open world, 5-man instance, 10 / 20 / 25 / 40-man raid instance. PvP excluded. | E | ✅🔬 | [CONTEXTS_AND_SPELLS.md](CONTEXTS_AND_SPELLS.md). `solo` added as a sixth bucket (I). `calc/Context.lua`, unit-tested; the real client inputs (`Compat.GetContextInput`) are unverified. |
| F02 | Player profile inputs: class, spec, race (+ role derived) | E | 🚧🔬 | Class read; spec = the **dominant talent tree**, read like Forever's own talent frame from `C_Traits` group points (`Compat.GetTalentTrees`, `Seed.DominantTree`): `GetSpecialization()` and `GetSpecializationInfo` were unusable on Forever (observed). Tree order unverified (`/mano probe`); race not used yet. |
| F03 | Offensive spec selects offensive spell; healing spec selects healing spell | E | 📐 | Role table class x tree, data-driven. |
| F04 | Detect the basic resource-spending player spell | E | ✅🔬 | `data/Seed.lua`: mage per spec, as a **spell id** (Wowhead Forever) whose name the client gives in its own locale: frost = Frostbolt (2nd: Ice Lance, procs), fire = Fireball (2nd: Scorch, debuff refresh), arcane = owner's decision (candidate: Arcane Blast, stacking cost, F68). All unverified in game; spellbook scan `Compat.FindRanks` unverified. |
| F05 | Auto-detect and select the **highest learned rank** | E | ✅🔬 | `calc/Resolver.lua` unit-tested; rank list from the spellbook scan is unverified. |
| F06 | Option: manually pick a **lower rank for all contexts** | E | ✅🔬 | Monospell rank: `profile.mono.cap` = `{rank=n}` / `{minus=n}` / auto, set with `/mano rank <auto\|n\|-n>` or the *Spell* tab of the options (F42-F44). Rank selection verified in game 2026-11-28 (`/mano rank -1` picked rank 6). |
| F07 | Option: **per-context override** (checkbox + dropdown): chosen spell and rank for each grouping/instance type | E | ✅🔬 | `advanced` mode: resolver and `Context.ResolveOverride` done and tested (incl. `raid-world` inheritance); an enabled override replaces the spell and rank of its context; set on the *Circumstances* tab of the options (one group per context, active in Advanced mode only); no slash command. |
| F08 | Spell resolver is pluggable (spell family + rank list) | I | ✅ | Needed by F60/F61. |
| F09 | **Monospell option**: for classes/specs where **one spell is >90% of the DPS rotation** (mage first; the community jokes about "no-skill" specs). **`mono` mode (default)**: the addon applies the spec's dominant spell everywhere; the user may fine-tune that single choice (spell, rank, ...). **`advanced` mode**: the dominant spell can also be changed per circumstance (solo, 5-man party, 5-man instance, 10/20/25/40-man raid...). | E | ✅🔬 | D-015. `Resolver.Select`, profile `mode`/`mono`, `/mano mode\|spell\|rank` and the options tabs *General*/*Spell*/*Circumstances* implemented and tested; the frost seed, spec detection and rank choice work in game (2026-11-28), the rest unverified. |

## B. Core: computed data

| ID | Feature | Origin | Maturity | Notes |
|---|---|---|---|---|
| F10 | Casts possible from **max mana** | E | ✅ | [FORMULAS.md](FORMULAS.md) C1, unit-tested |
| F11 | Casts possible from **current mana** ("raw remaining") | E | ✅ | C2, unit-tested |
| F12 | Extra casts from mana **regenerated while casting** those casts ("regen extra") | E | ✅🔬 | C3 (checked against a brute-force simulation); the casting-regen value (`GetCastingRegen`) and secret-value guard are unverified in game. |
| F13 | **Free-cast proc rate** from talents (clearcasting-like), extra casts estimate; later items and manual input | E, F | 🚧 | C4 formula done and tested; no talent/proc data yet (rates must be sourced). |
| F14 | **Consumable** extra casts: best mana item per cooldown group in bags, item cooldowns, **shared cooldown groups** | E | 📐🔬 | C5; groups seeded and learned at runtime. |
| F15 | Multiple formulas side by side, each a named "estimator" | E | 📐 | "in general, various formulas" |
| F16 | Optional dependency on **Full Mana Forever** for a *dynamic mode* of consumable computation | E (question) | 💡 | **Not implemented, not studied** (D-007). |
| F17 | Totals: raw remaining, total remaining, total full, regen extra, any useful sum | E | ✅ | `Calc.Breakdown` (C6): raw, regen, procs, consumables, total, totalFull, max. |
| F18 | Honest degraded mode when the data is secret/unavailable | I | ✅🔬 | **Observed: the player's mana is secret on Forever** (open world, out of combat). Current and max mana are read separately; with only current mana secret the snapshot is **partial** (`partial = true`: ticks at k x cost, max casts, full-bar total; the bar's fill shows current mana). Everything else invalid with a reason, nothing guessed. The counts that need current mana are shown anyway by the game's own curves (F71). Owner's question 2026-12-01: still secret at full mana out of combat (max 2859); `/mano probe` now prints the addon-restriction states to find out which one applies. |

## C. Presentation and integration

| ID | Feature | Origin | Maturity | Notes |
|---|---|---|---|---|
| F20 | **Mana bar decoration**: ticks at the **exact mana value of one cast** (k x cost, see [FORMULAS.md](FORMULAS.md) C8) for raw remaining / total remaining / total full; regen-extra count; other totals | E | ✅🔬 | Sub-addon `Manometer_Bar`: ticks at k x cost (lit up to raw, dim beyond; with hidden mana the game lights them, F71) and a count text `raw+regen+procs+items=total`. Anchoring on Forever's player mana bar (`PlayerFrame_GetManaBar`, used by Camelot's PlayerFrame) must be checked in game. Ticks closer than 3 px are not drawn (count text only). Smoke test `Manometer_Bar\tests\bar.test.wowlua` is written but was **not run** (run `wowlua build` then `wowlua test -p manometer-bar`). |
| F21 | **Cast bar enhancement** (owner's first idea): cost / casts-left text on the cast bar | E | 💡 deferred | Owner sees no case for it now (D-014). Weak cases only: casts left *after* the cast in progress while eyes are on the cast bar; but the mana bar already shows it and `ElvUI_SpellRanks` covers rank text. Revisit on demand. |
| F22 | **Public API for other addons**, data-broker style | E | ✅🔬 | `LibStub("Manometer-1.0")` with `GetSnapshot`, `GetContext`, `GetTickFractions`, callbacks `MANOMETER_UPDATE` / `MANOMETER_CONTEXT_CHANGED`, plus an LDB data object (D-006). Loads and answers in the emulator. |
| F23 | Core independent from the cast bar addon; compatible with Blizzard's UI | E | 🚧🔬 | The core has no UI dependency; the Blizzard player-frame check is in [API_COMPATIBILITY.md](API_COMPATIBILITY.md). |
| F24 | Optional integration with major UI replacements that draw a mana bar, **ElvUI first** (one sub-addon per UI, all consuming only the public API, D-006) | E | ✅🔬 | `Manometer_ElvUI` v0: ticks and count on ElvUI's player power bar `ElvUF_Player.Power`, re-attached on `UF:Configure_Power`, reverse fill supported; emulator-tested on a faked ElvUI only. Options inside ElvUI's config (F44) and other bars (target, pet, class bars) not done. |
| F25 | Other UI replacements later (Tukui, etc.) | I | 💡 | After ElvUI. |

## D. Tracking (recorded data)

| ID | Feature | Origin | Maturity | Notes |
|---|---|---|---|---|
| F30 | Per dungeon **boss fight**, record casts of tracked spells | E | 📐🔬 | [TRACKING.md](TRACKING.md) |
| F31 | Offensive spells: counts **by target** | E | 📐 | |
| F32 | Healing spells: counts **by player role** (tank/dps/heal) and **by player class** | E | 📐 | |
| F33 | Propose other storing strategies | E | 📐 | v1 = A + B; D and E are roadmap only, F (export) a growth idea ([TRACKING.md](TRACKING.md), D-009). |
| F34 | Track **healers' FSR uptime**, per fight and total | E | 📐🔬 | |
| F35 | Option: record only when party members and self are **level <= dungeon/boss level range** (avoid power-levelling bias) | E | 📐🔬 | |
| F36 | Recorded data as the base for future mana-burn advice | E, F | 💡 | |

## E. Configuration

| ID | Feature | Origin | Maturity | Notes |
|---|---|---|---|---|
| F40 | **Profiles** per class / per player / per realm; create by copy, copy from, delete, reset | E | ✅🔬 | AceDB-3.0 (`ManometerDB`) with the AceDBOptions *Profiles* tab in the game's options window (switch, new, copy from, delete, reset; switching reconfigures the displays). Per class/realm default profile keys not set up yet (D-005). |
| F41 | Command line (`/mano ...`) | E | 🚧 | `/mano [status \| options \| probe \| perf [reset] \| mode mono\|advanced \| spell <name\|link\|id\|auto> \| rank <auto\|n\|-n>]`. |
| F42 | **Standalone options UI** | E | ✅🔬 | `/mano options` opens the same options table in its own window (`Manometer_Options`, AceConfigDialog). |
| F43 | **WoW options UI** (Settings / Interface options panel) | E | ✅🔬 | `Manometer_Options` adds a *Manometer* entry to the game's options (`AddToBlizOptions`): mode, monospell spell and rank, per-circumstance overrides, display toggles, profiles. Whether it shows up in Forever's options window is unverified in game (check 14). English only (F46). |
| F44 | **Integration in the UI addon's options** (ElvUI first) | E | ✅🔬 | `Manometer_ElvUI` inserts the same settings as a *Manometer* page in ElvUI's config (`/ec`) through `LibElvUIPlugin-1.0`, plus a *Tags* tab. Unverified in game (check 15). |
| F45 | Saved-variable schema versioning and migration | I | 📐 | |
| F46 | Localisation of every visible string | I | 📐 | |

## F. Branding and docs

| ID | Feature | Origin | Maturity | Notes |
|---|---|---|---|---|
| F50 | Easy-to-remember, cool **name** | E | ✅ provisional | **Manometer**, kept for now (D-003). |
| F51 | **Icon** for the addon list / GitHub, and one for the in-game addon frame | E | 📐 | Concept + generated draft; TGA/BLP conversion pending. |
| F52 | Documentation of intent, features, state of work, maturity; core + sub-addon split | E | 🚧 | This folder. |
| F53 | Use `addon-tooling` submodule; agent tools kept in `AddonsWoW\agent-tools` (read-only for agents, D-016) | E | 🚧 | Submodule registered in `.gitmodules` (+ nested `packager`). CI and release call its `wowlua-ci.yml` / `wowlua-release.yml` (WoWAddonTooling v1.2.0, D-022); its root-TOC scripts (`addon-ci.yml`, `deploy-local.sh`) stay unused (D-002). **The workflows have not run on GitHub yet.** |
| F54 | MIT license | E | ✅ | `LICENSE` (D-011). |
| F55 | **Publish to CurseForge** (project 1857184) with `wowlua publish`, from a published GitHub Release (a manual run is a dry run); CurseForge badges in the README | E | 🚧 | `wowlua.json` `publish.targets`, `.github/workflows/release.yml`, secret `CF_API_KEY` (D-022). Not yet run: the token check, the Forever game-version mapping on CurseForge and the first upload need a check. Version and game-versions badges read `N/A` until the first file is uploaded. |

## G. Future development notes (owner's growth list)

| ID | Feature | Origin | Maturity |
|---|---|---|---|
| F60 | From stored data, determine the **2nd and 3rd most-cast spells** (if different from the first) and, using the boss combat ratio, prepare **additional contextual data texts** | F | 💡 | The mage seed already names a 2nd spell per spec as a starting guess: Ice Lance (frost, procs), Scorch (fire, debuff refresh). |
| F61 | **Mana budget for debuff duty** (initial apply count + refresh frequency), e.g. warlock curses, mage Scorch; included in the totals | F | 💡 | Fire mage: Scorch is the seeded debuff-refresh spell. |
| F62 | A **timeline of spell casts** anticipated for the fight | F | 💡 |
| F63 | Advice to players for optimal mana burn | F | 💡 |
| F64 | Growth: free-cast sources beyond talents (specific items, manual inputs) | F | 💡 |
| F65 | Growth: **export** of recorded data (strategy F) | F | 💡 |
| F66 | Growth: **combat log as alternate recording source** (restricted on Forever) | F | 💡 |
| F67 | Growth: per-target histogram by fight time and compressed event log (strategies D, E), prerequisites of F62 | F | 💡 |
| F68 | **Stacking-cost spells** (Forever Arcane Blast: each cast adds +100% to its mana cost, up to 4 stacks): ticks follow the cumulative cost of the stacking casts and then repeat at the max-stack cost (owner's idea, [FORMULAS.md](FORMULAS.md) C9); max, raw, regen and total follow the same fresh-burst sequence. | I | ✅🔬 | Pure model and `Mano:StackBase` unit-tested; the arcane seed (Arcane Blast, +100%/4 stacks from the Wowhead Forever tooltip 1239700) and the stack count from the buff of the same name are unverified in game (`/mano probe` prints the stacks). |
| F69 | **Bounded cost per event** (a UI addon must not stutter the game): rate-limited recompute, cached spellbook/spec/rank work, power events with hidden mana recompute at most every 2 s and redraw the curve-driven displays at most every 50 ms, displays notified and redrawn only on change; `/mano perf` counters | I | ✅ | Caused by the first build's stutter (2026-11-28); see [ARCHITECTURE.md](ARCHITECTURE.md) "Cost model". **Verified in game 2026-11-28 (owner's `/mano perf`, 231 s): 6 recomputes, 125 power events skipped, 0 spellbook scans, 1.5 ms of recompute time in total.** The F71 redraws are new since: re-measure with `/mano perf` (the `hidden-mana redraws` counter). |
| F70 | **ElvUI tags** carrying Manometer's numbers (`[manometer:casts]`, `summary`, `raw`, `regen`, `total`, `max`, `full`, `cost`, `spell`, `rank`, `stacks`, `context`), usable in any ElvUI text field (unit frames...), listed in ElvUI's tag browser and on Manometer's ElvUI options page | E | ✅🔬 | `Manometer_ElvUI/src/Tags.lua`; describe the player, empty on other units; refreshed on ElvUI's events and on every snapshot change. The five that depend on current mana (`casts`, `summary`, `raw`, `regen`, `total`) are **game-computed while mana is hidden** (F71); before, they all showed the full-bar count (17) and never moved (owner's report 2026-12-01). Datatext: the core's LDB object shows up as an ElvUI datatext by itself. Unverified in game (check 15, 16). |
| F71 | **Counts from hidden mana** ([FORMULAS.md](FORMULAS.md) C10): while the game hides current mana, step curves built from the same formulas are evaluated by the game on the hidden percent (`UnitPowerPercent` with a curve): ticks light up (alpha curve per tick), the count text and the five tags show raw / regen / total, all following every power event. Inert with a fallback (all ticks lit, `max N`) when the API is missing or raises. | E | ✅🔬 | `src/compat/Percent.lua` + `Calc.StepPoints/StepMana/TickStepPoints`; unit-tested against the numeric formulas at every whole mana value (`tests\percent.test.wowlua`) and in the bar (`Manometer_Bar\tests\bar.test.wowlua`) with a fake engine; **never run in the real client yet**: `/mano probe` prints `percent curves:` lines (curve evaluated? FontString accepts the text? Texture accepts the alpha?). Limits: the values cannot be read back by any addon; 0 casts shows an empty text; procs and items not in the curves (not in the snapshot yet). |
| F72 | **ElvUI power-bar count text is optional and off by default** (`display.elvuiText`); Blizzard's bar keeps `display.text` (on) | I | ✅🔬 | The first ElvUI build always wrote the count in the power bar's right end, which looked like an unrequested ElvUI datatext (owner, 2026-12-01). ElvUI's own text fields are the owner's: they take the tags (F70). Option on the *Display* tab (game options and ElvUI page). |

## Requirement traceability notes

- "Keep core independent of the cast-bar addon; Blizzard compatibility if possible" is a hard constraint on
  architecture ([ARCHITECTURE.md](ARCHITECTURE.md)).
- "Optional dependencies for major UI replacements, start with ElvUI" fixes the sub-addon model: one optional
  sub-addon per UI family, loaded only if that UI is present.
- "Track healers' total FSR up-time" appears twice in the request; it is one feature (F34) with a per-fight and an
  accumulated view.
