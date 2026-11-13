class_name VitalsCommands
extends RefCounted
## Debug console commands for vitals (health, food, water, stamina, energy).
## They act on the local player's dragon; changing vitals is server only.


static func register(session: Session) -> void:
	DebugConsole.register("vitals", func(_a: PackedStringArray) -> String:
		var v := session.local_vitals()
		return "no local dragon" if v == null else v.describe(),
		"Show the player's health, food, water, stamina and energy")

	DebugConsole.register("setvital", func(a: PackedStringArray) -> String:
		var v := _server_vitals(session)
		if v == null:
			return "Only the server can change vitals (and it needs a local dragon)"
		if a.size() < 2 or v.stat(a[0]) == null or not a[1].is_valid_float():
			return "usage: setvital <%s> <value>" % "|".join(Vitals.STATS)
		v.stat(a[0]).set_value(a[1].to_float())
		if a[0] == "stamina" and v.stamina.is_empty():
			v.exhausted = true
		return v.describe(),
		"setvital <stat> <value>: set one of the player's vitals (server)")


## The local player's real vitals, or null on a client.
static func _server_vitals(session: Session) -> Vitals:
	if not session.is_server():
		return null
	return session.local_vitals()
