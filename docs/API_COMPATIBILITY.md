# API compatibility and Blizzard UI checks

Owner requirement: the core must be independent of the cast-bar addon and compatible with Blizzard's own UI "if
possible, API and Blizzard UI checks to do to verify that". This page records what was checked and what is still
open. **No claim here is verified in game yet.**

**First target (D-012): Forever (build 1.60.1).** Classic/BCC/Mists columns are secondary and unverified; their
TOC targets are not built or claimed until checked in game.

## Sources used

Local Blizzard UI sources via `agent-tools\wow\sync-ui-source.ps1 -Status` (checked 2026-11-27):

| Client key | Tag / build | TOC interface (addon-tooling flavor) |
|---|---|---|
| classic | 1.15.9 / 1.15.9.70576 | 11509 (`classic`) |
| bcc | 2.5.6 / 2.5.6.70577 | 20506 (`bcc`) |
| mists | 5.5.4 / 5.5.4.71089 | 50504 (`mists`) |
| forever | 1.60.1 / 1.60.1.71139 | 16001 (`forever`) |
| retail (reference only) | 12.1.5 / 12.1.5.70961 | 120105 |

Evidence level: **S** = seen in the generated API documentation of that client, **U** = used by Blizzard's UI code
of that client, **?** = not seen / unknown. The Classic API documentation is partial: a missing entry does not
mean a missing API.

## Findings (from the local sources)

