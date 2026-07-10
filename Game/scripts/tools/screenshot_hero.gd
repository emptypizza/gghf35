extends SceneTree

# Windowed capture that DRIVES the player so the parts a passive screenshot can
# never show get verified: 4-direction facing rotation + the Run move-clip pose +
# the hop arc. MUST run non-headless (real framebuffer):
#   godot --path Game --script res://scripts/tools/screenshot_hero.gd
# Finds the Player in the running Main scene and scripts try_hop() in each
# direction, saving a PNG a few frames after each hop (mid-arc, move pose, facing).

# Output dir: NORDIC_SHOT_DIR env override, else the gitignored Game/build/screenshots.
static func _shot_dir() -> String:
	var env := OS.get_environment("NORDIC_SHOT_DIR")
	if not env.is_empty():
		return env
	return ProjectSettings.globalize_path("res://build/screenshots")

# frame -> {dir:Vector2i or null, shot:String}. A hop is issued on its frame; the
# shot is taken a few frames later (see _shots) so the model is mid-hop/facing.
var _hops := {
	190: Vector2i(0, 1),    # up  -> back to camera
	205: Vector2i(0, 1),    # up  -> stay on land, deeper into board
	220: Vector2i(-1, 0),   # right-facing (move_right = dx -1)
	235: Vector2i(1, 0),    # left-facing  (move_left  = dx +1)
	250: Vector2i(0, -1),   # down -> front to camera
}
# frame -> filename. Idle rest before/after, plus mid-hop grabs 3 frames after each hop.
var _shots := {
	185: "hero_idle_front",       # resting idle, default facing (should face camera)
	193: "hero_up_back_run",      # 3f after up hop: back view + run pose
	223: "hero_right_run",        # 3f after right hop
	238: "hero_left_run",         # 3f after left hop
	253: "hero_down_front_run",   # 3f after down hop: front view + run pose
	285: "hero_idle_after",       # long after last hop: reverted to Idle, facing last dir
}

# Ride phase: glue the player onto a real river log for a few frames (so drift
# can't desync it into a drowning splash), then capture. This is the one view a
# land-only hop sequence can never show — feet/legs vs the 3D log's near half.
const RIDE_GLUE := [305, 306, 307, 308, 309, 310, 311, 312]  # re-stick each frame
const RIDE_SHOT := 311

var _frame := 0
var _done := false
var _player: Node = null
var _ride_log: Node = null

func _initialize() -> void:
	change_scene_to_file("res://Main.tscn")
	RenderingServer.frame_post_draw.connect(_on_post_draw)

func _on_post_draw() -> void:
	_frame += 1
	if _player == null:
		_player = _find_player(get_root())
	if _player != null and _hops.has(_frame):
		var d: Vector2i = _hops[_frame]
		_player.call("try_hop", d.x, d.y)
	# Force the player to ride a log across the glue window. Freeze the log (speed 0)
	# and park it in open water at x=5 so drift can't desync -> no drown/splash, and
	# it sits clear of the centre cart/bridge for a clean player-on-log read.
	if _player != null and _frame in RIDE_GLUE:
		if _ride_log == null or not is_instance_valid(_ride_log):
			_ride_log = _pick_log(get_root())
		if _ride_log != null:
			var lz: float = _ride_log.get("position").z
			_ride_log.set("speed", 0.0)
			var lp = _ride_log.get("position"); lp.x = 5.0; _ride_log.set("position", lp)
			_player.set("cz", _ride_log.get("cz"))
			_player.set("cx", 5)
			_player.set("position", Vector3(5.0, 0.0, lz))
	if _shots.has(_frame):
		_save(_shots[_frame])
	if _frame == RIDE_SHOT:
		_save("hero_on_log")
		print("  ride_log found=", _ride_log != null)
	if _frame >= 320:
		_done = true

func _save(name: String) -> void:
	var img := get_root().get_texture().get_image()
	if img == null:
		return
	var dir := _shot_dir()
	DirAccess.make_dir_recursive_absolute(dir)
	var path := "%s/%s.png" % [dir, name]
	if img.save_png(path) != OK:
		push_error("screenshot_hero: failed to save " + path)
		return
	print("saved ", name, " frame=", _frame, " player=", _player != null)

# Nearest-to-start log: smallest cz (bottom river), tie-break x nearest board centre.
func _pick_log(node: Node) -> Node:
	var best: Node = null
	var logs: Array = []
	_collect_logs(node, logs)
	for lg in logs:
		if best == null:
			best = lg
			continue
		var bcz: int = best.get("cz")
		var lcz: int = lg.get("cz")
		if lcz < bcz:
			best = lg
		elif lcz == bcz and absf(lg.get("position").x - 5.0) < absf(best.get("position").x - 5.0):
			best = lg
	return best

func _collect_logs(node: Node, out: Array) -> void:
	if node is Node3D and node.has_method("covers_x") and node.has_method("drift_dx"):
		out.append(node)
	for c in node.get_children():
		_collect_logs(c, out)

# Duck-typed lookup: a static `is Player` here would force Player.gd to compile at
# tool-entry (before autoloads register), breaking its AudioManager reference. Match
# by Player-unique methods instead so the tool has no static dependency on Player.gd.
func _find_player(node: Node) -> Node:
	if node is Node3D and node.has_method("try_hop") and node.has_method("ride"):
		return node
	for c in node.get_children():
		var r := _find_player(c)
		if r != null:
			return r
	return null

func _process(_delta: float) -> bool:
	return _done
