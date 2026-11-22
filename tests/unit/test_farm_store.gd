extends GutTest
## FarmStore: a farm's goods up to its capacity, the most filling eaten
## first, and its save (docs/design/farms.md, "Phase 27", task 2).


func test_add_up_to_capacity_and_take() -> void:
	var st := FarmStore.new(10)
	assert_eq(st.add(&"wheat", 6), 6.0)
	assert_eq(st.add(&"milk", 6), 4.0, "only room for 4 more")
	assert_eq(st.space(), 0.0)
	assert_eq(st.add(&"eggs", 1), 0.0, "a full store turns goods away")
	assert_eq(st.take(&"wheat", 2), 2.0)
	assert_eq(st.units(&"wheat"), 4.0)
	assert_eq(st.take(&"milk", 9), 4.0, "no more than there is")
	assert_false(st.goods.has(&"milk"), "a good taken to nothing is gone")
	assert_eq(st.take(&"wool", 1), 0.0)
	assert_eq(st.add(&"wheat", -3), 0.0, "nothing negative")
	assert_eq(st.total(), 4.0)


func test_bites_take_the_most_filling_first_and_never_wool() -> void:
	var st := FarmStore.new(100)
	st.add(&"wool", 5)
	st.add(&"milk", 2)
	st.add(&"eggs", 1)
	assert_eq(st.edible(), [&"eggs", &"milk"] as Array[StringName], "eggs (16 a unit) before milk (12)")
	# Eggs: 2 portions a unit. One portion is half a basket.
	var got := st.bite(1.0)
	assert_eq(got[0], &"eggs")
	assert_almost_eq(float(got[1]), 1.0, 0.0001)
	assert_almost_eq(st.units(&"eggs"), 0.5, 0.0001, "half a basket left")
	got = st.bite(5.0)
	assert_eq(got[0], &"eggs")
	assert_almost_eq(float(got[1]), 1.0, 0.0001, "only what was left of the eggs")
	assert_false(st.goods.has(&"eggs"))
	var eaten := 0.0
	for i in 20:
		eaten += float(st.bite(1.0)[1])
	assert_almost_eq(eaten, 6.0, 0.0001, "two pails: 6 portions")
	assert_eq(st.bite(1.0), [&"", 0.0], "nothing edible left")
	assert_eq(st.units(&"wool"), 5.0, "wool stays")
	assert_almost_eq(st.food_value(), 0.0, 0.0001)


func test_save_round_trip_drops_bad_entries() -> void:
	var st := FarmStore.new(20)
	st.add(&"wheat", 8)
	st.add(&"milk", 2.5)
	var back := FarmStore.new(20)
	back.from_save(st.to_save())
	assert_eq(back.goods, st.goods)
	back.from_save({"wheat": 30, "gold": 5, "eggs": -1, "milk": "x"})
	assert_eq(back.goods, {&"wheat": 20.0}, "unknown, negative and bad entries dropped; capped")
	back.from_save(null)
	assert_true(back.is_empty())


func test_farm_work_fills_its_store() -> void:
	var w := FarmWork.new()
	w.store.capacity = 5
	assert_eq(w.store_add(&"wheat", 4), 4.0)
	assert_true(w.touched)
	var v := w.version
	assert_eq(w.store_add(&"wheat", 4), 1.0, "a full store wastes the rest")
	assert_gt(w.version, v)
	assert_eq(w.store_bite(1.0)[0], &"wheat")
	assert_eq(w.to_save()["store"], {"wheat": 4.5})
	var off := FarmWork.new()
	off.store_add(&"milk", 1, false)
	assert_false(off.touched, "the off-screen work-out leaves a farm untouched")


func _make_farm() -> FarmSite:
	var f := FarmSite.new()
	f.def = FarmDef.by_id(&"farm")
	f.id = &"t/0"
	f.centre = Vector3(5, 2.0, 8)
	f.base = 2.0
	f.footprint = FarmSites.YARD
	f.yaw = -0.3
	f.layout_seed = 31
	return f


func test_where_a_dragon_gets_at_the_store() -> void:
	var f := _make_farm()
	var l := f.layout()
	var xf := f.transform()
	var big := DragonDef.new()
	big.body_length = 5.0
	var small := DragonDef.new()
	small.body_length = 1.2
	small.leg_length = 0.6
	small.body_radius = 0.3
	assert_false(StoreRaid.fits_door(DragonDef.new()), "an adult's back is too high")
	var door := xf * (l.barn_door + Vector3(0, 0.8, 0))
	var inside := xf * Vector3(l.barn.bounds.get_center().x, 1.0, l.barn.bounds.get_center().z)
	assert_false(StoreRaid.at_store(f, door, big), "a big dragon does not fit the door")
	assert_true(StoreRaid.at_store(f, door, small), "a small one goes in by the door")
	assert_false(StoreRaid.at_store(f, inside, big), "a standing barn is shut")
	assert_false(StoreRaid.at_store(f, door + Vector3(0, 6, 0), small), "not from above the yard")
	f.set_broken(l.barn.index)
	assert_true(StoreRaid.at_store(f, inside, big), "a broken barn is open to any dragon")
	var yard := xf * Vector3(0, 1.0, 0)
	assert_false(StoreRaid.at_store(f, yard, big), "not from the middle of the yard")