| Need | API | Result |
|---|---|---|
| Spell mana cost | `C_Spell.GetSpellPowerCost(spell)` | U on classic, bcc, mists, forever. S on forever: returns `SpellPowerCostInfo` with `type`, `name`, `cost`, `minCost`, `costPercent`, `costPerSec`, `requiredAuraID`, `hasRequiredAura`; `SecretArguments = AllowedWhenTainted`. |
| Current / max mana | `UnitPower`, `UnitPowerMax` | U everywhere. S on forever: `UnitPower` is `SecretWhenUnitPowerRestricted`. |
| Is power secret right now? | `C_Secrets.ShouldUnitPowerBeSecret(unit, powerType)` | S on forever. `C_Secrets` appears in the UI code of every client (1 file on classic/bcc/mists, 4 on forever): **adapter must feature-test it**. |
| Secret test | `issecretvalue` | U on all clients (22 / 22 / 22 / 30 files). Guard every arithmetic use. |
| Regen | `GetManaRegen` (base, casting), `GetPowerRegen*` | S on forever, `SecretWhenUnitStatsRestricted`. U on classic/bcc/mists. |
| Percent of power, evaluated by the game | `UnitPowerPercent(unit, powerType, unmodified, curve)`, `C_CurveUtil.CreateCurve()`, `LuaCurveObject:AddPoint/SetType`, `Enum.LuaCurveType.Step` | S on forever (local `UnitDocumentation.lua`, `CurveUtilDocumentation.lua`, `LuaCurveObject*Documentation.lua`): `SecretWhenUnitPowerRestricted`, `SecretWhenCurveSecret`; with a curve the result is the curve evaluated on the percent (0..1), **secret while power is restricted**. `LuaCurveObject:Evaluate` takes secrets only from untainted code, so the query must go through `UnitPowerPercent`. ElvUI v16.02 uses the same pattern (`TruncateWhenZero(UnitPowerPercent(unit, nil, true, Float.Percent))`, a step curve of 100 points). |
| Secret number -> text, without testing it | `C_StringUtil.TruncateWhenZero(number)` (empty at 0), `C_StringUtil.WrapString(infix, prefix, suffix)` (joins only if infix is not empty); `FontString:SetText`, `Texture:SetAlpha` accept secrets (`SecretArguments = AllowedWhenTainted`, they flag the Text / Alpha aspect secret) | S on forever (`StringUtilDocumentation.lua`, `SimpleFontStringAPIDocumentation.lua`). Reading back a secret-flagged widget (`GetText`, `GetAlpha`) returns a secret. `SetFormattedText` takes secrets too by its flags, but is not used (the `WrapString` chain is documented). |
| Why mana is secret | `C_RestrictedActions.GetAddOnRestrictionState(type)`, `Enum.AddOnRestrictionType` (Combat, Encounter, ChallengeMode, PvPMatch, Map, Chat), states 0 inactive / 1 activating / 2 active | S on forever. `ContextuallySecret` = "depending upon factors such as addon restriction states, unit disposition". `/mano probe` prints the states: first reading to record (check 2). |
| Spell rank | `C_Spell.GetSpellSubtext` / `GetSpellSubtext` | U everywhere; used by `ElvUI_SpellRanks` on classic, bcc and forever. |
| Spellbook | `C_SpellBook.GetSpellBookItemInfo` / legacy | U everywhere. S on forever (`AllowedWhenUntainted`). |
| Spell/cast events | `UNIT_SPELLCAST_SENT/START/SUCCEEDED/STOP` | S on forever: `UNIT_SPELLCAST_SUCCEEDED` is `SecretWhenUnitSpellCastRestricted`; payload `unitTarget, castGUID, spellID, castBarID` (`castBarID` is `NeverSecret`). `UnitCastingInfo`/`UnitChannelInfo` have the same flag. |
| Combat log | `COMBAT_LOG_EVENT_UNFILTERED` | S on forever: `HasRestrictions = true`. **Do not build the recorder on the combat log.** Use the player's own spellcast events. |
| Spec / talents | `C_SpecializationInfo`, `C_ClassTalents`, `GetNumTalentTabs`, `GetTalentTabInfo` | **Differs.** Forever UI code uses the retail model (`C_ClassTalents` 51 files, `GetNumTalentTabs` 0). classic/bcc/mists UI code references `GetNumTalentTabs` (3 files) and also contains Cata/Mists talent-UI folders using `C_SpecializationInfo`. The adapter must feature-test; confirm in game what each client returns. |
| Instance info | `IsInInstance`, `GetInstanceInfo` (type, difficultyID, maxPlayers), `GetDifficultyInfo`, `IsInRaid`, `GetNumGroupMembers`, `UnitGroupRolesAssigned` | S/U on forever and U elsewhere. In-game values for each Classic raid size still to confirm. |
| Encounters | `ENCOUNTER_START` / `ENCOUNTER_END`, `IsEncounterInProgress` | U in every client (2 files each). **Whether dungeon bosses fire it on each Classic client is unverified.** |
| Item cooldown | `C_Container.GetItemCooldown` / `GetItemCooldown`, `C_Container.GetContainerItemInfo` | U everywhere; S on forever (`AllowedWhenUntainted`). Secrecy of item cooldowns while restricted is not shown in the checked doc lines. Same open gap as CoolLine's `MAINTENANCE.md` (inventory cooldowns). |
| Spell cooldown | `C_Spell.GetSpellCooldown` | S on forever: `SecretWhenCooldownsRestricted`. |
| Blizzard cast bar frame | `PlayerCastingBarFrame` | Defined in `Classic\CastingBarFrame.xml` for classic, bcc, mists and `Mainline\CastingBarFrame.xml` (+ `PlayerCastingBarFrameMixin`) for forever. Same global name on all four. |
| Player mana bar | `PlayerFrameManaBar` | Referenced in 10 UI files on each client; exact frame name per client to confirm before decorating. |
| Rank-less clients | | Forever has ranks (ElvUI_SpellRanks supports it); confirm in game. |

## Consequences for the design

