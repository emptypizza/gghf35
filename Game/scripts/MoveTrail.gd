class_name MoveTrail
extends Node3D

# 용사가 자발적으로 밟고 지나간 그리드 칸을 청록으로 칠하는 시각 전용 궤적.
# MoveGuide와 같은 라이프사이클(GameManager가 생성 → attach → 재시작 시 해제)이지만
# 매 프레임 추적이 아니라 Player.hopped 신호 구동이다(넉백/첨벙/통나무 드리프트는 try_hop을
# 안 거쳐 신호가 없으므로 자동 제외 = "자발적 이동만"). 한 판 동안 영구, 재시작 시 노드째 해제.
# 렌더는 셀 하나당 평면 쿼드 1개를 단일 MultiMesh에 스탬프 → 드로우콜 1개.
# 공개 API: attach(player), stamp_cell(cx, cz), visited_count(), visible_count(),
#           has_visited(cx, cz), set_visible_enabled(enabled).

const STAMP_Y := 0.04            # 잔디 top(0) 위, 강가 데칼(mud 0.02/foam 0.015) 위, 꽃 0.06·잔풀 0.08 아래
const QUAD_SIZE := 0.88          # 1.0 미만이라 칸 사이 여백 → 연속 리본이 아니라 밟은 칸 스탬프로 읽힘
const TRAIL_COLOR := Color(0.30, 0.82, 0.92, 0.45)  # 이동 가이드 톤의 반투명 청록

var _player: Player
var _mm: MultiMesh
var _visited: PackedByteArray     # 크기 COLS*ROWS, 셀 인덱스별 스탬프 여부(dedup)
var _count := 0                   # 스탬프한 서로 다른 칸 수 = 다음 빈 MultiMesh 슬롯
var _enabled := true

func _ready() -> void:
	_build()

func _build() -> void:
	_visited = PackedByteArray()
	_visited.resize(GridUtil.COLS * GridUtil.ROWS)  # resize()는 0으로 채운다
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED   # 빛 무관 안정색(MoveGuide와 동일)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA      # 잔디가 비쳐 "칠한" 느낌
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.albedo_color = TRAIL_COLOR                            # 색 고정 → per-instance color 불필요
	var quad := PlaneMesh.new()
	quad.size = Vector2(QUAD_SIZE, QUAD_SIZE)                 # XZ 평면, 법선 +Y(지면 방향)
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.mesh = quad
	_mm.instance_count = GridUtil.COLS * GridUtil.ROWS        # 570 프리할당 → 재할당 없이 성장
	_mm.visible_instance_count = 0
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _mm
	mmi.material_override = mat
	add_child(mmi)  # 유일 자식(테스트 child-count 체크). 노드 position은 원점 고정.

func attach(player: Player) -> void:
	_player = player
	# try_hop이 셀을 실제로 옮긴 자발적 이동만 신호가 온다.
	player.hopped.connect(_on_hopped)

func set_visible_enabled(enabled: bool) -> void:
	_enabled = enabled
	visible = enabled

# 자발적 hop 신호 핸들러 — 물 정책 적용. 열린 물칸(익사칸)은 흐르는 물 위 뜬 쿼드가 되므로
# 스킵하고, 안전한 다리 칸(is_drown_cell == false)은 칠한다.
func _on_hopped(cx: int, cz: int) -> void:
	if LaneConfig.is_drown_cell(cx, cz):
		return
	stamp_cell(cx, cz)

# 한 칸을 궤적으로 칠한다(순수 프리미티브). 새로 칠했으면 true, 범위 밖이거나 이미 칠한
# 칸이면 false. 가시 인스턴스는 [0,_count)로 압축돼 있어 slot=_count로 재할당 없이 성장한다.
func stamp_cell(cx: int, cz: int) -> bool:
	if cx < 0 or cx >= GridUtil.COLS or cz < 0 or cz >= GridUtil.ROWS:
		return false
	var idx := cz * GridUtil.COLS + cx
	if _visited[idx] == 1:
		return false
	_visited[idx] = 1
	var slot := _count
	_mm.set_instance_transform(slot, Transform3D(Basis(), GridUtil.cell_to_world(cx, cz, STAMP_Y)))
	_count += 1
	_mm.visible_instance_count = _count
	return true

func visited_count() -> int:
	return _count

func visible_count() -> int:
	return _mm.visible_instance_count if _mm != null else 0

func has_visited(cx: int, cz: int) -> bool:
	if cx < 0 or cx >= GridUtil.COLS or cz < 0 or cz >= GridUtil.ROWS:
		return false
	return _visited[cz * GridUtil.COLS + cx] == 1
