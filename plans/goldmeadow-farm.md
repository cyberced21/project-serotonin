# Goldmeadow: a wood to clear, till, plant and harvest

Phase H4 of the voxel-world plan (§4b, D4 decided 2026-12-17: hybrid). The user: "the golden
meadows biome could instead be a small forest that need to be chopped down, tilled, planted and
harvested". This stays on Terrain3D ground; it touches no voxels and can land on `main` on its own.

Today Goldmeadow (the area at (338, 318)) has two sheaf patches, `field_wheat` (56 wheat sheaves)
and `field_barley` (34 barley), which you cut with the sickle and which regrow in 15 s. Farming is a
skill (gold, `skills.gd`) with a stone and a copper sickle (the copper one "opens barley"), three
perks (wide blade, quicker recovery, long reach) and eight talents that exist only as data (no code
reads them yet). Wheat and barley feed about ten recipes (projects, the trader, the market).

## Decisions (grilled 2026-12-17)

| Question | Choice |
|---|---|
| Crops | **Wheat and barley, plus carrots and potatoes.** Every recipe keeps working; the two vegetables are new items with market worth. |
| Do trees come back? | **Never on plots.** A tilled plot stays a plot for good. A felled tree, or a dug-out stump's spot, sprouts again after a couple of days, unless a plot is within 2 m of it. So the wood never runs out, and your farm is safe. |
| Seeds | **A harvest gives seed back.** A starter bag first (with the tools), then every harvest gives the crop and 1-2 seed, so a row pays for itself. Barley seed and seed potatoes come from the market stall (swapped for goods, as it does today). |
| Skill and XP | **Farming, with its talents rewritten for plots.** Chopping stays Woodcutting. Digging a stump, tilling, planting and watering give a little Farming XP; the harvest gives the most. |
| Tools | **Free stone hoe and little can, with the starter bag**, from a basket Rosa (the baker) leaves at the wood's edge. Greta forges a copper hoe (tills three squares in a row) and a big can (more waterings per fill). |
| Watering | **A square grows only while it's watered.** Watering lasts until the next sunrise; dry squares just wait (crops never die). The can refills at any water. Squares within 5 m of water stay watered. (There is no rain in the game yet; when weather comes, a rainy day waters everything.) |
| Grow time | **One to three watered days by crop:** wheat 1, carrots 1.5, barley 2, potatoes 3 (a game day is 20 real minutes). Stages show as it grows: sprout, leafy, tall, ripe. |
| The wood | **About 90 trees, mostly birch with some oak and a few pines** (birch for the stone axe, oak for the copper one, pine for iron), on the old wheat fields. Goldmeadow's 11 big meadow oaks stay as they are. |

## Terms

- **Stand:** the Pinewood's way of drawing a whole wood cheaply (`ForestStand`,
  plans/pinewood-stand.md): every tree is a copy in a MultiMesh until you come within 14 m, when a
  real, choppable tree takes its place.
- **Square / plot:** one 1 x 1 m cell of tilled ground, on a world grid (cell (x, z) covers
  x..x+1, z..z+1). A plot is just a square that's been tilled; the farm is all of them.
- **Control map:** Terrain3D's per-cell texture ids (WorldMap.TEX_*). Roads paint it at runtime
  (`road_look.gd`); tilled squares do the same.

## Crops

| Crop | Seed | Watered days | Harvest with | Gives | Seed back | XP |
|---|---|---|---|---|---|---|
| Wheat | wheat seed | 1 | sickle | 3 wheat | 1-2 | 8 |
| Carrots | carrot seed | 1.5 | hoe (dig up) | 3 carrots | 1-2 | 10 |
| Barley | barley seed | 2 | copper sickle | 3 barley | 1-2 | 14 |
| Potatoes | seed potato | 3 | hoe (dig up) | 4 potatoes | 1-2 | 20 |

Other XP: stump dug out 6, a square tilled 2, planted 1, watered 1 (a can's worth of watering is
about one harvest of wheat). Starter bag: 10 wheat seed, 6 carrot seed. If you have no seed of any
kind and nothing planted, Rosa's basket has 4 wheat seed again the next morning (never stuck).

## How it plays

1. Rosa's basket at the wood's edge (by the field road): **E** takes the stone hoe, the little can
   and the starter bag, with her note.
2. Chop the wood (the axe, as in the Pinewood). A felled tree leaves a stump. Look at a stump with
   the hoe: **Dig out stump**, three swings, and it's gone.
3. Look at open ground in the wood (no tree or stump within 1.2 m): **Till**: a swing of the hoe
   turns a square into furrowed soil (a soil mesh, and the ground painted dirt under it).
4. On a tilled square with seed in your bag: **Plant**; **R** picks which seed (the hover label
   says which and how many).
