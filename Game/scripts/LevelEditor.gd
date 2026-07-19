extends CanvasLayer

# 인게임 레벨 에디터. tools/design-site/levels.html과 같은 levels.json 계약을
# 게임 안에서 직접 편집한다: 저장(user://levels_custom.json), Undo/Redo, 검증,
# 보드 미리보기, 즉시 플레이테스트.

const BoardPreviewScript := preload("res://scripts/LevelBoardPreview.gd")
const StageStateScript := preload("res://scripts/StageState.gd")  # static 헬퍼에서 autoload 대신 참조
const UNDO_LIMIT := 50

const RIVER_ROWS := [6, 7, 17, 18]
const PIN_MSG := "레벨 1은 테스트 계약으로 고정: spawn 3.0 / max 4 / broken [17,18]"
const PARAMS := {
	"spawn_interval": {"label": "스폰 간격(초)  ↓ 어려움", "ui": "spawn", "min": 0.3, "max": 5.0, "step": 0.05, "dec": 2, "harder": "low"},
	"max_enemies": {"label": "동시 적 상한", "ui": "max", "min": 1.0, "max": 20.0, "step": 1.0, "dec": 0, "harder": "high"},
	"strong_chance": {"label": "강적 비율", "ui": "strong", "min": 0.0, "max": 1.0, "step": 0.01, "dec": 2, "harder": "high"},
	"enemy_speed_mul": {"label": "적 속도 배수", "ui": "speed", "min": 0.5, "max": 3.0, "step": 0.05, "dec": 2, "harder": "high"},
}
const PRESSURE_MIN := 1.0 / 5.0
const PRESSURE_MAX := 20.0 / 0.3

var _data: Dictionary = {}
var _sel := 0
var _undo: Array[Dictionary] = []  # 엔트리 형식은 make_undo_entry() 참조
var _redo: Array[Dictionary] = []
var _rendering := false
var _drag_active := false          # 슬라이더 드래그 제스처 진행 중
var _drag_snapshot := ""           # 드래그 시작 시점 _data 스냅샷("" = 없음)
var _confirm_action := Callable()  # _confirm 다이얼로그 확인 시 실행할 동작

var _source_label: Label
var _status: Label
var _list_box: VBoxContainer
var _name_edit: LineEdit
var _sliders := {}
var _spins := {}
var _bridge_checks := {}
var _preview: Control
var _undo_btn: Button
var _redo_btn: Button
var _delete_btn: Button
var _up_btn: Button
var _down_btn: Button
var _save_btn: Button
var _play_btn: Button
var _confirm: ConfirmationDialog

func _ready() -> void:
	get_tree().paused = false
	AudioManager.play_bgm("lobby")
	# 플레이테스트 왕복이면 스태시된 초안을 이어서 편집한다(미저장 편집 유실 방지).
	var draft := StageState.take_editor_draft()
	if draft.is_empty():
		_data = StageState.editable_data()
	else:
		_data = draft["data"] as Dictionary
		_sel = clampi(int(draft.get("sel", 0)), 0, maxi(_levels().size() - 1, 0))
	# Android 뒤로가기를 앱 종료 대신 확인 다이얼로그로 라우팅한다(_notification 참조).
	get_tree().quit_on_go_back = false
	_build_ui()
	_render_all()

func _exit_tree() -> void:
	get_tree().quit_on_go_back = true

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_go_title()

func level_count() -> int:
	return _levels().size()

func _levels() -> Array:
	return _data.get("levels", [])

func _current() -> Dictionary:
	var levels := _levels()
	if levels.is_empty():
		return {}
	_sel = clampi(_sel, 0, levels.size() - 1)
	return levels[_sel]

