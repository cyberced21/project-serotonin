extends "res://scripts/voxel_hill/hill_generator.gd"
## The playground's ground (plans/fundamentals.md): flat meadow at 0 with one block of rock to dig,
## a mesa with steep faces, in the test hill's layers (soil, sandstone, limestone, granite, by depth
## below the top) with ore veins through it and a short tunnel in from its west face.
## Runs on the voxel engine's threads: plain maths and noise only, nothing changes after setup().

## The block (m): its footprint as a rectangle, how tall it stands, and how wide its faces' foot is
## (the steepness: the top falls to the meadow over this much).
const BLOCK := Rect2(12.0, -22.0, 26.0, 26.0)
const BLOCK_H := 16.0
const FACE := 1.2
## Voxel steps (mantling on dug-looking ground, rounded lips and all): a strip RISES[i] m higher
## every TERRACE_STEP m going east, with faces TERRACE_FACE wide.
const TERRACE := Rect2(14.0, 8.0, 24.0, 6.0)
const TERRACE_STEP := 4.0
const TERRACE_FACE := 0.35
const POND := preload("res://scripts/playground/playground_pond.gd")
const RISES := [0.6, 0.9, 1.2, 1.5, 1.8]
## The tunnel: points (m) and its radius at each, ending in a small chamber. (Six of them, as the
## test hill's cave: the generator lays a few veins along points 1 to 5 to show in its walls.)
const TUNNEL: Array[Vector4] = [
	Vector4(9.5, 1.4, -8.0, 1.5),
	Vector4(13.0, 1.2, -8.4, 1.6),
	Vector4(16.5, 0.9, -7.6, 1.7),
	Vector4(20.0, 0.7, -8.6, 1.8),
	Vector4(23.0, 0.6, -8.2, 3.0),
	Vector4(26.0, 0.8, -7.8, 3.4),
]


func setup(seed_: int) -> void:
	passages = [TUNNEL]
	passage_wobble = PackedFloat32Array([0.15])
	vein_area = BLOCK.grow(-2.0)
	vein_scale = 0.5
	edge_flat = 44.0
	super.setup(seed_)


func vein_ok(x: float, z: float) -> bool:
	return BLOCK.grow(-1.0).has_point(Vector2(x, z))


## Flat meadow, the pond's bowl (PlaygroundPond), and the block: its signed distance from the footprint (negative inside) eased into
## a steep face FACE wide.
func height(x: float, z: float) -> float:
	var c := BLOCK.get_center()
	var half := BLOCK.size / 2.0
	var q := (Vector2(x, z) - c).abs() - half
	var d := Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0)
	return maxf(BLOCK_H * (1.0 - smoothstep(-FACE, 0.0, d)), terrace(x, z)) + POND.bed_height(x, z)


## The voxel steps' height at (x, z) (m), 0 off them.
func terrace(x: float, z: float) -> float:
	var t := TERRACE
	var across := maxf(t.position.y - z, z - t.end.y)  # (m outside it, north or south)
	if across > TERRACE_FACE or x < t.position.x - TERRACE_FACE or x > t.end.x + TERRACE_FACE:
		return 0.0
	var h := 0.0
	for i in RISES.size():
		var x0 := t.position.x + i * TERRACE_STEP
		h += float(RISES[i]) * smoothstep(x0 - TERRACE_FACE, x0, x)
	h *= 1.0 - smoothstep(t.end.x, t.end.x + TERRACE_FACE, x)
	return h * (1.0 - smoothstep(0.0, TERRACE_FACE, across))


## Where each voxel step starts (x, m) and its top (m): for signs and tests.
static func terrace_steps() -> Array[Vector2]:
	var out: Array[Vector2] = []
	var top := 0.0
	for i in RISES.size():
		top += float(RISES[i])
		out.append(Vector2(TERRACE.position.x + i * TERRACE_STEP, top))
	return out
