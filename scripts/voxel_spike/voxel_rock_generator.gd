extends VoxelGeneratorScript
## The voxel spike's outcrop (plans/voxel-spike.md): a lumpy ellipsoid of rock, half buried in the
## quarry floor and pushed into the pit's wall, as a signed distance field (negative inside the
## rock, in voxels). Runs on the voxel engine's threads: only plain maths and the noise here.

const CHANNEL := VoxelBuffer.CHANNEL_SDF

## Metres per voxel (the VoxelTerrain's scale).
var voxel_size := 0.5
## The ellipsoid's middle (terrain-local metres) and its half sizes along `tangent`, up, `out`.
var centre := Vector3(0, 1, 2)
var radii := Vector3(6.0, 5.0, 4.5)
## Along the wall, and toward it (terrain-local, horizontal, unit).
var tangent := Vector3.RIGHT
var out := Vector3.BACK
var noise := FastNoiseLite.new()
var detail := FastNoiseLite.new()


func _init() -> void:
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.18
	noise.fractal_octaves = 3
	detail.noise_type = FastNoiseLite.TYPE_SIMPLEX
	detail.frequency = 0.9
	detail.seed = 7


func _get_used_channels_mask() -> int:
	return 1 << CHANNEL


## The rock's signed distance at `p` (terrain-local metres), in metres.
func sdf(p: Vector3) -> float:
	var q := p - centre
	var l := Vector3(q.dot(tangent), q.y, q.dot(out)) / radii
	var d := (l.length() - 1.0) * minf(radii.x, minf(radii.y, radii.z))
	d += noise.get_noise_3dv(p) * 1.4 + detail.get_noise_3dv(p) * 0.18
	# shelves: a little step every metre and a bit, like the quarry's bands
	d += absf(fposmod(p.y + 0.3 * noise.get_noise_2d(p.x, p.z), 1.25) - 0.625) * 0.25
	return d


func _generate_block(buffer: VoxelBuffer, origin: Vector3i, lod: int) -> void:
	var size := buffer.get_size()
	var step := 1 << lod
	# a block nowhere near the rock is all air (most of the bounds)
	var lo := Vector3(origin) * voxel_size
	var hi := Vector3(origin + size * step) * voxel_size
	var nearest := centre.clamp(lo, hi)
	var reach := maxf(radii.x, maxf(radii.y, radii.z)) + 2.5
	if nearest.distance_to(centre) > reach:
		buffer.fill_f(1.0, CHANNEL)
		return
	for z in size.z:
		for x in size.x:
			for y in size.y:
				var v := origin + Vector3i(x, y, z) * step
				var d := sdf(Vector3(v) * voxel_size) / voxel_size
				buffer.set_voxel_f(d, x, y, z, CHANNEL)
