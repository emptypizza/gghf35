extends Node

# 영속 저장 허브 (autoload). user://save.json에 진행 상태를 보관한다.
# BEST 스코어·누적 코인·영웅 레벨·활성 영웅·해금 스테이지·사운드 설정.
# 헤드리스/CI에서도 user://는 쓰기 가능하므로 안전하다.

const SAVE_PATH := "user://save.json"
const SAVE_TMP_PATH := "user://save.json.tmp"   # 원자적 쓰기용 임시 경로
const VERSION := 1

# 라운드 중 add_coins()가 디스크에 안 쓰고 메모리에 배치할 때 켜진다.
# 앱 백그라운드/종료 알림에서 dirty일 때만 flush(중복 쓰기·재진입 방지).
var _dirty := false

# 기본값 — 첫 실행/파손 시 이 형태로 시작한다.
var _data := {
	"version": VERSION,
	"best_score": 0,
	"total_coins": 0,
	"active_hero": 0,
	"hero_levels": {"ravi": 1, "sohee": 1, "aron": 1},
	"unlocked_stage": 0,   # 해금된 최고 스테이지 인덱스(0 = 첫 판만)
	"audio": {"muted": false, "bgm_db": -6.0, "sfx_db": -2.0},
	"auto_move": false,    # HUD 토글로 켜는 반자동 이동(기본 수동 = 1제스처 1hop)
	"first_run_done": false,  # 첫 실행 온보딩 힌트(스테이지1 최초 진입)를 이미 보여줬는지
}

func _ready() -> void:
	_load()

# ── 영속 I/O ───────────────────────────────────────────────────
func _load() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var text := f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	# 값별 타입 검증 병합 — 유효 JSON이라도 타입이 오염된 값(예: hero_levels:5,
	# audio:"x")은 디폴트로 폐기하고, 누락 키는 자동 보강한다(스키마 진화 대비).
	_data = merged_with_defaults(_data, parsed)

func save() -> void:
	# 원자적 쓰기: 임시 파일에 먼저 쓰고 rename으로 교체한다.
	# 쓰기 도중 프로세스가 죽어도(안드로이드 앱 킬 등) 기존 save.json은 온전히 남는다.
	var payload := JSON.stringify(_data, "\t")
	var tmp := FileAccess.open(SAVE_TMP_PATH, FileAccess.WRITE)
	if tmp == null:
		return   # 임시 파일조차 못 열면 이번 쓰기 포기 — dirty 유지, 다음 커밋에서 재시도.
	tmp.store_string(payload)
	tmp.close()
	if DirAccess.rename_absolute(SAVE_TMP_PATH, SAVE_PATH) == OK:
		_dirty = false
		return
	# 폴백: 일부 FS/플랫폼은 대상이 이미 존재하면 rename을 거부한다(POSIX rename은
	# 원자적 덮어쓰기라 정상 경로에선 여기 안 옴). 원자성은 잃지만 완전 유실보다 낫다 —
	# 남은 임시 파일을 지우고 실경로로 직접 쓴다.
	DirAccess.remove_absolute(SAVE_TMP_PATH)
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(payload)
	f.close()
	_dirty = false

# 디폴트 위에 저장값을 값별 타입 검증하며 병합한다(순수 함수, 파일 I/O 없음).
# 각 키: 저장값 타입이 디폴트 타입과 호환일 때만 채택, 아니면 디폴트 유지.
#  - int/float는 상호 허용(JSON 숫자는 float로 도착) — 디폴트 타입으로 정규화.
#  - 중첩 dict는 재귀 병합(디폴트에 있는 키만, 키별 타입 검증).
#  - 그 외(bool/String 등)는 타입이 정확히 같을 때만 채택.
# 디폴트에 없는 저장 키는 폐기한다(탑레벨 기존 동작과 동일; 중첩도 방어적으로 동일 적용).
static func merged_with_defaults(defaults: Dictionary, parsed: Dictionary) -> Dictionary:
	var out := defaults.duplicate(true)
	for k in defaults.keys():
		if not parsed.has(k):
			continue   # 누락 키 → 디폴트 유지.
		var dv = defaults[k]
		var pv = parsed[k]
		if dv is Dictionary:
			# 중첩 dict는 저장값도 dict일 때만 재귀 병합, 아니면 디폴트 dict 통째 유지.
			if pv is Dictionary:
				out[k] = merged_with_defaults(dv, pv)
		else:
			out[k] = _merge_scalar(dv, pv)
	return out

