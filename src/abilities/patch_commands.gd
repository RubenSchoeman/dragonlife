class_name PatchCommands
extends RefCounted
## Debug console commands for ground patches (docs/design/kin.md, "Part b").

const USAGE := "patch [<id> [m ahead]] | list | clear | limit <patches>"


static func register(session: Session) -> void:
	DebugConsole.register("patch", func(a: PackedStringArray) -> String:
		return PatchCommands.run(session, a),
		"%s: show the patches; lay a patch (frost, ice, …) on the land or water in front of you (default 6 m); list the kinds; take every patch away; set how many may lie at once (default %d; server)" % [
				USAGE, PatchField.MAX_PATCHES])


static func run(session: Session, a: PackedStringArray) -> String:
	var patches := session.patches
	if patches.field == null:
		return "No world yet"
	var field := patches.field
	var what := a[0] if a.size() >= 1 else ""
	match what:
		"":
			var b := session.local_body
			var here := ""
			if b != null:
				var under := field.at(b.global_position + Vector3.UP * 0.3, 0.5)
				var ids := PackedStringArray()
				for s in under:
					ids.append(String(s.def.id))
				here = "; here: %s, slow x%.2f, on ice %s, ice colliders %d" % [
						", ".join(ids) if not ids.is_empty() else "none", field.slow_at(b.global_position + Vector3.UP * 0.3, 0.5),
						str(field.ice_at(b.global_position) != null), patches.ice.count()]
			return field.describe() + here
		"list":
			var out := PackedStringArray()
			for def: PatchDef in ContentRegistry.all("patches"):
				out.append("%s (r %.1f m, %.0f s%s%s%s%s)" % [def.id, def.radius, def.seconds,
						", slow x%.2f" % def.slow if def.slow < 1.0 else "",
						", %.0f/s" % def.damage_per_second if def.damage_per_second > 0.0 else "",
						", walkable" if def.walkable else "", ", blocks fire" if def.blocks_fire else ""])
			return "\n".join(out)
	if not session.is_server():
		return "Only the server lays patches"
	match what:
		"clear":
			var n := field.patches.size()
			field.clear()
			return "Took away %d patches" % n
		"limit":
			if a.size() < 2 or not a[1].is_valid_int():
				return "Usage: " + USAGE
			field.max_patches = clampi(a[1].to_int(), 1, 5000)
			return "At most %d patches" % field.max_patches
	var def := PatchDef.load_by_id(StringName(what))
	if def == null:
		return "Unknown patch '%s' (patch list)" % what
	var b := session.local_body
	if b == null:
		return "No local body"
	var dist := clampf(a[1].to_float(), 0.0, 200.0) if a.size() >= 2 and a[1].is_valid_float() else 6.0
	var yaw := b.heading()
	var p := b.global_position + Vector3(-sin(yaw), 0.0, -cos(yaw)) * dist
	var hit := patches.surface_hit(Vector3(p.x, maxf(p.y, TerrainShape.SEA_LEVEL) + 30.0, p.z), Vector3.DOWN, 300.0)
	if hit.is_empty():
		return "Found no ground %.0f m ahead" % dist
	var water := bool(hit[1])
	if def.walkable and not water:
		return "%s lies only on water" % def.id
	var s := patches.lay(def, hit[0], water, b.net_id if b is Dragon else 0)
	return "Patch %d: %s at %s%s, %.0f s left" % [s.id, def.id, str((hit[0] as Vector3).snapped(Vector3.ONE * 0.1)),
			" (on water)" if water else "", s.ends - session.server_seconds()]
