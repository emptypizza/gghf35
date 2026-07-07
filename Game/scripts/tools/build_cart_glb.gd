extends SceneTree

# Assembles the sacred-grail covered wagon from primitive parts and exports it
# as res://scripts/glbs/cart.glb, which Grail._build_visual() picks up as its
# first-choice visual (billboard sprite + primitive assembly remain as fallbacks).
#
# Run:  godot --headless --path Game --script res://scripts/tools/build_cart_glb.gd
# Then: godot --headless --path Game --import   (refresh the import cache)
#
# Modelled at real world scale so build() can be driven with scale ~1.0. Faces
# -Z (same convention as the shipped glbs); Grail rotates the pivot by PI so the
# open rear (+Z, where the grail sits) turns toward the camera, matching the
# mockup (cart.png). Wheel parents are named WheelFL/FR/BL/BR (radius 0.22, the
# value Grail._process assumes for its roll speed); the glowing chalice bowl is
# named GrailCup so Grail can grab and pulse its material.
#
# IMPORTANT: glTF export only carries mesh.material, not material_override — all
# parts set mesh.material. Prints the native AABB height for CharacterMesh.NATIVE_HEIGHT.

const OUT := "res://scripts/glbs/cart.glb"

# --- Palette (sampled from cart.png) ---
const WOOD_A := Color(0.54, 0.37, 0.21)      # mid plank
const WOOD_B := Color(0.47, 0.31, 0.17)      # dark plank
const WOOD_C := Color(0.61, 0.43, 0.26)      # light plank
const WOOD_DARK := Color(0.22, 0.15, 0.09)   # axles / iron
const CANOPY := Color(0.93, 0.90, 0.82)      # cream canvas
const INTERIOR := Color(0.09, 0.07, 0.05)    # dark wagon interior
const CHEST := Color(0.56, 0.41, 0.25)       # chest body
const CHEST_TRIM := Color(0.70, 0.55, 0.34)  # chest lid band
const GOLD := Color(1.0, 0.84, 0.0)          # grail metal
const GOLD_DIM := Color(0.86, 0.62, 0.10)    # foot / stem

var _mats := {}

func _init() -> void:
	var root := Node3D.new()
	root.name = "cart"

	_build_frame(root)
	_build_body(root)
	_build_canopy(root)
	_build_interior(root)
	_build_grail(root)
	_build_wheels(root)

	var aabb := _measure(root)
	print("native height=", aabb.size.y, " aabb=", aabb)

	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_scene(root, state)
	if err == OK:
		err = doc.write_to_filesystem(state, OUT)
	print("export err=", err, " -> ", OUT)
	quit(0 if err == OK else 1)

# --- Wagon frame: bed floor + front/back boards + axle beams ---
func _build_frame(root: Node3D) -> void:
	_box(root, Vector3(0.94, 0.09, 1.24), Vector3(0.0, 0.48, 0.0), WOOD_B)          # bed floor
	_box(root, Vector3(0.96, 0.44, 0.05), Vector3(0.0, 0.74, -0.62), WOOD_A)        # closed front (-Z)
	_box(root, Vector3(0.96, 0.24, 0.05), Vector3(0.0, 0.64, 0.62), WOOD_A)         # rear tailgate (+Z)
	for bz in [-0.42, 0.42]:
		_box(root, Vector3(1.0, 0.06, 0.06), Vector3(0.0, 0.22, bz), WOOD_DARK)     # axle beam (along X)
	# Brown frame posts flanking the rear opening so it reads as looking into a wooden wagon.
	for px in [-0.44, 0.44]:
		_box(root, Vector3(0.07, 0.42, 0.09), Vector3(px, 0.73, 0.58), WOOD_C)

# --- Wooden plank body: three stacked side planks per side, alternating tones ---
func _build_body(root: Node3D) -> void:
	var tones := [WOOD_A, WOOD_C, WOOD_B]
	for sx in [-0.47, 0.47]:
		var i := 0
		for py in [0.585, 0.715, 0.845]:
			_box(root, Vector3(0.05, 0.13, 1.22), Vector3(sx, py, 0.0), tones[i])
			i += 1

