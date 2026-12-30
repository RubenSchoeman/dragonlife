extends Scenario
## Phase 10 task 2: nest materials and comfort. A fire dragon builds a nest
## on hot open land, knocks dry grass off a dry bush with its claw (three
## bundles, then the bush is bare), carries a bundle home in its mouth and
## drops it inside the ring: the nest takes it in and its comfort rises. A
## horn is taken the same way; a scale (which a fire nest does not want)
## stays on the ground. With everything it wants, the nest is worth its
## whole site quality and is drawn fuller. Screenshots: bare, full.
const TAGS := []

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true

const DRAGON_TYPE := &"fire"


func timeout_seconds() -> float:
	return 240.0


func run() -> void:
	var d := dragon()
	var session := main().session
	var nesting := session.nesting
	var items := world().items
	check(await wait_for_landing(60.0), "The dragon lands")
	var said := DebugConsole.execute("nest spot")
	check(said.begins_with("Moved to"), "nest spot finds hot open land (%s)" % said)
	check(await wait_for_landing(60.0), "The dragon stands there")
	await _press_nest(NestService.HOLD_SECONDS + 0.4)
	var nest := nesting.nest_of(d.player_name)
	check(nest != null, "A nest is built (%s)" % "\n".join(nesting.current_message()))
	if nest == null:
		return
	check(nest.comfort() == 0.0 and is_equal_approx(nest.worth(), nest.quality * NestRules.BARE_SHARE), "A new nest is bare: worth half its place (%.2f of %.2f)" % [nest.worth(), nest.quality])
	await _press_nest(0.2)
	var status := "\n".join(nesting.current_message())
	note("status_bare", status)
	check(status.contains("Your nest") and status.contains("Dry grass 0 / 6") and status.contains("Horn 0 / 2"), "Tapping the key at the nest shows what it wants (%s)" % status)
	await _shot("bare", nest)

	# Dry grass off a dry bush, with the claw.
	var bush := _find_giver(nest.position, &"dry_grass")
	check(not bush.is_empty(), "A plant that gives dry grass grows near (%s)" % ("none" if bush.is_empty() else "%s %.0f m away" % [bush["def"].id, (bush["position"] as Vector3).distance_to(nest.position)]))
	if bush.is_empty():
		return
	var base: Vector3 = bush["position"]
	var pdef: FloraDef = bush["def"]
	var from := base + Vector3(2.0, 1.0, 0.0)
	d.teleport(from, atan2(-(base.x - from.x), -(base.z - from.z)))
	check(await wait_for_landing(30.0), "The dragon stands at the %s" % pdef.id)
	var player: NetPlayer = session.players[session.multiplayer.get_unique_id()]
	var before := items.items.size()
	await _claw()
	check(player.last_claw.begins_with("knocked dry grass off"), "A claw strike knocks dry grass off it (%s)" % player.last_claw)
	var grass := _newest_thing(&"dry_grass")
	check(items.items.size() == before + 1 and grass != null, "A bundle lies on the ground")
	if grass == null:
		return
	check(grass.position.distance_to(base) < 2.5 and not grass.is_food(), "beside the plant, and it is not food")
	for i in int(pdef.gives_count) - 1:
		await _claw()
	await _claw()
	check(player.last_claw.ends_with("is bare"), "After %d the plant is bare (%s)" % [int(pdef.gives_count), player.last_claw])
	note("gathered", session.combat.things_knocked)

	# Carry it home and drop it in the ring.
	await _mouth_to(grass.position)
	d.input.bite = true
	await wait_physics_frames(6)
	var held := items.carried_by(d.net_id)
	check(held != null and held.thing == &"dry_grass", "A bundle is picked up (%s)" % player.last_bite)
	if held != null:
		grass = held
	await _mouth_to(nest.position, true)
	d.input.bite = false
	await wait_physics_frames(4)
	await wait_for_falls()
	check(not items.items.has(grass.id), "Dropped in the ring, it leaves the world")
	check(int(nest.materials.get("dry_grass", 0)) == 1 and nesting.taken == 1, "and the nest holds it (%s)" % [nest.materials])
	var told := "\n".join(nesting.current_message())
	check(told.contains("The nest takes the dry grass"), "The player is told (%s)" % told)
	check(nest.comfort() > 0.0, "Comfort rises (%.2f)" % nest.comfort())

	# A horn is taken; a scale is not wanted by a fire nest.
	said = DebugConsole.execute("part horn earth")
	var horn := items.nearest(d.mouth(), 3.0, FoodItems.PARTS)
	check(horn != null and horn.part == &"horn", "A horn at the mouth (%s)" % said)
	await _bite_and_drop()
	check(int(nest.materials.get("horn", 0)) == 1 and horn != null and not items.items.has(horn.id), "The nest takes a horn (%s)" % [nest.materials])
	DebugConsole.execute("part scale earth")
	var scale := items.nearest(d.mouth(), 3.0, FoodItems.PARTS)
	await _bite_and_drop()
	check(scale != null and items.items.has(scale.id) and not nest.materials.has("scale"), "A scale stays on the ground")
	check("\n".join(nesting.current_message()).contains("wants no more scale"), "and the player is told the nest does not want it")
	if scale != null:
		session.remove_food(scale.id)

	# Everything it wants.
	check(DebugConsole.execute("nest give dry_grass 9").contains("took 5"), "nest give fills up to what it wants")
	DebugConsole.execute("nest give horn 1")
	DebugConsole.execute("nest give stick 2")
	check(nest.comfort() == 1.0 and is_equal_approx(nest.worth(), nest.quality), "With all it wants the nest is worth its whole place (%.2f)" % nest.worth())
	check(DebugConsole.execute("nest give stick").contains("wants no"), "and takes no more")
	check(DebugConsole.execute("nest status").contains("comfort 100 %"), "nest status says so")
	if World.has_visuals():
		await wait_physics_frames(2)
		var model := nesting.model_of(nest.id)
		check(model != null and model.parts_drawn == 2 and model.materials_hash == nest.materials.hash(), "The nest is drawn with what it holds")
	var saved: Array = nesting.to_save()["nests"]
	check((saved[0]["materials"] as Dictionary).get("dry_grass", 0) == 6, "The materials go into the save")
	var thing_record := session.make_thing(ThingDef.load_by_id(&"stick"), d.global_position + Vector3(8.0, 0.0, 0.0)).to_dict()
	check(thing_record["kind"] == "thing" and FoodItem.from_dict(thing_record).thing == &"stick", "A loose stick is saved with the items")
	await _shot("full", nest)


