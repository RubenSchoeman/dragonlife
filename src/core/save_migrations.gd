class_name SaveMigrations
extends RefCounted
## Upgrades save files written by older versions of the game. Each save file
## carries a "format" number; for every format step there is one function
## here that turns version n into n + 1. Never edit a step once released;
## add a new one. See docs/design/digging.md (Saves).

## File kind -> steps; steps[i] upgrades format i + 1 to i + 2.
## Format 1 is the first, so there are no steps yet.
static var STEPS := {
	"world": [],
	"players": [],
	"entities": [],
	"edits": [],
}


## The current format of a file kind (1 + number of steps).
static func current(kind: String) -> int:
	return 1 + (STEPS.get(kind, []) as Array).size()


## Brings `data` (with a "format" key) up to the current format of `kind`.
## Returns {"data": Dictionary} or {"error": String}.
static func upgrade(kind: String, data: Dictionary) -> Dictionary:
	return run_steps(data, STEPS.get(kind, []), kind)


## The upgrade itself, with the steps given (testable with made-up steps).
static func run_steps(data: Dictionary, steps: Array, kind: String = "file") -> Dictionary:
	var latest := 1 + steps.size()
	var version := int(data.get("format", 0))
	if version < 1:
		return {"error": "%s has no format number" % kind}
	if version > latest:
		return {"error": "%s was saved by a newer version of the game (format %d, this game knows %d)" % [kind, version, latest]}
	var out := data.duplicate(true)
	while version < latest:
		out = (steps[version - 1] as Callable).call(out)
		version += 1
		out["format"] = version
	return {"data": out}