5. **Water**: the can; looking at water, **Refill**. A watered square goes dark and wet.
6. It grows while watered, through four stages. **Harvest** ripe grain with the sickle, dig up ripe
   roots with the hoe. Drops fly to you like any other. The square stays tilled for the next seed.

## Phases (branch off `main`, a commit each)

1. **The wood.** `field_wheat` and `field_barley` retire; one stand patch `goldmeadow_wood`
   (`"stand": true, "farm": true`) over the old wheat fields: ~90 trees, birch 0.6 : oak 0.3 :
   pine 0.1. The bake makes it a `FarmWood` (a ForestStand with the farm's rules) and stores its
   outline. FarmWood: felled trees regrow in 2 game days (not 15 s); a dug-out stump leaves no
   stump and stays asleep; nothing regrows within 2 m of a plot or while you're within 20 m.
   The old crop squares under the wood are painted forest floor at load. test_forest_stand picks
   the Pinewood's stand by name.
2. **The farm.** `FarmPlots` (a child of FarmWood, group `farm`): squares, till / plant / water /
   grow / harvest, the soil mesh (a MultiMesh of furrowed tiles, darker when wet), crop meshes per
   crop per stage (MultiMeshes), terrain paint, growth by watered game time with the sunrise
   drying, saving (`farm` key). New items: carrot, potato, wheat seed, barley seed, carrot seed,
   seed potato (market worth, crops family). Headless test `test_farm.gd`.
3. **The hands.** Hoe and can as tools (`Tools.LADDER`: Stone hoe / Copper hoe, Little can /
   Big can; Greta's recipes), their held models, `PlayerFarming` (aims at the ground in the wood,
   picks the action and the tool, the hover label, R to pick a seed, the swing's impact does the
   work), stump digging, refilling, Rosa's basket. XP.
4. **Skill.** Harvest drops and XP, farming talents rewritten for plots and wired (bumper crop,
   green thumb, reaper's spin, ripeness, scything rhythm, sow, threshing, wide sweep), perks
   reworded (wide blade: the hoe and sickle also work the next square now and then), the golden
   sheaf trophy from harvests. Retire sheaf leftovers that pointed at Goldmeadow.
5. **Tests and shots.** test_farm covers the whole loop by calls (clear, dig, till, plant, water,
   grow over days, harvest, save and load); stills of the wood, a cleared patch, a growing farm.

## Left for later

- Picking the art and sounds on a page (house rule): the hoe and can models, crop looks and the
  till / plant / water / dig sounds start as code-made meshes and existing sounds.
- Rain, once there is weather. Terraces (the voxel plan's slopes) don't apply on Terrain3D.

## Results

Built 2026-12-17, phases 1-5, a commit each, on `claude/inspiring-sutherland-5ca766` (off `main`).

- **The wood:** 90 trees (58 birch, 21 oak, 11 pine) in `goldmeadow_wood`; the 90 sheaves are gone.
  The map editor has a Farm box on stand patches. Felled trees regrow in 2 game days; dug-out stumps
  stay gone; nothing regrows within 2 m of a square or within 20 m of you.
- **The farm:** `FarmPlots` (scripts/farm_plots.gd), `PlayerFarming` (scripts/player_farming.gd),
  `FarmKit` (Rosa's basket, scripts/farm_kit.gd), `FarmWood` (scripts/farm_wood.gd). Saved under
  `farm`: squares, crops, wetness, the can, the basket, a day count.
- **Tests:** `tools/test_farm.gd` (picked up by `tools/run_tests.py`): the wood and its mix, stump
  digging and regrowth, the hands choosing and doing every job, the loop by calls (dry squares wait,
  sunrise dries, harvest gives crop and seed, XP), no regrowth on a plot, save and reload. Full suite:
  44 pass; test_dog, test_creek and test_quarry fail the same way on the base commit (not this work).
- **Shots:** `tools/farm_shots.gd` -> docs/images/farm/ (wood from the road, Rosa's basket, the farm
  wide and close, the hoe in hand). Every crop at every stage, wet and dry soil.
- **Picks (2026-12-17, on the farm pick page):** fine-blade grain, rich soil, rustic hoe and can
  (`FarmPlots.looks`, `PlayerFarming.tool_look`; `farm_shots.gd --looks` renders the others), and one
  CC0 sound per job in audio/farm/ (SOURCES.md): till, stump, plant, water, fill, reap (grain),
  pull (carrots, potatoes).
- **Not done:** unplayed by hand, sounds unheard in game (levels set at -6/-8 dB by guess); the
  basket is still the code-made stand-in; no item icons for the six new items; the Ripeness glow
  only refreshes on the next change to the farm.

