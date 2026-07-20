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
	# Broken-bridge combos are each level's gimmick identity — every level's sorted
	# broken_bridges must be pairwise distinct. Regression gate for the 260718 lineup
	# redesign (fixed levels 2/5 both shipping [6,7]). Applies to the shipped
	# levels.json only: the 3-level FALLBACK_STAGES path is exempt (two fallback
	# levels share an empty combo, and levels-json-loads already fails loudly there).
	var combo_seen: Dictionary = {}
	var combos_distinct := true
	for lv_combo in StageState.stages():
		var combo: Array = Array(lv_combo.get("broken_bridges", [])).duplicate()
		combo.sort()
		var combo_rows: Array = []  # drop repeated rows: [6, 6, 7] plays identically to [6, 7]
		for row in combo:
			if combo_rows.is_empty() or combo_rows.back() != row:
				combo_rows.append(row)
		var combo_key := JSON.stringify(combo_rows)
		if combo_seen.has(combo_key):
			combos_distinct = false
		combo_seen[combo_key] = true
	_check("levels-combos-distinct", combos_distinct or StageState.count() < 10)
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
	# 인게임 레벨 에디터용 런타임 교체 API: 저장 없이 현재 세션 데이터만 바꿔 플레이테스트할 수 있고,
	# 불량 배열은 거부한다. 테스트 뒤 원본 levels를 복원해 이후 테스트 상태를 오염시키지 않는다.
	var stage_before := StageState.current
	var levels_before: Array = StageState.editable_data()["levels"].duplicate(true)
	var levels_preview: Array = levels_before.duplicate(true)
	levels_preview[1]["name"] = "테스트 프리뷰"
	var replace_err := StageState.replace_levels(levels_preview, false)
	_check("levels-runtime-replace", replace_err == "" and StageState.stage_name(1) == "테스트 프리뷰")
	_check("levels-runtime-rejects-invalid", StageState.replace_levels([{"name": ""}], false) != "")
	StageState.replace_levels(levels_before, false)
	StageState.current = stage_before
	# 인게임 레벨 에디터 씬은 헤드리스에서도 생성되어 목록/폼/미리보기를 빌드해야 한다.
	var le_scene := load("res://LevelEditor.tscn") as PackedScene
	var le_ok := le_scene != null
	if le_scene != null:
		var le := le_scene.instantiate()
		add_child(le)
		le_ok = le.has_method("level_count") and le.call("level_count") == StageState.count()
		le.free()
	_check("leveleditor-scene-builds", le_ok)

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

	# MoveTrail: 자발적으로 밟은 셀만 칠하는 궤적(단일 MultiMesh, dedup 성장).
	var mt := MoveTrail.new()
	add_child(mt)  # _ready가 MultiMeshInstance3D 자식 1개 생성
	_check("movetrail-builds", mt.get_child_count() == 1)
	_check("movetrail-stamp-new", mt.stamp_cell(9, 0) and mt.visited_count() == 1 and mt.visible_count() == 1)
	_check("movetrail-stamp-dedup", not mt.stamp_cell(9, 0) and mt.visited_count() == 1)
	# 새 칸은 성장하되 MultiMesh 버퍼(instance_count)는 프리할당(COLS*ROWS) 그대로 = 재할당 없음.
	var mt_mmi := mt.get_child(0) as MultiMeshInstance3D
	_check("movetrail-stamp-grows",
		mt.stamp_cell(9, 1) and mt.visited_count() == 2 and mt.visible_count() == 2
		and mt_mmi.multimesh.instance_count == GridUtil.COLS * GridUtil.ROWS)
	_check("movetrail-oob-ignored",
		not mt.stamp_cell(-1, 0) and not mt.stamp_cell(GridUtil.COLS, 0) and mt.visited_count() == 2)
	# Water policy: open water (drown cells) is skipped by the trail; safe bridge cells paint.
	_check("movetrail-drown-policy",
		LaneConfig.is_drown_cell(0, 6) and not LaneConfig.is_drown_cell(LaneConfig.bridge_center(), 6))
	# Paint-order wipe (tail-chase): after idle+hold, cells fade with per-cell stagger,
	# first-painted first. 8-cell stroke (9,0)…(9,7): stagger 0.05s, cell fade 0.22s, full wipe 0.57s.
	for tz in range(2, 8):
		mt.stamp_cell(9, tz)
	_check("movetrail-stroke-extends", mt.visited_count() == 8 and mt.visible_count() == 8)
	mt._process(MoveTrail.IDLE_SECONDS + MoveTrail.HOLD_SECONDS * 0.5)
	_check("movetrail-idle-arming",
		mt.visited_count() == 8 and is_equal_approx(mt.cell_alpha(9, 0), 1.0))
	# Fade start +0.23s: first cell (9,0) fully vanished (0.22s elapsed); last cell (9,7)
	# has not started fading (7*0.05 = 0.35s) so it keeps full alpha — deterministic
	# paint-order proof. (Vanished cells retire at alpha 0; the MultiMesh buffer stays 8 —
	# visible_count drops on clear/compaction.)
	mt._process(MoveTrail.HOLD_SECONDS * 0.5 + 0.23)
	_check("movetrail-fade-paint-order",
		not mt.has_visited(9, 0) and mt.visited_count() == 7
		and mt.has_visited(9, 7) and is_equal_approx(mt.cell_alpha(9, 7), 1.0))
	_check("movetrail-fade-partial-mid",
		mt.cell_alpha(9, 1) > 0.0 and mt.cell_alpha(9, 1) < 1.0)
	# Re-input mid-wipe: surviving (visible) cells snap back to full alpha + dead-prefix
	# compaction (visible count resyncs); fully vanished cells are not resurrected.
	_check("movetrail-fade-restamp",
		not mt.stamp_cell(9, 1) and mt.visited_count() == 7 and mt.visible_count() == 7
		and is_equal_approx(mt.cell_alpha(9, 1), 1.0) and not mt.has_visited(9, 0))
	# Re-stepping a vanished cell repaints it into a fresh slot (compaction prevents slot leaks).
	_check("movetrail-restamp-reuses-vanished-slot",
		mt.stamp_cell(9, 0) and mt.visited_count() == 8
		and is_equal_approx(mt.cell_alpha(9, 0), 1.0))
	mt._process(MoveTrail.FADE_START_SECONDS + MoveTrail.fade_total_seconds(8) + 0.1)
	_check("movetrail-fade-clears", mt.visited_count() == 0 and mt.visible_count() == 0)
	# After a full wipe, a new stamp starts a fresh empty stroke (slots reused).
	_check("movetrail-restamp-after-clear", mt.stamp_cell(9, 0) and mt.visited_count() == 1)
	# Early-window recovery: re-input BEFORE any cell fully vanishes (_head still 0, cells
	# only dimmed) must restore survivors via _recover_from_fade itself — no compaction
	# runs on this path. Regression gate: a gutted recovery still passes the post-vanish
	# restamp above (where _compact rewrites every live color), but fails here.
	mt.stamp_cell(9, 1)
	mt._process(MoveTrail.FADE_START_SECONDS + 0.1)
	var mt_early_dimmed := mt.visited_count() == 2 \
		and mt.cell_alpha(9, 0) > 0.0 and mt.cell_alpha(9, 0) < 1.0
	mt.stamp_cell(9, 2)
	_check("movetrail-fade-recovery-early",
		mt_early_dimmed and mt.visited_count() == 3
		and is_equal_approx(mt.cell_alpha(9, 0), 1.0)
		and is_equal_approx(mt.cell_alpha(9, 1), 1.0))
	mt.free()

	# Player.hopped 신호는 자발적 이동(try_hop)에서만 나온다 — 넉백/첨벙 구출은 제외("자발적만").
	var mh_prev_mute := AudioManager.is_muted()
	AudioManager._muted = true  # try_hop이 "hop" SFX 재생 — exit-time 오디오 경고 회피.
	var mhp := Player.new()
	add_child(mhp)  # try_hop의 create_tween이 tree를 필요로 함.
	mhp.cx = 9
	mhp.cz = 5
	mhp.position = GridUtil.cell_to_world(9, 5, 0.0)
	var mh_hops := {"n": 0, "last": Vector2i(-1, -1)}
	mhp.hopped.connect(func(cx: int, cz: int) -> void:
		mh_hops["n"] += 1
		mh_hops["last"] = Vector2i(cx, cz))
	mhp.try_hop(0, 1)  # 자발적 → 신호 1
	_check("hopped-fires-on-voluntary", mh_hops["n"] == 1 and mh_hops["last"] == Vector2i(9, 6))
	mhp._hopping = false
	mhp.knockback(Vector3(1, 0, 0))  # 강제 → 신호 없음
	_check("hopped-silent-on-knockback", mh_hops["n"] == 1)
	mhp._hopping = false
	mhp.splash_reset(9, 4)  # 강제 구출 → 신호 없음
	_check("hopped-silent-on-splash", mh_hops["n"] == 1)
	# 반자동 주행도 try_hop 경유 → 궤적이 칠해진다(주행 칸 커버 확인).
	mhp._hopping = false
	mhp.cx = 9
	mhp.cz = 5
	mhp.position = GridUtil.cell_to_world(9, 5, 0.0)
	mhp.set_auto_move(Vector2i(0, 1))
	_check("hopped-fires-on-auto-move", mh_hops["n"] == 2 and mh_hops["last"] == Vector2i(9, 6))
	mhp.free()
	AudioManager._muted = mh_prev_mute

	# 색칠된 궤적 위 몬스터 도트 데미지(신지드식): 궤적 셀 위 적은 dps만큼 누적 → 정수 HP 단위 처치.
	# 적은 tree 밖에서 생성(_ready 미실행 → 비주얼/타깃 없음). resolve_trail은 position·hp만 본다.
	var dot_trail := MoveTrail.new()
	add_child(dot_trail)
	dot_trail.stamp_cell(9, 5)  # (9,5)만 칠함
	var dot_grail := Grail.new()  # Enemy.init 인자용(resolve_trail은 참조 안 함).
	var dot_killed := {"n": 0}
	var dot_on_kill := func(_pos: Vector3) -> void: dot_killed["n"] += 1
	# (a) 칠해진 칸 위 HP1 적: dps 2.0 × 0.6s = 1.2 ≥ 1 → take_hit → 사망 + 콜백.
	var de := Enemy.new()
	de.init(dot_grail, Vector2i(9, 5), 1)
	de.position = GridUtil.cell_to_world(9, 5, 0.0)
	var de_list: Array = [de]
	CombatResolver.resolve_trail(de_list, dot_trail, GameConfig.TRAIL_DOT_DPS, 0.6, dot_on_kill)
	_check("trail-dot-kills-on-painted", de_list.size() == 0 and dot_killed["n"] == 1)
	# (b) 칠 안 된 칸 위 적: 누적 0, 생존.
	var de2 := Enemy.new()
	de2.init(dot_grail, Vector2i(9, 7), 2)
	de2.position = GridUtil.cell_to_world(9, 7, 0.0)  # (9,7)은 미칠
	var de2_list: Array = [de2]
	CombatResolver.resolve_trail(de2_list, dot_trail, GameConfig.TRAIL_DOT_DPS, 0.6, dot_on_kill)
	_check("trail-dot-skips-unpainted",
		de2_list.size() == 1 and de2.hp == 2 and is_equal_approx(de2.trail_dot, 0.0) and dot_killed["n"] == 1)
	# (c) 누적 후 궤적 이탈 → 리셋(칠해진 구역 위에 있을 때만 피해).
	var de3 := Enemy.new()
	de3.init(dot_grail, Vector2i(9, 5), 3)
	de3.position = GridUtil.cell_to_world(9, 5, 0.0)
	var de3_list: Array = [de3]
	CombatResolver.resolve_trail(de3_list, dot_trail, GameConfig.TRAIL_DOT_DPS, 0.3, dot_on_kill)  # 0.6 누적(<1)
	_check("trail-dot-accumulates", is_equal_approx(de3.trail_dot, 0.6) and de3.hp == 3)
	de3.position = GridUtil.cell_to_world(9, 7, 0.0)  # move off the trail
	CombatResolver.resolve_trail(de3_list, dot_trail, GameConfig.TRAIL_DOT_DPS, 0.1, dot_on_kill)
	_check("trail-dot-resets-off-trail", is_equal_approx(de3.trail_dot, 0.0) and de3.hp == 3)
	# (d) Paint-order wipe stays in sync with the DoT set: a fully vanished (first-painted)
	#     cell is harmless; a still (partially) visible cell keeps burning — "visible paint = live DoT".
	dot_trail.stamp_cell(9, 6)  # stamped after (9,5) → (9,5) is first paint = first to vanish
	dot_trail._process(MoveTrail.IDLE_SECONDS + MoveTrail.HOLD_SECONDS + 0.23)  # (9,5) vanished, (9,6) mid-fade
	var de4 := Enemy.new()
	de4.init(dot_grail, Vector2i(9, 5), 1)
	de4.position = GridUtil.cell_to_world(9, 5, 0.0)
	var de5 := Enemy.new()
	de5.init(dot_grail, Vector2i(9, 6), 2)
	de5.position = GridUtil.cell_to_world(9, 6, 0.0)
	var de45_list: Array = [de4, de5]
	CombatResolver.resolve_trail(de45_list, dot_trail, GameConfig.TRAIL_DOT_DPS, 0.6, dot_on_kill)
	_check("trail-dot-stops-on-vanished",
		not dot_trail.has_visited(9, 5) and de4.hp == 1 and is_equal_approx(de4.trail_dot, 0.0))
	_check("trail-dot-burns-while-visible", dot_trail.has_visited(9, 6) and de5.hp == 1)
	de4.free()
	de5.free()
	de2.free()
	de3.free()
	dot_grail.free()
	dot_trail.free()

	# 영웅 로스터 데이터: 3명, 포트레이트는 빈값이거나 실제 존재, 역할 아이콘은 정의된 셋 중 하나
	var roster_ok := HeroRoster.all().size() == 3
	for h in HeroRoster.all():
		if h.portrait_path != "" and not ResourceLoader.exists(h.portrait_path):
			roster_ok = false
		if not (h.role_icon in ["sword", "heart", "staff"]):
			roster_ok = false
	_check("hero-roster-data", roster_ok)
	# Mercenary summon costs: exactly [3, 5, 7] gold in card order (DEFS data), and the
	# Hero object carries the copied cost field.
	var roster_costs := []
	for rc_d in HeroRoster.DEFS:
		roster_costs.append(int(rc_d.get("cost", -1)))
	_check("hero-roster-costs", roster_costs == [3, 5, 7]
		and HeroRoster.hero_at(0).cost == 3
		and HeroRoster.hero_at(1).cost == 5
		and HeroRoster.hero_at(2).cost == 7)

	# Board 장식 해시 결정성: 같은 입력→같은 출력(리플레이 안정), 다른 입력→보통 다른 출력
	_check("board-hash-deterministic",
		Board._hash2(3, 7) == Board._hash2(3, 7) and Board._hash2(3, 7) != Board._hash2(4, 7))

	# 미드필드 소품 배치 계약(FIELD_PROPS 표가 단일 진실 — 순수 Vector2i 산수, 씬 불필요):
	# 예약 셀은 잔디 레인·장식 열 안에만 있고, 풋프린트는 중앙 통로 x8-10과 마을 스트립
	# z27/28을 절대 침범하지 않으며, 예약 집합은 표 풋프린트의 잔디 부분집합과 정확히 일치한다
	# (소품을 옮기고 예약을 안 고치는 드리프트/수동 목록 부활을 잡는다).
	var props_fp := Board.prop_footprint_cells()
	var props_rv := Board.prop_reserved_cells()
	var deco_cols := [4, 5, 6, GridUtil.COLS - 6, GridUtil.COLS - 5, GridUtil.COLS - 4]
	var pr_grass_cols_ok := not props_rv.is_empty()
	for prc in props_rv:
		if LaneConfig.lane_type(prc.y) != LaneConfig.LaneType.GRASS or not deco_cols.has(prc.x):
			pr_grass_cols_ok = false
	_check("props-grass-only", pr_grass_cols_ok)
	var pf_corridor_ok := not props_fp.is_empty()
	var pf_village_ok := true
	for pfc in props_fp:
		if pfc.x >= 8 and pfc.x <= 10:
			pf_corridor_ok = false
		if pfc.y == 27 or pfc.y == 28:
			pf_village_ok = false
	_check("props-avoid-corridor", pf_corridor_ok)
	_check("props-off-village-strip", pf_village_ok)
	var pr_sync := true
	for pfc2 in props_fp:
		var want: bool = LaneConfig.lane_type(pfc2.y) == LaneConfig.LaneType.GRASS
		if props_rv.has(pfc2) != want:
			pr_sync = false
	for prc2 in props_rv:
		if not props_fp.has(prc2):
			pr_sync = false
	_check("props-reserved-sync", pr_sync)

	# HUD: 용병 카드 3장 활성(마스터 스위치 on). 중앙 GUI/전체 프레임은 여전히 생성하지 않는다.
	var hud := Hud.new()
	add_child(hud)
	_check("hud-cards", hud.hero_card_count() == HeroRoster.count()
		and hud.mercenary_cards_enabled()
		and not hud.has_generated_frame())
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
	# 용병 카드 활성화 매트릭스: 잠금은 표시 잔액(set_coins) 기준 — 비용(3/5/7)에 도달한 카드만
	# 해금(밝음+버튼 활성), 미달 카드는 딤(DISABLED_CARD_MODULATE)+버튼 비활성.
	hud.set_summoned({})
	var mx_locked := func() -> Array:
		var arr: Array = []
		for mx_card in hud._cards:
			arr.append((mx_card["button"] as Button).disabled)
		return arr
	hud.set_coins(0)
	_check("hud-card-matrix-0-all-locked", mx_locked.call() == [true, true, true]
		and hud._cards[0]["body"].modulate == Hud.DISABLED_CARD_MODULATE)
	hud.set_coins(3)
	_check("hud-card-matrix-3-unlocks-first", mx_locked.call() == [false, true, true]
		and hud._cards[0]["body"].modulate == Color.WHITE
		and hud._cards[1]["body"].modulate == Hud.DISABLED_CARD_MODULATE)
	hud.set_coins(5)
	_check("hud-card-matrix-5-unlocks-two", mx_locked.call() == [false, false, true])
	hud.set_coins(7)
	_check("hud-card-matrix-7-unlocks-all", mx_locked.call() == [false, false, false])
	# 잠긴 카드도 카드 영역 입력은 소비한다(STOP 유지 → 오탭이 보드 hop으로 새지 않음).
	hud.set_coins(0)
	_check("hud-card-locked-consumes-input",
		(hud._cards[2]["button"] as Button).mouse_filter == Control.MOUSE_FILTER_STOP)
	# 소환 중 카드는 잔액이 비용 미만으로 떨어져도 항상 탭 가능(거둠 허용), 미소환 카드는 잠김 유지.
	hud.set_summoned({0: true})
	_check("hud-card-summoned-stays-tappable",
		not (hud._cards[0]["button"] as Button).disabled
		and (hud._cards[1]["button"] as Button).disabled)
	hud.set_summoned({})
	# 카드 탭 배선: 일시정지 중엔 hero_summon_toggled가 새지 않고, 해제 후엔 카드 인덱스로 emit된다.
	var pg_toggles := {"n": 0, "last": -1}
	hud.hero_summon_toggled.connect(func(i: int) -> void:
		pg_toggles["n"] += 1
		pg_toggles["last"] = i)
	hud.set_coins(7)  # 전부 해금 → pressed 람다의 자체 게이트(_paused)만 검증 대상
	var pg_btn: Button = hud._cards[1]["button"]
	var pg_prev_mute := AudioManager.is_muted()
	AudioManager._muted = true
	hud._paused = true
	pg_btn.emit_signal("pressed")
	var pg_paused_blocked: bool = pg_toggles["n"] == 0
	hud._paused = false
	pg_btn.emit_signal("pressed")
	AudioManager._muted = pg_prev_mute
	_check("hud-card-tap-paused-gate",
		pg_paused_blocked and pg_toggles["n"] == 1 and pg_toggles["last"] == 1)
	hud.set_coins(0)  # 이후 체크가 깨끗한 기본 상태(전부 잠김)에서 출발하도록 원복
	# Auto-move toggle button: shipped default is manual (flag false, "OFF" label); each
	# press flips the runtime flag AND persists it via SaveManager; the toggle emits its
	# state for the GameManager cruise-release glue. Undo the save writes afterwards.
	var at_prev_save: bool = SaveManager._data["auto_move"]
	var at_prev_mute := AudioManager.is_muted()
	AudioManager._muted = true
	var at_events: Array = []
	hud.auto_move_toggled.connect(func(enabled: bool) -> void: at_events.append(enabled))
	var at_btn := hud.auto_move_button()
	_check("auto-toggle-default-off", not GameConfig.auto_move_enabled
		and at_btn != null and at_btn.text == "자동이동 OFF")
	at_btn.emit_signal("pressed")
	_check("auto-toggle-on", GameConfig.auto_move_enabled and SaveManager.get_auto_move()
		and at_btn.text == "자동이동 ON" and at_events == [true])
	at_btn.emit_signal("pressed")
	_check("auto-toggle-off", not GameConfig.auto_move_enabled and not SaveManager.get_auto_move()
		and at_btn.text == "자동이동 OFF" and at_events == [true, false])
	SaveManager._data["auto_move"] = at_prev_save
	SaveManager.commit()
	AudioManager._muted = at_prev_mute
	hud.free()

	# Refactor helpers: central config, gesture resolver, enemy spawn fallback, water helper.
	var safe := GameConfig.safe_margins()
	_check("gameconfig-safe-margins", safe.has("top") and safe.has("bottom") and float(safe["top"]) >= 0.0)
	var tap := HudGestureInput.resolve_delta(Vector2.ZERO)
	var swipe_right := HudGestureInput.resolve_delta(Vector2(200, 0))
	_check("gesture-resolver", tap["dir"] == Vector2i(0, 1) and swipe_right["dir"] == Vector2i(-1, 0))
	# Tap flag: a stationary tap resolves tap=true, a real swipe tap=false (semi-auto
	# move uses this to tell "brake" apart from "steer").
	_check("gesture-tap-flag", tap["tap"] and not swipe_right["tap"])

	# Gesture events end-to-end: press+release in place emits a forward tap; a drag past
	# HUD_DRAG_STEP emits a non-tap steering direction.
	var ag := HudGestureInput.new()
	var ag_got := {"n": 0, "dir": Vector2i.ZERO, "tap": false}
	ag.direction_resolved.connect(func(dir: Vector2i, _g: String, is_tap: bool) -> void:
		ag_got["n"] += 1
		ag_got["dir"] = dir
		ag_got["tap"] = is_tap)
	var ag_press := InputEventScreenTouch.new()
	ag_press.pressed = true
	ag_press.index = 0
	ag_press.position = Vector2(500, 900)
	var ag_release := InputEventScreenTouch.new()
	ag_release.pressed = false
	ag_release.index = 0
	ag_release.position = Vector2(500, 900)
	ag.handle_event(ag_press, false)
	ag.handle_event(ag_release, false)
	_check("gesture-tap-event", ag_got["n"] == 1 and ag_got["dir"] == Vector2i(0, 1) and ag_got["tap"])
	ag.handle_event(ag_press, false)
	var ag_drag := InputEventScreenDrag.new()
	ag_drag.index = 0
	ag_drag.position = ag_press.position + Vector2(GameConfig.HUD_DRAG_STEP + 10.0, 0.0)
	ag.handle_event(ag_drag, false)
	_check("gesture-drag-steers", ag_got["n"] == 2 and ag_got["dir"] == Vector2i(-1, 0) and not ag_got["tap"])

	# Semi-auto cruise: set_auto_move hops immediately and keeps the latch; each landing
	# chains the next hop; stop_auto_move releases the latch without touching the
	# in-flight hop.
	var am_prev_mute := AudioManager.is_muted()
	AudioManager._muted = true  # try_hop plays the "hop" SFX — avoid the exit-time audio warning.
	var amp := Player.new()
	add_child(amp)  # try_hop's create_tween needs the tree.
	amp.cx = 9
	amp.cz = 0
	amp.position = GridUtil.cell_to_world(9, 0, 0.0)
	amp.set_auto_move(Vector2i(0, 1))
	_check("auto-move-first-hop", amp.cz == 1 and amp.is_hopping() and amp.is_auto_moving())
	amp._hopping = false  # simulate the hop landing
	amp._auto_step()
	_check("auto-move-chains", amp.cz == 2 and amp.is_auto_moving())
	amp.stop_auto_move()
	_check("auto-move-stop", not amp.is_auto_moving())
	amp.free()
	# A cruise into the board edge stops instead of grinding against it.
	var bmp := Player.new()
	add_child(bmp)
	bmp.cx = 9
	bmp.cz = GridUtil.ROWS - 1
	bmp.position = GridUtil.cell_to_world(9, GridUtil.ROWS - 1, 0.0)
	bmp.set_auto_move(Vector2i(0, 1))
	_check("auto-move-edge-stops", bmp.cz == GridUtil.ROWS - 1 and not bmp.is_auto_moving() and not bmp.is_hopping())
	bmp.free()
	# The swim hop-lock refuses the cruise step, which drops the latch (no auto
	# chain-hop cheese across water while drowning).
	var smp := Player.new()
	add_child(smp)
	smp.cx = 2
	smp.cz = 6
	smp.position = GridUtil.cell_to_world(2, 6, 0.0)
	smp.set_swimming(true)
	smp.set_auto_move(Vector2i(0, 1))
	_check("auto-move-swim-stops", smp.cz == 6 and not smp.is_auto_moving())
	smp.free()
	# Forced moves clear the latch: a splash rescue or a knockback must not resume the
	# cruise that walked the player into the hazard.
	var fmp := Player.new()
	add_child(fmp)
	fmp.cx = 5
	fmp.cz = 5
	fmp.position = GridUtil.cell_to_world(5, 5, 0.0)
	fmp.set_auto_move(Vector2i(1, 0))
	fmp.splash_reset(5, 4)
	_check("auto-move-splash-clears", not fmp.is_auto_moving())
	fmp._hopping = false
	fmp.set_auto_move(Vector2i(1, 0))
	fmp.knockback(Vector3(1, 0, 0))
	_check("auto-move-knockback-clears", not fmp.is_auto_moving())
	fmp.free()
	# Gesture glue (Player.apply_gesture — the hop_requested handler). The runtime flag
	# ships OFF (manual): every gesture is exactly one hop, nothing latches. With the
	# toggle ON: a tap from rest hops ONCE and never cruises; a swipe starts/steers the
	# cruise; a tap while cruising brakes it.
	_check("auto-move-default-manual", not GameConfig.auto_move_enabled)
	var agp := Player.new()
	add_child(agp)
	agp.cx = 9
	agp.cz = 0
	agp.position = GridUtil.cell_to_world(9, 0, 0.0)
	agp.apply_gesture(Vector2i(0, 1), false)  # manual mode: a swipe = one hop, no latch
	_check("gesture-glue-manual-swipe-hops-once", agp.cz == 1 and not agp.is_auto_moving())
	agp._hopping = false
	GameConfig.auto_move_enabled = true
	agp.apply_gesture(Vector2i(0, 1), true)  # tap from rest = single hop, no cruise
	_check("gesture-glue-tap-hops-once", agp.cz == 2 and not agp.is_auto_moving())
	agp._hopping = false
	agp.apply_gesture(Vector2i(0, 1), false)  # swipe = start cruise (hops immediately)
	_check("gesture-glue-swipe-starts", agp.cz == 3 and agp.is_auto_moving())
	agp.apply_gesture(Vector2i(1, 0), false)  # swipe again = steer (in-flight hop untouched)
	_check("gesture-glue-swipe-steers", agp._auto_dir == Vector2i(1, 0))
	agp.apply_gesture(Vector2i(0, 1), true)  # tap while cruising = brake
	_check("gesture-glue-tap-brakes", not agp.is_auto_moving())
	GameConfig.auto_move_enabled = false  # restore the shipped default for later checks
	agp.free()
	# Water-edge look-ahead: a continuation hop stops at the river bank (drown cell)
	# instead of auto-marching in; the deliberate first swipe-hop is unaffected.
	var rmp := Player.new()
	add_child(rmp)
	rmp.cx = 12  # non-bridge column (is_bridge_col false) -> row 6 is a drown cell
	rmp.cz = 4
	rmp.position = GridUtil.cell_to_world(12, 4, 0.0)
	rmp.set_auto_move(Vector2i(0, 1))  # deliberate first hop 4 -> 5 (grass)
	_check("auto-move-river-approach", rmp.cz == 5 and rmp.is_auto_moving())
	rmp._hopping = false
	rmp._auto_step()  # continuation toward row 6 (drown) -> brake at the bank
	_check("auto-move-brakes-at-water-edge", rmp.cz == 5 and not rmp.is_auto_moving())
	rmp.free()
	# The bridge column is not a drown cell, so a straight cruise crosses it.
	var bcp := Player.new()
	add_child(bcp)
	bcp.cx = LaneConfig.bridge_center()
	bcp.cz = 5
	bcp.position = GridUtil.cell_to_world(LaneConfig.bridge_center(), 5, 0.0)
	bcp.set_auto_move(Vector2i(0, 1))  # 5 -> 6 (bridge, safe)
	_check("auto-move-bridge-first", bcp.cz == 6 and bcp.is_auto_moving())
	bcp._hopping = false
	bcp._auto_step()  # 6 -> 7 (bridge, safe) continues
	_check("auto-move-crosses-bridge", bcp.cz == 7 and bcp.is_auto_moving())
	bcp.free()
	AudioManager._muted = am_prev_mute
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

	# ── Coin pickup FX (cashwalk-style fly-to-pill burst) ──────────────────
	# Pure static helpers on GameManager (loaded by path — no class_name/cache dependency).
	var gm_script: Variant = load("res://scripts/GameManager.gd")
	_check("coin-combo-pitch-base", is_equal_approx(gm_script.combo_pitch(0), 1.0))
	var cp_mono := true
	for cpi in range(1, 12):
		if gm_script.combo_pitch(cpi) < gm_script.combo_pitch(cpi - 1) - 0.00001:
			cp_mono = false
	_check("coin-combo-pitch-monotone", cp_mono)
	_check("coin-combo-pitch-cap",
		is_equal_approx(gm_script.combo_pitch(99), pow(2.0, GameConfig.COIN_FX_PITCH_CAP / 12.0))
		and gm_script.combo_pitch(99) <= 1.5 + 0.001)
	_check("coin-burst-count-ramp",
		gm_script.coin_burst_count(0) == GameConfig.COIN_FX_BURST_BASE
		and gm_script.coin_burst_count(2) == GameConfig.COIN_FX_BURST_BASE + 2
		and gm_script.coin_burst_count(99) == GameConfig.COIN_FX_BURST_MAX)

	# Summon gold gate (GameManager.apply_summon_cost pure helper, used by _toggle_escort):
	# insufficient coins → summon denied AND no deduction; sufficient → allowed and the
	# exact cost is deducted; dismissal (summoning=false) → allowed but NO refund.
	var sc_deny: Dictionary = gm_script.apply_summon_cost(2, 3, true)
	_check("summon-cost-denied-no-deduct", not bool(sc_deny["allowed"]) and int(sc_deny["coins"]) == 2)
	var sc_exact: Dictionary = gm_script.apply_summon_cost(5, 5, true)
	_check("summon-cost-deducted", bool(sc_exact["allowed"]) and int(sc_exact["coins"]) == 0)
	var sc_rich: Dictionary = gm_script.apply_summon_cost(10, 7, true)
	_check("summon-cost-deducted-rich", bool(sc_rich["allowed"]) and int(sc_rich["coins"]) == 3)
	var sc_dismiss: Dictionary = gm_script.apply_summon_cost(4, 7, false)
	_check("dismiss-no-refund", bool(sc_dismiss["allowed"]) and int(sc_dismiss["coins"]) == 4)

	# Burst FX lifecycle on a bare Hud: nodes spawn, tweens run even headless, and
	# everything self-cleans; the first-arrival callback fires exactly once.
	# Async (awaits a SceneTreeTimer) — sits with the async tail after the sync checks.
	var cb_prev_mute := AudioManager.is_muted()
	AudioManager._muted = true  # arrivals fire coin ticks/chime — keep the selftest silent
	var cb_hud := Hud.new()
	add_child(cb_hud)
	var cb_first: Array = []
	cb_hud.play_coin_burst(Vector2(540, 1100), 5, func() -> void: cb_first.append(1))
	cb_hud.show_coin_float_text(Vector2(540, 1100))
	var cb_spawned: int = cb_hud.coin_fx_node_count()
	# Full lifetime: pop 0.14 + stagger <=0.25 + fly 0.4 (float text 0.6) — 1.6s covers it.
	await get_tree().create_timer(1.6).timeout
	_check("coin-burst-spawns-fx-nodes", cb_spawned == 6)  # 5 coins + 1 float label
	_check("coin-burst-autocleans", cb_hud.coin_fx_node_count() == 0)
	_check("coin-burst-first-arrival-once", cb_first.size() == 1)
	cb_hud.free()
	AudioManager._muted = cb_prev_mute

	# E2E move modes: boot the REAL game scene (Main.tscn) inside the test tree and drive
	# it through the OS input pipeline. The shipped default is MANUAL: one forward swipe
	# = exactly one hop, nothing latches. Then flip the real HUD auto-move toggle button:
	# the same swipe now latches a cruise (3+ rows on its own), and pressing the toggle
	# again MID-CRUISE releases the latch (GameManager glue).
	# Async section — keep it last so every synchronous check above runs first.
	var e2e_prev_mute := AudioManager.is_muted()
	AudioManager._muted = true
	var e2e_auto_prev: bool = SaveManager._data["auto_move"]
	SaveManager._data["auto_move"] = false  # boot in the shipped default, whatever the local save says
	var e2e_main: Node = (load("res://Main.tscn") as PackedScene).instantiate()
	add_child(e2e_main)
	await get_tree().process_frame  # let GameManager._ready build the board/actors
	var e2e_player: Player = null
	var e2e_stack: Array = [e2e_main]
	while not e2e_stack.is_empty():
		var e2e_n: Node = e2e_stack.pop_back()
		if e2e_n is Player:
			e2e_player = e2e_n
			break
		e2e_stack.append_array(e2e_n.get_children())
	var e2e_found := e2e_player != null
	_check("auto-move-e2e-boots-manual", e2e_found and not GameConfig.auto_move_enabled)
	# Manual phase: one swipe, then a window long enough for any (wrong) cruise chain to
	# show up — the hero must advance exactly one row and hold no latch.
	var e2e_start := e2e_player.cz if e2e_found else 0
	if e2e_found:
		_e2e_swipe_forward()
	var e2e_t := 0.0
	while e2e_found and e2e_t < 0.8:
		await get_tree().process_frame
		e2e_t += get_process_delta_time()
	_check("manual-e2e-swipe-hops-once",
		e2e_found and e2e_player.cz == e2e_start + 1 and not e2e_player.is_auto_moving())
	# Auto phase: press the real toggle button (flag + save + signal wiring), swipe once,
	# and expect a 3+ row cruise. Break as soon as the cruise is proven AND still latched
	# so the OFF-press below always lands mid-cruise (the water-edge brake at row 6 would
	# otherwise drop the latch on its own).
	var e2e_hud: Hud = e2e_main._hud
	if e2e_found:
		e2e_hud.auto_move_button().emit_signal("pressed")
	_check("auto-toggle-e2e-enables",
		e2e_found and GameConfig.auto_move_enabled and SaveManager.get_auto_move())
	var e2e_c_start := e2e_player.cz if e2e_found else 0
	var e2e_max := e2e_c_start
	if e2e_found:
		_e2e_swipe_forward()
	e2e_t = 0.0
	while e2e_found and e2e_t < 1.3:  # generous cruise window (a hop is 0.12s + chain)
		await get_tree().process_frame
		e2e_t += get_process_delta_time()
		e2e_max = maxi(e2e_max, e2e_player.cz)
		if e2e_max - e2e_c_start >= 3 and e2e_player.is_auto_moving():
			break
	_check("auto-move-e2e-swipe-cruise", e2e_found and e2e_max - e2e_c_start >= 3)
	# Toggle OFF mid-cruise: the button press must release the running latch at once.
	var e2e_off_ok := false
	if e2e_found and e2e_player.is_auto_moving():
		e2e_hud.auto_move_button().emit_signal("pressed")
		e2e_off_ok = not e2e_player.is_auto_moving() and not GameConfig.auto_move_enabled
	_check("auto-toggle-e2e-off-brakes", e2e_off_ok)
	GameConfig.auto_move_enabled = false  # hard-restore the shipped default (OFF press above may have been skipped)

	# Mutation guard for GameManager._ready's restore line
	# (GameConfig.auto_move_enabled = SaveManager.get_auto_move()): the boot above ran
	# with the saved flag FALSE, so a false->false copy can't catch a deleted restore
	# line. Boot a SECOND scene with the SAVED flag TRUE and the runtime flag forced
	# FALSE first — only the restore line can flip it on, and the HUD toggle must render
	# its ON label from that restored value. Freed right away so only one game lives at a
	# time (BGM stays muted through this whole async tail).
	GameConfig.auto_move_enabled = false
	SaveManager._data["auto_move"] = true
	var e2e_saved: Node = (load("res://Main.tscn") as PackedScene).instantiate()
	add_child(e2e_saved)
	await get_tree().process_frame  # GameManager._ready runs the restore line
	var e2e_saved_hud: Hud = e2e_saved._hud
	_check("auto-move-e2e-restores-saved-on",
		GameConfig.auto_move_enabled
		and e2e_saved_hud.auto_move_button().text == "자동이동 ON")
	e2e_saved.free()
	GameConfig.auto_move_enabled = false        # shipped default for anything after
	SaveManager._data["auto_move"] = false       # coin-label block below expects a clean save baseline

	# 실경로 소환 골드 게이트(라이브 GameManager._toggle_escort): 순수 헬퍼 테스트만으로는
	# _toggle_escort의 차감 라인 삭제를 못 잡는다 — 실제 토글 경로로
	# 거부(무차감) → 소환(정확 차감) → 거둠(무환불)을 검증한다. 전부 동기 호출(프레임 경과 없음).
	var tg_gm: Node = e2e_main  # Main.tscn root carries GameManager.gd
	var tg_hud: Hud = tg_gm._hud
	var tg_coins_prev: int = tg_gm._coins
	var tg_state_prev = tg_gm._state
	tg_gm._state = gm_script.State.PLAYING  # _toggle_escort 전제 조건(아래에서 원복)
	get_tree().paused = false               # 다른 전제 조건(테스트 트리는 원래 unpaused)
	var tg_cost: int = HeroRoster.hero_at(0).cost
	# 1) 잔액 부족 → 거부: 호위 없음 + 잔액 그대로(차감 없음).
	tg_gm._coins = tg_cost - 1
	tg_gm._toggle_escort(0)
	_check("summon-e2e-deny-no-deduct",
		not tg_gm._escorts.has(0) and tg_gm._coins == tg_cost - 1)
	# 2) 잔액 충분 → 소환: 호위 생성 + 정확히 비용만큼 차감 + HUD 라벨 동기 갱신.
	tg_gm._coins = tg_cost + 2
	tg_gm._toggle_escort(0)
	_check("summon-e2e-deducts-on-summon",
		tg_gm._escorts.has(0) and is_instance_valid(tg_gm._escorts[0])
		and tg_gm._coins == 2 and tg_hud._coin_label.text == "2")
	# 3) 다시 탭 → 거둠: 호위 해제 + 잔액 불변(무환불).
	tg_gm._toggle_escort(0)
	_check("summon-e2e-dismiss-no-refund",
		not tg_gm._escorts.has(0) and tg_gm._coins == 2)
	# 이후 e2e 체크가 유효하도록 게임 상태 원복(코인·라벨·상태·카드 하이라이트).
	tg_gm._state = tg_state_prev
	tg_gm._coins = tg_coins_prev
	tg_hud.set_coins(tg_coins_prev)
	tg_hud.set_summoned({})

	# Deferred coin label: on a kill the label stays put (only the logical _coins
	# advances), then updates when the first coin ARRIVES at the pill; _finalize_run
	# must hard-sync the label even with a burst still in flight. Runs on the live
	# E2E game — its GameManager/Hud/camera are all real.
	var lc_gm: Node = e2e_main  # Main.tscn root carries GameManager.gd
	lc_gm.set_process(false)    # freeze combat/spawn ticking: no stray kills during the awaits
	var lc_hud: Hud = lc_gm._hud
	var lc_before: int = lc_gm._coins
	var lc_best_before: int = SaveManager._data["best_score"]
	var lc_coins_before: int = SaveManager.get_total_coins()
	lc_hud.set_coins(lc_before)  # hard baseline: cruise kills above may still have bursts in flight
	lc_gm._on_enemy_killed(Vector3(9.0, 0.0, 9.0))
	var lc_label_stale: bool = lc_hud._coin_label.text == str(lc_before)
	var lc_logic_sync: bool = lc_gm._coins == lc_before + 1
	await get_tree().create_timer(1.2).timeout  # first arrival lands at ~0.6s
	_check("coin-label-deferred-until-arrival",
		lc_label_stale and lc_logic_sync and lc_hud._coin_label.text == str(lc_gm._coins))
	lc_gm._on_enemy_killed(Vector3(9.0, 0.0, 9.0))  # second burst still in flight...
	lc_gm._finalize_run()                            # ...finalize must pin the label anyway
	_check("coin-label-finalize-syncs", lc_hud._coin_label.text == str(lc_gm._coins))
	# Undo the two test coins, any best-score bump, and the toggle presses' auto_move
	# writes so repeated selftest runs don't pollute the on-disk save.
	SaveManager.add_coins(lc_coins_before - SaveManager.get_total_coins())
	SaveManager._data["best_score"] = lc_best_before
	SaveManager._data["auto_move"] = e2e_auto_prev
	SaveManager.commit()

	e2e_main.free()  # synchronous free: nothing of the game outlives the selftest summary
	# The booted game started the gameplay BGM. Stop it AND drop the stream, then give the
	# audio mix thread a beat to release its playback — quitting sooner races that release
	# and reports the WAV as leaked at exit (one process_frame is not always enough).
	AudioManager.stop_bgm()
	AudioManager._bgm_player.stream = null
	await get_tree().create_timer(0.1).timeout
	AudioManager._muted = e2e_prev_mute

	# ══ 260720 UX pass: pause consistency · defeat cause · next stage · onboarding ══
	# Final appended section — everything above runs unchanged first.

	# (1a) FX layer pausable: the Hud stays ALWAYS (pause button + result overlay must
	# work on a paused tree) but the coin-fly FX container is PAUSABLE, so bursts,
	# label-tick callbacks, and the chime freeze with the game instead of playing on.
	var ux_hud := Hud.new()
	add_child(ux_hud)
	_check("fx-layer-pausable",
		ux_hud.process_mode == Node.PROCESS_MODE_ALWAYS
		and ux_hud._fx_layer.process_mode == Node.PROCESS_MODE_PAUSABLE
		and ux_hud._result_overlay.process_mode == Node.PROCESS_MODE_ALWAYS)

	# (1d) Pause overlay: the real toggle path shows the scrim and pauses the tree;
	# a second toggle (the tap-to-resume wiring) hides it and unpauses.
	var ux_prev_mute := AudioManager.is_muted()
	AudioManager._muted = true  # _toggle_pause plays the button SFX — keep the selftest silent
	ux_hud._toggle_pause()
	var ux_pause_shown: bool = ux_hud.pause_overlay_visible() and get_tree().paused
	ux_hud._toggle_pause()
	_check("pause-overlay-toggles",
		ux_pause_shown and not ux_hud.pause_overlay_visible() and not get_tree().paused)
	# reset_pause (restart / scene-change path) force-hides the scrim.
	ux_hud._toggle_pause()
	ux_hud.reset_pause()
	_check("pause-overlay-reset-hides",
		not ux_hud.pause_overlay_visible() and not get_tree().paused)
	# set_can_pause(false) (game-end/cinematic window) can never strand a paused scrim:
	# it resets pause state so the frozen tree always has a way out.
	ux_hud._toggle_pause()
	ux_hud.set_can_pause(false)
	var ux_pause_gate: bool = not ux_hud.pause_overlay_visible() and not get_tree().paused
	ux_hud.set_can_pause(true)
	_check("pause-overlay-cinematic-guard", ux_pause_gate)

	# (1b) Combo window on GAME time. Pure helper: window edge is inclusive.
	var ux_gm_script: Variant = load("res://scripts/GameManager.gd")
	_check("coin-combo-window-helper",
		ux_gm_script.combo_after_kill(4, 10.0, 10.0 + GameConfig.COIN_FX_COMBO_WINDOW) == 5
		and ux_gm_script.combo_after_kill(4, 10.0, 10.0 + GameConfig.COIN_FX_COMBO_WINDOW + 0.01) == 0)
	# Live path on a bare GameManager (never in the tree — _ready doesn't run) with
	# _run_time driven by hand. Wall-clock time between these synchronous calls is ~0ms,
	# so the expiry below can ONLY come from the game-time window — a Time.get_ticks_msec
	# implementation would see Δwall≈0, keep the combo, and FAIL (mutation guard).
	var ux_gm: Node = ux_gm_script.new()
	var ux_coins_mem: int = SaveManager.get_total_coins()
	ux_gm._run_time = 10.0
	ux_gm._award_coin(Vector3.ZERO)  # first kill: combo 0
	var ux_combo0: bool = ux_gm._coin_combo == 0
	# Simulated pause between kills: any amount of wall time may pass while game time
	# stands still — the combo survives because only +0.5s of GAME time elapsed.
	ux_gm._run_time = 10.5
	ux_gm._award_coin(Vector3.ZERO)
	_check("coin-combo-survives-pause", ux_combo0 and ux_gm._coin_combo == 1)
	ux_gm._run_time = 20.0  # +9.5s game time (Δwall still ~0) -> window expired
	ux_gm._award_coin(Vector3.ZERO)
	_check("coin-combo-expires-by-game-time", ux_gm._coin_combo == 0)
	ux_gm.free()
	SaveManager.add_coins(ux_coins_mem - SaveManager.get_total_coins())  # roll back the 3 test coins (memory only)

	# (1c) Sting reserved voice: win/lose route to a dedicated player OUTSIDE the 8-voice
	# round-robin pool, so coin-tick spam can never evict a playing sting. Structural
	# check (headless audio playback is a safe no-op): the sting player keeps its stream
	# while 20 ticks cycle the pool twice+, and no pool voice ever carries the sting stream.
	AudioManager._muted = false  # sfx() early-returns when muted — the routing must actually run
	AudioManager.sfx("win")
	var ux_sting_stream: AudioStream = AudioManager._sting_player.stream
	var ux_sting_set: bool = ux_sting_stream != null
	for _uxt in range(20):
		AudioManager.sfx("coin_tick", 0.0, 1.0, GameConfig.COIN_FX_TICK_DB)
	var ux_pool_clean := true
	for ux_pv in AudioManager._sfx_pool:
		if ux_pv.stream == ux_sting_stream:
			ux_pool_clean = false
	_check("sting-survives-tick-spam",
		ux_sting_set and AudioManager._sting_player.stream == ux_sting_stream
		and ux_pool_clean and not AudioManager._sfx_pool.has(AudioManager._sting_player))
	AudioManager.sfx("lose")  # the other sting event shares the same reserved voice
	_check("sting-routes-lose",
		AudioManager._sting_player.stream != null
		and AudioManager._sting_player.stream != ux_sting_stream)
	# Silence + drop the touched streams so nothing is held at exit (audio-leak warning guard).
	AudioManager._sting_player.stop()
	AudioManager._sting_player.stream = null
	for ux_pv2 in AudioManager._sfx_pool:
		ux_pv2.stop()
		ux_pv2.stream = null
	AudioManager._muted = true  # silent again for the rest of the section

	# (2) Defeat cause: pure string selection + result-panel detail line.
	_check("defeat-cause-strings",
		ux_gm_script.defeat_cause_text(ux_gm_script.DamageCause.ENEMY_HIT) == GameConfig.TEXT_LOSE_CAUSE_ENEMY
		and ux_gm_script.defeat_cause_text(ux_gm_script.DamageCause.DROWN_DRAIN) == GameConfig.TEXT_LOSE_CAUSE_DROWN
		and ux_gm_script.defeat_cause_text(ux_gm_script.DamageCause.NONE) == "")
	ux_hud.show_result("임무 실패", Color(1, 0.24, 0), 3, 1, 9, GameConfig.TEXT_LOSE_CAUSE_DROWN)
	_check("result-detail-line-on-lose",
		ux_hud.result_detail_text() == GameConfig.TEXT_LOSE_CAUSE_DROWN
		and ux_hud._result_detail_label.visible)
	ux_hud.show_result("도착!", Color(0.3, 0.8, 0.3), 7, 3, 9)  # win path: no detail line
	_check("result-detail-hidden-on-win", not ux_hud._result_detail_label.visible)

	# (3) "다음 스테이지" on the win panel: shown when a next stage exists, absent on the
	# last stage; the primary CTA tops the stack and pushes retry/menu down (and back up).
	_check("next-stage-gate-static",
		ux_gm_script.has_next_stage(0, 10) and not ux_gm_script.has_next_stage(9, 10)
		and not ux_gm_script.has_next_stage(0, 1))
	var ux_next_fired := {"n": 0}
	ux_hud.next_stage_pressed.connect(func() -> void: ux_next_fired["n"] += 1)
	ux_hud.show_result("도착!", Color(0.3, 0.8, 0.3), 7, 3, 9, "", true)
	var ux_next_shown: bool = ux_hud.result_next_button().visible \
		and is_equal_approx(ux_hud.result_next_button().position.y, Hud.RESULT_BTN_TOP) \
		and is_equal_approx(ux_hud.result_retry_button().position.y, Hud.RESULT_BTN_TOP + Hud.RESULT_BTN_STEP)
	ux_hud.result_next_button().emit_signal("pressed")  # muted — button SFX silent
	_check("result-next-btn-on-win", ux_next_shown and ux_next_fired["n"] == 1)
	ux_hud.show_result("도착!", Color(0.3, 0.8, 0.3), 7, 3, 9, "", false)  # last stage: omitted
	_check("result-next-btn-absent-on-last",
		not ux_hud.result_next_button().visible
		and is_equal_approx(ux_hud.result_retry_button().position.y, Hud.RESULT_BTN_TOP))
	ux_hud.hide_result()

	# (4) First-run onboarding: save-schema typing, accessors, gating statics, overlay contract.
	_check("first-run-flag-schema",
		SaveManager._data.has("first_run_done")
		and SaveManager.merged_with_defaults({"first_run_done": false}, {"first_run_done": true})["first_run_done"] == true
		and SaveManager.merged_with_defaults({"first_run_done": false}, {"first_run_done": "yes"})["first_run_done"] == false)
	var ux_first_prev = SaveManager._data["first_run_done"]
	SaveManager._data["first_run_done"] = true
	var ux_first_true: bool = SaveManager.is_first_run_done()
	SaveManager._data["first_run_done"] = false  # left false on purpose: the boot below must NOT flip it
	_check("first-run-accessor", ux_first_true and not SaveManager.is_first_run_done())
	_check("onboarding-gate-static",
		ux_gm_script.should_show_onboarding(0, false, false)
		and not ux_gm_script.should_show_onboarding(1, false, false)
		and not ux_gm_script.should_show_onboarding(0, true, false)
		and not ux_gm_script.should_show_onboarding(0, false, true))
	# Overlay contract: visible after show, EVERY control ignores mouse input, repeat-show
	# is a no-op, dismiss flips visibility immediately (fade is cosmetic) and is idempotent.
	ux_hud.show_onboarding_hint()
	var ux_ob_root: Control = ux_hud._onboard_root
	var ux_ob_ignores := true
	var ux_ob_stack: Array = [ux_ob_root]
	while not ux_ob_stack.is_empty():
		var ux_ob_n: Node = ux_ob_stack.pop_back()
		if ux_ob_n is Control and (ux_ob_n as Control).mouse_filter != Control.MOUSE_FILTER_IGNORE:
			ux_ob_ignores = false
		ux_ob_stack.append_array(ux_ob_n.get_children())
	ux_hud.show_onboarding_hint()  # second call must not duplicate the overlay
	var ux_ob_single: bool = ux_hud._onboard_root == ux_ob_root
	_check("onboarding-overlay-ignores-input",
		ux_hud.onboarding_visible() and ux_ob_ignores and ux_ob_single)
	ux_hud.dismiss_onboarding_hint()
	ux_hud.dismiss_onboarding_hint()  # double dismiss must be safe
	_check("onboarding-dismiss-immediate", not ux_hud.onboarding_visible())
	ux_hud.free()

	# Live boot: a headless Main.tscn boot must neither show the onboarding overlay nor
	# write the first_run flag (keeps THESE e2e boots deterministic on a live save), the
	# defeat causes must record on the real callbacks, and the game-time clock must tick.
	var ux_stage_prev: int = StageState.current
	StageState.current = 0
	var ux_main: Node = (load("res://Main.tscn") as PackedScene).instantiate()
	add_child(ux_main)
	await get_tree().process_frame  # GameManager._ready (incl. _maybe_show_onboarding)
	var ux_main_hud: Hud = ux_main._hud
	_check("onboarding-headless-gated",
		not ux_main_hud.onboarding_visible()
		and SaveManager._data["first_run_done"] == false)
	ux_main._on_grail_damaged()
	var ux_cause_enemy: bool = ux_main._last_damage_cause == ux_gm_script.DamageCause.ENEMY_HIT
	ux_main._drown_player(6, 0.0)  # zero delta: records the cause without draining HP
	_check("defeat-cause-recorded-live",
		ux_cause_enemy and ux_main._last_damage_cause == ux_gm_script.DamageCause.DROWN_DRAIN)
	var ux_rt0: float = ux_main._run_time
	await get_tree().process_frame
	await get_tree().process_frame
	_check("run-time-advances", ux_main._run_time > ux_rt0)
	ux_main.free()
	AudioManager.stop_bgm()  # this boot restarted the gameplay BGM — same release dance as above
	AudioManager._bgm_player.stream = null
	await get_tree().create_timer(0.1).timeout
	SaveManager._data["first_run_done"] = ux_first_prev
	StageState.current = ux_stage_prev
	AudioManager._muted = ux_prev_mute

	# --- level editor P1 (260720) ---
	# 레벨 에디터 P1 수정 가드(로직 레벨 — 에디터 UI 씬 부팅 없음).
	var lep_le := load("res://scripts/LevelEditor.gd")
	var lep_levels_before: Array = StageState.editable_data()["levels"].duplicate(true)
	var lep_stage_before: int = StageState.current
	var lep_had_custom := FileAccess.file_exists(StageState.CUSTOM_LEVELS_PATH)
	# 1) 헤드리스 영속 가드: persist=true여도 user:// 파일 상태를 바꾸지 않고,
	#    커스텀 활성으로 표시하지도 않는다(읽기 가드와 모순 없는 상태 쌍).
	var lep_err := StageState.replace_levels(lep_levels_before.duplicate(true), true)
	_check("leveleditor-headless-persist-guard",
		lep_err == ""
		and FileAccess.file_exists(StageState.CUSTOM_LEVELS_PATH) == lep_had_custom
		and not StageState.is_custom_active())
	StageState.clear_custom_levels()  # 헤드리스: 파일 삭제 없이 reload만 수행해야 한다
	_check("leveleditor-headless-clear-guard",
		FileAccess.file_exists(StageState.CUSTOM_LEVELS_PATH) == lep_had_custom)
	# 2) 영속 스냅샷 복원(기본값 복원 undo 경로): active 스냅샷을 되돌리면 in-memory
	#    레벨이 스냅샷 내용으로 복원된다(헤드리스에선 파일 없이 상태만).
	var lep_mod: Array = lep_levels_before.duplicate(true)
	lep_mod[1]["name"] = "복원 검증"
	var lep_restore_err: String = StageState.restore_persist_snapshot({"active": true, "levels": lep_mod})
	_check("leveleditor-undo-restores-persist-state",
		lep_restore_err == "" and StageState.stage_name(1) == "복원 검증"
		and FileAccess.file_exists(StageState.CUSTOM_LEVELS_PATH) == lep_had_custom)
	StageState.reload_levels()
	# 3) undo 엔트리 규약: 영속 상태를 나르는 엔트리의 역방향 엔트리만 현재 영속
	#    상태를 나른다(undo↔redo 대칭) — 일반 엔트리는 데이터만.
	var lep_plain: Dictionary = lep_le.make_undo_entry("{\"a\":1}")
	var lep_pentry: Dictionary = lep_le.make_undo_entry("{\"a\":1}", {"active": false, "levels": []})
	var lep_inv_plain: Dictionary = lep_le.inverse_undo_entry(lep_plain, "{\"b\":2}", {"active": true, "levels": []})
	var lep_inv_persist: Dictionary = lep_le.inverse_undo_entry(lep_pentry, "{\"b\":2}", {"active": true, "levels": []})
	_check("leveleditor-undo-entry-inverse",
		lep_plain["persist"] == null and lep_inv_plain["persist"] == null
		and lep_pentry["persist"] != null and lep_inv_persist["persist"] != null
		and bool(lep_inv_persist["persist"]["active"]))
	# 4) 슬라이더 코얼레싱 정책: 드래그 밖 즉시 push / 드래그 첫 틱 스냅샷 push /
	#    이후 틱 push 없음(제스처당 undo 1엔트리 — 히스토리 증발 방지).
	_check("leveleditor-slider-undo-coalesce",
		lep_le.slider_undo_action(false, false) == "push_now"
		and lep_le.slider_undo_action(true, true) == "push_snapshot"
		and lep_le.slider_undo_action(true, false) == "skip")
	# 5) 플레이테스트 샌드박스: 종료 시 선택/소스/세이브(코인·BEST·해금) 원상 복원 —
	#    초안 플레이가 진행도를 쓰거나 스테이지 잠금을 우회하지 못한다.
	var lep_draft: Array = lep_levels_before.duplicate(true)
	lep_draft[1]["name"] = "초안 프리뷰"
	var lep_save_json := JSON.stringify(SaveManager._data)
	var lep_src_before := StageState.source_label()
	StageState.current = 0
	var lep_begin_err := StageState.begin_editor_playtest(lep_draft, 1)
	var lep_in_playtest: bool = StageState.is_editor_playtest() and StageState.current == 1 and StageState.stage_name(1) == "초안 프리뷰"
	SaveManager.add_coins(7)
	SaveManager._data["best_score"] = int(SaveManager._data["best_score"]) + 999
	StageState.end_editor_playtest()
	_check("leveleditor-playtest-sandbox-restores",
		lep_begin_err == "" and lep_in_playtest
		and not StageState.is_editor_playtest()
		and StageState.current == 0
		and StageState.stage_name(1) != "초안 프리뷰"
		and StageState.source_label() == lep_src_before
		and JSON.stringify(SaveManager._data) == lep_save_json)
	# 6) 초안 스태시 왕복: 1회 회수(pop) 후에는 비어 있다.
	StageState.stash_editor_draft({"version": 1, "levels": lep_draft}, 1)
	var lep_taken := StageState.take_editor_draft()
	_check("leveleditor-draft-stash-roundtrip",
		not lep_taken.is_empty() and int(lep_taken["sel"]) == 1
		and StageState.take_editor_draft().is_empty())
	# 7) 더티 판정: JSON 왕복(int→float)은 더티 아님, 실제 편집만 더티.
	var lep_roundtrip: Array = JSON.parse_string(JSON.stringify(lep_levels_before))
	var lep_edit: Array = lep_levels_before.duplicate(true)
	lep_edit[0]["name"] = "더티"
	_check("leveleditor-dirty-canonical",
		lep_le.canonical_levels_json(lep_roundtrip) == lep_le.canonical_levels_json(StageState.stages())
		and lep_le.canonical_levels_json(lep_edit) != lep_le.canonical_levels_json(StageState.stages()))
	StageState.current = lep_stage_before
	# --- /level editor P1 (260720) ---

	# --- character parity P1 (260720): procedural voxel hero glb + canonical roster names ---
	# Voxel hero glb (tools/build_hero_glb.gd → glbs/hero_voxel.glb): Player's NEW top visual
	# priority. Gates: scene_loadable (build-fallback prediction contract), CharacterMesh build,
	# baked texture+emission material (vertex-color-only meshes import WHITE — slime precedent),
	# and NATIVE_HEIGHT registration that matches the actual mesh AABB (an unregistered glb gets
	# FALLBACK_NATIVE_H 45 → the hero would spawn ~40x too small; a stale value skews scale).
	_check("hero-voxel-scene-loadable", CharacterMesh.scene_loadable(Player.HERO_VOXEL_GLB))
	var hv := CharacterMesh.build(Player.HERO_VOXEL_GLB, Player.HERO_VOXEL_HEIGHT)
	var hv_ok := not hv.is_empty()
	var hv_tex_ok := false
	var hv_scaled_h := 0.0
	if hv_ok:
		var hv_mesh := _first_mesh_instance(hv["model"])
		if hv_mesh != null and hv_mesh.mesh != null and hv_mesh.mesh.get_surface_count() > 0:
			var hv_mat := hv_mesh.mesh.surface_get_material(0) as BaseMaterial3D
			hv_tex_ok = hv_mat != null and hv_mat.albedo_texture != null \
					and hv_mat.emission_enabled and hv_mat.emission_texture != null
			# Static single-mesh model at identity transform: mesh AABB = native AABB, so the
			# scaled height must land on the build target iff NATIVE_HEIGHT matches reality.
			hv_scaled_h = hv_mesh.mesh.get_aabb().size.y * (hv["model"] as Node3D).scale.y
		(hv["pivot"] as Node).free()
	_check("hero-voxel-glb-loads", hv_ok)
	_check("hero-voxel-glb-textured", hv_tex_ok)
	_check("hero-voxel-native-height",
		CharacterMesh.NATIVE_HEIGHT.has(Player.HERO_VOXEL_GLB)
		and absf(hv_scaled_h - Player.HERO_VOXEL_HEIGHT) < Player.HERO_VOXEL_HEIGHT * 0.02)
	# Canonical roster display names (260720; ids ravi/sohee/aron are save keys — unchanged):
	# 레온(전사 W) / 루미엘(힐러 S) / 포포(마법사 D). Display text only.
	var hv_names := []
	for hv_d in HeroRoster.DEFS:
		hv_names.append(String(hv_d["name"]))
	_check("roster-canonical-names", hv_names == ["레온", "루미엘", "포포"]
		and HeroRoster.hero_at(0).name == "레온"
		and HeroRoster.hero_at(1).name == "루미엘"
		and HeroRoster.hero_at(2).name == "포포")
	# --- /character parity P1 (260720) ---

	_test_kit_crash()

	print("[selftest] ALL PASS" if _fail == 0 else "[selftest] %d FAIL" % _fail)
	get_tree().quit(0 if _fail == 0 else 1)