func _build_ui() -> void:
	MenuUI.gradient_bg(self, Color(0.13, 0.22, 0.18), Color(0.32, 0.48, 0.34))
	MenuUI.heading(self, "레벨 에디터", 58)

	_source_label = MenuUI.label("", 30, Color(0.92, 0.96, 1.0, 0.9))
	_source_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_source_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_source_label.offset_top = 188
	_source_label.offset_bottom = 230
	add_child(_source_label)

	var left := _panel(Rect2(40, 250, 340, 1030), Color(0.12, 0.22, 0.16, 0.92))
	var left_v := VBoxContainer.new()
	left_v.add_theme_constant_override("separation", 12)
	left.add_child(left_v)
	var list_title := MenuUI.label("레벨 목록", 30, Color(1.0, 0.88, 0.48))
	left_v.add_child(list_title)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(280, 710)
	_list_box = VBoxContainer.new()
	_list_box.add_theme_constant_override("separation", 8)
	scroll.add_child(_list_box)
	left_v.add_child(scroll)
	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 8)
	left_v.add_child(row1)
	row1.add_child(_small_button("＋", _add_level))
	row1.add_child(_small_button("복제", _duplicate_level))
	_delete_btn = _small_button("삭제", _delete_level, Color(0.62, 0.25, 0.22))
	row1.add_child(_delete_btn)
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 8)
	left_v.add_child(row2)
	_up_btn = _small_button("↑", _move_up)
	_down_btn = _small_button("↓", _move_down)
	_undo_btn = _small_button("↩ Undo", _undo_action)
	_redo_btn = _small_button("↪ Redo", _redo_action)
	row2.add_child(_up_btn)
	row2.add_child(_down_btn)
	row2.add_child(_undo_btn)
	row2.add_child(_redo_btn)

	var form := _panel(Rect2(410, 250, 630, 690), Color(0.13, 0.24, 0.17, 0.94))
	var form_v := VBoxContainer.new()
	form_v.add_theme_constant_override("separation", 14)
	form.add_child(form_v)
	var form_title := MenuUI.label("선택 레벨", 30, Color(1.0, 0.88, 0.48))
	form_v.add_child(form_title)

	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "레벨 이름"
	_name_edit.add_theme_font_size_override("font_size", 28)
	_name_edit.text_changed.connect(func(t: String) -> void:
		if _rendering: return
		_push_undo()
		_current()["name"] = t
		_refresh_live())
	form_v.add_child(_labeled_control("이름", _name_edit))

	for key in PARAMS.keys():
		form_v.add_child(_param_row(key))

	var bridge_label := MenuUI.label("파괴된 다리 — 강 행 클릭", 24, Color(0.78, 0.84, 0.75))
	form_v.add_child(bridge_label)
	var bridges := HBoxContainer.new()
	bridges.add_theme_constant_override("separation", 8)
	form_v.add_child(bridges)
	for z in RIVER_ROWS:
		var cb := CheckBox.new()
		cb.text = "z%d" % z
		cb.add_theme_font_size_override("font_size", 24)
		cb.toggled.connect(func(on: bool, row: int = z) -> void:
			if _rendering: return
			_push_undo()
			_set_bridge(row, on)
			_render_all())
		_bridge_checks[z] = cb
		bridges.add_child(cb)

	_status = MenuUI.label("", 24, Color(0.92, 0.96, 1.0, 0.92))
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(560, 120)
	form_v.add_child(_status)

	var pv_panel := _panel(Rect2(410, 970, 630, 360), Color(0.11, 0.20, 0.16, 0.94))
	var pv_v := VBoxContainer.new()
	pv_v.add_theme_constant_override("separation", 8)
	pv_panel.add_child(pv_v)
	var pv_title := MenuUI.label("보드 미리보기", 28, Color(1.0, 0.88, 0.48))
	pv_v.add_child(pv_title)
	_preview = BoardPreviewScript.new()
	_preview.custom_minimum_size = Vector2(560, 280)
	pv_v.add_child(_preview)

	var action := _panel(Rect2(40, 1345, 1000, 405), Color(0.10, 0.18, 0.14, 0.94))
	var action_v := VBoxContainer.new()
	action_v.add_theme_constant_override("separation", 14)
	action.add_child(action_v)
	var info := MenuUI.label("저장하면 user://levels_custom.json을 다음 실행부터 사용합니다. 플레이테스트는 저장하지 않아도 현재 편집값을 바로 적용합니다.", 24, Color(0.78, 0.84, 0.75))
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	action_v.add_child(info)
	var ar1 := HBoxContainer.new()
	ar1.add_theme_constant_override("separation", 14)
	action_v.add_child(ar1)
	_save_btn = _big_button("💾 저장", _save_custom, MenuUI.AMBER)
	_play_btn = _big_button("▶ 선택 레벨 테스트", _playtest, MenuUI.GREEN)
	ar1.add_child(_save_btn)
	ar1.add_child(_play_btn)
	ar1.add_child(_big_button("JSON 복사", _copy_json, MenuUI.BLUE))
	var ar2 := HBoxContainer.new()
	ar2.add_theme_constant_override("separation", 14)
	action_v.add_child(ar2)
	ar2.add_child(_big_button("기본값 복원", _reset_builtin, Color(0.62, 0.25, 0.22)))
	ar2.add_child(_big_button("스테이지 선택", _go_stage_select, MenuUI.BLUE))
	ar2.add_child(_big_button("타이틀", _go_title, MenuUI.BLUE))

	# 파괴적 동작(기본값 복원)·미저장 이탈 공용 확인 다이얼로그.
	_confirm = ConfirmationDialog.new()
	_confirm.title = "확인"
	_confirm.cancel_button_text = "취소"
	_confirm.get_label().add_theme_font_size_override("font_size", 28)
	_confirm.get_ok_button().add_theme_font_size_override("font_size", 26)
	_confirm.get_cancel_button().add_theme_font_size_override("font_size", 26)
	_confirm.confirmed.connect(_on_confirm_accepted)
	add_child(_confirm)

