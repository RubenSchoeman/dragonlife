extends GutTest
## Every four-legged animal's legs hang from hips inside its torso and reach
## the ground (owner request 2026-11-26: deer, horse, cow and others had a
## gap of 5-24 cm between leg and body). See docs/design/fauna.md.


func test_every_quadruped_has_its_hips_inside_the_torso() -> void:
	var seen := 0
	for def: FaunaDef in ContentRegistry.all("fauna"):
		if def.body != FaunaDef.QUADRUPED:
			continue
		seen += 1
		var m := CreatureMeshBuilder.build(def)
		var thick := maxf(def.height - def.leg_length, 0.2)
		var centre := Vector3(0.0, def.leg_length + thick * 0.5, 0.0)
		var radii := Vector3(thick * 0.48, thick * 0.5, def.length * 0.5 * 0.62)
		for hip: Vector3 in m["hips"]:
			var q := (hip - centre) / radii
			assert_lt(q.length_squared(), 0.9, "%s: a hip %s is inside the torso" % [def.id, hip])
		var aabb: AABB = (m["leg"] as Mesh).get_aabb()
		var hip0: Vector3 = m["hips"][0]
		assert_almost_eq(hip0.y + aabb.position.y, 0.0, 0.03, "%s: its leg reaches the ground" % def.id)
		assert_gt(aabb.end.y, 0.0, "%s: the leg's top reaches up into the body" % def.id)
	assert_gt(seen, 10, "all the four-legged kinds")
