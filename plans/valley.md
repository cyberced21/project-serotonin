# The new valley

Step 5 of [fundamentals.md](fundamentals.md). Designed from scratch on 2026-12-18, one question at a
time, after a first page of three layouts that shrank today's map
([A smaller Hearthvale](https://claude.ai/artifact/DFSDh1ovPsDLtLNjtHtiaa): the user leaned to C,
the long valley, then chose to design the map from scratch). The result is drawn to scale on
[The new valley](https://claude.ai/artifact/FvWK6HFZXsZxWic1FC5eAf). Not built yet. The design may
still change.

## The idea

You come over a pass at the low end and see the whole valley below you: the fields at your feet,
the village in the middle, the lake, the falls and Frostpeak closing off the far end. The map is
built round that view (and the morning reveal, step 7, reuses it).

## Picked

- **Shape:** one long valley, about **300 × 420 m**, entered at its south end. End to end is about
  110 s walking (76 s sprinting). Side to side is under 1.5 min. Across it, west to east: side
  canyon about 70 m, the ridge about 20, the valley floor about 150, the wooded ridge about 60.
- **West: a side canyon beside the valley.** Its floor is below the valley's, mesas stand in it, and
  both its walls can be dug anywhere. A ridge separates it from the valley. The one broad way in is
  a gap through that ridge by the village, with a ramp down. Anywhere else, you go in or out with
  the grapple.
- **East: a forested ridge.** The Pinewood climbs it along the whole east side, and the tops of its
  hills are the map's edge. The haven is hidden in it.
- **North: Frostpeak.** The falls come off its shoulder into **Stillwater**, the lake at their foot
  (fishing's home). The Veiled Hollow is behind the falls.
- **Water:** a river leaves the lake and winds down the middle of the valley, past the village and
  the watermill, through the fields and out by the pass.
- **The village** is halfway up, between the river and the canyon ridge. The canyon gap is a short
  walk west of the green, and a bridge crosses the river east to the Pinewood. The orchard is just
  north of the village, on the way to the lake.
- **Goldmeadow** fills the low end by the pass, the widest part of the floor, so you walk in
  through the fields.
- **Kept places:** the watermill, the orchard, the haven. **Left out:** the shepherd's hill, the
  clearing and its pond.

Walking from the green (page numbers): Goldmeadow and the orchard are under 30 s away, the canyon
and the watermill about as close, the lake and the Pinewood under a minute.

## The village

Picked 2026-12-18 so the village is easy to read, drawn on
[The new Hearthvale](https://claude.ai/artifact/H2nQuMxDywJNzgQUpUHNLA). It is about 100 m across:
a round **green** with four lanes off it, each pointing straight at where its work is. Each lane is
lined by its own trade, so what you're doing tells you which way to walk.

- **On the green:** the town hall with a **clock tower** (the landmark seen from the pass, the
  canyon and the ridges), the tavern, the baker, your home, and the well in the middle.
- **West lane, to the canyon gap:** the smithy, the prospector, the ore store.
- **East lane, to the bridge and the Pinewood:** the woodcutter, the timber yard, the woodshed.
  The fisher and the washhouse are on the river bank just below the bridge.
- **South lane, to the fields and the pass:** the barn, the granary, the stable, the cart shed,
  the storehouse.
- **North lane, to the orchard and the lake:** the chapel, three cottages for villagers to move
  into, and the allotments.
- **Seen from afar:** chimney smoke by day and lit windows at dusk.
- **Left out:** the dovecote, the ruined cottage, and three of the six empty cottages. That makes
  21 buildings (was 28).

## Decided (2026-12-19, the open questions)

- **Ridges:** kept as built: the wooded east ridge 22–30 m over the village, the canyon ridge
  12–16 m, the canyon floor 6 m under the village (walls about 18–22 m).
- **Rich digging spots: marked seam faces.** Eight bands of ore on the canyon walls, each a seam's
  thin row just behind the face (what you see, crystals growing on it once its ground loads), then
  thicker rows 2.5 m and 5 m further in (richer as you dig). Coal and copper by the gap, iron
  further out, gold at the two far ends (`SEAMS` in tools/valley/make_layout.py, the canyon's
  `seams`, BasinGenerator._lay_seams, QuarryBasin._grow_seams). The random veins stay too.
- **Groves and outcrops: more, scattered.** Eight groves (was four), six outcrops (was three), and
  lone trees along the river (every ~28 m, either bank by turns) and at the south and north lanes'
  ends. (No copper rock on the surface: copper's in the canyon.)
- **Paths up the ridges, each to a bench:** the lookout path from the haven up the wooded ridge
  (142 m, ~7%, a hairpin), the canyon rim walk from the gap south and north along the ridge
  (164 m and 104 m, ~5-10%), and the shoulder path round the falls' east side up to the tarn
  (150 m, ~11%). Steepest 4 m: 15-25%, where a path meets its start.

## How it gets built

The user said "build the valley" on 2026-12-18. It's built as a new map, `valley`, beside Hearthvale
(the map maker's `data/maps.json` and `Maps`). Hearthvale stays the map the game plays, and its land
must come out the same after every phase (`generate_test_terrain.gd --dry-run --hash`). The valley
is played with `-- --map=valley`. Each phase gets its own commit.

The map is 384 × 512 m, from (-128, -256). That's 3 × 4 Terrain3D regions of 128 m at 0.5 m
spacing. The valley's own 300 × 420 m sits inside it with hills round it. In world coordinates
(x east, z south) the valley runs x -86..214, z -210..210, and the green is at (46, 4).

1. **Finer land:** each map has its own vertex spacing (`Maps.spacing()`: Hearthvale 1 m, the
   valley 0.5 m), and a tile is `region_size × spacing`. The generator works on a grid of
   `spacing`. So do the map export, the map data, the editor's picture and Main's Terrain3D.
2. **The valley's map and land:** `tools/valley/make_layout.py` writes the valley's layout from one
   list of coordinates. The design is kept in one place, so redrawing it means editing one file and
   running it again. The generator gets a `valley` base shape (`scripts/valley_land.gd`): the long
   floor, the canyon ridge, the wooded east ridge, the pass, the hills round the edge and
   Frostpeak. The layout's own shapes add the lake, the river, the falls' cliff and the flats.
3. **Village and places:** the green with its four lanes, the 21 buildings standing as drawn,
   walkways, roads (pass → green, the canyon gap, the bridge, the lake path), Goldmeadow, the
   Pinewood, the watermill, the orchard and the haven.
4. **The side canyon:** the voxel canyon on any map with a `mining` shape. Its mesas, ramp and cave
   are read from the layout instead of Hearthvale's constants. On the valley, the ramp comes down
   through the gap by the village.
5. **The north end:** the falls off Frostpeak into Stillwater, the Veiled Hollow behind them, and
   the river leaving the lake.
6. **Checked:** a valley test (the places where drawn, no building on a slope, the roads joined,
   the canyon live), the full suite with Hearthvale unchanged, load time and frame time, and
   pictures from above.

Left for picks on a page: the clock tower's look, and the smoke and lit windows (if today's aren't
enough).

## As built (2026-12-18)

Phases 1–5 are built, and the checks in phase 6 that run headless pass. The commits are e1ef2b9
(finer land), aa3d1cc (the canyon per map), 12a9117 (the valley's land shape, layout maker and test)
and 44d2846 (generated and baked). Play it with `-- --map=valley`. Hearthvale stays the active map,
and its land hash is unchanged.

- **Redrawing:** edit `tools/valley/make_layout.py` (the design in local coordinates; world = local
  + (-86, -210)), run it, then run `generate_test_terrain.gd -- --map=valley` and
  `bake_layout.gd -- --map=valley`.
- **Land:** `scripts/valley_land.gd`. The floor falls from 9 m at the lake end to 0.6 m at the pass.
  The canyon gap is cut out to the canyon's rim. Frostpeak is a cone with crags up top. The pass
  saddle is at (182, 446), and the river leaves the valley west of it. The pass road crosses the
  river once, on a bridge (River builds one wherever a road crosses).
- **Water:** Stillwater is 4 m deep at its own level (6.6). The river steps down in four drops. The
  falls and the Veiled Hollow were moved from Hearthvale onto the lake's north shore. Each map now
  has its own baked cave shell (`data/maps/<id>/<cave>_shell.res`), so Hearthvale's is untouched.
- **Village:** all 21 buildings stand on level pads with none overlapping (`settle()` pushes them
  apart and keeps them 9 m beyond the river's half width). The ore store moved off the ridge's slope.
  The mill faces its wheel to the river.
- **Changed from the design:** Goldmeadow lies between the canyon ridge and the pass road, on its
  crop ground, with 30 wheat (about 25 fit between the tracks) and 34 barley. The haven sits on the
  wooded ridge's flank at (244, 196), not its crest: the path to it climbed at 73%, and it's 49% now
  over 18 m.
- **Checks:** test_valley passes. The full suite is 49 passed, 5 failed. Dog, creek, voxel_hill and
  trophies are the known failures; movement fails only when run 4 at once and passes alone. The
  world comes in headless in 10.4 s, and the canyon builds in 0.56 s.
- **Pictures and frame rate** (`tools/valley_shots.gd`, a window on screen 2, 1920×1080, GTX 1080 Ti,
  2026-12-18): from the pass, the green and the lanes the valley reads as drawn. From the air,
  Terrain3D's flat background plane shows past the 30 m edge hills. The first timing had physics at
  8.5 ms a frame. Hearthvale's village pond had come along with the green and sat buried under the
  valley's 3 m ground, its fish still swimming (`tools/probe_physics_cost.gd` found it). A map's
  village area can now say `"pond": false` (`WorldMap.village_pond()`), and the valley's does: no
  pond dug, and its water and fish stay out. After that, physics is 3.7–4 ms (Hearthvale's level),
  and the frame rate averages 96–149 fps. The slowest 1% of frames are at 53–78 fps (45 on the
  green, timed first, as the world settled in). Hearthvale in the same test: 68–103 fps average,
  slowest 1% at 20–55 fps.
- **First playtest (2026-12-18):** the mining felt nice, but the world looked broken. A survey from
  above (`valley_shots.gd -- --survey`, a look down every 40 m), the world audit (`audit_world.gd
  -- --map=valley`) and cross-sections (`tools/probe_section.gd`) found these, all fixed:
  - **Things off by the green's 3 m:** the gardens and the barn's ricks floated 2.9 m up (they
    settled, then their building settled up from Hearthvale's 0 m and carried them), and the
    green's benches and crates were buried 3 m (the green doesn't settle). The generator now
    records the ground under each anchor (`heights` in the map's applied file), and LayoutAnchors
    stands each thing there before it's ready (`ground_heights()`). Hearthvale is unchanged.
  - **The river cut the southern hill in half,** out past the pass in a deep slot. It now ends in a
    mere at the valley's low end, east of the pass road, so there's no second bridge.
  - **The canyon's ramp** stood as a causeway with a slot behind it, which read as a thin wall
    inside the canyon. It now hugs the east wall, cut into the rim, coming down about 10 m over
    100 m. **The mesas** stood 3 m off that wall; now there's a real way past each.
  - **The map's edge:** the flat land past it is gone (Terrain3D's background plane is off on
    other maps), and the edge hills rise to 37 m, under the 40 m snow line, over 40 m, parting
    for the pass road.
  The audit's leftovers are window glass, two tavern bottles, one bed of haven flowers and the
  canyon's hanging lamps, as in Hearthvale.
- **Clock tower (picked 2026-12-19):** B, the stone keep, on the page
  https://claude.ai/artifact/KixdWQAR9AqeDPpdt6WRgo. Its own building, standing from day one at the
  green's north-east corner (design (147, 206), turned to the green), 21.6 m to the vane against the
  chapel's 9.3 m. Made by tools/blender/clock_tower.py (`export stone`), an added building
  (catalog `clock_tower`, anchor in tools/valley/make_layout.py ADDED): Hearthvale is untouched.
  Placed where it moves no other building and clears every walk. test_valley checks it.
- **Polish (2026-12-19):**
  - **The canyon's walls** stepped in and out only ±2 m along 100 m straight runs. Now they step in
    up to 6 m more, in bays and buttresses about 75 m apart, with a jag in the face, and are a sheer
    cliff in places and a steep slope in others (`BasinGenerator.ROUGH`, the map's `canyon`
    `rough`; 0, as straight as before, for Hearthvale). Only inward, so the rim, the lane's end and
    the land outside stay put. It fades out by the mesas and the ramp: test_valley checks there's
    4 m of floor past every mesa. `tools/canyon_map.gd` draws the canyon from above, headless.
  - **The haven path** went straight up the wooded ridge's ~32 degree flank: 18 m at 34% on
    average, 37% at its steepest. Now it's a switchback, south along the ridge's foot, one hairpin,
    then a long traverse back up: 63 m at 10% on average, 19% at its steepest. (The road router,
    `route: true`, didn't help: on its 4 m grid it went nearly straight.)
- **Smoke and lit windows (picked 2026-12-19):** on the page
  https://claude.ai/artifact/W4rL2f3SN2czm7pCkmjXTa, from in-game shots at noon and 23:00. Smoke D,
  a thin tall wisp (~22 m, bending in the breeze, softly lit so it dims at night): today's 3 m of
  grey cubes didn't show from the pass. Windows B, warm and bright: glass three times as bright
  (Building.WINDOW_BRIGHT) and a lamp left in the window from dusk till the villager's home asleep.
  Found on the way: anything glowing made at night stayed dark till dawn (DayNightSky.make_glow).
  From the pass no window look reads: day-one houses are tier-1 huts without glass.
- **Not done yet:** playing it
  again.