1. **Secret values are a first-class state, and current and max mana are separate cases.** The API documentation of
   Forever (`SecretPredicateAPIDocumentation.lua`, `UnitDocumentation.lua`) gives `UnitPower` the tag
   `SecretWhenUnitPowerRestricted` and `UnitPowerMax` the tag `SecretWhenUnitPowerMaxRestricted`, with two predicates
   (`ShouldUnitPowerBeSecret`, `ShouldUnitPowerMaxBeSecret`) and `GetPowerTypeSecrecy(powerType)`
   (`NeverSecret` / `AlwaysSecret` / `ContextuallySecret`). **Observed in game (2026-11-28, Forever 1.60.1, French client, open
   world, out of combat), from `/mano probe`:** `restrictions=true secrecy(mana)=2 (contextually secret) powerSecret=true
   maxSecret=false | UnitPower=SECRET UnitPowerMax=2772 percent=SECRET`: **current mana is secret, max mana is readable**,
   and so is the casting regen (13.526). Consequence: the snapshot is **partial** (`partial = true`: spell cost, max casts,
   full-bar total, tick positions). Ticks at k x cost need only the
   max, and the bar's own fill already shows where current mana sits among them, so the decoration still works; only the
   counts that need current mana (raw, regen, procs, consumables, total) are unavailable. If max mana is secret too, the
   snapshot is invalid (`reason = "secret"`) and nothing is drawn. Still to record: the same report in combat, in a dungeon
   and during a boss ("contextually" secret). **Observed again 2026-12-01 (owner): even at full mana out of combat in the open
   world current mana is secret (`UnitPower` and `UnitPowerPercent` SECRET, max 2859), and ElvUI still shows the number**: it
   passes the secret value straight to the engine (`AbbreviateNumbers`, `TruncateWhenZero`, status bar values), which an addon may
   do but not read or calculate with. That is the door Manometer uses too (F71, [FORMULAS.md](FORMULAS.md) C10): counts become
   step curves evaluated by `UnitPowerPercent`, drawn by the engine (ticks' alpha, text). They exist on screen only: no
   addon-side decision can use them.
2. **Recorder uses `UNIT_SPELLCAST_SUCCEEDED`** for the player (guarded by `issecretvalue`), not the combat log.
   Casts that arrive with a secret `spellID` are counted as `unknown` and surfaced as a data-quality counter.
3. **Spec and talent access is per-family**, behind `compat/`. **On Forever, `C_SpecializationInfo.GetSpecialization()` is
   not usable** (observed: 1 for a frost mage) **and `GetSpecializationInfo(1)` is a single pseudo-spec** (`specId=1482
   name=Mage points=0`). Forever's own Camelot talent frame reads the three class trees as **`C_Traits` node groups**:
   `C_ClassTalents.GetTraitTreeForSpec(specId)` -> tree id, `C_SpecializationInfo.GetCombatConfigIDForSpecGroup(
   GetActiveSpecGroup())` -> config id, `C_Traits.GetGroupDisplayInfoByTreeID(treeID)` -> groups (`groupID`, `displayName`,
   `orderIndex`), `C_Traits.GetGroupCurrencyInfo(configID, groupIDs)` -> `currencyInfos[].spent`. The dominant tree is the
   group with the most points spent (`Compat.GetTalentTrees`, then `Seed.DominantTree`); a tie or no points means unknown
   (class default spec). Classic-style `GetNumTalentTabs`/`GetTalentTabInfo` is the fallback for other clients. The tree
   order (arcane, fire, frost) and the `spent` field are source-derived and unverified until `/mano probe` lists the trees.
4. **Decoration target** is the player frame's mana bar only (D-014): `PlayerFrame_GetManaBar()`, which Forever's own
   Camelot `PlayerFrame.lua` calls (source-verified), with `PlayerFrameManaBar` as fallback. Decorate with child frames
   and hooks, never replace or taint secure frames; do nothing in combat that would touch a protected frame.
5. Everything is wrapped in feature tests (`C_Secrets and C_Secrets.ShouldUnitPowerBeSecret`, etc.) so a missing
   API degrades a feature instead of raising an error.
6. **Spell names are locale-dependent** (observed: a French client, "Eclair de givre" for Frostbolt). Seeds therefore hold
   a spell **id** and the spellbook is matched on the client's own name for that id (`C_Spell.GetSpellName`); `/mano spell`
   accepts a spell link, an id or a name. Confirmed in game: seed Frostbolt (id 116) is called "Eclair de givre" by the
   client, and `/mano spell 8408` resolved to it (rank 6 was picked because an older `/mano rank -1` was still stored).
7. **Event-rate cost.** `UNIT_POWER_UPDATE` fires at regeneration rate. The first in-game build stuttered; causes found in
   the code: a spell missing from the spellbook was rescanned in full on every event, every event rebuilt the snapshot, and
   every notification re-laid-out all tick textures. Fixed (cost model in [ARCHITECTURE.md](ARCHITECTURE.md)); a dev build's
   instrumentation adds its own overhead on top, so measure on a release build with `/mano perf`.

## Verification checklist (to run in game, per client; record results here)

| # | Check | classic | bcc | forever |
|---|---|---|---|---|
| 1 | `C_Spell.GetSpellPowerCost(<main spell>)[1].cost` matches the tooltip | | | probe costs of Frostbolt ranks 1-7: 25, 35, 50, 65, 100, 130, 160 (2026-11-28); tooltip comparison to record |
| 2 | Is the player's mana secret: `/mano probe` "secrecy" line (restrictions, secrecy(mana), powerSecret, maxSecret) and "addon restrictions" line, in combat, in a dungeon, during a boss | n/a | n/a | open world, out of combat: **current mana secret (powerSecret=true, secrecy=2), max mana readable (2772, then 2859)** (2026-11-28, 2026-12-01: also at full mana); other states and the restriction states: to record |
| 3 | `GetManaRegen()` values, in and out of the five-second rule | | | casting regen readable out of combat: 13.526 (2026-11-28) |
| 4 | Spell subtext gives `Rank N`; the family has the expected ranks | | | **Verified 2026-11-28**: the spellbook scan found ranks 1-7 of Frostbolt (ids 116, 205, 837, 7322, 8406, 8407, 8408) with their ranks and costs |
| 5 | Talent trees: `/mano probe` lists each tree (index, name, points, and the API used); the mage order is assumed 1 arcane, 2 fire, 3 frost (`Seed.treeOrder`) | n/a | | **Verified 2026-11-28**: `GetSpecialization()` = 1 for a frost mage and `GetSpecializationInfo(1)` = one pseudo-spec: unusable; the `C_Traits` groups give `Arcane 2`, `Feu 0`, `Givre 28` points, in the assumed order, dominant tree 3 = frost |
| 6 | `GetInstanceInfo()` `maxPlayers` for 5/10/20/25/40-man instances | | | |
| 7 | `ENCOUNTER_START/END` fires for dungeon bosses | | | |
| 8 | `UNIT_SPELLCAST_SUCCEEDED` spellID is readable for own casts in combat | | | |
| 9 | Item cooldown readable in combat; potion/rune/gem shared cooldowns | | | |
| 10 | `PlayerFrame_GetManaBar()` returns the mana StatusBar and the tick overlay sits on it (fallback `PlayerFrameManaBar`) | | | owner: "seems to work fine" (2026-11-28, after the first ticks) |
| 11 | ElvUI's player power bar `ElvUF_Player.Power` is a StatusBar the ticks sit on correctly (size, reverse fill, level above the fill, below ElvUI's texts) and survives ElvUI settings changes (`UF:Configure_Power`) | | | source-derived from ElvUI v16.02 for Forever (`Modules/UnitFrames/Elements/Power.lua`); to verify in game |
| 12 | The seed ids resolve to the client's spell names (`/mano probe` "seed ... is called ...") | | | Frostbolt (116) = "Eclair de givre" on the French client (2026-11-28); other seeds to record |
| 13 | Addon cost: `/mano perf reset`, play a minute (cast, regen, change zone), `/mano perf`; compare a release build with a dev build | | | **Verified 2026-11-28** (231 s): 6 recomputes, 125 power events skipped, 0 spellbook scans, 1.5 ms total (0.26 ms average, 0.49 ms max) |
| 14 | The *Manometer* entry exists in Forever's options window (added by `AddToBlizOptions`), opens, and a change in it is applied at once (ticks, count, spell, rank); the Profiles tab switches profiles | | | to record |
| 15 | ElvUI: the *Manometer* page appears in `/ec` (plugin callback), a change applies at once, the *Tags* tab lists the tags, and a tag typed in a text field (for example `[manometer:casts]` in Unit Frames > Player > Power > Text Format) shows the value and follows the snapshot | | | to record |
| 16 | **Hidden-mana counts (F71)**: `/mano probe` "percent curves" lines: the curve evaluates (`evaluated=true`, `type=number secret=true`), a FontString accepts the summary text, a Texture accepts the tick alpha; then in game: the ticks light up with the mana bar's fill, `[manometer:raw]`, `[manometer:total]`, `[manometer:summary]` change when casting and regenerating; casting a rank-3 spell (cost 720 on the owner's mage) lowers them | | | to record. Also: do tags returning a secret string render correctly in ElvUI's multi-tag text (`[manometer:spell] ([manometer:rank]): [manometer:casts] / [manometer:summary]`)? |
| 17 | Addon restriction states while mana is secret: the `addon restrictions (0 off, 2 on)` line of `/mano probe` (open world solo, in combat, dungeon, boss, raid) | | | to record: which restriction makes mana secret out of combat |

