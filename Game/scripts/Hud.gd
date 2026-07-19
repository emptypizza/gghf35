class_name Hud
extends CanvasLayer

# 상단 점수 HUD + 하단 영웅 소환 카드 3장(TCG식) + 승/패 결과 오버레이.
# 용병 카드는 탭으로 호위를 소환/해제한다(MERCENARY_CARDS_ENABLED가 마스터 스위치).
# 카드 해금은 표시 잔액 기준: 비용(3/5/7) 이상이면 밝음·탭 가능, 미달이면 딤+버튼 비활성
# (입력은 소비해 오탭이 보드 hop으로 새지 않음). 소환 중 카드는 잔액 무관 항상 탭 가능(거둠).
# 승/패 시 중앙 결과 오버레이(다시 하기/스테이지 선택 버튼 → retry_pressed/menu_pressed)를 띄운다.
# 편집 패널, 드래그 힌트, 전체 프레임 장식은 여전히 생성하지 않는다.

signal hop_requested(dir: Vector2i, tap: bool)
signal retry_pressed
signal menu_pressed
signal next_stage_pressed
signal hero_summon_toggled(index: int)
signal auto_move_toggled(enabled: bool)

var _hp_bar: ProgressBar
var _score_label: Label
var _best_label: Label
var _coin_label: Label
var _coin_pill: Control        # top-right coin pill (punch target for coin arrivals)
var _fx_layer: Node2D          # coin-fly FX container — last child so FX draws above the pill
var _pill_punch_tween: Tween
var _pill_flash_tween: Tween
var _pause_btn: Button
var _auto_btn: Button          # semi-auto move toggle (below the pause button)
var _gesture := HudGestureInput.new()
var _paused := false
var _summoned: Dictionary = {}
var _display_coins := 0        # latest DISPLAYED coin value (set_coins) — drives the card affordability lock
var _last_result_summary := ""

# 승/패 결과 오버레이(코드-빌드, 시작 시 숨김). 딤 배경 + 중앙 패널(타이틀·요약·버튼).
var _result_overlay: Control
var _result_panel: Panel
var _result_title_label: Label
var _result_summary_label: Label
var _result_detail_label: Label   # 패배 사유 한 줄(승리·사유 없음이면 숨김)
var _result_next_btn: Button      # 승리 + 다음 스테이지 존재 시에만 표시(마지막 스테이지 제외)
var _result_retry_btn: Button
var _result_menu_btn: Button

# 일시정지 상태 오버레이: 풀스크린 반투명 스크림 + "일시정지" + "탭하여 계속".
# PROCESS_MODE_ALWAYS라 멈춘 트리에서도 탭이 먹히고, 탭 = 기존 _toggle_pause 재사용(재개).
var _pause_overlay: Control

# 첫 실행 온보딩 힌트(스테이지1 최초 진입, GameManager가 표시/해제를 지시).
# 모든 노드 MOUSE_FILTER_IGNORE — 입력을 절대 소비하지 않는다.
var _onboard_root: Control
var _onboard_dismissed := false

# 하단 영웅 소환 카드 레이아웃(디자인 해상도 1080x1920 기준).
const CARD_W := 300.0
const CARD_H := 224.0
const CARD_GAP := 34.0
const CARD_RAISE := 18.0   # 소환 중인 카드가 위로 솟는 양
const CARD_PAD := 12.0
const MERCENARY_CARDS_ENABLED := true  # Master switch for the mercenary card system (card input + summon wiring)
const DISABLED_CARD_MODULATE := Color(0.56, 0.56, 0.56, 0.78)

