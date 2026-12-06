# Roadmap

Milestones are ordered by risk: verify the unknowns first, then build the core, then decorate, then record.
Maturity of each feature lives in [FEATURES.md](FEATURES.md).

| Milestone | Scope | Features | Exit criteria |
|---|---|---|---|
| **M0 Foundations** | Repo skeleton, TOC (Forever target only, D-012), `.pkgmeta`, CI from `addon-tooling`, test harness: prove `wowlua init --from-toc` + `wowlua test` in a sandbox copy (D-002), fallback `tests\*.lua.test`; `compat/` stubs; in-game *probe* command that prints the API checklist results | F53, F54 | CI green; checklist in [API_COMPATIBILITY.md](API_COMPATIBILITY.md) filled for Forever; D-002 verified or fallback chosen |
| **M1 Core numbers** | Context (incl. `raid-world`) + player + **mage** seed table (names first, IDs sourced and verified on Forever), rank auto-detect, cost, C1-C3, snapshot, API (`LibStub("Manometer-1.0")` + data object), `/mano` (`status`, `spell`, `rank`), monospell mode draft | F01-F06, F09, F10-F12, F22, F41, F23 | Numbers correct on a mage test character; unit tests for formulas |
| **M2 Display** | `Manometer_Bar`: ticks at k x cost and counts on the **mana bar only** (D-014); cast bar deferred | F20 | Works with the Blizzard UI on Forever |
| **M3 Profiles and options** | AceDB profiles (copy/delete/reset), overrides (global rank cap, per-context), standalone UI, Blizzard panel | F07, F40, F42, F43, F45, F46 | All options reachable by command and UI |
| **M4 ElvUI** | `Manometer_ElvUI`: decoration (power bar) and options inside ElvUI | F24, F44 | Works with ElvUI on Forever |
| **M5 Procs and consumables** | Talent proc table, manual proc input, bag scan, cooldown groups (seeded + learned), C4/C5 | F13, F14, F15, F17 | Consumable counts verified against real bags |
| **M6 Tracking** | Encounter segmentation, offense by target, healing by role/class, FSR uptime, level filter, storage A + B (per-fight log + rolling aggregate), own spellcast events | F30-F35 | Recorded fights match reality on a test dungeon |
| **M7 Wider coverage** | More classes and specs in the seed table, then Classic/BCC clients after in-game verification | F04, F25 | Class and client coverage table published |
| **Later / growth** | Advice and derived data; debuff budget; cast timeline; storage D and E; export; combat-log source; cast-bar decoration; Full Mana Forever (not studied); other UI replacements | F16, F21, F25, F36, F60-F67 | Owner priorities |

## Cross-cutting tasks

- Name and icon: the name is kept for now (D-003); the icon is TGA/BLP-converted for the addon list ([BRANDING.md](BRANDING.md)).
- Localisation: English first, French next (the owner works in both).
- A `MAINTENANCE.md` in CoolLine's style once there is code: API update workflow, CI notes.
- Decide the git/submodule situation (D-004, deferred by the owner: no `git init` yet).

## Known risks

| Risk | Impact | Mitigation |
|---|---|---|
| Player mana is secret in some Forever situations | Live decoration impossible there | Degraded mode; verify first (checklist #2) |
| Seed data errors (spell IDs, proc rates, item groups) | Wrong numbers | Sourced, flagged unverified, tests, in-game verification |
| Spec/talent API differs per client | Wrong role | Adapter with feature tests, manual role override |
| Dungeon bosses may not fire `ENCOUNTER_*` on classic clients | No per-boss recording | Fallback segmentation by combat + boss flag |
| Overlap with existing addons (ElvUI_SpellRanks) | Duplicated cast-bar text | `Manometer_ElvUI` detects it and avoids double rank text |
