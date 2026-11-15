extends Node
## Autoload UiSounds: a click for every button pressed in any menu (and the
## HUD), hooked up as buttons enter the tree, so no screen needs code for
## it. Nothing on a dedicated server (it has no buttons). See
## docs/design/polish.md.

const CLICK := &"ui_click"

## Clicks played (scenarios).
var clicks := 0

var _player: AudioStreamPlayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # menus work while paused
	if Cmdline.user_args().has("server"):
		return
	GameOptions.ensure_buses()
	_player = AudioStreamPlayer.new()
	_player.name = "Click"
	_player.bus = &"Effects"
	_player.max_polyphony = 2
	add_child(_player)
	get_tree().node_added.connect(_on_node_added)


func _on_node_added(node: Node) -> void:
	if node is BaseButton:
		var b := node as BaseButton
		if not b.pressed.is_connected(click):
			b.pressed.connect(click)


## Plays the click.
func click() -> void:
	if _player == null:
		return
	var stream := SoundBank.stream(CLICK, clicks)
	if stream == null:
		return
	_player.stream = stream
	_player.play()
	clicks += 1
