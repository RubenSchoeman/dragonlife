class_name NetConfig
extends RefCounted
## How this process takes part in a game, from the command line or the start
## menu (GameSetup, SaveCatalog; docs/design/menus.md). See docs/design/networking.md.
##   (nothing)                  singleplayer: local server, no network
##   --host[=port]              server with a local player, others may join
##   --connect=ip[:port]        client
##   --server[=port]            dedicated server, no local player (run headless)
## Also --seed=<n> (server), --name=<text>, --dragon=<type id>,
## --body=dragon|human (what the player plays; docs/design/human_player.md),
## --save=<name> (server; default seed<n>, none in scenarios), --nosave,
## --testlevel (server: the flat test level, TestLevelShape; not saved
## unless --save is given), --cavelevel[=<n>] (server: cave test level n,
## default 1, CaveLevelShape; not saved unless --save is given),
## --start=<growth stage> (server: new players and new lives start at this
## stage; default egg, in its species' nest; scenarios default adult).

enum Mode { SINGLEPLAYER, HOST, CLIENT, DEDICATED }

const DEFAULT_PORT := 24555
## What a player may play (`body_kind`).
const BODY_KINDS: Array[StringName] = [&"dragon", &"human"]
const MODE_NAMES: Array[String] = ["singleplayer", "host", "client", "dedicated"]
## Command-line keys that start a game at once instead of the start menu.
const GAME_ARGS: Array[String] = ["host", "server", "connect", "scenario", "seed", "save", "nosave", "dragon", "start", "name", "body", "testlevel", "cavelevel"]

var mode := Mode.SINGLEPLAYER
var address := "127.0.0.1"
var port := DEFAULT_PORT
var world_seed := 1
var player_name := "Dragon"
var dragon_type := &"fire"
## What the local player plays: `PlayerBody.KIND_DRAGON` or `KIND_HUMAN`.
var body_kind := &"dragon"
## Growth stage new players (and every new life after a death) start at
## (server). Eggs and hatchlings start in the species' nest, others at the
## world spawn point.
var start_stage := &"egg"
## Save folder name under user://saves (server); empty = do not save.
var save_name := ""
## Set when the command line could not be understood.
var error := ""
## Difficulty ratios and creative mode for a new world (WorldSettings.to_dict;
## empty = the defaults). A loaded save keeps its own.
var world_settings := {}
## The command-line keys that were typed (empty from a menu). A loaded save
## gives the dragon type and start stage unless `dragon` / `start` were given.
var given := PackedStringArray()


## Whether the start menu should be shown: no game argument was given.
static func wants_menu(args: Dictionary) -> bool:
	for key in GAME_ARGS:
		if args.has(key):
			return false
	return true


static func from_args(args: Dictionary) -> NetConfig:
	var c := NetConfig.new()
	c.given = PackedStringArray(args.keys())
	c.world_seed = int(args.get("seed", "1"))
	if args.has("testlevel"):
		c.world_seed = TestLevelShape.SEED
	if args.has("cavelevel"):
		var n := str(args["cavelevel"])
		if n == "true" or n.is_empty():
			n = "1"
		if not n.is_valid_int() or int(n) < 1:
			c.error = "--cavelevel needs a number from 1, e.g. --cavelevel=3"
		c.world_seed = CaveLevelShape.seed_of(int(n))
	c.player_name = str(args.get("name", "Dragon"))
	c.dragon_type = StringName(args.get("dragon", "fire"))
	c.start_stage = StringName(args.get("start", "egg"))
	c.body_kind = StringName(args.get("body", "dragon"))
	if not BODY_KINDS.has(c.body_kind):
		c.error = "Unknown --body %s (dragon or human)" % c.body_kind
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
	if args.has("nosave"):
		c.save_name = ""
	elif args.has("save") and args["save"] != "true" and not str(args["save"]).is_empty():
		c.save_name = str(args["save"])
		if not c.save_name.is_valid_filename():
			c.error = "Bad save name: %s" % c.save_name
	elif not args.has("scenario") and not args.has("testlevel") and not args.has("cavelevel"):
		# Scenarios start fresh unless they ask for a save.
		c.save_name = "seed%d" % c.world_seed
	return c


## This process runs the game rules (singleplayer, host, dedicated).
func is_server() -> bool:
	return mode != Mode.CLIENT


## This process has a player of its own (everything but a dedicated server).
func has_local_player() -> bool:
	return mode != Mode.DEDICATED


func was_given(key: String) -> bool:
	return given.has(key)


func mode_name() -> String:
	return MODE_NAMES[mode]


func _read_port(value: String) -> void:
	if value == "true" or value.is_empty():
		return
	var p := port_from_text(value)
	if p < 0:
		error = "Bad port: %s" % value
		return
	port = p


## A port typed by a person: empty is the default port, -1 means it is not one.
static func port_from_text(text: String) -> int:
	var t := text.strip_edges()
	if t.is_empty():
		return DEFAULT_PORT
	if not t.is_valid_int() or int(t) < 1 or int(t) > 65535:
		return -1
	return int(t)


## An address typed by a person, `host[:port]`: {address, port, error}.
## A bracketed IPv6 address may carry a port ("[::1]:25000").
static func parse_address(text: String) -> Dictionary:
	var t := text.strip_edges()
	var out := {"address": t, "port": DEFAULT_PORT, "error": ""}
	if t.is_empty():
		out["error"] = "Give the address of the game to join"
		return out
	var port_text := ""
	if t.begins_with("["):
		var close := t.find("]")
		if close == -1:
			out["error"] = "Bad address: %s" % t
			return out
		out["address"] = t.substr(1, close - 1)
		var rest := t.substr(close + 1)
		if rest.begins_with(":"):
			port_text = rest.substr(1)
		elif not rest.is_empty():
			out["error"] = "Bad address: %s" % t
			return out
	elif t.count(":") == 1:
		out["address"] = t.get_slice(":", 0)
		port_text = t.get_slice(":", 1)
		if port_text.is_empty():
			out["error"] = "Give a port after the colon, or leave the colon out"
			return out
	if (out["address"] as String).is_empty() or (out["address"] as String).contains(" "):
		out["error"] = "Bad address: %s" % t
		return out
	if not port_text.is_empty():
		var p := port_from_text(port_text)
		if p < 0:
			out["error"] = "Bad port: %s" % port_text
			return out
		out["port"] = p
	return out
