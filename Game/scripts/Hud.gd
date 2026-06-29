class_name Hud
extends CanvasLayer

# mokup1.png 기반 목업 HUD.
# 상단: Doto/HP·XP바/레벨 | 스코어 + BEST | 코인 + 일시정지
# 하단: 영웅 카드 3장(W/S/D) + 편집, "DRAG TO MOVE" 힌트
# 입력: Crossy Road식 스와이프/탭(드래그). 데스크톱은 WASD/방향키.
# 좌표계: 프로젝트 뷰포트 1080x1920(stretch=canvas_items) 기준.

signal hop_requested(dir: Vector2i)
signal retry_pressed
signal menu_pressed
signal hero_selected(index: int)        # 편집 오버레이 "선택" → 활성(조작) 영웅 교체
signal hero_summon_toggled(index: int)  # 하단 영웅 카드 탭 → 호위 NPC 소환/해제 토글

var _hero_bar: Control
var _edit_panel: Panel
var _summoned: Dictionary = {}   # 현재 소환된 호위 영웅 인덱스 집합(카드 하이라이트용)

var _hp_bar: ProgressBar
var _score_label: Label
var _best_label: Label
var _coin_label: Label
var _result_panel: Panel
var _result_label: Label
var _result_stats_label: Label
var _pause_label: Label
var _input_feedback: Label
var _feedback_tween: Tween
var _gesture := HudGestureInput.new()
var _paused := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # 일시정지 중에도 HUD 동작
	_gesture.direction_resolved.connect(_on_gesture_direction)
	_build_generated_frame()
	_build_top_bar()
	_build_drag_hint()
	_build_input_feedback()
	_build_hero_cards()
	_build_pause_overlay()
	_build_result_panel()

# ── 스타일 헬퍼 ────────────────────────────────────────────────
func _panel_style(bg: Color, radius: int, border_col: Color = Color(0, 0, 0, 0), border_w: int = 0) -> StyleBoxFlat:
	return HudTheme.panel_style(bg, radius, border_col, border_w)

func _label(text: String, size: int, color: Color) -> Label:
	return HudTheme.label(text, size, color)

# ── 노드 기반 아이콘 (OS 이모지 대체) ──────────────────────────
func _poly(points: PackedVector2Array, color: Color) -> Polygon2D:
	return HudTheme.poly(points, color)

func _disc(cx: float, cy: float, r: float, color: Color) -> Polygon2D:
	return HudTheme.disc(cx, cy, r, color)

# 금화 아이콘(겹친 디스크). pos 중심에 놓는다.
func _coin_icon(pos: Vector2, r: float) -> Node2D:
	return HudTheme.coin_icon(pos, r)

# 역할 아이콘: 검(전사) / 하트(힐러) / 지팡이(마법사). h=대략 반높이(px).
func _role_icon(icon: String, h: float) -> Node2D:
	return HudTheme.role_icon(icon, h)

func _build_generated_frame() -> void:
	var tex := _load_texture(GameConfig.HUD_FRAME_TEXTURE)
	if tex == null:
		return
	var frame := TextureRect.new()
	frame.name = "GeneratedHudFrame"
	frame.texture = tex
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame.stretch_mode = TextureRect.STRETCH_SCALE
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.modulate = Color(1, 1, 1, 0.92)
	add_child(frame)

