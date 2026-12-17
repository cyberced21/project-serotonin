# Voxel spike: smooth voxel rock where you dig

A throwaway spike, on branch `claude/voxel-spike-e282c5`. The question: does smooth voxel terrain
(Zylann's Voxel Tools, Transvoxel meshing, not Minecraft cubes) work in the places you dig, with
Terrain3D staying for the open land? It isn't a production feature, and it isn't the full-voxel
pivot (that's planned in another session).

**Recommendation: go with changes.** Smooth voxels work and are cheap. Use them where the rock is
*enclosed*: the mine first, and maybe separate outcrops or quarry faces. Don't try to blend voxels
into Terrain3D's open cliffs. Details are at the end.

## What was built

- **Voxel Tools 1.7 as a GDExtension** (`addons/zylann.voxel/`). Zylann publishes a prebuilt
  GDExtension, "Voxel Tools GDExtension 1.7 for Godot 4.5+" (release `v1.7x`, 2026-08-20). It
  loads on stock Godot 4.7.2 on Windows, so **no custom engine build is needed**. Only the two
  Windows DLLs are committed (editor and release, about 21 MB together). The release zip also has
  Linux, macOS, Android and iOS builds (`E:\Godot\downloads\voxel-1.7x`).
- **An outcrop in Greystone Quarry** (`scripts/voxel_spike/voxel_rock.gd`), placed by
  `QuarryDressing._voxel_rock()` against the floor's wall at 300° round the pit:
  - It's a `VoxelTerrain` with `VoxelMesherTransvoxel`, scaled to 0.5 m voxels (the module's
    voxels are 1 unit; scaling the node down is the documented workaround), and limited to the
    outcrop's box.
  - Its own `VoxelViewer` keeps the whole box meshed and colliding wherever the player is.
  - The shape is a lumpy ellipsoid made by a GDScript `VoxelGeneratorScript`
    (`voxel_rock_generator.gd`), which runs on the engine's threads. It's half buried in the floor
    and pushed into the wall, with little shelves every 1.25 m like the quarry's bands.
  - The game still runs without the addon. The rock is loaded by path, only if
    `ClassDB.class_exists("VoxelTerrain")`. `--no-voxel-rock` on the command line skips it.
- **Texturing** (`shaders/voxel_rock.gdshader`). Transvoxel meshes have no UVs, so everything is
  done in world space, the same way `terrain.gdshader` draws cliffs:
  - the quarry's two banded rock colours
  - the terrain's own `ground_tex` rock slice (a global uniform), projected from three sides
  - the terrain's tone, crevice shading, lichen and per-texel normal tilt
  - lambert lighting, no specular.

  A first pass with flat colours and a noise grain read far too dark and plain next to the
  textured walls. Sharing `ground_tex` fixed most of that (those first shots weren't kept).
- **Digging** (`player.gd`):
  - When the crosshair is on the rock, the pickaxe comes out. The rock is found through the
    voxel collider's `voxel_rock` meta, since it isn't a `ResourceNode`.
  - The swing's impact frame calls `VoxelRock.dig()`. That takes a 0.55 m sphere out
    (`VoxelTool.do_sphere`, `MODE_REMOVE`), spawns the ore wall's hit fx and sound, and gives
    mining XP.
  - Copper drops from the cells the shader draws ore in. Both use the same integer hash, so what
    you see is what drops, and each cell drops once.
- **Saving**: the digs are kept as a list of spheres through `SaveGame.register`, and replayed
  once the blocks are loaded.
- **The bench** (`tools/voxel_shots.gd`), run on screen 2 at 1280×720 with a throwaway save root:
  - six fixed shots, with and without the rock
  - 12 scripted digs
  - a stand-on-it check and a save/reload check
  - frame times standing and digging, vsync off, and memory.

```
godot --path . --audio-driver Dummy --screen 1 --resolution 1280x720 -s res://tools/voxel_shots.gd -- --save-root=user://voxel_spike --out=after
godot ... --out=before --no-voxel --no-voxel-rock
```

## Screenshots

`docs/images/voxel_spike/before/` and `after/`. The spots are the same in both: `front`, `left`,
`right`, `seam_floor`, `seam_wall`, `from_above`. `after/` also has `front_dug` and `dug_close`,
taken after the 12 digs.

| before | after | dug |
|---|---|---|
| ![](../docs/images/voxel_spike/before/front.png) | ![](../docs/images/voxel_spike/after/front.png) | ![](../docs/images/voxel_spike/after/front_dug.png) |
| ![](../docs/images/voxel_spike/before/seam_floor.png) | ![](../docs/images/voxel_spike/after/seam_floor.png) | ![](../docs/images/voxel_spike/after/dug_close.png) |

## Numbers

Machine: the user's desktop (the same one as the other benches), Vulkan Forward+, the high
preset, 1280×720, vsync off. Each run is 4 s of frames. The two before/after pairs ran back to
back.

| | before (no rock) | after, standing | after, digging (a dig every 0.3 s) |
|---|---|---|---|
| run 1: mean / p99 / max ms | 9.01 / 13.75 / 14.9 | 8.84 / 13.89 / 19.4 | 9.67 / 15.34 / 33.4 |
| run 2: mean / p99 / max ms | 9.83 / 15.73 / 18.0 | 9.40 / 14.78 / 20.5 | 9.90 / 15.62 / 30.9 |

- **Standing next to it: no measurable cost.** The difference between runs is bigger than the
  difference between with and without.
- **Digging: about 0.5–0.8 ms more on the mean, with 30–40 ms max spikes.** The dig itself
  (`do_sphere` on the main thread) takes **25–70 µs**. The spikes are more likely the hit fx,
  popups and pickups, which the ore walls spawn too, than the voxels. I didn't separate them.
  14 digs in 4 s is about twice as fast as a player swings.
- **Mesh and collider rebuild: one physics frame.** From the dig until a ray along the same line
  hits the dented surface, it took **14–28 ms** (about 15 ms most of the time). The meshing runs on
  the module's 8 worker threads. In the very first run, the first dig of the session took 1065 ms,
  and one later dig took 266 ms. In the four runs after that, none went over 28 ms. Worth watching
  (a cold cache?), not a pattern.
- **First load**: the outcrop is meshed and colliding within about 3 s of the world appearing.
  That's the bench's fixed wait. It didn't hold up loading.
- **Memory**: +2.5 MB static RAM with the rock loaded (1001.2 → 1003.6–1003.9 MB), and no change
  in video memory. The module's own voxel pool is 0.48 MB. After 26 digs: +8 MB static and +7 MB
  video, most likely the fx and pickups lying about rather than voxel data.

## The checks

- **Collision, walking:** works. The player dropped on the outcrop's top settled at 7.19 m on rock
  measured at 7.26 m, `is_on_floor()` true. You can walk round and up it like any rock.
- **Collision, swinging:** works. The crosshair ray hits the voxel collider, and each dent is in
  the collider by the next physics frame. You can keep digging into the hole you've made.
- **Save/load:** works, in the simplest way. A fresh rock given the saved list of 12 digs gives
  the same probe distance into the dug hole (4.82 m) as before the reload. Replaying spheres is
  fine for a few hundred digs. For a mine you dig all game, the list grows without limit; the real
  thing should save modified blocks with a `VoxelStream`, see below.
- **The seam with Terrain3D:** the weak spot.
  - The textures now match: the same rock slice, bands and lichen. From a distance the outcrop
    reads as part of the quarry.
  - Where it meets the floor and the wall, there's a hard crease, and nothing blends across it
    (`seam_floor`, `seam_wall`). A low-poly heightmap cliff next to a smooth voxel rock reads as
    two objects, not one wall. The difference in shape is exactly what the user doesn't like about
    the heightmap.
  - Fixes cost more the more voxels have to touch Terrain3D: bury the base and scatter rubble
    along the foot (as CliffFace does), or fade the voxel shader into the floor's texture near the
    terrain height.
  - In the mine there is no seam at all.

## What didn't work, or wasn't done

- **No hover outline.** Other rocks light up under the crosshair (`ResourceNode.set_highlighted`);
  the voxel rock doesn't.
- **No tool tiers or level gates.** Any pickaxe digs anything, always at the same bite size.
- **Ore is a shader hash, not data.** It only works because the shader and GDScript agree on a
  hash. Real ore should live in the voxels, in an indices channel the mesher passes to the shader,
  so veins can be placed, saved and regrown.
- **No falling chunks.** Rock you undercut floats. Voxel Tools has
  `VoxelToolTerrain.separate_floating_chunks()` for this, but I didn't try it.
- **No crumbs or dust:** just the existing hit fx. The dent itself replaces the crumbs.
- **The placement blocks the view of the level-4 gate** from the floor (compare `front.png`
  before and after). A real placement would need the map editor.
- **Pre-existing:** `test_quarry` fails "no ore walls in the quarry" and "no gold or crystal",
  with or without the rock (checked with `--no-voxel-rock`). `test_mine`, `test_ore_wall`,
  `test_crumbs`, `test_addons` and `test_layout` pass.

## Making it real: what would change

| System | Today | With voxels | Effort |
|---|---|---|---|
| **Mine generation** (`mine_level.gd`, `MineLayout`) | quads and boxes per open cell, rebuilt when a cell opens | a generator writes the SDF from `MineLayout`: open cells carved as rounded tunnels, hidden cells solid rock. Digging into one opens it naturally; "opening a cell" becomes "the player dug there". Lamps, frames and lifts still placed per cell. | medium |
| **Ore walls** (`ore_wall.gd`, about 1200 lines: baked panels, pieces, layers, slabs, veins, seams that regrow, chalk marks) | the dig face is a hand-made panel | the face *is* the rock. Veins become voxel data; layers and give-way become dig depth. Slabs could use `separate_floating_chunks`. Seams regrowing means writing the generator's rock back in. Most of the tuned feel (slabs slumping, the piece you aimed at lighting up) has to be rebuilt. | **large**: the biggest cost and risk |
| **Crumbs / dents** (`crumbs` plan, ResourceNode crumbs) | baked crumb meshes knocked out one by one | `do_sphere` is the dent. Crumbs go away for voxel rock but stay for the free-standing rocks. | removes code |
| **Save** (`SaveGame`) | per-panel piece lists | a `VoxelStreamSQLite` (or region files) per world under the save root, `save_modified_blocks()` on save. Must honour `--save-root` (tests). Replaying a list is fine only for small spots. | small–medium |
| **Map editor** (`tools/map_editor/`) | Terrain3D heights, areas, buildings | places voxel volumes and their shape (stamps: a box, ellipsoid or tunnel), or keeps voxels to generated places (the mine from `MineLayout`) and leaves the editor alone. | none (mine only) to medium |
| **Export / playtest zip** | | the GDExtension DLL ships with the export (about 10 MB release DLL). Only Windows binaries are in the repo. | small |
| **Tests** | | headless runs load the extension fine. Voxel meshing and collision in headless runs untested (the bench ran windowed). | small |

## Recommendation: go with changes

- **Go** for the mine. It's enclosed, so the Terrain3D seam never shows. The tunnels would stop
  looking like boxes, digging would leave real holes, and the voxels replace the most complicated
  code in the game (ore walls and crumbs) with something simpler. It's cheap: no frame cost
  standing, under a millisecond digging, a few MB.
- **Go, carefully,** for quarry faces and outcrops: free-standing voxel rock, buried at the foot
  with rubble round it. Not blended into Terrain3D cliffs.
- **Don't** use voxels to fix "choppy heightmap" in the open land. The seam shows the difference
  more, not less. That's a terrain-detail question (finer spacing, sculpting: plans/terrain-detail.md),
  or the full-voxel pivot.
- **Changes before committing to it:**
  1. Prototype one mine level end to end, before touching the ore walls: SDF from `MineLayout`,
     ore in an indices channel, floating chunks falling, a `VoxelStream` save. That's the real
     test of whether the ore walls' feel survives.
  2. Keep the ore walls for the quarry's terraces until the mine level feels at least as good.
  3. Decide alongside the full-voxel plan. If that goes ahead, it makes this one moot.