# 결과 오버레이 버튼 스택 배치(디자인px). show_result가 보이는 버튼(다음/다시/선택)을
# RESULT_BTN_TOP부터 RESULT_BTN_STEP 간격으로 쌓고 패널 높이를 맞춘다.
# 2버튼(기존): 패널 560(기존과 동일 지오메트리) / 3버튼(승리+다음 스테이지): 676.
const RESULT_BTN_TOP := 312.0
const RESULT_BTN_STEP := 116.0
const RESULT_BTN_H := 100.0
const RESULT_PANEL_PAD := 32.0  # 마지막 버튼 아래 여백
var _cards: Array = []      # 카드별 노드 묶음 {root, body, tag, button, color, index}
var _cards_row: Control     # 카드 행 컨테이너(뷰포트 바닥 앵커)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_gesture.direction_resolved.connect(_on_gesture_direction)
	_build_top_bar()
	_build_bottom_cards()
	_build_result_overlay()
	# Coin-fly FX container — added after the result overlay so flying coins/float text
	# draw above the coin pill (canvas items paint in tree order within this layer).
	# PAUSABLE (unlike the ALWAYS Hud): pausing must freeze the reward presentation —
	# coin flights/label ticks/chime all hang off tweens bound to nodes in this layer,
	# so they halt with the tree instead of playing over the pause screen.
	_fx_layer = Node2D.new()
	_fx_layer.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_fx_layer)
	# Pause overlay LAST: its scrim must cover frozen coins/FX and everything else.
	_build_pause_overlay()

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

	# (제거됨) 어떤 데이터에도 매핑되지 않던 가짜 "Lv 80" 배지 — 상시 노출되는 허수라 삭제.
	# 이 배지 자리를 차지하려고 우측으로 밀려 있던 본부명·HP 바를 왼쪽 인셋(x=14)으로 되돌려 빈틈을 닫는다.
	var title := _label(GameConfig.TEXT_HQ, 34, Color(0.96, 0.98, 0.92))
	title.position = Vector2(14, 22)
	left.add_child(title)

	_hp_bar = ProgressBar.new()
	_hp_bar.min_value = 0
	_hp_bar.max_value = 5
	_hp_bar.value = 5
	_hp_bar.show_percentage = false
	_hp_bar.position = Vector2(14, 80)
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
	coin_pill.pivot_offset = Vector2(coin_w, 70.0) * 0.5  # scale punches pop from the center
	add_child(coin_pill)
	_coin_pill = coin_pill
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

	# Semi-auto move toggle (state-colored pill under the pause/coin row). A real Button
	# consumes its touch through the GUI layer BEFORE _unhandled_input runs, so a tap
	# here can never leak into the board swipe gesture (same guarantee as the pause
	# button). 68px tall on the 1080-wide design canvas — comfortably above the ~48px
	# touch-target minimum on phones.
	_auto_btn = Button.new()
	_auto_btn.focus_mode = Control.FOCUS_NONE
	_auto_btn.add_theme_font_size_override("font_size", 30)
	_auto_btn.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_auto_btn.offset_left = pause_right - 250.0
	_auto_btn.offset_right = pause_right
	_auto_btn.offset_top = top_margin + 96.0
	_auto_btn.offset_bottom = top_margin + 164.0
	_auto_btn.pressed.connect(_on_auto_move_pressed)
	add_child(_auto_btn)
	_apply_auto_move_style()

var _can_pause := true  # 게임오버(승/패) 후엔 false → 일시정지 불가(소프트락 근본 차단)

func _toggle_pause() -> void:
	if not _can_pause:
		return  # 게임오버 후엔 일시정지를 막는다(멈춘 트리로 씬 전환되어 하드락되는 것을 원천 차단).
	_paused = not _paused
	get_tree().paused = _paused
	if _pause_btn != null:
		_pause_btn.text = ">" if _paused else "II"
	if is_instance_valid(_pause_overlay):
		_pause_overlay.visible = _paused
	AudioManager.sfx("button")

# 게임오버 카메라 무빙 동안(결과 오버레이가 아직 안 뜬 창)에 일시정지한 채 재시작/메뉴로 나가면
# paused 트리가 새 씬으로 새어 하드락이 될 수 있다 → 재시작/씬전환에서 호출해 확실히 해제(상태·글리프 동기화).
func reset_pause() -> void:
	_paused = false
	get_tree().paused = false
	if _pause_btn != null:
		_pause_btn.text = "II"
	if is_instance_valid(_pause_overlay):
		_pause_overlay.visible = false

# 게임 상태에 따라 일시정지 허용/차단. 차단 시 버튼도 숨겨 레터박스 밑에서 클릭되지 않게 한다.
# The auto-move toggle rides the same visibility gate: during the win/lose cinematic
# (set_can_pause(false), a ~1s window before the result overlay) it must not stay tappable
# under the letterbox — a tap there would play the button SFX over the jingle and persist a
# flag flip to disk. Restart calls set_can_pause(true), so the button comes back for free.
func set_can_pause(v: bool) -> void:
	_can_pause = v
	if _pause_btn != null:
		_pause_btn.visible = v
	if _auto_btn != null:
		_auto_btn.visible = v
	# Blocking pause while the game is paused would strand a frozen tree with no unpause
	# button (softlock). Unreachable in practice — a paused game can't reach win/lose —
	# but reset defensively so the scrim can never linger into the cinematic/result window.
	if not v and _paused:
		reset_pause()

