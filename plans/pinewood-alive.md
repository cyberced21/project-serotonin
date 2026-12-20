# The Pinewood, alive

The wooded ridge down the valley's east side should feel like a real forest: denser as you go in,
alive on the ground and in the trees, with a secret oasis at its heart. Branch `pinewood` (off main
after v0.33), planned 2026-12-19. (It brings part of step 8, wildlife, forward for the forest.)

## What's there now

- **The stand:** 650 trees about 3.5 m apart over the ridge (`forest` patch in
  tools/valley/make_layout.py: a ForestStand, copies in a MultiMesh until you come within 14 m),
  mostly pines with a fringe of birch: about one tree per 60 m², so you see far through it.
- **The haven** (scripts/haven.gd, `Places/Haven`): a hidden glade with a spring-fed pool, a mossy
  ruin, old trees, a log to sit on and a pressed-flower trophy the first time. In the valley it sits
  on the ridge's flank at (244, 196), 20 m in from the lane, reached by a switchback; the lookout
  path climbs on from it.
- **Ground:** the forest floor texture only. Scenery models exist (fern, bushes, mushrooms,
  wildflowers, grass tufts) but the stand's floor is bare.
- **Life:** deer, birds, butterflies, frogs, dragonflies and farm animals elsewhere (Animal,
  Critters); none that live in the wood; no snakes, squirrels or owls.

## Picked (2026-12-19)

| Question | Choice |
|---|---|
| Density | **Thicker toward the heart:** open at the edges you walk in from, dense deeper in (about 2.5x the trees overall), with a few sunlit clearings. |
| The oasis | **Moved to the forest's heart**, no path to it: you find it by following a little stream (or its sound) through the trees. |
| In the oasis | Its pool, mossy ruin, old trees and log, plus **a trickling spring** down mossy rocks, **wildflowers and butterflies** by day, **glowing mushrooms and fireflies** at night, and **one great old tree** at its centre. |
| Alive | **Ground foliage** (ferns, moss, fallen logs and stumps, mushrooms, undergrowth, flowers in sunlit gaps), **snakes** (harmless, sliding through the undergrowth, slipping away when you come close), **squirrels and birds** (up the trunks and across the ground, birds flitting, a woodpecker's knock), **night creatures** (owls calling and gliding by, a fox trotting past at dusk). |

Looks (the great tree, the snake, the squirrel, how thick the foliage is) and sounds (the spring's
trickle, the woodpecker, the owl, a rustle in the undergrowth) go on pick pages first: sounds from
CC0 packs, picked by ear. In-game shots and clips open a game window: asked for each time.

## Phases

1. **Density toward the heart.** The stand's spacing eases from ~3.5 m at its edges to ~2 m at its
   heart (a density falloff from a heart point, in the patch), with three or four clearings kept
   open; about 1,600 trees. Frame rate checked against v0.33 before going on.
2. **The oasis at the heart.** The haven moves to the forest's heart on the ridge (flattened for its
   pool); the switchback to the old spot goes, and the lookout path starts from the lane instead. A
   little brook runs from the oasis's spring down through the trees toward the river, the way in.
3. **The oasis dressed.** The trickling spring (mossy rocks, a thin fall, its sound), a carpet of
   wildflowers with butterflies by day, glowing mushrooms and fireflies after dark, and the great
   old tree at its centre.
4. **Ground foliage.** The forest floor carpeted near you: ferns and undergrowth thickest in the
   dense parts, moss and needles, fallen logs and stumps, mushroom rings, flowers in the clearings.
   Drawn near you only (MultiMesh rings, as the grass is).
5. **Snakes.** A few snakes in the undergrowth near you, sliding in an S along the ground, now and
   then crossing your way; they slip off into the ferns when you come close. Harmless.
6. **Squirrels and birds.** Squirrels scampering across the floor and spiralling up trunks, birds
   flitting between crowns, a woodpecker knocking now and then.
7. **Night creatures.** Owls calling from the crowns and gliding across clearings; a fox trotting
   along the forest edge at dusk.
8. **Picks.** The looks and sounds on pick pages (in-game clips for the moving ones); the picks
   become the defaults.
9. **Finish.** Frame rate in the forest and at its heart, tests (density gradient, the oasis found
   at the heart and nothing left at the old spot, each creature near you and none far), the suite,
   the plan as built.

## How it's built

- Phases one after another, committed each; picks stop for your choice.
- Everything that moves or carpets the floor is near you only, so the forest costs about the same
  wherever you are; the stand itself stays a MultiMesh until you're close.
