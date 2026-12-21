# World refine: realistic ground, roads, grass, plants and props

Branch `refine` (worktree `../project-serotonin-refine`, off main e86ba0d). Picked 2026-12-21 on
https://claude.ai/artifact/5EvAkPCi4HWECmcAdSvQ6g. The direction is **realistic and sharp**: the
128 px, nearest-filtered, code-drawn textures of plans/graphics.md give way to CC0 photo-scanned
materials (Poly Haven), with the palette still tinting growing ground. It follows the realistic
trees (plans/tree-leaves... `trees` branch).

## Picks

| Slot | Pick (Poly Haven id) |
|---|---|
| Cobbled road (level 2) | cobblestone_floor_01, worn grey cobbles |
| Cobbled road edge | modelled kerb stones |
| Packed earth road (level 1) | park_dirt, mid-brown trodden earth (timber boards on stakes) |
| Gravel road (as laid) | gravel_floor_02, pale grey fine gravel |
| Dirt paths, lanes, field tracks | grass_path_3, stony footpath |
| Grass blades | tall meadow: long thin blades, straw tips, clover and wildflowers |
| Ground under grass | leafy_grass |
| Forest floor | forest_leaves_02 |
| Bare dirt | brown_mud_dry |
| Rock | rock_face |
| Sand | coast_sand_01 |
| Snow | snow_02 |
| Field (crops) | farm_soil (not on the page: the only crop-soil pick) |
| Small plants | fern_02, weed_plant_02, nettle_plant, dandelion_01, shrub_01, shrub_04, grass_bermuda_01, grass_medium_01, grass_medium_02, celandine_01, moss_01 |
| Village props | **remodel ours** with real wood, stone and iron textures (keeps the houses' kit look together) |

The page mislabelled two road cards; the user confirmed the pictures (pale gravel, brown packed earth).

## Phases (one commit each)

1. **Photo ground.** `tools/make_ground_photo.py` packs the 11 picks (1k) into
   `art/textures/ground_albedo.png` (RGB + height) and `ground_normal.png`, imported as
   Texture2DArrays (globals `ground_albedo`, `ground_normal`). `terrain.gdshader` samples them,
   linear-filtered, at a per-slice size in metres; the gravel road gets its own slice (10). Growing
   ground (grass, forest, field) is tinted toward the palette relative to each slice's mean
   (`photo_tint`); roads, rock, sand and snow keep the photo's colour. Height blending, triplanar
   rock, hue patches and the coarse anti-tiling layer stay. `ground.png` stays for the voxel rock.
   Bench old vs new GPU time (memory note: keep plain `texture()` reads).
2. **Road edging.** Kerb stones (dressed granite, sunk, uneven) and timber boards on stakes as
   real meshes with PBR textures (`tools/blender/make_road_edging.py` → `models/road/`), replacing
   `road_look.gd`'s `EDGING` boxes, still MultiMesh.
3. **Tall meadow grass.** `grass_field.gd` clumps: more, thinner, longer blades, straw tips, a dark
   base; clover and small wildflowers mixed in; near/far density so the cost stays near today's.
4. **Plants.** The picked scans made game-ready: light ones decimated; the heavy grasses,
   celandine, shrub_01 and moss baked to alpha cards. Scattered by `SceneryScatter` layers beside
   (or instead of) the code-made tufts, ferns and bushes.
5. **Props remodel.** `tools/blender/make_village.py` props (barrel, bench, crates, lamp posts,
   signpost, well, planter, market stall, noticeboard, carts, fountain…) get bevels, planks and UVs,
   with Poly Haven wood, stone and iron materials, in place of flat palette colours.
6. **Check.** Touched tests, the GPU bench, before/after shots (windowed: ask first).

## Status (2026-12-21)

Phases 1-5 built and committed on `refine`, each checked in game shots (docs/images/refine/before,
after: `tools/refine_shots.gd`), not played. What changed from the plan as it went:

- **Ground:** the slices' borders now blend by the photos' heights (`blend_height`, `blend_depth`)
  with wandering cell edges (`cell_wander`), and the old code-drawn `ground_tex` no longer jitters
  the borders (its nearest-filtered texels drew blocky green squares into dirt). The terrain shader
  doesn't read `ground_tex` any more; the voxel rock still does.
- **Field soil** keeps the photo's colour (the palette's gold tinted it orange).
- **Plants:** Poly Haven's 1k glTF scans are already game LODs (hundreds to a few thousand
  triangles a plant), so no cards were needed: each scan's plants were split into variants
  (`models/plants/<id>_<v>.glb`, 19 of them), the shrub rows cut into single shrubs, the lawn grass
  and moss pieces gathered into tufts. SceneryScatter swaps them in for the old code-made plants
  (`PHOTO_SWAP`) without touching the map layouts; they're scaled up 1.3-3.6x so they show over the
  tall grass.
- **Props:** remodelled in place by `make_village.photo_finish` at export: bevels, and wood
  (light: wood.4-7, dark: wood.1-3) and stone swatches on photo materials. A vertex-colour tone per
  part was tried and dropped (it didn't reach Godot reliably).
- Frame time (noisy, the machine's other load varies): green ~13 ms / Pinewood ~15-16 ms after,
  vs 16 / 23 ms in the before run; no clear cost either way.

## Open

- Play it: grass density/height, plant sizes, prop wood tones, road edging spacing, all by eye.
- The photo textures tile at 2-3 m; watch for repetition from afar on big flat roads.
- Buildings are still the painted Quaternius kit, now beside realistic ground and props.
- `ground_tex` / tools/make_textures.py ground slices are only used by the voxel rock now.

## Notes

- Sources (all CC0, polyhaven.com) are not in the repo; the tool's docstring says where to get them.
- Open: buildings stay the Quaternius kit; if the ground now makes them look painted, that's a later pass.
