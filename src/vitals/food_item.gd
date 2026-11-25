class_name FoodItem
extends RefCounted
## One thing lying in the world or carried: a lump of food, a corpse
## (`fauna` or `dragon_type` set), a dragon part (`part` set; not food,
## `def` is null) or a plain thing such as dry grass or a stick (`thing`
## set; not food, `def` is null; docs/design/nesting.md). The server's record is the real one; clients get copies
## of the items near them (EntitySync). See docs/design/fauna.md and
## docs/design/npc_dragons.md "Dragon parts".

var id := 0
var def: FoodDef
var position := Vector3.ZERO
## Share of the item not yet eaten, 1 = whole.
var left := 1.0
## How many whole portions of `def` the item is worth (a corpse: its meat).
var portions := 1.0
## Corpse of this fauna id (drawn as the animal lying on its side), or "".
var fauna: StringName = &""
## Corpse of a dragon of this species (drawn as that dragon lying on its
## side), or "". Its own species gets `same_type_energy` from eating it.
var dragon_type: StringName = &""
## Facing (rad) of a dead dragon, as it fell; NAN = drawn at a turn from its id.
var yaw := NAN
## A dead dragon's parts not yet torn off: part id -> how many (PartRules).
var parts := {}
## A loose dragon part (`content/parts/` id), or "". It cannot be eaten and
## does not rot.
var part: StringName = &""
## Species of the dragon a loose part came from.
var part_of: StringName = &""
## A plain thing (`content/things/` id: dry grass, a stick), or "". It
## cannot be eaten and does not rot.
var thing: StringName = &""
## Size of the animal or dragon (corpses, and the dragon a part came
## from), else 1.
var scale := 1.0
## Net id of the dragon carrying it in its mouth (0 = lying on the ground).
var carried_by := 0
## World time (s) when it rots away (0 = never).
var rot_at := 0.0
## Cooked by fire breath (worth more food; only once).
var cooked := false
## Frozen by frost breath until this world time (s); the rot clock is
## pushed back while frozen (0 = not frozen).
var frozen_until := 0.0
## Bumped on every change clients must hear about (left, position, carrier).
var version := 0
## Falling after it was let go of in the air (FallRules): where from, with
## what velocity, how long the fall takes (s; 0 = not falling), how far into
## it it is (s) and where it lands. The server moves `position` along it;
## a client draws the arc from when the record came (`fall_seen_ms`, its
## own clock; -1 = not a client copy).
var fall_from := Vector3.ZERO
var fall_velocity := Vector3.ZERO
var fall_time := 0.0
var fall_t := 0.0
var fall_to := Vector3.ZERO
var fall_seen_ms := -1


func _init(p_id: int = 0, p_def: FoodDef = null, p_position: Vector3 = Vector3.ZERO, p_left: float = 1.0) -> void:
	id = p_id
	def = p_def
	position = p_position
	left = p_left


## Starts a fall from `from` with velocity `vel` that lands at `land`
## ({"time", "to"} from FallRules.landing).
func start_fall(from: Vector3, vel: Vector3, land: Dictionary) -> void:
	fall_from = from
	fall_velocity = vel
	fall_time = float(land["time"])
	fall_to = land["to"]
	fall_t = 0.0
	position = from if fall_time > 0.0 else fall_to


func falling() -> bool:
	return fall_time > 0.0


func stop_falling() -> void:
	fall_time = 0.0
	fall_t = 0.0


## Where it is `t` seconds into its fall (where it landed, after).
func fall_point(t: float) -> Vector3:
	return fall_to if t >= fall_time else FallRules.at(fall_from, fall_velocity, t)


## Where it is drawn now: a client's copy runs the fall on from when the
## record came, the server's is where the server moved it.
func drawn_position(now_ms: int) -> Vector3:
	if not falling() or fall_seen_ms < 0:
		return position
	return fall_point(fall_t + float(now_ms - fall_seen_ms) / 1000.0)


## A dead animal or dragon (not a lump of food).
func is_corpse() -> bool:
	return fauna != &"" or dragon_type != &""


## A loose dragon part (not food).
func is_part() -> bool:
	return part != &""