# --- Cream canopy: five open cylinder segments along Z with alternating radii
# so the silhouette reads as ribbed/bulging canvas. Caps OFF + double-sided so
# the rear opening is genuinely open (no cream disc, no see-through hole). ---
func _build_canopy(root: Node3D) -> void:
	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = CANOPY
	cmat.roughness = 0.95
	cmat.cull_mode = BaseMaterial3D.CULL_DISABLED  # show the interior ceiling from the open rear
	var seg_z := [-0.52, -0.26, 0.0, 0.26, 0.52]
	var seg_r := [0.47, 0.49, 0.47, 0.49, 0.47]
	for i in seg_z.size():
		var mi := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = seg_r[i]
		cyl.bottom_radius = seg_r[i]
		cyl.height = 0.28
		cyl.cap_top = false
		cyl.cap_bottom = false
		cyl.material = cmat
		mi.mesh = cyl
		mi.rotation_degrees = Vector3(90.0, 0.0, 0.0)  # lay tube along Z
		mi.position = Vector3(0.0, 1.10, seg_z[i])
		mi.name = "Canopy%d" % i
		root.add_child(mi)

# --- Dark interior backdrop so the open rear reads as a shadowed wagon inside ---
func _build_interior(root: Node3D) -> void:
	_box(root, Vector3(0.90, 0.86, 0.06), Vector3(0.0, 0.85, 0.15), INTERIOR)

# --- Wooden chest in the rear opening + glowing golden goblet on top ---
func _build_grail(root: Node3D) -> void:
	_box(root, Vector3(0.42, 0.30, 0.30), Vector3(0.0, 0.67, 0.38), CHEST)          # chest body (top y=0.82)
	_box(root, Vector3(0.45, 0.05, 0.33), Vector3(0.0, 0.80, 0.38), CHEST_TRIM)     # lid band

	# Goblet: foot + stem (static gold) + glowing bowl (GrailCup).
	_cyl(root, 0.08, 0.08, 0.03, Vector3(0.0, 0.835, 0.38), GOLD_DIM, "GrailFoot")
	_cyl(root, 0.024, 0.024, 0.10, Vector3(0.0, 0.90, 0.38), GOLD_DIM, "GrailStem")

	var cup := MeshInstance3D.new()
	var bowl := CylinderMesh.new()
	bowl.top_radius = 0.10
	bowl.bottom_radius = 0.035
	bowl.height = 0.16
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = GOLD
	gmat.metallic = 0.6
	gmat.roughness = 0.25
	gmat.emission_enabled = true
	gmat.emission = Color(1.0, 0.7, 0.0)
	gmat.emission_energy_multiplier = 1.8
	bowl.material = gmat
	cup.mesh = bowl
	cup.position = Vector3(0.0, 1.02, 0.38)   # bowl top ~y=1.10
	cup.name = "GrailCup"
	root.add_child(cup)

# --- Four spoked wheels. Parents named Wheel** so Grail collects them by glob;
# radius 0.22, centre y=0.22 (tire touches ground at y=0). ---
func _build_wheels(root: Node3D) -> void:
	var placements := {
		"WheelFL": Vector3(-0.44, 0.22, -0.42),
		"WheelFR": Vector3(0.44, 0.22, -0.42),
		"WheelBL": Vector3(-0.44, 0.22, 0.42),
		"WheelBR": Vector3(0.44, 0.22, 0.42),
	}
	for wname in placements:
		var wheel := Node3D.new()
		wheel.name = wname
		wheel.position = placements[wname]
		root.add_child(wheel)
		# Tire: solid disc, axis along X (rotate 90 about Z).
		var tire := _cyl(wheel, 0.22, 0.22, 0.08, Vector3.ZERO, WOOD_DARK, "tire")
		tire.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		# Hub.
		var hub := _cyl(wheel, 0.06, 0.06, 0.10, Vector3.ZERO, WOOD_C, "hub")
		hub.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		# Four spoke bars through the centre -> eight visual spokes, in the Y-Z plane.
		for s in 4:
			var spoke := MeshInstance3D.new()
			var sb := BoxMesh.new()
			sb.size = Vector3(0.035, 0.40, 0.035)
			sb.material = _mat(WOOD_C)
			spoke.mesh = sb
			spoke.rotation = Vector3(deg_to_rad(45.0 * float(s)), 0.0, 0.0)
			wheel.add_child(spoke)

# --- helpers ---
func _box(parent: Node3D, size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	box.material = _mat(color)
	mi.mesh = box
	mi.position = pos
	parent.add_child(mi)
	return mi

func _cyl(parent: Node3D, top_r: float, bot_r: float, h: float, pos: Vector3, color: Color, node_name: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = top_r
	cyl.bottom_radius = bot_r
	cyl.height = h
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
		m.roughness = 0.9
		_mats[color] = m
	return _mats[color]

# Recursive world-space AABB over the whole detached hierarchy (wheels/grail are
# nested, so the goblin builder's direct-children merge would miss them).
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
