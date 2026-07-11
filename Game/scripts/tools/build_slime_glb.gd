extends SceneTree

# Builds the onigiri ("rice ball") slime as a single vertex-colored voxel
# ArrayMesh and exports two GLBs:
#   res://scripts/glbs/slime.glb         - plain rice-ball slime. Fills the
#                                          SPECIES slime slot, so Enemy picks it
#                                          up automatically (zero code change,
#                                          goblin.glb precedent).
#   res://scripts/glbs/slime_salmon.glb  - salmon-slice + leaf-sprout variant
#                                          (swap-in alternative; not wired).
#
# Look reference: team concept art - a squat voxel rice-ball blob with big
# glossy navy eyes (double white glints), rosy freckled cheeks, an open smiling
# mouth (carved 2 voxels deep so it reads as a real cavity: dark interior +
# lighter tongue), and tiny pink feet nubs. The salmon variant drapes a striped
# salmon slab over the top dome with a two-blade green sprout.
#
# Run:  godot --headless --path Game --script res://scripts/tools/build_slime_glb.gd
# Then: godot --headless --path Game --import   (refresh the import cache)
#
# Faces -Z (shipped-glb convention - Enemy rotates the pivot atan2(x,z)+PI).
# Unlike build_goblin_glb.gd (20 BoxMesh nodes), a voxel-patchwork blob needs
# thousands of cubes, so this builds ONE ArrayMesh out of exterior voxel faces
# only: single draw call per enemy, small file. Colors are baked into a tiny
# one-texel-per-face atlas (all 4 corners of a face share that texel's center
# UV, nearest filter) instead of COLOR_0 vertex colors — Godot's glTF importer
# does NOT flip vertex_color_use_as_albedo on for imported materials, so vertex
# colors come back white in game, while a baseColorTexture survives any
# importer (caught by the slime-glb-textured selftest).
# Face quads reuse BoxMesh's own triangle layout (winding/normals probed at
# runtime), so the mesh follows Godot's front-face convention by construction.
#
# Prints native AABB heights to register in CharacterMesh.NATIVE_HEIGHT.

const OUT_PLAIN := "res://scripts/glbs/slime.glb"
const OUT_SALMON := "res://scripts/glbs/slime_salmon.glb"

# --- Voxel grid (cell centers; y starts at ground) ---
const VOX := 0.04
const NX := 28
const NY := 27
const NZ := 25

# --- Rice-ball body: superellipsoid, softly squared (P), flat-cut at y=0 ---
const P := 2.4
const RX := 0.48
const RZ := 0.40
const CY := 0.32          # vertical center of the blob
const RY_UP := 0.42       # radius above center (dome)
const RY_DOWN := 0.34     # radius below center (reaches y=-0.02 -> flat bottom)

# --- Face layout (front projection, world XY; front = -Z) ---
const EYE_X := 0.18
const EYE_Y := CY + 0.10
const EYE_RX := 0.125
const EYE_RY := 0.14
const EYE_FRONT_Z := -0.14   # eyes stay on the front bulge (no side wrap)
const CHEEK_X := 0.36
const CHEEK_Y := CY - 0.085
const CHEEK_R := 0.07
const CHEEK_FRONT_Z := -0.02 # cheeks may wrap the curve a little
const MOUTH_Y := CY - 0.11
const MOUTH_RX := 0.16
const MOUTH_RY := 0.105
const MOUTH_LIP := 0.045  # flat upper-lip cut above MOUTH_Y: open smile "D", not an O
const MOUTH_RING_Z := -0.10
const MOUTH_CARVE := 3    # cavity depth in voxels (~0.12 world at VOX=0.04, same read as before)

