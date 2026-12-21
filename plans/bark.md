# Trees: realistic bark and round trunks

Follows plans/trees.md (the leaves). Asked 2026-12-21.

## Pick
Page "Tree bark pick" (https://claude.ai/artifact/2cZKJNC5j1cPxP6oEnEnKd): A as it was, B new bark on
the same trunks, C new bark on rounder trunks. Picked: **C for all four**.

## As built
- `tools/bark_real.py`: a tileable 1 x 2 m tile a species, grown from noise (no photos). `--pack` stacks
  them into `art/textures/bark_albedo.jpg` and `bark_normal.jpg` (4 slices: starter, oak, pine, birch),
  shader globals like the leaves.
- Bark faces are marked in the mesh's ordinary UVs, out past the palette: u = 2.5 + 8 * slice + tiles
  round, v = tiles up (`make_models.py` `bark_uv`). TrunkCarve copies UVs, so whole bark stays put
  while the notch is cut, on the stump and on the log.
- `shaders/node_surface.gdshaderinc` draws them, with a normal map that needs no tangents
  (`bark_bump`). A birch's foot goes over to dark cracked bark (`birch_foot`).
- `make_models.py` `round_trunk`: 26 columns through the old trunk's 10-12, same rings for the axe, a
  flare that eases into the ground, thicker roots. The crowns draw the same random numbers as before, so
  crowns and limbs are where they were.
- At axe height the trunks stand square on their axis and nearly round. The old ones bulged, so a tree
  could take far more swings from one side than another (a birch variant: 15 to 22); now it is
  within one swing from every side on all 36 models. `test_vcut` checks the four main ones, and
  counts one-sided cutting from 8 sides rather than one (main's birch tied or won from most).
- The background trees' trunks and the regrowing stumps wear it too.
- `TrunkCarve._build` only works out the triangles the axe has touched: about 2.2-2.5 ms a hit (2.7-3.3 before
  on the old trunks; 5.2-7.8 on the round ones without this). `tools/bench_carve.gd` times it.
- The logs they drop (`cut_log`): round, their tree's bark shrunk to go once round, ringed sawn ends.
  Birch logs use slice 4 (birch without the dark foot, or a log on the ground is all foot).
- `bark_color` (flakes and chips) matches the new bark.
- Check without the game: `blender -b -P tools/blender/render_bark.py -- models TEX_DIR OUT built`.
- Test: `tools/test_bark.gd`.

- The oak's and starter's trunk tops round over where the limbs leave them (`shoulder`).

## In the game (2026-12-21)
`tools/bark_shots.gd` takes the pictures (docs/images/bark/) and measures the Pinewood. Four spots,
1920x1080, main against this, two runs each: about 0.5 ms a frame dearer (0.4-0.6; 15.0-16.5 -> 15.3-17.0 ms,
61-68 -> 59-65 fps), 2-11% more triangles in view.

## Open
- Not played yet.
- The dropped logs are checked in Blender and by test_bark, not seen in the game yet (`bark_shots.gd -- --logs`).
- From below, a faint line still shows where the oak's trunk ends and its limbs begin.
