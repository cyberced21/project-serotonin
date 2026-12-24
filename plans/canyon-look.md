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
- Sandstone marble_cliff_03, golden slabs: the user's pick of three, 2026-12-23.
- Limestone rock_boulder_dry, granite marble_cliff_05, vein host dark_rock, floor and ledges
  rocky_trail with patches of the terrain's grass.
- Veins: angular grains along the beds; marked seams dip, swell and pinch (`_lay_seams`).
- Minerals: `ore_crystals.gd` shapes, `ore_crystal.gdshader`.

- The rim's boulders wear the same rock (one of the models had no material and stood out white).
- `CanyonFloor`: the valley's grass where the floor is painted green, loose stones where it's bare,
  laid square by square round you; a bite takes what stood on it.

## Ore rocks, ore walls, drops

- `node_surface.gdshaderinc` (ROCK): the palette still picks the stone's colour, the surface is the
  canyon's granite photo, projected in the mesh's own space. The per-face shades are evened out.
- `ore_look.gdshaderinc`: the mineral grains, shared by the canyon's veins, ore rocks and ore walls.
- Crystal is pale blue everywhere (the rock and the walls had it violet).
- `pickup.gd`: ore drops are chunks of the mineral, from rocks as from veins.
- `tools/ore_rock_shots.gd`: every rock, a wall and the drops, in the Playground.

## Left

- A hands-on look. The satchel's engraved icons are as they were.
