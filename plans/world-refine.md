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

## Notes

- Sources (all CC0, polyhaven.com) are not in the repo; the tool's docstring says where to get them.
- Open: buildings stay the Quaternius kit; if the ground now makes them look painted, that's a later pass.
