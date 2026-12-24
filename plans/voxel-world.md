# Voxel world: what if everything were diggable?

Written 2026-12-16. A **what-if plan**, not a decision. The question: pivot Project Serotonin from
one hand-built heightmap valley with fixed gather points to a fully voxel world (a world made of
little 3D cells of material you can remove or add anywhere, like pixels but in 3D), where mining,
logging and farming are skills you practise *anywhere*: tunnel into a mountain to follow an iron
vein, fell any tree on any slope, till any patch of soil. Genre reference only (the survival-
crafting family, 7 Days to Die and friends): this stays an original, cozy game.

**Status: decisions taken 2026-12-16 (all as recommended, §6). Phase 0 done (the voxel-spike:
Voxel Tools 1.7 GDExtension runs on stock Godot 4.7.2, digging is cheap; plans/voxel-spike.md).
Phase 1 (the test hill) built 2026-12-17 on branch `voxel-hill`, worktree
`../project-serotonin-voxel`, headless-tested, not played yet: see "Phase 1: the test hill" below.**

## Phase 1: the test hill

A separate Godot project so it opens beside the game: the `voxel-hill` worktree's project.godot is
renamed "Project serotonin - Voxel Hill", starts straight in `scenes/voxel_hill/hill.tscn`, and has
its own user folder (`ProjectSerotoninVoxelHill`), so its saves never touch the game's. Branched
from the voxel-spike (`claude/voxel-spike-e282c5`), so it has its Voxel Tools addon and dig feel;
the voxel mine level is still in there, untouched.

- `scripts/voxel_hill/hill_generator.gd`: a meadow and a 28 m hill (steeper on the east, a face to
  tunnel into) of 0.5 m smooth voxels, 192 m square. Layers by depth below the surface: soil (~1 m,
  grass on top), sandstone (to ~5 m), limestone (to ~13 m), granite (the core).
- `scripts/voxel_hill/voxel_hill.gd`: the ground (VoxelTerrain + Transvoxel, viewer on the player),
  dug with the real player's pickaxe through the spike's `voxel_rock` hooks: ragged bites, bits,
  gravel, dust, the aim ring, fresh paler ground round each bite. Pick tiers gate layers (stone pick:
  soil and sandstone; copper: limestone; iron: granite), bites grow a tier above, XP per bite by
  layer, a stone every 10–14 rock voxels. Bedrock at y −20.
- Saving: the dug ground in a `VoxelStreamSQLite` (`<user>/worlds/hill/voxels.sqlite`, the plan's
  way, written on every save and on quit), the rest in `save.json` through SaveGame.
  `--fresh-hill` wipes both.
- `shaders/voxel_hill.gdshader`: grass on undug up-facing soil, earth on banks and dug soil,
  faceted stone per layer, paler fresh breaks.
- `tools/test_voxel_hill.gd` (headless, passes 20/20): ground ready in ~0.5 s, standing on it,
  voxels carry the layers, stone pick digs soil and ~4 m of sandstone then rings off limestone
  ("needs Copper pick"), copper digs on, stone drops, and a save + scene reload keeps it all dug.

Shots (2026-12-17, `tools/voxel_hill_shots.gd`, 1280×720 on screen 2): `docs/images/voxel_hill/`:
the hill from the meadow, the east face, from the top, a pit, bits flying, a walkable 11.6 m tunnel
(stone pick rang off 4.1 m in at limestone, copper on), inside it both ways. Fixed from the first
shots: steep faces now show their sandstone (soil thins on slopes), a speckle where dug ground met
grass (layer indices now `flat` in the shader), the meadow's edge (flat strips in the hill's own
grass), and the ground loading only ~64 m round you (view distance now covers the whole hill).

Sandstone look picked 2026-12-17 from six on a page (tool removed: plans/canyon-look.md; `voxel_hill_sand.gd`, shots in
`docs/images/voxel_hill/sand/`): style 5, painted stripes (bands of cream, ochre and rust). The
"brick courses" were mostly grass colour bleeding into bare rock along the voxel grid, now fixed.

Look notes for the user: limestone
tunnels look like real dug caves; up close the dig bits are cubes and XP popups crowd the view when
digging fast; a hair-thin line remains where the voxels meet the strips. (2026-12-17: the bits are
now rough faceted lumps and flakes: the hill packs its own copy of hit_fx.tscn with rock meshes in
place of the boxes and wedges, also used for the bits' landing puffs; the game's is untouched.)

Open: nobody has played it; stone drop rate and bite size untuned; collision is only built near
the player (fine in play, matters for bots); trees are phase 4.

## Phase 2: veins and depth (built 2026-12-17, same branch)

- **Veins** (`hill_generator.gd`): thin tubes of ore laid out once from the seed as random walks of
  2.2 m segments that keep to their depth band: coal (1.5–5 m down) and copper (2–6 m) in the
  sandstone, iron (6–12 m) in the limestone, gold (13–22 m) in the granite, crystal as short fat
  pockets deep in the granite. ~33 veins, 227 segments. Segments, not 3D noise: cheap per block,
  and the main thread knows how far the nearest vein is. New voxel indices 4–8; fresh is now +16.
- **Ore drops**: a coal, copper ore, iron ore, gold ore or crystal for every 3–4 of its voxels dug,
  more XP than the stone round it. Ores need the pick their band needs (iron: copper pick; gold and
  crystal: iron pick).
- **Ore ring**: a strike within 2.5 m of a vein plays that ore's own hit sound under the pick,
  louder and higher the nearer you are; striking ore rings fullest. A vein you can't dig yet still
  rings when your pick bounces off it.
- **Careful digging** (hold R): a flat-faced 1 m × 1 m block, half a metre deep, snapped to a grid
  along the way you're looking (straight in, or straight down for a shaft), so tunnels come out
  square. The aim ring turns square while R is held. (Written as raw distance values: VoxelTool's
  `do_box` left the ground untouched.)
- **The cave**: a passage from the east face (z ≈ −14) down through the layers to a chamber ~8 m
  across in the granite, a lower roof and flatter floor than a plain tube, a little wobble.
