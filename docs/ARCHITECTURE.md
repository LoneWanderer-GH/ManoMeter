# Architecture

Status: 📐 design. Constraint from the owner: **the core is independent of any cast-bar/unit-frame addon**, works
with Blizzard's default UI, and UI replacements are optional dependencies (ElvUI first).

## Packages (core addon + sub-addons)

```mermaid
flowchart LR
    subgraph core["Manometer (core, required by all)"]
      CTX["context<br/>(PvE detection)"]
      PLY["player<br/>(class/spec/race/role)"]
      SPL["spells<br/>(candidate + rank resolver)"]
      CAL["calc<br/>(pure formulas)"]
      CON["consumables<br/>(bag scan, cooldown groups)"]
      PRC["procs<br/>(free-cast sources)"]
      STO["model + API<br/>(data-broker object, callbacks)"]
      DB["db / profiles"]
      REC["recorder<br/>(encounters, FSR)"]
      CMD["slash commands"]
    end
    OPT["Manometer_Options<br/>(options table, game options window, /mano options)"]
    BAR["Manometer_Bar<br/>(mana bar decoration: ticks at k × cost)"]
    ELV["Manometer_ElvUI<br/>(optional ElvUI, ticks on ElvUI's player power bar)"]
    FMF["Full Mana Forever<br/>(optional dependency, future)"]
    OTH["Any third-party addon / LDB display"]

    CTX --> SPL
    PLY --> SPL
    SPL --> CAL
    CON --> CAL
    PRC --> CAL
    CAL --> STO
    DB --> SPL
    STO --> BAR
    STO --> ELV
    STO --> OTH
    STO --> REC
    OPT --> DB
    ELV --> OPT
    FMF -.-> CON
```

| Package | TOC | Role | Depends on |
|---|---|---|---|
| `Manometer` | core | State, formulas, API, profiles, recorder, slash command. **The core draws nothing by itself**: it ships the UI-less toolkit `LibStub("ManometerTicks-1.0")` (`src/ui/Ticks.lua`), a tick renderer that display sub-addons attach to *their* bar (`Ticks:Attach(statusBar, opts)` -> decoration with `Refresh`/`Detach`); frames exist only once a sub-addon attaches. | LibStub, CallbackHandler-1.0, LibDataBroker-1.1, AceAddon, AceEvent, AceTimer, AceHook, AceConsole, AceDB, AceLocale (D-005: Ace3 as much as necessary) |
| `Manometer_Bar` | sub-addon | Decorates the Blizzard **mana bar** (player frame) with ticks at k x cost (D-014); its own movable bar when no host exists. Cast-bar decoration is deferred (F21). Reads the core **only through `LibStub("Manometer-1.0")`** (D-006) and draws with the shared `ManometerTicks-1.0`, so it honours the display options. | `Manometer` |
| `Manometer_Options` | sub-addon | **Implemented (v0).** The options table `ManometerOptions-1.0`, the game's options window entry, the standalone window (`/mano options`). Embeds AceGUI, AceConfig, AceDBOptions. Loads at login (load-on-demand later). See "Options surfaces". | `Manometer` |
| `Manometer_ElvUI` | sub-addon | **Implemented (v0).** Attaches `ManometerTicks-1.0` to ElvUI's player power bar `ElvUF_Player.Power` (a StatusBar; fill direction and size are read from the bar, so ElvUI's reverse fill works) and follows ElvUI through a `hooksecurefunc` on `UF:Configure_Power`, which ElvUI runs on every settings change and which may replace or re-level the bar. Hidden bars and non-mana power types are skipped. Also registers the **ElvUI tags** `[manometer:...]` and the **options page** inside ElvUI's config (see "Options surfaces"). ElvUI is an **optional** dependency (`## OptionalDeps: ElvUI, Manometer_Options`, load order guaranteed, no hard failure without it, and testable without ElvUI); without `ElvUF_Player` (ElvUI unit frames disabled) it does not decorate any bar. | `Manometer`, `ElvUI` and `Manometer_Options` (both optional) |
| `Manometer_<UI>` | future | **One sub-addon per supported UI addon that draws a mana bar** (owner, D-006), same pattern, each a consumer of the public API. | |
| `Manometer_Stats` | future | Views and advice on recorded data (F36, F60-F63). | `Manometer` |

