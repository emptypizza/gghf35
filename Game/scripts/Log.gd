class_name Log
extends Node3D

# 강 레인 위를 x축으로 흘러가는 통나무 플랫폼 (Crossy Road/Frogger식).
# 플레이어가 물 위에서 통나무에 올라타면 함께 떠내려가고, 없으면 익사한다.
# 마차/적 로직과는 무관 — 순수 플레이어 횡단용.

var cz: int = 0
var dir: int = 1
var speed: float = 1.2
var length: float = 2.6  # 월드 유닛 길이 (≈2~3타일)

var _body: Node3D       # 물에 둥실 떠 보이게 bob 시킬 시각 루트
var _bob_phase: float = 0.0

const _MARGIN := 1.6  # 보드 밖으로 완전히 나갔다가 반대편에서 재진입

# 3D log glb (build_log_glb.gd). Only the length axis (x) is instance-scaled — a cylinder, so no cross-section distortion.
const LOG_GLB := "res://scripts/glbs/log.glb"
const LOG_NATIVE_LEN := 1.05   # measured log.glb x-span (printed by the builder). scale.x = length / this value.
const LOG_Y := 0.10            # half-submerged look (center y — radius 0.28 puts the bottom below the water).

func init(row: int, drift_dir: int, drift_speed: float, span: float, start_x: float) -> void:
	cz = row
	dir = drift_dir
	speed = drift_speed
	length = span
	position = Vector3(start_x, 0.0, float(row) * GridUtil.TILE_SIZE)
	_bob_phase = start_x * 0.7 + float(row)  # 통나무마다 bob 위상이 달라 한꺼번에 안 흔들리게

func _ready() -> void:
	_build_visual()

func _build_visual() -> void:
	_body = Node3D.new()
	add_child(_body)

	# First choice: 3D log glb. Scale only the length axis (x), placed at a half-submerged y. On failure: billboard -> primitive.
	if _try_glb_log():
		return

	# Second choice: billboard log sprite (if present). Width matches the log length. Otherwise primitive fallback.
	var sprite := CharacterMesh.build_billboard("res://scripts/gen/props/log.png", length, "width")
	if sprite != null:
		sprite.position = Vector3(0, 0.34, 0)
		# 주인공이 늘 통나무 위에 그려지도록 통나무도 블렌드 큐(깊이 기록 안 함)로 옮기고
		# render_priority를 주인공보다 낮게 둔다(순서는 CharacterMesh.PRIORITY_*가 단일 기준).
		# 나무·마차 등 불투명 소품은 여전히 깊이 테스트로 통나무를 가린다.
		sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
		sprite.render_priority = CharacterMesh.PRIORITY_LOG
		_body.add_child(sprite)
		return

	var body := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.28
	cyl.bottom_radius = 0.28
	cyl.height = length
	body.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.52, 0.37, 0.22)
	body.material_override = mat
	body.rotation_degrees = Vector3(0, 0, 90)  # 원기둥 축을 x로 눕힘
	body.position = Vector3(0, 0.06, 0)
	_body.add_child(body)

	# 양 끝 나이테(컷 단면) — 통나무 방향감을 준다.
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color(0.70, 0.55, 0.36)
	for ex in [-length * 0.5, length * 0.5]:
		var cap := MeshInstance3D.new()
		var cmesh := CylinderMesh.new()
		cmesh.top_radius = 0.30
		cmesh.bottom_radius = 0.30
		cmesh.height = 0.05
		cap.mesh = cmesh
		cap.material_override = ring_mat
		cap.rotation_degrees = Vector3(0, 0, 90)
		cap.position = Vector3(ex, 0.06, 0)
		_body.add_child(cap)

	# 위쪽 밝은 결 스트라이프 (가독성).
	var top := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(length * 0.92, 0.06, 0.18)
	top.mesh = box
	var tmat := StandardMaterial3D.new()
	tmat.albedo_color = Color(0.63, 0.46, 0.28)
	top.material_override = tmat
	top.position = Vector3(0, 0.30, 0)
	_body.add_child(top)

# Loads and attaches the 3D log glb. Stretches only the length axis (x) (a cylinder, so no distortion), placed at a half-submerged y.
# All child rotations are multiples of 90 degrees (axis-aligned), so a non-uniform root scale stays pure per-axis with no shear.
# On failure (missing file / load error) returns false -> the caller falls back to billboard -> primitive.
func _try_glb_log() -> bool:
	# LAYERING CONTRACT: logs spawn before the player builds its visual, so we can't
	# ask the player which branch it took. If the hero glb fails to load, Player falls
	# back to the knight billboard sprite, which relies on the billboard log branch
	# (blend queue, no depth write, PRIORITY_LOG < PRIORITY_PLAYER) to always render
	# beneath it. An opaque depth-writing glb log would depth-clip that sprite, so we
	# predict via CharacterMesh.scene_loadable — a real (memoized, cache-shared) load
	# attempt, because ResourceLoader.exists() stays true for corrupt/LFS-stub assets
	# whose .import sidecar is committed — and fall back alongside the player.
	if not CharacterMesh.scene_loadable(Player.HEALER_GLB):
		return false
	if not ResourceLoader.exists(LOG_GLB):
		return false
	var packed = load(LOG_GLB)
	if not (packed is PackedScene):
		return false
	var inst = packed.instantiate()
	if inst == null or not (inst is Node3D):
		return false
	var m := inst as Node3D
	m.scale = Vector3(length / LOG_NATIVE_LEN, 1.0, 1.0)  # stretch length only (width = measured radius kept; gameplay occupied width unchanged)
	# The barrel is a round cylinder along X, so stretching X keeps it round — but the
	# knot stubs (knotTop/knotSide) are cylinders whose axes are Y/Z: their circular
	# cross-sections lie in the X plane and the root's X stretch would squash them into
	# ellipses. Counter-scale each knot's local X so cross-sections stay round while
	# the barrel still stretches (knot positions still spread along the barrel).
	for knot in m.find_children("knot*", "", true, false):
		var knot3d := knot as Node3D
		if knot3d != null:
			knot3d.scale.x *= LOG_NATIVE_LEN / length
	m.position = Vector3(0.0, LOG_Y, 0.0)
	_body.add_child(m)
	return true

func _left_bound() -> float:
	return -_MARGIN - length * 0.5

func _right_bound() -> float:
	return float(GridUtil.COLS - 1) + _MARGIN + length * 0.5

func _process(delta: float) -> void:
	position.x += float(dir) * speed * delta
	if dir > 0 and position.x > _right_bound():
		position.x = _left_bound()
	elif dir < 0 and position.x < _left_bound():
		position.x = _right_bound()
	# 물에 둥실 떠 있는 느낌(시각 전용 — 그리드/탑승 로직과 무관).
	if _body != null:
		var t := Time.get_ticks_msec() / 1000.0
		_body.position.y = sin(t * 2.2 + _bob_phase) * 0.04
		_body.rotation.z = sin(t * 1.6 + _bob_phase) * 0.04

# 주어진 월드 x가 이 통나무 위인지 (살짝 여유).
func covers_x(world_x: float) -> bool:
	return absf(world_x - position.x) <= (length * 0.5 + 0.15)

func drift_dx(delta: float) -> float:
	return float(dir) * speed * delta