# --- Palette (per-voxel hash tint keeps the patchwork look alive) ---
const RICE := Color(0.95, 0.90, 0.78)        # warm blue-cut vs the cool in-game ambient
const RICE_FLECK := Color(0.86, 0.80, 0.66)  # sparse darker grains (rice texture)
const EYE_NAVY := Color(0.115, 0.145, 0.34)
const EYE_IRIS := Color(0.19, 0.27, 0.50)    # lower-crescent iris glow
const EYE_GLINT := Color(0.97, 0.98, 1.0)    # both glints (pale-blue counter read as noise)
const EYE_RING := Color(0.80, 0.73, 0.60)    # warm ring outside the navy - clean outline
const CHEEK := Color(0.96, 0.52, 0.47)
const FRECKLE := Color(0.70, 0.34, 0.28)
const MOUTH_DARK := Color(0.42, 0.13, 0.12)
const MOUTH_RING := Color(0.84, 0.78, 0.64)  # lip line around the carved cavity
const TONGUE := Color(0.83, 0.36, 0.32)
const FOOT := Color(0.97, 0.56, 0.63)
const SALMON := Color(0.95, 0.44, 0.24)
const SALMON_STRIPE := Color(0.99, 0.80, 0.62)  # cream fat lines
const LEAF := Color(0.30, 0.58, 0.28)        # emerald darker than the grass tiles
const LEAF_DARK := Color(0.20, 0.42, 0.22)

# Emission (baked warm lift). Measured in-game: the sun is a backlight, so the
# camera-facing verticals only get the cool fill/ambient and render blue-gray
# at grass luminance - albedo alone cannot fix that (capped at 1.0). A per-face
# emission atlas lifts the shadow side back to warm cream; eyes/mouth stay at 0
# so their contrast actually increases. Texels are stored pre-divided by
# EMIT_ENERGY (effective emissive = texel * EMIT_ENERGY; >1.25 blooms).
const EMIT_ENERGY := 1.6
const EMIT_RICE_SIDE := Color(0.18, 0.155, 0.115)  # effective warm cream lift
const EMIT_RICE_TOP := Color(0.05, 0.045, 0.035)   # already sun-lit - minimal
const EMIT_GLINT := Color(1.6, 1.6, 1.6)           # effective 1.6 > glow 1.25: real bloom
const EMIT_GLINT2 := Color(0.5, 0.5, 0.5)
const EMIT_TONGUE := Color(0.10, 0.045, 0.04)
const EMIT_K_FACE := 0.15    # cheek/freckle/rings: albedo-relative warm keep
const EMIT_K_FOOT := 0.18
const EMIT_K_SALMON := 0.14
const EMIT_K_LEAF := 0.10

# Feet nubs: front pair + side pair (center, y=0.03, poking past the shell).
const FEET := [
	Vector3(-0.22, 0.03, -0.30), Vector3(0.22, 0.03, -0.30),
	Vector3(-0.34, 0.03, 0.04), Vector3(0.34, 0.03, 0.04),
]
const FOOT_R := Vector3(0.075, 0.06, 0.08)

# Salmon slab: expanded top-dome shell (new voxels) + surface recolor. The
# front hem stays above the eyes; the sides drape lower like bangs.
const SALMON_GROW := Vector3(1.10, 1.22, 1.10)
const SALMON_FRONT_Z := -0.15   # "front" band for the higher hem rule
const SALMON_FRONT_MIN_Y := 0.60
const SALMON_SIDE_MIN_Y := CY + 0.13  # higher side hem: reads as a slab cap, not a pumpkin lid
const LEAF_X := 0.13
const LEAF_Z := -0.02

const DIRS := [
	Vector3i(1, 0, 0), Vector3i(-1, 0, 0),
	Vector3i(0, 1, 0), Vector3i(0, -1, 0),
	Vector3i(0, 0, 1), Vector3i(0, 0, -1),
]

var _occ := PackedByteArray()
var _col := PackedColorArray()
var _painted := PackedByteArray()  # face features the salmon pass must not recolor
var _emis := PackedColorArray()    # per-voxel emission texel (a=0 -> rice default by face dir)


func _init() -> void:
	var err_a := _build_and_export(false, OUT_PLAIN, "slime")
	var err_b := _build_and_export(true, OUT_SALMON, "slime_salmon")
	quit(0 if err_a == OK and err_b == OK else 1)