func _load_texture(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var res = load(path)
		if res is Texture2D:
			return res
	var img := Image.new()
	if img.load(path) == OK:
		return ImageTexture.create_from_image(img)
	return null

func has_generated_frame() -> bool:
	return get_node_or_null("GeneratedHudFrame") != null

# ── 상단 바 ────────────────────────────────────────────────────
func _build_top_bar() -> void:
	var safe := GameConfig.safe_margins()
	var left_margin := float(safe["left"])
	var right_margin := float(safe["right"])
	var top_margin := float(safe["top"])
	# 좌측: Guardian, HQ + HP바 + 레벨
	var left := Panel.new()
	left.add_theme_stylebox_override("panel", _panel_style(Color(0.16, 0.20, 0.16, 0.78), 22))
	left.position = Vector2(left_margin, top_margin)
	left.custom_minimum_size = Vector2(440, 150)
	left.size = Vector2(440, 150)
	add_child(left)

	var lv_badge := Panel.new()
	lv_badge.add_theme_stylebox_override("panel", _panel_style(Color(0.95, 0.72, 0.18), 30, Color(1, 1, 1, 0.9), 4))
	lv_badge.position = Vector2(16, 30)
	lv_badge.custom_minimum_size = Vector2(96, 96)
	lv_badge.size = Vector2(96, 96)
	left.add_child(lv_badge)
	var lv := _label("Lv\n80", 30, Color.WHITE)
	lv.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lv.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lv.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lv_badge.add_child(lv)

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
	_hp_bar.add_theme_stylebox_override("background", _panel_style(Color(0.08, 0.10, 0.08, 0.9), 16))
	_hp_bar.add_theme_stylebox_override("fill", _panel_style(Color(0.40, 0.85, 0.35), 16))
	left.add_child(_hp_bar)

	# 중앙: 큰 스코어 + BEST
	_score_label = _label("0", 120, Color(1, 1, 1))
	_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_score_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_score_label.offset_top = 20
	_score_label.offset_bottom = 160
	add_child(_score_label)

	_best_label = _label("%s 0" % GameConfig.TEXT_BEST_PREFIX, 38, Color(1, 0.92, 0.5))
	_best_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_best_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_best_label.offset_top = 152
	_best_label.offset_bottom = 210
	add_child(_best_label)

	# 우측: 코인 + 일시정지
	var coin_pill := Panel.new()
	coin_pill.add_theme_stylebox_override("panel", _panel_style(Color(0.16, 0.20, 0.16, 0.78), 24))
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
	coin_pill.add_child(_coin_icon(Vector2(34, 35), 22))  # 드로운 금화 아이콘(이모지 대체)
	_coin_label = _label("0", 36, Color(1, 0.86, 0.3))
	_coin_label.position = Vector2(62, 0)
	_coin_label.custom_minimum_size = Vector2(70, 70)
	_coin_label.size = Vector2(70, 70)
	_coin_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	coin_pill.add_child(_coin_label)

	var pause_btn := Button.new()
	pause_btn.text = "II"
	pause_btn.add_theme_font_size_override("font_size", 40)
	pause_btn.add_theme_stylebox_override("normal", _panel_style(Color(0.30, 0.55, 0.95), 22))
	pause_btn.add_theme_stylebox_override("hover", _panel_style(Color(0.36, 0.62, 1.0), 22))
	pause_btn.add_theme_stylebox_override("pressed", _panel_style(Color(0.24, 0.46, 0.85), 22))
	pause_btn.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	pause_btn.offset_left = pause_left
	pause_btn.offset_right = pause_right
	pause_btn.offset_top = top_margin + 4.0
	pause_btn.offset_bottom = top_margin + 80.0
	pause_btn.pressed.connect(_toggle_pause)
	add_child(pause_btn)

# ── 드래그 힌트 ────────────────────────────────────────────────
func _build_drag_hint() -> void:
	var safe := GameConfig.safe_margins()
	var hint := _label("↑ %s" % GameConfig.TEXT_DRAG_HINT, 34, Color(1, 1, 1, 0.85))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	hint.offset_top = -float(safe["bottom"]) - 320.0
	hint.offset_bottom = -float(safe["bottom"]) - 260.0
	add_child(hint)

func _build_input_feedback() -> void:
	_input_feedback = _label("", 96, Color(1.0, 0.95, 0.55, 0.0))
	_input_feedback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_input_feedback.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_input_feedback.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_input_feedback.offset_left = -90
	_input_feedback.offset_right = 90
	_input_feedback.offset_top = 190
	_input_feedback.offset_bottom = 330
	_input_feedback.visible = false
	add_child(_input_feedback)

# ── 하단 영웅 카드 ─────────────────────────────────────────────
func _build_hero_cards() -> void:
	var safe := GameConfig.safe_margins()
	var bar := Control.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_top = -float(safe["bottom"]) - 240.0
	bar.offset_bottom = -float(safe["bottom"])
	add_child(bar)
	_hero_bar = bar

	# 편집 버튼 (좌하단) → 영웅 편성/레벨업 오버레이 토글
	var edit := Button.new()
	edit.text = GameConfig.TEXT_EDIT
	edit.add_theme_font_size_override("font_size", 32)
	edit.add_theme_stylebox_override("normal", _panel_style(Color(0.20, 0.24, 0.20, 0.85), 18))
	edit.add_theme_stylebox_override("hover", _panel_style(Color(0.26, 0.30, 0.26, 0.9), 18))
	edit.add_theme_stylebox_override("pressed", _panel_style(Color(0.16, 0.20, 0.16, 0.9), 18))
	edit.position = Vector2(36, 150)
	edit.custom_minimum_size = Vector2(120, 90)
	edit.pressed.connect(_toggle_edit)
	bar.add_child(edit)

	_populate_hero_cards()

# 카드만 다시 그린다(편집 버튼은 유지). 활성 영웅이 바뀌면 호출해 하이라이트를 옮긴다.
func _populate_hero_cards() -> void:
	for c in _hero_bar.get_children():
		if c.has_meta("hero_card"):
			c.queue_free()
	var heroes := HeroRoster.all()
	var card_w := 230.0
	var gap := 24.0
	var total := card_w * heroes.size() + gap * (heroes.size() - 1)
	var start_x := (1080.0 - total) * 0.5
	for i in heroes.size():
		_make_hero_card(_hero_bar, heroes[i], i, start_x + float(i) * (card_w + gap), card_w, _summoned.has(i), HeroRoster.active_index() == i)

func refresh_hero_cards() -> void:
	if _hero_bar != null:
		_populate_hero_cards()

# GameManager가 호위 소환 상태를 알려주면 카드 하이라이트(소환중/소환)를 갱신한다.
func set_summoned(summoned: Dictionary) -> void:
	_summoned = summoned.duplicate()
	if _hero_bar != null:
		_populate_hero_cards()

# 생성된 영웅 카드 수(셀프테스트용). 카드마다 투명 탭 버튼이 1개 붙는다.
func hero_card_count() -> int:
	if _hero_bar == null:
		return 0
	var n := 0
	for c in _hero_bar.get_children():
		if c is Button and c.has_meta("hero_card"):
			n += 1
	return n

func _make_hero_card(parent: Control, hero, index: int, x: float, w: float, summoned: bool, active: bool) -> void:
	var card := Panel.new()
	card.set_meta("hero_card", true)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE  # 탭은 위의 투명 버튼이 처리
	var bg := Color(0.95, 0.93, 0.86, 0.96)
	var border_col := Color(0.30, 0.78, 0.40) if summoned else Color(0.55, 0.50, 0.42)
	if active and summoned:
		border_col = Color(1.0, 0.72, 0.20)
	elif active:
		border_col = Color(0.30, 0.55, 0.95)
	var border_w := 8 if active or summoned else 3
	card.add_theme_stylebox_override("panel", _panel_style(bg, 22, border_col, border_w))
	card.position = Vector2(x, 40)
	card.custom_minimum_size = Vector2(w, 200)
	card.size = Vector2(w, 200)
	parent.add_child(card)

	# 상단 포트레이트: 렌더 이미지(portrait_path)가 있으면 띄우고, 없으면 역할 아이콘.
	var portrait := Panel.new()
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait.clip_contents = true
	portrait.add_theme_stylebox_override("panel", _panel_style(hero.color.darkened(0.04), 16))
	portrait.position = Vector2(16, 16)
	portrait.custom_minimum_size = Vector2(w - 32, 110)
	portrait.size = Vector2(w - 32, 110)
	card.add_child(portrait)
	if hero.portrait_path != "" and ResourceLoader.exists(hero.portrait_path):
		var tex := TextureRect.new()
		tex.texture = load(hero.portrait_path)
		tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tex.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		portrait.add_child(tex)
		var role_badge := _role_icon(hero.role_icon, 15.0)  # 이미지 위 작은 역할 배지
		role_badge.position = Vector2(24, 28)
		portrait.add_child(role_badge)
	else:
		var icon := _role_icon(hero.role_icon, 42.0)
		icon.position = Vector2((w - 32) / 2.0, 55.0)
		portrait.add_child(icon)

	var name_lbl := _label(hero.name, 36, Color(0.20, 0.18, 0.14))
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.add_theme_constant_override("outline_size", 0)
	name_lbl.position = Vector2(0, 132)
	name_lbl.custom_minimum_size = Vector2(w, 46)
	name_lbl.size = Vector2(w, 46)
	card.add_child(name_lbl)

	# 레벨 배지 (우상단)
	var lv := Panel.new()
	lv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lv.add_theme_stylebox_override("panel", _panel_style(hero.badge_color, 18, Color.WHITE, 3))
	lv.position = Vector2(w - 56, 8)
	lv.custom_minimum_size = Vector2(48, 48)
	lv.size = Vector2(48, 48)
	card.add_child(lv)
	var lv_num := _label(str(hero.level), 28, Color.WHITE)
	lv_num.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lv_num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lv_num.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lv_num.add_theme_constant_override("outline_size", 0)
	lv.add_child(lv_num)

	# 좌상단 상태 표식: 조작 영웅과 호위 소환 상태를 별도로 읽히게 한다.
	var marker_col := border_col
	var marker_text := "★" if active else ("✓" if summoned else "＋")
	var marker := _label(marker_text, 34, marker_col)
	marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	marker.position = Vector2(10, 2)
	marker.add_theme_constant_override("outline_size", 0)
	card.add_child(marker)
	var status_text := "조작+호위" if active and summoned else ("조작 중" if active else ("호위 중" if summoned else "소환"))
	var status := _label(status_text, 22, marker_col)
	status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.position = Vector2(0, 170)
	status.custom_minimum_size = Vector2(w, 28)
	status.size = Vector2(w, 28)
	status.add_theme_constant_override("outline_size", 0)
	card.add_child(status)

	# 카드 전체를 덮는 투명 탭 버튼 → 호위 NPC 소환/해제 토글.
	var tap := Button.new()
	tap.set_meta("hero_card", true)
	tap.flat = true
	tap.focus_mode = Control.FOCUS_NONE
	tap.position = Vector2(x, 40)
	tap.custom_minimum_size = Vector2(w, 200)
	tap.size = Vector2(w, 200)
	tap.pressed.connect(func() -> void:
		AudioManager.sfx("button")
		hero_summon_toggled.emit(index))
	parent.add_child(tap)

# ── 영웅 편성/레벨업 오버레이 (편집) ───────────────────────────
func _toggle_edit() -> void:
	AudioManager.sfx("button")
	if _edit_panel != null and is_instance_valid(_edit_panel):
		_edit_panel.queue_free()
		_edit_panel = null
		return
	_build_edit_panel()

func _hero_levelup_cost(level: int) -> int:
	return level * 12  # 레벨이 오를수록 비싸진다(누적 코인 소비처).

func _build_edit_panel() -> void:
	var panel := Panel.new()
	panel.add_theme_stylebox_override("panel", _panel_style(Color(0.12, 0.14, 0.12, 0.97), 28, Color(1, 1, 1, 0.5), 4))
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.offset_left = -440
	panel.offset_right = 440
	panel.offset_top = -520
	panel.offset_bottom = 320
	add_child(panel)
	_edit_panel = panel

	var title := _label("영웅 편성", 56, Color(1, 0.92, 0.6))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	title.offset_top = 30
	title.offset_bottom = 110
	panel.add_child(title)

	var coin_lbl := _label("보유 코인  %d" % SaveManager.get_total_coins(), 38, Color(1, 0.86, 0.3))
	coin_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	coin_lbl.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	coin_lbl.offset_top = 120
	coin_lbl.offset_bottom = 175
	panel.add_child(coin_lbl)

	var heroes := HeroRoster.all()
	var active := HeroRoster.active_index()
	var row_y := 200.0
	for i in heroes.size():
		_build_edit_row(panel, heroes[i], i, i == active, row_y)
		row_y += 175.0

	var close := Button.new()
	close.text = GameConfig.TEXT_CLOSE
	close.add_theme_font_size_override("font_size", 38)
	close.add_theme_stylebox_override("normal", _panel_style(Color(0.30, 0.55, 0.95), 18))
	close.add_theme_stylebox_override("hover", _panel_style(Color(0.36, 0.62, 1.0), 18))
	close.add_theme_stylebox_override("pressed", _panel_style(Color(0.24, 0.46, 0.85), 18))
	close.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	close.offset_left = 290
	close.offset_right = 590
	close.offset_top = -110
	close.offset_bottom = -30
	close.pressed.connect(_toggle_edit)
	panel.add_child(close)

func _build_edit_row(panel: Panel, hero, index: int, selected: bool, y: float) -> void:
	var swatch := Panel.new()
	swatch.add_theme_stylebox_override("panel", _panel_style(hero.color, 14))
	swatch.position = Vector2(40, y)
	swatch.custom_minimum_size = Vector2(90, 90)
	swatch.size = Vector2(90, 90)
	panel.add_child(swatch)
	var sw_icon := _role_icon(hero.role_icon, 30.0)  # 색 블록 위 역할 아이콘
	sw_icon.position = Vector2(45, 45)
	swatch.add_child(sw_icon)

	var name_lbl := _label("%s   Lv %d" % [hero.name, hero.level], 40, Color(0.96, 0.96, 0.9))
	name_lbl.position = Vector2(150, y + 16)
	name_lbl.custom_minimum_size = Vector2(360, 56)
	panel.add_child(name_lbl)

	# 선택 버튼
	var sel := Button.new()
	sel.text = "사용중" if selected else "선택"
	sel.disabled = selected
	sel.add_theme_font_size_override("font_size", 32)
	sel.add_theme_stylebox_override("normal", _panel_style(Color(0.30, 0.70, 0.35) if not selected else Color(0.30, 0.40, 0.30), 16))
	sel.add_theme_stylebox_override("hover", _panel_style(Color(0.36, 0.78, 0.40), 16))
	sel.add_theme_stylebox_override("pressed", _panel_style(Color(0.24, 0.60, 0.30), 16))
	sel.add_theme_stylebox_override("disabled", _panel_style(Color(0.26, 0.34, 0.26), 16))
	sel.position = Vector2(520, y)
	sel.custom_minimum_size = Vector2(150, 88)
	sel.pressed.connect(func() -> void:
		AudioManager.sfx("button")
		hero_selected.emit(index))
	panel.add_child(sel)

	# 레벨업 버튼 (누적 코인 소비)
	var cost := _hero_levelup_cost(hero.level)
	var up := Button.new()
	up.text = "레벨업\n%d 코인" % cost
	up.add_theme_font_size_override("font_size", 28)
	up.add_theme_stylebox_override("normal", _panel_style(Color(0.85, 0.62, 0.20), 16))
	up.add_theme_stylebox_override("hover", _panel_style(Color(0.92, 0.70, 0.26), 16))
	up.add_theme_stylebox_override("pressed", _panel_style(Color(0.70, 0.50, 0.16), 16))
	up.position = Vector2(690, y)
	up.custom_minimum_size = Vector2(160, 88)
	up.pressed.connect(func() -> void: _try_levelup(hero.id, cost))
	panel.add_child(up)

func _try_levelup(hero_id: String, cost: int) -> void:
	if SaveManager.get_total_coins() < cost:
		AudioManager.sfx("lose")  # 코인 부족
		return
	SaveManager.add_coins(-cost)
	SaveManager.commit()
	SaveManager.set_hero_level(hero_id, SaveManager.get_hero_level(hero_id) + 1)
	AudioManager.sfx("power_up")
	# 편집 패널 + 하단 카드 동시 갱신.
	if _edit_panel != null and is_instance_valid(_edit_panel):
		_edit_panel.queue_free()
		_edit_panel = null
		_build_edit_panel()
	refresh_hero_cards()

# ── 일시정지 ───────────────────────────────────────────────────
func _build_pause_overlay() -> void:
	_pause_label = _label(GameConfig.TEXT_PAUSED, 90, Color(1, 1, 1))
	_pause_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pause_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_pause_label.offset_left = -300
	_pause_label.offset_right = 300
	_pause_label.offset_top = 700
	_pause_label.offset_bottom = 840
	_pause_label.visible = false
	add_child(_pause_label)

func _toggle_pause() -> void:
	_paused = not _paused
	get_tree().paused = _paused
	_pause_label.visible = _paused
	AudioManager.sfx("button")

# ── 결과 패널 ──────────────────────────────────────────────────
func _build_result_panel() -> void:
	_result_panel = Panel.new()
	_result_panel.visible = false
	_result_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.12, 0.14, 0.12, 0.95), 28, Color(1, 1, 1, 0.5), 4))
	_result_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_result_panel.offset_left = -360
	_result_panel.offset_right = 360
	_result_panel.offset_top = -220
	_result_panel.offset_bottom = 220
	add_child(_result_panel)

	_result_label = _label("", 64, Color.WHITE)
	_result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_result_label.offset_top = 50
	_result_label.offset_bottom = 150
	_result_panel.add_child(_result_label)

	_result_stats_label = _label("", 34, Color(0.92, 0.95, 0.88))
	_result_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_stats_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_result_stats_label.offset_top = 155
	_result_stats_label.offset_bottom = 230
	_result_stats_label.add_theme_constant_override("outline_size", 4)
	_result_panel.add_child(_result_stats_label)

	var retry := Button.new()
	retry.text = GameConfig.TEXT_RETRY
	retry.add_theme_font_size_override("font_size", 40)
	retry.add_theme_stylebox_override("normal", _panel_style(Color(0.30, 0.70, 0.35), 18))
	retry.add_theme_stylebox_override("hover", _panel_style(Color(0.36, 0.78, 0.40), 18))
	retry.add_theme_stylebox_override("pressed", _panel_style(Color(0.24, 0.60, 0.30), 18))
	retry.position = Vector2(70, 250)
	retry.custom_minimum_size = Vector2(250, 90)
	retry.pressed.connect(func() -> void:
		AudioManager.sfx("button")
		if _paused:
			_toggle_pause()
		retry_pressed.emit())
	_result_panel.add_child(retry)

	var menu := Button.new()
	menu.text = GameConfig.TEXT_STAGE
	menu.add_theme_font_size_override("font_size", 40)
	menu.add_theme_stylebox_override("normal", _panel_style(Color(0.30, 0.55, 0.95), 18))
	menu.add_theme_stylebox_override("hover", _panel_style(Color(0.36, 0.62, 1.0), 18))
	menu.add_theme_stylebox_override("pressed", _panel_style(Color(0.24, 0.46, 0.85), 18))
	menu.position = Vector2(400, 250)
	menu.custom_minimum_size = Vector2(250, 90)
	menu.pressed.connect(func() -> void:
		AudioManager.sfx("button")
		menu_pressed.emit())
	_result_panel.add_child(menu)

