class_name PerfStats
extends RefCounted
## Time spent per named part of the game (server systems, the dragons'
## physics, flora, sound…), for the performance pass, the `perf` console
## command and the perf scenarios. Callers measure with
## `Time.get_ticks_usec()` and hand the microseconds to `add()`; the cost is
## two clock reads per part per frame.
##
## `report()` gives each part's calls, average and worst call, and its load:
## milliseconds spent per second of wall time since the last `reset()`. A
## part's load against the frame budget is what the pass compares
## (16.6 ms per frame at 60 fps = 1000 ms per second).

static var _sum := {}
static var _max := {}
static var _calls := {}
## section -> microseconds spent since the frame mark (`frame_parts()`).
static var _frame := {}
static var _since_usec := 0


## Adds one call of `section` that took `usec` microseconds.
static func add(section: StringName, usec: int) -> void:
	if _since_usec == 0:
		_since_usec = Time.get_ticks_usec()
	_sum[section] = int(_sum.get(section, 0)) + usec
	_calls[section] = int(_calls.get(section, 0)) + 1
	_frame[section] = int(_frame.get(section, 0)) + usec
	if usec > int(_max.get(section, 0)):
		_max[section] = usec


## Measures `since_usec` up to now into `section` (`var t :=
## Time.get_ticks_usec()` before the work).
static func since(section: StringName, since_usec: int) -> void:
	add(section, Time.get_ticks_usec() - since_usec)


## What each part spent since the last call (one frame when called once per
## frame), and starts the next frame's count.
static func frame_parts() -> Dictionary:
	var out := _frame
	_frame = {}
	return out


static func reset() -> void:
	_frame.clear()
	_sum.clear()
	_max.clear()
	_calls.clear()
	_since_usec = Time.get_ticks_usec()


## Seconds measured since the last reset.
static func seconds() -> float:
	if _since_usec == 0:
		return 0.0
	return maxf((Time.get_ticks_usec() - _since_usec) / 1000000.0, 0.000001)


## section -> {calls, avg_us, max_us, ms_per_s}; `seconds` overrides the
## measured span (tests).
static func report(span_seconds: float = -1.0) -> Dictionary:
	var secs := span_seconds if span_seconds > 0.0 else seconds()
	var out := {}
	for section: StringName in _sum:
		var total := int(_sum[section])
		var calls := int(_calls[section])
		out[String(section)] = {
			"calls": calls,
			"avg_us": snappedf(float(total) / maxi(calls, 1), 0.1),
			"max_us": int(_max.get(section, 0)),
			"ms_per_s": snappedf(total / 1000.0 / maxf(secs, 0.000001), 0.01),
		}
	return out


## One part's load (ms per second), 0 when it was never measured.
static func load_of(section: StringName, span_seconds: float = -1.0) -> float:
	var r: Dictionary = report(span_seconds).get(String(section), {})
	return float(r.get("ms_per_s", 0.0))


## The report as text lines, heaviest first.
static func describe(span_seconds: float = -1.0) -> String:
	var r := report(span_seconds)
	var names: Array = r.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return r[a]["ms_per_s"] > r[b]["ms_per_s"])
	var lines := PackedStringArray(["%.1f s measured; ms per second (of 1000), average and worst call (µs):" % (span_seconds if span_seconds > 0.0 else seconds())])
	for n: String in names:
		var e: Dictionary = r[n]
		lines.append("  %-18s %7.2f ms/s  avg %7.1f  max %6d  (%d calls)" % [n, e["ms_per_s"], e["avg_us"], e["max_us"], e["calls"]])
	return "\n".join(lines)