## A plain thing (not food).
func is_thing() -> bool:
	return thing != &""


## Something that can be eaten (a lump of food or a corpse).
func is_food() -> bool:
	return def != null


## What a nest takes it in as (NestDef.materials key): the part or thing
## id, or "" for food.
func material() -> StringName:
	return part if is_part() else thing


## What it is called in messages: the animal, the dragon, the part or the food.
func label() -> String:
	if is_part():
		return "%s %s" % [part_of, part]
	if is_thing():
		return String(thing).replace("_", " ")
	if fauna != &"":
		return String(fauna)
	return String(dragon_type) if dragon_type != &"" else String(def.id)


## How much further than its position it can be reached (m): a dead
## dragon is big, its position is the middle of its body.
func reach_extra() -> float:
	if dragon_type == &"":
		return 0.0
	return DragonDef.load_by_id(dragon_type).body_radius * 2.0 * scale


## True once a rotting item (a corpse) has reached `rot_at` (world time, s).
func is_rotten(world_seconds: float) -> bool:
	return rot_at > 0.0 and world_seconds >= rot_at


func is_frozen(world_seconds: float) -> bool:
	return frozen_until > world_seconds


## How it is drawn: 0 plain, 1 cooked, 2 frozen (frozen wins).
func look(world_seconds: float) -> int:
	if is_frozen(world_seconds):
		return 2
	return 1 if cooked else 0


## Food the whole (uneaten) item gives.
func total_food() -> float:
	return def.food * portions if def != null else 0.0


func total_water() -> float:
	return def.water * portions if def != null else 0.0


## Weight (kg) for carrying: a corpse weighs what its animal (or dragon)
## did; a lump of food weighs 10 kg per portion.
func mass() -> float:
	if is_part():
		var pdef := PartDef.load_by_id(part)
		return PartRules.mass(pdef, scale) if pdef != null else 1.0
	if is_thing():
		var tdef := ThingDef.load_by_id(thing)
		return tdef.mass if tdef != null else 1.0
	var fdef := FaunaDef.find(fauna) if fauna != &"" else null
	var whole := fdef.mass_for(scale) if fdef != null else 10.0 * portions
	if dragon_type != &"":
		whole = DragonDef.load_by_id(dragon_type).corpse_mass * pow(scale, 3.0)
	return whole * maxf(left, 0.2)


## For entities.json.
func to_dict() -> Dictionary:
	var at := fall_to if falling() else position  # a falling thing is saved where it lands
	if is_part():
		return {"kind": "part", "part": String(part), "dragon": String(part_of), "position": [at.x, at.y, at.z],
				"scale": snappedf(scale, 0.001), "yaw": snappedf(facing(), 0.001)}
	if is_thing():
		return {"kind": "thing", "thing": String(thing), "position": [at.x, at.y, at.z], "yaw": snappedf(facing(), 0.001)}
	var d := {"kind": "food", "food": String(def.id), "position": [at.x, at.y, at.z], "left": snappedf(left, 0.001),
			"portions": snappedf(portions, 0.001), "fauna": String(fauna), "scale": snappedf(scale, 0.001), "rot_at": snappedf(rot_at, 0.1),
			"cooked": cooked, "frozen_until": snappedf(frozen_until, 0.1)}
	if dragon_type != &"":
		d["dragon"] = String(dragon_type)  # optional keys: older saves have none
		var kept := {}
		for id: Variant in parts:
			kept[String(id)] = int(parts[id])
		d["parts"] = kept
	if not is_nan(yaw):
		d["yaw"] = snappedf(yaw, 0.001)
	return d


## The way it faces (rad): as it fell, or a turn from its id.
func facing() -> float:
	return yaw if not is_nan(yaw) else float(id) * 2.39


