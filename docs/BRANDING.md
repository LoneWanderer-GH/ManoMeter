# Branding: name and icon

Status: 📐 name **Manometer** kept for now (owner decision D-003, may be revisited), icon draft generated.

## Name candidates

The name should be easy to remember, say what the addon does, and work as a slash command and a folder name.

| Name | Idea | Slash | Pros | Cons |
|---|---|---|---|---|
| **Manometer** (working title) | A manometer is a pressure gauge; mana + gauge pun | `/mano` | Memorable, says "gauge", pun on mana, nice icon, distinctive | slightly long |
| Castaway | "How many casts do you have left?" | `/castaway` | Fun, memorable | not obviously about mana, "cast" pun may confuse with cast bars |
| ManaAbacus | Counting beads become the ticks on the bar | `/abacus` | Explains counting | long, less pretty |
| Tally | Tally marks on the bar | `/tally` | Short | generic, likely collisions |
| LastCast | "Your last cast" | `/lastcast` | Easy | dramatic, similar addon names likely |

Before publishing, check CurseForge/WoWInterface/GitHub for existing addons with the same name
(not done yet).

## Icon

Two uses (F51):

1. **Addon list and GitHub**: `## IconTexture:` in the TOC (a texture path inside the addon folder, or a stock
   `Interface\Icons\...` as CoolLine does) and the repository social image.
2. **In-game frame**: the options window/Blizzard panel header and the data-broker object icon (square, 64x64).

Concept: a polished brass pressure gauge whose dial is filled with swirling blue mana and a glowing needle,
tick marks around the glass (the ticks of the mana bar). Draft:
[docs/img/icon-manometer-draft.png](img/icon-manometer-draft.png) (1024x1024 PNG, AI-generated draft,
**master only**).

Delivery tasks (not done):

- Downscale to 64x64 and 128x128 and 256x256 (power-of-two sizes are required), export as **TGA** (32-bit) or BLP
  for the client; a small 16x16 variant for the data-broker icon, simplified (dial + needle).
- Add the border/rounding consistent with WoW icons if needed.
- TOC: `## IconTexture: Interface\AddOns\Manometer\assets\icon` (the path format must be checked on each client).
- Provenance: record the generation tool and prompt; replace with hand-made art if the owner prefers.

Alternative concepts if the name changes: a lone potion bottle on an island (Castaway); an abacus with glowing
blue beads (ManaAbacus); tally strokes carved in a mana crystal (Tally).
