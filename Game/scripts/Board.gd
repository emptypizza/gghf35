class_name Board
extends Node3D

# mokup1.png 룩의 러시 보드를 코드로 빌드한다.
# - 레인 타입별 색 타일(잔디 명암 교차 / 파란 강 / 흙길)
# - 강 위 중앙 통나무 다리(마차·플레이어 안전 횡단로)
# - 가장자리 숲 장식(나무/덤불/바위)
# - 끝 행의 빛나는 파란 포탈(골)
# 프로젝트 규칙: 액터/배경 모두 코드-빌드, 메시는 자식 노드, 프리미티브 placeholder.

const TILE_DIR := "res://scripts/gen/map/tiles/"
const WATER_SHADER := "res://scripts/shaders/water.gdshader"
const PORTAL_SHADER := "res://scripts/shaders/portal.gdshader"

var _mat_cache: Dictionary = {}
var _tex_cache: Dictionary = {}
var _water_mat_cache: ShaderMaterial
var _portal_core: MeshInstance3D
var _portal_ring: MeshInstance3D

func _ready() -> void:
	_build_tiles()
	_build_broken_bridges()
	_build_riverbanks()
	_build_path_detail()
	_build_ground_detail()
	_build_edge_forest()
	_build_flowers()
	_build_landmarks()
	_build_portal()

func _mat(color: Color, emission: Color = Color.BLACK, energy: float = 1.0) -> StandardMaterial3D:
	var key := "%s|%s|%.2f" % [color, emission, energy]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	if emission != Color.BLACK:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = energy
	_mat_cache[key] = m
	return m

func _load_tex(tex_name: String) -> Texture2D:
	if _tex_cache.has(tex_name):
		return _tex_cache[tex_name]
	var path := TILE_DIR + tex_name + ".png"
	var tex: Texture2D = load(path) if ResourceLoader.exists(path) else null
	_tex_cache[tex_name] = tex
	return tex