# 일시정지 상태 오버레이: 반투명 스크림 + "일시정지" 패널 + "탭하여 계속" 힌트.
# 트리 최상단(마지막 자식)이라 얼어붙은 코인 FX 위로 덮인다. PROCESS_MODE_ALWAYS +
# mouse_filter STOP: 멈춘 트리에서도 어디를 탭하든 재개되고, 탭이 보드 제스처로 새지 않는다.
func _build_pause_overlay() -> void:
	var overlay := Control.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	overlay.visible = false
	overlay.gui_input.connect(_on_pause_overlay_input)
	add_child(overlay)
	_pause_overlay = overlay

	var scrim := ColorRect.new()
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.color = Color(0.04, 0.05, 0.08, 0.6)  # 결과 오버레이 딤과 같은 톤, 조금 옅게
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE  # 입력은 부모 overlay가 받아 재개 처리
	overlay.add_child(scrim)

	var panel_w := 560.0
	var panel_h := 240.0
	var panel := Panel.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -panel_w * 0.5
	panel.offset_top = -panel_h * 0.5
	panel.offset_right = panel_w * 0.5
	panel.offset_bottom = panel_h * 0.5
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _panel_style(Color(0.12, 0.14, 0.20, 0.96), 28, Color(1, 1, 1, 0.12), 3))
	overlay.add_child(panel)

	var title := _label(GameConfig.TEXT_PAUSED, 64, Color(0.98, 0.99, 0.95))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.position = Vector2(0, 48)
	title.size = Vector2(panel_w, 84)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(title)

	var hint := _label(GameConfig.TEXT_TAP_RESUME, 34, Color(0.78, 0.83, 0.90))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.position = Vector2(0, 148)
	hint.size = Vector2(panel_w, 48)
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(hint)

# 스크림 탭 = 재개. 데스크톱 emulate_touch가 마우스/터치 이벤트를 이중 전달할 수 있어
# _paused 가드로 두 번째 이벤트(재일시정지)를 무시한다.
func _on_pause_overlay_input(event: InputEvent) -> void:
	if not _paused:
		return
	var pressed: bool = (event is InputEventScreenTouch and event.pressed) \
		or (event is InputEventMouseButton and event.pressed)
	if pressed:
		_pause_overlay.accept_event()
		_toggle_pause()

# 일시정지 오버레이 실가시성(셀프테스트 접근자).
func pause_overlay_visible() -> bool:
	return is_instance_valid(_pause_overlay) and _pause_overlay.visible

# Flip the semi-auto move mode: update the runtime flag, persist the choice, restyle,
# and notify GameManager (which releases a running cruise when the toggle turns OFF).
# Allowed while paused — it is a settings change, like the pause button itself.
func _on_auto_move_pressed() -> void:
	AudioManager.sfx("button")
	var enabled := not GameConfig.auto_move_enabled
	GameConfig.auto_move_enabled = enabled
	SaveManager.set_auto_move(enabled)
	_apply_auto_move_style()
	auto_move_toggled.emit(enabled)

# Toggle visuals: Korean state label + state color (ON = green like the retry CTA,
# OFF = neutral slate) so the current mode reads at a glance.
func _apply_auto_move_style() -> void:
	if _auto_btn == null:
		return
	var on := GameConfig.auto_move_enabled
	_auto_btn.text = "자동이동 ON" if on else "자동이동 OFF"
	var bg := Color(0.28, 0.62, 0.34) if on else Color(0.22, 0.26, 0.36)
	var border := Color(1, 1, 1, 0.35) if on else Color(1, 1, 1, 0.14)
	_auto_btn.add_theme_color_override("font_color", Color(0.98, 0.99, 0.95) if on else Color(0.76, 0.80, 0.86))
	_auto_btn.add_theme_stylebox_override("normal", _panel_style(bg, 16, border, 2))
	_auto_btn.add_theme_stylebox_override("hover", _panel_style(bg.lightened(0.08), 16, border, 2))
	_auto_btn.add_theme_stylebox_override("pressed", _panel_style(bg.darkened(0.12), 16, border, 2))
	_auto_btn.add_theme_stylebox_override("focus", _panel_style(bg, 16, border, 2))

# Auto-move toggle accessor (headless selftest presses it to drive the real wiring).
func auto_move_button() -> Button:
	return _auto_btn

func _unhandled_input(event: InputEvent) -> void:
	_gesture.handle_event(event, _paused)

func _on_gesture_direction(dir: Vector2i, _glyph: String, tap: bool) -> void:
	hop_requested.emit(dir, tap)

func has_generated_frame() -> bool:
	return false

# 하단 영웅 카드 3장을 화면 아래 중앙에 깐다. HeroRoster 정의 순서 = 카드 순서.
func _build_bottom_cards() -> void:
	if is_instance_valid(_cards_row):
		_cards_row.queue_free()
	_cards_row = null
	_cards.clear()
	var heroes := HeroRoster.all()
	var n := heroes.size()
	if n == 0:
		return
	var safe := GameConfig.safe_margins()
	var bottom_gap := float(safe["bottom"])  # 노치/제스처바만 피하는 최소 여백
	var total_w := float(n) * CARD_W + float(n - 1) * CARD_GAP
	var start_x := -total_w * 0.5
	# Anchor the card row to the viewport's actual bottom center. With stretch=expand the canvas can grow
	# taller/wider than the 1080x1920 design; CENTER_BOTTOM-anchored relative coords keep it bottom-centered (absolute coords drift).
	var row := Control.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	_cards_row = row
	var base_y := -(CARD_H + CARD_RAISE) - bottom_gap  # 바닥(앵커)에서 위로 카드+여백만큼
	for i in n:
		var pos := Vector2(start_x + float(i) * (CARD_W + CARD_GAP), base_y)
		var card := _build_card(heroes[i], i, pos)
		row.add_child(card["root"])
		_cards.append(card)
	_apply_summoned_states()

