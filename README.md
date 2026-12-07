<div align="center">

<img src="docs/img/icon-manometer-draft.png" width="128" alt="Manometer icon (draft)">

# Manometer *(working title)*

**How many casts do you have left?**
*A small mana-budget calculator for WoW Classic-family clients: it works out your spell counts and shares them with the UI.*

![Status](https://img.shields.io/badge/status-early%20code-orange) ![Clients](https://img.shields.io/badge/clients-Forever%20first-blue)

[![CurseForge](https://img.shields.io/badge/CurseForge-Manometer-F16436?logo=curseforge&logoColor=white)](https://www.curseforge.com/projects/1857184) [![Downloads](https://img.shields.io/curseforge/dt/1857184?logo=curseforge&logoColor=white&label=downloads)](https://www.curseforge.com/projects/1857184) [![Version](https://img.shields.io/curseforge/v/1857184?logo=curseforge&logoColor=white&label=version)](https://www.curseforge.com/projects/1857184) [![Game versions](https://img.shields.io/curseforge/game-versions/1857184?logo=curseforge&logoColor=white&label=game%20versions)](https://www.curseforge.com/projects/1857184)

</div>

> **State of work: early code, first in-game tests done.** Core maths, context/rank resolution, the mage seed, the public
> API, the mana-bar ticks and the performance fixes work in game on a Forever frost mage (owner, 2026-11-28); the ElvUI
> sub-addon works too ("seems to work fine", 2026-11-29). The options UIs, the ElvUI tags and the **hidden-mana counts** (F71:
> the game's own curves light the ticks and write the numbers while it hides your mana) are tested in the emulator only and
> still need an in-game check.
> Target client: **Forever**, class: **mage** first. The previous ReadyCheck attempt was discarded on purpose:
> *Good To Go* already does that job better. Manometer targets a niche nobody covers well: **mana economics**.
> The name is provisional, see [docs/BRANDING.md](docs/BRANDING.md).

## What it will do

1. Detect the situation (class, spec, race, solo / 5-man / 10 / 20 / 25 / 40-man PvE) and pick the player's
   **basic mana-spending spell**, at its **best learned rank** (or a rank/spell you force).
2. Compute **how many casts** you can still afford, from several angles: full bar, current mana, with regen
   while casting, with free-cast procs, with the potions/runes in your bags.
3. **Show** it: ticks (at k × spell cost) and counts on the mana bar, and **publish** it to any other addon
   through a data-broker style API.
4. **Record** per boss fight what you cast (offensive: by target; healing: by target role and class) and
   healer five-second-rule (FSR) uptime, as raw material for future mana-burn advice.

## Documentation

| Document | Content |
|---|---|
| [docs/VISION.md](docs/VISION.md) | Intent, principles, non-goals |
| [docs/FEATURES.md](docs/FEATURES.md) | **Master register** of every feature and idea, with origin and maturity |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | Core addon + sub-addons, data flow, public API, saved variables |
| [docs/FORMULAS.md](docs/FORMULAS.md) | Exact definitions of every computed number |
| [docs/CONTEXTS_AND_SPELLS.md](docs/CONTEXTS_AND_SPELLS.md) | PvE context detection, spec/role, spell and rank selection, overrides |
| [docs/TRACKING.md](docs/TRACKING.md) | Per-boss cast recording, FSR uptime, storage strategies |
| [docs/API_COMPATIBILITY.md](docs/API_COMPATIBILITY.md) | Verified/unverified APIs per client, secret values, Blizzard UI checks |
| [docs/ROADMAP.md](docs/ROADMAP.md) | Milestones and future development |
| [docs/BRANDING.md](docs/BRANDING.md) | Name candidates, icon concepts |
| [docs/DECISIONS.md](docs/DECISIONS.md) | Decisions taken, open questions |
| [AGENTS.md](AGENTS.md) | Instructions for coding agents working in this repo |

## Maturity legend

💡 idea captured · 📐 designed · 🔬 needs API/in-game verification · 🚧 in progress · ✅ implemented · ✔️ verified in game.
Code that passes the emulator tests but was never run in the game is marked ✅🔬 (implemented, needs in-game verification).

## Build, test, deploy locally (Windows, wowlua)

The project is a [wowlua](https://wowlua.dev) workspace of four addons: `Manometer` (core, `src\`, no drawing of its own),
`Manometer_Bar` (decorates Blizzard's player mana bar), `Manometer_ElvUI` (decorates ElvUI's player power bar, adds an
ElvUI options page and ElvUI tags; ElvUI optional) and `Manometer_Options` (the options in the game's options window and
`/mano options`). Enable the core plus the display sub-addon that matches your UI, and `Manometer_Options` for the GUI.
Run from the repository root:

```powershell
wowlua check                     # static checks (3 W1034 warnings on LibStub are known false positives)
wowlua test --color never        # unit + core tests in the emulated Forever client (first run fetches Blizzard's UI: ~1 min)
wowlua build                     # dev build into dist\dev\Manometer and dist\dev\Manometer_Bar
wowlua test -p manometer-bar     # mana-bar tick smoke test (needs the build above; the member is named by package name)
wowlua test -p manometer-elvui   # ElvUI sub-addon tests on a faked ElvUI (needs the build above)
wowlua test -p manometer-options # options table and panel registration (needs the build above)
```

> **Emulator flake:** a test file can intermittently fail at load with `Blizzard's UI code raised N errors while loading`
> (an error inside `Blizzard_*`, different each time, in any package, not just this one). It is the emulator's loading of
> Blizzard's UI, not a Manometer error: rerun, see [docs/DECISIONS.md](docs/DECISIONS.md) (change log, 2026-11-29).

```powershell
wowlua install --release --wow "I:\BattleNet\World of Warcraft" --client _forever_   # build + copy into the game, no dev tooling
wowlua install --wow "I:\BattleNet\World of Warcraft" --client _forever_             # same, as a dev build (profiler, monitor, /wl)
wowlua dev --wow "I:\BattleNet\World of Warcraft" --client _forever_                 # dev build, watch + sync while you edit
```

`--wow` can also be set once: `$env:WOWLUA_WOW_PATH` or `wow.path` in `~\.wowlua\config.json`. Then `/reload` in game.
`wowlua install` refuses to overwrite folders it did not install (`--force` overrides). The in-game checks to run are
listed in [docs/API_COMPATIBILITY.md](docs/API_COMPATIBILITY.md): start with `/mano probe` then `/mano status` on a mage.

**Judge in-game performance with `--release`.** A dev build instruments every function, monitors every event, samples memory,
records each combat and type-checks handler parameters (that is what `/wl` shows), and that has a cost on high-frequency
events such as `UNIT_POWER_UPDATE`. The release build has none of it (no `wowlua\runtime.lua`, no `WowluaDevDB_*` saved
variables). To see what Manometer itself costs, run `/mano perf` (recompute rate and time, spellbook scans, displays
notified, power events handled without a recompute, hidden-mana redraws) and `/mano perf reset` before a test; the addon's work is bounded by design (see
[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md), "Cost model").

## Options and ElvUI tags

- **Game options window / standalone:** *Manometer* entry (needs `Manometer_Options`), or `/mano options`. Tabs: General
  (status, mode), Spell (monospell and rank), Circumstances (per-circumstance overrides, Advanced mode), Display (ticks,
  count on Blizzard's bar, count on ElvUI's bar (off by default), smallest tick distance), Profiles.
- **ElvUI:** `/ec` > *Manometer* (same tabs without Profiles, plus *Tags*), and the tags below. The tags describe the player
  and are empty on other units; type them in any ElvUI text field that takes tags, for example *Unit Frames > Player > Power >
  Text Format*. ElvUI's text fields are yours: Manometer writes its own count on ElvUI's power bar only if you switch on
  *Show the count on ElvUI's power bar* (off by default).

The game hides your current mana from addons on Forever (`/mano probe` shows why). Manometer still shows the counts that
depend on it: the game itself evaluates step curves on your mana and writes the result (ticks that light up, the count
text, the tags marked "game-computed" below). Those values live only on screen: no addon can read them, so they cannot be
combined with other text by anything but the game (a tag may sit next to other tags, not be compared or calculated).

| Tag | Content |
|---|---|
| `[manometer:casts]` | casts left: raw + regen (game-computed while mana is hidden; empty at 0) |
| `[manometer:summary]` | the bar's text: `7+2=9` (game-computed while mana is hidden) |
| `[manometer:raw]` `[manometer:regen]` `[manometer:total]` | raw / regen-extra / total casts (game-computed while mana is hidden; empty at 0) |
| `[manometer:max]` `[manometer:full]` | casts of a full bar / total from a full bar with regen |
| `[manometer:cost]` | mana cost of one (the first) cast |
| `[manometer:spell]` `[manometer:rank]` | tracked spell and its rank |
| `[manometer:stacks]` | buff stacks of a stacking-cost spell (Arcane Blast), else empty |
| `[manometer:context]` | detected circumstance (solo, party-5, raid-25, ...) |

The core also publishes a LibDataBroker object, which ElvUI lists as a datatext on its own.

## Tooling

`wowlua` builds, tests and installs the addon (D-002). `addon-tooling/` is the shared
[WoWAddonTooling](https://github.com/LoneWanderer-GH/WoWAddonTooling) submodule. Its `addon-ci.yml`, `addon-release.yml` and
`deploy-local.sh` expect a root TOC and `.pkgmeta`, which a wowlua project does not have, so they are **not used**;
[`.github/workflows`](.github/workflows) call its `wowlua-ci.yml` (check, test, package) and `wowlua-release.yml`
(`wowlua publish` to [CurseForge](https://www.curseforge.com/projects/1857184), with the `CF_API_KEY` repository secret).
A manual run of the release workflow is a dry run; publishing a GitHub Release uploads. These workflows have not run on
GitHub yet (see [docs/DECISIONS.md](docs/DECISIONS.md), D-022). After cloning, fetch the submodule (and its nested
`packager`) with `git submodule update --init --recursive`.