## Holds the nest key for `seconds`, then lets go.
func _press_nest(seconds: float) -> void:
	var d := dragon()
	d.input.nest = true
	await wait_seconds(seconds)
	d.input.nest = false
	await wait_physics_frames(3)


## Picks up what is at the mouth and lets it go again, after the cooldown.
func _bite_and_drop() -> void:
	var d := dragon()
	await wait_seconds(d.def.bite_cooldown + 0.2)
	d.input.bite = true
	await wait_physics_frames(6)
	d.input.bite = false
	await wait_physics_frames(4)
	await wait_for_falls()


## One claw strike, then waits out the cooldown.
func _claw() -> void:
	var d := dragon()
	d.input.claw = true
	await wait_physics_frames(3)
	d.input.claw = false
	await wait_seconds(d.def.claw_cooldown + 0.2)


## Moves the dragon so its mouth is over `point` (keeping what it carries).
func _mouth_to(point: Vector3, carrying: bool = false) -> void:
	var d := dragon()
	var offset := d.mouth() - d.global_position
	d.teleport(Vector3(point.x - offset.x, point.y + 1.0, point.z - offset.z))
	await wait_for_landing(20.0)
	await wait_physics_frames(3 if carrying else 1)


func _newest_thing(id: StringName) -> FoodItem:
	var best: FoodItem = null
	for item: FoodItem in world().items.items.values():
		if item.thing == id and (best == null or item.id > best.id):
			best = item
	return best


## The nearest plant giving `thing` round `centre` (out to 600 m), {} if none.
func _find_giver(centre: Vector3, thing: StringName) -> Dictionary:
	var finder := main().session.combat.givers
	for ring in 10:
		var r := ring * 60.0
		var steps := maxi(1, ring * 6)
		var best := {}
		for i in steps:
			var a := TAU * i / steps
			var p := centre + Vector3(cos(a) * r, 0.0, sin(a) * r)
			p.y = world().shape.height_at(p.x, p.z)
			for plant: Dictionary in finder.within(p, 60.0):
				if (plant["def"] as FloraDef).gives == thing and absf((plant["position"] as Vector3).y - p.y) < 3.0 \
						and (best.is_empty() or (plant["position"] as Vector3).distance_to(centre) < (best["position"] as Vector3).distance_to(centre)):
					best = plant
		if not best.is_empty():
			return best
	return {}


func _shot(label: String, nest: BuiltNest) -> void:
	if is_headless():
		return
	var d := dragon()
	d.teleport(nest.position + Vector3(12.0, 1.0, 0.0), PI * 0.5)
	await wait_for_landing(10.0)
	var cam := camera()
	cam.global_position = nest.position + Vector3(4.0, 6.5, 6.0)
	cam.aim_at(nest.position)
	await wait_seconds(0.8)
	dragon()
