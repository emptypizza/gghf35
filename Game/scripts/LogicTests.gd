extends Node

var _fail := 0

func _ready() -> void:
	# StepToward: 대각선 절대 없음(둘 중 한 축만 ±1)
	_check("step-diag-x-major", GridUtil.step_toward(Vector2i(0, 0), Vector2i(3, 1)) == Vector2i(1, 0))
	_check("step-diag-z-major", GridUtil.step_toward(Vector2i(0, 0), Vector2i(1, 3)) == Vector2i(0, 1))
	_check("step-neg", GridUtil.step_toward(Vector2i(5, 5), Vector2i(5, 2)) == Vector2i(0, -1))
	_check("step-same", GridUtil.step_toward(Vector2i(2, 2), Vector2i(2, 2)) == Vector2i.ZERO)

	# cell_to_world / world_to_cell 왕복
	var w := GridUtil.cell_to_world(3, 7, 0.5)
	_check("cell2world-x", is_equal_approx(w.x, 3.0))
	_check("cell2world-z", is_equal_approx(w.z, 7.0))
	_check("world2cell", GridUtil.world_to_cell(w) == Vector2i(3, 7))

	# 경계 클램프
	_check("clamp-col", GridUtil.clamp_col(99) == GridUtil.COLS - 1 and GridUtil.clamp_col(-5) == 0)
	_check("clamp-row", GridUtil.clamp_row(99) == GridUtil.ROWS - 1 and GridUtil.clamp_row(-5) == 0)

	# LaneConfig: 시작/포탈 안전지대는 항상 잔디(물 아님)
	_check("lane-start-safe", not LaneConfig.is_water(0) and not LaneConfig.is_water(2))
	_check("lane-goal-safe", not LaneConfig.is_water(GridUtil.ROWS - 1))
	# 강 밴드는 물, 그 사이 잔디는 물 아님
	_check("lane-river", LaneConfig.is_water(6) and LaneConfig.is_water(17))
	_check("lane-nonriver", not LaneConfig.is_water(10))
	# 다리: 중앙 칸은 안전, 가장자리 강 칸은 익사
	var c := LaneConfig.bridge_center()
	_check("bridge-center-safe", not LaneConfig.is_drown_cell(c, 6))
	_check("bridge-edge-drown", LaneConfig.is_drown_cell(0, 6))
	# 잔디 행은 어떤 칸도 익사 아님
	_check("grass-no-drown", not LaneConfig.is_drown_cell(0, 10) and not LaneConfig.is_drown_cell(c, 10))
	# 통나무 래핑: +방향 통나무가 우측 경계를 넘으면 좌측으로 재진입
	var lg := Log.new()
	lg.init(6, 1, 2.0, 2.6, float(GridUtil.COLS - 1) + 5.0)
	lg._process(0.001)
	_check("log-wrap", lg.position.x < 0.0)
	lg.free()

	# 통나무 커버 판정 + 드리프트 부호
	var lg2 := Log.new()
	lg2.init(6, 1, 1.5, 2.6, 5.0)  # x=5 중앙, 길이 2.6(반=1.3, 여유 0.15)
	_check("log-cover-center", lg2.covers_x(5.0))
	_check("log-cover-edge", lg2.covers_x(5.0 + 1.3))
	_check("log-cover-far-no", not lg2.covers_x(5.0 + 2.0))
	_check("log-drift-pos", lg2.drift_dx(1.0) > 0.0)
	lg2.dir = -1
	_check("log-drift-neg", lg2.drift_dx(1.0) < 0.0)
	lg2.free()

	# 강 레인: 방향 교차 + 속도 양수
	_check("river-dir-alt", LaneConfig.river_dir(6) == 1 and LaneConfig.river_dir(7) == -1)
	_check("river-speed-pos", LaneConfig.river_speed(6) >= 1.0 and LaneConfig.river_speed(17) >= 1.0)

	# 익사 셀: 강의 비-다리 칸만(양쪽 강 밴드), 다리 칸은 안전
	var bc := LaneConfig.bridge_center()
	_check("drown-river-noncenter", LaneConfig.is_drown_cell(2, 6) and LaneConfig.is_drown_cell(GridUtil.COLS - 1, 17))
	_check("drown-bridge-safe", not LaneConfig.is_drown_cell(bc, 6) and not LaneConfig.is_drown_cell(bc, 17))

	# 지상 적 물 우회: 앞에 강이 있으면 다리로 돌아간다(비행 적은 직진).
	_check("river-between-true", LaneConfig.river_between(3, 12) and not LaneConfig.river_between(8, 12))
	# (2,5)→(2,12): 그리디는 z로 강에 직진하지만 지상 스텝은 다리 열로 수평 우회.
	_check("ground-detours-at-river",
		LaneConfig.ground_step(Vector2i(2, 5), Vector2i(2, 12)) == Vector2i(1, 0)
		and GridUtil.step_toward(Vector2i(2, 5), Vector2i(2, 12)) == Vector2i(0, 1))
	# 같은 강 행의 다리 위에서 좌우 이동은 진동 없이 수평 스텝(advisor 지적).
	_check("ground-bridge-same-row",
		LaneConfig.ground_step(Vector2i(8, 6), Vector2i(10, 6)) == Vector2i(1, 0)
		and LaneConfig.ground_step(Vector2i(10, 6), Vector2i(8, 6)) == Vector2i(-1, 0))
	# 강 아래에서 위 성배까지 시뮬레이션: 익사 칸을 한 번도 밟지 않고 도달.
	var gpath := Vector2i(2, 3)
	var greached := false
	var gdrowned := false
	for _gi in range(400):
		var gs := LaneConfig.ground_step(gpath, Vector2i(2, 12))
		if gs == Vector2i.ZERO:
			greached = true
			break
		gpath += gs
		if LaneConfig.is_drown_cell(gpath.x, gpath.y):
			gdrowned = true
			break
	_check("ground-routes-around-water", greached and not gdrowned)

	# 일반 몬스터 스프라이트 시트 4종이 모두 존재하고 Texture2D로 로드되는지
	var spr_ok := Enemy.GEN_SHEETS.size() == 4
	for p in Enemy.GEN_SHEETS:
		var tex: Texture2D = load(p) if ResourceLoader.exists(p) else null
		if tex == null:
			spr_ok = false
	_check("enemy-sprites-load", spr_ok)

	# 주인공 4방향 빌보드 스프라이트(front/back/left/right)가 모두 존재·로드되는지
	var knight_ok := Player.KNIGHT_TEX.size() == 4
	for d in Player.KNIGHT_TEX.keys():
		var ktex: Texture2D = load(Player.KNIGHT_TEX[d]) if ResourceLoader.exists(Player.KNIGHT_TEX[d]) else null
		if ktex == null:
			knight_ok = false
	_check("knight-sprites-load", knight_ok)

	# 주먹밥 슬라임 절차 복셀 glb(tools/build_slime_glb.gd → glbs/slime.glb): SPECIES의 slime
	# 슬롯이 3D로 뜨는 경로를 검증한다 — CharacterMesh.build 정규화 + 색 아틀라스 텍스처 재질
	# (임포트 산출물. 정점색은 임포터가 albedo 플래그를 안 켜서 흰색으로 나온다 → 텍스처 베이크가 계약).
	# glb가 빠져도 게임은 슬라임 시트로 폴백해 안 죽지만, 테스트는 자산을 게이트한다.
	var sl := CharacterMesh.build("res://scripts/glbs/slime.glb", 0.9)
	var sl_ok := not sl.is_empty()
	var sl_tex_ok := false
	if sl_ok:
		var sl_mesh := _first_mesh_instance(sl["model"])
		if sl_mesh != null and sl_mesh.mesh != null and sl_mesh.mesh.get_surface_count() > 0:
			var sl_mat := sl_mesh.mesh.surface_get_material(0) as BaseMaterial3D
			# emission도 게이트: 역광 웜리프트/글린트 스파클 계약(빌더 emission 아틀라스)이
			# 임포트를 살아 나와야 한다 — albedo만 보면 emission 회귀를 놓친다.
			sl_tex_ok = sl_mat != null and sl_mat.albedo_texture != null \
					and sl_mat.emission_enabled and sl_mat.emission_texture != null
		(sl["pivot"] as Node).free()
	_check("slime-glb-loads", sl_ok)
	_check("slime-glb-textured", sl_tex_ok)

	# 파괴된 다리(스테이지별 broken_bridges): 그 강 행은 중앙 칸도 익사 칸이 되고,
	# 지상 적은 그 강을 건너지 못해 물가에서 수평 배회/대기한다. 기본값 []은 기존 동작 불변.
	var bcol := LaneConfig.bridge_center()
	_check("bridge-default-intact", not LaneConfig.is_drown_cell(bcol, 17))
	LaneConfig.broken_bridge_rows = [17, 18]
	_check("broken-bridge-drowns-center", LaneConfig.is_drown_cell(bcol, 17) and LaneConfig.is_drown_cell(bcol, 18))
	_check("broken-bridge-blocks-ground", LaneConfig.ground_step(Vector2i(bcol, 16), Vector2i(bcol, 20)) == Vector2i.ZERO)
	_check("broken-bridge-ground-sidles", LaneConfig.ground_step(Vector2i(bcol - 3, 16), Vector2i(bcol, 20)) == Vector2i(1, 0))
	_check("broken-bridge-first-band-intact", not LaneConfig.is_drown_cell(bcol, 6) and LaneConfig.ground_step(Vector2i(bcol, 5), Vector2i(bcol, 9)) == Vector2i(0, 1))
	LaneConfig.broken_bridge_rows = []

	# 레벨 JSON(levels.json): 폴백이 아닌 10+레벨이 로드되고, 스키마가 유효하며(이름·수치
	# 범위·broken_bridges는 int로 정규화된 강 행), 레벨1은 기존 동작(두 번째 강 밴드 다리
	# 파괴, spawn 3.0/max 4)을 보존한다 — 에디터(levels.html)가 내보낸 파일의 계약 게이트.
	_check("levels-json-loads", StageState.count() >= 10)
	# 스키마 검증은 단일 검증자 StageState.validate_level로 — 로드된 전 레벨이 통과해야 한다.
	var lv_ok := true
	for lv in StageState.stages():
		if StageState.validate_level(lv) != "":
			lv_ok = false
	_check("levels-schema", lv_ok)
	_check("levels-stage1-compat", Array(StageState.stages()[0].get("broken_bridges", [])) == [17, 18]
		and is_equal_approx(float(StageState.stages()[0]["spawn_interval"]), 3.0)
		and int(StageState.stages()[0]["max_enemies"]) == 4)
	# 검증자 부정 케이스: 계약 위반(빈 이름/스폰 간격 0/잔디 행(5) 다리)은 비어 있지 않은 사유를 돌려준다.
	_check("levels-validator-rejects",
		StageState.validate_level({"name": ""}) != ""
		and StageState.validate_level({"name": "x", "spawn_interval": 0.0}) != ""
		and StageState.validate_level({"name": "x", "broken_bridges": [5]}) != "")
	# 미지 필드 통과: 정규화가 알려진 6키 외 키를 보존한다(스키마 전방 호환 — 신규 필드 왕복 소실 방지).
	var lv_extra := StageState.normalized_level({"name": "미지필드", "spawn_interval": 2.0, "boss_id": "wolf_b"})
	_check("levels-unknown-key-passthrough",
		lv_extra.get("boss_id") == "wolf_b"
		and typeof(lv_extra["max_enemies"]) == TYPE_INT
		and is_equal_approx(float(lv_extra["spawn_interval"]), 2.0))

	# 절차 복셀 고블린 glb가 존재하고 CharacterMesh.build가 pivot을 돌려주는지
	var gob := CharacterMesh.build("res://scripts/glbs/goblin.glb", 1.15)
	_check("goblin-glb-builds", not gob.is_empty() and gob["pivot"] is Node3D)
	if not gob.is_empty():
		(gob["pivot"] as Node3D).free()

	# 비주얼 업그레이드: 흐르는 강 셰이더 리소스 로드 + MoveGuide reticle 빌드 확인
	_check("water-shader-loads", ResourceLoader.exists(Board.WATER_SHADER) and load(Board.WATER_SHADER) != null)
	_check("portal-shader-loads", ResourceLoader.exists(Board.PORTAL_SHADER) and load(Board.PORTAL_SHADER) != null)
	var mg := MoveGuide.new()
	add_child(mg)
	_check("moveguide-builds", mg.get_child_count() == 4)
	mg.free()

	# 영웅 로스터 데이터: 3명, 포트레이트는 빈값이거나 실제 존재, 역할 아이콘은 정의된 셋 중 하나
	var roster_ok := HeroRoster.all().size() == 3
	for h in HeroRoster.all():
		if h.portrait_path != "" and not ResourceLoader.exists(h.portrait_path):
			roster_ok = false
		if not (h.role_icon in ["sword", "heart", "staff"]):
			roster_ok = false
	_check("hero-roster-data", roster_ok)

	# Board 장식 해시 결정성: 같은 입력→같은 출력(리플레이 안정), 다른 입력→보통 다른 출력
	_check("board-hash-deterministic",
		Board._hash2(3, 7) == Board._hash2(3, 7) and Board._hash2(3, 7) != Board._hash2(4, 7))

	# HUD: 상단 점수 HUD + 하단 영웅 소환 카드 3장. 중앙 GUI/전체 프레임은 여전히 생성하지 않는다.
	var hud := Hud.new()
	add_child(hud)
	_check("hud-cards", hud.hero_card_count() == HeroRoster.count() and not hud.has_generated_frame())
	hud.set_summoned({0: true, 2: true})
	_check("hud-summon-state-api", hud.summoned_count() == 2)
	# 결과 오버레이: show_result → 실가시성 true + 요약 채움. 버튼 pressed → retry/menu 시그널 emit. hide → false.
	var res_fired := {"retry": false, "menu": false}
	hud.retry_pressed.connect(func() -> void: res_fired["retry"] = true)
	hud.menu_pressed.connect(func() -> void: res_fired["menu"] = true)
	hud.show_result("승리", Color(0.3, 0.8, 0.3), 7, 3, 9)
	_check("hud-result-shown", hud.result_visible() and hud.result_summary_text().contains("거리 7"))
	# 버튼 pressed 핸들러가 AudioManager.sfx("button")를 부른다. 종료 직전 재생을 걸면 헤드리스 오디오
	# 풀이 exit에서 스트림을 물고 놓지 않아 경고가 뜬다 — 시그널 배선만 검증하면 되므로 잠깐 뮤트한다
	# (_muted 직접 설정 → set_muted의 _persist를 피해 세이브 오염 없음).
	var prev_mute := AudioManager.is_muted()
	AudioManager._muted = true
	hud.result_retry_button().emit_signal("pressed")
	hud.result_menu_button().emit_signal("pressed")
	AudioManager._muted = prev_mute
	_check("hud-result-buttons-emit", res_fired["retry"] and res_fired["menu"])
	hud.hide_result()
	_check("hud-result-hidden", not hud.result_visible())
	# MEDIUM-UI-9 — hero card taps while paused must not fire the summon toggle (Hud is PROCESS_MODE_ALWAYS
	# so buttons still press during pause — gate on _paused like swipes). Emits normally after unpause.
	var pg_toggles := {"n": 0}
	hud.hero_summon_toggled.connect(func(_i: int) -> void: pg_toggles["n"] += 1)
	var pg_btn: Button = null
	for pg_ch in (hud._cards[0]["root"] as Control).get_children():
		if pg_ch is Button:
			pg_btn = pg_ch as Button
	var pg_prev_mute := AudioManager.is_muted()
	AudioManager._muted = true
	hud._paused = true
	pg_btn.emit_signal("pressed")
	var pg_paused_blocked: bool = pg_toggles["n"] == 0
	hud._paused = false
	pg_btn.emit_signal("pressed")
	AudioManager._muted = pg_prev_mute
	_check("hud-card-tap-paused-gated", pg_paused_blocked and pg_toggles["n"] == 1)
	hud.free()

	# Refactor helpers: central config, gesture resolver, enemy spawn fallback, water helper.
	var safe := GameConfig.safe_margins()
	_check("gameconfig-safe-margins", safe.has("top") and safe.has("bottom") and float(safe["top"]) >= 0.0)
	var tap := HudGestureInput.resolve_delta(Vector2.ZERO)
	var swipe_right := HudGestureInput.resolve_delta(Vector2(200, 0))
	_check("gesture-resolver", tap["dir"] == Vector2i(0, 1) and swipe_right["dir"] == Vector2i(-1, 0))
	var fallback := EnemySpawner.fallback_spawn_cell(Vector2i(GridUtil.COLS / 2, 0))
	_check("enemy-spawner-fallback", absi(fallback.x - GridUtil.COLS / 2) + absi(fallback.y - 0) >= GameConfig.ENEMY_MIN_SPAWN_DISTANCE)
	# 스폰 셀 물 레인 리젝트(#9b): 지상 적이 강에 스폰되면 도하 금지 가드(LaneConfig.ground_step)가
	# 무력화돼 물을 걸어서 통과한다. choose_spawn_cell/fallback_spawn_cell 모두 강(물) 행을 절대
	# 반환하지 않아야 한다. 성배를 강 밴드(6,7 / 17,18) 근처에 두어 스폰 링이 강 행을 덮게 만든 뒤 대량 표집.
	var spawn_water_ok := true
	for gcell in [Vector2i(LaneConfig.bridge_center(), 8), Vector2i(LaneConfig.bridge_center(), 16)]:
		for _si in range(200):
			var scell: Vector2i = EnemySpawner.choose_spawn_cell(gcell)
			if LaneConfig.is_water(scell.y):
				spawn_water_ok = false
	_check("spawn-cell-never-water", spawn_water_ok)
	# 폴백도 물 행을 피한다(결정론). 성배 행을 전 구간 훑어 어떤 폴백도 강에 떨어지지 않음을 단언.
	var fallback_water_ok := true
	for gz in range(GridUtil.ROWS):
		var fcell: Vector2i = EnemySpawner.fallback_spawn_cell(Vector2i(LaneConfig.bridge_center(), gz))
		if LaneConfig.is_water(fcell.y):
			fallback_water_ok = false
	_check("fallback-cell-never-water", fallback_water_ok)
	# water-knockback: 익사 직전 '마지막 안전 셀'(GameManager._player_last_safe) 추적은 직전 비-익사
	# 셀을 남겨야 한다(다리 포함). GameManager._process의 기록 규칙(not is_drown_cell일 때만 갱신)을 재현.
	var kbc := LaneConfig.bridge_center()
	var kseq: Array[Vector2i] = [Vector2i(kbc, 5), Vector2i(kbc, 6), Vector2i(2, 6)]  # 땅 → 다리(강행·안전) → 강물(익사)
	var klast: Vector2i = kseq[0]
	for kc in kseq:
		if not LaneConfig.is_drown_cell(kc.x, kc.y):
			klast = kc
	# 강물(익사 칸) 진입 시 넉백 목적지는 '직전 다리 칸'이어야 한다(아래 행 복귀가 아니라 왔던 안전 셀).
	_check("water-knockback-last-safe",
		klast == Vector2i(kbc, 6)
		and not LaneConfig.is_drown_cell(klast.x, klast.y)
		and LaneConfig.is_water(klast.y))

	# 호위(성배마차 수행원) 전투: CombatResolver.resolve_escorts. HP=ESCORT_HP, 몬스터와 부딪히면
	# 서로 1뎀. 강한 적(즉사 안 함)과 3번 부딪히면 호위 hp 3→2→1→0(사망). 잡몹은 호위 1충돌로 즉사+코인.
	var ec_grail := Grail.new()  # Enemy.init 요구(테스트 경로에선 역참조 안 함). 트리에 안 붙임.
	var ec_esc := Node3D.new()
	add_child(ec_esc)  # 트리에 넣어 global_position 유효(호위는 grail 자식이라 실게임도 global_position 사용).
	ec_esc.set_meta("hp", 3)  # GameManager.ESCORT_HP와 동일 값(스펙: 호위 기본 HP 3).
	ec_esc.position = Vector3(5.0, 0.0, 5.0)
	var ec_hits: Array = []
	var ec_kills := {"n": 0}
	var ec_on_kill := func(_p: Vector3) -> void: ec_kills["n"] += 1
	var ec_on_hit := func(_i: int, hp: int) -> void: ec_hits.append(hp)
	var ec_strong := Enemy.new()
	ec_strong.init(ec_grail, Vector2i(2, 2), 5)
	ec_strong.hp = 5
	for _n in 3:
		ec_strong.position = ec_esc.position  # 붙어 있다고 가정(넉백 무효화).
		ec_strong.stun = 0.0
		CombatResolver.resolve_escorts([ec_strong], {0: ec_esc}, ec_on_kill, ec_on_hit)
	_check("escort-dies-after-3-hits", int(ec_esc.get_meta("hp")) == 0 and ec_hits == [2, 1, 0] and ec_strong.hp == 2)
	# 잡몹(hp1)은 호위 1충돌로 즉사 + enemy_killed(코인) + 호위 -1.
	var ec_esc2 := Node3D.new()
	add_child(ec_esc2)
	ec_esc2.set_meta("hp", 3)
	ec_esc2.position = Vector3(8.0, 0.0, 8.0)
	var ec_weak := Enemy.new()
	ec_weak.init(ec_grail, Vector2i(3, 3), 1)
	ec_weak.hp = 1
	ec_weak.position = ec_esc2.position
	ec_weak.stun = 0.0
	var ec_eb: Array = [ec_weak]
	CombatResolver.resolve_escorts(ec_eb, {0: ec_esc2}, ec_on_kill, ec_on_hit)
	_check("escort-kills-weak-mob", ec_kills["n"] == 1 and ec_eb.size() == 0 and int(ec_esc2.get_meta("hp")) == 2)
	ec_strong.free()
	ec_esc.free()
	ec_esc2.free()
	ec_grail.free()

	# Core combat/drown loop: CombatResolver.resolve, Grail i-frames/drain, WaterResolver.update.
	# Follows the escort tests above (fake actors + counting callbacks). Actors go in the tree only
	# when a path needs it (Player.knockback uses create_tween; resolve reads killed enemy's
	# global_position). Grail stays out of the tree (avoid _ready mesh build) with hp set by hand.
	var cb_kills := {"n": 0}
	var cb_grail_dmg := {"n": 0}
	var cb_on_kill := func(_p: Vector3) -> void: cb_kills["n"] += 1
	var cb_on_grail := func() -> void: cb_grail_dmg["n"] += 1
	# Player must be in the tree — knockback()'s create_tween() returns null otherwise.
	var cb_player := Player.new()
	add_child(cb_player)
	var cb_grail := Grail.new()  # not in tree; hp defaults to 0.0 so set it per-test.
	cb_grail.hp = cb_grail.max_hp  # resolve() bails on a dead grail (hp<=0), so a live grail is required.

	# 1) Weak mob (hp 1) inside HIT_DISTANCE (0.6) of the player: dies, leaves the array, one kill,
	#    player knocked back one tile away from the enemy (+x enemy -> player pushed to -x).
	cb_player.position = Vector3(5.0, 0.0, 5.0)
	cb_player.cx = 5
	cb_player.cz = 5
	var cb_weak := Enemy.new()
	cb_weak.init(cb_grail, Vector2i(5, 5), 1)
	add_child(cb_weak)  # in tree so resolve's e.global_position is valid.
	cb_weak.hp = 1
	cb_weak.stun = 0.0
	cb_weak.position = Vector3(5.3, 0.0, 5.0)  # set after _ready (which overwrites position).
	var cb_arr: Array = [cb_weak]
	cb_kills["n"] = 0
	CombatResolver.resolve(cb_arr, cb_player, cb_grail, cb_on_kill, cb_on_grail)
	_check("combat-kills-weak-mob",
		cb_arr.size() == 0 and cb_kills["n"] == 1 and cb_player.cx == 4)

	# 2) Strong mob (hp 2) survives one pass at hp 1, stunned + knocked back, no kill fired.
	#    This takes the knockback branch (reads e.position, not global_position) -> no tree needed.
	cb_player.position = Vector3(5.0, 0.0, 5.0)
	cb_player.cx = 5
	cb_player.cz = 5
	var cb_strong := Enemy.new()
	cb_strong.init(cb_grail, Vector2i(5, 5), 2)
	cb_strong.hp = 2
	cb_strong.stun = 0.0
	cb_strong.position = Vector3(5.3, 0.0, 5.0)
	var cb_arr2: Array = [cb_strong]
	cb_kills["n"] = 0
	CombatResolver.resolve(cb_arr2, cb_player, cb_grail, cb_on_kill, cb_on_grail)
	_check("combat-strong-survives",
		cb_arr2.size() == 1 and cb_strong.hp == 1 and cb_strong.stun > 0.0 and cb_kills["n"] == 0)
	cb_strong.free()

	# 3) Enemy adjacent to the grail (player far away): grail_damaged fires, grail hp drops one,
	#    enemy is consumed and enemy_killed fires (current intended behavior).
	cb_player.position = Vector3(10.0, 0.0, 10.0)
	cb_player.cx = GridUtil.clamp_col(10)
	cb_player.cz = GridUtil.clamp_row(10)
	cb_grail.hp = cb_grail.max_hp
	cb_grail._invincible = 0.0
	var cb_ge := Enemy.new()
	cb_ge.init(cb_grail, Vector2i(0, 0), 1)
	add_child(cb_ge)  # in tree for resolve's e.global_position on the kill.
	cb_ge.hp = 1
	cb_ge.stun = 0.0
	cb_ge.position = Vector3(0.3, 0.0, 0.0)  # grail.position is origin; 0.3 < HIT_DISTANCE.
	var cb_arr3: Array = [cb_ge]
	cb_kills["n"] = 0
	cb_grail_dmg["n"] = 0
	CombatResolver.resolve(cb_arr3, cb_player, cb_grail, cb_on_kill, cb_on_grail)
	_check("combat-grail-hit",
		cb_grail_dmg["n"] == 1 and is_equal_approx(cb_grail.hp, float(cb_grail.max_hp) - 1.0)
		and cb_arr3.size() == 0 and cb_kills["n"] == 1)
	cb_player.free()
	cb_grail.free()

	# 4) Grail.take_damage i-frames: back-to-back calls, the second is inside the 1s invuln window
	#    so it returns false and hp only drops once.
	var gi := Grail.new()
	gi.hp = gi.max_hp
	var gi_first := gi.take_damage()
	var gi_second := gi.take_damage()
	_check("grail-iframe",
		gi_first and not gi_second and is_equal_approx(gi.hp, float(gi.max_hp) - 1.0))
	gi.free()

	# 5) Grail.drain cumulative >= max_hp: died emits exactly once, hp clamps at 0, post-death
	#    drain returns false (no re-emit).
	var gd := Grail.new()
	gd.hp = gd.max_hp
	var gd_died := {"n": 0}
	gd.died.connect(func() -> void: gd_died["n"] += 1)
	gd.drain(2.0)
	gd.drain(2.0)
	gd.drain(2.0)  # 5 -> 0, died fires here.
	var gd_after := gd.drain(1.0)  # hp already 0 -> false.
	_check("grail-drain-dies",
		gd_died["n"] == 1 and is_equal_approx(gd.hp, 0.0) and not gd_after)
	gd.free()

	# 6) WaterResolver.update live path. Player only uses ride()/is_hopping() here -> no tree needed.
	#    On a drown cell with a log covering the player's x: rides (drifts), no drown callback.
	var wp := Player.new()
	wp.cx = 2
	wp.cz = 6  # is_drown_cell(2, 6) is a non-bridge river cell.
	wp.position = Vector3(2.0, 0.0, 6.0)
	var wp_drowns := {"n": 0}
	var wp_on_drown := func(_cz: int, _d: float) -> void: wp_drowns["n"] += 1
	var wlog := Log.new()
	wlog.init(6, 1, 1.2, 2.6, 2.0)  # cz 6, centered on x=2 so covers_x(2.0).
	WaterResolver.update(wp, [wlog], 0.1, wp_on_drown)
	_check("water-ride-no-drown", wp_drowns["n"] == 0 and wp.position.x > 2.0)
	# Off any log on the same water row: drown callback fires.
	wp.position = Vector3(2.0, 0.0, 6.0)
	wp.cx = 2
	wp_drowns["n"] = 0
	WaterResolver.update(wp, [], 0.1, wp_on_drown)
	_check("water-off-log-drowns", wp_drowns["n"] == 1)
	wlog.free()
	wp.free()

	# MEDIUM-2 — chain-hop cheese guard: a voluntary hop toward an open drown cell
	# latches the swim hop-lock IMMEDIATELY (mid-air, so the chained follow-up hop
	# is refused), but the drown callback must NOT fire before touchdown — no
	# mid-air HP drain / splash.
	var hc_prev_mute := AudioManager.is_muted()
	AudioManager._muted = true  # try_hop plays the "hop" SFX — avoid the exit-time audio warning.
	var hcp := Player.new()
	add_child(hcp)  # try_hop's create_tween needs the tree.
	hcp.cx = 2
	hcp.cz = 5
	hcp.position = GridUtil.cell_to_world(2, 5, 0.0)
	hcp.try_hop(0, 1)  # hop into (2,6) = open river water outside the bridge.
	var hc_drowns := {"n": 0}
	var hc_on_drown := func(_cz: int, _d: float) -> void: hc_drowns["n"] += 1
	WaterResolver.update(hcp, [], 0.05, hc_on_drown)
	_check("water-hop-chain-drowns", hcp.is_hopping() and hcp._swimming and hc_drowns["n"] == 0)
	# Touchdown into open water: the drown flow starts only now (drain counts from
	# touchdown), and the mid-air swim latch still blocks the chained follow-up hop.
	hcp._hopping = false
	WaterResolver.update(hcp, [], 0.05, hc_on_drown)
	_check("water-hop-drains-from-touchdown", hc_drowns["n"] == 1)
	hcp.try_hop(0, 1)
	_check("water-swim-latch-blocks-chain-hop", hcp.cz == 6 and not hcp.is_hopping())
	hcp.free()
	# A hop whose destination is covered by a log takes zero drain during the hop
	# (and no latch), and at touchdown the log catches the player: the carrier
	# branch rides and releases any swim lock (log stepping stones stay intact).
	var hcp2 := Player.new()
	add_child(hcp2)
	hcp2.cx = 2
	hcp2.cz = 5
	hcp2.position = GridUtil.cell_to_world(2, 5, 0.0)
	hcp2.try_hop(0, 1)
	var hclog := Log.new()
	hclog.init(6, 1, 1.2, 2.6, 2.0)  # cz 6, centered on x=2 -> covers the landing cell (2,6).
	hc_drowns["n"] = 0
	WaterResolver.update(hcp2, [hclog], 0.05, hc_on_drown)
	_check("water-hop-to-log-safe", hc_drowns["n"] == 0 and not hcp2._swimming)
	hcp2._hopping = false
	hcp2.position = GridUtil.cell_to_world(2, 6, 0.0)
	hcp2._swimming = true  # even a stale latch must be released by the carrier branch.
	WaterResolver.update(hcp2, [hclog], 0.05, hc_on_drown)
	_check("water-hop-log-touchdown-rides",
		hc_drowns["n"] == 0 and not hcp2._swimming and hcp2.position.x > 2.0)
	hclog.free()
	hcp2.free()
	# swimming lock: hops are ignored while drowning (no chain-hop escape); once the lock releases, hopping works again.
	var swp := Player.new()
	add_child(swp)
	swp.cx = 2
	swp.cz = 6
	swp.set_swimming(true)
	swp.try_hop(0, 1)
	_check("water-swimming-blocks-hop", swp.cx == 2 and swp.cz == 6 and not swp.is_hopping())
	swp.set_swimming(false)
	swp.try_hop(0, 1)
	_check("water-rescue-unlocks-hop", swp.cz == 7 and swp.is_hopping())
	swp.free()
	# Forced drown entries never lock the hop: a log carrying the player past the
	# board edge drains (drowned callback fires) but try_hop stays available for a
	# self-rescue jump back onto the board.
	var cep := Player.new()
	add_child(cep)
	cep.cz = 6
	cep.cx = GridUtil.COLS - 1
	cep.position = Vector3(float(GridUtil.COLS - 1) + 0.58, 0.0, 6.0)  # riding at the right board edge.
	var celog := Log.new()
	celog.init(6, 1, 1.2, 2.6, float(GridUtil.COLS - 1) + 0.5)  # covers the player's x; drifting outward.
	hc_drowns["n"] = 0
	WaterResolver.update(cep, [celog], 0.05, hc_on_drown)
	_check("water-carrier-edge-drain-keeps-hop", hc_drowns["n"] == 1 and not cep._swimming)
	cep.try_hop(0, 1)
	_check("water-carrier-edge-hop-available", cep.is_hopping() and cep.cz == 7)
	celog.free()
	cep.free()
	AudioManager._muted = hc_prev_mute

	# MEDIUM-3 — knockback must never push a ground enemy onto a drown cell (open river outside the bridge)
	# (if pushed, ground_step's on-water branch would walk it across the river). Bridge cells and flying enemies unchanged.
	var kb_grail := Grail.new()  # required by Enemy.init (never dereferenced on this path). Outside the tree.
	var kbe := Enemy.new()
	kbe.init(kb_grail, Vector2i(2, 5), 1)  # outside the tree -> _ready never runs, so _flying keeps its false default.
	kbe.position = GridUtil.cell_to_world(2, 5, 0.0)  # out of tree, _ready didn't run: set the occupied position by hand.
	kbe.knockback(Vector3(0, 0, 1))        # +z = push toward the open-water side of river row 6.
	_check("knockback-no-water-for-ground", kbe._cell == Vector2i(2, 5) and kbe.stun > 0.0)
	# A cancelled knockback must never advance the enemy toward the grail: while a
	# step is in flight, _cell is already the NEXT path cell, so the cancel snaps
	# to the cell the body actually occupies instead of that destination.
	var kbe4 := Enemy.new()
	kbe4.init(kb_grail, Vector2i(2, 5), 1)  # _cell = next path cell (toward river row 6)
	kbe4.position = Vector3(2.0, 0.0, 4.2)  # body still between rows 4 and 5
	kbe4.knockback(Vector3(0, 0, 1))        # push destination (2,6) is water -> cancelled
	_check("knockback-cancel-no-forward-teleport",
		kbe4._cell == Vector2i(2, 4) and kbe4.stun > 0.0 and kbe4.position.z < 4.5)
	kbe4.free()
	var kbe2 := Enemy.new()
	kbe2.init(kb_grail, Vector2i(LaneConfig.bridge_center(), 5), 1)
	kbe2.knockback(Vector3(0, 0, 1))       # being pushed onto an intact bridge cell is fine (walkable terrain).
	_check("knockback-bridge-allowed", kbe2._cell == Vector2i(LaneConfig.bridge_center(), 6))
	var kbe3 := Enemy.new()
	kbe3.init(kb_grail, Vector2i(2, 5), 1)
	kbe3._flying = true
	kbe3.knockback(Vector3(0, 0, 1))       # flying enemies may be pushed over water (straight-over-water contract).
	_check("knockback-flying-keeps-push", kbe3._cell == Vector2i(2, 6))
	kbe.free()
	kbe2.free()
	kbe3.free()

	# LOW-5 — the strong-enemy sprite fallback must never produce a flying (bat) config (strong enemies path around water).
	# Selection is random, so sample repeatedly (the old code picked bat within 30 tries with ~99.98% probability and FAILed).
	var sf_ok := true
	for _sfi in range(30):
		var sfe := Enemy.new()
		sfe.init(kb_grail, Vector2i(0, 0), 2)
		if sfe._build_sprite(true) and sfe._flying:
			sf_ok = false
		sfe.free()
	_check("strong-fallback-never-flies", sf_ok)
	kb_grail.free()

	# MEDIUM-1 — invincibility-blink cleanup on the end freeze: freeze() forces a mid-blink _body visible and
	# clears invincibility, so the wagon never freezes while invisible (win/lose/lethal hit all go through _freeze_actors).
	var gf := Grail.new()  # outside the tree (avoids the _ready mesh build) — inject _body by hand to reproduce just the blink state.
	var gf_body := Node3D.new()
	gf._body = gf_body
	gf._invincible = 1.0
	gf_body.visible = false
	gf.freeze()
	_check("grail-freeze-restores-visibility", gf_body.visible and not gf.is_invincible())
	gf.free()
	gf_body.free()

	# LOW-7 — Player.freeze(): clears the move (Run) loop state and disables _process so no
	# in-place Run loop lingers on the results screen. freeze() also kills the in-flight movement tween so a
	# mid-hop hero cannot keep sliding across the result screen.
	var fz_prev_mute := AudioManager.is_muted()
	AudioManager._muted = true  # try_hop plays the "hop" SFX — avoid the exit-time audio warning.
	var fzp := Player.new()
	add_child(fzp)
	fzp._moving = true
	fzp.try_hop(0, 1)  # start an in-flight position tween, then freeze mid-hop.
	fzp.freeze()
	_check("player-freeze-stops-run", not fzp._moving and not fzp.is_processing()
		and fzp._move_tween != null and not fzp._move_tween.is_valid())
	fzp.free()
	AudioManager._muted = fz_prev_mute

	# LOW-4 — lethal grail hit ordering: hit/kill callbacks (sound, coin) run before died (defeat
	# handling, save commit), so the final coin is included in the commit and the SFX is not pushed after the defeat jingle.
	var od_order: Array = []
	var od_grail := Grail.new()  # outside the tree, hp 1 -> this hit is lethal.
	od_grail.hp = 1.0
	od_grail.died.connect(func() -> void: od_order.append("died"))
	var od_player := Player.new()
	add_child(od_player)
	od_player.position = Vector3(10.0, 0.0, 10.0)  # far from the grail (origin).
	od_player.cx = 10
	od_player.cz = 10
	var od_e := Enemy.new()
	od_e.init(od_grail, Vector2i(0, 0), 1)
	add_child(od_e)  # inside the tree -> resolve's e.global_position is valid.
	od_e.hp = 1
	od_e.stun = 0.0
	od_e.position = Vector3(0.3, 0.0, 0.0)  # 0.3 < HIT_DISTANCE from the grail position (origin).
	var od_arr: Array = [od_e]
	CombatResolver.resolve(od_arr, od_player, od_grail,
		func(_p: Vector3) -> void: od_order.append("killed"),
		func() -> void: od_order.append("damaged"))
	_check("combat-lethal-hit-order", od_order == ["damaged", "killed", "died"])
	od_player.free()
	od_grail.free()

	# Lethal loop guard: once the grail dies mid-resolve, the loop stops — the
	# second adjacent enemy fires no extra kill/damage/died on the finished game.
	var lg_counts := {"died": 0, "killed": 0, "damaged": 0}
	var lg_grail := Grail.new()  # out of tree, hp 1 -> the first hit is lethal.
	lg_grail.hp = 1.0
	lg_grail.died.connect(func() -> void: lg_counts["died"] += 1)
	var lg_player := Player.new()
	add_child(lg_player)
	lg_player.position = Vector3(10.0, 0.0, 10.0)  # far from the grail (origin).
	lg_player.cx = 10
	lg_player.cz = 10
	var lg_e1 := Enemy.new()
	lg_e1.init(lg_grail, Vector2i(0, 0), 1)
	add_child(lg_e1)
	lg_e1.hp = 1
	lg_e1.stun = 0.0
	lg_e1.position = Vector3(0.3, 0.0, 0.0)
	var lg_e2 := Enemy.new()
	lg_e2.init(lg_grail, Vector2i(0, 0), 1)
	add_child(lg_e2)
	lg_e2.hp = 1
	lg_e2.stun = 0.0
	lg_e2.position = Vector3(0.0, 0.0, 0.3)
	var lg_arr: Array = [lg_e1, lg_e2]  # resolve iterates from the back: lg_e2 lands the lethal hit.
	CombatResolver.resolve(lg_arr, lg_player, lg_grail,
		func(_p: Vector3) -> void: lg_counts["killed"] += 1,
		func() -> void: lg_counts["damaged"] += 1)
	_check("combat-stops-after-grail-death",
		lg_counts["died"] == 1 and lg_counts["killed"] == 1 and lg_counts["damaged"] == 1
		and lg_arr.size() == 1)
	lg_player.free()
	lg_e1.free()  # lg_e2 was consumed (queue_free) by the lethal hit.
	lg_grail.free()

	# SaveManager 값별 타입 검증 병합(순수 함수, 파일 I/O 없음) — 오염된 저장값이
	# 크래시로 이어지지 않고 디폴트로 폐기되는지, 유효 저장값은 그대로 반영되는지.
	var sm_def := {
		"version": 1,
		"best_score": 0,
		"total_coins": 0,
		"active_hero": 0,
		"hero_levels": {"ravi": 1, "sohee": 1, "aron": 1},
		"unlocked_stage": 0,
		"audio": {"muted": false, "bgm_db": -6.0, "sfx_db": -2.0},
	}
	# (a) 탑레벨 타입 오염: dict 자리에 스칼라 → 디폴트 dict로 폐기, 유효 스칼라는 반영.
	var sm_a := SaveManager.merged_with_defaults(sm_def, {"hero_levels": 5, "best_score": 42})
	_check("save-merge-toplevel-type-guard",
		sm_a["hero_levels"] is Dictionary
		and int(sm_a["hero_levels"]["ravi"]) == 1
		and int(sm_a["best_score"]) == 42)
	# (b) 중첩 타입 오염: audio.muted가 문자열 → 그 키만 디폴트, 형제 유효값은 반영.
	var sm_b := SaveManager.merged_with_defaults(sm_def, {"audio": {"muted": "yes", "bgm_db": -12.0}})
	_check("save-merge-nested-type-guard",
		sm_b["audio"]["muted"] == false
		and is_equal_approx(float(sm_b["audio"]["bgm_db"]), -12.0)
		and is_equal_approx(float(sm_b["audio"]["sfx_db"]), -2.0))
	# (c) 중첩 dict 자리에 스칼라(audio:"x") → dict 통째로 디폴트 유지.
	var sm_c := SaveManager.merged_with_defaults(sm_def, {"audio": "x"})
	_check("save-merge-nested-nondict-guard",
		sm_c["audio"] is Dictionary and sm_c["audio"]["muted"] == false)
	# (d) 유효 부분 저장: 있는 키는 반영, 없는 키는 디폴트로 보강.
	var sm_d := SaveManager.merged_with_defaults(sm_def, {"total_coins": 7, "unlocked_stage": 3})
	_check("save-merge-valid-partial",
		int(sm_d["total_coins"]) == 7
		and int(sm_d["unlocked_stage"]) == 3
		and int(sm_d["best_score"]) == 0
		and int(sm_d["hero_levels"]["sohee"]) == 1)
	# (e) JSON 숫자는 float로 도착 — int 디폴트 키는 진짜 int로 정규화(탑레벨·중첩 모두).
	var sm_e := SaveManager.merged_with_defaults(sm_def, {"best_score": 99.0, "hero_levels": {"ravi": 4.0}})
	_check("save-merge-float-to-int-normalize",
		typeof(sm_e["best_score"]) == TYPE_INT and sm_e["best_score"] == 99
		and typeof(sm_e["hero_levels"]["ravi"]) == TYPE_INT and sm_e["hero_levels"]["ravi"] == 4)

	# Spine GDExtension(4.2, Game/bin/): 확장 로드 + ONIGIRL00 반입 스켈레톤 데이터 검증.
	# 클래스 참조는 전부 문자열(ClassDB) — 확장이 빠져도 이 스크립트 파싱은 성공하고 테스트만 FAIL.
	# headless에선 load("*.spatlas")가 텍스처를 안 채우므로 명시 API(load_from_atlas_file)를 쓴다.
	_check("spine-extension-loaded", ClassDB.class_exists("SpineSprite") and ClassDB.class_exists("SpineSkeletonDataResource"))
	var sp_ok := false
	var sp_anims: Array = []
	if ClassDB.class_exists("SpineSkeletonDataResource"):
		var sp_atlas: Object = ClassDB.instantiate("SpineAtlasResource")
		var sp_skel: Object = ClassDB.instantiate("SpineSkeletonFileResource")
		if sp_atlas.load_from_atlas_file("res://assets/onigirl/onigirl/export2/onigirl_front.spatlas") == OK \
				and sp_skel.load_from_file("res://assets/onigirl/onigirl/export2/onigirl_front.spskel") == OK:
			var sp_data: Object = ClassDB.instantiate("SpineSkeletonDataResource")
			sp_data.set_atlas_res(sp_atlas)
			sp_data.set_skeleton_file_res(sp_skel)
			sp_data.update_skeleton_data()
			sp_ok = sp_data.is_skeleton_data_loaded()
			if sp_ok:
				for sp_a in sp_data.get_animations():
					sp_anims.append(sp_a.get_name())
	_check("spine-onigirl-loads", sp_ok and sp_anims.size() > 0)

	print("[selftest] ALL PASS" if _fail == 0 else "[selftest] %d FAIL" % _fail)
	get_tree().quit(0 if _fail == 0 else 1)

func _first_mesh_instance(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D:
		return node
	for c in node.get_children():
		var r := _first_mesh_instance(c)
		if r != null:
			return r
	return null

func _check(test_name: String, ok: bool) -> void:
	print("[selftest] %s: %s" % [test_name, "PASS" if ok else "FAIL"])
	if not ok:
		_fail += 1