# 카드 1장: 포트레이트(없으면 역할 아이콘) + 이름 + 레벨 배지 + 골드 비용 배지 + "출전중" 태그 + 전체 탭 버튼.
func _build_card(hero, index: int, pos: Vector2) -> Dictionary:
	var root := Control.new()
	root.position = pos
	root.size = Vector2(CARD_W, CARD_H + CARD_RAISE)
	root.custom_minimum_size = root.size

	var body := Panel.new()
	body.size = Vector2(CARD_W, CARD_H)
	body.position = Vector2(0, CARD_RAISE)  # 평소엔 아래에, 소환되면 y=0으로 솟는다.
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_theme_stylebox_override("panel", _card_style(hero.color, false))
	root.add_child(body)

	var port_h := 150.0
	var portrait := _build_portrait(hero, Vector2(CARD_PAD, CARD_PAD), Vector2(CARD_W - 2.0 * CARD_PAD, port_h))
	body.add_child(portrait)

	var name_label := _label(hero.name, 34, Color(0.98, 0.99, 0.95))
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.position = Vector2(0, CARD_PAD + port_h + 2.0)
	name_label.size = Vector2(CARD_W, 44)
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(name_label)

	# 레벨 배지(좌상단 원형 + Lv N).
	var badge := Control.new()
	badge.position = Vector2(CARD_PAD + 2.0, CARD_PAD + 2.0)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_child(HudTheme.disc(24, 24, 26, hero.badge_color))
	badge.add_child(HudTheme.disc(24, 24, 21, hero.badge_color.lightened(0.18)))
	var lv := HudTheme.label("Lv%d" % hero.level, 22, Color(1, 1, 1), 6)
	lv.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lv.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lv.position = Vector2(0, 7)
	lv.size = Vector2(48, 34)
	lv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_child(lv)
	body.add_child(badge)

	# Gold cost badge (coin icon + price), bottom-right of the portrait area — clear of
	# the Lv badge (top-left) and the "출전중" tag (top-right). Always visible, on
	# enabled AND flag-disabled cards alike (it dims with the body's inherited modulate).
	var cost_badge := Panel.new()
	var cost_size := Vector2(86, 36)
	cost_badge.position = Vector2(CARD_W - CARD_PAD - cost_size.x - 4.0, CARD_PAD + port_h - cost_size.y - 4.0)
	cost_badge.size = cost_size
	cost_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cost_badge.add_theme_stylebox_override("panel", _panel_style(Color(0.0, 0.0, 0.0, 0.55), 12))
	cost_badge.add_child(HudTheme.coin_icon(Vector2(22, 18), 12.0))
	var cost_label := HudTheme.label(str(hero.cost), 26, Color(1, 0.86, 0.3), 6)
	cost_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cost_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cost_label.position = Vector2(38, 0)
	cost_label.size = Vector2(42, cost_size.y)
	cost_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cost_badge.add_child(cost_label)
	body.add_child(cost_badge)

	# "출전중" 태그(우상단, 소환 시에만 표시).
	var tag := Panel.new()
	tag.position = Vector2(CARD_W - 112.0, CARD_PAD + 4.0)
	tag.size = Vector2(100, 36)
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.add_theme_stylebox_override("panel", _panel_style(hero.color.lightened(0.28), 12))
	tag.visible = false
	var tag_label := HudTheme.label("출전중", 22, Color(0.12, 0.14, 0.10), 0)
	tag_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tag_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tag_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.add_child(tag_label)
	body.add_child(tag)

	# 카드 전체를 덮는 투명 탭 버튼. 비활성 중에도 카드 영역의 입력을 소비해 hop 오발을 막는다.
	var btn := Button.new()
	btn.flat = true
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_filter = Control.MOUSE_FILTER_STOP
	btn.disabled = true  # starts locked; _apply_card_state re-enables by summon/affordability state
	btn.size = root.size
	btn.custom_minimum_size = root.size
	var empty := StyleBoxEmpty.new()
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		btn.add_theme_stylebox_override(st, empty)
	btn.pressed.connect(func() -> void:
		if not MERCENARY_CARDS_ENABLED or _paused:
			return  # Hud is PROCESS_MODE_ALWAYS — don't toggle escorts on a paused game (swipes are gated the same way)
		AudioManager.sfx("button")
		hero_summon_toggled.emit(index))
	root.add_child(btn)

	return {"root": root, "body": body, "tag": tag, "button": btn, "color": hero.color,
		"index": index, "cost": hero.cost}

