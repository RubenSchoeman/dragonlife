class_name EggShells
extends Node3D
## The two halves of a hatched egg, left on the ground where it hatched and
## gone after LIFETIME seconds; or, `broken`, the pieces of an egg that was
## killed (a low bowl, a crushed ring, the cap upside down, lying round the
## spot). Visual only (not networked or saved: every
## machine leaves its own when it sees the hatch). See
## docs/design/life_cycle.md.

const LIFETIME := 90.0
## Where the egg breaks (polar angle from the bottom).
const BREAK := 1.75
## Where a killed egg broke: the bowl ends at the first, the cap starts at
## the second.
const BROKEN_LOW := 1.2
const BROKEN_HIGH := 2.1

var species: DragonDef
## The pieces of a killed egg instead of the two halves of a hatched one.
var broken := false
var _age := 0.0


func _init(p_species: DragonDef = null, p_broken: bool = false) -> void:
	species = p_species if p_species != null else DragonDef.new()
	broken = p_broken


func _ready() -> void:
	var r := EggModel.radius_of(species)
	var h := EggModel.height_of(species)
	var mat := EggModel.material(true)
	if broken:
		_build_broken(r, h, mat)
		return
	# The bottom half stays standing; the top lies on its side next to it.
	var bottom := MeshInstance3D.new()
	bottom.name = "Bottom"
	bottom.mesh = EggModel.build_mesh(species, 0.0, BREAK)
	bottom.material_override = mat
	bottom.position = Vector3(-r * 0.6, 0.0, r * 0.4)
	bottom.rotation = Vector3(0.15, 0.0, 0.1)
	add_child(bottom)
	var top := MeshInstance3D.new()
	top.name = "Top"
	top.mesh = EggModel.build_mesh(species, BREAK, PI)
	top.material_override = mat
	# Its open side faces away; lying tipped over beside the bottom half.
	var tip := Transform3D(Basis(Vector3(0, 0, 1), PI * 0.55), Vector3.ZERO)
	tip.origin = Vector3(r * 1.2 + h * 0.5, r * 0.8, -r * 0.6) - tip.basis * Vector3(0.0, h * 0.5 * (1.0 - cos(BREAK)), 0.0)
	top.transform = tip
	add_child(top)


## The pieces lie round the spot (a new egg may soon stand on it).
func _build_broken(r: float, h: float, mat: StandardMaterial3D) -> void:
	var bowl := MeshInstance3D.new()
	bowl.name = "Bowl"
	bowl.mesh = EggModel.build_mesh(species, 0.0, BROKEN_LOW)
	bowl.material_override = mat
	bowl.position = Vector3(-r * 1.5, 0.0, r * 0.9)
	bowl.rotation = Vector3(0.5, 0.0, -0.35)
	add_child(bowl)
	# The middle of the shell, crushed nearly flat.
	var ring := MeshInstance3D.new()
	ring.name = "Ring"
	ring.mesh = EggModel.build_mesh(species, BROKEN_LOW, BROKEN_HIGH)
	ring.material_override = mat
	var flat := 0.22
	ring.scale = Vector3(1.2, flat, 1.1)
	ring.position = Vector3(r * 1.6, -h * 0.5 * (1.0 - cos(BROKEN_LOW)) * flat, r * 0.7)
	ring.rotation.y = 0.6
	add_child(ring)
	# The cap, upside down on its point.
	var cap := MeshInstance3D.new()
	cap.name = "Cap"
	cap.mesh = EggModel.build_mesh(species, BROKEN_HIGH, PI)
	cap.material_override = mat
	cap.transform = Transform3D(Basis(Vector3(1, 0, 0), PI - 0.3), Vector3(r * 0.2, h * 0.97, -r * 1.8))
	add_child(cap)


func _process(delta: float) -> void:
	_age += delta
	if _age >= LIFETIME:
		queue_free()
