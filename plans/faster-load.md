# A shorter way into the world

Branch `faster-load` (2026-12-24, off main b011345 = v0.46). From Continue to standing in the valley took
34 s in a window, 26 s of it one freeze. Now 23 s, and the bar moves nearly all the way (longest pause 1.3 s).

## What it was
- **Meshes read back from the graphics card**, 17,500 times, about a third of a millisecond each (headless hides
  most of this: always measure in a window too). Now each model is read once and shared (`scripts/mesh_reads.gd`);
  the ore walls read a layer when it's first wanted, and their first two layers are baked
  (`models/walls/*.baked.res`, `tools/bake_walls.gd`, checked by `tools/test_mesh_reads.gd`: bake again after
  changing the panels).
- **Plants** (`SceneryScatter`, 3 s): behind the loading screen they share 40 ms of each frame.
- **Canyon crystals** on a new world (3 s): each voxel looked at once, not every step along the seam; a seam a frame.
- **The first drawing** (4 s, shaders): the 3D view is off until the end, so they're made in the background meanwhile.
- **The rest of the set-up** (about 12 s) still runs in one go: the loading screen draws itself from inside it
  (`LoadingScreen._on_added`), with input off.

## Tools
- `tools/load_profile.gd`: which script the time goes to (`--spread`: as behind the loading screen).
- `tools/world_print.gd`: a fingerprint of the finished world, to show it's built the same. Plants and crystals
  came out identical.

## Left
What's in the 12 s: rocks and trees 1.8, props 1.6, the village's fixtures 1.4, ore walls 1.3, buildings 0.6,
canyon 0.7, then forest, weeds, cliffs and creeks 2.5.