- The haven's trophy (the pressed flower) and its save state move with it.

## As built so far (2026-12-20, phases 1-7)

- **1.** The stand's gap eases from 2.0 m at its heart (design (288, 240), reach 70 m) to 3.2 m at
  its edges; three clearings kept open; 1,460 trees (all that fit). Mean gap 2.5 m at the heart
  against 3.7 m at the edge.
- **2.** The haven is at the heart; the switchback is gone and the lookout path starts from the
  lane. The brook runs from it down the flank in seven little cascades (under 5 m each: they
  babble, no roar) to the river.
- **3.** A great old tree (the old oak, 2.6-2.9x: 27.8 m), the spring (mossy rocks and a thin fall
  into the pool), 90 wildflowers with butterflies, 12 teal glowcaps and a firefly spot.
- **4.** Not rings near you: the bake scatters a stand's `floor` layers (SceneryScatter, forest ground
  only, drawn within 60 m) over the whole wood: ferns, low undergrowth, grass tufts, mushroom
  clumps, mossy stones and fallen logs (solid), a thicker layer of ferns and round bushes about the
  heart, flowers in the clearings. About 8,000 ferns. No stumps or needle carpet (no models: picks).
- **5-7.** `ForestLife` (autoload), on while you're on forest ground: two snakes (built from
  tapering segments, an S along the head's track; they slip off within 3.5 m; tucked away at night),
  three squirrels (hopping, now and then spiralling up a trunk with a chatter), three birds flitting
  crown to crown by day, an owl at night (the bird, bigger and brown; hoots and swoops), a fox
  trotting past at dusk and dawn. **No woodpecker yet:** there's no knock sound; it waits for the
  sound picks.
- Tests: test_valley (density gradient, haven at the heart, brook, dressing, fireflies, the floor)
  and test_forest_life (each creature near you by day/night/dusk, none on the green).

Left: phase 8 (picks: great tree, snake, squirrel, fox, floor density; sounds: spring trickle,
woodpecker, undergrowth rustle), phase 9 (frame rate in the wood and at its heart: a game window).

## Picks (2026-12-20)

- Looks: all kept as built (great tree ~28 m, olive snake, dusk-brown owl, squirrel and fox).
- Floor density: not picked from shots (the grass hides the difference); tuned after a walk through.
- Sounds: spring trickle, woodpecker knock, undergrowth rustle on a listening page (four CC0
  Freesound candidates each); waiting for the picks.
- Sounds picked: A for all three (the user may change their mind later: the other candidates are
  kept in E:\Godot\downloads\pinewood_sounds; swapping is copying one file over). The spring
  trickles (audio/ambience/spring.mp3, Falls.sound); the woodpecker drums from a crown near you
  every 18-45 s by day (one burst of audio/country/woodpecker.mp3); a snake slipping off rustles
  (audio/country/rustle.mp3).

## Frame rate (2026-12-20, phase 9)

Same spots on main (d1a730c) and the branch, windowed 1920x1080, vsync off, 5 s each:

| spot | main avg / 1% low | branch avg / 1% low | triangles main → branch (→ with LODs) |
| --- | --- | --- | --- |
| green | 110-119 / 48-62 | 97-115 / 42-63 | 2.8M → 4.6M (→ 1.8M) |
| Pinewood edge | 107-109 / 64-67 | 86-90 / 63-64 | 4.8M → 10.3M (→ 1.9M) |
| brook | 153-155 / 75-84 | 108-113 / 45-71 | 3.7M → 8.9M (→ 1.5M) |
| heart | 124-126 / 62-88 | 99-105 / 43-58 | 4.7M → 9.7M (→ 2.2M) |
| deep | 130-132 / 84-93 | 106-111 / 48-81 | 4.1M → 9.2M (→ 2.0M) |
| north | 111-113 / 79-84 | 89-93 / 51-55 | 5.4M → 10.8M (→ 2.2M) |

- The floor costs nothing to speak of (hidden: the same numbers).
- The stand's copy meshes now get generated LODs (ImporterMesh.generate_lods: a mesh built in
  code had none, so every far pine drew all its triangles): about 5x fewer triangles, under main's,
  but the frame rate barely moved: this GPU wasn't triangle-bound.
- The rest of the cost shows as physics time near the heart (12.8 ms against 4.4), unsteady from
  moment to moment; not pinned down (pausing animals, fish, villagers one by one didn't settle it).
  Every spot stays above 85 fps on average. A profiling pass is a possible follow-up.
