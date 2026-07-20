extends SceneTree

# Windowed capture of Gangnam Crash!! (KitCrash.tscn) for visual evidence.
# MUST run non-headless so there is a real framebuffer to read back:
#   godot --path Game --script res://scripts/tools/screenshot_kitcrash.gd
# The capture drives the normal screen phases, then injects deterministic sim
# states solely to expose every generated collision vehicle and effect.
# `NORDIC_SHOT_SIZE=1280x720` overrides the desktop portrait fitter for
# landscape evidence; without it the normal 1080x1920 fit path is captured.

var _frame := 0
var _done := false
var _kc: Node = null

static func _shot_dir() -> String:
	var env := OS.get_environment("NORDIC_SHOT_DIR")
	if not env.is_empty():
		return env
	return ProjectSettings.globalize_path("res://build/screenshots")

func _initialize() -> void:
	change_scene_to_file("res://KitCrash.tscn")
	RenderingServer.frame_post_draw.connect(_on_post_draw)

func _apply_capture_size() -> void:
	var requested := OS.get_environment("NORDIC_SHOT_SIZE")
	var parts := requested.split("x")
	if parts.size() != 2:
		return
	var width := int(parts[0])
	var height := int(parts[1])
	if width > 0 and height > 0:
		DisplayServer.window_set_size(Vector2i(width, height))

func _grab(tag: String) -> void:
	var image := get_root().get_texture().get_image()
	if image == null:
		return
	var dir := _shot_dir()
	DirAccess.make_dir_recursive_absolute(dir)
	var path := "%s/gangnam_crash_%s.png" % [dir, tag]
	if image.save_png(path) == OK:
		print("saved ", tag, " size=", image.get_size())
	else:
		push_error("screenshot_kitcrash: failed to save " + path)

func _force_collision(kind: String) -> void:
	if _kc == null or _kc._game == null:
		return
	var game = _kc._game
	_kc._hit_seen.clear()
	_kc._impact_fx.clear()
	game.phase = "fly"
	game.grounded = false
	game.px = 880.0
	game.py = float(game.GROUND_Y) - 8.0
	game.vx = 520.0
	game.vy = 80.0
	game.pops = []
	game.rainbow = 0.0
	game.boxes = [{"x": game.px, "type": kind, "hit": false}]
	game.step(0.001)
	_kc._advance_impact_fx(game, 0.001)

func _force_target_lineup() -> void:
	if _kc == null or _kc._game == null:
		return
	var game = _kc._game
	_kc._hit_seen.clear()
	_kc._impact_fx.clear()
	game.phase = "fly"
	game.grounded = false
	game.px = 650.0
	game.py = float(game.GROUND_Y) - 230.0
	game.vx = 0.0
	game.vy = 0.0
	game.pops = []
	game.rainbow = 0.0
	game.boxes = [
		{"x": 850.0, "type": "kit", "hit": false},
		{"x": 1080.0, "type": "rainbow", "hit": false},
		{"x": 1320.0, "type": "wet", "hit": false},
	]

func _force_result() -> void:
	if _kc == null or _kc._game == null:
		return
	var game = _kc._game
	game.phase = "stopped"
	game.stopped_t = 1.2
	game.dist = 128.45
	game.best = 128.45
	game.new_best = true
	game.result = {"dist": 128.45, "best": 128.45, "new_best": true}
	_kc.best_ever = 128.45

func _on_post_draw() -> void:
	_frame += 1
	if _kc == null:
		_kc = get_root().get_node_or_null("KitCrash")

	match _frame:
		1:
			_apply_capture_size()
		2:
			_grab("title")
		4:
			if _kc != null:
				_kc._action("howto")
		6:
			_grab("howto")
		8:
			if _kc != null:
				_kc._action("closeHowto")
		10:
			if _kc != null:
				_kc._action("start")
		13:
			_grab("crane_aim")
		15:
			if _kc != null and _kc._game != null:
				_kc._game.lock_angle()
		18:
			_grab("crane_power")
		21:
			if _kc != null and _kc._game != null:
				_kc._game.lock_power()
		56:
			_grab("crane_release")
		86:
			_grab("taxi_flight")
		96:
			_force_target_lineup()
		98:
			_grab("traffic_targets")
		106:
			_force_collision("kit")
		122:
			_grab("collision_bus")
		136:
			_force_collision("rainbow")
		152:
			_grab("collision_delivery")
		166:
			_force_collision("wet")
		186:
			_grab("collision_traffic")
		206:
			_force_result()
		208:
			_grab("result")

	if _frame >= 228:
		_done = true

func _process(_delta: float) -> bool:
	return _done
