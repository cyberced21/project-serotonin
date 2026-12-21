# Lighting 2: crisp days, lit forest, golden hours, moonlit nights, real bounce light

Branch `lighting-2` off main 680e6c8 (v0.36), 2026-12-20. Follows plans/lighting.md (v0.33: AgX,
calmer greens, mist + shafts, SDFGI off).

## What the user asked for (grilled 2026-12-20)

- **Mood: crisp natural.** Clear, true colours, clean shadows, cooler air. Not golden-hazy.
- **Too flat / dull**, fixed four ways: contact shade (AO: soft darkening where things meet),
  clearer distance haze (far hills fade cool blue-grey), stronger sun against cooler shade, and
  a subtle bloom (soft glow round the sun, water glints, lamps), kept restrained.
- **Forest too dark**: near-black under tree crowns at noon.
- **Dusk and night**: richer golden hour, moonlit blue nights, warmer lamp pools, stars.
- **Real global illumination** (GI: light bouncing off surfaces): make SDFGI work under trees
  and decide whether High turns it on.
- No game windows until the user says so (they're playing): build everything first, shots last.

## Phases (one commit each)

1. **Crisp day.** Sun a touch stronger and whiter at noon; shade cooler (the grade's darks lean
   blue, ambient slightly lower outside the forest); contact shade: stronger, tighter SSAO
   (+ a little on direct light) and a darker "foot" where trees and rocks meet the ground;
   subtle bloom: a lower threshold with a small intensity, so only the sun, glints and lamps glow.
2. **Distance haze.** Haze starts nearer and is cooler: the valley's far side and the hills
   behind go blue-grey (aerial perspective), the near ground stays clear.
3. **Forest light.** Leaves let more light through (foliage translucency), sunlit flecks under
   the crown; the pinewood's ambient and shade tint lifted so noon under the crown reads as
   green shade, not black. Pinewood mist kept but its darkening eased.
4. **Golden hour.** The sun lingers low longer (twilight wider on the day side, low sun stronger
   and warmer), golden light with long shadows; orange-pink sky and clouds, sunset less pink.
5. **Night.** Moonlit blue: a brighter moon with a soft halo, blue ambient, readable paths;
   a darker clearer sky with more stars (brightness varied, a faint band of the galaxy);
   lamps, lanterns and windows warmer and reaching further (warm pools against the blue).
6. **Real GI.** Leaves, grass and small scatter out of the SDF (the voxel picture of the world
   SDFGI bounces light in): `gi_mode` disabled on them, so crowns stop blacking out the ground.
   Tune SDFGI energy against the lowered sky ambient. Decide (by fps, once shots can run)
   whether High turns it on.
7. **Shots + tune + finish** (needs the user's go for game windows): before/after shots
   (tools/lighting_shots.gd, `--out=v036` / `--out=lighting2`, `--gi`), a pick page where
   numbers are a judgement call, fps, tests (sky_look, day, lamps, frostveil, mine + touched).

## What changed (phases 1-6, built 2026-12-20, unseen)

All numbers live in `SkyLook` (data/sky_look.tres holds only defaults, so the defaults in
scripts/sky_look.gd are the look) and show in the debug menu's Sky tab.

1. Sun at noon 1.1 -> 1.25, whiter (1, 0.97, 0.92); day ambient 0.8 -> 0.72; the grade's darks
   cool (0.95, 0.99, 1.06), brights faintly warm; contrast 0.25 -> 0.3. SSAO tighter and stronger
   (radius 1.4 -> 1.0, intensity 2.2 -> 2.8, power 1.8, detail 0.9, light affect 0.15 -> 0.3).
   Bloom: threshold 1.2 -> 1.0, intensity 0.45 -> 0.35, the wash over everything (glow_bloom) off;
   the sun's disc 1.6 -> 2.4 so it's what blooms. (The trees' damp foot was already there.)
2. Haze from 60 m (was 140) to 520 m (was 650), curve 1.5, 0.62 at most, aerial 0.75; the day
   horizon a touch bluer.
3. Leaf translucency 0.35 -> 0.6; the Pinewood's ambient 0.95 -> 1.2 and its shade tint greener
   and lighter (0.95, 1.03, 0.98).
4. `golden_linger` 1.3: the sun's arc is sin^1.3, low longer, noon as high; its light keeps the
   twilight gold till `golden_height` 0.65 of noon (was half). Twilight's day side 0.12 -> 0.17,
   low sun 0.85 -> 1.0; sunset golden-orange (light 1, 0.68, 0.44; horizon 1, 0.6, 0.46).
5. Night sky darker (top 0.025, 0.04, 0.11); moon 0.26 -> 0.38, bluer, with a wide soft glow
   (`moon_glow`); stars 0.004 -> 0.009 with varied brightness and warm/blue tints, a finer field
   of faint ones (`faint_stars`) and a faint galaxy band (`milky_way`); night ambient 0.3 -> 0.34.
   Lamps: `lamp_color` (1, 0.64, 0.34), `lamp_energy` x1.35 (every flickering lamp, through
   `DayNightSky.lamp_energy`), `lamp_reach` x1.25 on the range.
6. `GraphicsSettings.skip_gi`: anything drawn with the foliage, sway or grass shaders gets
   `gi_mode` disabled as it enters the tree, so SDFGI's picture of the world has no crowns in it.
   (Trunks of individual trees go too: they share the crown's mesh.) Still off in every preset.

## Phase 7: shots and tuning (2026-12-20)

Shots in docs/images/lighting/: `v036` (main), `lighting2`, `lighting2_gi` (12 valley views,
1280x720, High). tools/lighting_shots.gd takes `--look=`, `--gs=`, `--mood=` overrides and prints
the biome, ambient and mist at each view.

What the first shots taught:
- The Pinewood barely answered its ambient: x4 ambient mostly brightened the mist. Under a crown
  the shade is set by the crowns' own dark undersides and the grade, so the fix is the grade: the
  Pinewood's `shadow_tint` (1.4, 1.55, 1.4) lifts its darks. Plus the sky's lower half (which
  lights everything facing down) is a mossy bounce by day (`ground_light`, `ground_bounce`).
- Contact shade at radius 1.0 / intensity 2.8 blacked out whole crowns: now 0.6 / 2.0, power 1.4,
  light affect 0.1.
- Golden hour needed more: low sun 1.15, sunset light (1, 0.62, 0.34), grades warmer.
- The galaxy at 0.09 didn't show: 0.22.

Frame rate (vsync off, High): green 88 (main) -> 115 -> 101 with GI; Pinewood 83 -> 89 -> 80 with GI.

Pick page: https://claude.ai/artifact/8UysyRBF7mKBbasmDSs9CG (look, GI on High or not, forest shade).

## Picks (2026-12-20)

Keep Lighting 2 as it is; **GI on in High** (Medium and Low off); the Pinewood's shade as is.
A saved named preset now loads that preset's current values (so High players get GI); only
Custom keeps per-setting values.

## Open
- The lake-sunrise view is blocked by a building; move it if it's kept.
