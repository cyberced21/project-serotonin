# The V cut: felling with a notch you shape

Grilled 2026-12-20. Branch `vcut` off `main` (after v0.35), one commit per phase. Builds on the
deeper logging (plans/logging.md: layers, knots, falling toward the cut), which it reshapes.

**Why:** chopping is "aimlessly hammering away" (the user). The idea: you carve a V into the trunk,
chip by chip, and once enough wood is gone the tree can't hold and comes down. You choose where and
how you cut, and it should still be fun on the hundredth tree.

## Decisions

| Question | Answer |
|---|---|
| The cut | **Just the V.** Upper strokes (angled down) and lower strokes (angled up) chip a wedge out of the trunk. When it's deep enough, the tree falls, toward the V. No back cut needed |
| Choosing a stroke | **Where you look.** Aim at the V's top lip for a downward stroke, at its bottom lip for an upward one. No extra keys |
| What keeps it fun | **Timing, a clean V, every tree different.** (Aiming the fall at things was not picked; the tree still falls toward the V) |
| Timing | **Both, light.** A small bonus for a swing at full draw, and for one on the rhythm beat a moment after the last chip (a faint tock and a glint on the lip). Never a penalty: mashing still works, just slower |
| Clean V | When an upper and a lower stroke meet at a point, the **wedge between them pops out whole** with a deep thunk. A clean V also means a **faster fall**, **an extra log** (a messy fell splinters one away) and **more XP** |
| Pace | **Shorter than now.** About 8 to 12 good swings for a birch (today 15); oak and pine scale up from there |
| Every tree different | Trunk thickness, lean (it wants to fall one way: cutting the V on that side is quicker), grain (a twisted tree's wedge comes out smaller) and the knot (as today) |
| Look | **A real wedge.** The trunk mesh is actually cut: two flat faces meeting in a line, pale fresh wood with rings inside, growing with each chip |
| Trying it out | **A test grove** in the Playground: rows of trees with signs, each row a variant of the feel, side by side. Play, say which feels best, lock it in |

## Terms

- **V (or face cut)**: the wedge-shaped cut in the trunk. Its **upper face** slopes down into the trunk, its **lower face** up.
- **Upper / lower stroke**: a swing aimed at the V's top or bottom lip.
- **Lip**: the edge where a face meets the bark.
- **Mouth**: how wide the V is open at the bark. **Depth**: how far it reaches into the trunk.
- **Chip**: the wood one swing takes off. **Wedge**: the whole piece between the faces, popping out when they meet cleanly.
- **Clean V**: faces meeting in a line (the strokes balanced). **Messy**: one face much deeper than the other.
- **Bite**: how much a swing takes. A **full-draw** or **on-beat** swing bites deeper.
- **Hinge**: the wood left behind the V. The tree goes when it's too thin to hold.
- **Lean**: the way a tree wants to fall.
- **Variant**: one setting of the feel's knobs (bite, beat window, wedge size, pace), tried in the test grove.

## Phases

1. **The V's shape.** `TrunkCarve` keeps an upper and a lower face (depth and angle) instead of work
   per direction; a stroke deepens the face it hits; aim at the lip picks the face. Clean / messy
   from the faces' balance. Hinge = wood left behind the meeting line. Save keeps both faces (an older
   save's notch turns into an even V). Test: strokes deepen the right face; a balanced V is clean;
   the tree goes when the hinge is thin; save and load.
2. **The real wedge.** The trunk mesh cut by the two faces (fresh wood, rings, bark edge), chips
   flying off each face, the whole wedge popping out on a clean meet. Screenshots.
3. **Bite and timing.** Full draw and the rhythm beat (tock, glint on the lip), each a light bonus;
   pace retuned to ~8–12 good swings for a birch. Test: on-beat and full-draw swings bite deeper;
   mashing still fells.
4. **Every tree different.** Lean (V on the lean side is quicker, the fall prefers it), thickness,
   grain; the knot kept. Clean-V payouts: faster fall, extra log, XP; messy: a log splinters.
5. **The test grove.** In the Playground: rows of trees, a signpost per row naming its variant,
   regrowing quickly. Variants switchable live in the debug menu too. **Stop for the user to play.**
6. **Lock in.** The picked variant becomes the game's; talents (Back cut, Dominoes, Chain cut)
   reworked for the V; talent_model and tests; sounds wanted go on a pick page.

## Picks

- The variant: *(after phase 5, by playing)*