Sub-addons are optional: removing one never breaks the others. The recorder lives in the core so that data keeps
being collected even without any display.

## Layers inside the core

| Layer | Files (planned) | Rule |
|---|---|---|
| `compat/` | client family, API adapters (spell cost, spellbook, talents/spec, container items, secret checks); `compat/Percent.lua`: the hidden-mana curves (F71: step curves built from `Calc.StepPoints`, evaluated by `UnitPowerPercent`, text through `C_StringUtil`) | The only place that touches client-specific API. |
| `data/` | seed tables: role by class/tree, basic spell families, proc sources, consumable items + cooldown groups | Declarative, sourced, each row flagged `verified = false` until checked in game. |
| `calc/` | pure functions: `casts(...)`, `regen`, `procs`, `consumables` | No `_G` access, testable by `tests\*.lua.test` under plain Lua 5.1. |
| `state/` | context, player, resolved spell, cached cost/mana inputs, dirty flags | Event-driven recomputation (see below). |
| `api/` | data object, callbacks, getters; `ui/Ticks.lua` (the shared tick renderer, `ManometerTicks-1.0`, no frame until attached) | The stable surface. |
| `recorder/` | encounter segmentation, per-cast recording, FSR timer | Writes to the DB only on fight end. |
| `db/` | AceDB defaults, profile keys, migrations | Versioned schema (F45). |
| `commands/` | `/mano` | Thin. |

## Recompute triggers (no polling) and cost model

Events that mark the snapshot dirty: `UNIT_POWER_UPDATE` / `UNIT_MAXPOWER` (player), `SPELLS_CHANGED` (rank change),
talent/spec events (`PLAYER_TALENT_UPDATE`, `ACTIVE_TALENT_GROUP_CHANGED`: names unverified on Forever, registered
defensively), `PLAYER_ENTERING_WORLD`, `ZONE_CHANGED_NEW_AREA`, `GROUP_ROSTER_UPDATE` (context),
`PLAYER_REGEN_DISABLED/ENABLED` (mana may turn secret or readable with the combat state). Planned: `BAG_UPDATE_DELAYED` +
item cooldown events (consumables), aura events (proc and cost-reducing buffs). Exact event names per client are tracked
in [API_COMPATIBILITY.md](API_COMPATIBILITY.md).

The work per event is bounded by design, because mana events fire at regeneration rate and a UI addon must not be the
reason for stutter (measured with `/mano perf`):

| Rule | Why |
|---|---|
| Recomputes are **rate-limited** to one per 0.2 s and coalesced (`MarkDirty`), whatever the event rate | an event storm costs at most 5 recomputes per second |
| **Power events with secret current mana** (`OnPowerUpdate`) do **not** recompute the snapshot more than once per 2 s (the casting regen may have changed) | the partial snapshot (ticks, max casts) does not depend on current mana |
| ...but they fire `MANOMETER_POWER_CHANGED`, at most every 50 ms, for displays that read the hidden mana through game-evaluated curves (F71, [FORMULAS.md](FORMULAS.md) C10): a redraw is one `UnitPowerPercent` call and one `SetAlpha` per tick plus the text, no allocation | ticks and counts must follow every cast and regen tick |
| Spellbook results are **cached, misses and "API unavailable" included**, until `SPELLS_CHANGED` (`GetRanks`) | a full spellbook walk allocates per slot; a spell missing from the book used to be rescanned on every event |
| The picked rank, the seed spell name, the normalised family name and the spec are **cached** (spec for 30 s or until a talent event) | reading talent trees and resolving ranks allocates tables |
| `MANOMETER_UPDATE` fires **only when a displayed field changed** (`sameShown`) | with a full snapshot, mana moving inside one cast count changes nothing a display shows |
| Displays redraw **only what changed** (`Manometer_Bar`: layout, colours and text tracked separately) | positioning 20+ tick textures per notification was the other recurring cost |

