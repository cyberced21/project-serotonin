# Frostveil Falls: cliffs, stepped water and a hidden ore cave (test valley)

Grilled 2026-12-03. Branch `frostveil` (worktree `../project-serotonin-frostveil`), off `main`.

## Why

The land is big and empty between the POIs. This is a **test valley**: one place built with
cliffs, a waterfall, a cave and small moments along the way, to find out whether that fixes the
emptiness. If it does, the pieces become map editor tools and spread across Hearthvale. If not,
it cost one valley.

## What it is

- **Where:** Frostpeak's southeast flank, beside the peak path ((-20, 80) → (-76, -14)). It faces
  the clearing and the village, so the falls and their mist work as a landmark you see from far
  off. The exact spot is chosen in phase 2 by looking at the heights (around (-60, 5)).
- **Frostveil Falls:** one **12 m plunge** from a shelf into a round, deep pool (about 3 m under
  the drop). The water falls far enough out from the cliff to leave a dry ledge and a 3–4 m cave
  mouth behind it.
- **The cliff:** the heightmap gives the rough shape (a shelf, steep face), and **rock meshes from a
  CC0 kit** cover the face (ledges, cracks). The relax pass leaves the cliff alone.
- **The top:** a **switchback trail** beside the cliff up to **Snowcup Tarn** (a small snowmelt
  mountain pond with fish) that spills over the lip. A lookout rock or bench at the edge looks out
  over the clearing toward the village.
