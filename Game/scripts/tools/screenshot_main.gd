extends SceneTree

# Windowed capture of the running game (Main.tscn) to eyeball the grail cart in
# context. MUST run non-headless so there is a real framebuffer to read back:
#   godot --path Game --script res://scripts/tools/screenshot_main.gd
# (a window flashes briefly). Saves PNGs at a few frames; the intro camera reveal
# means later frames frame the cart best.

const SHOTS := [60, 240, 450]

var _frame := 0
var _done := false

# Output dir: NORDIC_SHOT_DIR env override, else the gitignored Game/build/screenshots.
static func _shot_dir() -> String:
	var env := OS.get_environment("NORDIC_SHOT_DIR")
	if not env.is_empty():
		return env
	return ProjectSettings.globalize_path("res://build/screenshots")

func _initialize() -> void:
	change_scene_to_file("res://Main.tscn")
	RenderingServer.frame_post_draw.connect(_on_post_draw)

func _on_post_draw() -> void:
	_frame += 1
	if _frame in SHOTS:
		var img := get_root().get_texture().get_image()
		if img != null:
			var dir := _shot_dir()
			DirAccess.make_dir_recursive_absolute(dir)
			var path := "%s/cart_ingame_%d.png" % [dir, _frame]
			if img.save_png(path) == OK:
				print("saved frame ", _frame, " size=", img.get_size())
			else:
				push_error("screenshot_main: failed to save " + path)
	if _frame >= SHOTS[SHOTS.size() - 1] + 5:
		_done = true

func _process(_delta: float) -> bool:
	return _done