func _build_and_export(salmon: bool, out_path: String, node_name: String) -> Error:
	_reset()
	_fill_body()
	_add_feet()
	_carve_mouth()
	_paint_face()
	if salmon:
		_add_salmon()
		_add_leaf()
	var mesh := _emit_mesh()
	var aabb := mesh.get_aabb()
	print(node_name, ": native height=", aabb.size.y, " aabb=", aabb,
			" verts=", mesh.surface_get_array_len(0),
			" indices=", mesh.surface_get_array_index_len(0))

	var root := Node3D.new()
	root.name = node_name
	var mi := MeshInstance3D.new()
	mi.name = "Body"
	mi.mesh = mesh
	root.add_child(mi)

	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_scene(root, state)
	if err == OK:
		err = doc.write_to_filesystem(state, out_path)
	print("export err=", err, " -> ", out_path)
	root.free()
	return err


# --- Grid helpers -----------------------------------------------------------

func _reset() -> void:
	var n := NX * NY * NZ
	_occ = PackedByteArray()
	_occ.resize(n)
	_col = PackedColorArray()
	_col.resize(n)
	_painted = PackedByteArray()
	_painted.resize(n)
	_emis = PackedColorArray()
	_emis.resize(n)
	# resize() default-fills with (0,0,0,1) - alpha 1, which IS the "explicit"
	# sentinel - so zero it out or the rice warm-lift default never applies.
	_emis.fill(Color(0, 0, 0, 0))


func _idx(i: int, j: int, k: int) -> int:
	return (i * NY + j) * NZ + k


func _x(i: int) -> float:
	return (float(i) + 0.5 - NX * 0.5) * VOX


func _y(j: int) -> float:
	return (float(j) + 0.5) * VOX


func _z(k: int) -> float:
	return (float(k) + 0.5 - NZ * 0.5) * VOX


func _ix(x: float) -> int:
	return clampi(roundi(x / VOX + NX * 0.5 - 0.5), 0, NX - 1)


func _iz(z: float) -> int:
	return clampi(roundi(z / VOX + NZ * 0.5 - 0.5), 0, NZ - 1)


# Deterministic per-voxel hash (same idea as Board._hash2 - reproducible builds).
func _hash3(i: int, j: int, k: int) -> float:
	return fposmod(sin(float(i) * 127.1 + float(j) * 311.7 + float(k) * 74.7) * 43758.5453, 1.0)


func _tint(c: Color, f: float) -> Color:
	return Color(minf(c.r * f, 1.0), minf(c.g * f, 1.0), minf(c.b * f, 1.0), 1.0)


func _mul_col(c: Color, f: Color, s: float) -> Color:
	return Color(minf(c.r * f.r * s, 1.0), minf(c.g * f.g * s, 1.0), minf(c.b * f.b * s, 1.0), 1.0)


# Emission texel from an EFFECTIVE emissive color (pre-divides by EMIT_ENERGY);
# a=1 marks "explicit" so _emit_mesh won't apply the rice default to it.
func _emis_abs(c: Color) -> Color:
	var e := c / EMIT_ENERGY
	e.a = 1.0
	return e


func _emis_rel(albedo: Color, k: float) -> Color:
	return _emis_abs(albedo * k)


# Superellipsoid field: <=1 is inside.
func _se(x: float, dy: float, z: float, rx: float, ry: float, rz: float) -> float:
	return pow(absf(x) / rx, P) + pow(absf(dy) / ry, P) + pow(absf(z) / rz, P)


func _body_field(x: float, y: float, z: float) -> float:
	var dy := y - CY
	var ry := RY_UP if dy >= 0.0 else RY_DOWN
	return _se(x, dy, z, RX, ry, RZ)


# --- Body / features --------------------------------------------------------

func _fill_body() -> void:
	for i in NX:
		for j in NY:
			for k in NZ:
				var x := _x(i)
				var y := _y(j)
				var z := _z(k)
				if _body_field(x, y, z) > 1.0:
					continue
				var id := _idx(i, j, k)
				_occ[id] = 1
				# Clean rice: near-uniform warm white + sparse darker grain
				# flecks. (Full-strength patchwork noise read as dirt at
				# gameplay scale; the form pop is baked per-face in _emit_mesh.)
				var g := 0.88 + 0.12 * clampf(y / 0.65, 0.0, 1.0)
				if y < 0.09:
					g *= 0.90  # ground-contact shade under the belly rim
				var c := RICE_FLECK if _hash3(i, j, k) < 0.07 \
						else _tint(RICE, 0.985 + 0.025 * _hash3(i + 41, j + 13, k + 29))
				_col[id] = _tint(c, g)


