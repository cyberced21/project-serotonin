# Motion and atmosphere

Step 6 of [fundamentals.md](fundamentals.md): the valley should feel alive while you stand still.
Branch `motion` (off main after v0.32), started 2026-12-19.

## What's there already

- **Wind:** one fixed breeze (`wind_direction`, `wind_strength` shader globals in project.godot).
  Grass sways and bends from the player (grass.gdshader); tree cards flutter and crowns lean a
  little (node_surface.gdshaderinc, `flutter` 0.05, `crown_sway` 0.012). It never changes.
- **Fireflies** at night, in clusters by water and the edges of trees and crops (Fireflies,
  NatureSpots).
- **Water:** rings, a wake, splashes and drips for you and the dog (Wake), footstep rings, waves
  (Waves).
- **Chimney smoke** (v0.31: a thin tall wisp) and lit windows.
- **Lighting**, on its own branch `lighting` (2026-12-16), unmerged and unplayed: AgX tone curve,
  deeper shade, calmer greens, thicker mist and stronger sun shafts, optional global illumination
  ([lighting.md](lighting.md)).

## Picked (2026-12-19)

| Question | Choice |
|---|---|
| Wind | **Living wind.** Gusts you can see rolling across the grass and through the trees every so often, with a soft swell in the wind sound. Calm mornings, breezier afternoons, still nights. |
| In the air | **Falling leaves** (under trees and along the Pinewood's edge, more in a gust), **pollen and seed fluff** (over the meadows and fields in the sun), **snow flurries** up Frostpeak (near the snowline and at the tarn). Not orchard petals. |
| Water | **Spray and mist at the falls**, **flecks down the river** (foam and the odd leaf, showing the current). Not the rain-like rises. |
| Lighting | **Fold the lighting branch into step 6:** brought up to date with main, checked in game shots, and the rest built on it. |

Every look (leaves, pollen, snow, spray, flecks, and how strong a gust is) goes on a pick page
before it's settled ([pick on a page]: candidates from in-game shots). In-game shots open a game
window on the second screen: asked for each time.

## Phases

1. **Lighting in.** Merge `lighting` into `motion` (main's v0.27-v0.32 since it branched), resolve,
   run the tests it touched (sky_look, day, frostveil) and the suite. Shots before/after on the
   valley (it was tuned on Hearthvale).
2. **Living wind.** A `Wind` autoload drives the shader globals: a strength that follows the day
   (calm at dawn, breezy afternoon, still at night) and a direction that wanders a little; gusts
   now and then, a front sweeping across the valley along the wind (a `wind_gust` global: where the
   front is and how strong), which the grass and tree shaders add on top (grass flattening, crowns
   leaning, cards fluttering harder as it passes). The wind sound swells as a gust reaches you.
   Other things read `Wind` (leaves, pollen, smoke lean, flecks).
3. **Falling leaves.** Near you only: a few trees within ~30 m shed a leaf now and then, more in a
   gust, drifting down on the wind and settling for a while on the ground. Pinewood edge too.
4. **Pollen and seed fluff.** By day over meadow and crop ground near you: slow glinting specks and
   a few dandelion seeds, riding the wind, thicker on still sunny afternoons.
5. **Snow flurries.** Above the snowline on Frostpeak and round the tarn: a few flakes blowing on
   the wind, more in gusts.
6. **Falls spray and mist.** A cloud of drifting spray and low mist at the foot of the falls (and
   the Frostveil set's other drops), wetting the air near the pool.
7. **Flecks down the river.** Foam flecks and the odd leaf riding the river's current (and the
   creek and Veilwater), near you only, so you see which way and how fast it flows.
8. **The pick page.** Each of 2-7 in two or three looks behind switches (`-- --leaves=a|b` and so
   on), shot in game; you pick; the picks become the defaults and the switches go.
9. **Finish.** Frame rate with everything on (valley_shots' timing), tests for each (counts near
   you, nothing far away, wind globals moving), the suite, the plan as built.

## How it's built

- Everything near the player only (a radius round you, emitters pooled and moved), so it costs the
  same wherever you are. GPU particles where they can be; one MultiMesh where a lot of small things
  share a shader (pollen, as the fireflies do).
- One wind for all: `Wind.at(p)` gives the wind (direction and strength, gust included) at a point,
  read by every drifting thing and pushed into the shader globals each frame.
- Phases are built one after another and committed each; the pick page (8) stops for your choice.

[pick on a page]: one artifact page with the candidates, the user picks before anything's settled.

## As built (2026-12-19)

1. **Lighting in** (bbba4d1): the lighting branch merged clean onto v0.32.
2. **Living wind** (299fd5c): the `Wind` autoload. Strength by the hour (0.3 at night, 0.45 at
   dawn, 1.05 mid-afternoon) with a slow drift; a gust every 18-40 s, a front 22 m wide crossing the
   valley at 14 m/s (the `wind_gust` shader global): the grass lies down in it, crowns lean and
   leaves thrash; the wind sound (wind_grass) swells as it reaches you. The direction stays fixed
   (the water's waves depend on it). `Wind.at(p)` for everything drifting.
3. **Falling leaves** (`Airborne`): from the crowns of the broadleaf trees within 24 m (choppable
   ones and the stands', never pines), an autumn mix, sinking and drifting downwind, more while a
   gust passes (a second emitter: CPUParticles3D can't change its count on the fly).
4. **Seed fluff** (`Airborne`): by day (8:00-19:30) over open grass, meadow and crops near you.
5. **Snow flurries** (`Airborne`): a few soft flakes above 30 m on the peak and round the tarn,
   blowing hard on the wind, more in a gust.
6. **Falls spray** (Falls): the spray leans with the wind, and every tall fall carries a veil of big
   soft spray puffs off downwind.
7. **River flecks** (`Flecks`): 22 foam flecks and 6 leaves riding the rivers near you at the
   current's pace, started again upstream of you once past.
8. **Picks** (motion page, https://claude.ai/artifact/RQenBJsRkGfh99kU4G758Q, from in-game clips:
   valley_shots `--frames=N`): leaves B (autumn mix), pollen C (fluff only), snow A (a few soft
   flakes), spray B (the drifting veil), flecks B (foam and leaves). Stills can't show this: the
   page used two-second clips.
9. **Frame rate** (valley_shots, 1080p, GTX 1080 Ti, six spots, 5 s each): step 6 within the
   noise. Main twice: 113-177 fps and 98-151 fps on average; step 6: 110-174 fps. The slowest 1%
   moves as much between two runs of main (12-17 ms) as between main and step 6.

Tests: tools/test_wind.gd (the day curve, a gust sweeping over you), tools/test_airborne.gd (on the
valley: leaves by a grove and not in the canyon, fluff by day on grass and not at night, snow round
the tarn and not on the green, the tall fall's spray on the wind, flecks downstream). Suite 58/58.

Open: unplayed by hand; the wind sound is the shepherd's-hill recording, unpicked by ear.
