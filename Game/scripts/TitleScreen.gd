extends CanvasLayer

# 타이틀 화면. 게임명 + START + 사운드 토글. 인게임 HUD 톤(MenuUI)으로 통일.
# 로비 BGM을 재생한다(게임 진입 시 AudioManager가 gameplay로 교체).

var _sound_btn: Button

func _ready() -> void:
	AudioManager.play_bgm("lobby")
	MenuUI.gradient_bg(self, Color(0.20, 0.34, 0.46), Color(0.52, 0.68, 0.52))

	# 게임명(2단) + 부제.
	var title := MenuUI.label("길건너용사들", 132, Color(1, 0.95, 0.66))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	title.offset_top = 430
	title.offset_bottom = 620
	add_child(title)

	var subtitle := MenuUI.label("메그러스스토리", 56, Color(0.92, 0.96, 1.0, 0.92))
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	subtitle.offset_top = 640
	subtitle.offset_bottom = 720
	add_child(subtitle)

	# 최고 기록 표시(있으면).
	var best := SaveManager.get_best()
	if best > 0:
		var best_lbl := MenuUI.label("⚔ BEST %d" % best, 44, Color(1, 0.88, 0.5))
		best_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		best_lbl.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		best_lbl.offset_top = 760
		best_lbl.offset_bottom = 820
		add_child(best_lbl)

	# START
	var start := MenuUI.button(self, "START", 70, MenuUI.GREEN)
	start.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	start.offset_left = -300
	start.offset_right = 300
	start.offset_top = 80
	start.offset_bottom = 220
	start.pressed.connect(func() -> void:
		AudioManager.sfx("button")
		get_tree().change_scene_to_file("res://StageSelect.tscn"))

	# 인게임 레벨 에디터 — levels.json 수치/파괴다리 편집, 저장, 플레이테스트.
	var editor := MenuUI.button(self, "LEVEL EDITOR", 44, MenuUI.AMBER)
	editor.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	editor.offset_left = -260
	editor.offset_right = 260
	editor.offset_top = 250
	editor.offset_bottom = 350
	editor.pressed.connect(func() -> void:
		AudioManager.sfx("button")
		get_tree().change_scene_to_file("res://LevelEditor.tscn"))

	# KIT CRASH!! — 캔버스 미니게임(자전거 충돌 발사) 진입.
	var kit := MenuUI.button(self, "KIT CRASH!!", 44, MenuUI.BLUE)
	kit.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	kit.offset_left = -260
	kit.offset_right = 260
	kit.offset_top = 370
	kit.offset_bottom = 470
	kit.pressed.connect(func() -> void:
		AudioManager.sfx("button")
		get_tree().change_scene_to_file("res://KitCrash.tscn"))

	# 사운드 토글(우상단).
	_sound_btn = MenuUI.button(self, _sound_glyph(), 34, MenuUI.BLUE)
	_sound_btn.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_sound_btn.offset_left = -330
	_sound_btn.offset_right = -40
	_sound_btn.offset_top = 50
	_sound_btn.offset_bottom = 150
	_sound_btn.pressed.connect(_toggle_sound)

func _sound_glyph() -> String:
	# BGM과 SFX를 함께 제어하므로 전체 사운드 상태로 표기한다.
	return "SOUND OFF" if AudioManager.is_muted() else "SOUND ON"

func _toggle_sound() -> void:
	AudioManager.toggle_muted()
	AudioManager.sfx("button")
	_sound_btn.text = _sound_glyph()
	if not AudioManager.is_muted():
		AudioManager.play_bgm("lobby")
