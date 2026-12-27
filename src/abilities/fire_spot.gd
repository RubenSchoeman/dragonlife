class_name FireSpot
extends RefCounted
## One fire in the world: a patch of burning ground where a fire breath hit,
## or a burning plant (a tree or a bush). Held by FireField; plain data.
## See docs/design/abilities.md, "Wildfire".

const GROUND := 0
const PLANT := 1

var id := 0
var kind := GROUND
## Its foot on the ground.
var position := Vector3.ZERO
## Reach round the foot (m), and how high over it the flames go (m).
var radius := FireRules.GROUND_RADIUS
var height := FireRules.GROUND_HEIGHT
## Server seconds it was lit and goes out.
var started := 0.0
var ends := 0.0
## The blaze it belongs to (FireField.blazes).
var blaze := 0
## A plant: its key (PlantHarvest.key), flora id, size and flammability.
var plant_key := ""
var flora_id: StringName = &""
var scale := 1.0
## Plants it may pass the fire on to, found once when it was lit:
## [{"key", "def", "position", "scale"}] (FloraFinder.within), nearest first.
var neighbours: Array[Dictionary] = []
## Burning ground: the grass there (0..1, FireField.grass_fuel); 0 = it
## does not creep through grass.
var fuel := 0.0
## A plant: it has set the grass at its foot alight (once).
var lit_grass := false
## Hash cells it is filed under (FireField).
var cells: Array[Vector2i] = []


func is_plant() -> bool:
	return kind == PLANT


## What a client needs to draw it: [id, kind, position, radius, height,
## seconds left, seconds burnt so far, flora id, scale].
func to_record(now: float) -> Array:
	return [id, kind, position, radius, height, snappedf(ends - now, 0.01), snappedf(now - started, 0.01),
			String(flora_id), snappedf(scale, 0.01)]


static func from_record(r: Array) -> FireSpot:
	if r.size() < 9:
		return null
	var s := FireSpot.new()
	s.id = int(r[0])
	s.kind = int(r[1])
	s.position = r[2]
	s.radius = float(r[3])
	s.height = float(r[4])
	s.ends = float(r[5])  # seconds left: the reader turns it into its own clock
	s.started = -float(r[6])
	s.flora_id = StringName(r[7])
	s.scale = float(r[8])
	return s
