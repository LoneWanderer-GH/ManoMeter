# Decisions and open questions

## Decisions

| ID | Decision | Why | Status |
|---|---|---|---|
| D-001 | **Discard the ReadyCheck code** (deleted). New addon scope: mana/cast economics. | *Good To Go* already covers readiness checks much better. | Done 2026-11-27 |
| D-002 | **wowlua project** (`wowlua.json` + `src\`, workspace member `Manometer_Bar`, flavor `camelot` = Forever, interface 16001). The TOCs are generated into `dist\`, there is **no hand-written root TOC**. Tests are `tests\*.test.wowlua`, run by `wowlua test`. | The owner's `wowlua init` adopted the project; wowlua tests do work (verified 2026-11-28: 17 tests pass in the emulated Forever client, Ace3 embedded, Blizzard UI loaded). Consequence: the shared `addon-tooling` CI/`deploy-local.sh`, which look for a root `*.toc` and `.pkgmeta`, no longer fit. | Accepted; CI migration open (see open question 1) |
| D-003 | Keep working name **Manometer**. | See [BRANDING.md](BRANDING.md). | Accepted for now |
| D-004 | **No `git init` and nothing published** until the addon reaches a certain maturity (owner's call): no public repository, no name reveal. Update 2026-12-06: the folder is now a git repo (`LoneWanderer-GH/ManoMeter`) and `addon-tooling` is a registered submodule (with its nested `packager`), so the git part no longer applies. Update 2026-12-07: the owner created the CurseForge project page (ID 1857184); nothing is uploaded yet (D-022). | Owner: "reach a certain maturity before revealing anything to the interwebs". | Deferred, no date |
| D-005 | **Ace3 as much as possible, and as necessary**: AceAddon, AceEvent, AceTimer, AceHook, AceConsole, AceDB (+ AceDBOptions for profile UI), AceConfig (Registry, Dialog, Cmd), AceGUI, AceLocale, plus LibStub, CallbackHandler, LibDataBroker-1.1, LibSharedMedia (optional). | Profiles per char/realm/class, create/copy/delete/reset, slash + Blizzard panel + standalone window come ready-made; CoolLine already embeds Ace3 through `.pkgmeta` externals. "Necessary" means: no Ace library is embedded unless a feature uses it (AceComm/AceSerializer only if sharing/export needs them). | Accepted |
| D-006 | API surface: **LDB data object + `LibStub("Manometer-1.0")` object that carries a CallbackHandler registry and read-only getters**; no bare global table. **The addon suite uses this same public API** (dogfooding): the core never draws, and every display sub-addon reads the data only through `LibStub("Manometer-1.0")`: `Manometer_Bar` for Blizzard's mana bar, then **one sub-addon per supported UI addon with a mana bar** (`Manometer_ElvUI` first, others later), each loaded after the core (`## Dependencies`), none copying core code. | Owner: OK as a lib for third parties, and wants the suite to embed/use it itself. Third parties do `local M = LibStub("Manometer-1.0", true)` (nil if absent) and `M.RegisterCallback(self, "MANOMETER_UPDATE", fn)`: standard, versionable (`NewLibrary` minor), no global pollution, and the LDB object serves display addons that know nothing about Manometer. | Accepted 2026-11-28 |
| D-007 | **Do not implement** any dependency on *Full Mana Forever* yet; not even studied. | Owner decision. Stays as idea F16. | Deferred |
| D-008 | Add context **`raid-world`** (raid group outside an instance); it inherits the nearest raid bucket's overrides unless set. | Owner: yes. | Accepted |
| D-009 | Tracking storage v1: **A (per-fight log, bounded) + B (rolling aggregate)**. **D (per-target histogram by fight time) and E (compressed event log) are premature: roadmap only.** **F (export)** is a growth-potential idea. | Owner decision. [TRACKING.md](TRACKING.md) | Accepted |
| D-010 | Recorder uses the player's **own spellcast events** for now. **Combat log is a growth-potential alternate source**, not built. | `COMBAT_LOG_EVENT_UNFILTERED` has restrictions on Forever. | Accepted |
| D-011 | **License: MIT** (`LICENSE`, copyright LoneWanderer-GH, same as `addon-tooling`). | Owner decision. | Accepted |
| D-012 | **First target client: Forever** (16001) only. Classic/BCC/Mists TOC targets stay documented but are not built or claimed until verified. | Owner decision. | Accepted |
| D-013 | **First class: Mage** (offensive specs only, no healing seed row needed in v1). | Owner decision. | Accepted |
| D-014 | **Mana bar only** for decoration in v1. Ticks sit at **exact multiples of the spell's mana cost**. Cast-bar decoration is deferred (F21), see below. | Owner decision. | Accepted |
| D-015 | **Monospell option** (F09) for classes/specs where **one spell is >90% of the DPS rotation** (mage first, jokingly "no-skill" specs). Two modes in the profile: **`mono` (default)**: the addon applies the spec's dominant spell **everywhere**, and the user may fine-tune that one choice (spell, rank...); **`advanced`**: the dominant spell can additionally be changed **per circumstance** (solo, 5-man party, 5-man instance, 10/20/25/40-man raid...), contexts without an override keep the mono choice. | Owner definition 2026-11-28. [CONTEXTS_AND_SPELLS.md](CONTEXTS_AND_SPELLS.md) sections 4-6. | Accepted, implemented (resolver + `/mano mode|spell|rank`, no options UI yet) |
| D-016 | **Agents may not add or edit anything in `agent-tools` on their own.** If a script seems needed, stop, **prompt the owner and explain why** it is needed, which existing file or contract it touches, and **how it could break** other running agent instances. | Owner rule: other agents rely on that repo. Also in [AGENTS.md](../AGENTS.md). | Accepted |
| D-017 | **Stacking-cost spells** (Arcane Blast): ticks sit at the **cumulative cost of the stacking casts and then repeat at the max-stack cost**; max, raw, regen and total follow the same fresh-burst sequence; the base cost is recovered from the game's cost and the buff stacks. Details: [FORMULAS.md](FORMULAS.md) C9. | Owner suggestion 2026-11-29 ("compute ticks for stacking then ticks at max stack value"). | Accepted, implemented, unverified in game |
| D-018 | **`Manometer_ElvUI` is a sub-addon with ElvUI as an optional dependency**, attaching the core's shared renderer `LibStub("ManometerTicks-1.0")` to `ElvUF_Player.Power`. The core draws nothing itself; it only ships the renderer. | Owner request 2026-11-29 (sub-addon to decorate ElvUI's mana bar). Optional rather than required so that it loads after ElvUI when present, never hard-fails without it and is testable without ElvUI. | Accepted, implemented |
| D-019 | **One options table, three surfaces.** `Manometer_Options` builds the AceConfig table (`ManometerOptions-1.0`) and shows it in the game's options window and as a standalone window (`/mano options`); `Manometer_ElvUI` embeds the same table in ElvUI's config through `LibElvUIPlugin-1.0` and adds ElvUI **tags** (`[manometer:...]`, in ElvUI's tag browser and listed on its page). Options read and write settings only through the core's public API (`API:GetDB()`, then `API:Reconfigure()`); displays honour them through `MANOMETER_OPTIONS_CHANGED`. AceGUI/AceConfig/AceDBOptions are embedded in `Manometer_Options` only (D-005). | Owner request 2026-11-29: GUI options in the game's options UI and in ElvUI, and a list of datatext tags for ElvUI text fields. A shared table keeps the surfaces identical and the ElvUI page free of Ace libraries (ElvUI has its own). The "datatext" part is read as ElvUI tags (what its text fields accept); the core's LDB object already appears as an ElvUI datatext. | Accepted, implemented, unverified in game |
| D-020 | **Counts from hidden mana are computed by the game, through step curves** (`UnitPowerPercent(unit, powerType, unmodified, curve)`; [FORMULAS.md](FORMULAS.md) C10). The addon never reads, tests or calculates with the secret mana: it builds, from its own formulas, the step curve of each count (raw, regen, total, and an alpha curve per tick) and lets the engine evaluate it; results go straight to `SetAlpha`/`SetText` or are returned by ElvUI tags (`C_StringUtil.TruncateWhenZero`/`WrapString`). Consequence: the numbers exist only on screen and cannot feed any addon-side logic (the recorder, advice...) while mana is hidden. If the curve API is missing or raises, the path is given up (`Percent.failure`) and displays fall back to every tick lit and `max N`. | Owner report 2026-12-01: all tags showed the same full-bar count (17) and did not move when casting; ElvUI shows the real mana. The secret system is meant to allow exactly this (ElvUI's own `Float.Percent` curve does the same); nothing is derived from the secret value, so it is not a workaround of the restriction. | Accepted, implemented, **unverified in game** (check 16) |
| D-021 | **No count text is written on ElvUI's power bar by default** (`display.elvuiText = false`); Blizzard's bar keeps `display.text = true`. ElvUI's own text fields take the `[manometer:...]` tags. | The owner saw a text in the ElvUI energy bar that was not one of their own text fields and could not find its setting (2026-12-01): it was Manometer's `ManometerTicks-1.0` count text, always drawn at the bar's right end. | Accepted, implemented |
| D-022 | **Publishing goes through wowlua, to CurseForge project 1857184.** `wowlua.json` declares `publish.targets.curseforge` (wowlua writes `## X-Curse-Project-ID` into the root TOC from it). CI and release call `wowlua-ci.yml` / `wowlua-release.yml` of WoWAddonTooling v1.2.0 (the `addon-*` pair needs a root TOC, D-002). The `CF_API_KEY` repository secret is mapped to `CF_API_TOKEN` by the release workflow (the wowlua spec also lists `CF_API_KEY` as a default variable). A manual run of the release workflow is a **dry run**; a real upload happens only when a GitHub Release is published, on a tag equal to `v<package.version>`. | Owner, 2026-12-07: created the CurseForge project and the `CF_API_KEY` secret. Dry run by default so that the first upload stays the owner's call (D-004). | Accepted, configured, **never run on GitHub Actions or against CurseForge**: the token check, the Forever game-version mapping on CurseForge and the changelog are unverified |

## Open questions

Answered by the owner on 2026-11-28 (kept for the record):

1. **CI and release** (D-002): `.github\workflows` call the shared `WoWAddonTooling` workflows, which expect a root `*.toc`
   and `.pkgmeta`. **Owner: the WoWAddonTooling workflows could be updated in the future to provide equivalent tooling for the
   wowlua ecosystem.** Until then CI is not expected to pass and `.pkgmeta` is legacy (unused by wowlua). Not scheduled.
   Update 2026-12-07: done in WoWAddonTooling v1.2.0 (`wowlua-ci.yml`, `wowlua-release.yml`), called from this repo's
   workflows (D-022); not run on GitHub Actions yet, `.pkgmeta` to be deleted after the first green run.
2. API object shape (D-006): **accepted** as a lib for third parties, and the suite uses it too: one display sub-addon per UI
   (Blizzard first, then each UI addon with a mana bar, ElvUI first). See D-006.
3. Monospell option (F09): **defined** as "one spell is >90% of the rotation": `mono` mode applies the dominant spell
   everywhere (tunable: spell, rank...), `advanced` mode changes it per circumstance. See D-015.
4. GitHub repository name and `git init` (D-004): **not decided; nothing is revealed until the addon is mature enough.**
5. Mage seed (spell ids from Wowhead Forever, unverified in game): **frost: Frostbolt** (2nd: Ice Lance, procs), **fire:
   Fireball** (2nd: Scorch, debuff refresh): both confirmed by the Wowhead Forever rotation guides (patch 1.60.1). **Arcane:
   still the owner's decision** (see below). Focus: Forever and Classic.

Still open:

- **Arcane's dominant spell: proposal implemented, to confirm.** Sourced from the Wowhead Forever "Arcane Mage DPS Rotation
  and Cooldowns" guide (patch 1.60.1, updated 2026-11-16): the rotation is built on **Arcane Blast** (spell 1239700: 15% of
  base mana, 1.5 s cast, **each cast adds +100% to its mana cost, up to 4 stacks**, 18 s), **Arcane Missiles** (10212, on a
  Missile Barrage proc), **Arcane Wrath** (1326079) and, in the Arcane Fire build, **Scorch** as the filler. The owner
  suggested handling the stacking cost by "ticks for the stacking, then ticks at the max stack value": implemented as
  [FORMULAS.md](FORMULAS.md) C9 (D-017) and Arcane Blast is now the arcane seed. Owner to confirm the choice of spell; to
  verify in game: the +100%/4 stacks, the buff name used to read the stacks (`/mano probe` prints them).
- **Is the player's mana secret in combat, in a dungeon, during a boss?** Second probe (open world, out of combat):
  `powerSecret=true`, `secrecy(mana)=2` (contextually secret), **`maxSecret=false`** (max mana 2772). Behaviour: partial
  snapshot (ticks and max casts only), see API_COMPATIBILITY.md. 2026-12-01: also secret at **full** mana out of combat (max
  2859). Open: which addon restriction makes it so (`/mano probe` now prints the states of Combat, Encounter,
  ChallengeMode, PvPMatch, Map, Chat) and the same report in the other states. The counts are shown anyway (D-020).
- ~~Does the mage tree order (1 arcane, 2 fire, 3 frost) hold on Forever, and does `C_Traits` give the points per tree?~~
  **Verified 2026-11-28 (owner's probe):** `tree 1 name=Arcane points=2`, `tree 2 name=Feu points=0`, `tree 3 name=Givre
  points=28` (via traits) -> dominant tree 3, spec key frost. The order holds for the mage.
- ~~Is the addon cheap enough?~~ **Verified 2026-11-28 (owner's `/mano perf` over 231 s):** 6 recomputes, 125 power events
  skipped, 0 spellbook scans, 1.5 ms of recompute time in total (0.26 ms average). The stutter is gone.
- Does the options entry show up in Forever's own options window, and does the ElvUI page/tags work in game? To check
  (API_COMPATIBILITY checks 14 and 15). Options texts are English only (F46); `Manometer_Options` loads at login (load on
  demand would save a few ms and some memory).

## Changes of plan log

- 2026-11-27: ReadyCheck code removed; project reoriented to Manometer; full documentation set written.
- 2026-11-27 (later): owner answers applied (D-002..D-016); Forever and mage first; mana bar only.
- 2026-11-28: coding started (M0/M1 pure core + M2 bar): `calc/` (formulas, context, rank resolver), `data/Seed.lua` (mage, names only),
  `compat/Compat.lua`, `Core.lua` (Ace3 + `LibStub("Manometer-1.0")` + LDB, `/mano status|probe`), `Manometer_Bar/`, `.pkgmeta`.
  Finding: `wowlua compile` (run by the CI `check-lua.sh`) rejects any `.lua` file not loaded by a TOC/XML (E5002), so test
  scripts must not end in `.lua`: the tests are `tests\run.lua.test` (run: `lua tests/run.lua.test`).
- 2026-11-28 (later): project migrated by the owner to a wowlua layout (`wowlua.json`, `src\`); `wowlua test` green (17 tests).
  Findings: wowlua ignores the `files` order of a `lua-library` dependency and loads libs from the dependency's own TOC;
  `"load": false` drops the lib from the build entirely; Ace3 HEAD (AceDB `RegionalUniqueNamesEnabled` branch) crashes the
  emulator unless the player has a realm/surname, so Ace3 is pinned to tag `Release-r1403` and the tests use the world profile
  `tests\profiles\mage.json`; `DEFAULT_CHAT_FRAME` only exists with `test.blizzard-ui` (set). `tests\run.lua.test` was a
    superseded duplicate of `tests\calc.test.wowlua`; the owner deleted it. The hand-written `Manometer_Bar\Manometer_Bar.toc`
    leftover was deleted too (wowlua generates the TOCs into `dist\`).
  Also added: `tests\core.test.wowlua` (core wiring), `Manometer_Bar\tests\bar.test.wowlua` (passes), build excludes for
  `AGENTS.md` and `Manometer_Bar/**` in the core package. Local Forever install path: `I:\BattleNet\World of Warcraft`.
  Old `ReadyCheck*` addon folders are still in that client's AddOns folder (not touched).
- 2026-11-28 (owner answers to the open questions): D-004/D-006/D-015 updated. Implemented: spec-aware mage seed
  (frost/fire/arcane), monospell `mono`/`advanced` modes (`Resolver.Select`, profile `mode`/`mono`), `/mano mode|spell|rank`.
- 2026-11-28 (first in-game probe, Forever 1.60.1, French client, frost mage): findings and fixes.
  (1) **Mana is secret** (open world, out of combat): current and max mana are now read separately and a **partial snapshot**
  keeps the ticks and the max count (`Calc.BreakdownMax`, `Compat.GetPower`); the probe prints the secrecy report.
  (2) **`GetSpecialization()` returned 1 for a frost mage**: the dominant tree is now computed from `pointsSpent`
  (`Compat.GetTalentTrees`, `Seed.DominantTree`). (3) **French client**: English seed names never matched the spellbook;
  seeds now hold Wowhead-sourced spell ids and the client's own spell name is used (`Compat.GetSpellName`); `/mano spell`
  accepts a spell link, an id or a name (`Resolver.ParseSpellArg`), and every `/mano spell|rank|mode` prints the new status
  (before, a changed setting looked like it did nothing). (4) Casting regen is readable (13.526). 34+ wowlua tests pass.
- 2026-11-28 (second probe + stutter report): (1) secrecy report: current mana secret, **max mana readable** (the partial
  snapshot is exactly right, `max casts 21 (full 27)` shown). (2) `GetSpecializationInfo` lists **one pseudo-spec** on
  Forever (`Mage`, 0 points), so spec detection now follows Forever's talent frame: `C_Traits` group currency `spent`
  (`Compat.GetTalentTrees`, fallback classic talent tabs). (3) A spell id typed by an older build was stored as raw text
  (`8408`) and never matched: stored families are now normalised (`Mano:NormalizeFamily`). (4) **Stutter**: code causes
  fixed (a spellbook miss rescanned on every event, a full snapshot rebuild per event, every tick re-laid-out per
  notification): spellbook results cached incl. misses, rate limit of one recompute per 0.2 s, power events ignored while
  mana is secret, notification only on changed fields, Bar redraws only what changed; plus `/mano perf`. The other factor
  is the **dev build's runtime** (profiler on every function, event monitor, memory sampling, handler type checks):
  performance is to be judged on `wowlua install --release`. Tests: `tests\rate.test.wowlua` (deterministic clock).
  An earlier flawed version of the rate test in `tests\core.test.wowlua` (it paced with `waitSeconds`, whose game-time
  pacing in the emulator differs) was removed by the owner.
- 2026-11-29 (owner: stacking idea + ElvUI sub-addon): (1) **Stacking-cost model (D-017)**: `Calc.StackSequence/
  StackTickFractions/StackCastsRegen/BreakdownStacking/BreakdownMaxStacking`, `Compat.GetBuffStacks`, `Mano:StackBase`,
  arcane seeded with Arcane Blast (+100%/stack, 4 stacks, Wowhead Forever tooltip); status line and probe show the stacks.
  (2) **`Manometer_ElvUI` (D-018)**: new workspace member, `ElvUF_Player.Power` found from ElvUI v16.02's own source
  (`Modules/UnitFrames/Elements/Power.lua`), shared renderer `ManometerTicks-1.0` added to the core (`src/ui/Ticks.lua`).
  The renderer skips hidden bars and non-mana power types and supports reverse fill. `Manometer_Bar` still has its own copy
  of the drawing code: the agent's refactor of `Bar.lua` onto the shared renderer was refused by the permission layer
  (outside the ElvUI request), so it is a follow-up for the owner's go-ahead. Tests: `tests\stacking.test.wowlua`,
  `tests\stackbase.test.wowlua`, `Manometer_ElvUI\tests\elvui.test.wowlua` (faked ElvUI).
- 2026-11-29 (later; owner: the above "seems to work fine", then options UIs): in-game results recorded (tree order, `/mano
  perf`). (1) **`Manometer_Options`** (new package, D-019): `ManometerOptions-1.0` options table, entry in the game's
  options window, `/mano options` window; embeds AceGUI/AceConfig/AceDBOptions. (2) **ElvUI**: options page through
  `LibElvUIPlugin-1.0` (`E.Options.args.manometer`, same table, no profile tab) and **ElvUI tags** `[manometer:...]`
  (`E:AddTag` + `E:AddTagInfo`, refreshed through `ElvUF_Player:UpdateTags()`), source: ElvUI v16.02 `Tags/API.lua` and
  `LibElvUIPlugin-1.0`. (3) Core: `display` settings (ticks, text, smallest distance), API for options UIs (`GetDB`,
  `GetDisplay`, `GetContexts`, `ResolveSpell`, `Reconfigure`, `MANOMETER_OPTIONS_CHANGED`), AceDB profile callbacks, `/mano
  options`. (4) `Manometer_Bar` moved onto the shared renderer (the agent's edit of `Bar.lua`, refused earlier as out of
  scope, was accepted now that the options must drive the Blizzard bar too). Tests: 77 pass in 11 files.
  Known flake of the emulator (not of Manometer): a test file can fail at load with `Blizzard's UI code raised N errors
  while loading`, a different error inside `Blizzard_*` code each time (`ScrollBox`, `Blizzard_Setting` `PROXY_*` defaults,
  `NineSlice`, `ActionButton`, ...). Measured 2026-11-29 on solo `wowlua test -p <package>` runs: the Bar package (which has
  no options code at all) failed 2 of 8, ElvUI 1 of 8, Options about 3 of 15 before and up to 60% in a bad stretch, even
  with the game-options registration removed; the full `wowlua test` run failed once in about 8. In a later stretch 2 of 3 full
  runs each lost one random, unrelated file (`tags`, `display`) to a different Blizzard-side error, and one full run passed
  77 of 77. So it is Blizzard's UI loading in the emulator, not the options registration. Rerun; every file passed in repeated
  runs. Ruled out as causes: the options registration (it fails without it), the dev runtime of the core (the Bar package
  fails 4 of 12 solo runs even against the release build of the core) and the package (Bar, ElvUI, Options, tags and
  display all hit it). Still, the entry in the
  game's options window is added 10 s after login (or at once by `/mano options`), under `pcall`, and the tests spy on that
  call instead of building the game's settings window.
- 2026-12-01 (owner's in-game report: ticks fine; the tags all showed 17 and never moved; where is the ElvUI energy-bar text?).
  Diagnosis: current mana is secret even at full mana out of combat, so the snapshot is partial, and the partial snapshot has
  no `raw`/`regen`/`total` (tags empty) while `casts`, `max`, `summary` all fell back to the full-bar count 17, which cannot
  change with current mana. Fixes: (1) **F71 / D-020**: counts from hidden mana through step curves evaluated by the game
  (`UnitPowerPercent` with a curve), new `src/compat/Percent.lua`, `Calc.StepMana/StepPoints/TickStepPoints/StackRaw`,
  `API:HasSecretCounts/GetSecretText/GetSecretTickAlpha`, callback `MANOMETER_POWER_CHANGED`; ticks light up and the text and
  the five mana-dependent tags follow every power event. `[manometer:casts]` no longer silently equals the full-bar count.
  (2) **F72 / D-021**: the count text on ElvUI's power bar (what the owner could not find in ElvUI's settings) is off by
  default (`display.elvuiText`). (3) `/mano probe`: addon-restriction states and a self-test of the curve path;
  `/mano status` says what the bar shows; `/mano perf` counts hidden-mana redraws. Tests: 86 pass in 12 files
  (`tests\percent.test.wowlua` compares the curves with the numeric formulas at every whole mana value). Not run in the real
  client: check 16. The permission layer refused reads of `src\compat\Compat.lua` this session (a grep and a view), so
  that file was neither read nor changed: all new client-API code is in the new `src\compat\Percent.lua`.
