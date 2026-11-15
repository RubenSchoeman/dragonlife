class_name SoundCommands
extends RefCounted
## Debug console commands for sounds.


static func register(main: Main) -> void:
	DebugConsole.register("sound", func(a: PackedStringArray) -> String:
		if a.is_empty():
			var baked := 0
			for id in ContentRegistry.ids("sounds"):
				baked += 1 if SoundBank.is_baked(StringName(id)) else 0
			return "Sounds (%d, %d baked in %d ms): %s" % [ContentRegistry.ids("sounds").size(), baked,
					SoundBank.bake_msec, ", ".join(ContentRegistry.ids("sounds"))]
		if main.dragon == null:
			return "No dragon"
		var id := StringName(a[0])
		if not SoundDef.exists(id):
			return "No sound '%s' (type sound for the list)" % id
		var loud := clampf(float(a[1]), 0.0, 1.0) if a.size() > 1 else 1.0
		main.dragon.ensure_sounds().play(id, loud)
		return "Playing %s at the dragon" % id,
		"sound [id [loudness 0..1]]: list the sounds, or play one at the dragon")
	DebugConsole.register("ambience", func(a: PackedStringArray) -> String:
		var amb := main.ensure_ambience()
		if amb == null:
			return "No world"
		if a.size() > 1 and a[0] == "busy":
			amb.busy = maxf(float(a[1]), 0.0)
			return "Wildlife calls x%.1f" % amb.busy
		if not a.is_empty():
			if not SoundDef.exists(StringName(a[0])):
				return "No sound '%s' (type sound for the list)" % a[0]
			var at := amb.global_position if main.dragon == null else main.dragon.global_position
			amb.play_call(StringName(a[0]), at + Vector3(12.0, 4.0, 0.0))
			return "Calling %s 12 m away" % a[0]
		return amb.describe(),
		"ambience [id | busy <x>]: what the world sounds like here, play a call 12 m away, or make wildlife call x times as often")
