class_name PatchIce
extends Node3D
## Walkable ice (Phase 31 part b), on every machine: a pool of flat
## cylinder colliders on the terrain layer under the walkable patches
## nearest the bodies this machine moves, their tops at the patch's foot
## (sea level). The machine that moves a body stands it on the ice, so
## prediction and the server agree. See docs/design/kin.md, "Part b".

## Colliders in the pool.
const POOL := 64
## Only ice within this of a moved body gets a collider (m).
const RANGE := 120.0
## Collider thickness (m); its top is the patch's foot.
const THICKNESS := 0.5
## Physics ticks between re-picks while bodies move.
const REPICK_EVERY := 20

var field: PatchField
## Patch id each collider stands under (0: free), for tests.
var placed: Array[int] = []
var _bodies: Array[StaticBody3D] = []
var _shapes: Array[CollisionShape3D] = []
var _version := -1


func _init(p_field: PatchField = null) -> void:
	field = p_field


func _ready() -> void:
	for i in POOL:
		var body := StaticBody3D.new()
		body.collision_layer = Dragon.LAYER_TERRAIN
		body.collision_mask = 0
		var shape := CollisionShape3D.new()
		shape.shape = CylinderShape3D.new()
		shape.disabled = true
		body.add_child(shape)
		add_child(body)
		_bodies.append(body)
		_shapes.append(shape)
		placed.append(0)


## Re-places the colliders when the patches changed or every REPICK_EVERY
## ticks: under the walkable patches nearest `feet` (within RANGE).
func update(feet: PackedVector3Array, tick: int) -> void:
	if field == null or _bodies.is_empty():
		return
	if field.version == _version and tick % REPICK_EVERY != 0:
		return
	_version = field.version
	var picks := pick(field, feet)
	for i in POOL:
		var s: PatchSpot = picks[i] if i < picks.size() else null
		var id := s.id if s != null else 0
		if placed[i] == id:
			continue
		placed[i] = id
		_shapes[i].disabled = s == null
		if s != null:
			var cyl := _shapes[i].shape as CylinderShape3D
			cyl.radius = s.def.radius
			cyl.height = THICKNESS
			_bodies[i].global_position = s.position - Vector3.UP * (THICKNESS * 0.5)


## Colliders in use.
func count() -> int:
	var n := 0
	for id in placed:
		if id != 0:
			n += 1
	return n


## The walkable patches to give colliders: within RANGE of any of `feet`,
## nearest first, at most POOL.
static func pick(p_field: PatchField, feet: PackedVector3Array) -> Array[PatchSpot]:
	var out: Array[PatchSpot] = []
	if feet.is_empty():
		return out
	var dist := {}
	for s: PatchSpot in p_field.patches.values():
		if not s.def.walkable:
			continue
		var best := INF
		for f in feet:
			best = minf(best, Vector2(f.x - s.position.x, f.z - s.position.z).length())
		if best <= RANGE:
			dist[s.id] = best
			out.append(s)
	out.sort_custom(func(a: PatchSpot, b: PatchSpot) -> bool: return dist[a.id] < dist[b.id])
	if out.size() > POOL:
		out.resize(POOL)
	return out
