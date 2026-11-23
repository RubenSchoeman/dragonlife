extends GutTest
## The parts of putting ancient trees into the world that need no scene:
## the bake key (AncientTreeBakes), the closed mesh (AncientTreeMesh) and the
## paint on the world map (WorldMap.paint_trees).
## See docs/design/ancient_trees.md, decisions 6 and 7.


func _def() -> AncientTreeDef:
	return ContentRegistry.get_def("ancient_trees", &"elder_oak")


func test_the_bake_key_follows_the_numbers() -> void:
	var a := _def()
	var b := a.duplicate() as AncientTreeDef
	assert_eq(AncientTreeBakes.key_of(a), AncientTreeBakes.key_of(b), "same numbers, same key")
	b.branch_length += 1.0
	assert_ne(AncientTreeBakes.key_of(a), AncientTreeBakes.key_of(b), "a changed number changes it")
	assert_string_contains(AncientTreeBakes.cache_path(a), "elder_oak_")


func test_the_mesh_covers_every_part() -> void:
	var shape := AncientTreeShape.new(_def())
	var mesh := AncientTreeMesh.build(shape)
	assert_eq(mesh.get_surface_count(), 1)
	var box := mesh.get_aabb()
	assert_true(box.grow(0.5).encloses(shape.bounds), "the mesh's box holds the parts' bounds (%s vs %s)" % [box, shape.bounds])
	assert_true(shape.bounds.grow(0.5).encloses(box), "and no more")


func test_the_map_paints_round_the_tree_only() -> void:
	var site := AncientTreeSite.new()
	site.def = _def()
	site.shape = AncientTreeShape.new(site.def)
	site.foot = Vector3(100.0, 12.0, -60.0)
	var origin := Vector2(-WorldMap.SIZE * WorldMap.TEXEL * 0.5, -WorldMap.SIZE * WorldMap.TEXEL * 0.5)
	var data := WorldMap.paint_trees([site], origin)
	var leaf: PackedFloat32Array = data["leaf"]
	var bark: PackedFloat32Array = data["bark"]
	var info: PackedFloat32Array = data["info"]
	var at := func(p: Vector2) -> int:
		var cell := ((p - origin) / WorldMap.TEXEL).floor()
		return (int(cell.y) * WorldMap.SIZE + int(cell.x)) * 4
	var foot: int = at.call(Vector2(site.foot.x, site.foot.z))
	assert_eq(leaf[foot + 3], 1.0, "masked at the foot")
	assert_almost_eq(bark[foot + 3], 0.0, 0.01, "bark at the trunk")
	assert_gt(info[foot], site.foot.y + site.shape.crown_floor(), "all leaves only over the crown")
	var out: int = at.call(Vector2(site.foot.x + site.shape.reach - 20.0, site.foot.z))
	assert_eq(leaf[out + 3], 1.0, "masked out to its reach")
	assert_gt(bark[out + 3], 0.9, "leafy out there")
	var far: int = at.call(Vector2(site.foot.x + site.shape.reach + 100.0, site.foot.z))
	assert_eq(leaf[far + 3], 0.0, "nothing past its reach")
