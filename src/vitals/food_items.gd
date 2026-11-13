class_name FoodItems
extends Node3D
## The food items lying in a world: records by id, and (where there is a
## screen) a small flat-shaded lump for each. The server decides what
## exists; clients mirror it. See docs/design/vitals.md.

## id -> FoodItem
var items := {}
var _meshes := {}
var _materials := {}


func add(item: FoodItem) -> void:
	remove(item.id)
	items[item.id] = item
	if World.has_visuals():
		var mi := MeshInstance3D.new()
		mi.name = "Food%d" % item.id
		mi.mesh = _lump_mesh(item.def)
		mi.position = item.position
		mi.rotation.y = float(item.id) * 2.39
		add_child(mi)
		_meshes[item.id] = mi


func remove(id: int) -> void:
	items.erase(id)
	var mi: Node = _meshes.get(id)
	if mi != null:
		mi.queue_free()
		_meshes.erase(id)


func clear() -> void:
	for id: int in items.keys():
		remove(id)


## The item nearest `point` within `reach`, or null.
func nearest(point: Vector3, reach: float) -> FoodItem:
	var best: FoodItem = null
	var best_d := reach
	for item: FoodItem in items.values():
		var d := item.position.distance_to(point)
		if d <= best_d:
			best = item
			best_d = d
	return best


func _lump_mesh(def: FoodDef) -> Mesh:
	var m := SphereMesh.new()
	m.radius = def.size * 0.5
	m.height = def.size * 0.6
	m.radial_segments = 7
	m.rings = 3
	if not _materials.has(def.id):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = def.color
		mat.roughness = 0.9
		_materials[def.id] = mat
	m.material = _materials[def.id]
	return m
