class_name EggShells
extends Node3D
## The two halves of a hatched egg, left on the ground where it hatched and
## gone after LIFETIME seconds. Visual only (not networked or saved: every
## machine leaves its own when it sees the hatch). See
## docs/design/life_cycle.md.

const LIFETIME := 90.0
## Where the egg breaks (polar angle from the bottom).
const BREAK := 1.75

var species: DragonDef
var _age := 0.0


func _init(p_species: DragonDef = null) -> void:
	species = p_species if p_species != null else DragonDef.new()


func _ready() -> void:
	var r := EggModel.radius_of(species)
	var h := EggModel.height_of(species)
	var mat := EggModel.material(true)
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


func _process(delta: float) -> void:
	_age += delta
	if _age >= LIFETIME:
		queue_free()
