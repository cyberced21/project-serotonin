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
- Triangles are about 1.5× before (oak 3.5k → 5.2k, background pine 570 → 1170, background birch 310 → 960).
- Preview without the game: `blender -b -P tools/blender/render_trees.py -- models art/palette.png art/textures/leaves.png OUT 4`.

## Open
- In-game shots and an fps check in the Pinewood (alpha overdraw is the likely cost).
- Trunks and bark are still the old smooth style.
