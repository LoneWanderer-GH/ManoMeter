# Contexts, spec/role and spell selection

Status: 📐 designed, 🔬 API checks pending ([API_COMPATIBILITY.md](API_COMPATIBILITY.md)). PvP is out of scope.

## 1. PvE contexts ("pve detection module", F01)

| Context key | Meaning | Detection (draft) |
|---|---|---|
| `solo` | not grouped (added; implied) | `GetNumGroupMembers() <= 1` |
| `party-world` | party of up to 5, **outside** an instance | in a party, `IsInInstance()` false |
| `party-5` | 5-man dungeon instance | `instanceType == "party"` |
| `raid-10` | 10-man raid instance | `instanceType == "raid"` and `maxPlayers == 10` |
| `raid-20` | 20-man raid instance | `maxPlayers == 20` |
| `raid-25` | 25-man raid instance | `maxPlayers == 25` |
| `raid-40` | 40-man raid instance | `maxPlayers == 40` |
| `raid-world` | raid group outside an instance (D-008) | `IsInRaid()` true, `IsInInstance()` false |

- Inputs: `IsInInstance`, `GetInstanceInfo` (type, difficulty, `maxPlayers`), `IsInRaid`, `GetNumGroupMembers`.
- `maxPlayers` can be 0 or dynamic for some instances and flex/scaling modes: unmatched values fall back to the
  nearest bucket from the group size, and the fallback is shown in the debug output.
- A raid group **in the open world** has no instance size: context `raid-world` (D-008, accepted). It inherits the
  nearest raid bucket's overrides (by group size) unless it has its own.
- Battlegrounds/arenas: `pvp`, **context disabled** (no snapshot, no recording).
- Recompute on `PLAYER_ENTERING_WORLD`, `ZONE_CHANGED_NEW_AREA`, `GROUP_ROSTER_UPDATE`.
- Context changes publish `MANOMETER_CONTEXT_CHANGED`; overrides are looked up by context key.

## 2. Player profile: class, spec, race, role

| Input | Classic-style clients | Forever |
|---|---|---|
| class | `UnitClass("player")` token | same |
| race | `UnitRace("player")` token | same |
| spec | **dominant talent tree** (most points spent; `GetTalentTabInfo`-style API) | the client UI code uses the retail model (`C_SpecializationInfo`, `C_ClassTalents`) and has no classic talent-tab API: use the spec API after in-game verification |
| role | derived from class + spec through a data table: `offense`, `heal`, (`tank` noted, not used for mana spells in v1) | same |

- Offensive spec => the *offensive* basic spell; healing spec => the *healing* basic spell (F03).
- Race is carried in the profile for racials that change mana economy (regen, mana returns) and for future data
  (for example mana-restoring racials). It does not change the spell choice in v1.
- Hybrid cases (shadow priest, feral druid, elemental/restoration shaman...) are role-table rows with the
  override as safety valve. The user can always force the role.

## 3. Basic spell detection (F04)

"Basic" = the spell the player spends most of the mana on in normal play for that class/spec/context. v1 uses a
**seed table** (class x spec/tree x role x context -> spell *family*), with a **heuristic fallback**.

```text
seed[class].specs[spec][role][context] = { primary, primaryId, secondary = { { family, id, use = "proc"|"debuff" } } }
primary = English name (docs, logs); primaryId = a spell id of the family (any rank): the client's own name for that id,
          in its own locale, is what is matched in the spellbook. Ranks themselves always come from the spellbook.
```

- Healing examples to seed (to verify): single-target heal of the class (Flash Heal / Greater Heal, Holy Light /
  Flash of Light, Healing Wave, Regrowth / Healing Touch...). Offensive examples: Frostbolt/Fireball/Arcane
  Missiles, Shadow Bolt, Lightning Bolt/Chain Lightning, Starfire/Wrath, Smite, Mind Blast... The choice per
  context is data, not code: a raid of 25 may prefer a different spell than a 5-man.
- The seed table is produced from a sourced dataset by a script (kept in `agent-tools`, with the owner's
  agreement) and every row carries `verified`.
