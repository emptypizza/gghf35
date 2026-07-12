class_name MoveTrail
extends Node3D

# 용사가 자발적으로 밟고 지나간 그리드 칸을 청록으로 칠하는 시각 전용 궤적("한붓" 스트로크).
# 스트로크가 이어지는 동안 밟은 칸은 최대 알파로 유지한다. 마지막 스탬프 뒤 짧은 무입력으로
# 스트로크 종료를 판정한 다음 완성된 획을 잠깐 보여주고, 트레일 전체를 함께 부드럽게 지운다.
# MoveGuide와 같은 라이프사이클(GameManager가 생성 → attach → 재시작 시 해제)이지만
# 구동은 Player.hopped 신호다(넉백/첨벙/통나무 드리프트는 try_hop을 안 거쳐 신호가 없으므로
# 자동 제외 = "자발적 이동만"). 렌더는 셀 하나당 평면 쿼드 1개를 단일 MultiMesh에 스탬프한다 → 드로우콜 1개.
# 공개 API: attach(player), stamp_cell(cx, cz), clear(), visited_count(), visible_count(),
#           has_visited(cx, cz), set_visible_enabled(enabled).

const STAMP_Y := 0.04            # 잔디 top(0) 위, 강가 데칼(mud 0.02/foam 0.015) 위, 꽃 0.06·잔풀 0.08 아래
const QUAD_SIZE := 0.88          # 1.0 미만이라 칸 사이 여백 → 연속 리본이 아니라 밟은 칸 스탬프로 읽힘
const TRAIL_COLOR := Color(0.30, 0.82, 0.92, 0.5)  # 이동 가이드 톤의 청록(a = 알파)
const IDLE_SECONDS := 0.35       # 연속 hop 간격(~0.12s)의 약 3배: 크루즈는 유지하고 실제 정지만 감지
const HOLD_SECONDS := 0.15       # 완성된 한 획을 최대 알파로 잠깐 보여주는 시간
const FADE_SECONDS := 0.30       # 획 전체가 함께 사라지는 시간
const FADE_START_SECONDS := IDLE_SECONDS + HOLD_SECONDS
const CLEAR_SECONDS := FADE_START_SECONDS + FADE_SECONDS

var _player: Player
var _mm: MultiMesh
var _material: StandardMaterial3D
var _slot_of: PackedInt32Array   # 셀 인덱스 -> MultiMesh 슬롯(-1 = 없음)
var _count := 0                  # 지금까지 쓴 서로 다른 슬롯 수(= 다음 빈 슬롯). 재방문은 슬롯 재사용(dedup).
var _idle := 0.0                 # 마지막 스탬프 후 경과 초(무입력 타이머). 스탬프마다 0으로 리셋.
var _enabled := true

func _ready() -> void:
	_build()

func _build() -> void:
	var n := GridUtil.COLS * GridUtil.ROWS
	_slot_of = PackedInt32Array()
	_slot_of.resize(n)
	_slot_of.fill(-1)
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED   # 빛 무관 안정색(MoveGuide와 동일)
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA      # 잔디가 비쳐 "칠한" 느낌
	_material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_material.vertex_color_use_as_albedo = true                     # per-instance 색이 albedo를 구동
	_material.albedo_color = Color.WHITE
	var quad := PlaneMesh.new()
	quad.size = Vector2(QUAD_SIZE, QUAD_SIZE)                 # XZ 평면, 법선 +Y(지면 방향)
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true                                    # ★instance_count보다 먼저(뒤에 켜면 재할당돼 색 유실)
	_mm.mesh = quad
	_mm.instance_count = n                                   # 프리할당 → 재할당 없이 성장
	_mm.visible_instance_count = 0
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _mm
	mmi.material_override = _material
	add_child(mmi)  # 유일 자식(테스트 child-count 체크). 노드 position은 원점 고정.

func attach(player: Player) -> void:
	_player = player
	# try_hop이 셀을 실제로 옮긴 자발적 이동만 신호가 온다.
	player.hopped.connect(_on_hopped)

func set_visible_enabled(enabled: bool) -> void:
	_enabled = enabled
	visible = enabled

# 자발적 hop 신호 핸들러 — 물 정책 적용. 열린 물칸(익사칸)은 스킵, 안전한 다리 칸은 칠한다.
func _on_hopped(cx: int, cz: int) -> void:
	if LaneConfig.is_drown_cell(cx, cz):
		return
	stamp_cell(cx, cz)

# 한 칸을 궤적으로 찍는다. 새 슬롯을 할당했으면 true, 이미 있는 칸(dedup)이면 false.
# 어느 경우든 무입력 타이머(_idle)를 0으로 리셋해 스트로크를 이어간다.
func stamp_cell(cx: int, cz: int) -> bool:
	if cx < 0 or cx >= GridUtil.COLS or cz < 0 or cz >= GridUtil.ROWS:
		return false
	_idle = 0.0
	_set_alpha_multiplier(1.0)  # 페이드 중 재입력도 기존 획을 지우지 않고 즉시 이어 그린다.
	var idx := cz * GridUtil.COLS + cx
	if _slot_of[idx] >= 0:
		return false  # 이미 이 스트로크에 있는 칸 — 스트로크만 이어감(타이머 리셋 위에서 완료)
	var slot := _count
	_slot_of[idx] = slot
	_mm.set_instance_transform(slot, Transform3D(Basis(), GridUtil.cell_to_world(cx, cz, STAMP_Y)))
	_mm.set_instance_color(slot, TRAIL_COLOR)  # 최대 알파로 스탬프 — 스트로크 도중 페이드 없음
	_count += 1
	_mm.visible_instance_count = _count
	return true

# 마지막 스탬프 뒤에는 획 전체의 머티리얼 알파 하나만 낮춘다.
# 셀별 버퍼 갱신 없이 MultiMesh 1 draw call을 유지한다.
func _process(delta: float) -> void:
	if not _enabled or _count == 0:
		return
	_idle += delta
	if _idle >= CLEAR_SECONDS:
		clear()
		return
	_set_alpha_multiplier(trail_alpha(_idle))

# 마지막 스탬프 뒤 경과 시간에 따른 전체 알파 배수. 페이드 구간은 quadratic ease-out.
static func trail_alpha(idle: float) -> float:
	if idle <= FADE_START_SECONDS:
		return 1.0
	var t := clampf((idle - FADE_START_SECONDS) / FADE_SECONDS, 0.0, 1.0)
	var remaining := 1.0 - t
	return remaining * remaining

func alpha_multiplier() -> float:
	return _material.albedo_color.a if _material != null else 1.0

func _set_alpha_multiplier(multiplier: float) -> void:
	if _material == null:
		return
	var color := _material.albedo_color
	color.a = clampf(multiplier, 0.0, 1.0)
	_material.albedo_color = color

# 슬롯을 모두 반납해 다음 스트로크가 빈 상태로 시작하도록 한다.
func clear() -> void:
	_slot_of.fill(-1)
	_count = 0
	_idle = 0.0
	_set_alpha_multiplier(1.0)
	if _mm != null:
		_mm.visible_instance_count = 0

func visited_count() -> int:
	return _count

func visible_count() -> int:
	return _mm.visible_instance_count if _mm != null else 0

func has_visited(cx: int, cz: int) -> bool:
	if cx < 0 or cx >= GridUtil.COLS or cz < 0 or cz >= GridUtil.ROWS:
		return false
	return _slot_of[cz * GridUtil.COLS + cx] >= 0