func _panel(rect: Rect2, color: Color) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", MenuUI.box(color, 24, Color(1, 1, 1, 0.14), 2))
	p.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	p.offset_left = rect.position.x
	p.offset_top = rect.position.y
	p.offset_right = rect.position.x + rect.size.x
	p.offset_bottom = rect.position.y + rect.size.y
	add_child(p)
	return p

func _small_button(text: String, cb: Callable, color: Color = Color(0.25, 0.42, 0.29)) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 22)
	b.add_theme_stylebox_override("normal", MenuUI.box(color, 14))
	b.add_theme_stylebox_override("hover", MenuUI.box(color.lightened(0.12), 14, Color(1, 1, 1, 0.35), 2))
	b.add_theme_stylebox_override("pressed", MenuUI.box(color.darkened(0.12), 14))
	b.pressed.connect(cb)
	return b

func _big_button(text: String, cb: Callable, color: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 32)
	b.add_theme_color_override("font_color", Color(0.98, 0.98, 0.92))
	b.add_theme_stylebox_override("normal", MenuUI.box(color, 22))
	b.add_theme_stylebox_override("hover", MenuUI.box(color.lightened(0.12), 22, Color(1, 1, 1, 0.6), 3))
	b.add_theme_stylebox_override("pressed", MenuUI.box(color.darkened(0.15), 22))
	b.pressed.connect(cb)
	b.custom_minimum_size = Vector2(280, 76)
	return b

