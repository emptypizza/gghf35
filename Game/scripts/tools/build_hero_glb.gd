extends SceneTree

# Builds the chibi voxel hero swordsman as a single voxel ArrayMesh and exports
#   res://scripts/glbs/hero_voxel.glb
# Player._build_visual picks it up as the TOP visual priority (character-parity
# pass: the hero joins the procedural voxel family — goblin/slime/log/cart — so
# actors and environment share one look, credit-free and reproducible).
#
# Look: 2-head chibi voxel knight — warm skin, blond hair, light cream tunic with
# a red tabard/pauldron accent, brown belt + gold buckle, sword held upright on
# the right hand side (+X, goblin precedent). Front/back silhouettes are distinct
# (face texels + jagged bangs on the front, full blond hair on the back) so the
# 4-way yaw facing reads at gameplay scale.
#
# Run:  godot --headless --path Game --script res://scripts/tools/build_hero_glb.gd
# Then: godot --headless --path Game --import   (refresh the import cache)
#
# Faces -Z (shipped-glb convention — Player yaws the pivot atan2(dx, dz) + PI).
# Colors are baked into a one-texel-per-face atlas (slime precedent): Godot's
# glTF importer does NOT flip vertex_color_use_as_albedo on for imported
# materials, so COLOR_0-only meshes render WHITE in game, while a
# baseColorTexture survives any importer (gated by the hero-voxel-glb-textured
# selftest). An emission atlas bakes a warm side lift (the in-game sun is a
# backlight — camera-facing verticals only get the cool ambient) with eyes kept
# at 0 for contrast and a glow-threshold-clearing eye glint.
#
# Prints the native AABB height to register in CharacterMesh.NATIVE_HEIGHT.

const OUT := "res://scripts/glbs/hero_voxel.glb"

# --- Voxel grid (cell centers; y starts at ground) ---
const VOX := 0.05
const NX := 22
const NY := 24
const NZ := 12

# --- Palette (readable hero: warm vs the goblin green / slime cream) ---
const SKIN := Color(0.96, 0.78, 0.60)
const SKIN_LEG := Color(0.90, 0.70, 0.52)
const HAIR := Color(0.93, 0.74, 0.30)
const TUNIC := Color(0.92, 0.88, 0.78)
const RED := Color(0.78, 0.22, 0.19)     # tabard + pauldron accent
const BELT := Color(0.34, 0.22, 0.12)
const GOLD := Color(0.88, 0.68, 0.24)
const BOOT := Color(0.42, 0.28, 0.15)
const BLADE := Color(0.78, 0.82, 0.88)
const EYE := Color(0.12, 0.15, 0.30)     # navy (slime eye family)
const EYE_GLINT := Color(0.97, 0.98, 1.0)
const CHEEK := Color(0.95, 0.58, 0.48)
const MOUTH := Color(0.55, 0.25, 0.20)

# Emission (baked warm lift, slime precedent). Texels are stored pre-divided by
# EMIT_ENERGY (effective emissive = texel * EMIT_ENERGY). Default (a=0) voxels
# get a face-direction albedo-relative lift at emit time; features override.
const EMIT_ENERGY := 1.6
const EMIT_K_SIDE := 0.13   # verticals: warm lift against the cool backlight fill
const EMIT_K_TOP := 0.05    # already sun-lit
const EMIT_K_METAL := 0.22  # gold + blade sheen
const EMIT_GLINT := Color(1.5, 1.5, 1.5)  # effective > glow_hdr_threshold 1.25

const DIRS := [
	Vector3i(1, 0, 0), Vector3i(-1, 0, 0),
	Vector3i(0, 1, 0), Vector3i(0, -1, 0),
	Vector3i(0, 0, 1), Vector3i(0, 0, -1),
]

var _occ := PackedByteArray()
var _col := PackedColorArray()
var _emis := PackedColorArray()  # per-voxel emission texel (a=0 -> dir default)


func _init() -> void:
	_reset()
	_build_body()
	var mesh := _emit_mesh()
	var aabb := mesh.get_aabb()
	print("hero_voxel: native height=", aabb.size.y, " aabb=", aabb,
			" verts=", mesh.surface_get_array_len(0),
			" tris=", mesh.surface_get_array_index_len(0) / 3)

	var root := Node3D.new()
	root.name = "hero_voxel"
	var mi := MeshInstance3D.new()
	mi.name = "Body"
	mi.mesh = mesh
	root.add_child(mi)

	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_scene(root, state)
	if err == OK:
		err = doc.write_to_filesystem(state, OUT)
	print("export err=", err, " -> ", OUT)
	root.free()
	quit(0 if err == OK else 1)


# --- Body plan (world units; front = -Z, right hand = +X) --------------------

