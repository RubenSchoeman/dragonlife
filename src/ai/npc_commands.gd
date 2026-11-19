class_name NpcCommands
extends RefCounted
## Debug console commands for NPC dragons (server only: the server runs them).

const STILL_NAME := "Dragon"


static func register(session: Session) -> void:
	DebugConsole.register("npc", func(a: PackedStringArray) -> String:
		if not session.is_server() or session.world == null:
			return "Only the server knows about NPC dragons"
		if a.is_empty():
			var lines := PackedStringArray()
			for npc: NpcDragon in session.npcs.values():
				lines.append(npc.describe())
			return "No NPC dragons" if lines.is_empty() else "\n".join(lines)
		if a[0] == "clear":
			var gone := 0
			for npc: NpcDragon in session.npcs.values():
				if npc.kind == NpcDragon.KIND_STILL:
					session.remove_npc_dragon(npc.dragon.net_id)
					gone += 1
			return "Removed %d still NPC dragons" % gone
		var d := session.local_body
		var def := DragonDef.load_by_id(StringName(a[0]))
		if def == null or d == null:
			return "usage: npc [<%s> [%s] [distance] | clear] (needs a local body)" % ["|".join(ContentRegistry.ids("dragons")), "|".join(LifeCommands.stage_ids())]
		var stage := GrowthRules.by_id(StringName(a[1])) if a.size() >= 2 else GrowthRules.adult(GrowthRules.stages())
		if stage == null:
			return "Unknown stage %s (known: %s)" % [a[1], ", ".join(LifeCommands.stage_ids())]
		var dist := clampf(a[2].to_float(), 2.0, 500.0) if a.size() >= 3 and a[2].is_valid_float() else 12.0
		var yaw := d.heading()
		var made := spawn_still(session, def, stage, d.global_position + Vector3(-sin(yaw), 0.0, -cos(yaw)) * dist, yaw + PI)
		return "A still %s %s %.0f m in front of you (dragon %d, health %.0f); `npc` lists, `npc clear` removes" % [def.id, stage.id, dist, made.net_id, made.vitals.health.max_value],
		"npc [<species> [stage] [distance] | clear]: list NPC dragons, or put a still one in front of you to fight (server)")


## Puts an NPC dragon that only stands there on the ground at `at` (server).
static func spawn_still(session: Session, def: DragonDef, stage: GrowthStageDef, at: Vector3, yaw: float) -> Dragon:
	var d := session.add_npc_dragon(def, STILL_NAME, at, yaw, stage, NpcDragon.KIND_STILL)
	var npc := session.npc_of(d)
	npc.pilot = NpcPilot.new(d.def, WorldCreatureTerrain.new(session.world))
	npc.pilot.place(at, yaw, false)
	npc.show()
	return d
