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

1. **The V's shape.** ✅ `TrunkCarve` keeps an upper and a lower face (depth and angle) instead of work
   per direction; a stroke deepens the face it hits; aim at the lip picks the face. Clean / messy
   from the faces' balance. Hinge = wood left behind the meeting line. Save keeps both faces (an older
   save's notch turns into an even V). Test: strokes deepen the right face; a balanced V is clean;
   the tree goes when the hinge is thin; save and load.
2. **The real wedge.** ✅ The trunk mesh cut by the two faces (fresh wood, rings, bark edge), chips
   flying off each face, the whole wedge popping out on a clean meet. Screenshots.
3. **Bite and timing.** ✅ Full draw and the rhythm beat (tock, glint on the lip), each a light bonus;
   pace retuned to ~8–12 good swings for a birch. Test: on-beat and full-draw swings bite deeper;
   mashing still fells.
4. **Every tree different.** ✅ Lean (V on the lean side is quicker, the fall prefers it), thickness,
   grain; the knot kept. Clean-V payouts: faster fall, extra log, XP; messy: a log splinters.
5. **The test grove.** ✅ (built; waiting on the user's play) In the Playground: rows of trees, a signpost per row naming its variant,
   regrowing quickly. Variants switchable live in the debug menu too. **Stop for the user to play.**
6. **Lock in.** ✅ The picked variant becomes the game's; talents (Back cut, Dominoes, Chain cut)
   reworked for the V; talent_model and tests; sounds wanted go on a pick page.

## Picks

- The variant: **C, Neat pays** (the user, 2026-12-20, after playing the grove: "I really like C").

## As built (2026-12-20, phases 1–5)

- **The V**: `TrunkCarve` keeps an upper and a lower face (`work_up/low`, `depth_up/low`). A swing
  more than `MIDDLE` (2.5 cm) above the ring is an upper stroke, below it a lower one; between, both
  faces half each. Lip strokes bite `STROKE_BITE` 2.9, middle swings `MIDDLE_BITE` 2.0 (so mashing
  still fells on max_hits). Layers come out on the lesser face's work: wedges pop only from an even
  V. The tree stands on the meet plus `MESSY_CREDIT` 0.48 of the deeper face's lead (one face only:
  ~17 swings on a birch, slower than mashing).
- **Clean cut** now means a lip stroke that pops the wedge from an even V (`would_pop_wedge`),
  +`CLEAN_V_BITE` 0.35 cut. The old "aim into the mouth" clean cut is gone.
- **Look**: the bark tears only just past the lips; the upper face is a swatch darker (`SHADE`);
  a popped wedge is the mouth's height, pointed.
- **Timing**: GatherSkill's beat (on in the Playground only, as before) bites `V_BEAT_STEP` 25% more
  per step, up to 2; at the ready moment a notched tree glints both lips with a faint tock
  (`beat_cue`). Full draw stays the Power swing talent.
- **Pace** (birch, bare trunk in the Playground): mashing 15, lips in turn 9, on the beat 7.
- **Every tree**: a lean (shown, ≤ 2.5°; `LEAN_FALL` 0.04 stability sooner/later), 20% twisted grain
  (clean standard 0.82). A clean V at the fall: +1 log, ×1.5 XP, "Clean V!"; balance under 0.35:
  −1 log, "Splintered". Thickness wasn't varied (the species already differ).
- **Grove**: Playground, rows south from (−16, 0, −22): A As built, B Big bites (stroke 3.6),
  C Neat pays (clean bite 0.9, messy credit 0.43, clean 0.78), D Rhythm (beat 0.45 ×3). Regrow 5 s.
  `ResourceNode.set_v_feel()` applies a row's knobs and re-measures the plain chop.
- Tests: `tools/test_vcut.gd` (unit), `tools/test_vcut_world.gd` (Playground); test_logging_world,
  test_farm and test_forest_stand now swing at the ring. Shots: `tools/vcut_shots.gd`.
