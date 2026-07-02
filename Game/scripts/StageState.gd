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
		if typeof(l) != TYPE_DICTIONARY or String(l.get("name", "")).is_empty():
			return []
		# JSON 숫자는 전부 float로 파싱된다 — 정수 의미 필드(동시 적 수, 파괴 다리의
		# 강 행 번호)는 int로 정규화해 LaneConfig.broken_bridge_rows.has(cz) 판정과
		# EnemySpawner 상한 비교를 안정시킨다.
		var lv := {
			"name": String(l["name"]),
			"spawn_interval": float(l.get("spawn_interval", GameConfig.DEFAULT_SPAWN_INTERVAL)),
			"max_enemies": int(l.get("max_enemies", GameConfig.DEFAULT_MAX_ENEMIES)),
			"strong_chance": float(l.get("strong_chance", GameConfig.DEFAULT_STRONG_CHANCE)),
			"enemy_speed_mul": float(l.get("enemy_speed_mul", GameConfig.DEFAULT_ENEMY_SPEED_MUL)),
		}
		var bridges: Array = []
		for b in l.get("broken_bridges", []):
			bridges.append(int(b))
		lv["broken_bridges"] = bridges
		out.append(lv)
	return out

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
