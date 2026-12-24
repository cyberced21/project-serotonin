class_name MeshReads
## What the game works out from a model's triangles, once per model and shared by every copy of it.
## Reading a mesh back (surface_get_arrays, create_convex_shape...) fetches it from the graphics card
## and waits for it, about a third of a millisecond each: 17,500 of them were 7 s of the wait to get
## into the world (plans/faster-load.md). What's handed out is shared: never change it.

static var _vertices := {}  # mesh -> PackedVector3Array
static var _hulls := {}  # mesh -> ConvexPolygonShape3D
static var _trimeshes := {}  # mesh -> ConcavePolygonShape3D


## Every surface's vertices, one after the other.
static func vertices(mesh: Mesh) -> PackedVector3Array:
	if not _vertices.has(mesh):
		var all := PackedVector3Array()
		for s in mesh.get_surface_count():
			all.append_array(mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX])
		_vertices[mesh] = all
	return _vertices[mesh]


## mesh.create_convex_shape(true, false).
static func hull(mesh: Mesh) -> Shape3D:
	if not _hulls.has(mesh):
		_hulls[mesh] = mesh.create_convex_shape(true, false)
	return _hulls[mesh]


## mesh.create_trimesh_shape().
static func trimesh(mesh: Mesh) -> Shape3D:
	if not _trimeshes.has(mesh):
		_trimeshes[mesh] = mesh.create_trimesh_shape()
	return _trimeshes[mesh]