func _labeled_control(label: String, c: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var l := MenuUI.label(label, 24, Color(0.78, 0.84, 0.75))
	l.custom_minimum_size = Vector2(150, 44)
	row.add_child(l)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(c)
	return row

func _param_row(key: String) -> HBoxContainer:
	var spec: Dictionary = PARAMS[key]
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var l := MenuUI.label(String(spec["label"]), 22, Color(0.78, 0.84, 0.75))
	l.custom_minimum_size = Vector2(190, 46)
	row.add_child(l)
	var sl := HSlider.new()
	sl.min_value = float(spec["min"])
	sl.max_value = float(spec["max"])
	sl.step = float(spec["step"])
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# 드래그 1제스처 = undo 1엔트리: 시작 시점 스냅샷을 첫 변경 틱에서만 push한다.
	# (틱마다 push하면 풀 드래그 한 번에 50칸 히스토리가 전부 증발했다.)
	sl.drag_started.connect(func() -> void:
		_drag_active = true
		_drag_snapshot = JSON.stringify(_data))
	sl.drag_ended.connect(func(_value_changed: bool) -> void:
		_drag_active = false
		_drag_snapshot = "")
	sl.value_changed.connect(func(v: float, k: String = key) -> void:
		if _rendering: return
		_push_slider_undo()
		_set_param(k, v)
		_refresh_live())
	row.add_child(sl)
	_sliders[key] = sl
	var sp := SpinBox.new()
	sp.min_value = float(spec["min"])
	sp.max_value = float(spec["max"])
	sp.step = float(spec["step"])
	sp.custom_minimum_size = Vector2(108, 44)
	sp.add_theme_font_size_override("font_size", 22)
	sp.value_changed.connect(func(v: float, k: String = key) -> void:
		if _rendering: return
		_push_undo()
		_set_param(k, v)
		_refresh_live())
	row.add_child(sp)
	_spins[key] = sp
	return row

func _render_all() -> void:
	_rendering = true
	_render_list()
	_render_form()
	_render_status()
	_rendering = false
	_update_buttons()

func _refresh_live() -> void:
	_rendering = true
	_render_list()
	if _preview != null:
		_preview.call("set_level", _current())
	_render_status()
	_rendering = false
	_update_buttons()

func _render_list() -> void:
	for c in _list_box.get_children():
		c.queue_free()
	var levels := _levels()
	for i in range(levels.size()):
		var lv: Dictionary = levels[i]
		var b := _small_button("%02d  %s  · %d" % [i + 1, String(lv.get("name", "")), roundi(_difficulty(lv) * 100.0)], func(idx: int = i) -> void:
			_sel = idx
			_render_all())
		if i == _sel:
			b.add_theme_stylebox_override("normal", MenuUI.box(Color(0.42, 0.56, 0.30), 14, Color(1.0, 0.86, 0.35), 3))
		b.clip_text = true
		b.custom_minimum_size = Vector2(260, 52)
		_list_box.add_child(b)

func _render_form() -> void:
	var lv := _current()
	_name_edit.text = String(lv.get("name", ""))
	for key in PARAMS.keys():
		var v := float(lv.get(key, _default_for(key)))
		var sl: HSlider = _sliders[key]
		var sp: SpinBox = _spins[key]
		sl.value = clampf(v, sl.min_value, sl.max_value)
		sp.value = clampf(v, sp.min_value, sp.max_value)
		var pinned: bool = _sel == 0 and (key == "spawn_interval" or key == "max_enemies")
		sl.editable = not pinned
		sp.editable = not pinned
	var bridges: Array = lv.get("broken_bridges", [])
	for z in RIVER_ROWS:
		var cb: CheckBox = _bridge_checks[z]
		cb.button_pressed = bridges.has(z)
		cb.disabled = _sel == 0
	if _preview != null:
		_preview.call("set_level", lv)

func _render_status() -> void:
	_source_label.text = "데이터: %s · %d개 레벨" % [StageState.source_label(), _levels().size()]
	var errs := _validate_editor_data()
	var warns := _warnings()
	if errs.is_empty():
		_status.add_theme_color_override("font_color", Color(0.72, 0.95, 0.62))
		_status.text = "✓ 저장/플레이테스트 가능"
	else:
		_status.add_theme_color_override("font_color", Color(1.0, 0.58, 0.50))
		_status.text = "✕ " + "\n✕ ".join(errs.slice(0, 4))
	if not warns.is_empty():
		_status.text += "\n⚠ " + "\n⚠ ".join(warns.slice(0, 3))

func _update_buttons() -> void:
	if _undo_btn == null:
		return
	_undo_btn.disabled = _undo.is_empty()
	_redo_btn.disabled = _redo.is_empty()
	_delete_btn.disabled = _levels().size() <= 1 or _sel == 0
	_up_btn.disabled = _sel <= 1
	_down_btn.disabled = _sel == 0 or _sel >= _levels().size() - 1
	var has_err := not _validate_editor_data().is_empty()
	_save_btn.disabled = has_err
	_play_btn.disabled = has_err

# undo/redo 엔트리: {"data": _data의 JSON, "persist": null 또는 StageState.persist_snapshot()}.
# persist가 실린 엔트리는 복원 시 user:// 커스텀 파일 상태까지 함께 되돌린다 —
# 기본값 복원(파일 삭제)을 Undo가 실제로 복구하지 못하는 "가짜 Undo"를 금지한다.
static func make_undo_entry(data_json: String, persist_state: Variant = null) -> Dictionary:
	return {"data": data_json, "persist": persist_state}

# 되돌릴 엔트리가 영속 상태를 나르면 역방향 엔트리도 현재 영속 상태를 나른다
# (undo↔redo 대칭: 리셋을 undo한 뒤 redo하면 파일도 다시 지워진다).
static func inverse_undo_entry(entry: Dictionary, current_data_json: String, current_persist: Variant) -> Dictionary:
	return {"data": current_data_json, "persist": current_persist if entry.get("persist") != null else null}

# 슬라이더 값 변경 1틱의 undo 정책(순수 함수): 드래그 밖(클릭 점프·키보드)은 즉시
# push, 드래그 중 첫 틱은 드래그 시작 스냅샷을 push, 이후 틱은 push 없음 —
# 제스처당 undo 1엔트리로 코얼레싱해 50칸 히스토리 증발을 막는다.
static func slider_undo_action(drag_active: bool, snapshot_pending: bool) -> String:
	if not drag_active:
		return "push_now"
	return "push_snapshot" if snapshot_pending else "skip"

# 더티 판정용 정규화 JSON: parse_levels_array 정규화(int/float 왕복 차이·다리 정렬)를
# 거쳐 비교한다. 검증 불가 상태는 그 자체로 저장본과 다르므로 원문에 표식을 붙인다.
static func canonical_levels_json(levels: Array) -> String:
	var result: Dictionary = StageStateScript.parse_levels_array(levels)
	if String(result["error"]) != "":
		return "!invalid:" + JSON.stringify(levels)
	return JSON.stringify(result["levels"])

func _is_dirty() -> bool:
	return canonical_levels_json(_levels()) != canonical_levels_json(StageState.stages())

func _push_undo() -> void:
	if _rendering:
		return
	_push_entry(make_undo_entry(JSON.stringify(_data)))

func _push_entry(entry: Dictionary) -> void:
	_undo.append(entry)
	if _undo.size() > UNDO_LIMIT:
		_undo.pop_front()
	_redo.clear()

func _push_slider_undo() -> void:
	match slider_undo_action(_drag_active, _drag_snapshot != ""):
		"push_now":
			_push_undo()
		"push_snapshot":
			_push_entry(make_undo_entry(_drag_snapshot))
			_drag_snapshot = ""

func _undo_action() -> void:
	if _undo.is_empty():
		return
	var entry: Dictionary = _undo.pop_back()
	_redo.append(inverse_undo_entry(entry, JSON.stringify(_data), StageState.persist_snapshot()))
	_apply_history_entry(entry)

func _redo_action() -> void:
	if _redo.is_empty():
		return
	var entry: Dictionary = _redo.pop_back()
	_undo.append(inverse_undo_entry(entry, JSON.stringify(_data), StageState.persist_snapshot()))
	_apply_history_entry(entry)

func _apply_history_entry(entry: Dictionary) -> void:
	_data = JSON.parse_string(String(entry["data"]))
	var persist_err := ""
	var p: Variant = entry.get("persist")
	if p != null:
		persist_err = StageState.restore_persist_snapshot(p as Dictionary)
	_sel = clampi(_sel, 0, _levels().size() - 1)
	_render_all()
	if persist_err != "":
		_set_status_error("파일 복원 실패: " + persist_err)

# ── 확인 다이얼로그(파괴적 동작·미저장 이탈 공용) ──────────────────────────
func _ask_confirm(text: String, ok_text: String, action: Callable) -> void:
	_confirm.dialog_text = text
	_confirm.ok_button_text = ok_text
	_confirm_action = action
	_confirm.popup_centered()

func _on_confirm_accepted() -> void:
	var action := _confirm_action
	_confirm_action = Callable()
	if action.is_valid():
		action.call()

# 더티(미저장 편집)면 확인 후에만 나간다 — 한 번의 탭으로 무경고 폐기 금지.
func _confirm_leave_then(leave: Callable) -> void:
	if not _is_dirty():
		leave.call()
		return
	_ask_confirm("저장하지 않은 변경이 있습니다.\n나가면 편집 내용이 사라집니다.", "나가기", leave)

func _set_param(key: String, v: float) -> void:
	var spec: Dictionary = PARAMS[key]
	var value := clampf(v, float(spec["min"]), float(spec["max"]))
	value = _round_dec(value, int(spec["dec"]))
	if int(spec["dec"]) == 0:
		_current()[key] = int(value)
	else:
		_current()[key] = value
	_rendering = true
	(_sliders[key] as HSlider).value = value
	(_spins[key] as SpinBox).value = value
	_rendering = false

func _set_bridge(z: int, on: bool) -> void:
	var lv := _current()
	var arr: Array = lv.get("broken_bridges", []).duplicate()
	if on and not arr.has(z):
		arr.append(z)
	elif not on:
		arr.erase(z)
	arr.sort()
	lv["broken_bridges"] = arr

func _add_level() -> void:
	_push_undo()
	var base: Dictionary = _levels()[_levels().size() - 1].duplicate(true)
	base["name"] = "레벨 %d" % (_levels().size() + 1)
	_levels().append(base)
	_sel = _levels().size() - 1
	_render_all()

func _duplicate_level() -> void:
	_push_undo()
	var lv: Dictionary = _current().duplicate(true)
	lv["name"] = String(lv.get("name", "")) + " 복제"
	_levels().insert(_sel + 1, lv)
	_sel += 1
	_render_all()

func _delete_level() -> void:
	if _sel == 0 or _levels().size() <= 1:
		return
	_push_undo()
	_levels().remove_at(_sel)
	_sel = clampi(_sel, 0, _levels().size() - 1)
	_render_all()

func _move_up() -> void:
	if _sel <= 1:
		return
	_push_undo()
	var levels := _levels()
	var tmp = levels[_sel - 1]
	levels[_sel - 1] = levels[_sel]
	levels[_sel] = tmp
	_sel -= 1
	_render_all()

func _move_down() -> void:
	if _sel == 0 or _sel >= _levels().size() - 1:
		return
	_push_undo()
	var levels := _levels()
	var tmp = levels[_sel + 1]
	levels[_sel + 1] = levels[_sel]
	levels[_sel] = tmp
	_sel += 1
	_render_all()

func _save_custom() -> void:
	if not _can_apply("저장"):
		return
	var err := StageState.replace_levels(_levels().duplicate(true), true)
	if err != "":
		_set_status_error("저장 실패: " + err)
		return
	_data = StageState.editable_data()
	_undo.clear()
	_redo.clear()
	_set_status_ok("저장 완료: 다음 실행부터 커스텀 레벨 사용")
	_render_all()

func _playtest() -> void:
	if not _can_apply("플레이테스트"):
		return
	# 샌드박스 시작: 세션(레벨/선택/소스)과 세이브를 스냅샷 — Main을 떠나는 순간
	# StageState가 자동 복원하므로 초안이 세션·진행도(코인/해금/BEST)를 오염시키지 않는다.
	var err := StageState.begin_editor_playtest(_levels().duplicate(true), _sel)
	if err != "":
		_set_status_error("적용 실패: " + err)
		return
	# 초안 스태시: 플레이테스트에서 돌아와 에디터를 다시 열면 미저장 편집을 이어간다.
	StageState.stash_editor_draft(_data.duplicate(true), _sel)
	AudioManager.sfx("button")
	get_tree().change_scene_to_file("res://Main.tscn")

func _copy_json() -> void:
	DisplayServer.clipboard_set(JSON.stringify({"version": 1, "levels": _levels()}, "  ") + "\n")
	_set_status_ok("JSON을 클립보드에 복사했습니다")

# 파일 삭제를 동반하는 파괴적 동작 — 반드시 확인을 거치고, undo 엔트리에 영속
# 스냅샷을 실어 Undo가 user://levels_custom.json까지 실제로 복구하게 한다.
func _reset_builtin() -> void:
	var msg := "기본 levels.json으로 복원할까요?"
	if StageState.is_custom_active():
		msg += "\n저장된 커스텀 레벨 파일(user://levels_custom.json)이 삭제됩니다.\n↩ Undo가 파일까지 복구합니다."
	else:
		msg += "\n현재 편집 내용은 ↩ Undo로 되돌릴 수 있습니다."
	_ask_confirm(msg, "복원", _do_reset_builtin)

func _do_reset_builtin() -> void:
	_push_entry(make_undo_entry(JSON.stringify(_data), StageState.persist_snapshot()))
	StageState.clear_custom_levels()
	_data = StageState.editable_data()
	_sel = 0
	_set_status_ok("기본 levels.json으로 복원했습니다")
	_render_all()

func _go_stage_select() -> void:
	AudioManager.sfx("button")
	_confirm_leave_then(func() -> void:
		get_tree().change_scene_to_file("res://StageSelect.tscn"))

func _go_title() -> void:
	AudioManager.sfx("button")
	_confirm_leave_then(func() -> void:
		get_tree().change_scene_to_file("res://Title.tscn"))

func _can_apply(action: String) -> bool:
	var errs := _validate_editor_data()
	if errs.is_empty():
		return true
	_set_status_error("%s 차단: %s" % [action, errs[0]])
	return false

func _validate_editor_data() -> Array[String]:
	var result := StageState.parse_levels_array(_levels())
	var errs: Array[String] = []
	if String(result["error"]) != "":
		errs.append(String(result["error"]))
	if not _levels().is_empty():
		var lv: Dictionary = _levels()[0]
		var bb := _sorted_bridge_string(lv.get("broken_bridges", []))
		if not is_equal_approx(float(lv.get("spawn_interval", 0.0)), 3.0) or int(lv.get("max_enemies", 0)) != 4 or bb != "17,18":
			errs.append(PIN_MSG)
	return errs

func _warnings() -> Array[String]:
	var warns: Array[String] = []
	var levels := _levels()
	for i in range(maxi(levels.size() - 1, 0)):
		if _difficulty(levels[i + 1]) < _difficulty(levels[i]) - 0.02:
			warns.append("레벨 %d이 레벨 %d보다 쉬움(난이도 역전)" % [i + 2, i + 1])
	return warns

func _sorted_bridge_string(v: Variant) -> String:
	var arr: Array = []
	if typeof(v) == TYPE_ARRAY:
		for b in v:
			arr.append(int(b))
	arr.sort()
	var s: Array[String] = []
	for b in arr:
		s.append(str(b))
	return ",".join(s)

func _difficulty(lv: Dictionary) -> float:
	var pressure := maxf(0.0001, float(lv.get("max_enemies", GameConfig.DEFAULT_MAX_ENEMIES)) / maxf(0.0001, float(lv.get("spawn_interval", GameConfig.DEFAULT_SPAWN_INTERVAL))))
	var pn := clampf(log(pressure / PRESSURE_MIN) / log(PRESSURE_MAX / PRESSURE_MIN), 0.0, 1.0)
	return 0.4 * pn \
		+ 0.25 * _norm("strong_chance", float(lv.get("strong_chance", GameConfig.DEFAULT_STRONG_CHANCE))) \
		+ 0.25 * _norm("enemy_speed_mul", float(lv.get("enemy_speed_mul", GameConfig.DEFAULT_ENEMY_SPEED_MUL))) \
		+ 0.1 * float((lv.get("broken_bridges", []) as Array).size()) / 4.0

func _norm(key: String, value: float) -> float:
	var spec: Dictionary = PARAMS[key]
	var t := (value - float(spec["min"])) / (float(spec["max"]) - float(spec["min"]))
	t = clampf(t, 0.0, 1.0)
	return 1.0 - t if String(spec["harder"]) == "low" else t

func _default_for(key: String) -> float:
	match key:
		"spawn_interval": return GameConfig.DEFAULT_SPAWN_INTERVAL
		"max_enemies": return GameConfig.DEFAULT_MAX_ENEMIES
		"strong_chance": return GameConfig.DEFAULT_STRONG_CHANCE
		"enemy_speed_mul": return GameConfig.DEFAULT_ENEMY_SPEED_MUL
	return 0.0

func _round_dec(v: float, dec: int) -> float:
	var m := pow(10.0, float(dec))
	return roundf(v * m) / m

func _set_status_error(msg: String) -> void:
	_status.add_theme_color_override("font_color", Color(1.0, 0.58, 0.50))
	_status.text = "✕ " + msg

func _set_status_ok(msg: String) -> void:
	_status.add_theme_color_override("font_color", Color(0.72, 0.95, 0.62))
	_status.text = "✓ " + msg
