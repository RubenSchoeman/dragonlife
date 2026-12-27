class_name FireCommands
extends RefCounted
## Debug console commands for wildfire (docs/design/abilities.md, "Wildfire").

const USAGE := "fire [ground|tree [m ahead]] | [max <plants a blaze>] | [grass <patches a blaze>] | [limit <fires at once>] | [spread <ratio>] | [burn <ratio>] | [douse [radius]] | [knock [m ahead]] | [clear]"


static func register(session: Session) -> void:
	DebugConsole.register("fire", func(a: PackedStringArray) -> String:
		return FireCommands.run(session, a),
		"%s: show the fires; light burning ground or the nearest flammable plant in front of you; set how many plants one blaze may light (default %d), how many patches of grass it may burn (%d), how many fires may burn at once (%d), how readily fire spreads and how long it burns (ratios, 1 = normal); put out fires round you; knock the plants down where a rock would land (gone %.1f in-game days); put out all, grow burnt plants back and clear the charred ground (server)" % [
				USAGE, FireRules.MAX_BLAZE, FireRules.MAX_BLAZE_GRASS, FireRules.MAX_FIRES, FireRules.KNOCKED_DAYS])


static func run(session: Session, a: PackedStringArray) -> String:
	var fires := session.fires
	if fires.field == null:
		var v := fires.view
		return "Only the server keeps the fires%s" % ("" if v == null else " (%d drawn here, %d flames, %d burnt trunks)" % [v.fires.size(), v.flame_count(), v.char_count()])
	var field := fires.field
	var b := session.local_body
	var what := a[0] if a.size() >= 1 else ""
	var num := a[1].to_float() if a.size() >= 2 and a[1].is_valid_float() else NAN
	match what:
		"":
			return field.describe()
		"ground", "tree":
			if b == null:
				return "No local body"
			var dist := clampf(num, 0.0, 200.0) if not is_nan(num) else 8.0
			var yaw := b.heading()
			var p := b.global_position + Vector3(-sin(yaw), 0.0, -cos(yaw)) * dist
			p.y = session.world.shape.height_at(p.x, p.z)
			var s := fires.light_at(p, what == "tree", 10.0)
			if s == null:
				return "Nothing caught %.0f m ahead (%s)" % [dist, "no flammable plant within 10 m, or at a limit" if what == "tree" else "at the limit"]
			return "Fire %d: %s at %s, burns %.0f s, %d plants near it can catch" % [s.id,
					("a burning " + String(s.flora_id)) if s.is_plant() else "burning ground", str(s.position.snapped(Vector3.ONE * 0.1)),
					s.ends - s.started, s.neighbours.size()]
		"max":
			if is_nan(num):
				return "usage: fire max <plants one blaze may light> (now %d)" % field.max_blaze
			field.max_blaze = clampi(int(num), 0, 100000)
			return "One blaze may light %d plants" % field.max_blaze
		"grass":
			if is_nan(num):
				return "usage: fire grass <patches of grass one blaze may burn> (now %d)" % field.max_grass
			field.max_grass = clampi(int(num), 0, 100000)
			return "One blaze may burn %d patches of grass" % field.max_grass
		"limit":
			if is_nan(num):
				return "usage: fire limit <fires burning at once> (now %d)" % field.max_fires
			field.max_fires = clampi(int(num), 1, 100000)
			return "At most %d fires at once" % field.max_fires
		"spread":
			if is_nan(num):
				return "usage: fire spread <ratio> (now %.2f; 0 = never spreads)" % field.spread_ratio
			field.spread_ratio = clampf(num, 0.0, 20.0)
			return "Fire spreads x%.2f" % field.spread_ratio
		"burn":
			if is_nan(num):
				return "usage: fire burn <ratio> (now %.2f)" % field.burn_ratio
			field.burn_ratio = clampf(num, 0.05, 20.0)
			return "New fires burn x%.2f as long" % field.burn_ratio
		"knock":
			if b == null:
				return "No local body"
			var kd := clampf(num, 0.0, 200.0) if not is_nan(num) else 8.0
			var ky := b.heading()
			var kp := b.global_position + Vector3(-sin(ky), 0.0, -cos(ky)) * kd
			kp.y = session.world.shape.height_at(kp.x, kp.z)
			return "Knocked down %d plants %.0f m ahead" % [fires.knock(kp, 2.0), kd]
		"douse":
			if b == null:
				return "No local body"
			var r := clampf(num, 1.0, 2000.0) if not is_nan(num) else 30.0
			return "Put out %d fires within %.0f m" % [fires.douse(b.global_position, r), r]
		"clear":
			var n := field.fires.size()
			field.clear()
			return "Put out %d fires; burnt plants grow back, the charred ground is gone" % n
	return "usage: " + USAGE
