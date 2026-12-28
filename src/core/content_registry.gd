extends Node
## Autoload `ContentRegistry`: every piece of content (`Resource` files under
## `res://content/<kind>/`), found by folder, checked once, looked up by kind
## and id. Adding a file is enough to add content; adding a new *kind* is one
## line in KINDS. Loads on first use, so plain classes and tests may call it
## before the scene tree is ready. See docs/design/fauna.md and
## docs/ADDING_CONTENT.md.

const ROOT := "res://content"
## Folder -> script of the resource class files there must use.
const KINDS := {
	"biomes": preload("res://src/world/biome_def.gd"),
	"flora": preload("res://src/world/flora_def.gd"),
	"ancient_trees": preload("res://src/world/ancient_tree_def.gd"),
	"foods": preload("res://src/vitals/food_def.gd"),
	"fauna": preload("res://src/life/fauna_def.gd"),
	"abilities": preload("res://src/abilities/ability_def.gd"),
	"patches": preload("res://src/abilities/patch_def.gd"),
	"dragons": preload("res://src/dragon/dragon_def.gd"),
	"hybrids": preload("res://src/dragon/hybrid_def.gd"),
	"growth": preload("res://src/life/growth_stage_def.gd"),
	"parts": preload("res://src/combat/part_def.gd"),
	"nests": preload("res://src/life/nest_def.gd"),
	"things": preload("res://src/life/thing_def.gd"),
	"levelling": preload("res://src/progression/levelling_def.gd"),
	"upgrades": preload("res://src/progression/upgrade_def.gd"),
	"sounds": preload("res://src/audio/sound_def.gd"),
	"castles": preload("res://src/world/castle_def.gd"),
	"farms": preload("res://src/world/farm_def.gd"),
	"crops": preload("res://src/world/crop_def.gd"),
	"goods": preload("res://src/world/good_def.gd"),
	"humans": preload("res://src/humans/human_def.gd"),
	"siege": preload("res://src/humans/siege_def.gd"),
	"players": preload("res://src/humans/human_player_def.gd"),
	"weapons": preload("res://src/humans/weapon_def.gd"),
	"clouds": preload("res://src/world/cloud_def.gd"),
	"weather": preload("res://src/world/weather_def.gd"),
	"storms": preload("res://src/world/storm_def.gd"),
	"cave_decor": preload("res://src/world/cave_decor_def.gd"),
}

## kind -> {id -> Resource}
var _defs := {}
## kind -> Array of resources sorted by id
var _sorted := {}
var _problems := PackedStringArray()
var _loaded := false
var _root := ROOT


func _ready() -> void:
	ensure_loaded()
	for p in _problems:
		push_error("[content] " + p)


## Reads every kind from `root` (default res://content), replacing what was
## loaded. Tests point it at a fixture folder on a fresh instance.
func scan(root: String = ROOT) -> void:
	_root = root
	_defs.clear()
	_sorted.clear()
	_problems.clear()
	for kind: String in KINDS:
		_load_kind(kind)
	_validate()
	_loaded = true


func ensure_loaded() -> void:
	if not _loaded:
		scan(_root)


## The resource of `kind` with `id`, or null.
func get_def(kind: String, id: StringName) -> Resource:
	ensure_loaded()
	return _defs.get(kind, {}).get(id)


func has(kind: String, id: StringName) -> bool:
	return get_def(kind, id) != null


## Every resource of `kind`, sorted by id.
func all(kind: String) -> Array:
	ensure_loaded()
	return _sorted.get(kind, [])


func ids(kind: String) -> PackedStringArray:
	var out := PackedStringArray()
	for def: Resource in all(kind):
		out.append(String(def.get("id")))
	return out


## What is wrong with the content (empty when all is well).
func problems() -> PackedStringArray:
	ensure_loaded()
	return _problems


## One line per kind, plus any problems (the `content` command).
func describe() -> String:
	ensure_loaded()
	var lines := PackedStringArray()
	for kind: String in KINDS:
		lines.append("%s (%d): %s" % [kind, all(kind).size(), ", ".join(ids(kind))])
	if _problems.is_empty():
		lines.append("No problems.")
	else:
		lines.append("%d problems:" % _problems.size())
		lines.append_array(_problems)
	return "\n".join(lines)


func _load_kind(kind: String) -> void:
	var by_id := {}
	var script: Script = KINDS[kind]
	for path in ContentFiles.list(_root.path_join(kind)):
		var res := load(path)
		if res == null or res.get_script() != script:
			_problems.append("%s: not a %s resource" % [path, script.get_global_name()])
			continue
		var id: StringName = res.get("id")
		var file_id := path.get_file().get_basename()
		if String(id) != file_id:
			_problems.append("%s: id '%s' does not match the file name" % [path, id])
			continue
		by_id[id] = res
	_defs[kind] = by_id
	var sorted := by_id.values()
	sorted.sort_custom(func(a: Resource, b: Resource) -> bool: return String(a.get("id")) < String(b.get("id")))
	_sorted[kind] = sorted


