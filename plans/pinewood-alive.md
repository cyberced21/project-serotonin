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
