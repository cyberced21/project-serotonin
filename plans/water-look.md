# Water look: smooth and connected

Branch `claude/water-look-2fa2cb` (worktree, cut from `frostveil`). The user's complaint after playing Frostveil:
rivers, ponds and waterfalls look "very disparate" and "disjointed"; they want them "smooth and
connected", one continuous body of water from Snowcup Tarn over the falls, through the pool, down
the cascades to the clearing pond.

Before shots: `docs/images/water_look/before/` (tools/water_look_shots.gd, --out=before).

## What was wrong (from the before shots)

1. Shallow water has almost no colour of its own: the bright, sharp grass of the bed shows straight
   through (the tarn, the river, the pool's shelf read as grass under glass), then the pool turns
   deep blue in a hard ring (a crater).
2. The shore foam is a crisp white 1-pixel line all round every bank: rivers read as outlined
   strips, zigzagging along the terrain's 1 m grid.
3. Each body looks different: Veilwater milky grey, the pool blue, the tarn clear green, the
   cascades glassy; the ponds have waves, the rivers barely any, only rivers have flow streaks.
4. Where a river meets a pond the two surfaces overlap with different waves and flow: a seam.
5. The cascades are stacked flat glass slabs with straight edges, a gap at every lip, a separate
   flat sheet hanging in it, and a flat white foam disc where it lands.
6. The big falls doesn't join the water: the tarn's surface just stops short of the lip, and the
   sheet is its own colour.

## Agreed direction (2026-12-04)

- **Tinted & soft**: even 20 cm of water has a teal-green tint, the bed under it blurred and darkened;
  the colour deepens smoothly with depth (no crater ring). Still clear enough to spot fish.
- **Cascades are one continuous ribbon**: the river's own surface bends down each step as a steep run
  of white churning water (whiter where steeper). No separate sheets or gaps; spray and sound kept.
  The 12 m falls keeps its sheet (the Hollow is behind it).
- **Soft shore**: the water fades out over its last few cm, with only a faint, broken foam that comes
  and goes; the lake keeps its lapping wash.
- **Churn where water lands**: the water's own surface foams, ripples and bubbles round each landing,
  fading with distance (replaces the foam disc). The falls' sheet takes the water's colours; the
  tarn's surface speeds up and whitens into the lip.

## Phases

1. **One look** (shaders/water.gdshader): shallow tint, the bed blurred and darkened with depth, a
   smooth depth ramp, soft shore fade, faint broken foam.
2. **Seamless joins**: a river's ribbon carries its waves and flow per vertex, easing into the water
   it runs into (same waves, no flow) so the overlap is invisible.
3. **Continuous cascades**: Creek/River build the lip and a curtain down each small drop in the ribbon
   itself (rapids: UV.x), the shader turns it into white water; Falls skips its sheet there. The
   approach to every lip speeds up and whitens.
4. **Churn**: Falls registers its landing (global shader params `churn_0..7`), the water shader
   foams and ripples round it; the foam disc goes. The falls sheet takes the water's colours.
5. **Check**: water tests, after shots from the same spots, frame time at the pool.
