# Canyon look: photo rock, real veins, minerals

Branch `canyon-look` (worktree `../project-serotonin-canyon`, off main b5a550b, v0.44). The canyon was
the last part of the world still drawn in code after plans/world-refine.md: striped clay walls, flat
green floor, box-shaped veins, soft crystals. Same direction as the rest: realistic, sharp, CC0 photos.

## Glare on High (done)

Leaves whose normal had cancelled to nothing went infinite under global illumination (High only), and
the bloom smeared each pixel into a white ball. `node_surface.gdshaderinc` faces them at the camera.
`tools/glare_probe.gd` + `glare_compare.py`: a fixed sprint with effects on and off, subtracted.

## Canyon

- `tools/make_canyon_photo.py` packs Poly Haven photos into `canyon_albedo` / `canyon_normal`
  (sources: E:/Godot/downloads/canyon-pick). `voxel_hill.gdshader` projects them from three sides.
- Sandstone, one of three (`look`, `--canyon-look=N` while picking): 0 cliff_side (red layered),
  1 marble_cliff_03 (golden slabs), 2 worn_rock_natural_01 under painted bands.
- Limestone rock_boulder_dry, granite marble_cliff_05, vein host dark_rock, floor and ledges
  rocky_trail with patches of the terrain's grass.
- Veins: angular grains along the beds; marked seams dip, swell and pinch (`_lay_seams`).
- Minerals: `ore_crystals.gd` shapes, `ore_crystal.gdshader`.

## Left

- The pick. Then drop the unused sandstone slices, `look`, the `--canyon-look` flags and the old pick
  tools (voxel_hill_sand.gd, voxel_hill_rock.gd).
- The rest of the ore: rock nodes and ore walls (`node_rock`, `node_wall`), the ore and crystal items.
- Real grass and stones scattered on the canyon floor.
