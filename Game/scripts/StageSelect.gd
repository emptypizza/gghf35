extends CanvasLayer

# 스테이지 선택. StageState의 스테이지 목록을 카드로 보여주고, SaveManager의 해금
# 상태에 따라 잠금/해제한다. 선택 시 StageState.select() 후 Main으로 전환.
# 비주얼은 인게임 HUD와 같은 따뜻한 팔레트·라운드 패널·아웃라인 텍스트로 통일(MenuUI).

func _ready() -> void:
	get_tree().paused = false  # 방어: 어떤 경로로든 멈춘 트리로 진입해도 여기서 확실히 해제
	AudioManager.play_bgm("lobby")
	MenuUI.gradient_bg(self, Color(0.18, 0.30, 0.20), Color(0.40, 0.58, 0.42))

	MenuUI.heading(self, "스테이지 선택", 130)

	# 상단 진행 요약(최고 기록 / 누적 코인).
	var summary := MenuUI.label("BEST %d        코인 %d" % [SaveManager.get_best(), SaveManager.get_total_coins()], 40, Color(1, 0.92, 0.6))
	summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	summary.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	summary.offset_top = 250
	summary.offset_bottom = 310
	add_child(summary)

	# 레벨이 10개(levels.json)라 한 줄 세로 나열이 화면을 넘친다 → 2열 그리드.
	# 행 높이는 레벨 수에 맞춰 적응(하단 back 버튼 영역은 침범하지 않는다).
	var unlocked := SaveManager.get_unlocked_stage()
	var n := StageState.count()
	var rows := int(ceil(float(n) / 2.0))
	var top := 440.0
	var avail := float(GameConfig.DESIGN_HEIGHT) - top - 240.0  # 하단 back 버튼 여유
	var row_h := minf(280.0, avail / maxf(float(rows), 1.0))
	for i in n:
		var col := i % 2
		var row := i / 2
		_make_stage_card(i, i <= unlocked, col, top + float(row) * row_h, row_h - 26.0)

	var back := MenuUI.button(self, "◀ 타이틀", 44, MenuUI.BLUE)
	# Center-bottom anchors: a fixed 400px-wide button stays horizontally centered
	# on any canvas width (aspect="expand" can make the canvas wider than 1080).
	back.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	back.offset_left = -430
	back.offset_right = -30
	back.offset_top = -180
	back.offset_bottom = -80
	back.pressed.connect(func() -> void:
		AudioManager.sfx("button")
		get_tree().change_scene_to_file("res://Title.tscn"))

	var editor := MenuUI.button(self, "레벨 에디터", 44, MenuUI.AMBER)
	editor.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	editor.offset_left = 30
	editor.offset_right = 430
	editor.offset_top = -180
	editor.offset_bottom = -80
	editor.pressed.connect(func() -> void:
		AudioManager.sfx("button")
		get_tree().change_scene_to_file("res://LevelEditor.tscn"))

func _make_stage_card(index: int, unlocked: bool, col: int, y: float, card_h: float) -> void:
	# 2열 그리드 카드: 디자인 폭 1080 기준 좌우 여백 60, 열 간격 40 → 카드 폭 460.
	# Center-top anchors keep the grid centered when aspect="expand" widens the canvas
	# beyond 1080 (tablet portrait, desktop resize); offsets are relative to center x=540.
	var btn := Button.new()
	btn.disabled = not unlocked
	btn.clip_text = true
	var label := "%d. %s" % [index + 1, StageState.stage_name(index)]
	if not unlocked:
		label = "%d. [잠김] %s" % [index + 1, StageState.stage_name(index)]
	btn.text = label
	btn.add_theme_font_size_override("font_size", 40)
	btn.add_theme_color_override("font_color", Color(0.98, 0.98, 0.92))
	btn.add_theme_color_override("font_disabled_color", Color(0.7, 0.72, 0.68))
	var base := MenuUI.GREEN if unlocked else Color(0.30, 0.34, 0.30)
	btn.add_theme_stylebox_override("normal", MenuUI.box(base, 26, Color(1, 1, 1, 0.5), 4))
	btn.add_theme_stylebox_override("hover", MenuUI.box(base.lightened(0.1), 26, Color(1, 1, 1, 0.7), 4))
	btn.add_theme_stylebox_override("pressed", MenuUI.box(base.darkened(0.15), 26))
	btn.add_theme_stylebox_override("disabled", MenuUI.box(Color(0.24, 0.28, 0.24, 0.9), 26, Color(0.5, 0.5, 0.5, 0.4), 3))
	btn.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	btn.offset_left = -480.0 + float(col) * 500.0  # design-1080: 60 + col*500, re-centered
	btn.offset_right = btn.offset_left + 460.0
	btn.offset_top = y
	btn.offset_bottom = y + card_h
	if unlocked:
		btn.pressed.connect(func() -> void:
			AudioManager.sfx("button")
			StageState.select(index)
			get_tree().change_scene_to_file("res://Main.tscn"))
	add_child(btn)