func _build_body() -> void:
	# Boots (two, with a front toe layer) + bare chibi legs under the tunic hem.
	for sx: float in [-1.0, 1.0]:
		var x0 := sx * 0.16
		var x1 := sx * 0.04
		var bmin := Vector3(minf(x0, x1), 0.0, -0.12)
		var bmax := Vector3(maxf(x0, x1), 0.10, 0.12)
		_fill(bmin, bmax, BOOT)
		_fill(Vector3(bmin.x, 0.0, -0.16), Vector3(bmax.x, 0.10, -0.10), BOOT)  # toe
		_fill(Vector3(bmin.x, 0.10, -0.12), Vector3(bmax.x, 0.20, 0.12), SKIN_LEG)
	# Torso: cream tunic, red tabard front stripe, belt + gold buckle across.
	_fill(Vector3(-0.18, 0.20, -0.15), Vector3(0.18, 0.58, 0.15), TUNIC)
	_fill(Vector3(-0.08, 0.20, -0.16), Vector3(0.08, 0.58, -0.10), RED)          # tabard (front shell)
	_fill(Vector3(-0.19, 0.35, -0.16), Vector3(0.19, 0.40, 0.16), BELT)          # belt row
	_fill(Vector3(-0.05, 0.35, -0.16), Vector3(0.05, 0.40, -0.10), GOLD,
			_emis_rel(GOLD, EMIT_K_METAL))                                       # buckle
	# Arms: skin fists below, cream sleeves above; red pauldron caps on top.
	for sx: float in [-1.0, 1.0]:
		var ax0 := sx * 0.30
		var ax1 := sx * 0.20
		var amin_x := minf(ax0, ax1)
		var amax_x := maxf(ax0, ax1)
		_fill(Vector3(amin_x, 0.30, -0.10), Vector3(amax_x, 0.42, 0.10), SKIN)
		_fill(Vector3(amin_x, 0.42, -0.10), Vector3(amax_x, 0.58, 0.10), TUNIC)
		var px0 := sx * 0.33
		var px1 := sx * 0.16
		_fill(Vector3(minf(px0, px1), 0.52, -0.12), Vector3(maxf(px0, px1), 0.62, 0.12), RED)
	# Oversized chibi head (2-head proportion) — skin cube, then the blond hair
	# shell: top cap (overhang), full back panel, side panels, front bangs.
	_fill(Vector3(-0.25, 0.58, -0.20), Vector3(0.25, 1.05, 0.20), SKIN)
	_fill(Vector3(-0.30, 1.00, -0.25), Vector3(0.30, 1.15, 0.25), HAIR)          # cap
	_fill(Vector3(-0.30, 0.58, 0.15), Vector3(0.30, 1.02, 0.30), HAIR)           # back
	for sx: float in [-1.0, 1.0]:
		var hx0 := sx * 0.31
		var hx1 := sx * 0.22
		_fill(Vector3(minf(hx0, hx1), 0.70, -0.05), Vector3(maxf(hx0, hx1), 1.00, 0.20), HAIR)
	_fill(Vector3(-0.25, 0.90, -0.25), Vector3(0.25, 1.00, -0.15), HAIR)         # bangs
	# Jagged bang locks: every 3rd face column drops one voxel (front layer only,
	# floats over the forehead) — breaks the straight hairline, reads chibi-cute.
	for i in NX:
		var x := _x(i)
		if x < -0.25 or x >= 0.25 or i % 3 != 0:
			continue
		_fill(Vector3(x - 0.01, 0.85, -0.25), Vector3(x + 0.01, 0.90, -0.20), HAIR)
	# Face (front head layer recolor): navy eyes + white glints (emissive sparkle),
	# rosy cheeks, small mouth. Explicit zero emission keeps eye/mouth contrast.
	for sx: float in [-1.0, 1.0]:
		var ex0 := sx * 0.16
		var ex1 := sx * 0.06
		_fill(Vector3(minf(ex0, ex1), 0.70, -0.20), Vector3(maxf(ex0, ex1), 0.85, -0.15),
				EYE, Color(0, 0, 0, 1))
		var gx := sx * 0.075
		_fill(Vector3(gx - 0.01, 0.80, -0.20), Vector3(gx + 0.01, 0.85, -0.15),
				EYE_GLINT, _emis_abs(EMIT_GLINT))
		var cx0 := sx * 0.23
		var cx1 := sx * 0.16
		_fill(Vector3(minf(cx0, cx1), 0.64, -0.20), Vector3(maxf(cx0, cx1), 0.69, -0.15),
				CHEEK)
	_fill(Vector3(-0.05, 0.60, -0.20), Vector3(0.05, 0.65, -0.15), MOUTH, Color(0, 0, 0, 1))
	# Sword upright beside the right fist (+X), one cell in front of the arm so
	# faces never fuse with hair/sleeve: gold pommel, brown grip, gold cross-guard,
	# steel blade + 1-voxel tip taper.
	_fill(Vector3(0.30, 0.25, -0.20), Vector3(0.36, 0.30, -0.10), GOLD,
			_emis_rel(GOLD, EMIT_K_METAL))
	_fill(Vector3(0.30, 0.30, -0.20), Vector3(0.36, 0.45, -0.10), BELT)
	_fill(Vector3(0.25, 0.45, -0.20), Vector3(0.41, 0.50, -0.10), GOLD,
			_emis_rel(GOLD, EMIT_K_METAL))
	_fill(Vector3(0.30, 0.50, -0.20), Vector3(0.36, 1.00, -0.10), BLADE,
			_emis_rel(BLADE, EMIT_K_METAL))
	_fill(Vector3(0.30, 1.00, -0.15), Vector3(0.36, 1.05, -0.10), BLADE,
			_emis_rel(BLADE, EMIT_K_METAL))