func _ground_mat(tex: Texture2D, tint: Color, emission: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.albedo_color = tint
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if emission != Color.BLACK:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = energy
	return m

# 잔디/길/물처럼 명암 교차(even/odd)가 필요한 레인용. 같은 텍스처에 밝기 틴트만 다르게.
func _ground_pair(tex_name: String, flat_a: Color, flat_b: Color, emission: Color = Color.BLACK, energy: float = 1.0) -> Array:
	var tex := _load_tex(tex_name)
	if tex == null:
		return [_mat(flat_a, emission, energy), _mat(flat_b, emission, energy)]
	return [
		_ground_mat(tex, Color(1.0, 1.0, 1.0), emission, energy),
		_ground_mat(tex, Color(0.87, 0.91, 0.83), emission, energy),
	]

# 흐르는 강 셰이더 머티리얼(있으면). 컴파일/누락 시 null → 호출부가 텍스처 물타일로 폴백.
func _water_mat() -> ShaderMaterial:
	if _water_mat_cache != null:
		return _water_mat_cache
	if not ResourceLoader.exists(WATER_SHADER):
		return null
	var sh: Shader = load(WATER_SHADER)
	if sh == null:
		return null
	var m := ShaderMaterial.new()
	m.shader = sh
	_water_mat_cache = m
	return m

func _ground_single(tex_name: String, flat: Color, emission: Color = Color.BLACK, energy: float = 1.0) -> StandardMaterial3D:
	var tex := _load_tex(tex_name)
	if tex == null:
		return _mat(flat, emission, energy)
	return _ground_mat(tex, Color.WHITE, emission, energy)

static func _hash2(a: int, b: int) -> int:
	var h := (a * 73856093) ^ (b * 19349663)
	return absi(h)

# 같은 메시·머티리얼 인스턴스들을 MultiMesh 1개로 묶어 그린다(드로우콜 절감).
func _multimesh_layer(mat: Material, mesh: Mesh, transforms: Array) -> void:
	if transforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	add_child(mmi)

# 텍스처에 틴트만 달리한 바닥 머티리얼(텍스처 없으면 flat 색 폴백). 잔디/길 색 변주에 사용.
func _tinted(tex_name: String, tint: Color, flat: Color) -> StandardMaterial3D:
	var tex := _load_tex(tex_name)
	if tex == null:
		return _mat(flat)
	return _ground_mat(tex, tint, Color.BLACK, 1.0)

func _build_tiles() -> void:
	# 레인별 팔레트 + 잔디 3틴트 변주. 텍스처가 있으면 입히고 없으면 평면 색 폴백.
	# 잔디/길은 얇은 박스로 만들어 레인 경계에 단차(블록 깊이)를 준다(태양광이 측면을 어둡게).
	# 570개(19×30) 타일을 머티리얼별 MultiMesh로 배칭해 드로우콜을 ~8개로 유지한다.
	var water := _ground_pair("water", Color(0.20, 0.55, 0.86), Color(0.16, 0.48, 0.80), Color(0.05, 0.18, 0.32), 0.6)
	# 잔디 틴트: 근접 3색이 아니라 폭을 넓혀 변주가 눈에 보이게 하고, 올리브 쪽으로 당긴다(네온 방지).
	# + 어두운 '패치' 틴트를 군집(2×2 클럼프)으로 깔아 목업의 톤 브레이크를 준다.
	var grass_a := _tinted("grass", Color(1.02, 1.0, 0.90), Color(0.44, 0.68, 0.28))
	var grass_b := _tinted("grass", Color(0.88, 0.94, 0.80), Color(0.38, 0.62, 0.25))
	var grass_c := _tinted("grass", Color(1.07, 1.03, 0.86), Color(0.52, 0.76, 0.32))
	var grass_patch := _tinted("grass", Color(0.70, 0.80, 0.60), Color(0.33, 0.54, 0.24))  # 깊은 올리브 패치(비발광).
	var grass_tints := [grass_a, grass_b, grass_c]
	var path_a := _tinted("path", Color(1.0, 1.0, 1.0), Color(0.64, 0.49, 0.33))
	var path_b := _tinted("path", Color(0.90, 0.87, 0.81), Color(0.58, 0.44, 0.29))
	# 강: 흐르는 물 셰이더(단일 머티리얼 1배치). 셰이더 없으면 기존 텍스처 물타일 even/odd로 폴백.
	var water_flow: Material = _water_mat()
	var water_a: Material = water_flow if water_flow != null else water[0]
	var water_b: Material = water_flow if water_flow != null else water[1]
	var plank := _ground_single("plank", Color(0.55, 0.40, 0.24))

	var block := BoxMesh.new()
	block.size = Vector3(1.0, 0.22, 1.0)  # 잔디/길 블록(측면 단차).
	var flat := PlaneMesh.new()
	flat.size = Vector2(1, 1)  # 물/다리용 평면.
	const GRASS_TOP := -0.11  # box center → top=0 (액터 접지면)
	const PATH_TOP := -0.16   # box center → top=-0.05 (잔디보다 낮은 흙길)

	# 머티리얼 → 변환목록 + 머티리얼별 메시. 같은 머티리얼은 한 MultiMesh로 묶인다.
	var batches: Dictionary = {}
	var mesh_of: Dictionary = {}
	for z in GridUtil.ROWS:
		var lane := LaneConfig.lane_type(z)
		for x in GridUtil.COLS:
			var even := (x + z) % 2 == 0
			var mat: Material
			var mesh: Mesh
			var y := 0.0
			match lane:
				LaneConfig.LaneType.RIVER:
					if LaneConfig.is_bridge_col(x) and LaneConfig.has_bridge(z):
						mat = plank   # 통나무 다리(파괴된 강 행은 물로 남는다)
						mesh = flat
						y = 0.02
					else:
						mat = water_a if even else water_b
						mesh = flat
						y = -0.10
				LaneConfig.LaneType.PATH:
					mat = path_a if even else path_b
					mesh = block
					y = PATH_TOP
				_:
					# 어두운 패치를 2×2 클럼프로(x/2,z/2 정수나눗셈 → 인접 4셀 동일 해시). 나머지는 3틴트 변주.
					if _hash2(x / 2, z / 2) % 5 == 0:
						mat = grass_patch
					else:
						mat = grass_tints[_hash2(x * 5 + 2, z * 3 + 1) % 3]
					mesh = block
					y = GRASS_TOP
			if not batches.has(mat):
				batches[mat] = []
				mesh_of[mat] = mesh
			batches[mat].append(Transform3D(Basis(), GridUtil.cell_to_world(x, z, y)))

	for mat in batches:
		_multimesh_layer(mat, mesh_of[mat], batches[mat])

# 가시 밴드 잔디에 낮은 잔풀 다발 + 조약돌을 뿌려 빈 잔디밭을 채운다(목업의 텍스처 있는 잔디).
# 전부 불투명(gl_compat에서 교차 알파쿼드 지양)·낮음(≤0.16)이라 액터/가독성 영향 없음. 색상별 MultiMesh.
func _build_ground_detail() -> void:
	var tuft := CylinderMesh.new()  # 위가 뾰족한 원뿔 = 잔디 다발.
	tuft.top_radius = 0.0
	tuft.bottom_radius = 0.13
	tuft.height = 0.16
	tuft.radial_segments = 5
	var pebble := BoxMesh.new()
	pebble.size = Vector3(0.16, 0.09, 0.16)
	var tuft_a: Array = []
	var tuft_b: Array = []
	var pebble_xf: Array = []
	for z in range(1, GridUtil.ROWS - 1):
		if LaneConfig.lane_type(z) != LaneConfig.LaneType.GRASS:
			continue
		for x in range(4, GridUtil.COLS - 3):  # x∈[4,15] 가시 밴드
			var h := _hash2(x * 11 + 5, z * 7 + 2)
			var jx := (float(h % 7) - 3.0) * 0.09
			var jz := (float((h / 7) % 7) - 3.0) * 0.09
			var pos := GridUtil.cell_to_world(x, z, 0.08) + Vector3(jx, 0, jz)
			if h % 9 == 0:
				tuft_a.append(Transform3D(Basis(), pos))
			elif h % 9 == 1:
				tuft_b.append(Transform3D(Basis(), pos))
			elif h % 13 == 4:
				pebble_xf.append(Transform3D(Basis(), GridUtil.cell_to_world(x, z, 0.045) + Vector3(jx, 0, jz)))
	_multimesh_layer(_mat(Color(0.40, 0.62, 0.30)), tuft, tuft_a)
	_multimesh_layer(_mat(Color(0.30, 0.52, 0.24)), tuft, tuft_b)
	_multimesh_layer(_mat(Color(0.55, 0.56, 0.55)), pebble, pebble_xf)

# 강↔잔디 경계에 젖은 흙 띠 + 옅은 포말 라인을 깔아 물이 잔디에 부드럽게 맞물리게 한다(하드 심 제거).
# 불투명 평면 데칼 2배치. 다리 칸(x8-10)은 건넘목이라 건너뛴다. 무충돌.
func _build_riverbanks() -> void:
	var mud := PlaneMesh.new()
	mud.size = Vector2(1.0, 0.30)
	var foam := PlaneMesh.new()
	foam.size = Vector2(1.0, 0.14)
	var mud_mat := _mat(Color(0.34, 0.26, 0.17))
	var foam_mat := _mat(Color(0.86, 0.93, 0.97), Color(0.45, 0.58, 0.70), 0.35)  # 약한 발광(과발광 방지).
	var mud_xf: Array = []
	var foam_xf: Array = []
	for band in LaneConfig.RIVER_BANDS:
		# 경계 z와, 잔디가 있는 방향(mud를 잔디 쪽으로 살짝 민다).
		var seams := [float(band.x) - 0.5, float(band.y) + 0.5]
		var grass_side := [-1.0, 1.0]
		for si in 2:
			var zc: float = seams[si]
			var mud_z: float = zc + grass_side[si] * 0.28
			for x in range(0, GridUtil.COLS):
				if LaneConfig.is_bridge_col(x):
					continue
				mud_xf.append(Transform3D(Basis(), Vector3(float(x), 0.02, mud_z)))
				foam_xf.append(Transform3D(Basis(), Vector3(float(x), 0.015, zc)))
	_multimesh_layer(mud_mat, mud, mud_xf)
	_multimesh_layer(foam_mat, foam, foam_xf)

# 흙길에 어두운 경계 테두리 + 길 따라 이어지는 바퀴자국 2줄을 데칼로 얹어 마른 흙 텍스처를 준다.
# 평면 데칼 2배치. 규칙(레인 밴드) 불변.
func _build_path_detail() -> void:
	var rim := PlaneMesh.new()
	rim.size = Vector2(1.0, 0.16)
	var rut := PlaneMesh.new()
	rut.size = Vector2(1.0, 0.12)
	var rim_mat := _mat(Color(0.42, 0.30, 0.18))
	var rut_mat := _mat(Color(0.40, 0.29, 0.17))
	var rim_xf: Array = []
	var rut_xf: Array = []
	for band in LaneConfig.PATH_BANDS:
		for x in range(0, GridUtil.COLS):
			rim_xf.append(Transform3D(Basis(), Vector3(float(x), -0.02, float(band.x) - 0.5)))
			rim_xf.append(Transform3D(Basis(), Vector3(float(x), -0.02, float(band.y) + 0.5)))
			for z in range(band.x, band.y + 1):
				rut_xf.append(Transform3D(Basis(), Vector3(float(x), -0.03, float(z) - 0.22)))
				rut_xf.append(Transform3D(Basis(), Vector3(float(x), -0.03, float(z) + 0.22)))
	_multimesh_layer(rim_mat, rim, rim_xf)
	_multimesh_layer(rut_mat, rut, rut_xf)

# 가시 밴드(x∈[4,15])의 좌우 여백 열에 숲·소품을 배치한다. 카메라(직교 size=11, KEEP_WIDTH, 중심 x≈9.5)가
# x=0-2/16-18을 잘라내므로, 예전 edge_cols=[0,1,2,16,17,18]은 전부 화면 밖이었다 → 목업처럼 화면 안을 두르게 옮긴다.
# 밀도 그라데이션: 바깥(4/15)=나무·통나무더미 포함 촘촘, 중간(5/14)=소품+가끔 나무, 안쪽(6/13)=낮은 소품만
# (중앙 hug-lane x8-10 옆엔 키 큰 소품을 두지 않아 가독성 유지). 소품은 무충돌(cosmetic).
func _forest_tier(x: int) -> int:
	if x <= 4 or x >= GridUtil.COLS - 4:  # 4 또는 15: 가시 가장자리 → 촘촘·나무
		return 0
	if x == 5 or x == GridUtil.COLS - 5:  # 5 또는 14: 중간
		return 1
	return 2  # 6 또는 13: 안쪽(hug-lane 근처) → 낮은 소품만

func _build_edge_forest() -> void:
	# 단일 메시 소품(덤불/바위/그루터기/상자/배럴)은 MultiMesh로 배칭. 나무/통나무더미는 다중 파츠라 개별.
	var edge_cols := [4, 5, 6, GridUtil.COLS - 6, GridUtil.COLS - 5, GridUtil.COLS - 4]  # [4,5,6,13,14,15]
	var bush_xf: Array = []
	var rock_xf: Array = []
	var stump_xf: Array = []
	var crate_xf: Array = []
	var barrel_xf: Array = []
	# z≤26만 숲이 담당한다(상단 z=27,28은 _build_landmarks의 HQ 마을 스트립 → 겹침 방지).
	for z in range(1, GridUtil.ROWS - 3):
		if LaneConfig.lane_type(z) != LaneConfig.LaneType.GRASS:
			continue
		for x in edge_cols:
			var h := _hash2(x, z)
			var tier := _forest_tier(x)
			var gap := 2 if tier == 0 else (4 if tier == 1 else 7)  # 안쪽일수록 더 성기게(숨통)
			if h % 16 < gap:
				continue
			var yaw := float(h % 360) * 0.0174533
			var bush := Transform3D(Basis(), GridUtil.cell_to_world(x, z, 0.16))
			var rock := Transform3D(Basis.from_euler(Vector3(0.2, yaw, 0.1)), GridUtil.cell_to_world(x, z, 0.13))
			var stump := Transform3D(Basis.from_euler(Vector3(0, yaw, 0)), GridUtil.cell_to_world(x, z, 0.16))
			var crate := Transform3D(Basis.from_euler(Vector3(0, yaw, 0)), GridUtil.cell_to_world(x, z, 0.21))
			var barrel := Transform3D(Basis(), GridUtil.cell_to_world(x, z, 0.26))
			match tier:
				0:  # 바깥: 나무·통나무더미 포함 풀 팔레트로 촘촘히 프레이밍
					match h % 9:
						0, 1: _make_tree(x, z, h)
						2, 3: bush_xf.append(bush)
						4: rock_xf.append(rock)
						5: stump_xf.append(stump)
						6: crate_xf.append(crate)
						7: barrel_xf.append(barrel)
						_: _make_log_pile(x, z, h)
				1:  # 중간: 나무는 가끔, 나머지는 소품
					match h % 8:
						0: _make_tree(x, z, h)
						1, 2: bush_xf.append(bush)
						3: rock_xf.append(rock)
						4: stump_xf.append(stump)
						5: crate_xf.append(crate)
						6: barrel_xf.append(barrel)
						_: _make_log_pile(x, z, h)
				_:  # 안쪽(hug-lane 근처): 낮은 소품만(키 큰 것 금지)
					match h % 5:
						0, 1: bush_xf.append(bush)
						2: rock_xf.append(rock)
						3: stump_xf.append(stump)
						_: pass  # 일부는 빈 잔디로 숨통

	var bush_mesh := SphereMesh.new()
	bush_mesh.radius = 0.32
	bush_mesh.height = 0.38
	_multimesh_layer(_mat(Color(0.36, 0.62, 0.30)), bush_mesh, bush_xf)

	var rock_mesh := BoxMesh.new()
	rock_mesh.size = Vector3(0.4, 0.3, 0.4)
	_multimesh_layer(_mat(Color(0.55, 0.56, 0.58)), rock_mesh, rock_xf)

	var stump_mesh := CylinderMesh.new()
	stump_mesh.top_radius = 0.24
	stump_mesh.bottom_radius = 0.26
	stump_mesh.height = 0.32
	_multimesh_layer(_mat(Color(0.46, 0.32, 0.19)), stump_mesh, stump_xf)

	var crate_mesh := BoxMesh.new()
	crate_mesh.size = Vector3(0.42, 0.42, 0.42)
	_multimesh_layer(_mat(Color(0.62, 0.45, 0.26)), crate_mesh, crate_xf)

	var barrel_mesh := CylinderMesh.new()
	barrel_mesh.top_radius = 0.20
	barrel_mesh.bottom_radius = 0.22
	barrel_mesh.height = 0.52
	_multimesh_layer(_mat(Color(0.40, 0.28, 0.16)), barrel_mesh, barrel_xf)

func _make_log_pile(cx: int, cz: int, h: int) -> void:
	# 통나무 더미: 아래 2개 + 위 1개(피라미드). 가장자리 벌목 느낌.
	var root := Node3D.new()
	root.position = GridUtil.cell_to_world(cx, cz, 0.0)
	root.rotation.y = float(h % 4) * 0.18
	add_child(root)
	var mat := _mat(Color(0.50, 0.36, 0.22))
	var cap := _mat(Color(0.66, 0.50, 0.32))
	var positions := [Vector3(-0.17, 0.15, 0), Vector3(0.17, 0.15, 0), Vector3(0, 0.42, 0)]
	for p in positions:
		var logm := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.15
		cyl.bottom_radius = 0.15
		cyl.height = 0.66
		logm.mesh = cyl
		logm.material_override = mat
		logm.rotation_degrees = Vector3(90, 0, 0)  # 축을 z로 눕힘
		logm.position = p
		root.add_child(logm)
		var endcap := MeshInstance3D.new()
		var ecyl := CylinderMesh.new()
		ecyl.top_radius = 0.16
		ecyl.bottom_radius = 0.16
		ecyl.height = 0.04
		endcap.mesh = ecyl
		endcap.material_override = cap
		endcap.rotation_degrees = Vector3(90, 0, 0)
		endcap.position = p + Vector3(0, 0, 0.33)
		root.add_child(endcap)

func _build_flowers() -> void:
	# 잔디 위에 데이지 클러스터(꽃 하나당 3장 미니클럼프). 흰색 위주, 노랑 조금, 빨강은 드물게.
	# 작고 납작·저발광이라 픽업처럼 번쩍이지 않고 가독성에 영향 없다. 색상별 MultiMesh.
	var reds: Array = []
	var yellows: Array = []
	var whites: Array = []
	var offs := [Vector3(0, 0, 0), Vector3(0.13, 0, 0.06), Vector3(-0.11, 0, -0.07)]
	for z in range(1, GridUtil.ROWS - 1):
		if LaneConfig.lane_type(z) != LaneConfig.LaneType.GRASS:
			continue
		for x in range(3, GridUtil.COLS - 2):  # x∈[3,16] (가시 밴드 + 살짝 여유)
			var h := _hash2(x * 7 + 3, z * 5 + 1)
			if h % 5 != 0:
				continue  # 약 20%에 꽃 무리
			var base := GridUtil.cell_to_world(x, z, 0.06) + Vector3((float(h % 5) - 2.0) * 0.1, 0, (float((h / 5) % 5) - 2.0) * 0.1)
			var arr: Array = whites
			if h % 12 == 0:
				arr = reds     # 빨강은 드물게
			elif h % 3 == 2:
				arr = yellows
			for o in offs:
				arr.append(Transform3D(Basis(), base + o))
	var petal := SphereMesh.new()
	petal.radius = 0.11
	petal.height = 0.09
	_multimesh_layer(_mat(Color(0.94, 0.34, 0.36), Color(0.22, 0.04, 0.04), 0.2), petal, reds)
	_multimesh_layer(_mat(Color(0.98, 0.88, 0.34), Color(0.26, 0.20, 0.04), 0.2), petal, yellows)
	_multimesh_layer(_mat(Color(0.97, 0.97, 0.99), Color(0.20, 0.20, 0.22), 0.15), petal, whites)

func _build_landmarks() -> void:
	# 목업의 'HQ 마을'을 포탈(z=29 중앙) 양옆 잔디행(z=27,28)에 군집한다(대장간 화로 발광 + 집·상점).
	# 중앙 x8-10은 성배 최종 진입로라 비운다. 엣지 숲은 z≤26만 담당하므로 이 상단 스트립과 겹치지 않는다.
	# 모두 가시 밴드 x∈[4,15]. 시각 전용(무충돌).
	_make_smithy(6, 27)
	_make_house(5, 28)
	_make_shop(GridUtil.COLS - 6, 27)     # x=13
	_make_house(GridUtil.COLS - 5, 28)    # x=14
	_make_fence(4, 27, 2)
	_make_fence(GridUtil.COLS - 4, 27, 2)  # x=15
	# 마을 앞 통·상자 무더기(좌우 여백). MultiMesh 2배치.
	var crate_mesh := BoxMesh.new()
	crate_mesh.size = Vector3(0.42, 0.42, 0.42)
	var barrel_mesh := CylinderMesh.new()
	barrel_mesh.top_radius = 0.20
	barrel_mesh.bottom_radius = 0.22
	barrel_mesh.height = 0.52
	var crate_xf: Array = []
	var barrel_xf: Array = []
	for c in [Vector2i(7, 28), Vector2i(GridUtil.COLS - 8, 28)]:  # x=7, 11 (마을 앞·낮음)
		crate_xf.append(Transform3D(Basis(), GridUtil.cell_to_world(c.x, c.y, 0.21)))
	for c in [Vector2i(4, 28), Vector2i(GridUtil.COLS - 4, 28)]:  # x=4, 15 (마을 옆)
		barrel_xf.append(Transform3D(Basis(), GridUtil.cell_to_world(c.x, c.y, 0.26)))
	_multimesh_layer(_mat(Color(0.62, 0.45, 0.26)), crate_mesh, crate_xf)
	_multimesh_layer(_mat(Color(0.40, 0.28, 0.16)), barrel_mesh, barrel_xf)

func _building_base(cx: int, cz: int, size: Vector3, wall: Color) -> Node3D:
	var root := Node3D.new()
	root.position = GridUtil.cell_to_world(cx, cz, 0.0)
	add_child(root)
	var body := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	body.mesh = box
	body.material_override = _mat(wall)
	body.position = Vector3(0, size.y * 0.5, 0)
	root.add_child(body)
	return root

func _add_roof(root: Node3D, base_size: Vector3, color: Color) -> void:
	# 박스를 45° 돌려 마름모 단면 → 간이 박공지붕.
	var roof := MeshInstance3D.new()
	var rb := BoxMesh.new()
	rb.size = Vector3(base_size.x * 0.78, base_size.x * 0.78, base_size.z * 1.06)
	roof.mesh = rb
	roof.material_override = _mat(color)
	roof.rotation_degrees = Vector3(0, 0, 45)
	roof.position = Vector3(0, base_size.y + base_size.x * 0.32, 0)
	root.add_child(roof)

func _make_house(cx: int, cz: int) -> void:
	var size := Vector3(0.9, 0.8, 0.9)
	var root := _building_base(cx, cz, size, Color(0.86, 0.78, 0.62))
	_add_roof(root, size, Color(0.62, 0.28, 0.22))
	var door := MeshInstance3D.new()
	var db := BoxMesh.new()
	db.size = Vector3(0.26, 0.42, 0.05)
	door.mesh = db
	door.material_override = _mat(Color(0.40, 0.27, 0.16))
	door.position = Vector3(0, 0.21, size.z * 0.5 + 0.01)
	root.add_child(door)

func _make_smithy(cx: int, cz: int) -> void:
	var size := Vector3(1.0, 0.78, 0.9)
	var root := _building_base(cx, cz, size, Color(0.46, 0.42, 0.40))
	_add_roof(root, size, Color(0.30, 0.30, 0.34))
	# 굴뚝 + 발광 화로(주황).
	var chimney := MeshInstance3D.new()
	var cb := BoxMesh.new()
	cb.size = Vector3(0.22, 0.5, 0.22)
	chimney.mesh = cb
	chimney.material_override = _mat(Color(0.34, 0.32, 0.32))
	chimney.position = Vector3(0.3, size.y + 0.25, -0.2)
	root.add_child(chimney)
	var forge := MeshInstance3D.new()
	var fb := BoxMesh.new()
	fb.size = Vector3(0.3, 0.26, 0.05)
	forge.mesh = fb
	forge.material_override = _mat(Color(1.0, 0.55, 0.15), Color(1.0, 0.45, 0.10), 3.0)
	forge.position = Vector3(0, 0.22, size.z * 0.5 + 0.01)
	root.add_child(forge)

func _make_shop(cx: int, cz: int) -> void:
	var size := Vector3(0.95, 0.72, 0.9)
	var root := _building_base(cx, cz, size, Color(0.80, 0.72, 0.58))
	_add_roof(root, size, Color(0.30, 0.45, 0.62))
	# 줄무늬 차양.
	var awning := MeshInstance3D.new()
	var ab := BoxMesh.new()
	ab.size = Vector3(size.x * 1.02, 0.06, 0.32)
	awning.mesh = ab
	awning.material_override = _mat(Color(0.85, 0.35, 0.30))
	awning.position = Vector3(0, size.y * 0.62, size.z * 0.5 + 0.14)
	awning.rotation_degrees = Vector3(18, 0, 0)
	root.add_child(awning)

func _make_fence(cx: int, cz: int, count: int) -> void:
	# z축으로 이어지는 말뚝 울타리(말뚝 + 가로대).
	var root := Node3D.new()
	root.position = GridUtil.cell_to_world(cx, cz, 0.0)
	add_child(root)
	var wood := _mat(Color(0.54, 0.40, 0.24))
	for i in count:
		var post := MeshInstance3D.new()
		var pb := BoxMesh.new()
		pb.size = Vector3(0.1, 0.42, 0.1)
		post.mesh = pb
		post.material_override = wood
		post.position = Vector3(0, 0.21, float(i))
		root.add_child(post)
	var rail := MeshInstance3D.new()
	var rb := BoxMesh.new()
	rb.size = Vector3(0.06, 0.08, float(count - 1) + 0.1)
	rail.mesh = rb
	rail.material_override = wood
	rail.position = Vector3(0, 0.30, float(count - 1) * 0.5)
	root.add_child(rail)

func _make_tree(cx: int, cz: int, h: int) -> void:
	var root := Node3D.new()
	root.position = GridUtil.cell_to_world(cx, cz, 0.0)
	add_child(root)

	# 빌보드 나무 스프라이트(있으면). 없으면 아래 프리미티브 폴백.
	var sprite := CharacterMesh.build_billboard("res://scripts/gen/props/tree.png", 1.8)
	if sprite != null:
		root.add_child(sprite)
		# 나무 실루엣 그림자(바닥에 투영). 정적이라 1회 생성.
		var shadow := CharacterMesh.make_sprite_shadow(sprite.texture, 1.8)
		if shadow != null:
			root.add_child(shadow)
		return

	var trunk := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.09
	cyl.bottom_radius = 0.13
	cyl.height = 0.5
	trunk.mesh = cyl
	trunk.material_override = _mat(Color(0.40, 0.28, 0.17))
	trunk.position = Vector3(0, 0.25, 0)
	root.add_child(trunk)

	# 둥근 잎 덩어리 2단 (mokup의 동글동글한 나무).
	var lower := MeshInstance3D.new()
	var s1 := SphereMesh.new()
	s1.radius = 0.34
	s1.height = 0.55
	lower.mesh = s1
	lower.material_override = _mat(Color(0.24, 0.49, 0.24))
	lower.position = Vector3(0, 0.62, 0)
	root.add_child(lower)

	var upper := MeshInstance3D.new()
	var s2 := SphereMesh.new()
	s2.radius = 0.24
	s2.height = 0.42
	upper.mesh = s2
	upper.material_override = _mat(Color(0.33, 0.60, 0.30))
	upper.position = Vector3(0, 0.95, 0)
	root.add_child(upper)
	# 결정론적 살짝 회전으로 단조로움 제거.
	root.rotation.y = float(h % 360) * 0.0174533

func _build_portal() -> void:
	# 끝 행 중앙의 복셀 포탈(골) — mokup1 스타일 풀 코드-빌드(빌보드 미사용):
	# 석재 단상 3단 + 좌우 계단식 석탑 + 상인방을 균일 복셀 블록으로 쌓고(톤 변주는
	# _hash2 → 결정론·리플레이 안정, 이끼 블록 소량), 파란 소용돌이 코어는
	# portal.gdshader(GLES3-safe, 로드 실패 시 발광 프리미티브 폴백).
	# OmniLight 스필·회전 발광 링·상승 motes는 유지.
	var cz := GridUtil.ROWS - 1
	var center := LaneConfig.bridge_center()
	var base := GridUtil.cell_to_world(center, cz, 0.0)

	# 석재 톤 3종 + 이끼(인덱스 3). 블록별 톤은 _stone_tone(결정론).
	var tone_mats: Array = [
		_mat(Color(0.53, 0.54, 0.58)),
		_mat(Color(0.45, 0.46, 0.50)),
		_mat(Color(0.37, 0.38, 0.42)),
		_mat(Color(0.35, 0.50, 0.27)),
	]
	var slab := BoxMesh.new()
	slab.size = Vector3(0.6, 0.28, 0.6)
	var cube := BoxMesh.new()
	cube.size = Vector3(0.55, 0.55, 0.55)
	var slab_xf: Array = [[], [], [], []]
	var cube_xf: Array = [[], [], [], []]

	# 1) 단상 3단 — 아래로 갈수록 넓고 앞(-z)으로 에이프런이 나온다(계단 겸용).
	var tiers: Array = [
		{"half": 4, "rows": [-3, -2, -1, 0], "y": 0.14},
		{"half": 3, "rows": [-2, -1, 0], "y": 0.42},
		{"half": 2, "rows": [-1, 0], "y": 0.70},
	]
	for t in tiers:
		var half: int = t["half"]
		for gx in range(-half, half):
			for gz in t["rows"]:
				var pos := base + Vector3((float(gx) + 0.5) * 0.6, t["y"], (float(gz) + 0.5) * 0.6)
				slab_xf[_stone_tone(gx * 5 + gz, int(t["y"] * 100.0))].append(Transform3D(Basis.IDENTITY, pos))

	# 2) 좌우 계단식 석탑(안쪽 5단, 바깥쪽 3단) + 상인방 — tier1 윗면(y=0.56)에서 시작.
	for side in [-1.0, 1.0]:
		for col in [{"x": 2.5, "n": 5}, {"x": 3.5, "n": 3}]:
			for k in range(int(col["n"])):
				var pos := base + Vector3(side * float(col["x"]) * 0.55, 0.56 + 0.275 + float(k) * 0.55, 0.0)
				cube_xf[_stone_tone(int(side * col["x"] * 10.0), k)].append(Transform3D(Basis.IDENTITY, pos))
	for cx in [-2.5, -1.5, -0.5, 0.5, 1.5, 2.5]:
		var pos := base + Vector3(cx * 0.55, 3.585, 0.0)
		cube_xf[_stone_tone(int(cx * 10.0), 99)].append(Transform3D(Basis.IDENTITY, pos))

	for i in 4:
		if not slab_xf[i].is_empty():
			_multimesh_layer(tone_mats[i], slab, slab_xf[i])
		if not cube_xf[i].is_empty():
			_multimesh_layer(tone_mats[i], cube, cube_xf[i])

	# 3) 파란 소용돌이 코어 — 석탑 사이 세로 쿼드. 셰이더 실패 시 발광 프리미티브.
	_portal_core = MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.4)
	_portal_core.mesh = quad
	var pshader: Shader = load(PORTAL_SHADER) if ResourceLoader.exists(PORTAL_SHADER) else null
	if pshader != null:
		var pmat := ShaderMaterial.new()
		pmat.shader = pshader
		_portal_core.material_override = pmat
	else:
		_portal_core.material_override = _mat(Color(0.25, 0.6, 1.0), Color(0.3, 0.6, 1.0), 3.0)
	_portal_core.position = base + Vector3(0, 1.9, 0.0)
	add_child(_portal_core)

	# 회전하는 발광 링(코어 둘레).
	_portal_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.05
	torus.outer_radius = 1.3
	_portal_ring.mesh = torus
	_portal_ring.material_override = _mat(Color(0.5, 0.85, 1.0), Color(0.5, 0.85, 1.0), 4.0)
	_portal_ring.rotation_degrees = Vector3(90, 0, 0)  # 링 구멍이 +z를 향하도록
	_portal_ring.position = base + Vector3(0, 1.9, 0)
	add_child(_portal_ring)

	# 포탈이 주변 잔디·석재에 파란 빛을 흘린다(OmniLight는 gl_compatibility 안전).
	var glow := OmniLight3D.new()
	glow.position = base + Vector3(0, 1.6, 0)
	glow.light_color = Color(0.35, 0.72, 1.0)
	glow.light_energy = 3.5
	glow.omni_range = 6.0
	add_child(glow)

	# 포탈 면에서 위로 피어오르는 푸른 빛 입자.
	var motes := CPUParticles3D.new()
	motes.amount = 30
	motes.lifetime = 2.2
	motes.position = base + Vector3(0, 0.7, 0.0)
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	motes.emission_box_extents = Vector3(0.9, 0.1, 0.05)
	motes.direction = Vector3(0, 1, 0)
	motes.spread = 12.0
	motes.initial_velocity_min = 0.5
	motes.initial_velocity_max = 1.1
	motes.gravity = Vector3.ZERO
	motes.scale_amount_min = 0.05
	motes.scale_amount_max = 0.12
	var mote_mesh := SphereMesh.new()
	mote_mesh.radius = 0.5
	mote_mesh.height = 1.0
	motes.mesh = mote_mesh
	motes.mesh.surface_set_material(0, _mat(Color(0.6, 0.85, 1.0), Color(0.5, 0.8, 1.0), 2.5))
	add_child(motes)

	# 포탈 양옆을 바위·꽃으로 장식.
	var deco_rock := BoxMesh.new()
	deco_rock.size = Vector3(0.45, 0.34, 0.45)
	var rock_xf: Array = []
	for sx in [-2.2, -1.9, 1.9, 2.2]:
		rock_xf.append(Transform3D(Basis.from_euler(Vector3(0.15, sx, 0.1)), base + Vector3(sx, 0.16, -0.2)))
	_multimesh_layer(_mat(Color(0.52, 0.53, 0.56)), deco_rock, rock_xf)