# 포트레이트 holder: 영웅색 진한 배경 + (있으면)포트레이트 PNG, 없으면 역할 아이콘 벡터.
func _build_portrait(hero, pos: Vector2, dim: Vector2) -> Control:
	var holder := Control.new()
	holder.position = pos
	holder.size = dim
	holder.clip_contents = true
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := Panel.new()
	bg.size = dim
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.add_theme_stylebox_override("panel", _panel_style(hero.color.darkened(0.55), 14))
	holder.add_child(bg)
	if hero.portrait_path != "" and ResourceLoader.exists(hero.portrait_path):
		var tex = load(hero.portrait_path)
		if tex is Texture2D:
			var tr := TextureRect.new()
			tr.texture = tex
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tr.size = dim
			tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			holder.add_child(tr)
			return holder
	var icon := HudTheme.role_icon(hero.role_icon, 56.0)
	icon.position = dim * 0.5
	holder.add_child(icon)
	return holder

# 카드 배경 스타일: 소환 중이면 밝은 영웅색 테두리(굵게), 평소엔 어둡고 가는 테두리.
func _card_style(color: Color, summoned: bool) -> StyleBoxFlat:
	if summoned:
		return _panel_style(color.darkened(0.20), 20, color.lightened(0.40), 6)
	return _panel_style(color.darkened(0.42), 20, color.darkened(0.05), 3)

func _apply_card_state(card: Dictionary, summoned: bool) -> void:
	var body: Panel = card["body"]
	if not is_instance_valid(body):
		return
	var active := summoned and MERCENARY_CARDS_ENABLED
	# Affordability lock follows the DISPLAYED balance by design: during coin-fly FX the
	# logical _coins can briefly exceed the label, and the card must unlock the moment
	# the number the player SEES reaches the cost (GameManager's logical gate stays as
	# the backstop). A summoned card is ALWAYS tappable so it can be dismissed even
	# after a purchase drops the balance below its own cost.
	var unlocked := MERCENARY_CARDS_ENABLED and (summoned or _display_coins >= int(card["cost"]))
	body.add_theme_stylebox_override("panel", _card_style(card["color"], active))
	body.position.y = 0.0 if active else CARD_RAISE
	body.modulate = Color.WHITE if unlocked else DISABLED_CARD_MODULATE
	var tag = card["tag"]
	if is_instance_valid(tag):
		tag.visible = active
	var btn: Button = card["button"]
	if is_instance_valid(btn):
		# Locked cards keep MOUSE_FILTER_STOP: a disabled button still consumes the tap,
		# so card-area mistaps never leak into the board hop gesture layer.
		btn.disabled = not unlocked

func _apply_summoned_states() -> void:
	for card in _cards:
		_apply_card_state(card, _summoned.has(card["index"]))

# GameManager가 현재 살아있는 호위 집합({index: true})을 통보 → 카드 강조 동기화.
func set_summoned(summoned: Dictionary) -> void:
	_summoned = summoned.duplicate()
	_apply_summoned_states()

func hero_card_count() -> int:
	return _cards.size()

func mercenary_cards_enabled() -> bool:
	return MERCENARY_CARDS_ENABLED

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
	_display_coins = n
	_apply_summoned_states()  # card affordability lock keys off the displayed balance (no polling)

# ── Coin pickup FX (cashwalk-style fly-to-pill burst) ──────────────────────
# play_coin_burst: spawn `count` small coins at screen position `from`, pop them
# outward, then fly each one (staggered) along a quadratic bezier arc into the
# top-right coin pill. `on_first_arrival` fires exactly once when the FIRST coin
# lands — GameManager uses it to bump the label and play the reward chime, so the
# number ticks up the moment a coin visually hits the pill (not at kill time).
func play_coin_burst(from: Vector2, count: int, on_first_arrival: Callable) -> void:
	if not is_instance_valid(_fx_layer):
		return
	# Capture the pill center ONCE at spawn: flights last <1s and safe margins do
	# not shift mid-flight, so re-reading the rect per arrival is pointless work.
	var target := _coin_pill_center()
	var state := {"first": true}
	for i in maxi(count, 1):
		_launch_coin(from, target, i, state, on_first_arrival)

func _coin_pill_center() -> Vector2:
	if is_instance_valid(_coin_pill):
		return _coin_pill.get_global_rect().get_center()
	return Vector2(GameConfig.DESIGN_WIDTH - 260.0, 110.0)  # sane fallback near the pill's usual spot

