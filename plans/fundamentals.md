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
   about a second, always fresh, every tool at its best tier, F9 starts over, falling off puts you
   back. A 96 m square: each tree and each rock in rows, a 16 m block of voxel rock to dig with a
   tunnel in, steps 0.5–2.5 m, platforms with 2–8 m gaps, posts 6–20 m with a beam between two.
   Checked by `tools/test_playground.gd`.
2. **Movement:** mantling, the higher jump, the momentum grapple.
3. **Gathering skill:** rhythm, and several weak-spot styles side by side on trees and rocks.
4. **Digging rebuilt** to the Deep Rock Galactic bar on the playground's block.
5. **The smaller valley,** laid out again at 350–400 m with the finer terrain shape.
6. **Motion and atmosphere.**
7. **The morning reveal.**
8. **Wildlife.**
9. **Villagers.**

The Goldmeadow farm (H4, its own branch) was placed on the 768 m map; step 5 moves it.

## Still to decide

- Check every existing system (canyon, village, projects, gathering, levels) against this.