# 포탈 석재 블록의 톤 인덱스(0..2=석재, 3=이끼) — _hash2 기반 결정론.
static func _stone_tone(a: int, b: int) -> int:
	var h := _hash2(a, b)
	return 3 if h % 7 == 0 else h % 3

# 파괴된 다리의 잔해 — 다리가 있던 칸에 부러진 널빤지 스텁이 반쯤 잠긴 채 비틀려 떠 있다.
# 배치는 _hash2 결정론(리플레이/보드해시 안정). broken_bridge_rows가 비면 아무것도 안 그린다.
func _build_broken_bridges() -> void:
	if LaneConfig.broken_bridge_rows.is_empty():
		return
	var stub := BoxMesh.new()
	stub.size = Vector3(0.55, 0.07, 0.4)
	var xf: Array = []
	var bc := LaneConfig.bridge_center()
	for cz in LaneConfig.broken_bridge_rows:
		var czi := int(cz)
		for dx in range(-LaneConfig.BRIDGE_HALF, LaneConfig.BRIDGE_HALF + 1):
			var h := _hash2(dx * 3 + 1, czi)
			var zoff := -0.32 if h % 2 == 0 else 0.32  # 남/북 물가 쪽으로 밀려난 잔해
			var tilt := float(h % 5 - 2) * 0.08
			var pos := GridUtil.cell_to_world(bc + dx, czi, 0.0) + Vector3(float(h % 3 - 1) * 0.12, -0.055, zoff)
			xf.append(Transform3D(Basis.from_euler(Vector3(tilt, float(h % 7) * 0.4, tilt * 0.5)), pos))
	_multimesh_layer(_mat(Color(0.50, 0.36, 0.21)), stub, xf)

func _process(_delta: float) -> void:
	if _portal_ring != null:
		_portal_ring.rotate_z(_delta * 1.2)
	if _portal_core != null:
		# 코어 맥동: 셰이더/프리미티브 어느 쪽이든 동작하도록 스케일로 준다.
		var s := 1.0 + sin(Time.get_ticks_msec() / 350.0) * 0.05
		_portal_core.scale = Vector3(s, s, 1.0)
		var mat := _portal_core.material_override as StandardMaterial3D
		if mat != null:  # 셰이더 폴백(발광 프리미티브)일 때만 발광 맥동.
			mat.emission_energy_multiplier = 2.4 + sin(Time.get_ticks_msec() / 350.0) * 0.9
