extends AbilityScenario
## Phase 27: the farm store and broken farms at the fort's farm (seed 1).
## The console fills the store with eggs, milk and wool; an adult fire
## dragon burns the barn down (broken, not solid, in the save record),
## stands in it and eats the eggs and the milk, most filling first, while
## the wool stays. A water jet then washes a pen's gate away and the pen's
## animals are gone. See docs/design/farms.md, "Phase 27".
const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const TAGS := []

const DRAGON_TYPE := &"fire"


func timeout_seconds() -> float:
	return 240.0


func wants_farms() -> bool:
	return true


func run() -> void:
	var w := world()
	var d := dragon()
	var s := session()
	DebugConsole.execute("grow adult")
	check(await wait_for_landing(60.0), "The dragon lands after spawning")
	var site := w.farm_sites().nearest(d.global_position, FarmCommands.LOOK)
	check(site != null, "A farm near the start")
	if site == null:
		return
	note("site", site.describe())
	var l := site.layout()
	var fb := s.farm_buildings
	DebugConsole.execute("tpfarm %s gate" % site.id)
	check(await wait_for_landing(20.0), "Lands by the gate")
	await wait_seconds(1.0)
	var work := s.fauna.farm_work.work_of(site)

	# The store, filled by the console.
	work.store.goods.clear()
	for line in ["store add eggs 2 %s", "store add milk 2 %s", "store add wool 5 %s"]:
		note(line.split(" ")[2], DebugConsole.execute(line % site.id))
	note("store_cmd", DebugConsole.execute("store %s" % site.id))
	check(work.store.units(&"eggs") == 2.0 and work.store.units(&"milk") == 2.0 and work.store.units(&"wool") == 5.0,
			"`store add` fills the store (%s)" % work.store.describe())
	# Coin and prices (Phase 29): the purse and the price list by console.
	var prices := DebugConsole.execute("prices %s" % site.id)
	note("prices_cmd", prices)
	check(prices.contains("coin") and prices.contains("wheat") and prices.contains("buy"), "`prices` lists the farm's goods and purse")
	note("coin_cmd", DebugConsole.execute("coin 123 %s" % site.id))
	check(work.store.coin == 123, "`coin` sets the purse (%d)" % work.store.coin)
	var castle_prices := DebugConsole.execute("prices %s" % site.castle_id)
	note("castle_prices_cmd", castle_prices)
	check(castle_prices.contains("castle %s" % site.castle_id), "`prices` works for the castle too")
	# Castle food (Phase 29 task 2): its soldiers' need and its start stock.
	var food := DebugConsole.execute("castle food %s" % site.castle_id)
	note("castle_food_cmd", food)
	check(food.contains("food a day") and food.contains("lasts"), "`castle food` shows the need and how long the store lasts")
	var hunger := DebugConsole.execute("castle hunger 0.5 %s" % site.castle_id)
	note("castle_hunger_cmd", hunger)
	check(hunger.contains("fed 0.50"), "`castle hunger` sets how well fed it is")
	DebugConsole.execute("castle hunger 1 %s" % site.castle_id)
	# Rent (Phase 29 task 3): a day's rent from the farm's purse to its castle.
	var castle_coin := s.fauna.garrisons.store_of(site.castle_id).coin
	var rent := DebugConsole.execute("farm rent %s" % site.id)
	note("farm_rent_cmd", rent)
	check(work.store.coin == 123 - work.rent and s.fauna.garrisons.store_of(site.castle_id).coin == castle_coin + work.rent,
			"`farm rent` moves a day's rent to the castle (%s)" % rent)
	var info := DebugConsole.execute("farm info %s" % site.id)
	check(info.contains("paid rent %d" % work.rent), "`farm info` shows the rent paid today")

	# A dragon at the door of a standing barn is too big to get in.
	var player := player()
	var door := site.transform() * l.barn_door
	await _stand(site, l.barn_door + _out(l.barn_door, l.barn) * 3.0, -_out(l.barn_door, l.barn))
	DebugConsole.execute("setvital food 10")
	d.input.eat = true
	await wait_seconds(0.5)
	d.input.eat = false
	note("door_feed", player.last_feed)
	check(not player.last_feed.begins_with("store"), "An adult cannot get into a standing barn (%s)" % player.last_feed)

	# Fire burns the barn down.
	var out := _out(l.barn_door, l.barn)
	await _stand(site, l.barn_door + out * 6.0, -out)
	var centre := site.transform() * l.barn.bounds.get_center()
	aim_at(centre)
	var t := 0.0
	while t < 25.0 and not site.broken.has(l.barn.index):
		d.vitals.energy.fill()
		await breathe(1.0)
		t += 1.0
	note("burn_seconds", t)
	note("walls_cmd", DebugConsole.execute("farm walls %s" % site.id))
	check(site.broken.has(l.barn.index), "The barn burns down (%.0f s)" % t)
	check(t <= 16.0, "in about 10 s of fire (%.0f)" % t)
	check(not FarmStrike.solid_at(site, centre), "A broken barn is not solid")
	var view := w.farm_layer.view_of(site.id)
	check(view != null and view.body.get_child_count() == FarmMeshes.collision_boxes(site).size() + FarmMeshes.collision_hulls(site).size(),
			"The farm's shape was rebuilt without it")
	var saved := {}
	fb.add_to_save(saved)
	check((saved.get(String(site.id), {}) as Dictionary).has("walls"), "The broken barn is in the save record")
	if not is_headless():
		var cam := camera()
		cam.global_position = centre + site.transform().basis * (out * 16.0) + Vector3.UP * 9.0
		cam.aim_at(centre)
		await wait_seconds(2.0)

	# In the broken barn the dragon eats the store, most filling first.
	var long_x := l.barn.bounds.size.x >= l.barn.bounds.size.z
	var along := Vector3(1, 0, 0) if long_x else Vector3(0, 0, 1)
	var stand := l.barn.bounds.get_center() - along * (l.barn.bounds.size.x if long_x else l.barn.bounds.size.z) * 0.3
	await _stand(site, Vector3(stand.x, 0.0, stand.z), along)
	DebugConsole.execute("setvital food 10")
	var food0 := d.vitals.food.value
	var seen := {}
	d.input.eat = true
	t = 0.0
	while t < 40.0 and (work.store.units(&"eggs") > 0.0 or work.store.units(&"milk") > 0.0):
		await wait_seconds(0.25)
		t += 0.25
		seen[player.last_feed] = seen.get(player.last_feed, t)
	await wait_seconds(0.5)
	d.input.eat = false
	note("feeds", seen)
	note("store_after", work.store.describe())
	check(seen.has("store:eggs") and seen.has("store:milk"), "It eats the eggs and the milk (%s)" % str(seen.keys()))
	check(seen.has("store:eggs") and seen.has("store:milk") and float(seen["store:eggs"]) < float(seen["store:milk"]), "eggs (more filling) first")
	check(work.store.units(&"eggs") == 0.0 and work.store.units(&"milk") == 0.0, "Eggs and milk eaten up (%.1f s)" % t)
	check(work.store.units(&"wool") == 5.0, "The wool stays")
	check(player.last_feed == "store:empty", "Nothing edible left (%s)" % player.last_feed)
	var want := 2.0 * GoodDef.by_id(&"eggs").value() + 2.0 * GoodDef.by_id(&"milk").value()
	note("food_gained", d.vitals.food.value - food0)
	check(d.vitals.food.value - food0 > want * 0.8, "Food up by what was eaten (%.1f of %.1f)" % [d.vitals.food.value - food0, want])
	check(work.differs() and (work.to_save()["store"] as Dictionary).get("wool", 0.0) == 5.0, "The store is saved as it is")
	if not is_headless():
		await screenshot("store_raid")

	# A water jet washes a pen's gate away: its animals are gone.
	var pen := l.pens[0]
	var gate: CastleSegment = null
	for i in pen.segments:
		if l.segments[i].kind == &"pen_gate":
			gate = l.segments[i]
	check(gate != null, "The pen has a gate")
	if gate == null:
		return
	DebugConsole.execute("ability water_jet")
	var g := gate.bounds.get_center()
	var away := Vector3(g.x - pen.rect.get_center().x, 0.0, g.z - pen.rect.get_center().y).normalized()
	await _stand(site, Vector3(g.x, 0.0, g.z) + away * 6.0, -away)
	aim_at(site.transform() * g)
	t = 0.0
	while t < 30.0 and not site.broken.has(gate.index):
		d.vitals.energy.fill()
		await breathe(1.0)
		t += 1.0
	note("wash_seconds", t)
	check(site.broken.has(gate.index), "The water jet washes the gate away (%.0f s)" % t)
	await wait_seconds(1.5)
	var herds := s.fauna.farm_animals.herds_of(site)
	check(herds.count(pen.kind) == 0, "The %s pen's animals are gone (%d left)" % [pen.kind, herds.count(pen.kind)])


## Outward from `seg`'s middle through local point `p` (flat, unit).
func _out(p: Vector3, seg: CastleSegment) -> Vector3:
	var c := seg.bounds.get_center()
	return Vector3(p.x - c.x, 0.0, p.z - c.z).normalized()


## Puts the dragon at local point `at` on the yard, facing local `dir`.
func _stand(site: FarmSite, at: Vector3, dir: Vector3) -> void:
	var d := dragon()
	var p := site.transform() * Vector3(at.x, 0.3, at.z)
	var wdir := site.transform().basis * dir
	d.global_position = p
	d.motion.velocity = Vector3.ZERO
	d.motion.yaw = atan2(-wdir.x, -wdir.z)
	d.rotation.y = d.motion.yaw
	d.input.look_yaw = d.motion.yaw
	d.input.look_pitch = 0.0
	await wait_for_landing(10.0)
	d.motion.yaw = atan2(-wdir.x, -wdir.z)
