extends SceneTree

# Windowed capture of the running game (Main.tscn) to eyeball the grail cart in
# context. MUST run non-headless so there is a real framebuffer to read back:
#   godot --path Game --script res://scripts/tools/screenshot_main.gd
# (a window flashes briefly). Saves PNGs at a few frames; the intro camera reveal
# means later frames frame the cart best.

const DIR := "/private/tmp/claude-501/-Users-choimarc-gghf3/46b0a092-109f-4609-926f-ab15a381ed5c/scratchpad"
const SHOTS := [60, 240, 450]

var _frame := 0
var _done := false

func _initialize() -> void:
	change_scene_to_file("res://Main.tscn")
	RenderingServer.frame_post_draw.connect(_on_post_draw)

func _on_post_draw() -> void:
	_frame += 1
	if _frame in SHOTS:
		var img := get_root().get_texture().get_image()
		if img != null:
			img.save_png("%s/cart_ingame_%d.png" % [DIR, _frame])
			print("saved frame ", _frame, " size=", img.get_size())
	if _frame >= SHOTS[SHOTS.size() - 1] + 5:
		_done = true

func _process(_delta: float) -> bool:
	return _done