# One coin: pop outward (QUAD out + a little spin) -> stagger -> ease-in bezier
# flight (scale 1.0 -> 0.7) -> arrival. The tween is bound to the coin node, so if
# the coin is freed early (HUD teardown) the whole chain dies with it; callbacks
# that outlive the coin guard with is_instance_valid.
func _launch_coin(from: Vector2, target: Vector2, index: int, state: Dictionary, on_first_arrival: Callable) -> void:
	var coin := HudTheme.coin_icon(from, 14.0)
	coin.add_child(HudTheme.disc(-5.0, -6.0, 4.0, Color(1.0, 0.97, 0.82)))  # off-center glint so the spin reads
	coin.scale = Vector2.ZERO
	_fx_layer.add_child(coin)
	var pop := from + Vector2.from_angle(randf() * TAU) * randf_range(
		GameConfig.COIN_FX_POP_RADIUS_MIN, GameConfig.COIN_FX_POP_RADIUS_MAX)
	# Quadratic bezier control point: midpoint pushed sideways (alternating per coin)
	# so the flock arcs into the pill instead of beelining.
	var side := 1.0 if (index % 2) == 0 else -1.0
	var ctrl := pop.lerp(target, 0.5) \
		+ (target - pop).orthogonal().normalized() * ((target - pop).length() * GameConfig.COIN_FX_ARC_FRAC * side)
	var tw := coin.create_tween()
	tw.tween_property(coin, "position", pop, GameConfig.COIN_FX_POP_TIME) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(coin, "scale", Vector2.ONE, GameConfig.COIN_FX_POP_TIME) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(coin, "rotation", randf_range(-1.6, 1.6), GameConfig.COIN_FX_POP_TIME)
	tw.tween_interval(0.02 + float(index) * GameConfig.COIN_FX_STAGGER)
	tw.tween_method(_coin_flight_step.bind(coin, pop, ctrl, target), 0.0, 1.0, GameConfig.COIN_FX_FLY_TIME) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(_finish_coin.bind(coin, state, on_first_arrival))

# Flight interpolator (t is already eased by the tween): quadratic bezier position
# plus a shrink to 0.7 as the coin "drops into" the pill.
func _coin_flight_step(t: float, coin: Node2D, pop: Vector2, ctrl: Vector2, target: Vector2) -> void:
	if not is_instance_valid(coin):
		return
	coin.position = pop.lerp(ctrl, t).lerp(ctrl.lerp(target, t), t)
	coin.scale = Vector2.ONE * lerpf(1.0, 0.7, t)

func _finish_coin(coin: Node2D, state: Dictionary, on_first_arrival: Callable) -> void:
	if is_instance_valid(coin):
		coin.queue_free()
	AudioManager.sfx("coin_tick", 0.12, 1.0, GameConfig.COIN_FX_TICK_DB)  # quiet varied tick per landing
	if state.get("first", false):
		state["first"] = false
		if on_first_arrival.is_valid():
			on_first_arrival.call()  # GameManager: label bump + full pill punch + chime
	else:
		punch_coin_pill(0.45)  # follow-up coins keep the pill alive with micro punches

# Pill punch: center-pivot scale 1.0 -> (1 + 0.22*strength) -> 1.0 with TRANS_BACK,
# plus an over-unity gold flash on the label (clamps to bright yellow, reads as a glint).
func punch_coin_pill(strength: float = 1.0) -> void:
	if not is_instance_valid(_coin_pill):
		return
	if _pill_punch_tween != null and _pill_punch_tween.is_valid():
		_pill_punch_tween.kill()
	_coin_pill.scale = Vector2.ONE
	var peak := 1.0 + 0.22 * clampf(strength, 0.0, 2.0)
	_pill_punch_tween = create_tween()
	_pill_punch_tween.tween_property(_coin_pill, "scale", Vector2.ONE * peak, 0.07) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_pill_punch_tween.tween_property(_coin_pill, "scale", Vector2.ONE, 0.18) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if is_instance_valid(_coin_label):
		if _pill_flash_tween != null and _pill_flash_tween.is_valid():
			_pill_flash_tween.kill()
		_coin_label.modulate = Color(1.9, 1.75, 1.1)
		_pill_flash_tween = create_tween()
		_pill_flash_tween.tween_property(_coin_label, "modulate", Color.WHITE, 0.3)

# Floating reward text ("+1") at the kill's screen position: rises and fades out.
func show_coin_float_text(from: Vector2, text: String = "+1") -> void:
	if not is_instance_valid(_fx_layer):
		return
	var l := HudTheme.label(text, 46, Color(1.0, 0.88, 0.35))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size = Vector2(160, 60)
	l.position = from - Vector2(80.0, 92.0)  # centered above the kill point
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx_layer.add_child(l)
	var tw := l.create_tween()
	tw.tween_property(l, "position:y", l.position.y - GameConfig.COIN_FX_FLOAT_RISE, GameConfig.COIN_FX_FLOAT_TIME) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(l, "modulate:a", 0.0, GameConfig.COIN_FX_FLOAT_TIME) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(l.queue_free)

# Selftest accessor: live coin-FX node count (coins + float labels).
func coin_fx_node_count() -> int:
	return _fx_layer.get_child_count() if is_instance_valid(_fx_layer) else 0

