class_name LaneConfig

# 행(z)마다 레인 타입을 결정하는 결정론적 설정.
# 헤드리스 셀프테스트/리플레이 안정성을 위해 RNG를 쓰지 않고 고정 밴드로 배치한다.
# z=0 시작(보드 하단), z=ROWS-1 포탈(상단). mokup1.png의 "잔디 + 강 밴드 + 길" 구성을 모사.

enum LaneType { GRASS, RIVER, PATH }

# [start, end] inclusive. 강 2개 밴드(가운데 가로지르는 파란 강), 흙길 2개 밴드.
const RIVER_BANDS := [Vector2i(6, 7), Vector2i(17, 18)]
const PATH_BANDS := [Vector2i(12, 12), Vector2i(24, 24)]

# 다리(마차/플레이어가 강을 건너는 통나무 다리) = 보드 중앙 ±BRIDGE_HALF 칸.
const BRIDGE_HALF := 1

# 스테이지별로 파괴된 다리의 강 행 목록 — GameManager._apply_stage_config가 StageState
# 설정(broken_bridges)에서 주입한다. 기본 [] = 모든 강에 다리 있음(셀프테스트/기존 동작 불변).
# 파괴된 강 행은 중앙 칸도 익사 칸이 되고(통나무로만 횡단), 지상 적은 건너지 못한다.
static var broken_bridge_rows: Array = []

static func _in_band(cz: int, bands: Array) -> bool:
	for b in bands:
		if cz >= b.x and cz <= b.y:
			return true
	return false

static func lane_type(cz: int) -> int:
	# 시작/포탈 안전지대는 항상 잔디.
	if cz <= 2 or cz >= GridUtil.ROWS - 2:
		return LaneType.GRASS
	if _in_band(cz, RIVER_BANDS):
		return LaneType.RIVER
	if _in_band(cz, PATH_BANDS):
		return LaneType.PATH
	return LaneType.GRASS

static func is_water(cz: int) -> bool:
	return lane_type(cz) == LaneType.RIVER

static func bridge_center() -> int:
	return GridUtil.COLS / 2

static func is_bridge_col(cx: int) -> bool:
	return absi(cx - bridge_center()) <= BRIDGE_HALF

# 이 강 행에 다리가 남아 있는가(파괴 안 됨). 물이 아닌 행에서는 의미 없음(true).
static func has_bridge(cz: int) -> bool:
	return not broken_bridge_rows.has(cz)

# 플레이어가 익사하는 셀: 강 레인이면서 (온전한 다리의) 다리 칸이 아닌 곳.
static func is_drown_cell(cx: int, cz: int) -> bool:
	return is_water(cz) and not (is_bridge_col(cx) and has_bridge(cz))

# 강 레인의 통나무 드리프트 방향(+1/-1): z 짝/홀로 좌우 교차.
static func river_dir(cz: int) -> int:
	return 1 if (cz % 2 == 0) else -1

# 강 레인의 통나무 속도(u/s): 레인마다 살짝 다르게.
static func river_speed(cz: int) -> float:
	return 1.0 + float(cz % 3) * 0.35

# z0에서 z1로 가는 길에(현재 행 z0 제외) 강 행이 끼어 있는가.
static func river_between(z0: int, z1: int) -> bool:
	var lo := mini(z0, z1)
	var hi := maxi(z0, z1)
	for z in range(lo, hi + 1):
		if z != z0 and is_water(z):
			return true
	return false

# 지상 적의 한 칸 스텝. 성배로 가는 길을 강이 막으면 다리 칸(중앙 ±BRIDGE_HALF)으로
# 우회해서 건넌다. 건널 강의 다리가 파괴돼 있으면(broken_bridge_rows) 물에 진입하지 않고
# 물가에서 수평으로만 움직인다. 비행 적(bat)은 이 함수를 거치지 않고 물 위를 직진한다.
static func ground_step(from: Vector2i, target: Vector2i) -> Vector2i:
	var step := GridUtil.step_toward(from, target)
	if step == Vector2i.ZERO:
		return step
	# 지금 물 위(다리)거나, 앞에 강이 있으면 다리로 건넌다.
	if is_water(from.y) or river_between(from.y, target.y):
		# 경로상 첫 강 행의 다리가 파괴됐으면: 진입하지 않고 물가에서 수평 배회/대기.
		if not is_water(from.y):
			var fw := _first_water_row(from.y, target.y)
			if fw != -1 and not has_bridge(fw):
				return Vector2i(signi(target.x - from.x), 0)
		if not is_bridge_col(from.x):
			return Vector2i(signi(bridge_center() - from.x), 0)  # 다리 열로 수평 우회
		var zdir := signi(target.y - from.y)
		if zdir == 0:
			return step  # 같은 행의 다리 위 — 다리 칸(8..10) 안에서 수평 이동은 안전
		return Vector2i(0, zdir)  # 다리 위에서 강을 가로지른다
	return step

# z0→z1 경로(출발 행 제외)에서 처음 만나는 강 행. 없으면 -1.
static func _first_water_row(z0: int, z1: int) -> int:
	var zdir := signi(z1 - z0)
	if zdir == 0:
		return -1
	var z := z0 + zdir
	while z != z1 + zdir:
		if is_water(z):
			return z
		z += zdir
	return -1