# 스칼라 값 병합 헬퍼 — 타입 호환이면 정규화한 저장값, 아니면 디폴트를 돌려준다.
static func _merge_scalar(dv, pv):
	var dt := typeof(dv)
	var pt := typeof(pv)
	if dt == TYPE_INT:
		if pt == TYPE_INT or pt == TYPE_FLOAT:
			return int(pv)
		return dv
	if dt == TYPE_FLOAT:
		if pt == TYPE_INT or pt == TYPE_FLOAT:
			return float(pv)
		return dv
	# bool/String/Array 등은 정확히 같은 타입만 허용(bool은 숫자와 섞이지 않음).
	if pt == dt:
		return pv
	return dv

# ── 스코어 / 코인 ──────────────────────────────────────────────
func get_best() -> int:
	return int(_data["best_score"])

func report_score(score: int) -> bool:
	# 신기록이면 갱신·저장하고 true.
	if score > int(_data["best_score"]):
		_data["best_score"] = score
		save()
		return true
	return false

func get_total_coins() -> int:
	return int(_data["total_coins"])

func add_coins(n: int) -> void:
	_data["total_coins"] = int(_data["total_coins"]) + n
	_dirty = true   # 배치된 미저장 변경 — 라운드 종료(commit)나 앱 종료 훅에서 flush.
	# 코인은 빈번하므로 즉시 디스크 쓰기는 하지 않고, 라운드 종료(commit)에서 저장.

func commit() -> void:
	save()

# 앱 라이프사이클 훅: 안드로이드 백그라운드 진입/창 닫기 요청 시 배치된 코인을 flush.
# dirty일 때만 써서 재진입·불필요한 쓰기를 막는다(save() 자체가 dirty를 내린다).
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		if _dirty:
			commit()

# ── 영웅 ───────────────────────────────────────────────────────
# "active_hero" is a read-only legacy field kept for old saves — nothing writes it since the hero-select UI was removed.
func get_active_hero() -> int:
	return int(_data["active_hero"])

func get_hero_level(id: String) -> int:
	return int(_data["hero_levels"].get(id, 1))

func set_hero_level(id: String, lv: int) -> void:
	_data["hero_levels"][id] = lv
	save()

# ── 스테이지 해금 ──────────────────────────────────────────────
func get_unlocked_stage() -> int:
	return int(_data["unlocked_stage"])

func mark_stage_cleared(index: int) -> void:
	# 다음 스테이지를 해금(최고치만 갱신).
	var next: int = index + 1
	if next > int(_data["unlocked_stage"]):
		_data["unlocked_stage"] = next
		save()

# ── 이동 설정 ──────────────────────────────────────────────────
# Semi-auto move toggle (HUD button). Persisted so the choice survives restarts;
# GameManager copies it into GameConfig.auto_move_enabled when the game scene boots.
func get_auto_move() -> bool:
	return bool(_data["auto_move"])

func set_auto_move(enabled: bool) -> void:
	_data["auto_move"] = enabled
	save()

# ── 첫 실행 온보딩 ─────────────────────────────────────────────
# First-run onboarding hint gate: set once when the hint is first shown so it never
# reappears. GameManager checks it before showing the stage-1 swipe/goal overlay.
func is_first_run_done() -> bool:
	return bool(_data["first_run_done"])

func mark_first_run_done() -> void:
	if bool(_data["first_run_done"]):
		return  # already flagged — skip the redundant disk write
	_data["first_run_done"] = true
	save()

# ── 사운드 설정 ────────────────────────────────────────────────
func get_audio_settings() -> Dictionary:
	return _data["audio"].duplicate()

func set_audio_settings(s: Dictionary) -> void:
	for k in s:
		_data["audio"][k] = s[k]
	save()