- Not done: the debug-menu switch (the grove covers it); talents for the V (phase 6); sounds.
- **Growth rings** (the user, 2026-12-20: "more than 5 layers… 10, 15, bigger trees double"): the
  wood is now a tree's own count of rings, each a layer (`ResourceNode.RINGS`: starter tree and
  birch 12, pine 20, oak 24), tougher toward the heart, together `WOOD_TOUGH` 8.3 so the pace
  holds. The cut faces and the stump/log ends draw them in the node shader (`tree_rings()`), from
  each corner's place among the rings in UV2 (`TrunkCarve._ring_uv2`): pale earlywood, a thin dark
  latewood line, darker heartwood past 35%; the V's upper face a shade darker. A popped wedge
  takes its ring's colour (`ring_colour()`). The old per-triangle swatches (`LAYERS`, `GRAIN`,
  `SHADE`) are gone.
- **Tweaks before playing** (the user's picks, 2026-12-20): bolder rings (latewood 0.45, wider
  lines, a redder heartwood) and a dark inner-bark band round the cut; a deeper V (`notch_depth`
  0.82: about half through before the tree goes); big chunky wedges (the rings out on one stroke
  fly as one wedge, ×1.5, a lazier arc, lying 5 s); grove rows now A as built, B slow and chunky
  (stroke 5.4: a birch in ~5), C neat pays, D rhythm, E no beat.
- **More tweaks** (2026-12-20): light popups on trees (no beat text; a small "Clean" on a popped
  wedge; one word at the fall: "Clean V!", "Splintered" or "Timber!"); subtle aim help
  (`aim_hint`: a faint chalk line, charcoal on pale bark, where the V will start; then a soft warm
  edge on the lip you'd hit, none at the middle); the fall (a 1.1 s first lean to 7°, a hitch as
  the hinge's fibres tear with a crack, a groan and splinters, then over; a heavier landing: more
  earth puffs and twigs, ×1.4 shake). Sounds: CC0 candidates on the "V cut sounds" page
  (E:\Godot\downloads\vcut_sounds), waiting for the pick.
- **Sounds picked** (2026-12-20): upper stroke D (JesterWhoo), lower stroke E (ElSchorscho), wedge
  thunk B (EugeneEverett), creak D (Kinoton). Cut automatically at their strongest clean hits (the
  user gave no moments), levelled to the old chop: `audio/gathering/wood/v/` (SOURCES.md),
  stacks in `audio/woodcutting/v/`, cut by `tools/cut_vcut_sounds.py`. A middle swing keeps the old
  chop; a popped wedge thunks (fuller off a clean stroke); the hinge tearing plays the creak.

## Phase 6: lock in (2026-12-20)

- **Row C is the game's V**: `CLEAN_V_BITE` 0.9, `MESSY_CREDIT` 0.43, `CLEAN_BALANCE` 0.78. A birch
  with lip strokes in turn: ~7 swings (5 on the beat); mashing 15; one face only ~16.
- **Two fixes the lock-in turned up**:
  - At 0.43 a one-sided V could never fell a tree (the deeper face stops at the core, and only 43%
    of its lead counted). Now, past the core, its extra work counts more and more (all of the lead
    after `MESSY_EXTRA` 3.2 times the work to the core): a lopsided V fells, slower than mashing.
  - The beat's bonus used to deepen the stroke, overshooting the other face, so on-beat strokes
    stopped popping clean wedges (an oak: 9 swings on the beat, 8 off it). Now it's `even` in
    `TrunkCarve.hit`: it brings the struck face up to the other, never past, and what's left goes
    half to each face (`_stroke_work`). On the beat a V stays neat and falls sooner.
- **Grove** now: A the game's, B slow and chunky (stroke 5.4, clean bite 1.2), C rhythm, D no beat.
- **Talents for the V**: Chain cut runs on clean wedges in a row (strokes that pop nothing keep the
  run; a lopsided or middle-swing wedge breaks it). Back cut cracks the hinge only behind a clean V.
  Power swing, Dominoes, Heartwood, Grove keeper, Momentum and Old growth unchanged (a "clean cut"
  is a clean wedge now). Texts reworded for Back cut and Chain cut.
- **talent_model** carves a real `TrunkCarve` V per tree (the bot strokes the lip that pops a clean
  wedge, else the shallower face; `--human` misses land on the deeper face), judges the V at the
  fall (+1 / −1 log, ×1.5 XP). All pairs within 15% at human 0.8; at a perfect 1.0, level 40
  (Momentum vs Old growth) is 16%.
- Tests: test_vcut_world checks Chain cut and Back cut, the one-sided V's pace, and the beat on a
  pine; test_playground counts 12 grove trees.
