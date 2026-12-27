# The old town

A rework of the village into a compact, sun-warmed old town, with new people in it. Asked 2026-12-26
from seven pictures: a painted Italian village on a stream, a narrow ochre street, two market streets,
a square with a bell tower and cafe tables, and Riomaggiore. Nothing here is built yet.

## What's wrong today

- **Too open.** About 21 separate houses stand over 100 m of lawn. In the pictures, joined 2-3 storey
  houses close in both sides of a paved street. This matters more than any texture.
- **One kind of house.** Steep red roofs, dark timber frames, grey plaster, all from one kit.
- **Bare walls and ground.** No balconies, vines, awnings, pots or steps. Grass runs up to the doors.
- **Blocky people.** Villagers are separate boxes posed in code, with no skeleton. The rest of the
  world has since gone realistic.

## Picked (2026-12-26)

1. **Layout: a compact old town.** A paved square with the clock tower, cafe tables and market, narrow
   curving lanes of joined houses, an arched stone bridge. Barns and yards go to the edge.
2. **Upgrades: a faded town, restored.** Every building stands from the start, run-down. Upgrades mend
   it, then dress it. Costs, perks and the town hall's cap stay as they are.
3. **People: a crowd that grows with the town.** The named villagers, plus townsfolk who shop, stroll
   and sit. A few at first, more as the town is restored, most on market day.

