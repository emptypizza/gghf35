extends SceneTree

# Windowed capture of the KIT CRASH!! minigame (KitCrash.tscn) for visual evidence.
# MUST run non-headless so there is a real framebuffer to read back:
#   godot --path Game --script res://scripts/tools/screenshot_kitcrash.gd
# (a window flashes briefly). Captures the internal title screen, then deterministically
# drives one run — start → lock angle → lock power → CRASH → flight — via the node's own
# methods (the input path is pointer/keyboard, which a SceneTree script cannot synthesise
# cleanly) and grabs a couple of mid-flight frames.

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

func _grab(tag: String) -> void:
	var img := get_root().get_texture().get_image()
	if img == null:
		return
	var dir := _shot_dir()
	DirAccess.make_dir_recursive_absolute(dir)
	var path := "%s/kitcrash_%s.png" % [dir, tag]
	if img.save_png(path) == OK:
		print("saved ", tag, " size=", img.get_size())
	else:
		push_error("screenshot_kitcrash: failed to save " + path)

func _on_post_draw() -> void:
	_frame += 1
	if _kc == null:
		_kc = get_root().get_node_or_null("KitCrash")

	match _frame:
		2:
			_grab("title")
		4:
			if _kc != null:
				_kc._action("start")
		8:
			# lock angle at whatever the gauge is now (deterministic enough for a shot)
			if _kc != null and _kc._game != null:
				_kc._game.lock_angle()
		12:
			if _kc != null and _kc._game != null:
				_kc._game.lock_power()
		140:
			_grab("flight_a")
		230:
			_grab("flight_b")
		340:
			# by now the run has stopped long enough (stopped_t > 0.9) for the result panel
			_grab("result")

	if _frame >= 360:
		_done = true

func _process(_delta: float) -> bool:
	return _done