func _add_feet() -> void:
	for f in FEET:
		var fc: Vector3 = f
		for i in NX:
			for j in NY:
				for k in NZ:
					var dx := (_x(i) - fc.x) / FOOT_R.x
					var dy := (_y(j) - fc.y) / FOOT_R.y
					var dz := (_z(k) - fc.z) / FOOT_R.z
					if dx * dx + dy * dy + dz * dz > 1.0:
						continue
					var id := _idx(i, j, k)
					_occ[id] = 1
					_col[id] = _tint(FOOT, 0.94 + _hash3(i, j, k) * 0.10)
					_emis[id] = _emis_rel(FOOT, EMIT_K_FOOT)


func _in_mouth(x: float, y: float) -> bool:
	if y > MOUTH_Y + MOUTH_LIP:  # flat upper lip: open smile "D", not an O
		return false
	var dx := x / MOUTH_RX
	var dy := (y - MOUTH_Y) / MOUTH_RY
	return dx * dx + dy * dy <= 1.0


# Carve the open mouth MOUTH_CARVE voxels deep; paint the exposed cavity (dark
# interior, lighter tongue on the lower half). Front of the model is low k (-Z).
func _carve_mouth() -> void:
	for i in NX:
		for j in NY:
			if not _in_mouth(_x(i), _y(j)):
				continue
			var k0 := -1
			for k in NZ:
				if _occ[_idx(i, j, k)] == 1:
					k0 = k
					break
			if k0 < 0:
				continue
			for k in range(k0, mini(k0 + MOUTH_CARVE, NZ)):
				_occ[_idx(i, j, k)] = 0
			for k in range(k0 + MOUTH_CARVE, mini(k0 + MOUTH_CARVE + 2, NZ)):
				var id := _idx(i, j, k)
				if _occ[id] == 1:
					# Whole lower half is tongue - double the red so it reads.
					var deep := TONGUE if _y(j) < MOUTH_Y else MOUTH_DARK
					_col[id] = _tint(deep, 0.95 + _hash3(i, j, k) * 0.10)
					_painted[id] = 1
					_emis[id] = _emis_abs(EMIT_TONGUE) if deep == TONGUE \
							else Color(0, 0, 0, 1)


# Big glossy eyes (glint pair + lower iris crescent) and freckled cheeks,
# painted onto the front-most voxel of each (x, y) column. Returns
# {"col": Color, "z_max": float} or null; z_max keeps eyes on the front bulge
# instead of wrapping around the side of the blob.
func _face_color(x: float, y: float) -> Variant:
	for sx: float in [-1.0, 1.0]:
		var ex := EYE_X * sx
		var dx := (x - ex) / EYE_RX
		var dy := (y - EYE_Y) / EYE_RY
		var e := dx * dx + dy * dy
		if e <= 1.0:
			var gx := (x - (ex + 0.045)) / 0.056
			var gy := (y - (EYE_Y + 0.058)) / 0.056
			if gx * gx + gy * gy <= 1.0:
				# Emissive glint: the front face is the shaded side in-game
				# (sun is a backlight) - keeps the eyes sparkling in any light.
				return {"col": EYE_GLINT, "z_max": EYE_FRONT_Z,
						"emit": _emis_abs(EMIT_GLINT)}
			var hx := (x - (ex - 0.052)) / 0.030
			var hy := (y - (EYE_Y - 0.050)) / 0.030
			if hx * hx + hy * hy <= 1.0:
				return {"col": EYE_GLINT, "z_max": EYE_FRONT_Z,
						"emit": _emis_abs(EMIT_GLINT2)}
			if dy < -0.55:
				return {"col": EYE_IRIS, "z_max": EYE_FRONT_Z}
			return {"col": EYE_NAVY, "z_max": EYE_FRONT_Z}
		if e <= 1.42:
			# Warm ring just outside the navy: turns the ragged voxel stair
			# boundary into a clean outline (keeps the full eye size).
			return {"col": EYE_RING, "z_max": EYE_FRONT_Z,
					"emit": _emis_rel(EYE_RING, EMIT_K_FACE)}
		var cx := (x - CHEEK_X * sx) / CHEEK_R
		var cy := (y - CHEEK_Y) / CHEEK_R
		var cq := cx * cx + cy * cy
		if cq <= 1.0:
			for off: Vector2 in [Vector2(0.020, 0.012), Vector2(-0.022, -0.014)]:
				if Vector2(x - (CHEEK_X * sx + off.x), y - (CHEEK_Y + off.y)).length() <= 0.022:
					return {"col": FRECKLE, "z_max": CHEEK_FRONT_Z,
							"emit": _emis_rel(FRECKLE, EMIT_K_FACE)}
			# Radial falloff: solid blush core fading into the rice - a soft
			# airbrushed cheek instead of a hard-edged disc.
			var blush := CHEEK.lerp(RICE, smoothstep(0.30, 1.0, cq) * 0.6)
			return {"col": blush, "z_max": CHEEK_FRONT_Z,
					"emit": _emis_rel(blush, EMIT_K_FACE)}
	# Lip line: warm ring just outside the carved cavity (skipped above the
	# flat upper lip, and clipped near the feet so it never repaints a foot).
	if y <= MOUTH_Y + MOUTH_LIP and y >= 0.10:
		var mdx := x / MOUTH_RX
		var mdy := (y - MOUTH_Y) / MOUTH_RY
		var me := mdx * mdx + mdy * mdy
		if me > 1.0 and me <= 1.35:
			return {"col": MOUTH_RING, "z_max": MOUTH_RING_Z,
					"emit": _emis_rel(MOUTH_RING, EMIT_K_FACE)}
	return null