# 중앙 결과 오버레이를 코드-빌드한다: 딤 배경(풀스크린) + 중앙 패널(타이틀·요약·버튼 2개).
# 트리 최상단(마지막 자식)이라 상단바·카드 위에 뜬다. 배경은 mouse_filter STOP이라 게임오버 화면
# 탭이 보드 제스처(_unhandled_input)로 새지 않는다. process_mode ALWAYS로 일시정지 중에도 눌린다.
func _build_result_overlay() -> void:
	var overlay := Control.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP  # swallow taps so they don't fall through to the board gesture layer
	overlay.process_mode = Node.PROCESS_MODE_ALWAYS   # stays clickable even if the tree is paused
	overlay.visible = false
	add_child(overlay)
	_result_overlay = overlay

	var backdrop := ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.04, 0.05, 0.08, 0.72)  # dim scrim also covers any lingering actors
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.add_child(backdrop)

	var panel_w := 760.0
	var panel_h := 560.0
	var panel := Panel.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -panel_w * 0.5
	panel.offset_top = -panel_h * 0.5
	panel.offset_right = panel_w * 0.5
	panel.offset_bottom = panel_h * 0.5
	panel.add_theme_stylebox_override("panel", _panel_style(Color(0.12, 0.14, 0.20, 0.98), 28, Color(1, 1, 1, 0.12), 3))
	overlay.add_child(panel)
	_result_panel = panel

	_result_title_label = _label("", 72, Color(0.98, 0.99, 0.95))
	_result_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_title_label.position = Vector2(0, 52)
	_result_title_label.size = Vector2(panel_w, 108)
	panel.add_child(_result_title_label)

	_result_summary_label = _label("", 40, Color(0.86, 0.90, 0.96))
	_result_summary_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_summary_label.position = Vector2(0, 196)
	_result_summary_label.size = Vector2(panel_w, 60)
	panel.add_child(_result_summary_label)

	# 패배 사유 한 줄(요약 아래, 버튼 위). 승리/사유 없음이면 숨긴다.
	_result_detail_label = _label("", 30, Color(0.90, 0.82, 0.78))
	_result_detail_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_detail_label.position = Vector2(0, 254)
	_result_detail_label.size = Vector2(panel_w, 44)
	_result_detail_label.visible = false
	panel.add_child(_result_detail_label)

	var btn_w := 560.0
	var btn_x := (panel_w - btn_w) * 0.5
	# 승리 + 다음 스테이지 존재 시에만 보이는 1차 CTA(밝은 녹색). show_result가 표시/배치.
	_result_next_btn = _result_button(GameConfig.TEXT_NEXT_STAGE, Color(0.24, 0.68, 0.40))
	_result_next_btn.position = Vector2(btn_x, RESULT_BTN_TOP)
	_result_next_btn.size = Vector2(btn_w, RESULT_BTN_H)
	_result_next_btn.visible = false
	_result_next_btn.pressed.connect(func() -> void:
		AudioManager.sfx("button")
		next_stage_pressed.emit())
	panel.add_child(_result_next_btn)

	_result_retry_btn = _result_button("다시 하기", Color(0.28, 0.62, 0.34))
	_result_retry_btn.position = Vector2(btn_x, RESULT_BTN_TOP)
	_result_retry_btn.size = Vector2(btn_w, RESULT_BTN_H)
	_result_retry_btn.pressed.connect(func() -> void:
		AudioManager.sfx("button")
		retry_pressed.emit())
	panel.add_child(_result_retry_btn)

	_result_menu_btn = _result_button("스테이지 선택", Color(0.30, 0.36, 0.52))
	_result_menu_btn.position = Vector2(btn_x, RESULT_BTN_TOP + RESULT_BTN_STEP)
	_result_menu_btn.size = Vector2(btn_w, RESULT_BTN_H)
	_result_menu_btn.pressed.connect(func() -> void:
		AudioManager.sfx("button")
		menu_pressed.emit())
	panel.add_child(_result_menu_btn)

# 결과 오버레이용 실체 버튼(영웅색 배경 + 눌림 상태). 카드 위 투명 버튼과 달리 CTA라 배경을 준다.
func _result_button(text: String, bg: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 44)
	b.add_theme_color_override("font_color", Color(0.98, 0.99, 0.95))
	b.add_theme_stylebox_override("normal", _panel_style(bg, 18))
	b.add_theme_stylebox_override("hover", _panel_style(bg.lightened(0.10), 18))
	b.add_theme_stylebox_override("pressed", _panel_style(bg.darkened(0.12), 18))
	b.add_theme_stylebox_override("focus", _panel_style(bg, 18))
	return b

# detail: 패배 사유 한 줄(빈 문자열 = 숨김, 승리 경로 기본값).
# show_next: 승리 + 다음 스테이지가 존재할 때 true — "다음 스테이지" 1차 CTA를 버튼 스택
# 맨 위에 추가한다(마지막 스테이지/패배에서는 기존 2버튼 배치 그대로).
func show_result(title: String, color: Color, score: int = -1, coins: int = 0, best: int = 0,
		detail: String = "", show_next: bool = false) -> void:
	if score >= 0:
		_last_result_summary = "거리 %d  ·  코인 %d  ·  최고 %d" % [score, coins, best]
	else:
		_last_result_summary = ""
	if is_instance_valid(_result_title_label):
		_result_title_label.text = title
		_result_title_label.add_theme_color_override("font_color", color)
	if is_instance_valid(_result_summary_label):
		_result_summary_label.text = _last_result_summary
	if is_instance_valid(_result_detail_label):
		_result_detail_label.text = detail
		_result_detail_label.visible = detail != ""
	_layout_result_buttons(show_next)
	if is_instance_valid(_result_overlay):
		_result_overlay.visible = true

