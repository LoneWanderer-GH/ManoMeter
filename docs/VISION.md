# Vision

## Why this addon exists

The previous attempt (ReadyCheck, a consumable/buff checklist) was dropped: *Good To Go* already does that, and
does it far better. What no addon does well is **answering "how many more casts do I have?"** with a number
that accounts for rank, talents, regen, procs and consumables, and then **making that number available
everywhere** (mana bar, cast bar, other addons).

## Intent in one paragraph

A small, calm addon for **Classic-family clients** (first target: **WoW Forever**; Classic Era and Burning Crusade
Classic follow after in-game verification; the
TOC targets follow `addon-tooling`) that works out a handful of casting-economy numbers for the player's *basic*
mana-spending spell, decorates the mana bar with them (cast bar deferred), exposes them to other addons, and records
what the player actually casts during dungeon boss fights so that future versions can give mana-burn advice.

## Principles

1. **Core first, UI second.** The calculation core is independent from any cast bar or unit frame addon. It must
   work with Blizzard's default UI; replacement UIs (ElvUI first) are optional adapters.
2. **Publish, don't just display.** Every number is available through a data-broker style API so any addon can
   render it.
3. **Explicit beats clever.** Auto-detection (context, spell, rank) gives sensible defaults; the user can
   override everything per context.
4. **Honest numbers.** Estimates (procs, consumables) are labelled as estimates; unknown stays unknown, never zero.
5. **Cheap at runtime.** Event driven, cached, recomputed only when an input changes (mana max, rank learned,
   talents, bags, context). No polling loops.
6. **Safe by design.** Never automate gameplay (no auto potion). Respect combat/secret-value restrictions.
7. **Data you can trust.** No invented IDs or rates; sourced seed data, flagged until verified in game.
8. **Documented as it grows.** Features carry a maturity level in [FEATURES.md](FEATURES.md).

## Non-goals (for now)

- **PvP**: out of scope, the game mode is not available on the target clients for now.
- Replacing a cast bar or a unit-frame addon; Manometer decorates and informs.
- Automatic actions (consuming, casting, targeting).
- A generic spell-rotation or damage-meter addon.
- Retail support (not a target; Retail APIs are only read for reference).

## Audience

Mana-limited casters and healers on Classic-family clients, dungeon and raid leaders curious about mana
efficiency, and addon authors who want the numbers through the API.
