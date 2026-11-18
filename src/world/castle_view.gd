class_name CastleView
extends Node3D
## One castle in the scene: its solid shape (a StaticBody3D on the terrain
## layer, so dragons land on walls and bump into towers) and, on machines
## that draw, its mesh. Placed by the site's transform. Made and freed by
## CastleLayer. See docs/design/castles.md.

var site: CastleSite
## Segment index -> true for broken segments (rubble), as last built; the
## site's `broken` is the truth (CastleLayer keeps them in step).
var broken := {}
var body: StaticBody3D
var mesh: MeshInstance3D


func _init(p_site: CastleSite, p_broken: Dictionary = {}) -> void:
	site = p_site
	broken = (p_broken if not p_broken.is_empty() else site.broken).duplicate()
	name = "Castle_%s" % site.id
	transform = site.transform()


func _ready() -> void:
	body = StaticBody3D.new()
	body.name = "Body"
	body.collision_layer = Dragon.LAYER_TERRAIN
	body.collision_mask = 0
	add_child(body)
	_fill_body()


## Shows or hides the mesh (built on first show).
func set_drawn(drawn: bool) -> void:
	if drawn and mesh == null:
		mesh = MeshInstance3D.new()
		mesh.name = "Mesh"
		mesh.mesh = CastleMeshes.build(site, broken)
		add_child(mesh)
	if mesh != null:
		mesh.visible = drawn


func is_drawn() -> bool:
	return mesh != null and mesh.visible


## Some segments broke or were rebuilt: shape and mesh again.
func set_broken(p_broken: Dictionary) -> void:
	if p_broken == broken:
		return
	broken = p_broken.duplicate()
	if body != null:
		for child in body.get_children():
			child.free()
		_fill_body()
	if mesh != null:
		mesh.mesh = CastleMeshes.build(site, broken)


func _fill_body() -> void:
	for box in CastleMeshes.collision_boxes(site, broken):
		var shape := BoxShape3D.new()
		shape.size = box.size
		var col := CollisionShape3D.new()
		col.shape = shape
		col.position = box.get_center()
		body.add_child(col)
	for points in CastleMeshes.collision_hulls(site, broken):
		var hull := ConvexPolygonShape3D.new()
		hull.points = points
		var col := CollisionShape3D.new()
		col.shape = hull
		body.add_child(col)