## First in-game test (Forever, mage)

After `wowlua install` (see the README) and `/reload`:

1. Both `Manometer` and `Manometer: Mana Bar` are enabled in the AddOns list; no Lua error pops up at login.
2. `/mano probe` prints, in order: instance info (check 6), the **secrecy report** (check 2), mana and max (a number or the
   reason), casting regen (check 3), `GetSpecialization` (info only), **one line per talent tree** with points and the dominant
   tree / spec key (check 5), the **seed spell and the name your client gives it** (check 12), then one line per learned rank
   of the dominant spell with spell id and mana cost (checks 1 and 4). Record the lines here. An arcane mage has no seed row:
   `/mano spell <name | link | id>` first (monospell), then `/mano probe` again.
3. `/mano status` prints one line: spell, rank, cost, mana, `max / raw / +regen / +procs / +items = total`, then
   `[context, spec, mode]`. With **secret current mana** it prints a shorter partial line (`max casts`, `ticks only`; the
   counts that need current mana are on the bar and in the tags, computed by the game, not in this line). If
   it prints `no snapshot: <reason>`, the reason says which input failed (e.g. `spell-not-learned`, `secret`, `no-spell`).
   `/mano rank -1` (one rank below the highest), `/mano rank auto`, `/mano spell <name | link | id>` (shift-click a spell
   from the spellbook into the chat line), `/mano spell auto` and `/mano mode advanced|mono` each print the new status.