## Cross-references between kinds must resolve.
func _validate() -> void:
	for biome: BiomeDef in all_raw("biomes"):
		for flora_id: Variant in biome.flora:
			_need("flora", StringName(flora_id), "biome %s" % biome.id)
		if biome.ancient_tree != &"":
			_need("ancient_trees", biome.ancient_tree, "biome %s" % biome.id)
		for calls: Dictionary in [biome.day_calls, biome.night_calls]:
			for sound_id: Variant in calls:
				_need("sounds", StringName(str(sound_id)), "biome %s" % biome.id)
				if float(calls[sound_id]) <= 0.0:
					_problems.append("biome %s: call '%s' has no weight" % [biome.id, sound_id])
		if biome.day_call_rate < 0.0 or biome.night_call_rate < 0.0:
			_problems.append("biome %s: a call rate is below 0" % biome.id)
	for cloud: CloudDef in all_raw("clouds"):
		if not CloudDef.SHAPES.has(cloud.shape):
			_problems.append("cloud %s: unknown shape '%s'" % [cloud.id, cloud.shape])
		for form in cloud.forms:
			if not CloudShape.HEAP_FORMS.has(form):
				_problems.append("cloud %s: unknown form '%s'" % [cloud.id, form])
		# Weight 0: only a storm makes it (StormDef.shelf, tower, scud).
		if cloud.weight < 0.0 or cloud.blobs.x < 1 or cloud.blobs.y < cloud.blobs.x:
			_problems.append("cloud %s: weight from 0 and blobs min..max from 1" % cloud.id)
	for w: WeatherDef in all_raw("weather"):
		for kind: Variant in w.kinds:
			_need("clouds", StringName(str(kind)), "weather %s" % w.id)
		if w.weight < 0.0 or w.cover < 0.0:
			_problems.append("weather %s: weight and cover from 0" % w.id)
	for storm: StormDef in all_raw("storms"):
		for kind: StringName in [storm.shelf, storm.tower, storm.scud]:
			_need("clouds", kind, "storm %s" % storm.id)
		if storm.weight < 0.0 or storm.per_day < 0.0 or storm.speed <= 0.0 or storm.edge <= 0.0 \
				or storm.length <= 2.0 * storm.edge or storm.width <= 2.0 * storm.edge or storm.cell <= 0.0:
			_problems.append("storm %s: weight and per_day from 0, speed, edge and cell over 0, length and width over twice the edge" % storm.id)
	for flora: FloraDef in all_raw("flora"):
		if flora.get("food") != null and flora.get("food") != &"":
			_need("foods", flora.get("food"), "flora %s" % flora.id)
		if flora.get("gives") != null and flora.get("gives") != &"":
			_need("things", flora.get("gives"), "flora %s" % flora.id)
	for fauna: FaunaDef in all_raw("fauna"):
		var what := "fauna %s" % fauna.id
		if not FaunaDef.BEHAVIOURS.has(fauna.behaviour):
			_problems.append("%s: unknown behaviour '%s'" % [what, fauna.behaviour])
		_need("foods", fauna.meat_food, what)
		for biome_id: Variant in fauna.habitats:
			_need("biomes", StringName(biome_id), what)
		for prey_id in fauna.prey:
			_need("fauna", prey_id, what)
		if fauna.cry_sound != &"":
			_need("sounds", fauna.cry_sound, what)
		if (fauna.produce != &"") != (fauna.produce_hours > 0.0):
			_problems.append("%s: produce and produce_hours go together" % what)
		if fauna.produce != &"":
			_need("goods", fauna.produce, what)
		if fauna.produce != &"" and (fauna.produce_max <= 0.0 or not fauna.produce_by in [FaunaDef.BY_FARMER, FaunaDef.BY_SELF]):
			_problems.append("%s: produce_max over 0 and produce_by farmer or self" % what)
	for dragon: DragonDef in all_raw("dragons"):
		var what := "dragon %s" % dragon.id
		if not DragonDef.TAIL_TIPS.has(dragon.tail_tip):
			_problems.append("%s: unknown tail_tip '%s'" % [what, dragon.tail_tip])
		for biome_id in dragon.home_biomes:
			_need("biomes", biome_id, what)
		_need("foods", dragon.mother_food, what)
		if dragon.ability != &"":
			_need_ability(dragon.ability, &"dragon", what)
		for food_id: Variant in dragon.energy_foods:
			_need("foods", StringName(food_id), what)
		for part_id: Variant in dragon.parts:
			_need("parts", StringName(str(part_id)), what)
	var elements := {}
	for dragon: DragonDef in all_raw("dragons"):
		elements[dragon.element_id()] = true
	var pairs := {}
	for h: HybridDef in all_raw("hybrids"):
		var what := "hybrid %s" % h.id
		if h.elements.size() != 2 or h.elements[0] == h.elements[1]:
			_problems.append("%s: wants two different elements" % what)
			continue
		for e in h.elements:
			if not elements.has(e):
				_problems.append("%s: no dragon has element '%s'" % [what, e])
		var key := "+".join(LineageRules.write(LineageRules.combine(h.elements[0], h.elements[1])))
		if pairs.has(key):
			_problems.append("%s: hybrid %s is already %s" % [what, pairs[key], key])
		pairs[key] = h.id
		_need_ability(h.ability, &"dragon", what)
	for nest: NestDef in all_raw("nests"):
		var what := "nest %s" % nest.id
		_need("dragons", nest.id, what)
		for biome_id in nest.biomes:
			_need("biomes", biome_id, what)
		if nest.temperature_min > nest.temperature_max or nest.enclosure_min > nest.enclosure_max or nest.depth_min > nest.depth_max:
			_problems.append("%s: a wanted range is empty (min above max)" % what)
		for material_id: Variant in nest.materials:
			var mid := StringName(str(material_id))
			if not _defs.get("parts", {}).has(mid) and not _defs.get("things", {}).has(mid):
				_problems.append("%s: unknown material '%s' (not a part or a thing)" % [what, mid])
			if int(nest.materials[material_id]) <= 0:
				_problems.append("%s: material '%s' wants no count" % [what, mid])
	for part: PartDef in all_raw("parts"):
		if not PartDef.SHAPES.has(part.shape):
			_problems.append("part %s: unknown shape '%s'" % [part.id, part.shape])
		if _defs.get("things", {}).has(part.id):
			_problems.append("part %s: a thing has the same id (nest materials name both by id)" % part.id)
	for thing: ThingDef in all_raw("things"):
		if not ThingDef.SHAPES.has(thing.shape):
			_problems.append("thing %s: unknown shape '%s'" % [thing.id, thing.shape])
	for ability: AbilityDef in all_raw("abilities"):
		var what := "ability %s" % ability.id
		for pair: Array in [[AbilityDef.KINDS, ability.kind, "kind"], [AbilityDef.EFFECTS, ability.effect, "effect"],
				[AbilityDef.PLANT_EFFECTS, ability.plant_effect, "plant_effect"], [AbilityDef.CORPSE_EFFECTS, ability.corpse_effect, "corpse_effect"],
				[AbilityDef.SHOOTERS, ability.shooter, "shooter"], [AbilityDef.SHAPES, ability.shape, "shape"]]:
			if not (pair[0] as Array).has(pair[1]):
				_problems.append("%s: unknown %s '%s'" % [what, pair[2], pair[1]])
		# Every elemental attack hurts every building (docs/design/farms.md,
		# decision 3): a dragon's or a siege engine's.
		if ability.icon != &"" and not AbilityDef.ICONS.has(ability.icon):
			_problems.append("%s: unknown icon '%s'" % [what, ability.icon])
		if ability.shooter != &"human" and ability.does_damage() and (ability.stone_ratio <= 0.0 or ability.wood_ratio <= 0.0):
			_problems.append("%s: hurts nothing built (stone_ratio and wood_ratio must be over 0)" % what)
		for sound_id: StringName in [ability.sound, ability.hit_sound]:
			if sound_id != &"":
				_need("sounds", sound_id, what)
		if ability.patch != &"":
			_need("patches", ability.patch, what)
		if ability.water_patch != &"":
			_need("patches", ability.water_patch, what)
		var land: PatchDef = _defs.get("patches", {}).get(ability.patch)
		if land != null and land.walkable:
			_problems.append("%s: patch '%s' is walkable, so it lies only on water (water_patch)" % [what, land.id])
	for patch: PatchDef in all_raw("patches"):
		_problems.append_array(patch.problems())
		for cleared: StringName in patch.clears:
			_need("patches", cleared, "patch %s" % patch.id)
	for sound: SoundDef in all_raw("sounds"):
		_problems.append_array(sound.problems())
	for decor: CaveDecorDef in all_raw("cave_decor"):
		_problems.append_array(decor.problems())
	for human: HumanDef in all_raw("humans"):
		for problem in human.problems():
			_problems.append(problem)
		if (_defs.get("fauna", {}) as Dictionary).has(human.id):
			_problems.append("human %s: an animal has the same id" % human.id)
		_need("foods", human.meat_food, "human %s" % human.id)
		if human.missile != &"":
			_need_ability(human.missile, &"human", "human %s" % human.id)
		if human.cry_sound != &"":
			_need("sounds", human.cry_sound, "human %s" % human.id)
	for engine: SiegeDef in all_raw("siege"):
		_problems.append_array(engine.problems())
		for kind in ["fauna", "humans"]:
			if (_defs.get(kind, {}) as Dictionary).has(engine.id):
				_problems.append("siege %s: a creature has the same id" % engine.id)
		_need_ability(engine.missile, &"siege", "siege %s" % engine.id)
	for player: HumanPlayerDef in all_raw("players"):
		_problems.append_array(player.problems())
		_need("humans", player.look, "player %s" % player.id)
		for weapon_id in player.weapons:
			_need("weapons", weapon_id, "player %s" % player.id)
		if player.weapons.size() > DragonState.WEAPON_MASK + 1:
			_problems.append("player %s: at most %d weapons" % [player.id, DragonState.WEAPON_MASK + 1])
	var rideable := 0
	for animal: FaunaDef in all_raw("fauna"):
		if animal.rideable:
			rideable += 1
	if rideable > RideRules.MAX_KINDS:
		_problems.append("fauna: at most %d rideable kinds" % RideRules.MAX_KINDS)
	for weapon: WeaponDef in all_raw("weapons"):
		_problems.append_array(weapon.problems())
		if weapon.is_ranged():
			_need_ability(weapon.missile, &"human", "weapon %s" % weapon.id)
	for castle: CastleDef in all_raw("castles"):
		_problems.append_array(castle.problems())
		for biome_id: Variant in castle.biome_weights:
			_need("biomes", StringName(str(biome_id)), "castle %s" % castle.id)
		for role: Variant in castle.garrison:
			if (_defs.get("humans", {}) as Dictionary).get(StringName(str(role))) == null:
				_problems.append("castle %s: garrison role '%s' is no human" % [castle.id, role])
	for good: GoodDef in all_raw("goods"):
		_problems.append_array(good.problems())
		if good.is_food():
			_need("foods", good.food, "good %s" % good.id)
	for crop: CropDef in all_raw("crops"):
		_problems.append_array(crop.problems())
		_need("foods", crop.food, "crop %s" % crop.id)
		if crop.yield_good != &"":
			_need("goods", crop.yield_good, "crop %s" % crop.id)
	var penned := {}
	for farm: FarmDef in all_raw("farms"):
		_problems.append_array(farm.problems())
		for crop_id: Variant in farm.crop_weights:
			_need("crops", StringName(str(crop_id)), "farm %s" % farm.id)
		for biome_id: Variant in farm.biome_weights:
			_need("biomes", StringName(str(biome_id)), "farm %s" % farm.id)
		for kind: Variant in farm.pens:
			var animal: FaunaDef = (_defs.get("fauna", {}) as Dictionary).get(StringName(str(kind)))
			if animal == null:
				_problems.append("farm %s: pen '%s' is no fauna id" % [farm.id, kind])
			elif animal.behaviour != FaunaDef.GRAZER and animal.behaviour != FaunaDef.PREY:
				_problems.append("farm %s: pen '%s' holds no grazer or prey" % [farm.id, kind])
			penned[StringName(str(kind))] = true
	for animal: FaunaDef in all_raw("fauna"):
		if animal.habitats.is_empty() and not penned.has(animal.id):
			_problems.append("fauna %s: no habitats and no farm keeps it (never exists)" % animal.id)
	for up: UpgradeDef in all_raw("upgrades"):
		var what := "upgrade %s" % up.id
		if up.max_rank < 1 or up.cost < 1 or up.min_level < 1:
			_problems.append("%s: max_rank, cost and min_level must be at least 1" % what)
		var changes := false
		for g in UpgradeDef.GROUPS:
			changes = changes or up.per_rank(g) != 0.0
		if not changes:
			_problems.append("%s: changes nothing" % what)
		if up.display_name == "":
			_problems.append("%s: no display_name" % what)


func all_raw(kind: String) -> Array:
	return _sorted.get(kind, [])


func _need(kind: String, id: StringName, user: String) -> void:
	if not _defs.get(kind, {}).has(id):
		_problems.append("%s: unknown %s id '%s'" % [user, kind, id])


## Like `_need` for an ability, which must also be one for `shooter` (a
## dragon's species ability, a human's missile).
func _need_ability(id: StringName, shooter: StringName, user: String) -> void:
	var ab: AbilityDef = _defs.get("abilities", {}).get(id)
	if ab == null:
		_problems.append("%s: unknown abilities id '%s'" % [user, id])
	elif ab.shooter != shooter or ab.kind != &"projectile" and shooter != &"dragon":
		_problems.append("%s: ability '%s' is not a %s's %s" % [user, id, shooter, "ability" if shooter == &"dragon" else "missile"])
