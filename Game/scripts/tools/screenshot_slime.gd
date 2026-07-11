extends SceneTree

# Windowed capture that verifies the onigiri slime IN the running game — real
# play state (live grail advance, spawns, lighting, ortho camera, HUD), not an
# editor viewport. Enemy picks its species at random, so this injects normal
# (hp=1) enemies next to the live grail and re-rolls each one until the voxel
# slime comes up, identified by its baked color atlas (within the normal
# species pool only slime.glb has an albedo texture: goblin.glb is flat-color
# BoxMesh parts and the other species render as Sprite3D sheets). A static
# slime_salmon.glb pivot is also parked nearby for look-dev comparison (visual
# only — the salmon variant is not wired into SPECIES).
# MUST run non-headless (real framebuffer), e.g.:
#   godot --path Game --script res://scripts/tools/screenshot_slime.gd
#   (CI/sandbox: xvfb-run -a godot --path Game --rendering-method gl_compatibility ...)
#
# Output dir: NORDIC_SHOT_DIR env override, else the gitignored Game/build/screenshots.

const INJECT_FRAME := 75
const SHOT_FRAMES := {81: "slime_ingame_1", 95: "slime_ingame_2", 115: "slime_ingame_3"}
const END_FRAME := 125
const SLOTS := [Vector2i(-2, 3), Vector2i(0, 4), Vector2i(2, 5)]  # offsets from the grail cell
const MAX_ROLLS := 60

static func _shot_dir() -> String:
	var env := OS.get_environment("NORDIC_SHOT_DIR")
	if not env.is_empty():
		return env
	return ProjectSettings.globalize_path("res://build/screenshots")

var _frame := 0
var _done := false
var _injected := false

func _initialize() -> void:
	change_scene_to_file("res://Main.tscn")
	RenderingServer.frame_post_draw.connect(_on_post_draw)

func _on_post_draw() -> void:
	_frame += 1
	if _frame == INJECT_FRAME:
		_inject()
	if SHOT_FRAMES.has(_frame):
		_save(SHOT_FRAMES[_frame])
	if _frame >= END_FRAME:
		_done = true

func _inject() -> void:
	var grail := _find_grail(get_root())
	if grail == null:
		push_error("screenshot_slime: no grail in scene")
		return
	var parent := grail.get_parent()
	var gc := Vector2i(int(grail.get("cx")), int(grail.call("get_cz")))
	var placed := 0
	for off: Vector2i in SLOTS:
		var cell := _ground_cell(gc, off)
		var enemy := _roll_slime(grail, parent, cell)
		if enemy != null:
			placed += 1
	# Look-dev only: the salmon-topped variant as a static pivot beside the pack.
	var built := CharacterMesh.build("res://scripts/glbs/slime_salmon.glb", 0.9)
	if not built.is_empty():
		var pivot: Node3D = built["pivot"]
		var cell2 := _ground_cell(gc, Vector2i(3, 4))
		pivot.position = GridUtil.cell_to_world(cell2.x, cell2.y, 0.0)
		parent.add_child(pivot)
	print("screenshot_slime: injected=", placed, "/", SLOTS.size(), " grail_cell=", gc)

# Re-instantiate until the species roll lands on the voxel slime (atlas marker).
func _roll_slime(grail: Node, parent: Node, cell: Vector2i) -> Node:
	for _try in MAX_ROLLS:
		var e := Enemy.new()
		e.init(grail, cell, 1)
		parent.add_child(e)
		if _has_albedo_texture(e):
			return e
		e.free()
	push_error("screenshot_slime: slime species never rolled (is slime.glb imported?)")
	return null

# First non-water row at/below the requested offset (ground slime contract).
func _ground_cell(gc: Vector2i, off: Vector2i) -> Vector2i:
	var cx := GridUtil.clamp_col(gc.x + off.x)
	for extra in range(0, 8):
		var cz := GridUtil.clamp_row(gc.y + off.y + extra)
		if not LaneConfig.is_drown_cell(cx, cz):
			return Vector2i(cx, cz)
	return Vector2i(cx, GridUtil.clamp_row(gc.y + off.y))

func _has_albedo_texture(node: Node) -> bool:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null and mi.mesh.get_surface_count() > 0:
			var mat := mi.mesh.surface_get_material(0) as BaseMaterial3D
			if mat != null and mat.albedo_texture != null:
				return true
	for c in node.get_children():
		if _has_albedo_texture(c):
			return true
	return false

# Duck-typed grail lookup (no static Grail.gd dependency at tool-entry —
# same reasoning as screenshot_hero._find_player).
func _find_grail(node: Node) -> Node:
	if node is Node3D and node.has_method("drain") and node.has_method("is_invincible"):
		return node
	for c in node.get_children():
		var r := _find_grail(c)
		if r != null:
			return r
	return null

func _save(shot_name: String) -> void:
	var img := get_root().get_texture().get_image()
	if img == null:
		return
	var dir := _shot_dir()
	DirAccess.make_dir_recursive_absolute(dir)
	var path := "%s/%s.png" % [dir, shot_name]
	if img.save_png(path) != OK:
		push_error("screenshot_slime: failed to save " + path)
		return
	print("saved ", shot_name, " frame=", _frame)

func _process(_delta: float) -> bool:
	return _done
