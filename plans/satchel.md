# The satchel: a resource screen and a calm HUD

Grilled on 2026-12-20. Branch `satchel` (worktree `../project-serotonin-satchel`), off main at
v0.34, one commit per phase. A tutorial is being built next to it on `tutorial` (plans/tutorial.md).

**Why:** the HUD stacks one row per resource down the top-left. Past about four kinds it gets
overwhelming, and main now has 26 items (logs, ores, crops, seed, fish).

## Decisions

| Question | Answer |
|---|---|
| Opening it | **I** from play (pauses, like K for skills; I again closes), and a **Satchel** button in the pause menu |
| Look | The menus' own look (`MenuUI`: warm dark panels, wood buttons, gold accent), built like `SkillsScreen` |
| Layout | **Shelves + detail.** Left: one shelf per kind (Logs, Stone & ore, Crops & seed, Fish, Rare finds), with big icon tiles and counts. Right: the selected item, big, with its name, description, where to find it, worth at the market, the projects that want it, and a **Pin** toggle |
| Not found yet | **Silhouettes.** A dark shape, "???", and a hint where to look. You fill in the collection over time |
| Descriptions | **Field-guide warm, two lines:** what it looks like, then where it's found and with which tool |
| Icons | New high-detail icons for every item, made from models built for icons only (`tools/blender/render_icons_hd.py`) and finished in one look (`tools/icon_looks.py`). **The look is the user's pick** (pick page). The HUD and every other place `Items.icon` is used get them too |
| Always-on HUD | **Recent + pinned.** Nothing sits on screen by default. A pickup slides in top-left ("+3 Pine logs", with its icon), adds up while you keep gathering, and fades after a few seconds. **Pins** stay: the **tracked project's** needs pin themselves (e.g. "Pine logs 12 / 40"), plus anything pinned from the satchel, **five at most** |
| Tracking a project | A "Track" toggle on a noticeboard project (one at a time). Its needs pin until it's paid, then the pins quietly go |

## Terms

- **Satchel**: the resource screen (I).
- **Shelf**: one kind's row of tiles on the satchel.
- **Tile**: one item on a shelf: icon and count, or a silhouette.
- **Found**: held at least once in this world (saved, so selling everything doesn't hide it again).
- **Pickup toast**: the short-lived "+3 Pine logs" line on the HUD.
- **Pin**: an item kept on the HUD with its count. Pins come from the tracked project or from the satchel.
- **Tracked project**: the one noticeboard project whose needs are pinned.

## Phases

1. **Icon look pick.** ✅ Candidates in three looks on a pick page ("Satchel icon looks" artifact).
2. **Item facts.** ✅ `Items.DEFS` gains `kind` (shelf), `looks` and `where` (the two description
   lines) and `hint` (for a silhouette). `found` is saved per world (`Satchel` keeps it).
   Test: every item has a kind, both lines, and an icon; found survives save and load.
3. **The satchel screen.** ✅ `SatchelScreen` (shelves, tiles, detail pane, silhouettes), with I and
   the pause-menu button. Test: it opens and closes on I; it shows held, found-but-empty and unfound
   tiles correctly; selecting a tile fills the detail.
4. **The calm HUD.** ✅ The old rows go. In their place: pickup toasts (merging while you gather) and
   up to five pins. Pin and unpin from the satchel. Test: a pickup toast appears and fades; pins
   persist through save and load and are capped at five.
5. **Tracked project.** ✅ A Track toggle on the noticeboard. Its needs pin as "have / need" and clear
   when it's paid. Test: tracking pins the needs, and paying clears them.
6. **New icons in.** ✅ Every item in the picked look in `art/icons/` (256 px; the old 128 px ones
   replaced; the six farm items had none). Fish, seed sacks and grain polished. The market's offer
   buttons cap the icon at 44 px. Full suite. Screenshots in a game window: waiting for the user's OK.

## Picks

- Icon look: **C, engraved field guide** (2026-12-20): watercolour wash, ink lines, hatching. No CC0 set (not approved). Models polished in phase 6.
