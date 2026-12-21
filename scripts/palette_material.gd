class_name PaletteMaterial
## Picks the shared material for a palette-coloured model mesh: the leaf-card foliage material
## (shaders/node_foliage.gdshader) for meshes with leaf cards, marked by a UV2 layer (see
## tools/blender/make_models.py leafy()); the rock material (shaders/node_rock.gdshader) for
## meshes with a baked shade in their vertex colour (bake_weathering: rocks, ore, stonework);
## the plain palette one for everything else.

const PALETTE := preload("res://materials/node_palette.tres")
const FOLIAGE := preload("res://materials/node_foliage.tres")
const ROCK := preload("res://materials/node_rock.tres")


static func has_cards(mesh: Mesh) -> bool:
	return mesh != null and mesh.get_surface_count() > 0 \
			and (mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_TEX_UV2) != 0


static func has_shade(mesh: Mesh) -> bool:
	return mesh != null and mesh.get_surface_count() > 0 \
			and (mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_COLOR) != 0


static func for_mesh(mesh: Mesh) -> Material:
	return FOLIAGE if has_cards(mesh) else ROCK if has_shade(mesh) else PALETTE


## The photo materials a mesh's surfaces may name (plans/world-refine.md: the props' wood and
## stone, tools/blender/make_village.py photo_finish), by name; "palette" = the palette one.
const PHOTO := {
	&"prop_wood": preload("res://materials/refine/prop_wood.tres"),
	&"prop_wood_dark": preload("res://materials/refine/prop_wood_dark.tres"),
	&"prop_stone": preload("res://materials/refine/prop_stone.tres"),
}


## Dresses `mi` in its material: a photo-finished mesh each surface by its material's name (PHOTO,
## the palette for the rest); anything else, for_mesh's as its material_override.
static func apply(mi: MeshInstance3D) -> void:
	var mesh := mi.mesh
	if mesh != null and _is_photo(mesh):
		mi.material_override = null
		for i in mesh.get_surface_count():
			var m := mesh.surface_get_material(i)
			var key := StringName(m.resource_name) if m != null else &""
			mi.set_surface_override_material(i, PHOTO.get(key, PALETTE))
		return
	mi.material_override = for_mesh(mesh)


static func _is_photo(mesh: Mesh) -> bool:
	for i in mesh.get_surface_count():
		var m := mesh.surface_get_material(i)
		if m != null and PHOTO.has(StringName(m.resource_name)):
			return true
	return false


## A photo-finished mesh (see apply) as a copy wearing its materials itself, for a MultiMesh;
## null for any other mesh.
static func photo_mesh(mesh: Mesh) -> Mesh:
	if mesh == null or not _is_photo(mesh):
		return null
	var copy := mesh.duplicate() as Mesh
	for i in copy.get_surface_count():
		var m := copy.surface_get_material(i)
		copy.surface_set_material(i, PHOTO.get(StringName(m.resource_name) if m != null else &"", PALETTE))
	return copy