4. **Villagers: look B, softened** (2026-12-26, from
   [Old town sample](https://claude.ai/artifact/7QE9qHeiWua8hQryXbVBuf)): real proportions, heads 10%
   bigger, larger eyes, smoother skin. The page's street (three states) drew no changes.

5. **A central market** (asked 2026-12-26, "in the full build, a central market would be nice"): a
   covered hall with stalls round it at the heart of the town, in every layout. Idea, not yet agreed:
   an empty hall while the town is faded, more stalls open as it's restored.

## Kept

The project board and its projects, every building's id, costs, perks and add-ons, walk-in rooms, the
villagers' names, days and work yards, the tavern, dice, market, dog, carter, map editor and saves.

## Assumed (say if wrong)

- Realistic-leaning, like the trees and roads. The painted picture is for mood and colour.
- Old-time country clothes, not the modern ones in the market photos.
- Only the village changes. The farm, Pinewood, canyon and lake stay. The mountains already suit it.
- Only the valley map gets this. Hearthvale, the old map, keeps the old village.
- Everything that ships is CC0 or made by us, because the repo is public.

## The town

- **Place:** the square moves from the green at (140, 214) towards the river (x 212 there), so the
  last houses stand on the bank by the bridge. About 60 m across instead of 100. The walk to the canyon
  gap grows, the walk to the Pinewood shrinks. Drawn to scale before anything moves (phase 2).
- **On the square:** town hall, clock tower, tavern with tables outside, bakery with its terrace,
  market stalls, the well or fountain, the noticeboard.
- **Lanes:** 3-4 m wide and gently curved, so each bend shows a new view. Steps and arches where the
  ground allows. Filler houses (closed doors, lit windows) join the real ones into rows.
- **On the river:** the stone bridge with flower boxes, steps to the water, the fisher, the washhouse.
- **At the edge:** smithy, prospector and ore store on the canyon side, woodcutter and timber yard over
  by the bridge, barn, stable, granary and cart shed to the south.
- **Your home** gets a door on a quiet lane and a balcony.

## The three states of a house

| State | Walls | Roof and openings | Dressing |
|---|---|---|---|
| Faded (tier 1) | cracked, stained plaster, bare stone showing | slipped tiles, shutters closed or hanging | weeds, dry pots |
| Mended (tier 2) | patched, repainted in the house's colour | tiles whole, shutters open, windows lit | first flower boxes |
| Loved (tier 3+) | clean colour, stone door surround | balcony, awning, trade sign | vines, full flowers, lanterns |

The upgrade scene (pieces dropping, then popping in) stays, played on plaster, shutters and flowers.
Tier names and lines that speak of tents, lean-tos and fire pits get rewritten.

## The people

- **One skeleton for everyone**, with real clips blended together: idle, walk, talk, sit, carry, cheer,
  dance, sleep and each trade's work. `Villager` keeps its schedule, walking and seats; only the body
  underneath changes.
- `Elder` has its own copy of the box posing and `ForgeCutscene` poses Greta's arms directly
  (`script_pose`). Both move to the shared body.
- **Named cast:** Mayor Hartwell, Rosa, Greta, Bram, Ollie, Edda, Maud and Old Rowan each get their own
  face, build and clothes. Townsfolk are mixed from shared bodies, clothes and colours.
- **Sources to try:** bodies from MPFB (the MakeHuman add-on for Blender; bundled assets are CC0) and
  Quaternius. Clips from Quaternius' Universal Animation Libraries 1 and 2 (CC0; sitting in the first,
  farming, fishing and drinking in the second). Trade clips they lack are keyed by us in Blender.
  Each pack's licence file is read before use.
- **Not Mixamo:** its files are free in a game but may not be handed out raw, and this repo is public.

## Limits

- **Frame time:** the green took about 10.5 ms on the 1080 Ti at 1080p (plans/trees.md). The new square
  with its full crowd stays within 2 ms of a fresh measurement of main.
- **Crowd:** starting guess 6 townsfolk at first, 25 on a market day. Far ones animate less often and
  none cast far shadows. The number is set by measuring.
- **Loading:** no more than 2 s added to today's 23 s.

## Phases

Each is its own commit. Phases marked **pick** stop for the user's choice on a page.

1. **One corner, finished (pick).** Two joined houses in all three states, a stretch of paving, a
   balcony, vines and flowers, plus two villagers (Greta and Rosa) in 2-3 looks, walking and working.
   Rendered in Blender. This proves the look and the sources before the town depends on them.
2. **The plan of the town (pick).** Three layouts drawn to scale over the real ground and checked for
   overlaps, lane widths, the river, slopes and walking times (`tools/valley/oldtown_layouts.py`):
   A one great square, B river street, C upper and lower town. **Picked: A, one great square** (2026-12-26).
   Found: the west bank is flat (3.0 m) for 110 m; the far bank needs levelling for the woodcutter's
   yard; C's 2.6 m rise has to be built.
3. **The house kit.** Walls, stone corners, low tile roofs, shutters, balconies, arches, stairs and
   paving, with the three states and a set of wall colours, as Blender scripts like `kit_buildings.py`.
   **Built 2026-12-26:** `tools/blender/oldtown_kit.py` makes six houses in three states each (4,100 to
   6,800 triangles), all in seven materials; paint and wear are stored in the mesh and one shader
   (`shaders/old_plaster.gdshader`) flakes and stains every wall. A house can taper for a bend.
   `Building` shows them as they are. Checked by `tools/test_oldtown_kit.gd` and in the game's own
   renderer (`tools/oldtown_shots.gd`, `docs/images/oldtown/kit_in_game.jpg`). 48 loved houses in the
   Playground, High, 1080p: 6.0 -> 8.1 ms a frame down a street, 7.5 -> 8.0 ms from over the roofs.
   Arches over lanes and outside
   stairs wait for phase 5, when the layout says where they go; rooms behind the doors for phase 6.
4. **People's bodies.** The skeleton, clips and named cast in `Villager`, `Elder` and the forge scene.
   Can ship alone, in the old village.
   *First three done 2026-12-26: Greta, Rosa and Bram (`tools/blender/people_kit.py`), on one library of
   30 clips (`people_clips.py`), moved by `scripts/person_body.gd`; `docs/images/oldtown/people_in_game.jpg`.
   Found on the way: villagers whose house is turned on the map faced the wrong way; fixed.*
   *The rest done 2026-12-26: Hartwell, Ollie, Edda, Maud and Old Rowan (`Elder` too, with a crook that
   meets the ground); `docs/images/oldtown/all_the_villagers.jpg`. Work, tavern and forge scene seen in the
   game. Seven of them in view: +335,000 triangles, no frame time that could be told from the noise. Also
   fixed: Greta stood at the anvil's top height in the forge scene. Still toys, until the market and crowd
   (phases 7-8): the stallkeeper, the trader and the carter. Not seen in the game: the mayor's lantern gift.*
5. **The land and layout.** The square, lanes, bridge and filler rows in `tools/valley/make_layout.py`;
   terrain and walkways regenerated; `Player.WORLD_VERSION` raised so nobody loads inside a wall.
   *Done 2026-12-26. The whole town is one plan, `tools/valley/old_town.py`: the square and its hall, four
   lanes and the quay, 25 joined houses, every yard and prop. It checks itself for overlaps and draws
   itself (`python tools/valley/old_town.py plan.png`), and `make_layout.py` reads it. The filler houses
   (`scripts/town_house.gd`) take the state of the nearest upgradable building: better the bakery and its
   neighbours are mended too. The market hall stands empty; stalls come with phase 7. Also: the ground
   under the town is level at 3.0 m, the river runs a step below the quay, end walls have windows, and
   villagers, the elder and the dog walk on bridges (they went through them). New worlds start at the
   square's edge. Hearthvale keeps the old village.*
   *Left for later: arches over the lanes and outside stairs (phase 6, as their neighbours change), a
   stone quay wall, frame rate (a game was running on the graphics card when it was tried).*
6. **The eight upgradable buildings** in the new kit, with rooms, add-ons, work yards and new lines.
   *Built 2026-12-27 and seen in the game the same day, day and evening, not played.* `tools/blender/oldtown_buildings.py` makes
   `models/village/town_<id>.gltf`; only a map with `old_town` in `data/maps.json` (the valley) uses them
   (`BuildingDef.for_map`), Hearthvale keeps its own. Same ids, costs, perks and saves; new names and
   lines (`town_name`, `town_lines`). The bakery and the prospector's house stand there shut and dark
   until someone moves in. In an upgrade the walls stand and change in the dust; shutters, flowers and
   furniture pop. Checked by `tools/test_town_buildings.gd` and `audit_world.gd` on the valley.
   The rooms came out black there (the indirect light doesn't reach closed boxes): each storey has a soft
   light of its own that lights only what's indoors, and the windows show daylight from inside. The
   chimney smoke is soft cards now. Frame rate, whole town restored, 1080p: 73 fps on the square, 64 from
   the air, 70 from the pass (the pinewood's edge: 59); no figure for the old village to compare.
   *Not as planned:* the eight stand on their own plots, not wall to wall with a neighbour (their add-ons
   need the space beside them). *Left for later:* arches over the lanes, outside stairs, the quay wall;
   the bank behind the woodcutter's log rack (add-on) runs half a metre into it.
7. **The rest:** barns, stores, chapel, clock tower, market stalls and the projects' props.
   *Built 2026-12-27 and seen in the game the same day, day and evening (`docs/images/oldtown/phase7_in_game.jpg`), not played.*
   `tools/blender/oldtown_fixtures.py` makes `town_fx_*`, `town_prop_*` and `town_stall_*`;
   `OldTownLook.town_model` swaps them in on the valley, Hearthvale keeps its own. A fixture with no project
   goes by the nearest upgradable building (faded, mended, loved), the clock tower by the town hall; the
   barn, granary and empty cottage by their project. The market hall is empty in a new world (agreed) and
   eight stalls open as the town is bettered, one for every two betterments (`scripts/market_rows.gd`);
   you still trade at the market stall. The paving is the noticeboard's "The market place" for the square,
   and each lane's own project. Checked by `tools/test_town_fixtures.gd`.
   Seen in the game, off-white walls in the shade came out lime: the grass threw back green light. The
   ground shader now shows the indirect light a greyer grass (all maps; the grass you see is the same).
   Frame rate, whole town restored, 1080p: 70 fps on the square (73 in phase 6), 64 from the air, 70 from
   the pass, 59 at the pinewood's edge; 21-23 s to load.
   *Left for later:* the stallkeepers, trader and carter (phase 8); doghouses, carts, weathervane, far-road
   lamps, watermill, cider press and shepherd's hut keep the old look; the timber yard stands on a slope,
   one corner dug into the bank.
8. **Life.** Townsfolk, cafe tables, market day, washing lines, pigeons, street sounds.
   *Built 2026-12-27 and seen in the game the same day (`docs/images/oldtown/phase8_in_game.jpg`,
   `tools/crowd_shots.gd`), not heard, not played.* `scripts/town_life.gd` keeps it all, on old-town
   maps only. `town_crowd.gd` and `townsperson.gd`: eight light people (`models/people/town_*.glb`, clothes
   coloured by `shaders/townsfolk.gdshader`) shop, chat, stroll, sit and look about; 6 are out in the faded
   town, 18 in the restored one, 25 on market day, none at night. Each open stall has its keeper. They say
   a line when you greet them, some about what you restored. Cafes by the tavern (tier 2) and the bakery
   (tier 3); six washing lines, two at first; two flocks of pigeons that fly up from you.
   The trader comes to the valley over the pass, the day after the market stall is built; her days are
   market days, with flags out. She, the stallkeeper and the carter are people of the kit (on Hearthvale too).
   Her horse is the fields' one. Sounds are the game's own (chatter, the tavern's murmur). Checked by
   `tools/test_town_crowd.gd`. The square on market day, 1080p: 73 fps; the crowd costs about half a millisecond.
   *Left for later:* chimney smoke looks beaded in strong wind; people under the hall's roof are dark at noon.
9. **Checks.** The full test suite, `audit_world.gd`, frame and load times, in-game pictures.
   *Done 2026-12-27* (`docs/images/oldtown/phase9_in_game.jpg`): all 79 tests pass, the audit finds nothing
   new on either map, 20-21 s to load. 1080p, restored (as a new world): square 75 fps (81), from the air 64
   (67), pass 71 (72), canyon rim 85 (91), pinewood's edge 58 (59). Hearthvale's green 69. Not played yet.

## Risks

- **Faces up close.** Realistic people look wrong more easily than stylised ones. Phase 1 decides it.
- **Joined houses and rooms.** Rooms, doors and roofs were made for houses standing alone. Phase 6
  starts with one joined pair before doing the rest.
- **Tight lanes.** Villagers, the dog and the cart follow drawn paths. The cart stays off the lanes.
- **Placement.** Yards, add-ons and projects are placed relative to their building or the green, so
  moving the square moves them all. Expect the most fixing in phase 5.

## Open

- Final layout: picked in phase 2.
- Whether the crowd shows any sign of what you restored: yes, in what they say (phase 8).
