class_name Hud
extends CanvasLayer

# 상단 점수 HUD만 남긴 최소 인게임 HUD.
# 하단 카드, 편집 패널, 드래그 힌트, 결과 패널, 전체 프레임 장식은 생성하지 않는다.

signal hop_requested(dir: Vector2i)
signal retry_pressed
signal menu_pressed
signal hero_selected(index: int)
signal hero_summon_toggled(index: int)

var _hp_bar: ProgressBar
var _score_label: Label
var _best_label: Label
var _coin_label: Label
var _pause_btn: Button
var _gesture := HudGestureInput.new()
var _paused := false
var _summoned: Dictionary = {}
var _last_result_summary := ""

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_gesture.direction_resolved.connect(_on_gesture_direction)
	_build_top_bar()

func _panel_style(bg: Color, radius: int, border_col: Color = Color(0, 0, 0, 0), border_w: int = 0) -> StyleBoxFlat:
	return HudTheme.panel_style(bg, radius, border_col, border_w)

func _label(text: String, size: int, color: Color) -> Label:
	return HudTheme.label(text, size, color)

func _flat_button(text: String, size: int, color: Color = Color.WHITE) -> Button:
	var b := Button.new()
	b.text = text
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", color)
	b.add_theme_color_override("font_hover_color", color.lightened(0.15))
	b.add_theme_color_override("font_pressed_color", color.darkened(0.12))
	var empty := StyleBoxEmpty.new()
	b.add_theme_stylebox_override("normal", empty)
	b.add_theme_stylebox_override("hover", empty)
	b.add_theme_stylebox_override("pressed", empty)
	b.add_theme_stylebox_override("disabled", empty)
	return b

func _coin_icon(pos: Vector2, r: float) -> Node2D:
	return HudTheme.coin_icon(pos, r)

func _build_top_bar() -> void:
	var safe := GameConfig.safe_margins()
	var left_margin := float(safe["left"])
	var right_margin := float(safe["right"])
	var top_margin := float(safe["top"])

	var left := Control.new()
	left.position = Vector2(left_margin, top_margin)
	left.custom_minimum_size = Vector2(440, 150)
	left.size = Vector2(440, 150)
	add_child(left)

	var lv := _label("Lv\n80", 30, Color(1.0, 0.93, 0.58))
	lv.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lv.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lv.position = Vector2(14, 30)
	lv.custom_minimum_size = Vector2(96, 96)
	lv.size = Vector2(96, 96)
	left.add_child(lv)

	var title := _label(GameConfig.TEXT_HQ, 34, Color(0.96, 0.98, 0.92))
	title.position = Vector2(128, 22)
	left.add_child(title)

	_hp_bar = ProgressBar.new()
	_hp_bar.min_value = 0
	_hp_bar.max_value = 5
	_hp_bar.value = 5
	_hp_bar.show_percentage = false
	_hp_bar.position = Vector2(128, 80)
	_hp_bar.custom_minimum_size = Vector2(290, 40)
	_hp_bar.size = Vector2(290, 40)
	_hp_bar.add_theme_stylebox_override("background", _panel_style(Color(0.0, 0.0, 0.0, 0.45), 12))
	_hp_bar.add_theme_stylebox_override("fill", _panel_style(Color(0.44, 0.95, 0.42, 0.82), 12))
	left.add_child(_hp_bar)

	_score_label = _label("0", 120, Color(1, 1, 1))
	_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_score_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_score_label.offset_top = top_margin - 16.0
	_score_label.offset_bottom = top_margin + 124.0
	add_child(_score_label)

	_best_label = _label("%s 0" % GameConfig.TEXT_BEST_PREFIX, 38, Color(1, 0.92, 0.5))
	_best_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_best_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_best_label.offset_top = top_margin + 116.0
	_best_label.offset_bottom = top_margin + 174.0
	add_child(_best_label)

	var coin_pill := Control.new()
	coin_pill.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	var pause_w := 76.0
	var coin_w := 140.0
	var gap := 16.0
	var pause_right := -right_margin
	var pause_left := pause_right - pause_w
	var coin_right := pause_left - gap
	coin_pill.offset_left = coin_right - coin_w
	coin_pill.offset_right = coin_right
	coin_pill.offset_top = top_margin + 4.0
	coin_pill.offset_bottom = top_margin + 74.0
	add_child(coin_pill)
	coin_pill.add_child(_coin_icon(Vector2(34, 35), 22))

	_coin_label = _label("0", 36, Color(1, 0.86, 0.3))
	_coin_label.position = Vector2(62, 0)
	_coin_label.custom_minimum_size = Vector2(70, 70)
	_coin_label.size = Vector2(70, 70)
	_coin_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	coin_pill.add_child(_coin_label)

	_pause_btn = _flat_button("II", 40, Color(1.0, 0.95, 0.65))
	_pause_btn.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_pause_btn.offset_left = pause_left
	_pause_btn.offset_right = pause_right
	_pause_btn.offset_top = top_margin + 4.0
	_pause_btn.offset_bottom = top_margin + 80.0
	_pause_btn.pressed.connect(_toggle_pause)
	add_child(_pause_btn)

func _toggle_pause() -> void:
	_paused = not _paused
	get_tree().paused = _paused
	if _pause_btn != null:
		_pause_btn.text = ">" if _paused else "II"
	AudioManager.sfx("button")

func _unhandled_input(event: InputEvent) -> void:
	_gesture.handle_event(event, _paused)

func _on_gesture_direction(dir: Vector2i, _glyph: String) -> void:
	hop_requested.emit(dir)

func has_generated_frame() -> bool:
	return false

func refresh_hero_cards() -> void:
	pass

func set_summoned(summoned: Dictionary) -> void:
	_summoned = summoned.duplicate()

func hero_card_count() -> int:
	return 0

func summoned_count() -> int:
	return _summoned.size()

func set_health(hp: float, max_hp: int) -> void:
	_hp_bar.max_value = max_hp
	_hp_bar.value = hp

func set_score(score: int, best: int) -> void:
	_score_label.text = str(score)
	_best_label.text = "%s %d" % [GameConfig.TEXT_BEST_PREFIX, best]

func set_coins(n: int) -> void:
	_coin_label.text = str(n)

func show_result(_title: String, _color: Color, score: int = -1, coins: int = 0, best: int = 0) -> void:
	if score >= 0:
		_last_result_summary = "거리 %d  ·  코인 %d  ·  최고 %d" % [score, coins, best]
	else:
		_last_result_summary = ""

func hide_result() -> void:
	_last_result_summary = ""

func result_visible() -> bool:
	return false

func result_summary_text() -> String:
	return _last_result_summary
