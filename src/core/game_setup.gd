class_name GameSetup
extends RefCounted
## The choices of the start menu's New game page, and the game they make
## (a NetConfig). Plain data; see docs/design/menus.md.

## What a new world's lives may start as: the whole life, or grown.
const START_STAGES: Array[StringName] = [&"egg", &"adult"]
const MAX_PLAYER_NAME := 24
## Seeds are kept positive and within 31 bits.
const SEED_RANGE := 2147483647

var world_name := "World"
## Empty: a random seed. A number: that seed. Other text: a seed made from it.
var seed_text := ""
var player_name := "Dragon"
var dragon_type := &"fire"
## Play as a dragon or a human (NetConfig.BODY_KINDS).
var body_kind := &"dragon"
var start_stage := &"egg"
var creative := false
## A key of WorldSettings.PRESETS.
var difficulty := "normal"
## Others may join (the game is hosted on `port_text`; empty = the default).
var host := false
var port_text := ""


## The seed the text stands for; `random` is used when it is empty.
static func seed_from_text(text: String, random: int) -> int:
	var t := text.strip_edges()
	if t.is_empty():
		return posmod(random, SEED_RANGE - 1) + 1
	if t.is_valid_int():
		return int(t)
	# Same text, same world.
	return posmod(t.hash(), SEED_RANGE - 1) + 1


## What stops this game from starting, or "".
func problem() -> String:
	if SaveCatalog.clean_name(world_name).is_empty():
		return "Give the world a name"
	if player_name.strip_edges().is_empty():
		return "Give your dragon a name"
	if player_name.strip_edges().length() > MAX_PLAYER_NAME:
		return "Your name is too long (at most %d letters)" % MAX_PLAYER_NAME
	if ContentRegistry.get_def("dragons", dragon_type) == null:
		return "Unknown dragon type %s" % dragon_type
	if not NetConfig.BODY_KINDS.has(body_kind):
		return "Unknown body %s" % body_kind
	if not START_STAGES.has(start_stage):
		return "Unknown start %s" % start_stage
	if not WorldSettings.PRESETS.has(difficulty):
		return "Unknown difficulty %s" % difficulty
	return host_problem(host, port_text)


## What is wrong with a host choice, or "".
static func host_problem(p_host: bool, p_port_text: String) -> String:
	if p_host and NetConfig.port_from_text(p_port_text) < 0:
		return "The port is a number from 1 to 65535"
	return ""


## Makes `c` a hosted game on the typed port (or leaves it singleplayer).
static func apply_host(c: NetConfig, p_host: bool, p_port_text: String) -> NetConfig:
	if p_host:
		c.mode = NetConfig.Mode.HOST
		c.port = NetConfig.port_from_text(p_port_text)
	return c


## Difficulty ratios and creative mode for the new world.
func world_settings() -> Dictionary:
	var s := WorldSettings.new()
	s.apply_preset(difficulty)
	s.creative = creative
	return s.to_dict()


## The game these choices make (singleplayer, or hosted). `taken`: save folder names in
## use; `random`: the seed when none was typed.
func to_config(taken: PackedStringArray, random: int) -> NetConfig:
	var c := NetConfig.new()
	c.save_name = SaveCatalog.unique_name(SaveCatalog.clean_name(world_name), taken)
	c.world_seed = seed_from_text(seed_text, random)
	c.player_name = player_name.strip_edges()
	c.dragon_type = dragon_type
	c.body_kind = body_kind
	c.start_stage = start_stage
	c.world_settings = world_settings()
	return apply_host(c, host, port_text)
