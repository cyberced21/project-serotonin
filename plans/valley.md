# The new valley

Step 5 of [fundamentals.md](fundamentals.md). Designed from scratch on 2026-12-18, one question at a
time, after a first page of three layouts that shrank today's map
([A smaller Hearthvale](https://claude.ai/artifact/DFSDh1ovPsDLtLNjtHtiaa): the user leaned to C,
the long valley, then chose to design the map from scratch). The result is drawn to scale on
[The new valley](https://claude.ai/artifact/FvWK6HFZXsZxWic1FC5eAf). Not built yet. The design may
still change.

## The idea

You come over a pass at the low end and see the whole valley below you: the fields at your feet,
the village in the middle, the lake, the falls and Frostpeak closing off the far end. The map is
built round that view (and the morning reveal, step 7, reuses it).

## Picked

- **Shape:** one long valley, about **300 × 420 m**, entered at its south end. End to end is about
  110 s walking (76 s sprinting). Side to side is under 1.5 min. Across it, west to east: side
  canyon about 70 m, the ridge about 20, the valley floor about 150, the wooded ridge about 60.
- **West: a side canyon beside the valley.** Its floor is below the valley's, mesas stand in it, and
  both its walls can be dug anywhere. A ridge separates it from the valley. The one broad way in is
  a gap through that ridge by the village, with a ramp down. Anywhere else, you go in or out with
  the grapple.
- **East: a forested ridge.** The Pinewood climbs it along the whole east side, and the tops of its
  hills are the map's edge. The haven is hidden in it.
- **North: Frostpeak.** The falls come off its shoulder into **Stillwater**, the lake at their foot
  (fishing's home). The Veiled Hollow is behind the falls.
- **Water:** a river leaves the lake and winds down the middle of the valley, past the village and
  the watermill, through the fields and out by the pass.
- **The village** is halfway up, between the river and the canyon ridge. The canyon gap is a short
  walk west of the green, and a bridge crosses the river east to the Pinewood. The orchard is just
  north of the village, on the way to the lake.
- **Goldmeadow** fills the low end by the pass, the widest part of the floor, so you walk in
  through the fields.
- **Kept places:** the watermill, the orchard, the haven. **Left out:** the shepherd's hill, the
  clearing and its pond.

Walking from the green (page numbers): Goldmeadow and the orchard are under 30 s away, the canyon
and the watermill about as close, the lake and the Pinewood under a minute.

## The village

Picked 2026-12-18 so the village is easy to read, drawn on
[The new Hearthvale](https://claude.ai/artifact/H2nQuMxDywJNzgQUpUHNLA). It is about 100 m across:
a round **green** with four lanes off it, each pointing straight at where its work is. Each lane is
lined by its own trade, so what you're doing tells you which way to walk.

- **On the green:** the town hall with a **clock tower** (the landmark seen from the pass, the
  canyon and the ridges), the tavern, the baker, your home, and the well in the middle.
- **West lane, to the canyon gap:** the smithy, the prospector, the ore store.
- **East lane, to the bridge and the Pinewood:** the woodcutter, the timber yard, the woodshed.
  The fisher and the washhouse are on the river bank just below the bridge.
- **South lane, to the fields and the pass:** the barn, the granary, the stable, the cart shed,
  the storehouse.
- **North lane, to the orchard and the lake:** the chapel, three cottages for villagers to move
  into, and the allotments.
- **Seen from afar:** chimney smoke by day and lit windows at dusk.
- **Left out:** the dovecote, the ruined cottage, and three of the six empty cottages. That makes
  21 buildings (was 28).

## Still open

- How tall the ridges and the canyon walls are.
- Where the rich digging spots and the mesas go.
- Where the groves and outcrops go on the valley floor.
- The paths up onto the ridges for the views.

## How it gets built (when the design holds)

As a new map beside Hearthvale (the map maker's `data/maps.json`, `Maps`), so today's valley keeps
working. Groundwork first:

- The areas' fixed sizes in `WorldMap` (village bowl, quarry walls, Frostpeak's radius, the
  Pinewood) become per map.
- The side canyon is a VoxelHill canyon sized to it.
- The land gets a point every half metre. Terrain3D's `vertex_spacing` 0.5 means `Maps.TILE`
  and the generator's one-pixel-a-metre grid change. That was step 2 of
  [terrain-detail.md](terrain-detail.md).