# Inject one forward swipe (press → 200px upward drag → release) through the OS input
# pipeline, mid-screen: below the top bar, above the hero cards. Upward (screen -y)
# resolves to the forward direction and is a non-tap gesture.
func _e2e_swipe_forward() -> void:
	var press := InputEventScreenTouch.new()
	press.pressed = true
	press.index = 0
	press.position = Vector2(540, 1400)
	Input.parse_input_event(press)
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = Vector2(540, 1200)
	Input.parse_input_event(drag)
	var rel := InputEventScreenTouch.new()
	rel.pressed = false
	rel.index = 0
	rel.position = Vector2(540, 1200)
	Input.parse_input_event(rel)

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

func _image_magenta_fringe_count(image: Image) -> int:
	var count := 0
	for y in range(image.get_height()):
		for x in range(image.get_width()):
			var pixel := image.get_pixel(x, y)
			if pixel.a > 0.05 and pixel.r > 0.88 and pixel.b > 0.88 and pixel.g < 0.18:
				count += 1
	return count

func _atlas_cells_have_clear_edges(image: Image, columns: int, rows: int) -> bool:
	var cell_w := floori(float(image.get_width()) / columns)
	var cell_h := floori(float(image.get_height()) / rows)
	for row in range(rows):
		for column in range(columns):
			var left := column * cell_w
			var right := left + cell_w - 1
			var top := row * cell_h
			var bottom := top + cell_h - 1
			for x in range(left, right + 1):
				if image.get_pixel(x, top).a > 0.01 or image.get_pixel(x, bottom).a > 0.01:
					return false
			for y in range(top, bottom + 1):
				if image.get_pixel(left, y).a > 0.01 or image.get_pixel(right, y).a > 0.01:
					return false
	return true

