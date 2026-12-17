class_name FarmPlots
extends Node3D
## Goldmeadow's farm (plans/goldmeadow-farm.md): the tilled squares in a FarmWood. (Phase 2 fills
## this in.)

var wood: FarmWood
var _plots: Dictionary[Vector2i, Dictionary] = {}


## Whether any tilled square is within `radius` (m, flat) of `at`.
func any_near(at: Vector3, radius: float) -> bool:
	for c in _plots:
		if Vector2(c.x + 0.5, c.y + 0.5).distance_to(Vector2(at.x, at.z)) < radius + 0.5:
			return true
	return false
