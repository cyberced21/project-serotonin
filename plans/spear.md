# Spearfishing: stab it, throw it, reel it in

Branch `spear` (worktree `../project-serotonin-spear`, off main d62ff9b), one commit per phase.
Not merged, pushed or released until the user says so.

The pitch: **the spear is a real thing in the water.** What its tip touches, it takes. A quick click
stabs, holding draws it back and letting go throws it, and a thrown catch is hauled in hand over hand.

## Why it changes

Today the hit ignores the spear you see (`SpearFishing.update_target`): the surface must be within
2.8 m of the eye, the fish within 0.8 m past that, and the spot at least 0.8 m from your feet. The
drawn spear is an overlay (its own camera, FOV 55 against 75: about 1.5x too big, always on top of
the water), whose tip sits on the crosshair whatever the distance. So everything looks in reach.
A stick's thrust really ends 1.92 m from the eye; from a bank 0.5 m up, the water is 2.1 m below it.
(Numbers from the code and models, not measured in game.)

## Decisions (grilled 2026-12-22)

| # | Topic | Decision |
|---|-------|----------|
| S1 | Controls | One button. **Quick click: stab. Hold, then let go: throw.** The wind-up starts on the press, so a stab doesn't feel late. Let go before it's fully drawn (~0.5 s) but after the click window: it lowers, nothing thrown. Right mouse stays the grapple's. |
| S2 | Stab | **Longer spears (a bit over 2 m) and a lunge**: the arms push out, the view leans in a little. Tip ends ~2.8 m from the eye (stick) to ~3.3 m (crystal). No minimum distance: down by your feet works. The heads and style of the four spears stay; the user sees pictures of the longer ones before they go in. |
| S3 | The hit | The tip's real path is swept each physics tick. No reach, skewer-length or own-feet numbers. **Touched is caught**: `flee_catch` goes (fleeing fish are hard because they're fast). Under-levelled fish may still dodge, too weak a spear still glances off, each with its message. |
| S4 | Throw | **Always the same strength.** Fast, nearly straight, a slight drop. ~8 m (stick) to ~12 m (crystal); the rod (14 m+) keeps the far water. Water slows it: deadly for ~1.5 m under the surface. Stops at the first fish. In the game from the start. |
| S5 | The catch | Thump, burst of water, the cord snaps tight. **Hold to reel**, hand over hand, a tug on each pull, the fish thrashing. ~1 s for a perch, up to ~2.5 s for a huge salmon. **It can't be lost**: let go and it waits on the cord. Then up out of the water, held up wriggling for a moment, into the satchel. A stab lifts its fish straight out. |
| S6 | Depth | The spear is **in the world**: water covers and tints the part that's under. Fish cast a **soft shadow on the bed**, fading in deep or murky water. A **small ring on the water** where the spear would go in. |
| S7 | In reach | A fish **glints** when a stab now would touch it, or (throw drawn) when it's in line and in range, worked out from the spear's own path. Replaces "Too deep" / "Too far". |
| S8 | A miss | The thrown spear sticks in the bed with a puff of silt, or stops at the end of its cord. It **comes back by itself in under a second**. Fish nearby scatter as today. On land: sticks in soil and wood, bounces off stone, never hurts villagers or the dog. |
| S9 | Swimming | **Only when diving**, as now. Stab: same reach as on land. Throw: ~4 m to ~6 m, slower, a thin trail of bubbles. Out of breath while reeling: you float up, the fish still on the cord, and finish at the surface. |
| S10 | Spearman talents | None of the eight fishing talents does anything yet. Build the four spear ones: **Quiet wading** (10) and **Follow-through** (20) as written; **Skewer** (30): a thrown spear goes through up to three fish; **Still water** (40, replaces *Spear throw*): with a throw drawn, ripples calm and nearby fish slow to half speed. The four rod talents are a separate job. |
| S11 | XP | **A thrown catch pays ~25% more than a stabbed one.** The spear as a whole stays within 15% of the rod's XP per hour (fishing-parity P3): only spear numbers are tuned. |
| S12 | Upgrades | Tiers: more reach and range, same species gates. Fishing levels: faster reeling (replaces the hidden extra length). *Quick hands* and the hut's *sharper eyes*: a slightly more forgiving tip. Bonus fish, calmer fish and *Patience*: unchanged. |

The rod isn't touched.

## Phases

1. **A pond to test in.** The Playground has no water: add a small one (shallow shelf, 2.5 m deep
   middle, a 0.5 m bank, some lake weed, perch and trout). `tools/test_spear.gd` starts here, with
   today's refusals written down as the cases to fix.
2. **The spear in the world, and the stab.** Longer models (pictures to the user), drawn by the main
   camera, held clear of banks and trees. Lunge, swept tip, S3's rules, S7's glint for stabs. Bank,
   wading and diving. Old limits and messages removed.
   *Test:* fish on a grid of distances and depths: caught exactly when the tip's path crosses them,
   and the glint agrees every time on still fish.
3. **Depth.** Fish shadows on the bed (only near you), the entry ring, strengths tuned on stills.
4. **The throw.** Click or hold, draw, lower, flight, water drag, sticking, the cord, the empty
   spear's return, underwater throw, glint while drawn. Swapping tool, diving, sitting or opening a
   menu mid-throw always gets the spear back.
5. **The reel.** Catch moment, hold to reel, thrash, weight by size, the lift and hold-up, running
   out of breath, saving or travelling with a fish on the cord (it's yours).
6. **Sounds.** Draw, throw, silt thud, cord snapping tight, haul, lift. Existing fishing sounds stand
   in until the user has picked from candidates on a page (CC0; ask before downloading).
7. **Talents and upgrades.** S10 and S12, talent texts, plans/levels.md.
8. **Balance.** Teach `tools/bench_bot.gd` to throw and reel; `tools/fishing_bench.gd` spear against
   rod; tune S11.
9. **Finish.** Tutorial and control texts, forge scene and icons with the longer spears, README, TODO,
   test_swim and test_tool_models brought up to date, full suite, frame cost of phase 3.

Needs the user along the way, without holding up the rest: a yes before any game window opens
(stills, bench), the longer spears' pictures, the sounds.

## As built (2026-12-22)

- **Water stops a throw 1.5 m down or 3.4 m along**, whichever comes first. A plain 1.6 m of water
  fell short of fish half a metre down, because from a bank you look across it.
- **A throw's glint leads the fish**: it lights up where the fish will be when the spear gets there.
- **Balance** (`fishing_bench.gd --pond=1`, XP a minute before the last trim of `catch_xp` 0.85 → 0.75):
  level 30 stab 214, throw 305, rod 207; level 12 stab 201, throw 228, rod 216.
- An old save's *Spear throw* pick becomes *Still water* (`Talents.RENAMED`).
- **Sounds** picked by the user from a page of recordings (sources: `audio/fishing/SOURCES.md`).