func _unhandled_input(event: InputEvent) -> void:
	_gesture.handle_event(event, _paused)

func _on_gesture_direction(dir: Vector2i, glyph: String) -> void:
	hop_requested.emit(dir)
	_show_input_feedback(glyph)

func _show_input_feedback(glyph: String) -> void:
	if _input_feedback == null:
		return
	if _feedback_tween != null and _feedback_tween.is_valid():
		_feedback_tween.kill()
	_input_feedback.text = glyph
	_input_feedback.visible = true
	_input_feedback.modulate = Color(1, 1, 1, 1)
	_input_feedback.scale = Vector2.ONE * 0.75
	_feedback_tween = create_tween()
	_feedback_tween.tween_property(_input_feedback, "scale", Vector2.ONE * 1.15, 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_feedback_tween.tween_property(_input_feedback, "modulate:a", 0.0, 0.32).set_delay(0.12)
	_feedback_tween.tween_callback(func() -> void:
		if _input_feedback != null:
			_input_feedback.visible = false)

# ── 외부 갱신 API ──────────────────────────────────────────────
func set_health(hp: int, max_hp: int) -> void:
	_hp_bar.max_value = max_hp
	_hp_bar.value = hp

func set_score(score: int, best: int) -> void:
	_score_label.text = str(score)
	_best_label.text = "%s %d" % [GameConfig.TEXT_BEST_PREFIX, best]

func set_coins(n: int) -> void:
	_coin_label.text = str(n)

func show_result(title: String, color: Color, score: int = -1, coins: int = 0, best: int = 0) -> void:
	_result_label.text = title
	_result_label.add_theme_color_override("font_color", color)
	if score >= 0:
		_result_stats_label.text = "거리 %d  ·  코인 %d  ·  최고 %d" % [score, coins, best]
	else:
		_result_stats_label.text = ""
	_result_panel.visible = true

func hide_result() -> void:
	_result_panel.visible = false

func result_visible() -> bool:
	return _result_panel != null and _result_panel.visible

func result_summary_text() -> String:
	return _result_stats_label.text if _result_stats_label != null else ""

func summoned_count() -> int:
	return _summoned.size()