func _paint_face() -> void:
	for i in NX:
		for j in NY:
			var fc = _face_color(_x(i), _y(j))
			if fc == null:
				continue
			for k in NZ:
				var id := _idx(i, j, k)
				if _occ[id] == 1:
					if _painted[id] == 0 and _z(k) <= float(fc["z_max"]):
						_col[id] = fc["col"]
						_painted[id] = 1
						# Features default to explicit zero emission (a=1) so
						# eyes/mouth keep their contrast against the rice lift.
						_emis[id] = fc.get("emit", Color(0, 0, 0, 1))
					break


# --- Salmon variant ---------------------------------------------------------

func _salmon_hem_ok(y: float, z: float) -> bool:
	return y >= (SALMON_FRONT_MIN_Y if z < SALMON_FRONT_Z else SALMON_SIDE_MIN_Y)


func _salmon_color(i: int, j: int, k: int, x: float) -> Color:
	# Flesh stripes run as bands across x (curving over the dome at voxel res);
	# sparse pale flecks fake the fat marbling.
	var band := int(floor((x + 2.0) / 0.075))
	var base := SALMON_STRIPE if band % 3 == 0 else SALMON
	if _hash3(i + 57, j + 23, k + 11) < 0.06:
		base = _tint(SALMON_STRIPE, 1.06)
	return _tint(base, 0.96 + _hash3(i, j, k) * 0.07)


func _add_salmon() -> void:
	# 1) New slab voxels: expanded dome shell above the body.
	for i in NX:
		for j in NY:
			for k in NZ:
				var id := _idx(i, j, k)
				if _occ[id] == 1:
					continue
				var x := _x(i)
				var y := _y(j)
				var z := _z(k)
				var dy := y - CY
				if dy < 0.10 or not _salmon_hem_ok(y, z):
					continue
				if _se(x, dy, z, RX * SALMON_GROW.x, RY_UP * SALMON_GROW.y, RZ * SALMON_GROW.z) <= 1.0:
					_occ[id] = 1
					var sc := _salmon_color(i, j, k, x)
					_col[id] = sc
					_emis[id] = _emis_rel(sc, EMIT_K_SALMON)
	# 2) Recolor the body's outer shell under the slab so exposed side faces
	#    read as salmon too (face features stay protected via _painted).
	for i in NX:
		for j in NY:
			for k in NZ:
				var id := _idx(i, j, k)
				if _occ[id] == 0 or _painted[id] == 1:
					continue
				var x := _x(i)
				var y := _y(j)
				var z := _z(k)
				var dy := y - CY
				if dy < 0.0 or not _salmon_hem_ok(y, z):
					continue
				if _body_field(x, y, z) >= 0.55:
					var sc := _salmon_color(i, j, k, x)
					_col[id] = sc
					_emis[id] = _emis_rel(sc, EMIT_K_SALMON)