# 보이는 버튼(다음?·다시·선택)을 위에서 아래로 쌓고 패널 높이를 스택에 맞춘다.
func _layout_result_buttons(show_next: bool) -> void:
	if not (is_instance_valid(_result_next_btn) and is_instance_valid(_result_retry_btn)
			and is_instance_valid(_result_menu_btn) and is_instance_valid(_result_panel)):
		return
	_result_next_btn.visible = show_next
	var stack: Array = []
	if show_next:
		stack.append(_result_next_btn)
	stack.append(_result_retry_btn)
	stack.append(_result_menu_btn)
	var y := RESULT_BTN_TOP
	for b in stack:
		(b as Button).position.y = y
		y += RESULT_BTN_STEP
	var panel_h := y - RESULT_BTN_STEP + RESULT_BTN_H + RESULT_PANEL_PAD
	_result_panel.offset_top = -panel_h * 0.5
	_result_panel.offset_bottom = panel_h * 0.5

func hide_result() -> void:
	_last_result_summary = ""
	if is_instance_valid(_result_overlay):
		_result_overlay.visible = false

func result_visible() -> bool:
	return is_instance_valid(_result_overlay) and _result_overlay.visible

func result_summary_text() -> String:
	return _last_result_summary

func result_detail_text() -> String:
	return _result_detail_label.text if is_instance_valid(_result_detail_label) else ""

# 결과 버튼 접근자(headless 셀프테스트가 pressed 시그널을 직접 쏘아 시그널 배선을 검증).
func result_retry_button() -> Button:
	return _result_retry_btn

func result_menu_button() -> Button:
	return _result_menu_btn

func result_next_button() -> Button:
	return _result_next_btn

# ── 첫 실행 온보딩 힌트 ─────────────────────────────────────────
# 스와이프 조작 힌트 + 목표 한 줄. GameManager가 스테이지1 최초 진입에서 show를 부르고,
# 첫 자발 hop(Player.hopped) 또는 ONBOARD_HINT_SECONDS 타임아웃에 dismiss된다.
# 계약: 모든 노드 MOUSE_FILTER_IGNORE — 입력을 절대 소비하지 않는다(제스처/버튼 무영향).
func show_onboarding_hint() -> void:
	if is_instance_valid(_onboard_root):
		return
	_onboard_dismissed = false
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_onboard_root = root

	# 중앙 아래(액션 밴드 밑, 영웅 카드 위)에 반투명 패널 + 두 줄 텍스트.
	var panel_w := 640.0
	var panel_h := 168.0
	var panel := Panel.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -panel_w * 0.5
	panel.offset_right = panel_w * 0.5
	panel.offset_top = 210.0   # 화면 중앙보다 살짝 아래(마차·용사를 가리지 않게)
	panel.offset_bottom = 210.0 + panel_h
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _panel_style(Color(0.0, 0.0, 0.0, 0.55), 24, Color(1, 1, 1, 0.14), 2))
	root.add_child(panel)

	var drag := _label(GameConfig.TEXT_DRAG_HINT, 42, Color(0.98, 0.99, 0.95))
	drag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	drag.position = Vector2(0, 28)
	drag.size = Vector2(panel_w, 56)
	drag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(drag)

	var goal := _label(GameConfig.TEXT_GOAL_HINT, 30, Color(1, 0.9, 0.55))
	goal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	goal.position = Vector2(0, 96)
	goal.size = Vector2(panel_w, 44)
	goal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(goal)

	# 타임아웃 자동 해제(첫 hop이 먼저 오면 dismiss가 선행 — 이중 해제는 가드됨).
	get_tree().create_timer(GameConfig.ONBOARD_HINT_SECONDS).timeout.connect(dismiss_onboarding_hint)

# 짧은 페이드아웃 후 해제. 즉시 "보이지 않음" 상태로 전환(onboarding_visible false) —
# 트윈은 잔상 처리일 뿐이라 헤드리스/동기 검증이 결정적이다.
func dismiss_onboarding_hint() -> void:
	if _onboard_dismissed or not is_instance_valid(_onboard_root):
		return
	_onboard_dismissed = true
	var root := _onboard_root
	_onboard_root = null
	var tw := root.create_tween()
	tw.tween_property(root, "modulate:a", 0.0, 0.35)
	tw.tween_callback(root.queue_free)

func onboarding_visible() -> bool:
	return is_instance_valid(_onboard_root) and not _onboard_dismissed