- **Fallback heuristic** when no seed row matches: among learned spells with a mana cost and a cast time (>0 or
  channelled), pick the family with the highest cost*frequency prior for the class tree; if still ambiguous,
  expose "choose your spell" in the options and show nothing until chosen (never guess silently).

## 4. Rank selection (F05-F07, F09)

The selection is made in two layers (D-015). `profile.mode` is `mono` (default) or `advanced`.

| Mode | Behaviour |
|---|---|
| **`mono` (default, monospell F09)** | For classes/specs where one spell is >90% of the rotation: the spec's **dominant spell is applied in every context**. The user may fine-tune this single choice: another spell (`profile.mono.family`, `/mano spell <name\|auto>`) and a rank cap (`profile.mono.cap`: `auto`, a fixed rank `n`, or `-n` = n ranks below the highest; `/mano rank`). Per-context overrides are ignored. |
| **`advanced`** | The mono choice stays the default, and the user can change the dominant spell and rank **per circumstance** (F07): per context a `[ ] override` checkbox + spell dropdown + rank dropdown. An enabled override defines the spell and rank of that context (rank `auto` if none is set); a context without an enabled override keeps the mono choice. |

Rank rule in all cases: **auto = highest learned rank** of the selected family, a cap picks the highest learned rank not
above it (or the lowest learned if the cap is below all). Precedence: enabled per-context override (advanced only) >
mono choice (spell + rank cap) > seed dominant spell at the highest rank. The dropdowns only list **learned** ranks of
spells of the player's class that cost mana. Re-evaluated when a new rank is learned (event-driven), when the spec
changes and when the context changes. Rank string comes from the spell subtext (`GetSpellSubtext`, as `ElvUI_SpellRanks`
does), and ordering uses the rank number, not the text.

## 5. First seed: mage (D-013) and the dominant spell per spec

v1 seeds the **mage** only, offensive specs only, **per spec**. The spec is the **dominant talent tree** (most points spent,
`Seed.DominantTree`; a tie or no points falls back to frost), mapped to a key by the tree order in `Seed.treeOrder`
(1 arcane, 2 fire, 3 frost, unverified: `/mano probe` lists every tree with its name and points). Each row holds a
**spell id** from Wowhead Forever, used only to read the client's own (localized) spell name; ranks always come from the
spellbook. Every row is `verified = false` until checked in game.

| Spec | Dominant spell (`primary`, id) | 2nd spell (`secondary`, future use F60/F61) | Source |
|---|---|---|---|
| Frost | Frostbolt (116) | Ice Lance (1312002), for Fingers of Frost procs | Owner 2026-11-28; Wowhead Forever frost rotation guide and spell tooltips |
| Fire | Fireball (10151, a rank id) | Scorch (10207, a rank id), kept at 5 stacks, debuff refresh | Owner 2026-11-28; Wowhead Forever fire rotation guide |
| Arcane | Arcane Blast (1239700), a **stacking-cost** spell (+100% per cast, up to 4 stacks, modelled by [FORMULAS.md](FORMULAS.md) C9) | candidates: Arcane Missiles (10212) on Missile Barrage; Scorch is the Arcane Fire filler | Wowhead Forever arcane rotation guide; model proposed by the owner ("ticks for the stacking, then at the max stack value"), seeded by the agent on 2026-11-29, to confirm in game |

Guides read 2026-11-28: `wowhead.com/forever/guide/classes/mage/<spec>/rotation-cooldowns-pve-dps` (patch 1.60.1); spell
facts from `nether.wowhead.com/forever/tooltip/spell/<id>`. Focus clients: **Forever** and **Classic** (D-012).

## 6. Where the choice is stored

In the active AceDB profile ([ARCHITECTURE.md](ARCHITECTURE.md)): `profile.mode` (`"mono"` | `"advanced"`),
`profile.mono = { family, cap }` and `profile.overrides[<context>] = { enabled, family, cap }`, plus `profile.role`
(forced role, default from the seed). Profiles are per character/realm/class with create, copy-from, delete, reset (F40).
