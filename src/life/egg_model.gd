class_name EggModel
extends Node3D
## A dragon's egg: a speckled, flat-shaded egg in the species' colours,
## drawn instead of the DragonModel while the dragon is an egg. Rocks while
## `wobbling`. Client only. See docs/design/life_cycle.md.

## Egg height as a share of the species' (adult) torso length.
const HEIGHT_SHARE := 0.55
## Widest radius as a share of the height.
const RADIUS_SHARE := 0.36
## Rings from bottom to top, and sides round.
const RINGS := 10
const SIDES := 12
## Share of faces drawn as speckles.
const SPECKLES := 0.22
## Rocking: largest tilt (rad) and rocks per second.
const WOBBLE_TILT := 0.22
const WOBBLE_RATE := GrowthRules.ROCK_RATE

var species: DragonDef
## Rocking (the dragon sets this every frame).
var wobbling := false
## How far it is tilted now (rad), for tests.
var tilt := 0.0

var _phase := 0.0
var _amount := 0.0
var _pivot: Node3D


static func height_of(species_def: DragonDef) -> float:
	return species_def.body_length * HEIGHT_SHARE


static func radius_of(species_def: DragonDef) -> float:
	return height_of(species_def) * RADIUS_SHARE


func _init(p_species: DragonDef = null) -> void:
	species = p_species if p_species != null else DragonDef.new()


func _ready() -> void:
	# Rocks round a point on the ground under it.
	_pivot = Node3D.new()
	_pivot.name = "Pivot"
	add_child(_pivot)
	var mesh := MeshInstance3D.new()
	mesh.name = "Mesh"
	mesh.mesh = build_mesh(species, 0.0, PI)
	mesh.material_override = material(false)
	_pivot.add_child(mesh)


func _process(delta: float) -> void:
	_amount = move_toward(_amount, 1.0 if wobbling else 0.0, delta * 4.0)
	_phase += delta * TAU * WOBBLE_RATE
	tilt = sin(_phase) * WOBBLE_TILT * _amount
	_pivot.rotation = Vector3(tilt * 0.4, 0.0, tilt)


## Vertex-coloured, rough; `two_sided` for open shells.
static func material(two_sided: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.8
	if two_sided:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## The shell between polar angles `from` and `to` (0 = bottom, PI = top),
## standing on the origin. Flat normals, speckled vertex colours.
static func build_mesh(species_def: DragonDef, from: float, to: float) -> ArrayMesh:
	var h := height_of(species_def)
	var r := radius_of(species_def)
	var base := species_def.color_belly.lerp(Color(0.95, 0.92, 0.85), 0.45)
	var speck := species_def.color_body.darkened(0.15)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows: Array[PackedVector3Array] = []
	for i in RINGS + 1:
		var theta := lerpf(from, to, float(i) / RINGS)
		# Wider below the middle, a little pointed on top.
		var ring_r := r * sin(theta) * (1.0 + 0.12 * cos(theta))
		var y := h * 0.5 * (1.0 - cos(theta))
		var row := PackedVector3Array()
		for j in SIDES:
			var a := TAU * j / SIDES + (0.5 * TAU / SIDES if i % 2 == 1 else 0.0)
			row.append(Vector3(cos(a) * ring_r, y, sin(a) * ring_r))
		rows.append(row)
	var face := 0
	for i in RINGS:
		for j in SIDES:
			var a := rows[i][j]
			var b := rows[i][(j + 1) % SIDES]
			var c := rows[i + 1][j]
			var d := rows[i + 1][(j + 1) % SIDES]
			for tri: PackedVector3Array in [PackedVector3Array([a, b, c]), PackedVector3Array([b, d, c])]:
				var color := speck if _hash(face, species_def.id) < SPECKLES else base
				face += 1
				var n: Vector3 = (tri[2] - tri[0]).cross(tri[1] - tri[0]).normalized()
				if n == Vector3.ZERO:
					continue
				for v: Vector3 in tri:
					st.set_color(color)
					st.set_normal(n)
					st.add_vertex(v)
	return st.commit()


## A fixed pseudo-random 0..1 per face (same speckles every time).
static func _hash(n: int, salt: StringName) -> float:
	return float(absi(hash(str(n) + String(salt))) % 1000) / 1000.0
