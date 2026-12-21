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

## Open

(filled in as phases land)
