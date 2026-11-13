class_name NestModel
extends MeshInstance3D
## A species' nest: a bed of dry grass inside a ring of sticks and stones,
## flat-shaded, built in code. Each piece sits on the ground under it (the
## spot may slope a little). Visual only, client only; the place comes from
## NestSites. See docs/design/life_cycle.md, "Nests and the new-game flow".

## Radius of the grass bed and of the stick ring (m).
const BED_RADIUS := 3.0
const RING_INNER := 2.7
const RING_OUTER := 3.4
const STICKS := 64
const STONES := 13
const STICK_COLOR := Color(0.40, 0.29, 0.18)
const STONE_COLOR := Color(0.47, 0.46, 0.44)
const BED_COLOR := Color(0.52, 0.42, 0.22)

var species: DragonDef
## Ground height (m) at a world (x, z); null = flat.
var ground: Callable


func _init(p_species: DragonDef = null, p_ground: Callable = Callable()) -> void:
	species = p_species if p_species != null else DragonDef.new()
	ground = p_ground


func _ready() -> void:
	mesh = build_mesh(species, global_position, ground)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 1.0
	material_override = mat


## The nest mesh round `origin` (world position of its centre; mesh in local
## coordinates). The same species always gets the same nest.
static func build_mesh(p_species: DragonDef, origin: Vector3, p_ground: Callable = Callable()) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0xFFFFFFFF)  # flat shading
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(String(p_species.id)) ^ 0x5e57
	var y_at := func(x: float, z: float) -> float:
		if not p_ground.is_valid():
			return 0.0
		return float(p_ground.call(origin.x + x, origin.z + z)) - origin.y
	# Bed: a low dome of grass, each rim corner on the ground.
	var sides := 12
	var middle := Vector3(0.0, float(y_at.call(0.0, 0.0)) + 0.2, 0.0)
	for i in sides:
		var a := TAU * i / sides
		var b := TAU * (i + 1) / sides
		var pa := Vector3(cos(a) * BED_RADIUS, 0.0, sin(a) * BED_RADIUS)
		var pb := Vector3(cos(b) * BED_RADIUS, 0.0, sin(b) * BED_RADIUS)
		pa.y = float(y_at.call(pa.x, pa.z)) + 0.12
		pb.y = float(y_at.call(pb.x, pb.z)) + 0.12
		FloraMeshes._tri(st, middle, pa, pb, BED_COLOR.darkened(0.07 * (i % 3)))
	# Sticks: laid round the ring, crossing each other, three layers.
	for i in STICKS:
		var a := TAU * (i + rng.randf_range(-0.3, 0.3)) / STICKS * 1.0
		var r := rng.randf_range(RING_INNER, RING_OUTER)
		var center := Vector2(cos(a), sin(a)) * r
		var tangent := Vector2(-sin(a), cos(a)).rotated(rng.randf_range(-0.6, 0.6))
		var half := rng.randf_range(0.45, 0.8)
		var layer := 0.1 + 0.16 * float(i % 3) + rng.randf_range(0.0, 0.1)
		var p0 := center - tangent * half
		var p1 := center + tangent * half
		var from := Vector3(p0.x, float(y_at.call(p0.x, p0.y)) + layer, p0.y)
		var to := Vector3(p1.x, float(y_at.call(p1.x, p1.y)) + layer + rng.randf_range(-0.08, 0.15), p1.y)
		var color := STICK_COLOR.lightened(rng.randf_range(0.0, 0.15)) if i % 3 else STICK_COLOR.darkened(0.15)
		FloraMeshes._prism(st, from, to, 0.07, 0.045, 4, color)
	# Stones: round the outside of the ring.
	for i in STONES:
		var a := TAU * (i + rng.randf_range(-0.25, 0.25)) / STONES
		var r := RING_OUTER + rng.randf_range(0.0, 0.35)
		var size := rng.randf_range(0.2, 0.36)
		var x := cos(a) * r
		var z := sin(a) * r
		var c := Vector3(x, float(y_at.call(x, z)) + size * 0.55, z)
		FloraMeshes._blob(st, c, Vector3(size * 1.2, size, size), STONE_COLOR.lightened(rng.randf_range(-0.1, 0.1)), i + 7, 0.22)
	st.generate_normals()
	return st.commit()
