# Fundamentals

Back to the drawing board after the first canyon playtest (2026-12-18). This is what the game *is*;
every system gets checked against it. Decided with the user one question at a time.

## The game

> A cozy game in a small, handmade valley. You gather with your hands — chop, dig, fish — and each
> action has a bit of skill to get better at. What you gather builds up a village that comes alive
> around you.

**Reference:** Valheim, but cozier and smaller.

## Pillars

1. **Cozy first.** No stress, no punishment. Skill only ever adds a bonus.
2. **Close and full.** Anywhere is a short walk; there's always something in sight.
3. **Gathering feels good.** The player does it partly because they like doing it. Every swing has
   solid feedback (sound, debris, the thing reacting), and a bit of skill makes a good swing feel
   better than a sloppy one.
4. **The world reacts.** What you do shows up as visible change. The villager houses building
   themselves up on upgrade are the model: more moments like that.

Feel references: gathering sound — New World (weighty hits, a different final hit); mining — Deep
Rock Galactic, 7 Days to Die, Valheim.

## What the playtest said

- Too big: everything feels empty and far apart.
- Rock breaking feels mostly fine; voxel digging feels unsatisfying and buggy — stuck on ledges,
  can't jump around.
- Wants a grappling hook or a faster way around.
- Likes chopping, but there's no player skill in it; the knot is almost meaningless.
- The world feels rough and lifeless; the terrain modelling looks rough.

## Decisions

### Scale — the valley is about 350–400 m across

The longest trip on foot is about a minute (today: 768 m, 1–2 min sprinting). Same content in about
a quarter of the area, so roughly four times as dense. The map gets laid out again in the map editor;
the canyon shrinks with it (shallower, mesas closer).
As designed ([valley.md](valley.md)): one long valley, 300 × 420 m.

### Digging — dig-anywhere canyon walls, plus marked rich places

- **Canyon walls are dig-anywhere** voxels, to the Deep Rock Galactic bar: big bites (a few swings
  open a hole you can step into), instant punchy feedback (crunch, chunks, dust), sharp clean dig
  shapes rather than blobs, and you never get stuck. If voxels can't reach that bar, fall back to
  digging only in marked places.
- **Marked places** — ore seams, rich quarry faces, the cave — say where the good stuff is, so you
  dig toward something.
- **Everywhere else** (village, woods, fields, lake) is solid shaped terrain: no digging.

### Movement — mantling, a little more jump, and a pull hook with momentum

- **Mantle:** walk or jump into a ledge up to about chest height and you pull yourself up.
- **Jump** about 1.6 m (today about 1.3 m). Speed stays about the same (walk 3.8, sprint 5.5 m/s).
- **Grappling hook**, like Deep Rock Galactic's Scout, but with freedom in the reeling:
  - fire at a surface up to about 25 m away and hold to reel in, fast;
  - let go any time and **keep your speed** — slingshot over ledges, across gaps, onto mesas;
  - a little air control to steer the landing;
  - short cooldown, so chaining hook → fling → hook is the skill ceiling;
  - landings never hurt: mistakes cost time, not health.
  - It's a tool you get early (smith or a project), as tools gate progress.

### Gathering skill — aim decides where, rhythm decides how hard

Applies to every gathering action: trees, rocks, canyon digging, maybe fishing later.

- **Aim:** a weak spot on the target. Hitting it gives a big hit (chunk flies, heavy sound, faster
  progress), and after each good hit it moves (the crack spreads, a new split opens), so you read
  the target rather than spam one spot.
- **Rhythm:** a swing timed as the last one finishes lands harder; good swings in a row build a
  streak whose sound climbs, and the last hit lands with a big finish.
- They stack. Mashing still works, just slower and plainer.
- **Prototype many ways to show the weak spot** before picking: fault lines, cracks, X marks the
  spot, and more. Compare them side by side.

### A playground map for testing mechanics

A small test scene with one of each thing (trees, rocks, a voxel wall, ledges to mantle, grapple
targets, gaps to fling across), so a mechanic can be tried without loading the whole valley.

### Life and finish — in this order

1. **Terrain shape.** Finer terrain, hand-sculpted landmarks, rock outcrops and small detail; no
   blobby hills or hard seams. Done while the smaller map is laid out again.
2. **Motion and atmosphere.** Wind in grass and trees, drifting leaves and pollen, fireflies at
   night, chimney smoke, ripples and splashes.
3. **Wildlife.** Birds lifting off as you pass, deer and rabbits at the wood's edge, fish jumping,
   crows on fence posts.
4. **Villagers with routines.** Walking to work, chatting, the tavern at dusk, reacting to you and
   to finished projects.

### Session — one day per sitting

- One in-game day (20 minutes) is a sitting: plan at the noticeboard in the morning, gather through
  the day, turn things in at dusk, tavern or home at night, sleep. Sleeping saves and is the natural
  place to stop. You're never forced to sleep.
