class_name JoinSetup
extends RefCounted
## The choices of the start menu's Join page (address, your name, dragon
## type) and the client game they make. Plain data; see docs/design/menus.md.

var address_text := ""
var player_name := "Dragon"
var dragon_type := &"fire"
## Play as a dragon or a human (NetConfig.BODY_KINDS).
var body_kind := &"dragon"


## What stops joining, or "".
func problem() -> String:
	var a := NetConfig.parse_address(address_text)
	if not (a["error"] as String).is_empty():
		return a["error"]
	if player_name.strip_edges().is_empty():
		return "Give your dragon a name"
	if player_name.strip_edges().length() > GameSetup.MAX_PLAYER_NAME:
		return "Your name is too long (at most %d letters)" % GameSetup.MAX_PLAYER_NAME
	if ContentRegistry.get_def("dragons", dragon_type) == null:
		return "Unknown dragon type %s" % dragon_type
	if not NetConfig.BODY_KINDS.has(body_kind):
		return "Unknown body %s" % body_kind
	return ""


## The client game (the server decides the world; a client saves nothing).
func to_config() -> NetConfig:
	var a := NetConfig.parse_address(address_text)
	var c := NetConfig.new()
	c.mode = NetConfig.Mode.CLIENT
	c.address = a["address"]
	c.port = a["port"]
	c.player_name = player_name.strip_edges()
	c.dragon_type = dragon_type
	c.body_kind = body_kind
	c.save_name = ""
	return c
