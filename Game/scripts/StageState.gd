extends Node

# 선택된 스테이지(레벨)와 난이도 파라미터를 보관하는 autoload.
# 레벨 데이터의 단일 진실은 res://levels/levels.json — 기획 사이트의 레벨 에디터
# (tools/design-site/levels.html)와 인게임 레벨 에디터(LevelEditor.tscn)로 편집·생성한다.
# StageSelect가 current를 정하고 Main으로 전환 → GameManager가 config()를 읽어 적용한다.
# JSON이 없거나 스키마가 깨지면 FALLBACK_STAGES(이전 하드코딩 3레벨)로 통째로 폴백해
# 셀프테스트/헤드리스 결정론과 하위 호환을 보장한다. 보드 레이아웃(LaneConfig)은
# 결정론 유지 — 레벨이 바꾸는 건 적 스폰 파라미터 + 파괴 다리(broken_bridges)뿐.

const LEVELS_PATH := "res://levels/levels.json"
const CUSTOM_LEVELS_PATH := "user://levels_custom.json"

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
var _levels: Array = []  # levels.json 또는 인게임 에디터 커스텀 로드 결과(검증·정규화 완료). 비면 폴백 사용.
var _custom_active := false
var _source_path := ""

func _ready() -> void:
	reload_levels()

func reload_levels() -> void:
	_levels = _load_levels()
	current = clampi(current, 0, count() - 1)

# user:// 영속 경로(커스텀 레벨 파일) 사용 가능 여부. 헤드리스 셀프테스트는 읽기뿐
# 아니라 쓰기·삭제에서도 user:// 에디터 파일을 절대 건드리지 않는다 — 테스트가
# 개발자의 실제 커스텀 파일을 오염시키거나 그 존재에 의존하지 않게, 읽기 가드와
# 동일한 기준을 모든 영속 경로에 적용한다.
func _persist_allowed() -> bool:
	return DisplayServer.get_name() != "headless"

# levels.json을 파싱·검증한다. 스키마가 조금이라도 불량이면 [] 반환 → 전체 폴백
# (일부만 적용된 어중간한 레벨 목록을 만들지 않는다).
func _load_levels() -> Array:
	_custom_active = false
	_source_path = "fallback"
	# 인게임 에디터 저장본은 플레이어 빌드에서만 자동 채택한다. 헤드리스 셀프테스트는
	# 사용자 user:// 상태에 오염되지 않아야 하므로 res:// 정본만 본다.
	if _persist_allowed() and FileAccess.file_exists(CUSTOM_LEVELS_PATH):
		var custom := _load_levels_from_path(CUSTOM_LEVELS_PATH)
		if not custom.is_empty():
			_custom_active = true
			_source_path = CUSTOM_LEVELS_PATH
			return custom
	var builtin := _load_levels_from_path(LEVELS_PATH)
	if not builtin.is_empty():
		_source_path = LEVELS_PATH
	return builtin

func _load_levels_from_path(path: String) -> Array:
	if not FileAccess.file_exists(path):
		return []
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return []
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	var result := parse_levels_document(parsed)
	return result["levels"] if String(result["error"]).is_empty() else []

static func parse_levels_document(parsed: Variant) -> Dictionary:
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"levels": [], "error": "루트가 객체(Dictionary)가 아닙니다"}
	return parse_levels_array(parsed.get("levels"))

static func parse_levels_array(raw: Variant) -> Dictionary:
	if typeof(raw) != TYPE_ARRAY or raw.is_empty():
		return {"levels": [], "error": "levels 배열이 비어 있습니다"}
	var out := []
	for i in range(raw.size()):
		var l = raw[i]
		var err := validate_level(l)
		if err != "":
			return {"levels": [], "error": "레벨 %d: %s" % [i + 1, err]}
		out.append(normalized_level(l))
	return {"levels": out, "error": ""}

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
	bridges.sort()
	lv["broken_bridges"] = bridges
	for k in l.keys():
		if not lv.has(k):
			lv[k] = l[k]
	return lv

# 현재 유효한 레벨 목록(JSON 성공 시 그것, 아니면 폴백). 테스트/디버그에서도 쓴다.
func stages() -> Array:
	return _levels if not _levels.is_empty() else FALLBACK_STAGES

func editable_data() -> Dictionary:
	return {"version": 1, "levels": stages().duplicate(true)}

func replace_levels(raw_levels: Array, persist: bool = false) -> String:
	var result := parse_levels_array(raw_levels)
	var err := String(result["error"])
	if err != "":
		return err
	_levels = (result["levels"] as Array).duplicate(true)
	current = clampi(current, 0, count() - 1)
	if persist and _persist_allowed():
		var save_err := _write_custom_levels(_levels)
		if save_err != "":
			return save_err
		_custom_active = true
		_source_path = CUSTOM_LEVELS_PATH
	elif persist:
		# 헤드리스: 파일을 쓰지 않았으므로 커스텀 활성으로 표시하지도 않는다.
		# (표시하면 같은 프로세스의 reload_levels()와 모순되는 상태 쌍이 된다.)
		_custom_active = false
		_source_path = "runtime://headless-nopersist"
	else:
		_custom_active = false
		_source_path = "runtime://level-editor-preview"
	return ""

func _write_custom_levels(levels: Array) -> String:
	var f := FileAccess.open(CUSTOM_LEVELS_PATH, FileAccess.WRITE)
	if f == null:
		return "커스텀 레벨 저장 파일을 열 수 없습니다: %s" % CUSTOM_LEVELS_PATH
	f.store_string(JSON.stringify({"version": 1, "levels": levels}, "  ") + "\n")
	f.close()
	return ""

