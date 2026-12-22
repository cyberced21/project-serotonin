# World flow

The valley should read as a real place: water that comes from somewhere and goes somewhere, paths
you could walk, nothing poking through anything. From the 2026-12-21 playtest of v0.40.1 ("the
overall direction of the world feels very AI generated").

Map, as built and proposed: https://claude.ai/artifact/4T7E1TNYLfmMhL2V1JNwwi

## Decided (2026-12-21)

1. **The river leaves by a gorge beside the pass.** The road stays high on its west side and keeps
   the view on the way in. Wide, broken walls with ledges and boulders: an earlier river cut through
   these hills as a narrow slot and looked like the hill had been sliced in half.
2. **Reshape the river, lake and ridges.** The village, canyon and farm stay where they are.
3. **The lake is lush and green underwater:** tall weed over most of the bed, fish hiding in it.

## Rules (each one a test)

- **Water:** every stream starts at a spring, snowmelt or other water, and ends in other water or
  off the map. It only runs downhill. Two levels meet at a fall or cascade. No dry gaps in a river.
- **Paths:** never under water: round it, or over it on a bridge or stepping stones. Level from side
  to side (under 5 degrees). Both ends arrive somewhere.
- **Objects:** nothing through a building, rock face or path; nothing floating or buried. Includes
  everything the player can build later.
- **Shapes** (judged by eye, from above and from the green): no ruler-straight ridges, compass-drawn
  shores or evenly sloped hillsides.

## Measured in v0.40.1

- `shoulder_path` is under water for 51 m (3.8 m deep), `falls_walk` for 9 m, `lake_path` for 4 m.
  Creek._build_road_bridges only bridges lines of type `road`, not `path`.
- The lake (6.6) and the river's first water (4.95) meet with no fall. The brook's raised mouth
  leaves dry gaps in the river near (125, 20). The brook starts about 9 m from the haven's pool. The
  tarn has no inflow; the mere has no outflow.
- `lookout_path` tilts 22 degrees on average over 150 of 166 m; `rim_walk_south` tilts for 107 m and
  `rim_walk_north` for 42 m. _apply_route lays a level bed; the _relax() after _lay_roads
  (MAX_SLOPE 0.45, about the hillside's own slope) is the likely cause. Confirm before fixing.
- PondDressing plants nothing deeper than 0.9 m.
- Goldmeadow's fences (8) and a hay bale stand at rim height inside the canyon's outline. The
  `canyon_hut` stands on the rim (y 15), not the floor.
- tools/audit_world.gd reported no CLIP finding at all, so it misses overlaps.
- Pines keep a solid `needle_cone` core (tools/blender/make_models.py, leafy()), faces up to 1 m2.

## Phases (a commit each)

1. **Checks first.** `tools/test_world_flow.gd`: the water and path rules, failing on today's map
   for the faults above. Find out why the audit reports no CLIP; prove it catches a planted overlap.
2. **Paths.** Keep the level bed through the last smoothing, with a bank above and a supported edge
   below. Bridges and stepping stones for `path` lines too.
3. **Land.** Ridges with spurs, hollows and changing slopes (scripts/valley_land.gd). The lake's
   uneven shore. The river's bends, with a steep outer and a shallow inner bank. The gorge.
   Hearthvale's land hash must not change.
4. **Water joined up.** Snowmelt to tarn, lake outlet cascade, spring to brook to river, river to
   gorge to the map's edge.
5. **Laid out again.** The path round the lake's east shore, the ridge paths, the forest and groves
   on the new ground. Farm props back on the farm, the miners' hut on the canyon floor. Check that
   an existing save still loads with its buildings and felled trees sensible.
6. **Lake bed.** Weed and underwater plants by depth, with swim lanes and clearings so spearfishing
   still works. Models picked on a page first. Frame rate measured before and after.
7. **Pines.** No bare solid faces, near, far or from below; crowns stay full. Pinewood frame time no
   worse than now.
8. **Overlap sweep.** Fix what the repaired audit finds, at every building tier and project. Full
   suite, then stills from above, the pass, the green, the lake bed and the forest path.

## Open

- Which hut the playtest saw clipped by a "bed texture". Best guess: the miners' hut on the rim.
- Game windows (stills, frame rate) need the user's word each time.

## Where it stands (2026-12-21)

Phases 1-7 are built. Lake bed: look D, all three weeds in their own stands over turf (picked by the
user), about 1,600 tall plants and 5,100 tufts, 0.89 M triangles over the whole lake before culling.
The audit used to miss walls hidden behind a busy mesh (the physics query answers a hit per triangle
and stops at its limit); `--plant` now proves it works. A copy of a real save loads dry and above ground.
Left: in-game stills (`tools/valley_shots.gd --only=wf_...`), frame rates before and after, a playtest.
