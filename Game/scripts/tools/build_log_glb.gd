extends SceneTree

# Assembles a low-poly floating river log and exports it as
# res://scripts/glbs/log.glb, which Log._build_visual() picks up as its
# first-choice visual (billboard sprite log.png + primitive cylinder remain as
# fallbacks). Replaces the flat log.png billboard with real 3D geometry.
#
# Run:  godot --headless --path Game --script res://scripts/tools/build_log_glb.gd
# Then: godot --headless --path Game --import   (refresh the import cache)
#
# The log lies along +X (the drift/ride axis). It is modelled at FINAL world
# radius (~0.28, matching the primitive fallback) and a UNIT x-span of ~1.0, so
# Log can drive it with scale = (length, 1, 1): only the length axis stretches
# and, because the barrel is a round cylinder, that stretch never distorts the
# cross-section. Prints the native x-span (LOG_NATIVE_LEN) and full AABB.
#
# IMPORTANT: glTF export only carries mesh.material, not material_override — all
# parts set mesh.material. Kept to 5 MeshInstances (many logs on screen at once).

const OUT := "res://scripts/glbs/log.glb"

# --- Palette (warm bark + bright cut-wood; tuned brighter to sit in the vivid scene) ---
const BARK := Color(0.53, 0.36, 0.21)       # warm brown bark (barrel + its end caps)
const BARK_DARK := Color(0.40, 0.26, 0.15)  # knot / branch stubs
const CUTWOOD := Color(0.82, 0.66, 0.44)    # bright sawn cross-section (inset face)

const RADIUS := 0.28   # final world radius (y/z stay scale 1 in Log)
const HALF := 0.50     # barrel half-length along X (unit span => scale.x == length/native)
const RADIAL := 12     # low-poly faceting

var _mats := {}

func _init() -> void:
	var root := Node3D.new()
	root.name = "log"

	# 1) Barrel: cylinder laid along X. Its own default caps are BARK, so each end
	#    reads as a bark-rimmed disc; the bright inset faces below sit inside that
	#    rim => bark ring around bright wood (the annual-ring read).
	var barrel := _cyl(root, RADIUS, RADIUS, HALF * 2.0, Vector3.ZERO, BARK, "barrel", RADIAL)
	barrel.rotation_degrees = Vector3(0.0, 0.0, 90.0)

	# 2-3) Bright sawn faces, inset (smaller radius) and proud of each barrel end.
	for sx in [-1.0, 1.0]:
		var face := _cyl(root, RADIUS * 0.80, RADIUS * 0.80, 0.03,
			Vector3(sx * (HALF + 0.01), 0.0, 0.0), CUTWOOD, "face", RADIAL)
		face.rotation_degrees = Vector3(0.0, 0.0, 90.0)

	# 4) Branch stub poking up out of the top of the barrel.
	var knot_top := _cyl(root, 0.05, 0.055, 0.13, Vector3(0.16, RADIUS + 0.03, 0.0),
		BARK_DARK, "knotTop", 8)

	# 5) Side branch stub poking out toward +Z (a stumpy broken branch).
	var knot_side := _cyl(root, 0.045, 0.05, 0.11, Vector3(-0.20, 0.04, RADIUS + 0.01),
		BARK_DARK, "knotSide", 8)
	knot_side.rotation_degrees = Vector3(90.0, 0.0, 0.0)

	var aabb := _measure(root)
	print("native x-span (LOG_NATIVE_LEN)=", aabb.size.x, "  full aabb=", aabb)

	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_scene(root, state)
	if err == OK:
		err = doc.write_to_filesystem(state, OUT)
	print("export err=", err, " -> ", OUT)
	quit(0 if err == OK else 1)

# --- helpers ---
func _cyl(parent: Node3D, top_r: float, bot_r: float, h: float, pos: Vector3, color: Color, node_name: String, segs: int) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = top_r
	cyl.bottom_radius = bot_r
	cyl.height = h
	cyl.radial_segments = segs
	cyl.rings = 1
	cyl.material = _mat(color)
	mi.mesh = cyl
	mi.position = pos
	mi.name = node_name
	parent.add_child(mi)
	return mi

func _mat(color: Color) -> StandardMaterial3D:
	if not _mats.has(color):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = 0.95
		_mats[color] = m
	return _mats[color]

# Recursive world-space AABB over the whole hierarchy (matches build_cart_glb).
func _measure(root: Node3D) -> AABB:
	var acc := {"min": Vector3.INF, "max": -Vector3.INF, "seeded": false}
	_measure_node(root, Transform3D.IDENTITY, acc)
	if not acc["seeded"]:
		return AABB()
	return AABB(acc["min"], acc["max"] - acc["min"])

func _measure_node(node: Node3D, parent_xform: Transform3D, acc: Dictionary) -> void:
	var xform: Transform3D = parent_xform * node.transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var b: AABB = (node as MeshInstance3D).mesh.get_aabb()
		for i in 8:
			var corner: Vector3 = b.position + Vector3(
				b.size.x * float(i & 1),
				b.size.y * float((i >> 1) & 1),
				b.size.z * float((i >> 2) & 1))
			var p: Vector3 = xform * corner
			if not acc["seeded"]:
				acc["min"] = p
				acc["max"] = p
				acc["seeded"] = true
			else:
				acc["min"] = Vector3(minf(acc["min"].x, p.x), minf(acc["min"].y, p.y), minf(acc["min"].z, p.z))
				acc["max"] = Vector3(maxf(acc["max"].x, p.x), maxf(acc["max"].y, p.y), maxf(acc["max"].z, p.z))
	for c in node.get_children():
		if c is Node3D:
			_measure_node(c as Node3D, xform, acc)
