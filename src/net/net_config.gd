class_name NetConfig
extends RefCounted
## How this process takes part in a game, from the command line (a menu sets
## it from Phase 12). See docs/design/networking.md.
##   (nothing)                  singleplayer: local server, no network
##   --host[=port]              server with a local player, others may join
##   --connect=ip[:port]        client
##   --server[=port]            dedicated server, no local player (run headless)
## Also --seed=<n> (server), --name=<text>, --dragon=<type id>.

enum Mode { SINGLEPLAYER, HOST, CLIENT, DEDICATED }

const DEFAULT_PORT := 24555
const MODE_NAMES: Array[String] = ["singleplayer", "host", "client", "dedicated"]

var mode := Mode.SINGLEPLAYER
var address := "127.0.0.1"
var port := DEFAULT_PORT
var world_seed := 1
var player_name := "Dragon"
var dragon_type := &"fire"
## Set when the command line could not be understood.
var error := ""


static func from_args(args: Dictionary) -> NetConfig:
	var c := NetConfig.new()
	c.world_seed = int(args.get("seed", "1"))
	c.player_name = str(args.get("name", "Dragon"))
	c.dragon_type = StringName(args.get("dragon", "fire"))
	var modes := 0
	if args.has("host"):
		c.mode = Mode.HOST
		c._read_port(args["host"])
		modes += 1
	if args.has("server"):
		c.mode = Mode.DEDICATED
		c._read_port(args["server"])
		modes += 1
	if args.has("connect"):
		c.mode = Mode.CLIENT
		var target: String = args["connect"]
		var colon := target.rfind(":")
		if colon != -1:
			c._read_port(target.substr(colon + 1))
			target = target.substr(0, colon)
		if target.is_empty() or target == "true":
			c.error = "--connect needs an address, e.g. --connect=127.0.0.1"
		c.address = target
		modes += 1
	if modes > 1:
		c.error = "Use only one of --host, --server and --connect"
	if args.has("port"):
		c._read_port(args["port"])
	return c


## This process runs the game rules (singleplayer, host, dedicated).
func is_server() -> bool:
	return mode != Mode.CLIENT


## This process has a player of its own (everything but a dedicated server).
func has_local_player() -> bool:
	return mode != Mode.DEDICATED


func mode_name() -> String:
	return MODE_NAMES[mode]


func _read_port(value: String) -> void:
	if value == "true" or value.is_empty():
		return
	if not value.is_valid_int() or int(value) < 1 or int(value) > 65535:
		error = "Bad port: %s" % value
		return
	port = int(value)