- **The edge:** guarded by a low rock lip and boulders, except for **one jump spot** beside the falls
  into the deep pool (there's no fall damage). Big splash, sink a moment, bob up.
- **Veilwater:** the stream from the pool to the clearing pond (66, 86), about 130 m, stepping down
  in **3–5 little cascades** of 1–2 m (the falls piece, scaled down). Each stretch between steps is
  level water at its own height. Stepping stones where it crosses the peak path.

## The Veiled Hollow (the cave)

- A **natural cave**, its own place, not a second mine: carved by water, no timbers, rails or
  lanterns. Wide chambers, ore already showing in the walls, icy blue light, the falls' water
  running through it in pools and channels. A link into the mine (a hidden dig face) is a
  possible later add-on, not this pass.
- **Seamless:** real rooms inside Frostpeak's flank. You walk along the wet ledge, through the
  curtain of water, and in. The cliff meshes hide where cave and terrain meet, with a hole cut in
  the terrain at the mouth. Light and sound shift to an underground mood as you go deeper (like
  the mine's `Biome.MINE_BELOW`). The chambers fit inside the mountain's body.
- **Walls:** a Blender script makes a rough, lumpy **shell** for each chamber (no gaps to the sky);
  the **same CC0 rock kit** as the cliff gives the ledges, columns and overhangs inside. Ore seams and
  plugs sit in the shell.
- **Three chambers in a row, gated by pick** (the same steps as the mine):
  1. **The Curtain**: behind the falls, lit through the water, with a pool. Coal, copper, a bit of
     iron. Any pick.
  2. **The Melt Hall**: tall, snowmelt dripping, a stream across the floor. Iron, some gold.
     Copper pick.
  3. **The Frost Vault**: the deepest, icy blue light, a still pool. A little gold and a *little*
     crystal (the mine's level 3 stays the main crystal source). The most Frost-touched nodes.
     Iron pick.
  - Two or three small side pockets hide a trophy or a geode.
- **Ore:** richer than anywhere else. Seams (`OreWall`) and ore rocks grow back. Many nodes are the
  rare **Frost-touched** look (`data/themes/rare/frosted.tres`, with its bonus), so this is *the*
  place for them.
- **Gates:** **frozen rock plugs** between chambers: the mine's dig face (`OreWall` with stone
  hardness: the wrong pick bounces off with a "too hard" line, the right one takes ~30–60 s, gives
  ore, opens for good), dressed in ice, with blue light and dripping water showing through cracks.
- **The map:** the Hollow stays off the world map **until you find it** (saved per game).

## Look and sound

- **Falling water, painterly and soft:** a curved sheet with streaks scrolling down it, white and
  foamy at the lip and base, see-through blue-green in the middle (the cave mouth faintly
  visible behind). Foam ring on the pool, drifting mist puffs that catch the light, spray. Cheap
  on the GPU, suits the grain.
- **Three sound layers, CC0, picked by ear on a page:** the roar near the falls, a softer babble at
  each little cascade, a muffled hum inside the cave.

## Small moments (clearing → top)

1. Stepping stones where Veilwater crosses the peak path, with a mossy log to sit on.
2. A fishing bend: a slow pool between two cascades, reeds, a good fish.
3. A cold campfire under a lone pine near the pool, with an old bedroll and a note that hints at
   the cave.
4. A wild berry or herb patch on the switchbacks.
5. The lookout at the top, by Snowcup Tarn.
6. Wildlife: birds that fly up from the reeds, a mountain goat on the cliff ledges (the only new
   animal model, so it's the first to drop if time runs short).

## How it's stored

New **shape types in the layout** (`data/layout/hearthvale.json`), written by hand in the JSON
for now, so the valley survives every Save & bake (the bake regenerates the heightmap and the
relax pass smooths anything steep). No map editor UI in this pass.

- `cliff`: a line, its height, which side is up. Kept out of the relax pass (a mask, like the
  creek's). The bake places rock pieces along it.
- `pond` / `river` with their own **water `level`** (the tarn, the pool, each stretch of Veilwater),
  instead of the one `WATER_LEVEL`. `WaterBody.surface_height` already exists; the generator,
  `LayoutWater` and the bake learn per-water levels.
- `falls`: where water drops and how far (the big falls and each cascade).
- `cave`: the mouth (hole in the terrain), the chambers and the plugs.

## Phases (commit each, keep going, report at the end)

1. **Picks page.** An artifact page with 2–4 CC0 rock/cliff kits (screenshots, licences, sizes)
   and candidates for the three sound layers. The user picks before any art goes in. Downloads go
   to `E:\Godot\downloads`.
2. **Stepped water.** Per-water `level` in the layout, generator, `LayoutWater`, bake;
   `depth_at`, swimming, fish, floats and footsteps at any level. Test: a pond and a river above
   the water line.
3. **Cliff shape.** The `cliff` type: shelf + steep face in the generator, kept out of the relax
   pass, rock pieces from the picked kit placed along it by the bake. Choose the exact spot.
4. **The falls and Veilwater.** Snowcup Tarn, the 12 m falls, the deep pool, Veilwater's stretches
   and cascades down to the clearing pond. Falls shader, foam, mist, spray. Guarded lip, the jump
   spot, the switchback trail, stepping stones.
5. **The Veiled Hollow.** Blender shell script, terrain hole at the mouth, the wet ledge, three
   chambers dressed with the kit, underground mood shift, ore seams and rocks (Frost-touched),
   frozen plugs, side pockets, hidden on the map until found, saved state.
6. **Sound.** The three layers placed and mixed (roar fading with distance, cascade babble, cave
   hum; the roar muffled inside).
7. **Small moments.** The six above, including the note at the camp.
8. **Checks.** A bot test (`test_frostveil`): walk the trail, jump into the pool, wade each stretch
   of Veilwater, bounce off a plug with the wrong pick and break it with the right one, find the
   Hollow on the map. `tools/audit_world.gd`, screenshots, a perf check at the falls and in the
   cave. Headless runs only; ask before any game window.

## Picked (2026-12-04, on the picks page)

- **Rock kit: C, blocky granite.** Poly Haven (CC0) Namaqualand Cliff 01 (8.3 x 4.4 x 5 m, 177k
  tris) and 02 (20 x 6.6 x 7.2 m, 364k tris) at 2k textures; Namaqualand Boulders 01, Boulder 02 and
  04 at 1k. Warm desert brown as scanned: tinted toward grey for Frostpeak, cut down in Blender.
  Downloaded to `E:\Godot\downloads\frostveil-pick\rocks`.
- **Roar:** Freesound 321886, "Waterfall" by nsmusic (CC0, 64 s).
- **Cascade:** Freesound 433589, "Stream River Water Up Close" by jackthemurray (CC0, 69 s).
- **Cave hum:** Freesound 376710, "Cornish Seacave" by plantmonkey (CC0, 110 s).
- The sounds are Freesound's high-quality previews (128 kbps MP3), in `...\frostveil-pick\full`.

## As built

- **Phase 2 (stepped water):** a layout pond or river can say `level`. The generator digs it under
  that level and eases its land to it both ways (so a raised pond gets a rim and a raised stream
  gets banks), and puts the rim back after the relax pass. The bake builds its WaterBody, surface
  and River at that height. `WaterBody.surface_at` picks the lowest surface where two waters'
  boxes overlap (either side of a cascade). Test: `test_terrain_shapes` (a raised tarn and stream:
  dug as deep as asked, nothing spills). `test_creek` fails before and after this work (the
  user's lake edits, known).
- **Phase 3 (cliff):** `cliff` shape in the layout (a polygon, its floor `height`, `fill` to raise
  the floor where the land dips under it, `gaps` left open in the rock, `jumps` left open in the
  guard). The generator cuts the land to the floor; a mask keeps the wall, the floor and a 3 m lip
  band out of the relax pass, the vale, channel banks and road grading. CliffFace stands the
  picked granite pieces along every wall taller than 1.6 m and guards walls over 4 m with
  boulders. As of phase 8 the pieces and the foot boulders are solid (a convex hull each), and the
  road router won't run a path over a cliff wall.
- **Phase 4 (falls, Veilwater):** Snowcup Tarn (23.4 m), the 12 m falls into the Frostveil pool
  (3.2 m deep), and Veilwater stepping down in six stretches (`levels` + `steps`) to the clearing
  pond, a cascade at each step. Falls: curved painterly sheet, spray, foam ring, mist for the tall
  one. The switchback trail goes from the peak path round the gorge's east side down to its floor.
- **Phase 5 (the Veiled Hollow):** a `caves` list in the layout (by hand; the map editor keeps
  it). Deviation: the shell is **built in Godot, not Blender**: HollowShell, surface nets over a
  signed-distance field of rooms and tunnels, baked once by `tools/bake_layout.gd` into
  `models/frostveil/veiled_hollow_shell*.res` (16k triangles, about 3 s). The mouth is a terrain
  hole behind the falls with a rock frame and a wet ledge. Three chambers (the Curtain, the Melt
  Hall, the Frost Vault): ore rocks (every other one Frost-touched), regrowing seams (OreWall,
  4 layers, back in 15 min), two frozen plugs (OreWall faces gated copper then iron, giving way
  after two layers), three side pockets with a geode or a fossil. Its own BiomeMood (`hollow`),
  found on entering, then labelled on the map. The Melt Hall stream was left out, and the cave
  pools are decoration (WaterBody depth reads the terrain, not the shell).
- **Phase 6 (sound):** each Falls carries its own bed where its water lands: the roar for the tall
  one (to 75 m), a close babble at each cascade; in the Hollow the roar drops to under half and
  loses its top (LoopBed.cutoff_hz 700 Hz); the Hollow's own bed is the sea-cave hum.
- **Phase 7 (small moments):** a `spots` list in the layout, built by ValleySpots in code: the ford's
  stepping stones and a log seat, the fishing bend (reeds, birds, a log seat), the cold camp under a
  lone pine (stone ring, charred sticks, bedroll, a note pointing at the cave), berries on the
  switchbacks, the lookout log by the tarn. **The goat is left out** (it'd be the only new model:
  a picks page first).
- **Phase 8 (checks):** `test_frostveil` walks the trail up (real physics), jumps into the pool,
  checks Veilwater's wading depth (never over the swim depth, cascade plunge pools aside), walks in
  off the ledge, finds the Hollow on the map, bounces a stone pick off the first plug, breaks it
  with copper (open over a save), and sits on a log. Found and fixed: the trail ran over two cliff
  walls; a rock in the walk-in; water and grass over the terrain hole; cliff rock you walked
  through. `audit_world` leftovers here: log seats read "nothing to sit on" (as the Haven's log),
  icicles "float" (they hang from the shell), plug and seam colliders reach into the rock behind
  them, path lamps on the new trails float like the shepherd's path's (not Frostveil's).
  Six cliff pieces still read SOLID?: they sit wholly in the land behind the wall (BURIED too),
  so there is nothing to see or bump. Screenshots and the perf check need a game window: not done.

## Later (not this pass)

- Map editor tools: draw a cliff line, set water levels, place falls and caves.
- More cliff bands and waterfalls across Hearthvale, if the test valley works.
- A hidden dig face from the Hollow into the mine.
- Finer terrain spacing (`plans/terrain-detail.md` step 2), if the cliffs still look jagged.

## Screenshots and frame time (2026-12-04)

`tools/frostveil_shots.gd` (windowed, screen 2) saves 15 shots to `docs/images/frostveil/` and prints the frame time standing at a few spots, vsync off, on the dev machine at 1080p:

| spot | fps | mean | draws | tris |
|---|---|---|---|---|
| village (for comparison) | 101–111 | 9–10 ms | 1.7k | 1.2M |
| falls from the pool | 91–100 | 10–11 ms | 1.0k | 3.3M |
| gorge from the jump spot | 80–85 | 12 ms | 2.2k | 5.3M |
| camp | 99–106 | 10 ms | 1.3k | 3.8M |
| Hollow: curtain | 106–115 | 9 ms | 0.8k | 3.2M |
| Hollow: melt hall | 118–126 | 8 ms | 0.6k | 3.0M |

Fine everywhere; the gorge view from the top is the heaviest (the scanned cliff pieces are ~12–18k triangles each, no LODs). The one 100 ms p99 at the pool is the grass ring building on arrival (a teleport), not steady state.

Fixed from the shots: the cliff pieces were drawn two-sided, so their open backs showed black over the rim (now one-sided, and the top row is shallower); the log seats were a primitive cylinder with a green slab (now the Haven's mossy log, 0.65 scale, its palette). Left: a few thin rock slivers still show on the rim at the lookout; the shallow Veilwater shows the grass bed through it with a white shore line, which from above reads as an outlined strip of grass.

## First playtest fixes (2026-12-04)

- **Stuck in the pool.** Its `shelf` (how far in from the shore the bed reaches full depth) was 1.6 m: a 60° wall straight down to 3.2 m, too steep to walk and not steep enough to mantle. Now 4.0: a wadeable shelf ~2 m wide, then the drop. And swimming at a bed that rises ahead (Player `_bed_ahead`) lifts your float onto it, so the drop's slope doesn't hold you off the shallows: out on all 8 sides (test).
- **No way into the cave on foot.** The only dry strip along the cliff foot to the ledge was blocked by a rock piece's collision. Now five stepping stones (`veil_steps`) cross the shallows from the gorge floor's south-west corner to the ledge, widened 1 m out over the water.
- **Swimming in the cave.** Past the mouth you're under Veilwater's channel on the roof; the player and footsteps now ignore water when the land is overhead (`WaterBody.under_land`).
- **Glitches on the rock face.** `cliff_b.glb` and `boulder_a.glb` were shattered by decimation (76 and 86 loose pieces): the fins and splinters. Walls use `cliff_a` only, boulders `boulder_b` + `boulders`, and loose specks under 2% of a scan are dropped on load (`CliffFace._whole`). Foot boulders only on the floor (at an inside corner one hung half up the next wall); shore stones and scenery keep off the cliff foot.
- Left: one small lit patch on the SW wall where a piece shows through a hole in the one in front.