## From entities.json; null if it is not a known food or part.
static func from_dict(d: Dictionary) -> FoodItem:
	var a: Array = d.get("position", [])
	if d.get("kind", "") == "part":
		var part_id := StringName(str(d.get("part", "")))
		var species := StringName(str(d.get("dragon", "")))
		if not PartDef.exists(part_id) or not DragonDef.exists(species) or a.size() != 3:
			return null
		var loose := FoodItem.new(0, null, Vector3(a[0], a[1], a[2]))
		loose.part = part_id
		loose.part_of = species
		loose.scale = clampf(float(d.get("scale", 1.0)), 0.1, 10.0)
		if d.has("yaw"):
			loose.yaw = float(d["yaw"])
		return loose
	if d.get("kind", "") == "thing":
		var thing_id := StringName(str(d.get("thing", "")))
		if not ThingDef.exists(thing_id) or a.size() != 3:
			return null
		var loose_thing := FoodItem.new(0, null, Vector3(a[0], a[1], a[2]))
		loose_thing.thing = thing_id
		if d.has("yaw"):
			loose_thing.yaw = float(d["yaw"])
		return loose_thing
	if d.get("kind", "") != "food":
		return null
	var food := FoodDef.load_by_id(StringName(str(d.get("food", ""))))
	if food == null or a.size() != 3:
		return null
	var item := FoodItem.new(0, food, Vector3(a[0], a[1], a[2]), clampf(float(d.get("left", 1.0)), 0.0, 1.0))
	item.portions = maxf(float(d.get("portions", 1.0)), 0.0)
	item.fauna = StringName(str(d.get("fauna", "")))
	if item.fauna != &"" and FaunaDef.find(item.fauna) == null:
		item.fauna = &""
	item.dragon_type = StringName(str(d.get("dragon", "")))
	if item.dragon_type != &"" and not DragonDef.exists(item.dragon_type):
		item.dragon_type = &""
	if d.has("yaw"):
		item.yaw = float(d["yaw"])
	var saved_parts: Variant = d.get("parts", {})
	if item.dragon_type != &"" and saved_parts is Dictionary:
		for key: Variant in saved_parts:
			if PartDef.exists(StringName(str(key))) and int(saved_parts[key]) > 0:
				item.parts[StringName(str(key))] = int(saved_parts[key])
	item.scale = clampf(float(d.get("scale", 1.0)), 0.1, 10.0)
	item.rot_at = float(d.get("rot_at", 0.0))
	item.cooked = bool(d.get("cooked", false))
	item.frozen_until = float(d.get("frozen_until", 0.0))
	return item


## What clients are sent (EntitySync): everything they draw. `shown`:
## `look()` now (clients draw it, they do not keep the world clock's
## frozen time).
var shown := 0


func to_record() -> Array:
	return [id, String(def.id) if def != null else "", position, left, portions, String(fauna), scale, carried_by, shown, String(dragon_type), yaw,
			parts, String(part), String(part_of), String(thing), fall_from, fall_velocity, fall_time, fall_t, fall_to]


## A client's copy from `to_record()`; null if the food is unknown here.
static func from_record(r: Array) -> FoodItem:
	if r.size() < 8:
		return null
	var food := FoodDef.load_by_id(StringName(str(r[1])))
	var part_id := StringName(str(r[12])) if r.size() > 12 else &""
	var thing_id := StringName(str(r[14])) if r.size() > 14 else &""
	if food == null and not PartDef.exists(part_id) and not ThingDef.exists(thing_id):
		return null
	var item := FoodItem.new(int(r[0]), food, r[2], float(r[3]))
	item.portions = float(r[4])
	item.fauna = StringName(str(r[5]))
	item.scale = float(r[6])
	item.carried_by = int(r[7])
	item.shown = int(r[8]) if r.size() > 8 else 0
	item.dragon_type = StringName(str(r[9])) if r.size() > 9 else &""
	item.yaw = float(r[10]) if r.size() > 10 else NAN
	if r.size() > 13:
		item.parts = (r[11] as Dictionary).duplicate()
		item.part = part_id
		item.part_of = StringName(str(r[13]))
	item.thing = thing_id
	if r.size() > 19 and float(r[17]) > 0.0:
		item.fall_from = r[15]
		item.fall_velocity = r[16]
		item.fall_time = float(r[17])
		item.fall_t = float(r[18])
		item.fall_to = r[19]
		item.fall_seen_ms = Time.get_ticks_msec()
	return item
