class_name QuarryBasinShape
extends RefCounted
## Where the Quarry Basin's voxel ground is (plans/voxel-world.md §4b, H1): the quarry corner,
## x -256…-60, z -120…+170, less a notch round Frostveil (the Veiled Hollow's rooms, the tarn, the
## path up Frostpeak and its gold, the trail down to the falls), which stays Terrain3D, and with
## its east side at x -66 north of the notch so the quarry road's end stays outside (the tunnel's
## mouth is beside it). Plain maths, safe on the voxel engine's threads.

## The outline (x, z in m), round the basin.
const OUTLINE: Array[Vector2] = [
	Vector2(-256.0, -120.0), Vector2(-60.0, -120.0), Vector2(-60.0, -45.0), Vector2(-90.0, -45.0),
	Vector2(-90.0, 58.0), Vector2(-66.0, 58.0), Vector2(-66.0, 170.0), Vector2(-256.0, 170.0),
]
const MIN := Vector2(-256.0, -120.0)
const MAX := Vector2(-60.0, 170.0)
## The west side is the world's edge: no rim there (nothing to join).
const WORLD_EDGE_X := -256.0


## (x, z) is on the basin's voxel ground.
static func inside(x: float, z: float) -> bool:
	return edge_distance(x, z) > 0.0


## How far (m) (x, z) is inside the basin's outline: negative outside.
static func edge_distance(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var best := INF
	var crossings := 0
	var n := OUTLINE.size()
	for i in n:
		var a := OUTLINE[i]
		var b := OUTLINE[(i + 1) % n]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		best = minf(best, p.distance_squared_to(a + ab * t))
		if (a.y > z) != (b.y > z) and x < a.x + (z - a.y) / (b.y - a.y) * ab.x:
			crossings += 1
	var d := sqrt(best)
	return d if crossings % 2 == 1 else -d


## The rim rises at (x, z): everywhere the nearest edge isn't the world's (the west side).
static func rimmed(x: float, z: float) -> bool:
	return x - WORLD_EDGE_X > edge_distance(x, z) + 0.01
