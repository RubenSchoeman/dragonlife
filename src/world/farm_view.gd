class_name FarmView
extends Node3D
## One farm in the scene: its solid shape (a StaticBody3D on the terrain
## layer: the terrace, ramp, buildings, roofs, fences and well) and, on
## machines that draw, its mesh with the field plots. Placed by the site's
## transform. Made and freed by FarmLayer. See docs/design/farms.md.

var site: FarmSite
## Its plots (laid by FarmSites.plots_of) and the terrain they are draped on.
var plots: Array[FarmPlot] = []
var shape: TerrainShape
var body: StaticBody3D
var mesh: MeshInstance3D
## The plants on its plots (made with the mesh).
var fields: FieldView


func _init(p_site: FarmSite, p_plots: Array[FarmPlot] = [], p_shape: TerrainShape = null) -> void:
	site = p_site
	plots = p_plots
	shape = p_shape
	name = "Farm_%s" % String(site.id).replace("/", "_")
	transform = site.transform()


func _ready() -> void:
	body = StaticBody3D.new()
	body.name = "Body"
	body.collision_layer = Dragon.LAYER_TERRAIN
	body.collision_mask = 0
	add_child(body)
	_fill_body()


## Rebuilds the solid shape and the mesh from the site's broken segments
## (FarmBuildingService).
func set_broken() -> void:
	if body != null:
		for child in body.get_children():
			child.free()
		_fill_body()
	if mesh != null:
		mesh.mesh = FarmMeshes.build(site, plots, shape)


func _fill_body() -> void:
	for box in FarmMeshes.collision_boxes(site):
		var box_shape := BoxShape3D.new()
		box_shape.size = box.size
		var col := CollisionShape3D.new()
		col.shape = box_shape
		col.position = box.get_center()
		body.add_child(col)
	for points in FarmMeshes.collision_hulls(site):
		var hull := ConvexPolygonShape3D.new()
		hull.points = points
		var col := CollisionShape3D.new()
		col.shape = hull
		body.add_child(col)


## Shows or hides the mesh (built on first show).
func set_drawn(drawn: bool) -> void:
	if drawn and mesh == null:
		mesh = MeshInstance3D.new()
		mesh.name = "Mesh"
		mesh.mesh = FarmMeshes.build(site, plots, shape)
		add_child(mesh)
		if not plots.is_empty():
			fields = FieldView.new(site, plots, shape)
			add_child(fields)
	if mesh != null:
		mesh.visible = drawn
	if fields != null:
		fields.visible = drawn


func is_drawn() -> bool:
	return mesh != null and mesh.visible
