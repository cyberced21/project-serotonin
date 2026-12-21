# Trees: realistic leaves

Asked 2026-12-20: refine the tree models, especially the leaves.

## What was wrong
- The leaf texture was 128 px, posterized and nearest-filtered: jagged pixel steps on every leaf.
- Each clump had a big dark icosphere core that showed as flat slabs from below.
- Many cards faced sideways to the camera and smeared into streaks.
- The pine's trunk ended above its top cone and poked out.

## Picks
- Round 1 (tidy, painted, sprays, plus new pine needles): all turned down as "too cartoony and painted". The birch was "really ugly".
- Round 2, picked: **realistic**.

## As built
- `tools/leaf_real.py` → `art/textures/leaves.png`: 512 px RGB cards in 4 slices (starter/bush twig, pine shoot, oak twig, hanging birch twig). The leaves are veined and serrated, each leaf has its own shade and hue, and each casts a soft shadow on the leaves behind it. The import has 4 vertical slices.
- `shaders/node_surface.gdshaderinc`: cards use `leaf.rgb` (not `.r`), with linear mipmapped filtering.
- `tools/blender/make_models.py`:
  - `leafy()` spreads cards through the clump's depth, with each twig pointing outward from a smaller core (0.5) and more cards underneath.
  - Pine shoots point out from the trunk.
  - The `CARD_*` constants name the slices.
  - `hanging_leaves()` gives the weeping birch (choppable and background) thin dark branches (`BIRCH_TWIGS`) and darker greens.
  - Twigs use cheap tubes (`limbs(sides=, segments=)`).
- Leaf-card coverage, the real cost, is about 1.3–1.5× before. The first build was 2.3–4× and cost 9 ms a frame in the Pinewood, so the cards were thinned: broadleaf density 6.5, pine 4.2 (cards 0.88 m) on a bigger solid core (0.7), background pine 3.0, bushes 6.0, and 3–5 birch cards per twig.
- Preview without the game: `blender -b -P tools/blender/render_trees.py -- models art/palette.png art/textures/leaves.png OUT 4`.

## In the game (2026-12-21)
- Shots are in docs/images/trees/before and docs/images/trees/after, from `tools/lighting_shots.gd --out=...` at 1920×1080. They were moved there afterwards.
- Frame time: the green is unchanged (about 10.5 ms). The Pinewood's densest spot is about 2 ms dearer (12.5 → 14.5 ms, 80 → 69 fps). Runs vary by about 1 ms. Turning off anisotropic filtering made no difference, so it stays on.

## Open
- Trunks and bark are still the old smooth style.
