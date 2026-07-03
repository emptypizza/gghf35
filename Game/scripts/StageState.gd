extends Node

# 선택된 스테이지(레벨)와 난이도 파라미터를 보관하는 autoload.
# 레벨 데이터의 단일 진실은 res://levels/levels.json — 기획 사이트의 레벨 에디터
# (tools/design-site/levels.html)로 편집·생성한다. StageSelect가 current를 정하고
# Main으로 전환 → GameManager가 config()를 읽어 적용한다.
# JSON이 없거나 스키마가 깨지면 FALLBACK_STAGES(이전 하드코딩 3레벨)로 통째로 폴백해
# 셀프테스트/헤드리스 결정론과 하위 호환을 보장한다. 보드 레이아웃(LaneConfig)은
# 결정론 유지 — 레벨이 바꾸는 건 적 스폰 파라미터 + 파괴 다리(broken_bridges)뿐.

const LEVELS_PATH := "res://levels/levels.json"

# JSON 로드 실패 시의 폴백. 레벨 튜닝은 levels.json에서 한다(여긴 안전망일 뿐).
const FALLBACK_STAGES := [
	{
		"name": "평원의 길",
		"spawn_interval": 3.0,
		"max_enemies": 4,
		"strong_chance": 0.10,
		"enemy_speed_mul": 1.0,
		"broken_bridges": [17, 18],  # 두 번째 강 밴드의 다리 파괴 — 그 강은 통나무로만 건넌다.
	},
	{
		"name": "협곡 추격",
		"spawn_interval": 2.3,
		"max_enemies": 6,
		"strong_chance": 0.18,
		"enemy_speed_mul": 1.1,
	},
	{
		"name": "마룡의 행렬",
		"spawn_interval": 1.7,
		"max_enemies": 8,
		"strong_chance": 0.28,
		"enemy_speed_mul": 1.2,
	},
]

var current := 0
var _levels: Array = []  # levels.json 로드 결과(검증·정규화 완료). 비면 폴백 사용.

func _ready() -> void:
	_levels = _load_levels()

# levels.json을 파싱·검증한다. 스키마가 조금이라도 불량이면 [] 반환 → 전체 폴백
# (일부만 적용된 어중간한 레벨 목록을 만들지 않는다).
func _load_levels() -> Array:
	if not FileAccess.file_exists(LEVELS_PATH):
		return []
	var f := FileAccess.open(LEVELS_PATH, FileAccess.READ)
	if f == null:
		return []
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return []
	var raw = parsed.get("levels")
	if typeof(raw) != TYPE_ARRAY or raw.is_empty():
		return []
	var out := []
	for l in raw:
		# 계약 검증은 단일 검증자 validate_level로. 이전엔 구조 불량(비-dict/빈 이름)만
		# 폴백했지만, 검증 단일화로 범위 위반(스폰 간격 0 이하, 잔디 행 다리 등)도
		# 전체 폴백을 트리거한다 — 의도된 런타임 동작 확장(all-or-nothing 유지).
		if validate_level(l) != "":
			return []
		out.append(normalized_level(l))
	return out

# 숫자 필드 읽기: 키 없음 → 게임 디폴트(유효), 숫자 아님 → null(계약 위반 표시).
static func _num_field(l: Dictionary, key: String, def: float) -> Variant:
	if not l.has(key):
		return def
	var v = l[key]
	if v is float or v is int:
		return float(v)
	return null

# 레벨 1개의 게임 계약 검증 — 정규화 "전"의 raw 파싱 dict를 검사한다(정규화 후
# dict를 넣어도 같은 결과). 빈 문자열 = 유효, 아니면 한국어 사유. 누락 키는 게임이
# GameConfig 디폴트로 채우므로 유효로 본다. JSON 숫자는 전부 float로 도착함에 유의.
# = levels.html validate() ERROR 규칙과 동일하게 유지
static func validate_level(l: Variant) -> String:
	if typeof(l) != TYPE_DICTIONARY:
		return "레벨이 객체(Dictionary)가 아닙니다"
	if typeof(l.get("name")) != TYPE_STRING or String(l["name"]).strip_edges().is_empty():
		return "이름은 비어 있지 않은 문자열이어야 합니다"
	var si = _num_field(l, "spawn_interval", GameConfig.DEFAULT_SPAWN_INTERVAL)
	if si == null or float(si) <= 0.0:
		return "spawn_interval은 0보다 큰 숫자여야 합니다"
	var me = _num_field(l, "max_enemies", float(GameConfig.DEFAULT_MAX_ENEMIES))
	if me == null or int(me) < 1:
		return "max_enemies는 1 이상의 숫자여야 합니다"
	var sc = _num_field(l, "strong_chance", GameConfig.DEFAULT_STRONG_CHANCE)
	if sc == null or float(sc) < 0.0 or float(sc) > 1.0:
		return "strong_chance는 0~1 범위 숫자여야 합니다"
	var sp = _num_field(l, "enemy_speed_mul", GameConfig.DEFAULT_ENEMY_SPEED_MUL)
	if sp == null or float(sp) <= 0.0:
		return "enemy_speed_mul은 0보다 큰 숫자여야 합니다"
	var bb = l.get("broken_bridges", [])
	if typeof(bb) != TYPE_ARRAY:
		return "broken_bridges가 배열이 아닙니다"
	for b in bb:
		if not (b is float or b is int) or not LaneConfig.is_water(int(b)):
			return "broken_bridges %s은(는) 강 행이 아닙니다" % str(b)
	return ""

# raw 레벨 dict를 게임이 쓰는 형태로 정규화한다(validate_level 통과 전제).
# JSON 숫자는 전부 float로 파싱된다 — 정수 의미 필드(동시 적 수, 파괴 다리의
# 강 행 번호)는 int로 정규화해 LaneConfig.broken_bridge_rows.has(cz) 판정과
# EnemySpawner 상한 비교를 안정시킨다. 알려진 6키 외 미지 키는 그대로 통과시켜
# 스키마 전방 호환(신규 필드가 로드-저장 왕복에서 소실되지 않게)을 보장한다.
static func normalized_level(l: Dictionary) -> Dictionary:
	var lv := {
		"name": String(l.get("name", "")),
		"spawn_interval": float(l.get("spawn_interval", GameConfig.DEFAULT_SPAWN_INTERVAL)),
		"max_enemies": int(l.get("max_enemies", GameConfig.DEFAULT_MAX_ENEMIES)),
		"strong_chance": float(l.get("strong_chance", GameConfig.DEFAULT_STRONG_CHANCE)),
		"enemy_speed_mul": float(l.get("enemy_speed_mul", GameConfig.DEFAULT_ENEMY_SPEED_MUL)),
	}
	var bridges: Array = []
	for b in l.get("broken_bridges", []):
		bridges.append(int(b))
	lv["broken_bridges"] = bridges
	for k in l.keys():
		if not lv.has(k):
			lv[k] = l[k]
	return lv

# 현재 유효한 레벨 목록(JSON 성공 시 그것, 아니면 폴백). 테스트/디버그에서도 쓴다.
func stages() -> Array:
	return _levels if not _levels.is_empty() else FALLBACK_STAGES

func count() -> int:
	return stages().size()

func select(index: int) -> void:
	current = clampi(index, 0, count() - 1)

func config() -> Dictionary:
	return stages()[clampi(current, 0, count() - 1)]

func stage_name(index: int) -> String:
	return String(stages()[clampi(index, 0, count() - 1)]["name"])