func _add_leaf() -> void:
	var i0 := _ix(LEAF_X)
	var k0 := _iz(LEAF_Z)
	var jt := -1
	for j in range(NY - 1, -1, -1):
		if _occ[_idx(i0, j, k0)] == 1:
			jt = j
			break
	if jt < 0:
		return
	# Stem + two blades (V sprout), clamped to the grid. Sized in voxels, so the
	# finer VOX grid needs the taller layout to stay readable at gameplay scale.
	var cells := [
		[i0, jt + 1, k0, LEAF_DARK], [i0, jt + 2, k0, LEAF_DARK], [i0, jt + 3, k0, LEAF],
		[i0 + 1, jt + 3, k0, LEAF], [i0 + 1, jt + 4, k0, LEAF],
		[i0 + 2, jt + 4, k0, LEAF], [i0 + 2, jt + 5, k0, LEAF_DARK],
		[i0 - 1, jt + 3, k0, LEAF], [i0 - 1, jt + 4, k0, LEAF_DARK],
		[i0 - 2, jt + 5, k0, LEAF],
	]
	for c in cells:
		var ci := int(c[0])
		var cj := int(c[1])
		if ci < 0 or ci >= NX or cj < 0 or cj >= NY:
			continue
		var id := _idx(ci, cj, k0)
		_occ[id] = 1
		var lc: Color = c[3]
		_col[id] = _tint(lc, 0.95 + _hash3(ci, cj, k0) * 0.10)
		_emis[id] = _emis_rel(lc, EMIT_K_LEAF)


# --- Meshing ----------------------------------------------------------------

# Probe BoxMesh once for its per-face vertex layout + winding, so emitted quads
# match Godot's front-face convention exactly (same as every BoxMesh in repo).
func _face_templates() -> Dictionary:
	var probe := BoxMesh.new()
	probe.size = Vector3.ONE
	var arr: Array = probe.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var faces := {}
	for t in range(0, idx.size(), 3):
		var n := norms[idx[t]]
		var key := Vector3i(roundi(n.x), roundi(n.y), roundi(n.z))
		if not faces.has(key):
			faces[key] = {"verts": [], "map": {}, "idx": []}
		var f: Dictionary = faces[key]
		for c in 3:
			var vi := idx[t + c]
			if not f["map"].has(vi):
				f["map"][vi] = f["verts"].size()
				f["verts"].append(verts[vi])
			f["idx"].append(f["map"][vi])
	return faces


# Baked voxel-art shading, multiplied into the face's atlas texel. Measured
# in-game the sun is a backlight: +Y faces overexpose while verticals only get
# the cool ambient - so the bake runs AGAINST the engine light (darken top,
# warm-lift sides) to close that gap instead of doubling it. All 4 horizontal
# factors are identical because Enemy yaw-rotates the model (a per-side
# difference would visibly spin with it). Crease depth comes from the
# 8-neighbour AO, which also darkens the stair-step top rings (ledges) and so
# kills the zebra banding on the dome.
const FACE_SHADE := {
	Vector3i(0, 1, 0): Color(0.84, 0.84, 0.84),
	Vector3i(0, -1, 0): Color(0.58, 0.58, 0.58),
	Vector3i(1, 0, 0): Color(1.10, 1.06, 0.97),
	Vector3i(-1, 0, 0): Color(1.10, 1.06, 0.97),
	Vector3i(0, 0, 1): Color(1.10, 1.06, 0.97),
	Vector3i(0, 0, -1): Color(1.10, 1.06, 0.97),
}


func _occ_at(v: Vector3i) -> bool:
	if v.x < 0 or v.x >= NX or v.y < 0 or v.y >= NY or v.z < 0 or v.z >= NZ:
		return false
	return _occ[_idx(v.x, v.y, v.z)] == 1