Counters behind `/mano perf`: recomputes, unchanged (no notification), displays notified, power events handled without a
recompute, hidden-mana redraws, spellbook scans, recompute time (total, average, max). A **dev build** of the addon adds its own overhead (every function
profiled, every event monitored, memory sampled, handler parameters type-checked): judge performance on a **release**
build (`wowlua install --release`), see the README.

## Public API (data-broker style)

Goal: any addon can read and subscribe without knowing about Manometer's UI.

- A **LibDataBroker-1.1 data object** `Manometer` (`type = "data source"`) whose `text` is the short summary
  (for example `42 / 51`) and with attributes updated on every recompute, so Titan/ChocolateBar-like displays work
  for free.
- A **CallbackHandler** registry `Manometer.callbacks` with `MANOMETER_UPDATE` (new snapshot, only when something shown
  changed), `MANOMETER_CONTEXT_CHANGED` and `MANOMETER_OPTIONS_CHANGED` (settings or profile changed: displays re-read
  their options), `MANOMETER_SPELL_CHANGED` (planned).
- For options UIs: `API:GetDB()` (the AceDB object), `API:GetDisplay()`, `API:GetContexts()`,
  `API:ResolveSpell(text)` (name, link or id -> the client's spell name), `API:Reconfigure()` (call after changing settings),
  `API.OpenOptions()` (provided by `Manometer_Options`).
- For displays while the game hides current mana (`snapshot.partial`, F71): `API:HasSecretCounts(snapshot)`,
  `API:GetSecretText(which, snapshot)` (`"raw" | "regen" | "total" | "casts" | "summary"` -> a string that only the game can
  read), `API:SetSecretTickAlphas(textures, fractions, count, snapshot)` (the game sets each tick's alpha), `API.TICK_ALPHA`
  and the callback
  `MANOMETER_POWER_CHANGED` (redraw now). Their results are **secret values**: hand them to `SetText`/`SetAlpha` or return them
  from a tag; never test, compare, count or concatenate them. They are inert (`false` / `""`) when the curve API is missing
  or raised, then displays fall back to the plain version (every tick lit, `max N`).
- `LibStub("Manometer-1.0")` (decision D-006: no bare global) with read-only getters:
  `GetSnapshot()` returns an immutable table:

```text
snapshot = {
  valid = true | false,          -- false when inputs are unavailable
  reason = nil | "secret" | "no-spell" | "spell-not-learned" | "no-cost" ...,
  partial = true | nil,          -- current mana is secret: only cost, max, totalFull and the ticks are present
  context = "raid-25", role = "heal",
  spell = { id, name, rank, source = "auto" | "rank-cap" | "override" },
  cost = 330, castTime = 2.5, regenPerSec = 14.2,
  casts = { max = 51, raw = 42, withRegen = 47, withProcs = 49, withConsumables = 61,
            total = 61, totalFull = 77 },
  breakdown = { raw = 42, regen = 5, procs = 2, consumables = 12 },
  procRate = 0.08, procsAreEstimate = true,
  consumables = { { itemID, count, restore, cooldownGroup, readyIn }, ... },
}
```

Field names are a draft; the contract is frozen at the first release and versioned (`Manometer.API_VERSION`).

## Saved variables

- `ManometerDB` (AceDB): profiles (per character, realm, class, shared, plus create/copy/delete/reset),
  global options, per-context spell/rank overrides (inside the profile).
- `ManometerStats` (separate global SV so that it can be wiped or exported alone): encounter records, see
  [TRACKING.md](TRACKING.md). Keyed by realm/character/class, with a schema version.

## Presentation model (decoration)

```text
mana bar  |████████████████▌░░░░░░░░░░░░░░░░|  max 51 casts
          ▏ ▏ ▏ ▏ ▏ ▏ ▏ ▏ ▏ ▏ ▏ ▏ ▏ ▏ ▏ ▏    tick = one cast of the chosen spell
          ^ raw remaining 42   ^ +regen 5    ^ +procs 2    ^ +consumables 12
cast bar  Frostbolt [Rank 11]  cost 290  ·  42 left  (61 with consumables)
```

Rendering rules: ticks are textures positioned from the snapshot; the bar is never re-created, only decorated;
numbers use the snapshot only (no formulas in UI code); when the snapshot is invalid the decoration hides or
shows `?` instead of zero.

## Options surfaces

One options schema, several surfaces (F41-F44): slash command, standalone window, Blizzard panel entry,
ElvUI config tab. The schema is AceConfig-style data (D-005); surfaces are renderers.

- **The schema** is built by `LibStub("ManometerOptions-1.0"):GetOptions(flags)` (`Manometer_Options/src/Options.lua`): an
  AceConfig group with the tabs *General* (status line, mode), *Spell* (the monospell: spell input, rank mode and number),
  *Circumstances* (one group per context: override checkbox + spell + rank, only active in Advanced mode), *Display*
  (ticks, count on Blizzard's bar, count on ElvUI's bar (`display.elvuiText`, off by default: ElvUI's own text fields take
  the tags), smallest tick distance) and, unless `flags.profiles == false`, *Profiles* (AceDBOptions). It only reads and
  writes the saved settings through the public API (`API:GetDB()`) and then calls `API:Reconfigure()`, so the core
  recomputes and every display re-reads its options (`MANOMETER_OPTIONS_CHANGED`).
- **Game options window + standalone window** (`Manometer_Options/src/Panel.lua`): the schema is registered with
  AceConfigRegistry/AceConfigDialog, added to the game's options (`AddToBlizOptions`) and opened by `/mano options`
  (`API.OpenOptions`, set by this addon). AceGUI, AceConfig and AceDBOptions are embedded in this addon only.
- **ElvUI** (`Manometer_ElvUI/src/Options.lua`): through `LibElvUIPlugin-1.0` (`RegisterPlugin`), ElvUI calls back when its
  options load (`/ec`) and the same schema (without the profile tab, ElvUI has its own) is inserted as
  `E.Options.args.manometer`, plus a **Tags** tab listing the ElvUI tags (below). Needs `Manometer_Options` loaded; without
  it the tags still work and there is no page.
- **ElvUI tags** (`Manometer_ElvUI/src/Tags.lua`): oUF tags registered with `E:AddTag` and described with `E:AddTagInfo`
  (category *Manometer*, so they also show in ElvUI's own tag list). They describe the player (`unit == "player"`; empty on
  other units) and are refreshed on ElvUI's own events and whenever the snapshot changes (`ElvUF_Player:UpdateTags()`):

  | Tag | Content |
  |---|---|
  | `[manometer:casts]` | casts left: raw + regen + procs + items (game-computed while mana is hidden; empty at 0) |
  | `[manometer:summary]` | the bar's text: `7+2=9` (game-computed while mana is hidden) |
  | `[manometer:raw]` `[manometer:regen]` `[manometer:total]` | raw / regen-extra / total casts (game-computed while mana is hidden; empty at 0) |
  | `[manometer:max]` `[manometer:full]` | casts of a full bar / total from a full bar with regen |
  | `[manometer:cost]` | mana cost of one (first) cast |
  | `[manometer:spell]` `[manometer:rank]` | tracked spell and its rank |
  | `[manometer:stacks]` | buff stacks of a stacking-cost spell (Arcane Blast), else empty |
  | `[manometer:context]` | detected circumstance (solo, party-5, raid-25, ...) |

  They go in any ElvUI text field that takes tags, for example *Unit Frames > Player > Power > Text Format*. While the game
  hides current mana, the five mana-dependent tags return a string only the game can read (curve result through
  `C_StringUtil`, F71): fine in a text field next to other tags, but not for any addon-side logic. The core's
  LibDataBroker object `Manometer` also appears as an ElvUI **datatext** by itself, since ElvUI lists every LDB source.
- Not done yet: option texts are English only (F46), `Manometer_Options` loads at login rather than on demand, no options
  for the colours or the position of the count.