4. The player mana bar shows 1 px ticks at exact multiples of the dominant spell's cost (the first tick at `cost / max mana`
   of the bar width). With readable mana they are lit up to the raw cast count and dim beyond, plus the count text above the
   bar's right side. With secret mana (F71) the game lights them from your real mana (check 16): same look, the count text
   reads `7+2=9` by the game's own computation; if the curve API fails, all ticks are lit and the text reads `max N`.
5. Join a party / raid group or enter an instance: the context in `/mano status` follows (check 6).
5b. **ElvUI** (check 11): enable `Manometer: ElvUI` next to `ElvUI`. The ticks appear on ElvUI's player power bar. The count
   text is **not** written in the bar unless *Show the count on ElvUI's power bar* is on (off by default): put the
   `[manometer:...]` tags in ElvUI's own text fields instead (F72). Change the player power
   bar in ElvUI's options (height, width, detach, inset, reverse fill): the ticks must follow without `/reload`. With
   ElvUI's unit frames disabled, nothing is drawn by this addon (the Blizzard bar is decorated by `Manometer: Mana Bar`).
5d. **Options** (checks 14 and 15): open the game's options window and find *Manometer* (or `/mano options`). Switch the mode,
   type a spell, change the rank, toggle the ticks and the count: each change applies immediately. In *Circumstances*
   (Advanced mode) enable one circumstance with another spell. In ElvUI, `/ec` > *Manometer* shows the same pages and a
   *Tags* tab: put `[manometer:casts]` in the player frame's power text format (or in a custom text) and watch it follow
   the bar; `[manometer:summary]` equals the bar's own text.
5c. **Arcane** (F68): on an arcane mage `/mano probe` prints the buff stacks of Arcane Blast (a number, or why it cannot be
   read), and `/mano status` ends with `stacking cost: first cast <base>, stacks now <n>`. Cast Arcane Blast a few times
   and check that the first cast cost is stable while the stacks go up, and that the ticks (cumulative costs, then
   repeating at the max-stack cost) do not move.
6. Performance: install a **release** build, `/mano perf reset`, play for a minute, then `/mano perf`. Expect a handful of
   recomputes per second at most, no spellbook scans after the first, and a recompute time well under a millisecond
   (check 13). If the game still stutters, repeat with `/mano perf` on a dev build to separate the addon from the dev tooling.

Not expected to work yet: procs, consumables, tracking, options UI, rank/spell overrides UI (see FEATURES.md).

## Update workflow

Same as CoolLine's: when a new patch or client appears, re-sync the Blizzard sources, re-run the greps behind this
table, update the table and the TOC targets only for clients that pass.
