class_name PerfCommands
extends RefCounted
## Debug console command `perf`: where the time goes (PerfStats) plus the
## engine's own frame numbers.


static func register() -> void:
	DebugConsole.register("perf", func(a: PackedStringArray) -> String:
		if not a.is_empty() and a[0] == "reset":
			PerfStats.reset()
			return "Measuring from now"
		return "%s\nfps %d, process %.2f ms, physics %.2f ms, draw calls %d, objects %d, primitives %d" % [
			PerfStats.describe(),
			Engine.get_frames_per_second(),
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)],
		"perf [reset]: time per part of the game (ms per second) since the last reset; reset starts again")