# --- Gangnam Crash minigame sim + generated-art contract (260720) ----------
# Pure-logic port of kit-crash.html: deterministic box field, gauge → launch →
# bounce physics → stop. All checks are seeded (no randi) so CI is stable.
# The sim is load()ed at runtime (not referenced via class_name) so this file
# still parses standalone under pre-commit --check-only outside this project.
func _test_kit_crash() -> void:
	var KCS = load("res://scripts/KitCrashSim.gd")

	# Gangnam reskin asset contract. These checks intentionally live beside the
	# unchanged sim suite so missing imports or malformed generated sheets fail CI.
	var art_root := "res://assets/kitcrash/gangnam/"
	var transparent_paths := [
		"vehicles/taxi-orange.png",
		"vehicles/bus-blue.png",
		"vehicles/delivery-van-red.png",
		"vehicles/traffic-gray.png",
		"launcher/crane-body.png",
		"launcher/crane-boom.png",
		"fx/explosion-sheet.png",
		"fx/smoke-sheet.png",
	]
	var art_load_ok := true
	var alpha_ok := true
	var magenta_ok := true
	for relative_path in transparent_paths:
		var texture := load(art_root + relative_path) as Texture2D
		art_load_ok = art_load_ok and texture != null
		if texture != null:
			var image := texture.get_image()
			alpha_ok = alpha_ok and image != null \
				and image.get_pixel(0, 0).a < 0.01 \
				and image.get_pixel(image.get_width() - 1, 0).a < 0.01 \
				and image.get_pixel(0, image.get_height() - 1).a < 0.01 \
				and image.get_pixel(image.get_width() - 1, image.get_height() - 1).a < 0.01
			magenta_ok = magenta_ok and image != null \
				and _image_magenta_fringe_count(image) <= 64
	var backgrounds_ok := true
	for filename in ["background-a.png", "background-b.png", "background-c.png"]:
		var texture := load(art_root + "backgrounds/" + filename) as Texture2D
		art_load_ok = art_load_ok and texture != null
		backgrounds_ok = backgrounds_ok and texture != null \
			and texture.get_width() >= 1200 and texture.get_height() >= 700
	var explosion := load(art_root + "fx/explosion-sheet.png") as Texture2D
	var smoke := load(art_root + "fx/smoke-sheet.png") as Texture2D
	var sheets_ok := explosion != null and smoke != null \
		and explosion.get_size() == Vector2(512, 768) \
		and smoke.get_size() == Vector2(512, 512) \
		and int(explosion.get_width() / 256) * int(explosion.get_height() / 256) == 6 \
		and int(smoke.get_width() / 256) * int(smoke.get_height() / 256) == 4
	var frame_edges_ok := sheets_ok \
		and _atlas_cells_have_clear_edges(explosion.get_image(), 2, 3) \
		and _atlas_cells_have_clear_edges(smoke.get_image(), 2, 2)
	_check("kitcrash-gangnam-assets-load", art_load_ok)
	_check("kitcrash-gangnam-assets-alpha", alpha_ok)
	_check("kitcrash-gangnam-assets-no-magenta-fringe", magenta_ok)
	_check("kitcrash-gangnam-backgrounds-size", backgrounds_ok)
	_check("kitcrash-gangnam-fx-frame-counts", sheets_ok)
	_check("kitcrash-gangnam-fx-clear-cell-edges", frame_edges_ok)

	# Box field: same seed → identical layout; gaps/types/flags within contract.
	var boxes_a: Array = KCS.gen_boxes(7)
	var boxes_b: Array = KCS.gen_boxes(7)
	var gen_same: bool = boxes_a.size() == boxes_b.size() and boxes_a.size() > 0
	var gen_ok := true
	var prev_x: float = float(KCS.BOX_FROM)
	for i in boxes_a.size():
		var ba: Dictionary = boxes_a[i]
		if gen_same:
			var bb: Dictionary = boxes_b[i]
			gen_same = ba["x"] == bb["x"] and ba["type"] == bb["type"]
		var gap: float = float(ba["x"]) - prev_x
		gen_ok = gen_ok and gap >= float(KCS.BOX_GAP_MIN) - 0.001 \
			and gap <= float(KCS.BOX_GAP_MIN) + float(KCS.BOX_GAP_VAR) + 0.001 \
			and String(ba["type"]) in ["kit", "rainbow", "wet"] and not bool(ba["hit"])
		prev_x = float(ba["x"])
	_check("kitcrash-boxgen-deterministic", gen_same)
	_check("kitcrash-boxgen-gaps-types", gen_ok)

	# Gauge ping-pongs inside [0,1] and lock_angle maps 0→ANGLE_MIN, 1→ANGLE_MAX.
	var g = KCS.new(1, 0.0)
	var gauge_ok := true
	var saw_down := false
	for i in 240:
		g.step(1.0 / 60.0)
		gauge_ok = gauge_ok and g.gauge >= 0.0 and g.gauge <= 1.0
		saw_down = saw_down or g.gauge_dir < 0.0
	_check("kitcrash-gauge-pingpong", gauge_ok and saw_down and g.phase == "angle")
	g.gauge = 0.0
	g.lock_angle()
	var min_angle: float = float(g.angle)
	var g2 = KCS.new(1, 0.0)
	g2.gauge = 1.0
	g2.lock_angle()
	_check("kitcrash-angle-lock-bounds",
		absf(min_angle - float(KCS.ANGLE_MIN)) < 0.001
		and absf(float(g2.angle) - float(KCS.ANGLE_MAX)) < 0.001
		and g.phase == "power" and g2.phase == "power")

	# Launch after CRASH_TIME: velocity matches angle/power exactly; smash is
	# air-only and finite; a wet box brakes vx; a kit box relaunches + refills.
	g.gauge = 0.5
	g.lock_power()
	var pre_smash: bool = g.do_smash()  # crash phase: must refuse
	for i in ceili(float(KCS.CRASH_TIME) * 60.0) + 1:
		g.step(1.0 / 60.0)
	var v: float = float(KCS.V_MIN) + 0.5 * (float(KCS.V_MAX) - float(KCS.V_MIN))
	var a: float = deg_to_rad(float(KCS.ANGLE_MIN))
	_check("kitcrash-launch-velocity", g.phase == "fly" and not pre_smash
		and absf(float(g.vx) - cos(a) * v) < v * 0.02 and float(g.vy) < 0.0
		and g.events.size() >= 3 and String(g.events[2]) == "launch")
	var smash_ok: bool = g.do_smash() and int(g.smash) == int(KCS.SMASH_MAX) - 1 \
		and bool(g.smash_pending)
	var refused := 0
	for i in int(KCS.SMASH_MAX) + 2:
		if not g.do_smash():
			refused += 1
	# Grounded refusal branch (fly phase, rolling on the ground, charges available).
	g.grounded = true
	g.smash = int(KCS.SMASH_MAX)
	var grounded_refused: bool = not g.do_smash() and int(g.smash) == int(KCS.SMASH_MAX)
	_check("kitcrash-smash-air-only-capped", smash_ok and refused >= 2 and grounded_refused)

	var wet = KCS.new(2, 0.0)
	wet.phase = "fly"
	wet.grounded = false
	wet.vx = 1000.0
	wet.vy = 0.0
	wet.py = float(KCS.GROUND_Y)
	wet.boxes = [{"x": wet.px, "type": "wet", "hit": false}]
	wet.step(0.001)
	_check("kitcrash-wet-box-brakes", bool(wet.boxes[0]["hit"])
		and float(wet.vx) < 1000.0 * float(KCS.WET_VX) * 1.05
		and float(wet.vx) > 1000.0 * float(KCS.WET_VX) * 0.95
		and wet.events.size() > 0
		and String(wet.events[wet.events.size() - 1]) == "box:wet")

	var kit = KCS.new(3, 0.0)
	kit.phase = "fly"
	kit.grounded = false
	kit.smash = 0
	kit.vx = 500.0
	kit.vy = 100.0
	kit.py = float(KCS.GROUND_Y) - 10.0
	kit.boxes = [{"x": kit.px, "type": "kit", "hit": false}]
	kit.step(0.001)
	# Setup has |vy|*KEEP < BOUNCE_MIN, so the relaunch must be exactly -KIT_BOUNCE_MIN
	# and vx exactly 500*KIT_VX (±1% for the frame's friction) — two-sided so an
	# over-strong effect fails too.
	_check("kitcrash-kit-box-relaunch", bool(kit.boxes[0]["hit"])
		and absf(float(kit.vy) + float(KCS.KIT_BOUNCE_MIN)) < float(KCS.KIT_BOUNCE_MIN) * 0.01
		and absf(float(kit.vx) - 500.0 * float(KCS.KIT_VX)) < 500.0 * float(KCS.KIT_VX) * 0.01
		and not bool(kit.grounded) and int(kit.smash) == 1)

	# Seeded full-run fuzz: every run terminates in 'stopped' with finite state,
	# in-range meters, and session-best carryover exactly max(prev, dist).
	var carried_best := 0.0
	var runs_ok := true
	var best_ok := true
	var fuzz_runs := 60
	for run_i in fuzz_runs:
		var sim = KCS.new(run_i + 1, carried_best)
		var rr = KCS.Lcg.new(9000 + run_i)
		for i in 1 + int(rr.nextf() * 90.0):
			sim.step(1.0 / 60.0)
		sim.lock_angle()
		for i in 1 + int(rr.nextf() * 70.0):
			sim.step(1.0 / 60.0)
		sim.lock_power()
		var guard := 0
		while sim.phase != "stopped" and guard < 20000:
			guard += 1
			sim.step(1.0 / 60.0)
			if sim.phase == "fly" and not sim.grounded:
				var roll: float = rr.nextf()
				if roll < 0.004:
					sim.do_smash()
				elif roll < 0.010:
					sim.set_boost(true)
				elif roll < 0.016:
					sim.set_boost(false)
			runs_ok = runs_ok and sim.smash >= 0 and int(sim.smash) <= int(KCS.SMASH_MAX) \
				and sim.boost >= 0.0 and float(sim.boost) <= float(KCS.BOOST_MAX)
		var finite: bool = is_finite(float(sim.px)) and is_finite(float(sim.py)) \
			and is_finite(float(sim.vx)) and is_finite(float(sim.vy)) \
			and is_finite(float(sim.dist))
		runs_ok = runs_ok and sim.phase == "stopped" and finite and sim.dist >= 0.0 \
			and float(sim.dist) <= float(KCS.BOX_FIELD_M) * 2.0 \
			and not sim.result.is_empty() \
			and String(sim.events[sim.events.size() - 1]).begins_with("stop:")
		best_ok = best_ok \
			and absf(float(sim.best) - maxf(carried_best, float(sim.dist))) < 0.001 \
			and bool(sim.new_best) == (float(sim.dist) > carried_best)
		carried_best = float(sim.best)
	_check("kitcrash-fuzz-%d-runs-terminate" % fuzz_runs, runs_ok)
	_check("kitcrash-fuzz-best-carryover", best_ok and carried_best > 0.0)
# --- /Gangnam Crash minigame (260720) --------------------------------------