func clear_custom_levels() -> void:
	if _persist_allowed():
		var da := DirAccess.open(CUSTOM_LEVELS_PATH.get_base_dir())
		if da != null and da.file_exists(CUSTOM_LEVELS_PATH.get_file()):
			da.remove(CUSTOM_LEVELS_PATH.get_file())
	reload_levels()

# ── 에디터 영속 스냅샷: undo가 커스텀 파일 상태까지 되돌릴 수 있게 한다 ────
# 파괴적 작업(기본값 복원 = 파일 삭제) 직전에 persist_snapshot()을 캡처해 에디터
# undo 엔트리에 싣고, undo/redo 시 restore_persist_snapshot()으로 in-memory 레벨과
# user://levels_custom.json을 함께 복원한다. Undo 버튼이 파일 삭제를 되돌리지 못하는
# "가짜 Undo"(조용한 데이터 유실)를 막는 장치다.
func persist_snapshot() -> Dictionary:
	return {"active": _custom_active, "levels": stages().duplicate(true)}

func restore_persist_snapshot(snap: Dictionary) -> String:
	if bool(snap.get("active", false)):
		return replace_levels((snap.get("levels", []) as Array).duplicate(true), true)
	clear_custom_levels()
	return ""

# ── 에디터 플레이테스트 샌드박스 ─────────────────────────────────────────
# 플레이테스트는 세션도 세이브도 오염시키면 안 된다: 시작 시 레벨/선택/소스와
# SaveManager 상태를 스냅샷하고, root에 Main/LevelEditor 외 씬이 진입하는 순간
# (그 씬의 _ready 전) 자동 복원한다. 플레이 중 커밋된 해금/코인/BEST까지 시작
# 시점으로 되돌려, 미저장 초안 플레이가 진행도를 쓰거나 스테이지 잠금을 우회하지
# 못한다. 한계: 모바일 강제 킬처럼 종료 알림 없이 죽는 경우의 커밋은 복원 불가.
var _playtest_backup: Dictionary = {}
var _editor_draft: Dictionary = {}  # 플레이테스트 왕복 간 에디터 초안 보존(미저장 편집 유실 방지)

func begin_editor_playtest(raw_levels: Array, index: int) -> String:
	end_editor_playtest()  # 방어: 중첩 시작이면 이전 스냅샷부터 복원
	var backup := {
		"levels": _levels.duplicate(true),
		"current": current,
		"custom_active": _custom_active,
		"source_path": _source_path,
		# SaveManager에는 상태 export/import API가 없어 _data를 직접 스냅샷한다
		# (LogicTests의 세이브 원복과 같은 패턴). API가 생기면 그쪽으로 교체할 것.
		"save_data": (SaveManager._data as Dictionary).duplicate(true),
	}
	var err := replace_levels(raw_levels, false)
	if err != "":
		return err
	_playtest_backup = backup
	select(index)
	if not get_tree().node_added.is_connected(_on_playtest_scene_gate):
		get_tree().node_added.connect(_on_playtest_scene_gate)
	return ""

func is_editor_playtest() -> bool:
	return not _playtest_backup.is_empty()

func end_editor_playtest() -> void:
	if _playtest_backup.is_empty():
		return
	var backup := _playtest_backup
	_playtest_backup = {}
	if get_tree().node_added.is_connected(_on_playtest_scene_gate):
		get_tree().node_added.disconnect(_on_playtest_scene_gate)
	_levels = (backup["levels"] as Array)
	_custom_active = bool(backup["custom_active"])
	_source_path = String(backup["source_path"])
	current = clampi(int(backup["current"]), 0, count() - 1)
	var save_snap: Dictionary = backup["save_data"]
	if JSON.stringify(SaveManager._data) != JSON.stringify(save_snap):
		SaveManager._data = save_snap.duplicate(true)
		SaveManager.save()

# 플레이테스트 이탈 감지: root에 Main/LevelEditor 외 씬 루트가 들어오면 그 씬의
# _ready가 돌기 전에 복원한다(StageSelect 카드가 초안 레벨 수로 그려지는 것 방지).
func _on_playtest_scene_gate(node: Node) -> void:
	if _playtest_backup.is_empty():
		return
	if node.get_parent() != get_tree().root:
		return
	var p := node.scene_file_path
	if p.is_empty() or p == "res://Main.tscn" or p == "res://LevelEditor.tscn":
		return
	end_editor_playtest()

func _notification(what: int) -> void:
	# 데스크톱 창 닫기 등 정상 종료 경로에서도 세이브 복원을 보장한다.
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		end_editor_playtest()

# ── 에디터 초안 스태시: 플레이테스트 왕복에서 미저장 편집을 보존 ──────────
# LevelEditor가 플레이테스트 직전에 초안을 맡기고, 다음에 에디터가 열릴 때 1회
# 회수한다(take는 pop — 일반 진입은 영향 없음).
func stash_editor_draft(data: Dictionary, sel: int) -> void:
	_editor_draft = {"data": data, "sel": sel}

func take_editor_draft() -> Dictionary:
	var d := _editor_draft
	_editor_draft = {}
	return d

func is_custom_active() -> bool:
	return _custom_active

func source_label() -> String:
	if _custom_active:
		return "커스텀 저장본"
	if _source_path == LEVELS_PATH:
		return "기본 levels.json"
	if _source_path.begins_with("runtime://"):
		return "런타임 미리보기"
	return "폴백 3레벨"

func count() -> int:
	return stages().size()

func select(index: int) -> void:
	current = clampi(index, 0, count() - 1)

func config() -> Dictionary:
	return stages()[clampi(current, 0, count() - 1)]

func stage_name(index: int) -> String:
	return String(stages()[clampi(index, 0, count() - 1)]["name"])