func _face_ao(i: int, j: int, k: int, d: Vector3i) -> float:
	# Sample the 8 in-plane neighbors of the empty cell this face looks into;
	# each occupied one pinches the face into a crease.
	var o := Vector3i(i, j, k) + d
	var t1 := Vector3i(d.y, d.z, d.x)
	var t2 := Vector3i(d.z, d.x, d.y)
	var dark := 0.0
	for s: int in [-1, 1]:
		if _occ_at(o + t1 * s):
			dark += 0.055
		if _occ_at(o + t2 * s):
			dark += 0.055
	for s1: int in [-1, 1]:
		for s2: int in [-1, 1]:
			if _occ_at(o + t1 * s1 + t2 * s2):
				dark += 0.028
	return maxf(1.0 - dark, 0.68)


const ATLAS_W := 64  # power of two so fi>>6 / fi&63 map face index -> texel

func _emit_mesh() -> ArrayMesh:
	var tmpl := _face_templates()
	var vout := PackedVector3Array()
	var nout := PackedVector3Array()
	var iout := PackedInt32Array()
	var face_cols := PackedColorArray()  # one entry per emitted quad (4 verts)
	var face_emis := PackedColorArray()  # parallel: emission texel per quad
	for i in NX:
		for j in NY:
			for k in NZ:
				if _occ[_idx(i, j, k)] == 0:
					continue
				var center := Vector3(_x(i), _y(j), _z(k))
				var vid := _idx(i, j, k)
				var col := _col[vid]
				for d in DIRS:
					var dv: Vector3i = d
					var ni := i + dv.x
					var nj := j + dv.y
					var nk := k + dv.z
					var covered := ni >= 0 and ni < NX and nj >= 0 and nj < NY \
							and nk >= 0 and nk < NZ and _occ[_idx(ni, nj, nk)] == 1
					if covered:
						continue
					face_cols.append(_mul_col(col, FACE_SHADE[dv] as Color,
							_face_ao(i, j, k, dv)))
					var em: Color = _emis[vid]
					if em.a < 0.5:  # unpainted rice: default lift by direction
						em = Color(0, 0, 0, 1) if dv.y < 0 \
								else _emis_abs(EMIT_RICE_TOP if dv.y > 0 else EMIT_RICE_SIDE)
					face_emis.append(em)
					var f: Dictionary = tmpl[dv]
					var base := vout.size()
					for tv in f["verts"]:
						vout.append(center + (tv as Vector3) * VOX)
						nout.append(Vector3(dv))
					for ti in f["idx"]:
						iout.append(base + int(ti))
	# One-texel-per-face atlas; every corner of a quad samples its texel center.
	var n_faces := face_cols.size()
	var rows := (n_faces + ATLAS_W - 1) >> 6
	var img := Image.create(ATLAS_W, rows, false, Image.FORMAT_RGBA8)
	for fi in n_faces:
		img.set_pixel(fi & 63, fi >> 6, face_cols[fi])
	# Emission atlas (same texel-per-face layout). The FACTOR must stay white -
	# a colored emission factor gets double-gamma-lifted by the exporter+
	# importer pair - but texture texels round-trip losslessly, so the warm
	# lift lives in the texels.
	var eimg := Image.create(ATLAS_W, rows, false, Image.FORMAT_RGBA8)
	eimg.fill(Color.BLACK)
	for fi in n_faces:
		var ec := face_emis[fi]
		ec.a = 1.0
		eimg.set_pixel(fi & 63, fi >> 6, ec)
	var uvout := PackedVector2Array()
	uvout.resize(vout.size())
	for vi in vout.size():
		var fi := vi >> 2  # 4 verts per quad, appended in face order
		uvout[vi] = Vector2(
				(float(fi & 63) + 0.5) / float(ATLAS_W),
				(float(fi >> 6) + 0.5) / float(rows))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vout
	arrays[Mesh.ARRAY_NORMAL] = nout
	arrays[Mesh.ARRAY_TEX_UV] = uvout
	arrays[Mesh.ARRAY_INDEX] = iout
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.roughness = 0.85
	# Texels are pre-divided by EMIT_ENERGY; at 1.6 the full-white glint texel
	# clears the game's glow_hdr_threshold (1.25) for a soft sparkle on
	# desktop, while on gl_compatibility it still renders full-bright.
	mat.emission_enabled = true
	mat.emission = Color.WHITE
	mat.emission_energy_multiplier = EMIT_ENERGY
	mat.emission_texture = ImageTexture.create_from_image(eimg)
	mesh.surface_set_material(0, mat)
	return mesh
