extends SceneTree

# Windowed capture of the mobile semi-auto move scheme in the REAL running game.
# MUST run non-headless so there is a real framebuffer AND the input pipeline is live:
#   godot --path Game --script res://scripts/tools/screenshot_automove.gd
# Boots Main.tscn, lets the intro settle, injects ONE forward swipe, then captures a
# burst of frames while the hero cruises forward on its own. Prints the hero row (cz)
# at each shot so the console alone proves the continuous movement.

const SWIPE_AT := 70          # frame to inject the swipe (after the intro reveal)
const SHOTS := [65, 95, 125, 155, 185]

var _frame := 0
var _done := false
var _swiped := false
var _player: Node = null

static func _shot_dir() -> String:
	var env := OS.get_environment("NORDIC_SHOT_DIR")
	if not env.is_empty():
		return env
	return ProjectSettings.globalize_path("res://build/screenshots")

func _initialize() -> void:
	change_scene_to_file("res://Main.tscn")
	RenderingServer.frame_post_draw.connect(_on_post_draw)

# Duck-typed lookup (no `Player` class_name reference): naming Player at parse time
# would drag its AudioManager-autoload compile chain into --script mode, where autoloads
# aren't set up yet, and the whole script fails to load. is_auto_moving() is unique to Player.
func _find_player(n: Node) -> Node:
	if n.has_method("is_auto_moving"):
		return n
	for c in n.get_children():
		var r := _find_player(c)
		if r != null:
			return r
	return null

func _on_post_draw() -> void:
	_frame += 1
	if _player == null and current_scene != null:
		_player = _find_player(current_scene)
	if not _swiped and _frame >= SWIPE_AT:
		_swiped = true
		# Force semi-auto move ON for this capture. The runtime default is now MANUAL
		# (one hop per gesture), and GameManager._ready restored the flag from the save at
		# boot, so set it here — after boot, before the swipe — or the injected swipe would
		# only hop once and this cruise-capture tool would silently shoot a stationary hero.
		GameConfig.auto_move_enabled = true
		var press := InputEventScreenTouch.new()
		press.pressed = true
		press.index = 0
		press.position = Vector2(540, 1400)
		Input.parse_input_event(press)
		var drag := InputEventScreenDrag.new()
		drag.index = 0
		drag.position = Vector2(540, 1200)  # 200px up (screen -y) = forward swipe
		Input.parse_input_event(drag)
		var rel := InputEventScreenTouch.new()
		rel.pressed = false
		rel.index = 0
		rel.position = Vector2(540, 1200)
		Input.parse_input_event(rel)
		print("[automove] swipe injected at frame ", _frame)
	if _frame in SHOTS:
		var cz_str := str(_player.cz) if _player != null else "?"
		var img := get_root().get_texture().get_image()
		if img != null:
			var dir := _shot_dir()
			DirAccess.make_dir_recursive_absolute(dir)
			var path := "%s/automove_%d.png" % [dir, _frame]
			if img.save_png(path) == OK:
				print("[automove] frame ", _frame, " hero_cz=", cz_str, " saved ", img.get_size())
	if _frame >= SHOTS[SHOTS.size() - 1] + 5:
		_done = true

func _process(_delta: float) -> bool:
	return _done
