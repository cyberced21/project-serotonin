# Lighting pass

Branch `lighting` (off main), 2026-12-16. The game looked too bright and flat: neon grass, weak
shade, little sense of air. Shots from fixed spots and times: `tools/lighting_shots.gd`
(`--out=before|after`, `--gi` for global illumination on), in `docs/images/lighting/`.

## What changed

1. **Tone** (`SkyLook` Exposure group, `ColorGrade`):
   - AgX tone curve instead of ACES (`tonemapper`, `white` for the older curves).
   - Deeper shade: day ambient 1.15 -> 0.8, shadows full strength, sun 0.82 -> 1.1 at noon.
   - The grade calms greens (`green_calm` 0.4 saturation off, `green_warm` 0.5 toward olive) and
     adds a gentle S-curve (`contrast` 0.25). All three live in the debug menu's Sky tab.
   - `saturation`: a global multiplier on each biome's.
2. **Air**: mist 0.003 -> 0.007, sun shafts x2, a separate `mist_cap` (3) so the pinewood's mist
   (2.4) can go thicker than the fog cap; pinewood ambient 0.75 -> 0.95 so the thicker air doesn't
   turn it black. Volumetric fog reaches 64 m (was 96: finer near shafts), anisotropy 0.7.
3. **Global illumination** (SDFGI) as a graphics setting, `gi`, off in every preset: bounced light
   is lovely in the village but under a tree crown it goes black (it treats leaves as solid).
   Labelled experimental.

## Results

- Frame time (1280x720, High): village 64-74 -> 82 fps, forest 73-77 -> 85 fps (noise: no cost).
- Tests: sky_look, day, frostveil, mine pass.

## Open

- Unplayed; tune by eye in the Sky tab (green calm, contrast, mist, shafts).
- The forest under a crown is still very dark at noon; foliage undersides want a little
  translucency (light through the leaves) in the tree shader.
- Distant terrain on the valley shot still reads bright green: the terrain's own colours.