- **Lamps anywhere** (T): on a floor a post with the lantern on its arm, on a wall a bracket, under a
  roof hanging; T on a lamp takes it up. Free, lit always, saved. Dig away the ground a lamp hangs
  on and it comes down to the floor below (found in the voxels: the collision lags the edit).
- **The dog** comes along (a terrier, adopted on a new hill): `dog.gd` asks any `voxel_ground` node
  for the floor (a ray from just above him, so in a tunnel it's the tunnel's floor) and won't step
  into rock; in a tight tunnel he pops in right behind you. ("Into rock" is read from the distance
  field blended between voxels: the nearest voxel alone, half a metre apart, was often under a
  sloping floor, so he stalled and the test's "he isn't in the rock" check failed now and then.)
- **Ore look** (shader): a dark rock full of nuggets of the ore's colour; gold and crystal glint.
- `tools/test_voxel_hill_veins.gd` (headless, 22/22): veins for all five ores carried by the
  voxels, each drops its ore, the ring near a vein and silence far from one, careful digging's
  square block, the cave open mouth to chamber (in granite), the dog following you into the chamber
  on its floor, lamps on floor/wall/roof, a lamp coming down when its wall is dug, lamps back after
  a reload. Phase 1's test still passes (now compares ores too).

Shots (2026-12-17, `tools/voxel_hill_veins_shots.gd`, `docs/images/voxel_hill/veins/`): a copper
vein dug open on the east face and close up, a careful-dug square tunnel (outside and in), the cave
mouth, the lamp-lit passage both ways, the chamber with wall and roof lamps and the dog, a gold
pocket glinting in the chamber wall. Fixed from the first shots: the dog stayed on the hill over
the cave when you went in under it (he now also catches up when you're 2.5 m above or below him).
Look notes: lantern glass reads white; the cave is plain round tubes of facets; the copper's
green and brown is clear, gold glints well in the dark.

Cave rock look picked 2026-12-17 from six on a page (tool removed: plans/canyon-look.md; `voxel_hill_rock.gd`, shots in
`docs/images/voxel_hill/rock/`; the user found the cave a good start but wanted more texture):
style 3, rough (`rock_style` in the shader: a bumpy, pitted limestone and granite face that
catches the lamp light, tone mottled, over the big facets). Others kept in the shader: chipped,
the rock's own grain, stained, rich.

**Ore as crystals you pry loose** (2026-12-17, the user's asks: deposits "crystal based" instead of
colour, and "extracting ore chunks instead of just mining stone"; both recommended options taken):
bites take the rock round a vein and leave the ore standing; wherever ore meets the air a 3D cluster
of its crystals grows (`scripts/voxel_hill/ore_crystals.gd`: coal glassy black blocks, copper green
points with copper nubs, iron intergrown metal cubes with rust, gold quartz points with nuggets,
crystal tall pale-blue points); striking ore cracks it (crystals shiver), and after 3–5 strikes a
chunk breaks free (the ore within 0.7 m), dropping one to three chunk pickups that look like it.
Four veins added along the cave's walls so walking in shows each ore (36 clusters). Clusters are
saved. The ore face itself is dark host rock with small ore flecks (the old glowing glint squares
are gone). XP shows as one tally counting up while you dig. Shots `docs/images/voxel_hill/ore/`
(`tools/voxel_hill_ore_shots.gd`). Open: strike counts guessed; a fresh hill stalls ~0.2 s once
placing the cave's clusters; veins cut by the hill's surface get crystals only once dug near.

Open: unplayed, unheard (the ring's loudness is a guess); the whole hill now takes
~5 s to load in full (the spawn ~1 s); dropped ores fly at you like stone, no new pickup art.

A parallel spike (session "voxel-spike") is trying smooth voxels in **just the mine**. This plan is
the bigger picture; the spike's findings feed its decision D1 and phase 0.

**Size of the pivot, in one line: about a rebuild of the world layer (≈ 40% of the 36 k lines of
GDScript is touched, ≈ 15% replaced outright), 6 playable phases, roughly 10–14 working sessions of
the size of the world pass, plus art.** The UI, village, economy, skills, dog, sound and save
framework mostly carry over.

---

## 1. What we have, and what happens to it

Counted on this branch (off main, 2026-12-16): 134 scripts, 36 220 lines. 39 scripts talk to
Terrain3D; 36 of them call `terrain.data.get_height()` (52 call sites) to stand things on the
ground. Nobody uses a navmesh (navigation mesh: a precomputed walkable surface): villagers, the dog
and animals walk straight lines over the heightmap. The world is 768 m square, 9 Terrain3D regions.

Legend: **Keep** (works as is) · **Adapt** (same idea, new ground/plumbing) · **Replace** (the idea
itself changes). Size: S < 1 session, M 1–2, L 3+.

### The ground itself

| System | Files | Fate | Size | Notes |
|---|---|---|---|---|
| Terrain3D heightmap + `terrain_data/` | main.tscn, 9 regions | **Replace** | L | Becomes a VoxelTerrain. The heightmap survives as the *generator's* surface input (see §3.4), so Hearthvale's shape is not lost. |
| Ground shader (ground-depth, grain, layered look) | shaders/terrain* | **Replace** | M | Voxel meshes need a triplanar shader (one that projects textures from three axes so cliffs and tunnel roofs don't stretch). The look (calm greens, grain overlay) is re-made, not ported. |
| `get_height()` callers (36 scripts) | animal, dog, player, building, prop, roads, fireflies… | **Adapt** | M | One helper `Ground.height_at(xz)` (a downward ray on the voxel collider, cached per frame) replaces every call. Mechanical, but each needs a check because in a voxel world "the ground" can be a tunnel roof. |
| Cliff faces (Frostveil granite dressing) | cliff_face.gd | **Replace** | S | Cliffs become real voxel walls; rock props stay as dressing on top. |
| Map data / minimap / world map | map/map_data.gd, world_map.gd | **Adapt** | M | Sample the voxel surface instead of Terrain3D data. Dug pits/tunnels optional on the map. |
| Grass field, scenery scatter, hedges | grass_field, scenery_scatter, hedge_row | **Adapt** | M | Need re-scatter when the ground under them is dug (remove instances in a dug box). Voxel Tools has its own instancer that does this for free; our Valheim-style grass ring can stay if it asks the voxel surface. |
| Water: creek, lake, ponds, Gerstner waves, swim/dive, falls | creek, waves, water bodies, falls, veiled_hollow | **Keep / Adapt** | M | Water stays as surfaces + boxes (not voxel fluid: flowing voxel water is a big, un-cozy can of worms). The lake bed becomes voxel; dig into a lake → nothing floods (D6). |
| Roads, lanes, road levels, cart | autoload/roads, road_look, cart_line | **Adapt** | M | Roads are painted onto the voxel surface as a material and flattened by a "smooth" edit when laid. Cart rides along the same line. |
| Map editor (`tools/map_editor/`) | serve.py + 17 js | **Adapt** | L | Keeps areas, roads, buildings, places, rivers. Its terrain tools (rivers/lake/smooth) write a *base heightmap* for the generator instead of Terrain3D. Adds "ore band" and "cave" brushes later. |
| Layout bake (`tools/bake_layout.gd`) | | **Adapt** | M | Bakes onto the voxel surface. |

### Gathering (the core of the pivot)

| System | Files | Fate | Size | Notes |
|---|---|---|---|---|
| ResourceNode (3 654 lines: hits, wear, chunks, respawn, tiers, XP, juice) | resource_node.gd | **Adapt (split)** | L | The *hit feel* (sound, crumbs, XP, tool tier check, under-level) moves into a shared `Strike` helper used by voxel digging. The node part stays for things that are still objects: fish, sheaves, boulders, crystal clusters. |
| Ore walls (break-where-struck panels, layers) | ore_wall*.gd, mine_level | **Replace** | — | The whole idea *is* voxel digging, done by hand. Retired; its sounds, dust and dent feel go into `Strike`. |
| Crumbs / dents / crumble | crumble.gd | **Keep** | S | Still how rock comes away: the dug voxels spawn a crumb burst at the hit. |
| Mine (3 hand-drawn levels, lift, pump, timber) | mine, mine_level, mine_layout, mine_mouth | **Replace** | L | The mountain *is* the mine. The lift/pump/timber projects become village projects that help you go deep (§2.1). |
| Quarry + quarry dressing | quarry_dressing | **Replace** | S | Any open rock face is a quarry. Keep the place as a story spot. |
| ForestStand (baked copies of trees) + trunk carve + logging (layers, knots, stability felling) | forest_stand, trunk_carve | **Keep** | M | Trees stay *objects* standing in the voxel world (§2.2). Their placement moves from the bake to the generator for anything outside Hearthvale. |
| Node spawner | node_spawner | **Adapt** | S | Spawns surface objects (boulders, bushes) on generated ground. |
| Landslide (boulders + retaining wall) | landslide | **Adapt** | S | Becomes a real voxel mud slide you dig through. A nice showcase. |
| Fishing (rod, spear, yank, fish schools) | rod_fishing, spear_fishing, fish_school | **Keep** | — | Untouched. |
| Farming (wheat/barley sheaves as nodes) | barley/wheat_sheaf | **Replace** | M | Real tilling (§2.3). |

### Everything else

| System | Fate | Size | Notes |
|---|---|---|---|
| Skills, XP curve, talents, perks, tool tiers (`skills`, `tools`, `perks`, levels.md) | **Keep** | S | Add new talent rows for digging; tool tiers map to stone hardness. |
| Inventory, market, trader, Greta's forge, forge cutscene | **Keep** | S | New items (stone kinds, soil, seeds). |
| Village: buildings, tiers, villagers, tavern, projects, noticeboard, lamps, home, trophies | **Keep / Adapt** | M | Buildings sit on a flattened, *protected* pad (you can't dig under the tavern: D5). Villager walkways unchanged. |
| Dog | **Adapt** | S | Needs to follow you into tunnels: a short breadcrumb trail of your steps when the ground ray hits a roof. |
| Animals, critters, fireflies | **Adapt** | S | Height via `Ground`. |
| Day/night, sky, lighting pass, music, ambience, acoustics | **Keep** | S | Acoustics gains an "in a tunnel" reverb (it already has caves for the mine). |
| Menus, worlds, pause, settings, debug menu | **Keep** | S | Worlds get a seed for the wild lands (§3.4). |
| SaveGame (JSON, `register(key, obj)`) | **Adapt** | M | Keeps the JSON for systems; voxel edits go in a separate binary region store per world (§3.5). Old saves: **fresh start** (D7). |
| Tests (`tools/run_tests.py`, 34 tests) + bots/benches | **Adapt** | M | ~half reference fixed nodes or terrain; rewrite those. Add a dig bench. |

**Tally.** Replace: terrain, ground shader, ore walls, mine, quarry, farming ≈ 5.5 k lines go.
Adapt: ≈ 9 k lines touched. Keep: everything else (≈ 20 k lines) including all the cozy work
(village, tavern, dog, lamps, projects, sound, menus).

---

## 2. The new loop

The cozy loop stays *gather → bring home → the village answers*. What changes is **where**:
from "walk to the rock" to "pick a hillside and dig". The world becomes something you shape over
time, and that's the new "the world answers your work" pillar: your tunnels, your terraced field,
your cleared hillside stay.

```
   wander / pick a spot ──► dig, fell, till ──► haul home (cart, pack mule?) ──►
        ▲                                                         │
        │                                                         ▼
   new tools & talents ◄── Greta forges / village projects ◄── sell, build, decorate
```

### 2.1 Mining: tunnelling

- **Stone by depth.** The mountain is layered, softest on top: *soil → clay → sandstone →
  limestone → granite → deepslate (the old Greystone)*. Each layer needs a pick tier (today's
  `tool_tier`): stone pick bites soil and sandstone, copper pick limestone, iron granite, steel
  deepslate. Below your tier, hits bounce (as now). This *is* the tool progression, now spatial.
- **Ore veins.** Veins are 3D noise ribbons (thin wandering tubes of ore through the rock) that
  live in depth bands: copper and tin shallow, iron mid, silver and gold deep, gems in deep
  pockets near water. You find one by following a glint on a cut face, then chase it in.
  Ore voxels drop ore; plain stone drops a stone block (building material, sells cheap).
- **Hearing the vein.** A cozy helper instead of a radar: struck rock *rings* a little brighter
  when ore is within a couple of metres (a mining talent widens it). Ties into the sound pillar.
- **Strike feel.** Each hit removes a pick-sized sphere (≈ 0.5–0.7 m, scales with tier and
  talents), with today's crumbs, dust and dents. A "careful" mode (hold) digs a flat square face
  for tidy tunnels; cozy builders love straight tunnels.
- **Collapse: recommend *no* collapse.** Tunnels stand forever. Timber supports and lanterns are
  *decoration* that make a tunnel feel loved (and lamps light it: the Lamps system, now anywhere).
  Option for later: big caverns get a gentle "creak + dust" if you over-mine, never a death (D3).
- **Going deep is a village project.** The old lift/pump/timber projects become: a *winch* at a
  shaft you dug (comes back up with you), a *pump* that drains a flooded pocket you broke into,
  *rail track* you lay in your own tunnels for the ore cart. The world answers your work.
- **Caves.** A few hand-placed caves (the Veiled Hollow becomes a real one) plus generated
  pockets. No monsters (D2).

### 2.2 Logging: trees stay objects

Trees as voxels look wrong in a smooth stylised world and lose everything the logging work built
(notch carving, knots, stability felling, layered logs). So: **trees stay objects standing in the
voxel world**, like now, but *anywhere*: every tree in the wild is choppable, felled trees leave a
stump you can dig out (voxel roots: a small root ball removed with the stump), saplings you plant
grow back. ForestStand's cheap copies keep the forests affordable. Size: small.

### 2.3 Farming: real soil

- **Till** any soil voxel with a hoe: it turns into *tilled soil* (a voxel material, so it shows
  on the ground and saves for free).
- **Plant** seeds into tilled squares (a 1 m grid snapped onto the soil; crops are small objects,
  like today's sheaves, growing through stages over in-game days).
- **Water** with a can (refilled at any water), or dig a little channel from a stream: a channel
  next to a field keeps it watered. No flowing-water simulation: a field is "watered" if a water
  body or a dug channel touching water is within a few metres. Cozy, no fiddly physics.
- **Terracing.** On slopes, the hoe's "level" action flattens a patch. Hillside terraces.
- Crops never die: unwatered crops just wait (D2).

### 2.4 Levels, talents, tools

All carry over (`skills.gd`, `tools.gd`, `plans/levels.md`). New talent ideas per skill:
mining *wider strike, ore ring, vein sense, soft-stone speed*; woodcutting *stump pull, sapling
luck*; farming *wider hoe, rain luck, double harvest*. Tool tiers keep their names; what each tier
opens becomes a stone layer instead of a list of rocks. Under-levelled stays "slower, not
punishing".

### 2.5 The village and projects

Hearthvale stays the heart: hand-built, the same buildings and people, the same noticeboard. Around
it the **wild lands** are generated (§3.4) and diggable. New projects: winch, pump, rail, stone
bridge built from stone *you* quarried, a village wall of your granite. Building materials you dig
become the price of upgrades, so the village visibly *contains your mountain*. Later (D8):
player-built things (a little stone hut of your own) using the same voxels.

### 2.6 What stays cozy

No hunger, no thirst, no damage, no night monsters, no collapses that hurt, no losing items, no
breaking tools. Falling into your own pit: you climb out (dug walls auto-get a few handholds, or a
ladder you place). Getting lost underground: a breadcrumb of lit lamps and "follow the dog home".
**If the user wants a bit of survival**, it should be opt-in per world (D2).

---

## 3. Technology

### 3.1 Options (checked on the web 2026-12-16)

| Option | What it is | Godot 4.7 | Verdict |
|---|---|---|---|
| **Voxel Tools (Zylann), smooth** | C++; Transvoxel meshing (a marching-cubes variant that stitches LOD levels without cracks), SDF data (each cell stores "distance to the surface", so edits are round and soft), LOD, streaming, saving, instancer | **Module**: custom Godot build tagged 4.7.2 + Voxel Tools 1.7. **GDExtension** 1.7 for "4.5+", officially "less tested" | **Recommended.** The only mature, maintained option. |
| Voxel Tools, blocky | Same library, cube mesher, no LOD by default | same | Possible, but a different game look (D1). |
| Voxelman (Relintai) | Marching cubes, UV mapped | Unclear 4.x / GDExtension state | Too risky. |
| Hobby GDExtensions (Easy Voxels, Voxly) | Early | 4.4-ish | No. |
| Roll our own in GDScript / compute shaders | Full control | — | Months of engine work; no. |
| Terrain3D + "holes" + cave meshes | Keep the heightmap, punch holes, place cave rooms | yes | The *cheap* fallback: digging only where we place caves. Not "dig anywhere". |

**Module vs GDExtension.** The module means shipping our own Godot editor/export templates (a
custom engine build; Zylann publishes them, including 4.7.2). The GDExtension drops into `addons/`
like Terrain3D. Recommendation: **start on the GDExtension**; if the voxel-spike hits its bugs,
switch to the module build (both use the same API, so code carries over). Either way we pin a
version and stop following Godot point releases until it's settled (4.8 came out 2026-12-10).

### 3.2 Smooth vs blocky: the art question

- **Smooth stylised** (recommended): hills look like today's valley, tunnels look carved, the
  existing art (organic rocks, trees, village, water, lighting pass) still belongs. Dig marks are
  soft scoops. Cost: triplanar shader, LOD seams to watch.
- **Blocky**: unmistakably "voxel game", easy to build with, but every existing asset clashes,
  the soft calm look is gone, and the genre comparison gets loud. Basically a new game.
- **Stepped/terraced smooth** (middle): smooth meshing with a material that quantises slopes into
  small ledges. Could be a look variant to show on the page.

### 3.3 World size, streaming, LOD, budget

- **Size:** Hearthvale today is 768 m square. Proposal: **2 km × 2 km** world (Hearthvale in the
  middle, wild lands around), 256 m deep below sea level to the deepslate floor, 1 voxel = 0.5 m
  near the player (pick-sized digging needs it; 1 m voxels feel crude in smooth mode).
- **Streaming:** VoxelLodTerrain streams blocks round the viewer; LOD 0 within ~64 m, 4–5 LOD
  levels out to ~1 km view. Far hills beyond that: a cheap impostor ring (today's fog hides most).
- **Budget (target, to measure in phase 0):** dig a hit → mesh update in ≤ 1 frame visible, ≤ 2 ms
  main-thread per frame for voxel work on the user's PC, 60 fps in the village at night with lamps,
  memory ≤ 2 GB, no hitches walking at cart speed (the cart is our fastest mover; streaming must
  keep up with it).
- **Collision:** Voxel Tools builds collision for near blocks only; the player, dog and dropped
  crumbs only need near collision. Villagers stay on the protected village pads.

### 3.4 Generation: keep the hand-built valley

The world generator is a graph (Voxel Tools' VoxelGeneratorGraph, a node graph like a shader graph,
evaluated in C++) that mixes:

1. **Hearthvale's heightmap** (today's Terrain3D data, exported once, plus the map editor's
   rivers/lake) as the surface inside the valley,
2. **noise hills and mountains** outside it, blended at the edges,
3. **stone layers by depth**, bent by noise so layers tilt and outcrop on cliffs,
4. **vein tubes** (3D noise thresholded into ribbons) per ore band, **caves** (worm noise),
5. **protected pads** (buildings, roads) as flat, undiggable volumes.

Same seed → same world, so only *edits* need saving.

### 3.5 Saving edits

Voxel Tools' VoxelStreamSQLite (or region files) saves only changed blocks, compressed, per world
folder (`user://worlds/<id>/voxels.sqlite`), next to `save.json`. Expect a few MB after many hours
of digging. Save & Quit writes both. Back-ups: copy the folder. **Old saves can't carry over**
(their node states have nothing to map to); worlds made before the pivot are set aside, as
SaveGame already does for old versions.

### 3.6 Physics and objects in a changing world

- Things standing on ground that gets dug (a lamp, a crop, a tree): on edit, re-check objects in
  the edited box; floating ones drop gently to the new ground (or pop into the inventory).
- The dug material: no rigid-body debris (crumbs already solved that without physics).

---

## 4. Phases (thin vertical slices, each playable)

Each phase ends with something you can walk around in and play. Sessions ≈ the size of one world
pass phase.

| # | Slice | Playable result | Size | Depends |
|---|---|---|---|---|
| 0 | **Spike verdict** (the voxel-spike session) | Smooth voxels in the mine: dig, LOD, save, perf numbers on the user's PC | in progress | — |
| 1 | **Dig a hill** | A test world: one voxel hill from noise with 3 stone layers; player walks on it, digs with the pick (strike feel, crumbs, sounds, XP, tool tier per layer); edits save and reload | M | 0 |
| 2 | **Veins and depth** | Vein tubes per band, ore drops, ore ring sound, careful-dig mode, lamps placeable anywhere, a cave, the dog follows into tunnels | M | 1 |
| 3 | **Hearthvale on voxels** | Valley generated from the exported heightmap + wild hills round it; village on protected pads; `Ground.height_at` swapped into the 36 scripts; roads painted; water kept; grass/scatter re-done; triplanar ground look. The old world is now gone. | L (3–4) | 2 |
| 4 | **Trees and farms anywhere** | Every wild tree choppable, stumps dig out, saplings regrow; hoe, till, plant, water, harvest; terraces | M | 3 |
| 5 | **Going deep** | Winch, pump, rail + ore cart, deep layers to deepslate, gems; village projects that use your stone; landslide as real voxels; old mine/quarry/ore walls deleted | M–L | 3 |
| 6 | **Polish and release** | Map editor ore/cave brushes, map shows your tunnels, tests and benches rewritten, perf pass, playtest build | M | 4, 5 |

Total ≈ 10–14 sessions + art time. Phases 4 and 5 can run side by side in separate worktrees.
**Phase 1 is the real go/no-go:** if digging a hill isn't fun and fast, stop there and nothing in
the main game has been touched (it lives in a test scene).

### 4b. The hybrid phases (D4 decided 2026-12-17: hybrid; these replace phases 3–6 above)

The user's choices: the voxel ground **replaces the quarry corner** (inside today's map), you get in
**through a tunnel**, the **old mine, ore walls and quarry nodes retire**, and **Goldmeadow becomes a
small wood you clear, till, plant and harvest** (on Terrain3D ground, not voxels).

**The Quarry Basin** (working name). Everything west of the Frostveil gorge round the quarry and
Frostpeak's west flank, about x −256…−60, z −120…+170 (roughly 200 × 290 m), becomes one
VoxelLodTerrain. Frostveil itself (gorge, falls, Snowcup Tarn, the Veiled Hollow, the camp) stays
Terrain3D and untouched (confirmed by the user 2026-12-17); the boundary runs along the gorge's west rim. Terrain3D gets a *hole*
(its control map's hole bit) over the basin so the two grounds never both draw. The basin is ringed
by a high rock rim: where the rim meets Terrain3D the voxel height is made to match the heightmap
exactly, and rock dressing covers the line, so the join is never at your feet. You get in by a short
timbered tunnel from the quarry road (≈ −65, 61); the tunnel's far mouth opens onto the basin.

| # | Slice | Playable result | Size | Depends |
|---|---|---|---|---|
| H1 | **The basin in Hearthvale** | The test hill's ground (layers, veins, cave, prying, crystals, lamps, dog, saving) moved into the main game as the basin: generator seeded from the heightmap there, Terrain3D hole, rim match, the tunnel in. Only player, dog, lamps and drops learn voxel ground (a `Ground` helper that asks the voxel collider inside the basin and Terrain3D outside). Map and minimap show the basin. | L (2) | 2 |
| H2 | **Retire the old mining** (built 2026-12-18) | The old mine (3 levels, lift, pump, timber), ore walls and quarry rock nodes removed; their jobs (Prospector's orders, projects, trophies, talents, the mine map) pointed at the basin. Lift/pump/timber become basin projects (winch down a shaft, pump a flooded pocket, prop a tunnel). Mining pace re-tuned. | M | H1 |
| H3 | **Going deep** | Deeper layers to a deepslate floor, gems, rail + ore cart out of the tunnel, the landslide as real voxels. | M | H2 |
| H4 | **Goldmeadow wood to farm** | Goldmeadow's wheat and barley become a small mixed wood (the Pinewood stand code); clear it, stumps dig out, then hoe the cleared ground into plots (a furrowed soil mesh and Terrain3D paint, not voxels), plant, water, harvest. | M | — (can run beside H1–H3) |
| H5 | **Polish and release** | Map editor basin/ore brushes, tests and benches, perf pass at the basin's edge, playtest build. | M | H3, H4 |

Total ≈ 6–8 sessions. **H4 doesn't touch voxels**: it can start any time in its own worktree.
Still to check in H1: whether Voxel Tools' VoxelLodTerrain and Terrain3D can share one scene without
the GPU device-lost crashes (gpu-device-removed), and the frame cost of both at once.

### H1 as built (2026-12-17, branch `claude/pensive-mendel-66fdb4`, unpushed, unplayed)

- **The outline** (`scripts/quarry_basin/quarry_basin_shape.gd`): x −256…−60, z −120…+170, with a
  notch round Frostveil (the gorge, falls, Snowcup Tarn, the Veiled Hollow, the camp, the peak path
  and the gold rocks stay Terrain3D) and the east edge at x −66 north of z 58, so the quarry road's
  end stays outside. Picture: `docs/images/quarry_basin/overview.png`.
- **The ground** (`basin_generator.gd`, on the hill's generator): the heightmap there, sampled once,
  plus the hill's layers, veins (9× the hill's count, kept off the rim and the tunnel), crystals
  and a cave. Inside the outline the voxel top equals the heightmap, so the quarry's terraces,
  rocks and buildings stand where they stood. Fast path: heights from a precomputed grid, veins
  binned in 16 m cells, and no veins or cave at coarse detail; 0.2–3 ms a block (the cave's 15 ms).
- **The join**: Terrain3D gets a hole (52 569 vertices) over everything more than 0.5 m inside the
  outline. At the outline the voxels meet the heightmap exactly, then rise 3.5 m to an 8 m rock rim
  (±3 m); just outside, they sink 3 m under Terrain3D, and past 4 m they're air. 273 boulders
  (MultiMesh) sit over the seam. No rim on the world's west edge.
- **The way in**: a timbered tunnel from the quarry road at (−63, 65) down ~25° to the first
  terrace (h 21), seven frames (posts, cap, sill).
- **`Ground`** (`scripts/ground.gd`): voxels where they cover (inside the outline, above their
  bedrock), the Hollow's floor in the cave, else Terrain3D. The player, the dog and the map use it.
- **Saving**: `basin_voxels.sqlite` in the world's folder; `Worlds.reset` deletes it.
- **`--no-basin`** turns it off (the before shots, and the old quarry's voxel rock comes back).
- **Found on the way**: VoxelLodTerrain's streaming mode (load blocks round the player, drop them
  behind) stuck for good after digging by the tunnel and walking ~95 m off (`blocked_lods`, no
  tasks running; not the generator's fault). Full-load mode (all the fine detail in memory) fixed
  it; `--basin-streaming` brings streaming back for testing. Its bounds also round out to whole
  chunks (here to x 0), so the generator has to make air past its area itself.
- Tests: `tools/test_quarry_basin.gd` (walk in, dig, pry, lamp, save and reload, map); the suite
  is as on `voxel-hill` (test_quarry, test_creek and test_dog's water checks fail there too;
  test_voxel_hill's east-face dig fails on `voxel-hill` too).

### The two halves (decided 2026-12-17, after H1)

The user widened H1's basin into a **mining half**: the map splits into the hand-built side (village,
clearing, Pinewood, the lake, Goldmeadow) and one enormous diggable pit.

- **The line** (page: docs/two-halves, https://claude.ai/artifact/SZx44wq5FhqeKoMuzfebgC): the
  quarry, everything behind Frostpeak to the north edge, and the west side to the south edge, about
  23% of the map. Frostpeak and Frostveil stay out (Terrain3D), and the line runs on Frostpeak's area
  outline (radius 76). It's terrain shape `mining_half` (type `mining`) in
  data/layout/hearthvale.json, editable in the map editor. The game doesn't read it yet.
- **Inside: one big pit, shape C, canyon with mesas** (page: docs/big-pit,
  https://claude.ai/artifact/GEpLAmVd4nNebETXizxTfn). Sheer walls drop about 45 m from the rim to a
  flat floor (y ≈ −15), with big flat-topped rock islands (mesas) left standing inside, ore-rich,
  to tunnel into. It replaces today's hills and the quarry's pit. The old mine and the quarry nodes
  retire, as in H1.
- **The way in: a ramp down the wall** (decided). Proposed on docs/canyon-plan
  (https://claude.ai/artifact/T8esGku5rHeigqoRUhaK7x): a road about 5 m wide cut into the east wall,
  starting on the rim where the quarry road ends (−66, 61) and running south 270 m (about 1 in 6) to
  the floor near (−74, 330). H1's tunnel goes.
- **Mesas** (the user: "Build it"): five flat-topped rock islands 50–70 m across, ore-rich:
  N (−150, −190), Q (−195, 55), M (−150, 175), W (−205, 300), S (−145, 430). Along the map's
  edges the canyon is closed by the same sheer wall.

**As built (2026-12-17, on claude/pensive-mendel-66fdb4):**
- `QuarryBasinShape.load_from()` reads the `mining` shape from the layout, so moving the line in
  the map editor moves the canyon. The generator (`basin_generator.gd`) works from five grids over
  the shape's box at 1 m: the signed distance to the outline, the ground's height, its normal's
  lean, the layer depths and the heightmap. The floor sits at −15 (±1.2 of noise), the wall drops
  from 3 m inside the line over about 6 m (±4 m of wander), and the mesas and ramp are blended in.
  Veins are laid relative to the floor (`vein_floor` −32 in hill_generator), kept off the wall's
  top and the ramp. A small cave runs into mesa M from its east foot (−106, 176).
- The village's things inside the line (quarry, ruins, places, scenery, lamps, the cart line…)
  are hidden and switched off, or taken out of their multimeshes (85 of them). The old quarry
  jobs are untouched for now (H2).
- **Block generation is fast:** each column's air and solid rock are filled in whole runs
  (`fill_area_f`), and only the few voxels near the surface are worked out one by one. Veins and
  the cave are skipped at levels of detail 2 and up (2 m voxels and coarser).
- **Dark sheets along the rim, fixed:** where a cell beside the outline had no ground neighbour,
  the slope came out near-vertical and the SDF was scaled to nothing. The coarse levels then
  meshed flat dark sheets. The fix: neighbours without ground count as level, and the lean is
  floored at 0.2.
- **Perf (GTX 1080 Ti, 16 threads, 1920×1080):** the build adds about 1.2 s behind the loading
  screen. The whole canyon streams in over about 27 s of play, which the player doesn't wait for.
  The big win was **4 voxel threads instead of 8** (`[voxel] threads/count/ratio_over_max=0.25`
  in project.godot). With 8, the meshing threads pushed the main thread off the CPU, and every
  physics step during a run took about 20 ms (a Windows time slice).
  - A 60 s soak at a run went from p99 218 ms and 16% of frames over 17.5 ms to p99 21 ms and
    4% (max 74 ms, 3 frames over 50 ms).
  - Standing still: 79 fps on the floor, 106–114 on the ramp and the mesas. The village spot
    looking over the canyon has p99 42 ms, not yet looked into.
  - Digging went from 610 ms hitches to under 18 ms.
  - The grass now builds chunks against a 3 ms budget.
  - The clipbox streaming system loads almost nothing of the canyon: don't use it.
  - Left over: the map data's one-off 45 ms label pass after load, and the fish schools' and
    wakes' `_physics_process`, about 1–2 ms a step far from any water.
  - `tools/basin_shots.gd --soak=N --prof` times every script's `_process` and
    `_physics_process` and stamps each stage of a frame. `--x-off=Class,Name` switches nodes off
    to find a cost.
- Next: H2 (retire the old quarry jobs: Prospector orders, the mine, tests that use the quarry),
  the minimap's old quarry, the quarry road's dressing still at the ramp top.

### H2 as built (2026-12-18, same branch, unpushed, unplayed)

The user's calls (2026-12-18): remove the old mine; new canyon projects, picked on a page (all
nine); the eight mining talents reworked for digging and the eight mining upgrades repointed
(all approved on the page); ore walls kept, but only in the Veiled Hollow.

- **The old mine is gone**: its scripts, scenes, tests, biome and the quarry's rock spawners. Kept:
  `audio/mine` and `models/mine` (the Hollow and the canyon's frames use them), OreWall and
  OreWallRun (the Hollow). The quarry's biome, depth fog and haul road follow the canyon
  (`QuarryBasin.live`, `in_canyon`).
- **Nine canyon projects** (Projects "The canyon", `canyon_*`), built by
  `scripts/quarry_basin/canyon_works.gd` from the canyon's own shape, each in a ProjectShown:
  - a winch on the rim by the ramp's top (E rides a cage about 30 m down to the floor and back);
  - lamps down the ramp, lit at dusk, and a rail along its open side;
  - a miners' hut at the ramp's foot (the shepherd's-hut fixture, a fire, a bench; E sleeps till
    morning: `Home.sleep(wake_at, true)`);
  - a ladder up each mesa in four flights (E climbs);
  - a rope bridge from mesa M to Q (about 66 m, needs the ladders);
  - frames and hanging lamps through the cave (once you've stood in it: `canyon:cave`);
  - a bench on the rim;
  - cairns from each mesa's foot back to the ramp.
  All are first passes made from plain boxes and existing models, unseen by the user.
- **Talents** (in `voxel_hill.gd`, "the mining talents and the village's help"):
  - Shatter: bites a quarter bigger.
  - Split shot: ore loose a strike sooner; 1 in 4 pries give a second chunk.
  - Heavy blow: hold the pick to charge (the player's Power swing charge); a full charge bites
    twice as wide.
  - Rockslide: a charged blow into a wall brings the face above it down, at your feet.
  - Feel the grain: ore rings from 5 m.
  - Fault sight: the ground's shader draws rock layer lines; a bite on one takes twice as much.
  - Vein sense: ore within 10 m hums, veins within 6 m show through the rock as faint lines.
  - Gem eye: one ore cluster in 7 glints; a pry there gives a crystal, or in granite a geode.
- **Upgrades**:
  - Tool rack: bites 15% bigger (and the Hollow's walls as before).
  - Ore sorter: 1 in 5 pries give an extra chunk.
  - Pasty: the day's first 40 bites half again as big.
  - Lamp room: the hover label names what's a metre behind the rock.
  - Assay table: geodes and fossils twice as often in the canyon.
  - Survey board: the maps mark veins within about 14 m of where you've dug.
  - Timber slide: the canyon's timber a quarter cheaper.
  - Ore cart: unchanged (the Hollow's seams).
- **Finds**: a geode now and then from iron, gold and crystal pries (1 in 120); a fossil now and
  then in limestone (1 in 250).
- **Pace** (`tools/bench_dig_pace.gd`): stone came too slowly for the projects, so each rock
  layer gives a stone sooner (sandstone every 8 voxels, limestone 8, granite 7). That makes about
  5–8 swings a stone with the pick a layer needs, about one with the best. Ore takes 1–2.5 swings
  a chunk, left as it was.
- **Tests**: `test_canyon_works` (the board, every piece, riding the winch, climbing a ladder,
  crossing the bridge, the hut's bunk) and `test_dig_talents` (every talent and upgrade).
  `test_projects` and `test_forks` are moved onto the canyon.
- **Left failing, not from H2**:
  - `test_voxel_hill`'s east-face tunnel: the ground there never loads in time, and it fails
    the same with the pre-H2 scripts.
  - `test_dog`'s water checks: the user's lake edits.
  - One of `test_dog`'s village-path checks: it changes from run to run.
- **The world audit** (`tools/audit_world.gd`, 262 findings, 94 of them in the canyon):
  - The canyon's FLOAT findings are false alarms. The audit measures height with Terrain3D,
    which has a hole there, so everything reads "inf m over ground". It needs to learn the
    voxel ground.
  - Two SEAT findings ("nothing to sit on") for the rim bench and the hut's bench are not yet
    explained. They are set up like the village's benches, which pass. Worth a look when the
    benches are seen in the game.
- **Next**: a playtest of the canyon and its projects, with screenshots of the nine projects for
  the user, then H3.

---

## 5. Risks

1. **The engine dependency.** Voxel Tools is one maintainer's (excellent) library; the
   GDExtension is "less tested", the module needs a custom Godot build and pins us to his release
   cadence. GPU device-lost crashes we already fight (gpu-device-removed) plus a new mesher could
   be hard to untangle. *Mitigation:* phase 0/1 on both builds, pin versions, keep Terrain3D on a
   branch until phase 3 lands.
2. **The look.** The calm, layered ground look (ground-depth, grain, lighting pass) was tuned on
   Terrain3D; a triplanar voxel shader with LOD seams may look plainer or busier. *Mitigation:*
   look candidates on a page before phase 3; keep the grain overlay (it's screen space).
3. **Scope creep / genre gravity.** "Dig anywhere" pulls toward building, crafting trees,
   survival, monsters. Each is a big plan. *Mitigation:* the cozy rules in §2.6 are the fence;
   building-your-own (D8) is a separate later plan.
4. Performance on a bigger world (streaming at cart speed, LOD pop with the fog).
5. Everything placed by hand (the bake, layout anchors, 52 height calls) assumes ground never
   changes under it: protected pads + the "re-check objects on edit" rule must be airtight or
   lamps float.
6. Losing what's tuned: ore wall/mine pacing (bench_mining_pace) and logging balance need
   re-tuning; old saves are dropped.

---

## 6. Decisions

**Decided 2026-12-16: the user took every recommendation below.** So: smooth voxels, no
survival, no collapse, no digging in the village, no flooding, fresh start for saves, building
with blocks later, GDExtension first on Godot 4.7.2, a 2 km world with 0.5 m voxels. D4 (whole
game or hybrid) is *decided to be decided after phase 2*, as recommended. D1 and D9 still get a
sanity check against the voxel-spike's results in phase 0; if the spike shows smooth voxels or
the GDExtension can't work, those two come back to the user.

- **D1. Smooth or blocky?** Smooth stylised keeps the existing art and calm look; blocky is a new
  game. *Recommend: smooth*, pending the voxel-spike's look and numbers.
- **D2. Any survival?** Hunger, damage, night threats, crops that die. *Recommend: none*; at most
  an opt-in "hardy" world option much later.
- **D3. Can tunnels collapse?** *Recommend: no.* Supports are decoration; maybe a harmless creak
  in huge caverns.
- **D4 decided 2026-12-17: hybrid**, as the quarry corner reached by a tunnel; old mining retired;
  Goldmeadow becomes a wood to clear and farm. See §4b. (D10's 2 km world no longer applies; D5
  holds trivially, the village stays Terrain3D.)
- **D4. Pivot the whole game, or a hybrid?** Whole game: everything diggable. Hybrid: Hearthvale
  stays Terrain3D, a voxel *mountain region* (the mine, wild hills) is reached by a tunnel/road.
  Hybrid is about half the work and keeps the polished valley as is, but two ground systems side
  by side forever. *Recommend: decide after phase 2*; phases 1–2 are the same either way.
- **D5. Can you dig in the village?** *Recommend: no*, the village sits on protected pads; dig
  anywhere else.
- **D6. Water and digging:** does breaking into a lake flood the tunnel? *Recommend: no flowing
  water*; water stays where it was put; dug channels count as "near water" for farming only.
- **D7. Old saves:** *Recommend: fresh start* (worlds set aside, as with save version 2).
- **D8. Building with dug blocks** (your own walls, hut): *Recommend: later, its own plan*, after
  phase 6.
- **D9. Module (custom Godot build) or GDExtension?** *Recommend: GDExtension first*, module if it
  bites. Also: stay on Godot 4.7.2 (don't chase 4.8) until phase 3 is done.
- **D10. World size:** *Recommend: 2 km square, 0.5 m voxels*, Hearthvale in the middle.

---

Sources (2026-12-16): [godot_voxel releases](https://github.com/Zylann/godot_voxel/releases) ·
[Getting Voxel Tools](https://voxel-tools.readthedocs.io/en/latest/getting_the_module/) ·
[Voxel Tools changelog](https://voxel-tools.readthedocs.io/en/latest/changelog/) ·
[voxelman](https://github.com/Relintai/voxelman) · [Terrain3D](https://github.com/TokisanGames/Terrain3D).
Version details (1.7 for 4.7.2 / GDExtension "4.5+") came from search results that disagree on
dates: confirm on the releases page in phase 0.