# --- Grid helpers -------------------------------------------------------------

func _reset() -> void:
	var n := NX * NY * NZ
	_occ = PackedByteArray()
	_occ.resize(n)
	_col = PackedColorArray()
	_col.resize(n)
	_emis = PackedColorArray()
	_emis.resize(n)
	# resize() default-fills with (0,0,0,1) — alpha 1 IS the "explicit" sentinel —
	# so zero it out or the direction-based default lift never applies.
	_emis.fill(Color(0, 0, 0, 0))


func _idx(i: int, j: int, k: int) -> int:
	return (i * NY + j) * NZ + k


func _x(i: int) -> float:
	return (float(i) + 0.5 - NX * 0.5) * VOX


func _y(j: int) -> float:
	return (float(j) + 0.5) * VOX


func _z(k: int) -> float:
	return (float(k) + 0.5 - NZ * 0.5) * VOX


# Deterministic per-voxel hash (Board._hash2 family — reproducible builds).
func _hash3(i: int, j: int, k: int) -> float:
	return fposmod(sin(float(i) * 127.1 + float(j) * 311.7 + float(k) * 74.7) * 43758.5453, 1.0)


func _tint(c: Color, f: float) -> Color:
	return Color(minf(c.r * f, 1.0), minf(c.g * f, 1.0), minf(c.b * f, 1.0), 1.0)


func _mul_col(c: Color, f: Color, s: float) -> Color:
	return Color(minf(c.r * f.r * s, 1.0), minf(c.g * f.g * s, 1.0), minf(c.b * f.b * s, 1.0), 1.0)


# Emission texel from an EFFECTIVE emissive color (pre-divides by EMIT_ENERGY);
# a=1 marks "explicit" so _emit_mesh won't apply the direction default to it.
func _emis_abs(c: Color) -> Color:
	var e := c / EMIT_ENERGY
	e.a = 1.0
	return e


func _emis_rel(albedo: Color, k: float) -> Color:
	return _emis_abs(albedo * k)


# Fill every voxel whose center lies in [bmin, bmax) with col (subtle per-voxel
# tint jitter keeps the voxel patchwork alive). Later fills overwrite earlier
# ones, so build order layers features (tabard over tunic, hair over head...).
# em: raw emission texel — a=0 (default) resolves to a face-direction albedo
# lift at emit time; pass Color(0,0,0,1) for explicit zero (eyes/mouth).
func _fill(bmin: Vector3, bmax: Vector3, col: Color, em := Color(0, 0, 0, 0)) -> void:
	for i in NX:
		var x := _x(i)
		if x < bmin.x or x >= bmax.x:
			continue
		for j in NY:
			var y := _y(j)
			if y < bmin.y or y >= bmax.y:
				continue
			for k in NZ:
				var z := _z(k)
				if z < bmin.z or z >= bmax.z:
					continue
				var id := _idx(i, j, k)
				_occ[id] = 1
				_col[id] = _tint(col, 0.965 + 0.07 * _hash3(i, j, k))
				_emis[id] = em


# --- Meshing (slime precedent: exterior faces only, texel-per-face atlas) -----

# Probe BoxMesh once for its per-face vertex layout + winding, so emitted quads
# match Godot's front-face convention exactly.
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
# in-game the sun is a backlight: darken the top a touch, warm-lift verticals
# (identical on all 4 horizontal dirs — Player yaw-rotates the model, a per-side
# difference would visibly spin with it). Crease depth from the 8-neighbour AO.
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
					if em.a < 0.5:  # default: direction-based albedo-relative lift
						var kf := 0.0
						if dv.y > 0:
							kf = EMIT_K_TOP
						elif dv.y == 0:
							kf = EMIT_K_SIDE
						em = _emis_abs(col * kf)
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
	# Emission atlas (same layout). The FACTOR must stay white — a colored
	# emission factor gets double-gamma-lifted by the exporter+importer pair —
	# but texture texels round-trip losslessly, so the warm lift lives in texels.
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
	# Texels are pre-divided by EMIT_ENERGY; the full glint texel clears the
	# game's glow_hdr_threshold (1.25) for a soft eye sparkle on desktop, while
	# on gl_compatibility it still renders full-bright.
	mat.emission_enabled = true
	mat.emission = Color.WHITE
	mat.emission_energy_multiplier = EMIT_ENERGY
	mat.emission_texture = ImageTexture.create_from_image(eimg)
	mesh.surface_set_material(0, mat)
	return mesh
