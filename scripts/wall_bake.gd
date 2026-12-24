class_name WallBake
extends Resource
## One layer of an ore wall's panel, read ahead of time (tools/bake_walls.gd; OreWall._baked).

## The layer's pieces as one mesh, and as crumbs (OreWall._merge, ResourceNode.merge_crumbs).
@export var layer: ArrayMesh
@export var crumbs: ArrayMesh
@export var crumb_count := 0
## Each piece's hull points, in the pieces' order.
@export var points: Array[PackedVector3Array] = []
