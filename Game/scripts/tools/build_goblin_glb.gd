extends SceneTree

# Assembles a chibi voxel goblin from BoxMesh parts and exports it as
# res://scripts/glbs/goblin.glb, where Enemy's species wiring picks it up
# automatically (zero-credit stand-in for an AI-generated mesh; replacing the
# file upgrades the look with no code change).
#
# Run:  godot --headless --path Game --script res://scripts/tools/build_goblin_glb.gd
# Then: godot --headless --path Game --import   (refresh the import cache)
#
# The model faces -Z (same convention as the shipped glbs — Enemy rotates it
# with atan2(x, z) + PI). Prints the native AABB height to register in
# CharacterMesh.NATIVE_HEIGHT.

const OUT := "res://scripts/glbs/goblin.glb"

# Palette sampled from the mokup1.png goblins.
const SKIN := Color(0.42, 0.74, 0.27)
const SKIN_DARK := Color(0.31, 0.57, 0.20)
const EYE := Color(0.82, 0.13, 0.10)
const TOOTH := Color(0.95, 0.94, 0.86)
const CLOTH := Color(0.46, 0.30, 0.15)
const HILT := Color(0.33, 0.21, 0.10)
const BLADE := Color(0.74, 0.78, 0.83)

var _mats := {}

func _init() -> void:
	var root := Node3D.new()
	root.name = "goblin"

	# Legs / cloth / body (feet on y=0).
	_box(root, Vector3(0.13, 0.16, 0.13), Vector3(-0.09, 0.08, 0.0), SKIN_DARK)
	_box(root, Vector3(0.13, 0.16, 0.13), Vector3(0.09, 0.08, 0.0), SKIN_DARK)
	_box(root, Vector3(0.42, 0.14, 0.30), Vector3(0.0, 0.22, 0.0), CLOTH)
	_box(root, Vector3(0.38, 0.28, 0.26), Vector3(0.0, 0.38, 0.0), SKIN)
	# Arms.
	_box(root, Vector3(0.10, 0.26, 0.10), Vector3(-0.25, 0.40, 0.0), SKIN_DARK)
	_box(root, Vector3(0.10, 0.26, 0.10), Vector3(0.25, 0.40, 0.0), SKIN_DARK)
	# Oversized chibi head with pointy two-step ears.
	_box(root, Vector3(0.56, 0.44, 0.50), Vector3(0.0, 0.74, 0.0), SKIN)
	_box(root, Vector3(0.16, 0.12, 0.10), Vector3(-0.35, 0.82, 0.0), SKIN)
	_box(root, Vector3(0.16, 0.12, 0.10), Vector3(0.35, 0.82, 0.0), SKIN)
	_box(root, Vector3(0.10, 0.08, 0.06), Vector3(-0.46, 0.88, 0.0), SKIN_DARK)
	_box(root, Vector3(0.10, 0.08, 0.06), Vector3(0.46, 0.88, 0.0), SKIN_DARK)
	# Face on -Z: eyes, snout, one tooth.
	_box(root, Vector3(0.07, 0.09, 0.03), Vector3(-0.13, 0.78, -0.26), EYE)
	_box(root, Vector3(0.07, 0.09, 0.03), Vector3(0.13, 0.78, -0.26), EYE)
	_box(root, Vector3(0.08, 0.06, 0.05), Vector3(0.0, 0.66, -0.27), SKIN_DARK)
	_box(root, Vector3(0.05, 0.05, 0.02), Vector3(0.08, 0.575, -0.262), TOOTH)
	# Sword held upright in the right hand (+X side): grip, cross-guard, blade.
	_box(root, Vector3(0.05, 0.10, 0.06), Vector3(0.34, 0.32, -0.04), HILT)
	_box(root, Vector3(0.15, 0.05, 0.17), Vector3(0.34, 0.39, -0.04), HILT)
	_box(root, Vector3(0.05, 0.40, 0.13), Vector3(0.34, 0.62, -0.04), BLADE)

	var aabb := _merged_aabb(root)
	print("native height=", aabb.size.y, " aabb=", aabb)

	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_scene(root, state)
	if err == OK:
		err = doc.write_to_filesystem(state, OUT)
	print("export err=", err, " -> ", OUT)
	quit(0 if err == OK else 1)

func _box(parent: Node3D, size: Vector3, pos: Vector3, color: Color) -> void:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	box.material = _mat(color)
	mi.mesh = box
	mi.position = pos
	parent.add_child(mi)

func _mat(color: Color) -> StandardMaterial3D:
	if not _mats.has(color):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = 0.9
		_mats[color] = m
	return _mats[color]

func _merged_aabb(root: Node3D) -> AABB:
	var merged := AABB()
	var first := true
	for c in root.get_children():
		if c is MeshInstance3D:
			var b: AABB = (c as MeshInstance3D).mesh.get_aabb()
			b.position += (c as Node3D).position
			merged = b if first else merged.merge(b)
			first = false
	return merged