- **Upgrades and projects build overnight, but you see them build.** In the morning each one plays
  its build-up moment (like the villager houses' upgrade animation) where you can watch it: a
  short morning reveal, skippable. That moment is the day's payoff.

## Build order

Feel first, in the playground; then the world. Built on `claude/pensive-mendel-66fdb4` (the voxel
work digging builds on).

1. **The playground** — built 2026-12-18. `scenes/playground/playground.tscn` (Playground on the
   main menu in debug builds, or `godot --path . res://scenes/playground/playground.tscn`). Loads in
   about a second, always fresh, every tool at its best tier, F5 starts over, falling off puts you
   back. A 96 m square: each tree and each rock in rows, a 16 m block of voxel rock to dig with a
   tunnel in, voxel steps rising 0.6–1.8 m, box steps 0.5–2.5 m, platforms with 2–8 m gaps, posts
   6–20 m with a beam between two. Checked by `tools/test_playground.gd`.
2. **Movement** — built 2026-12-18, playground only for the grapple:
   - Why you got stuck: a climb only started at a near-vertical face, and dug voxel lips are too
     steep to walk but not steep enough to count, so they were neither. Now anything too steep to
     walk counts, the top is looked for past a rounded lip, and there must be a shelf to stand on
     (so rails and fence tops aren't ledges).
   - Walking into a ledge up to 1.3 m climbs it; higher (to about 2.5 m) jump at it, or reach it in
     the air. Jump 1.65 m (jump_velocity 5.6, was 5.0).
   - Grappling hook (`scripts/grapple.gd`, G or right mouse): 25 m, hold to reel (20 m/s), let go
     to fly on, jump to kick off, arriving pops you up over the ledge. On the rope or flung off it
     you steer without braking. `Grapple.enabled` is on in the playground only for now; how you
     earn it in the valley comes later. Sounds are fishing stand-ins until picked on a page.
   - Checked by `tools/test_movement.gd` (real key presses in the playground).
   - To tune by playing: reel speed, how far a fling carries (it overshoots a post's top), the
     walk-climb height.
3. **Gathering skill** — built 2026-12-18 as a prototype, on in the playground only
   (`GatherSkill.on`; the valley plays as before until a style is picked):
   - Rhythm (`scripts/gather_skill/gather_skill.gd`, the player's `_beat_for`): tap gather just
     as the tool settles back to the ready stance, within 0.18 s either side, and the swing is on
     the beat. Each on-beat swing in a row on the same tree or rock cuts deeper (×1.5, ×2, ×2.5)
     and pitches up; a run ending on the felling or breaking hit lands a big "Finish!". Holding
     the button swings plain. Tapping during the swing (mashing) spoils that swing's beat. On the
     canyon voxels a beat bites a wider hole.
   - Weak spots (`scripts/gather_skill/weak_spot.gd`), four styles to compare: **X marks the spot**
     (a chalk X: hit its middle), **Cracks** (hit the glowing tip and the crack runs on a step,
     four steps, then a new one), **Fault lines** (a pale seam: anywhere along it counts) and
     **Glints** (a spark that twinkles now and then). A hit on the spot counts 2 more cuts, throws
     big chips or a chunk, sounds heavier and shakes a little; then the spot moves. On a tree the
     spot keeps to the notch once it's started (the notch goes where you strike). Set, a style
     stands in for the old weak point, the cracks and the knot.
   - The playground's yard: a column per style (north-west, past the start), each with two trees
     and two rocks, as tough as your best tool (one cut a hit) and growing back in 4 s. F6 turns
     the rhythm off and on, to feel the difference. The row behind is every kind as it is today.
   - Checked by `tools/test_gather_skill.gd` (spots on every style, spot vs plain hits, then real
     taps: held 0 0 0, in time 0 1 2 3, mashed 0).
   - Next, by playing: which style (or styles: one for trees, one for rocks), the beat window,
     how much a spot and a run are worth; then sounds for the beat and the spot, picked on a page.
4. **Digging rebuilt** — built 2026-12-18 in the playground (the canyon digs as before until picked):
   - Why it felt bad, measured (`tools/bench_dig_feel.gd` tunnels into the block like a player,
     best pick): today's bite (a 0.45 m ball and smaller ones round it, on 0.5 m voxels) took 4.7
     swings a metre and 9 swings before you could step into the wall; on the pick a layer needs,
     several times that.
   - Three ways to dig to compare, F7 in the playground (it starts over; a sign by the start says
     which): **Today**; **Big bites** (one clean 0.75 m ball sunk a third into the wall: 2.5 swings
     a metre, step in after 2); **Big bites, fine ground** (the same on 0.25 m voxels, so holes come
     out crisp and round instead of blobby: 2.0 a metre, step in after 2; the playground's default).
   - Fine ground costs: the playground loads in about 2.5–3.4 s (1.6 s before) and a bite takes
     about 3.5 ms on the main thread (1 ms before; under 6 ms checked). Fine enough for the
     playground; for the whole canyon it needs measuring when the valley shrinks (step 5).
   - Feel, for the big bites: the hole's worth of rock bursts out as fist-sized chunks that
     tumble and crumble, two clouds of chips and dust across the hole, a crunch under the strike
     (stand-in: the rock split sound) and the rubble trickling after; a harder camera kick.
   - Drops keep pace: a bigger bite or finer voxels, more rock to a stone (about one every two
     swings either way).
   - Checked by `tools/test_dig_feel.gd` (the bench with the bar: step in within 3 swings, 3 a
     metre or fewer, never stuck, a bite under 6 ms).
   - Next, by playing: which way, the bite's size (the best pick makes it about 0.93 m), the crunch
     and rubble sounds (picked on a page), and then the canyon at that resolution.
5. **The smaller valley,** laid out again at 350–400 m with the finer terrain shape.
   - Designed from scratch 2026-12-18: [valley.md](valley.md). One long valley, 300 × 420 m,
     entered over a pass at the low end with the whole valley in view. It has a side canyon west,
     the Pinewood on a ridge east, and Frostpeak, the falls and the lake at the far end. A river
     runs down the middle, the village is halfway up and the fields are at the entry.
   - Built 2026-12-18 as the map `valley`: land, village, canyon, falls and cave. Played once; the
     broken bits it showed are fixed (plans/valley.md, "First playtest"). 96–149 fps.
   - **Released as v0.27 on 2026-12-19.** Main was fast-forwarded to it and pushed, and the game now
     opens on the valley (`data/maps.json` active). Hearthvale stays: tools and tests take
     `--map=hearthvale` for it (run_tests.py passes it).
   - **Where we stopped (pick up here another day):**
     1. Play v0.27 / the fixed valley and gather comments.
     2. Picks on a page: the clock tower's look on the green (done 2026-12-19: the stone keep,
        branch `clock-tower`); chimney smoke and lit windows (done 2026-12-19: a thin tall wisp, warm
        bright windows lit from dusk, branch `smoke-windows`).
     3. Optional valley polish: rough up the canyon's straight walls, the haven path's 49% climb
        (both done 2026-12-19, branch `valley-polish`); the open questions decided and built
        2026-12-19 (branch `valley-design`: seams, more groves, three ridge paths),
        the design's open questions (ridge heights, rich digging spots, groves and outcrops,
        paths up the ridges for the views).
     4. Loose ends (done 2026-12-19, branch `loose-ends`):
        - The map editor's new-map form has a "Land detail" choice (fine 0.5 m, like the valley,
          or coarse 1 m) and sends it; its sizes follow (128 m or 256 m steps).
        - Road upgrades: a road's own strip was already as fine as the land (an upgrade only
          repaints what the generator painted as road, measured the same either way). The bettered
          patches (lanes, market, field tracks) judged each 1 m cell by its middle and left a
          fringe of path unbettered on finer land: 8.9% in the valley, 1.4% now (Roads._path_in).
        - Tests: run_tests.py fails a test with a SCRIPT ERROR even if it ends on "all passed".
          trophies waited for a map node that wasn't there yet; voxel_hill let the player fall
          through the face's ground before it loaded; dog walked the street (`roads()[0]`), waded
          Veilwater and stood in Stillwater as the map maker left it; creek counted the bank beside
          the river drawn alongside it as sunk; movement aimed from a camera still at the last spot
          and stepped off before the ground was there. The stricter runner then caught a real
          crash: RoadLook's deferred refresh ran after the world had gone (quitting midway), now
          guarded. Under four at once: trophies waits for the map by the clock, gather_skill mashes
          for 3.5 s, and the dog's sniff is tested with him near the rock and nothing else to show.
          Two real bugs under it: `ground_ready` (voxel hill, playground, canyon) cast its ray onto
          the player held on the spot and called the ground ready, so you fell 1.4 m through it
          (VoxelHill.ground_under skips characters); and the dog greeted you after a swim only
          within 2 m, closer than he settles (~2.3 m): GREET_NEAR is 3 m.
     5. Then the next step: **6. Motion and atmosphere.**
6. **Motion and atmosphere.** Planned 2026-12-19: [motion.md](motion.md) (living wind, falling leaves,
   pollen, snow flurries, falls spray, river flecks; the lighting branch folded in). Built
   2026-12-19 on branch `motion`, looks picked.
7. **The morning reveal.**
8. **Wildlife.**
9. **Villagers.**

The Goldmeadow farm (H4) is in the valley and on main since v0.28 (2026-12-19).

## Still to decide

- Check every existing system (canyon, village, projects, gathering, levels) against this.
