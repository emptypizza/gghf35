extends Node3D

enum State { PLAYING, WIN, LOSE }
var _state := State.PLAYING

# 마지막으로 성배(호위 HP)에 피해를 준 원인 — 패배 결과 화면의 사유 한 줄이 읽는다.
# ENEMY_HIT: 적 근접 히트(_on_grail_damaged), DROWN_DRAIN: 용사 익사 드레인(_drown_player).
enum DamageCause { NONE, ENEMY_HIT, DROWN_DRAIN }
var _last_damage_cause := DamageCause.NONE

var _grail: Grail
var _player: Player
var _move_guide: MoveGuide  # 발밑 이동 가이드 reticle(플레이어 자식 아님) — 재시작 시 직접 해제해야 누수 안 남.
var _move_trail: MoveTrail  # 이동 궤적: 자발적으로 밟은 셀을 칠하는 시각 전용 노드 — 재시작 시 직접 해제.
var _enemies: Array[Enemy] = []
# 호위 NPC: 영웅 인덱스 → 마차에 붙은 동행 pivot. 시작 시 비어 있고, HUD 영웅 카드로 소환/해제한다.
var _escorts: Dictionary = {}
var _board: Board
var _logs: Array[Log] = []
var _coins: int = 0
var _best: int = 0
# Kill-combo state for the coin FX: kills within COIN_FX_COMBO_WINDOW of each other
# raise the combo (0 = first kill), which raises the chime pitch and coin count.
# The window is measured on _run_time (unpaused GAME time), NOT wall clock: _run_time
# only advances in _process, which halts while the tree is paused — so a long pause
# (or Android background) can never silently expire an active combo.
var _coin_combo: int = 0
var _coin_combo_last_time: float = -1.0e9  # _run_time seconds of the previous kill
var _run_time: float = 0.0  # accumulated PLAYING-state game time (pauses with the tree)
var _enemy_spawner := EnemySpawner.new()
var _hud: Hud
var _camera: Camera3D
var _cam_dir: CameraDirector  # 시네마틱 카메라 레이어(셰이크·인트로·승/패 무빙)
var _lb_top: ColorRect        # 시네마틱 레터박스 상/하 바(승/패 무빙 동안 인, 재시작 시 아웃)
var _lb_bot: ColorRect
var _lb_tween: Tween

# 물 익사 점진 피해 + 땅으로 넉백: 플레이어가 물에 잠겨 있는 동안 호위(Grail) HP를 초당 조금씩 깎고
# (좌상단 HP 바가 부드럽게 줄어든다), 짧게 잠기면 곧바로 "물에 들어오기 직전 밟고 있던 땅"으로
# 넉백(첨벙 모션)시켜 되돌린다 → 빠진 자리에서 앞이 아니라 왔던 땅으로 튕겨 나간다.
const WATER_DROWN_DPS := 1.0          # 잠겨 있는 동안 초당 깎이는 HP(약 1초당 1칸)
const WATER_RESCUE_DELAY := 0.5       # 이만큼 잠기면(짧게 피해 입고) 직전 땅으로 넉백
const WATER_SPLASH_INTERVAL := 0.45   # 첨벙 연출/사운드 주기(매 프레임 스팸 방지)
var _drown_timer: float = 0.0
var _splash_fx_timer: float = 0.0
var _drowning_frame: bool = false     # 이번 프레임에 익사 판정이 났는지(아니면 타이머 리셋)
var _player_last_safe: Vector2i = Vector2i.ZERO  # 물에 빠지기 직전 마지막으로 밟고 있던 안전 셀(땅·다리)

# FX용 캐시 리소스(끊김 완화): 적 처치/익사 이펙트가 매번 Mesh/Material을 새로 만들면
# 전투가 격해질 때 할당·셰이더 변형 컴파일이 몰려 프레임이 튄다. 1회 만들어 재사용한다.
# (폭발 플래시의 발광 머티리얼만 트윈 애니메이션 때문에 인스턴스별로 둔다.)
var _flash_mesh: SphereMesh
var _shard_mesh: BoxMesh        # 표면 0에 발광 파편 머티리얼이 박힌 공유 메시
var _splash_drop_mesh: SphereMesh  # 표면 0에 물방울 머티리얼이 박힌 공유 메시

func _ready() -> void:
	randomize()  # 적 스폰 위치 + 일반몹 종류가 매 실행마다 달라지게 시드 초기화
	_apply_stage_config()
	_best = SaveManager.get_best()
	# Restore the persisted input mode BEFORE the HUD builds — the toggle button reads
	# the flag for its initial label/color.
	GameConfig.auto_move_enabled = SaveManager.get_auto_move()
	AudioManager.play_bgm("gameplay")
	_setup_input()
	_build_environment()
	_build_fx_resources()
	_build_board()
	_spawn_logs()

	_hud = Hud.new()
	add_child(_hud)
	_build_letterbox()
	_hud.hop_requested.connect(func(dir: Vector2i, tap: bool) -> void:
		if _state != State.PLAYING:
			return  # ignore taps once the game is over (keyboard hops stop via _freeze_actors)
		_player.apply_gesture(dir, tap))
	_hud.auto_move_toggled.connect(func(enabled: bool) -> void:
		if not enabled and is_instance_valid(_player):
			_player.stop_auto_move())  # turning the toggle OFF mid-cruise releases the latch
	_hud.retry_pressed.connect(_restart)
	_hud.menu_pressed.connect(func() -> void:
		get_tree().paused = false  # 일시정지 상태가 새 씬으로 새지 않도록(게임오버 창 일시정지 하드락 방지)
		get_tree().change_scene_to_file("res://StageSelect.tscn"))
	# 승리 결과의 "다음 스테이지": 다음 스테이지를 선택하고 Main을 새로 로드한다
	# (StageSelect → Main과 동일 경로 — 보드/파괴 다리 레이아웃이 스테이지별로 달라
	# in-place _restart로는 재구성되지 않는다). 일시정지 누수 가드는 메뉴 경로와 동일.
	_hud.next_stage_pressed.connect(func() -> void:
		get_tree().paused = false
		StageState.select(StageState.current + 1)
		get_tree().change_scene_to_file("res://Main.tscn"))
	if Hud.MERCENARY_CARDS_ENABLED:
		_hud.hero_summon_toggled.connect(_toggle_escort)

	_spawn_actors()
	_cam_dir.snap(_camera, _grail, _player)
	_cam_dir.play_intro(_camera, true)  # 첫 진입: 풀 확립샷(시점이 잡히는 리빌)
	_warm_character_meshes()
	_maybe_show_onboarding()

# 첫 실행 온보딩 힌트: 스테이지1 최초 진입에서만(세이브 first_run_done 게이트), 헤드리스 제외
# (e2e 셀프테스트가 라이브 세이브로 Main.tscn을 부팅한다 — 오버레이도 플래그 기록도 없어야 결정적).
# 표시 즉시 플래그를 기록해 두 번 다시 안 뜬다. 해제: 첫 자발 hop(one-shot) 또는 힌트 타임아웃.
func _maybe_show_onboarding() -> void:
	var headless := DisplayServer.get_name() == "headless"
	if not should_show_onboarding(StageState.current, SaveManager.is_first_run_done(), headless):
		return
	SaveManager.mark_first_run_done()
	_hud.show_onboarding_hint()
	if is_instance_valid(_player):
		_player.hopped.connect(_on_onboarding_first_hop, CONNECT_ONE_SHOT)

func _on_onboarding_first_hop(_cx: int, _cz: int) -> void:
	if is_instance_valid(_hud):
		_hud.dismiss_onboarding_hint()

# 큰 캐릭터 glb를 백그라운드 스레드 로드로 예열한다 → 첫 영웅 카드 탭(호위 소환)·첫 강한 적 스폰
# 때의 메인 스레드 load() 히칭 제거(Android 실기기 가시적 스톨). 영웅 glb는 호위·플레이어 폴백이
# 공유하고, Boogeyman은 강한 적·재활용 잡몹이 쓴다. warm()이 없는 경로는 알아서 건너뛰므로
# 헤드리스/툴 체크아웃에서도 안전하다. (플레이어는 보통 빌보드라 glb를 안 쓰지만, glb 폴백을
# 타더라도 _spawn_actors가 먼저 load하며 캐시를 채우므로 여기서 중복 로드하지 않는다.)
func _warm_character_meshes() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if OS.has_feature("web"):
		return  # single-threaded wasm build (thread_support=false): a threaded warm can stall or hang
	var warm_paths: Array = []
	for hero in HeroRoster.all():
		warm_paths.append(hero.glb)
	warm_paths.append(Enemy.ENEMY_STRONG_GLB)
	warm_paths.append("res://scripts/glbs/cart.glb")  # grail wagon glb (small, cheap to preload; fills the cache).
	warm_paths.append(Player.HERO_VOXEL_GLB)  # top-priority voxel hero (small, fills the cache).
	warm_paths.append(Player.HEALER_GLB)  # hero Healer glb fallback — removes the first-spawn hitch if the voxel glb is missing.
	CharacterMesh.warm(warm_paths)

func _spawn_actors() -> void:
	_grail = Grail.new()
	add_child(_grail)
	_grail.reached_goal.connect(_on_win)
	_grail.died.connect(_on_lose)
	_grail.health_changed.connect(_hud.set_health)

	_player = Player.new()
	add_child(_player)
	_player_last_safe = Vector2i(_player.cx, _player.cz)  # 시작 셀(땅)을 직전 안전 셀로 초기화

	# 발밑 이동 가이드 reticle(시각 전용, 플레이어를 따라간다).
	# 멤버로 추적한다 — 플레이어 자식이 아니라 GameManager 자식이므로 _restart에서 직접 해제하지 않으면
	# 재시도마다 freed player를 가리키는 스테일 reticle(자식 4개)이 쌓인다.
	_move_guide = MoveGuide.new()
	add_child(_move_guide)
	_move_guide.attach(_player)

	# 이동 궤적(시각 전용): 자발적으로 밟은 셀을 칠한다. MoveGuide처럼 GameManager 자식이라
	# _restart에서 직접 해제한다(재시작 시 궤적 초기화). Player.hopped 신호에 연결된다.
	_move_trail = MoveTrail.new()
	add_child(_move_trail)
	_move_trail.attach(_player)

	# 시작할 때 마차 주변 호위는 아무도 없다(용병 카드 탭으로 골드를 내고 소환한다).
	_escorts.clear()
	_hud.set_summoned({})

	_hud.set_health(_grail.hp, _grail.max_hp)  # 초기값

# 호위 NPC가 마차에 붙는 위치(영웅 인덱스별 고정 슬롯: 좌 / 우 / 뒤).
const ESCORT_SLOTS := {
	0: Vector3(-1.15, 0.0, -0.25),
	1: Vector3(1.15, 0.0, -0.25),
	2: Vector3(0.0, 0.0, -1.35),
}
# 호위(수행원) 기본 HP. 몬스터와 부딪힐 때마다 1씩 깎이고 0이 되면 전사한다(3번 부딪히면 사망).
const ESCORT_HP := 3

# Pure summon-cost transition (static so the headless selftest can cover it without a
# scene). Returns {"allowed": bool, "coins": int} — the balance after a toggle attempt.
# Dismissal NEVER refunds: summon gold is spent, not deposited.
static func apply_summon_cost(coins: int, cost: int, summoning: bool) -> Dictionary:
	if not summoning:
		return {"allowed": true, "coins": coins}  # dismissal is free, no refund
	if coins < cost:
		return {"allowed": false, "coins": coins}
	return {"allowed": true, "coins": coins - cost}

# 영웅 카드 탭 → 그 영웅의 호위 NPC 소환/해제 토글. 이미 있으면 거두고, 없으면 불러낸다.
# Summoning costs the hero's gold price (HeroRoster cost): denied with a warning SFX if
# the run's coins can't cover it. Dismissal gives NO refund.
func _toggle_escort(index: int) -> void:
	if not Hud.MERCENARY_CARDS_ENABLED or _state != State.PLAYING or get_tree().paused:
		return  # no summon/dismiss (or its SFX/FX) on a finished or paused game
	if _escorts.has(index) and is_instance_valid(_escorts[index]):
		_dismiss_escort(index)  # no refund (see apply_summon_cost)
	else:
		var cost: int = HeroRoster.hero_at(index).cost
		var gate := apply_summon_cost(_coins, cost, true)
		if not bool(gate["allowed"]):
			# Deny: not enough gold. "lose" is the established negative/warning cue
			# (sfx_warning.wav); the card tap itself already played "button" in the HUD.
			AudioManager.sfx("lose")
			return
		_summon_escort(index)
		if _escorts.has(index) and is_instance_valid(_escorts[index]):
			# Deduct only after the escort actually spawned (mesh build can fail), and
			# synchronously — logical coin state never waits on FX (same as _award_coin).
			# Subtract (not a gate-snapshot overwrite) so a coin awarded mid-summon can
			# never be erased if this path ever gains an await/deferred hop.
			_coins -= cost
			if is_instance_valid(_hud):
				_hud.set_coins(_coins)
	if is_instance_valid(_hud):
		_hud.set_summoned(_summoned_set())

# 영웅 index의 호위 NPC를 마차 옆 슬롯에 불러낸다(전투 동행: 몬스터와 부딪히면 서로 1뎀).
# 솟아오르는 소환 연출 포함. HP는 pivot meta "hp"(=ESCORT_HP)로 들고 다닌다.
func _summon_escort(index: int) -> void:
	if not is_instance_valid(_grail):
		return
	if _escorts.has(index) and is_instance_valid(_escorts[index]):
		return
	var hero := HeroRoster.hero_at(index)
	var built := CharacterMesh.build(hero.glb, 1.15, ["Idle", "Idle01"])
	if built.is_empty():
		return
	var pivot: Node3D = built["pivot"]
	var slot: Vector3 = ESCORT_SLOTS.get(index, Vector3(0.0, 0.0, -1.35))
	pivot.position = slot
	pivot.rotation.y = PI  # 전진(+z)을 바라보게
	pivot.set_meta("hp", ESCORT_HP)  # 전투 HP(부딪힐 때마다 -1, 재소환 시 다시 가득).
	if built.get("anim") != null:
		CharacterMesh.play_loop(built["anim"], ["Walk01", "Idle01", "Idle"])
	pivot.add_child(CharacterMesh.make_blob_shadow(0.36))  # 동행 접지 그림자
	_grail.add_child(pivot)
	_escorts[index] = pivot

	# 소환 손맛: 0에서 솟아오르는 스케일-인 + 영웅색 발광 플래시 + 상승 반짝임 + 사운드.
	var base_scale: Vector3 = pivot.scale
	pivot.scale = Vector3.ZERO
	var stw := create_tween()
	stw.tween_property(pivot, "scale", base_scale, 0.42).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_play_summon_fx(_grail, slot, hero.color)
	AudioManager.sfx("power_up")
	_cam_dir.punch_zoom(GameConfig.CAMERA_SUMMON_PUNCH)  # 소환 손맛: 살짝 push-in 킥 + 미세 셰이크
	_cam_dir.shake(GameConfig.CAMERA_SUMMON_SHAKE)

# 호위 NPC를 거둔다(축소되며 사라짐).
func _dismiss_escort(index: int) -> void:
	if not _escorts.has(index):
		return
	var pivot = _escorts[index]
	_escorts.erase(index)
	if not is_instance_valid(pivot):
		return
	AudioManager.sfx("swipe")  # 거둠 전용 whoosh(탭 람다의 "button"과 중복 제거 + 소환 "power_up"과 대칭)
	var tw := create_tween()
	tw.tween_property(pivot, "scale", Vector3.ZERO, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(pivot.queue_free)

# 현재 살아있는 호위 인덱스 집합(HUD 카드 하이라이트 동기화용).
func _summoned_set() -> Dictionary:
	var s := {}
	for k in _escorts.keys():
		if is_instance_valid(_escorts[k]):
			s[k] = true
	return s

# 소환 연출: 영웅색 발광 구가 부풀어 사라지고, 색 반짝임이 위로 솟는다(마차 로컬 좌표 기준).
func _play_summon_fx(parent: Node3D, local_pos: Vector3, tint: Color) -> void:
	var flash := MeshInstance3D.new()
	flash.mesh = _flash_mesh
	var fm := StandardMaterial3D.new()
	fm.albedo_color = tint.lightened(0.35)
	fm.emission_enabled = true
	fm.emission = tint
	fm.emission_energy_multiplier = 3.0
	flash.material_override = fm
	flash.position = local_pos + Vector3(0, 0.5, 0)
	flash.scale = Vector3.ONE * 0.2
	parent.add_child(flash)
	var tw := create_tween()
	tw.tween_property(flash, "scale", Vector3.ONE * 2.2, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(fm, "emission_energy_multiplier", 0.0, 0.3)
	tw.tween_callback(flash.queue_free)

	var fx := CPUParticles3D.new()
	fx.emitting = true
	fx.one_shot = true
	fx.amount = 18
	fx.lifetime = 0.6
	fx.position = local_pos + Vector3(0, 0.2, 0)
	fx.mesh = _shard_mesh
	fx.direction = Vector3(0, 1, 0)
	fx.spread = 22.0
	fx.initial_velocity_min = 2.0
	fx.initial_velocity_max = 3.6
	fx.gravity = Vector3(0, -4.0, 0)
	parent.add_child(fx)
	get_tree().create_timer(1.0).timeout.connect(func() -> void:
		if is_instance_valid(fx):
			fx.queue_free())

func _apply_stage_config() -> void:
	# 선택된 스테이지의 난이도를 스폰 파라미터에 반영하고, 파괴된 다리를 레인 지형에 주입.
	# (보드 타일·익사 판정·지상 적 우회가 모두 LaneConfig.broken_bridge_rows를 읽는다 —
	#  _build_board()보다 먼저 실행되어야 한다.)
	var cfg := StageState.config()
	_enemy_spawner.configure(cfg)
	LaneConfig.broken_bridge_rows = cfg.get("broken_bridges", [])

func _build_environment() -> void:
	# 부드러운 오후 햇살: 직사광은 살짝 누그러뜨리고, 그림자/접지 음영(SSAO)으로 형태를 잡는다.
	# 이전엔 채도·노출·블룸·앰비언트가 모두 높아 "쨍쨍"하게 떴고 그림자가 씻겨 나갔다.
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.30, 0.56, 0.86)
	sky_mat.sky_horizon_color = Color(0.74, 0.84, 0.92)
	sky_mat.ground_horizon_color = Color(0.80, 0.82, 0.74)  # 지평선을 살짝 따뜻하게(목업의 오후 톤).
	sky_mat.ground_bottom_color = Color(0.44, 0.60, 0.42)
	sky_mat.energy_multiplier = 0.85  # 하늘 자체 밝기↓ → 화면이 덜 쨍하게.
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.55  # 채움 비중↓ → 그림자가 형태로 읽히게.
	env.ambient_light_energy = 1.05  # 그늘면은 살리되 과하게 들어올리지 않는다.
	# 톤맵/색보정: 채도·노출·밝기를 자연스러운 수준으로 낮춤(쨍한 느낌 제거).
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.92  # 노출 소폭↓ → 색이 더 깊게 앉는다(목업의 채도감).
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = 1.05
	env.adjustment_saturation = 1.14  # 채도↑(≤1.15로 흰 reticle·파란 강 구분 유지).
	# 블룸: 발광체(성배·포탈·FX)만 은은히 번지게. 일반 밝은 면은 더 이상 안 탄다.
	env.glow_enabled = true
	env.glow_intensity = 0.28
	env.glow_strength = 0.9
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.25
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	# forward_plus(데스크톱)에서만 무거운 후처리를 켠다. 모바일 gl_compatibility(폰)에선
	# directional 그림자가 아예 안 그려지고 SSAO도 미지원이라, 켜봐야 GPU/CPU 낭비만 된다.
	# → 폰에선 끄고(끊김 완화), 접지는 실루엣 그림자가 담당. 시각 손실 없음.
	var heavy_fx_ok := RenderingServer.get_current_rendering_method() == "forward_plus"

	# 접지 음영(SSAO): 캐릭터/소품이 바닥·서로에 닿는 곳에 부드러운 그늘 → "그림자 쉐이딩"(forward_plus 전용).
	env.ssao_enabled = heavy_fx_ok
	env.ssao_radius = 0.9
	env.ssao_intensity = 1.4
	env.ssao_power = 1.6
	env.ssao_detail = 0.4
	we.environment = env
	add_child(we)

	# 주광(따뜻한 오후 태양). 직사광을 낮추고 그림자를 또렷하게(부드러운 가장자리).
	var sun := DirectionalLight3D.new()
	# 모바일에선 그림자 맵 렌더 자체를 끈다(gl_compat은 directional 그림자를 안 그리므로 순수 낭비).
	sun.shadow_enabled = heavy_fx_ok
	sun.light_energy = 0.95
	sun.light_color = Color(1.0, 0.92, 0.78)  # 오후 햇살을 더 따뜻하게(목업의 금빛 톤).
	sun.shadow_opacity = 0.8  # 앰비언트를 낮췄으므로 그림자가 또렷하게 떨어진다.
	sun.shadow_blur = 1.5     # 가장자리는 부드럽게(한낮 직사광의 딱딱함 제거).
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 60.0
	sun.shadow_normal_bias = 1.5
	sun.rotation_degrees = Vector3(-52, -40, 0)
	add_child(sun)

	# 빌보드 실루엣 그림자가 태양과 같은 방향으로 늘어지도록 실제 태양 진행 방향을 전달.
	CharacterMesh.set_sun_direction(sun.transform.basis * Vector3(0, 0, -1))

	# 채움광(반대편, 그림자 없음, 약간 차가운 하늘색) — 캐릭터/동료 glb의 그늘면을 살려준다.
	var fill := DirectionalLight3D.new()
	fill.shadow_enabled = false
	fill.light_energy = 0.30  # 채움을 조금 더 낮춰 따뜻한 태양 쪽으로 무게중심을 옮긴다.
	fill.light_color = Color(0.80, 0.88, 1.0)
	fill.rotation_degrees = Vector3(-32, 142, 0)
	add_child(fill)

	_camera = Camera3D.new()
	_cam_dir = CameraDirector.new()
	_cam_dir.setup(_camera)
	_camera.position = Vector3(GridUtil.COLS / 2.0, 0, 0) + GameConfig.CAMERA_OFFSET
	add_child(_camera)
	_camera.current = true
	# 틸트시프트 DOF(mockup2 미니어처 룩) — forward_plus 전용(폰 gl_compat/헤드리스는 스킵).
	# 정사영에서도 깊이 기반 블러는 유효. 화면 하단(근경)·상단(원경)만 부드럽게 잠기고,
	# 액션 밴드(포커스 평면 주변)와 HUD(CanvasLayer 2D)는 선명하게 유지된다.
	if GameConfig.DOF_TILT_SHIFT and heavy_fx_ok:  # 무거운 FX 게이트는 heavy_fx_ok 단일 소스
		var attrs := CameraAttributesPractical.new()
		attrs.dof_blur_near_enabled = true
		attrs.dof_blur_near_distance = GameConfig.DOF_NEAR_DIST
		attrs.dof_blur_near_transition = GameConfig.DOF_NEAR_TRANS
		attrs.dof_blur_far_enabled = true
		attrs.dof_blur_far_distance = GameConfig.DOF_FAR_DIST
		attrs.dof_blur_far_transition = GameConfig.DOF_FAR_TRANS
		attrs.dof_blur_amount = GameConfig.DOF_AMOUNT
		_camera.attributes = attrs

func _build_board() -> void:
	# 레인 타입별 색 타일 + 다리 + 가장자리 숲 + 빛나는 포탈을 Board가 코드-빌드.
	_board = Board.new()
	add_child(_board)

func _spawn_logs() -> void:
	# 강 레인마다 통나무 여러 개를 흩뿌려 흐르게 한다(레인별 방향/속도/위상).
	for z in GridUtil.ROWS:
		if not LaneConfig.is_water(z):
			continue
		var dir := LaneConfig.river_dir(z)
		var speed := LaneConfig.river_speed(z)
		# 레인 폭(+여유)에 통나무를 균등 분포 → 어느 칸에서도 곧 탈 통나무가 온다.
		var count := 4
		var spacing := float(GridUtil.COLS + 4) / float(count)
		for i in count:
			var span := 2.4 + float((z + i) % 2) * 0.6
			var start_x := -2.0 + float(i) * spacing + float(z % 3) * 1.3
			var log := Log.new()
			log.init(z, dir, speed, span, start_x)
			add_child(log)
			_logs.append(log)

func _setup_input() -> void:
	_add_key_action("move_up", [KEY_W, KEY_UP])
	_add_key_action("move_down", [KEY_S, KEY_DOWN])
	_add_key_action("move_left", [KEY_A, KEY_LEFT])
	_add_key_action("move_right", [KEY_D, KEY_RIGHT])

func _add_key_action(action_name: String, keys: Array) -> void:
	if InputMap.has_action(action_name):
		return
	InputMap.add_action(action_name)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action_name, ev)

func _process(delta: float) -> void:
	# 카메라는 종료(WIN/LOSE) 후에도 계속 업데이트해야 승리/패배 무빙이 재생된다.
	if _cam_dir != null:
		_cam_dir.update(_camera, _grail, _player, delta)
	if _state != State.PLAYING:
		return

	# Unpaused game-time clock (combo window basis): _process never runs while the tree
	# is paused, so this accumulator halts with the pause and resumes seamlessly.
	_run_time += delta

	_drowning_frame = false
	WaterResolver.update(_player, _logs, delta, _drown_player)
	if _state != State.PLAYING:
		return  # a mid-frame drown loss froze actors; skip the spawn/combat tick this frame
	if not _drowning_frame:
		# No drown drain this frame: reset the submerge/splash pacing timers.
		# The swim hop-lock is NOT touched here — WaterResolver owns its lifecycle
		# (latched mid-air on a voluntary hop into open water, released on a safe
		# cell or when a log catches the player).
		_drown_timer = 0.0
		_splash_fx_timer = 0.0
	# 물에 빠지기 직전 마지막으로 밟고 있던 안전 셀(땅·다리)을 기억 → 익사 시 그 칸으로 넉백.
	# 익사 칸(다리 밖 강물)에 있는 동안엔 갱신하지 않아 "물 들어오기 전 땅"이 보존된다.
	if not LaneConfig.is_drown_cell(_player.cx, _player.cz):
		_player_last_safe = Vector2i(_player.cx, _player.cz)
	_update_progress_hud()

	var spawned := _enemy_spawner.tick(delta, self, _grail, _enemies.size())
	if spawned != null:
		_enemies.append(spawned)
	CombatResolver.resolve(_enemies, _player, _grail, _on_enemy_killed, _on_grail_damaged)
	if _state != State.PLAYING:
		return  # the grail may have died to a hit this frame; don't resolve escorts on a finished game
	# 색칠된 궤적 위 몬스터 도트 데미지(신지드식). 처치 시 일반 처치 콜백 재사용(코인·FX).
	CombatResolver.resolve_trail(_enemies, _move_trail, GameConfig.TRAIL_DOT_DPS, delta, _on_enemy_killed)
	CombatResolver.resolve_escorts(_enemies, _escorts, _on_enemy_killed, _on_escort_hit)

# FX 메시/머티리얼을 1회 만들어 캐시(전투 중 할당·셰이더 컴파일 스파이크 제거).
func _build_fx_resources() -> void:
	_flash_mesh = SphereMesh.new()
	_flash_mesh.radius = 0.25
	_flash_mesh.height = 0.5

	_shard_mesh = BoxMesh.new()
	_shard_mesh.size = Vector3(0.12, 0.12, 0.12)
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(1.0, 0.7, 0.25)
	smat.emission_enabled = true
	smat.emission = Color(1.0, 0.5, 0.12)
	smat.emission_energy_multiplier = 1.4
	_shard_mesh.surface_set_material(0, smat)

	_splash_drop_mesh = SphereMesh.new()
	_splash_drop_mesh.radius = 0.07
	_splash_drop_mesh.height = 0.14
	var dmat := StandardMaterial3D.new()
	dmat.albedo_color = Color(0.45, 0.75, 1.0)
	dmat.emission_enabled = true
	dmat.emission = Color(0.3, 0.6, 1.0)
	dmat.emission_energy_multiplier = 0.8
	_splash_drop_mesh.surface_set_material(0, dmat)

func _spawn_death_fx(pos: Vector3) -> void:
	# 폭발 플래시: 발광 구가 순간 커지며 사라진다. 메시는 공유, 머티리얼만 트윈용으로 인스턴스별.
	var flash := MeshInstance3D.new()
	flash.mesh = _flash_mesh
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(1.0, 0.82, 0.35)
	fm.emission_enabled = true
	fm.emission = Color(1.0, 0.55, 0.15)
	fm.emission_energy_multiplier = 3.2
	flash.material_override = fm
	flash.position = pos + Vector3(0, 0.4, 0)
	add_child(flash)
	var tw := create_tween()
	tw.tween_property(flash, "scale", Vector3.ONE * 2.8, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(fm, "emission_energy_multiplier", 0.0, 0.2)
	tw.tween_callback(flash.queue_free)

	# 발광 파편 버스트(공유 메시·머티리얼 재사용).
	var fx := CPUParticles3D.new()
	fx.emitting = true
	fx.one_shot = true
	fx.amount = 14
	fx.lifetime = 0.45
	fx.position = pos + Vector3(0, 0.3, 0)
	fx.mesh = _shard_mesh
	fx.spread = 60.0
	fx.initial_velocity_min = 2.5
	fx.initial_velocity_max = 4.5
	fx.gravity = Vector3(0, -7, 0)
	add_child(fx)

	var timer := get_tree().create_timer(0.9)
	timer.timeout.connect(func() -> void:
		if is_instance_valid(fx):
			fx.queue_free()
	)

# Pure static helper (unit-tested): combo -> chime pitch multiplier. Combo 0 = 1.0,
# then one semitone (2^(1/12)) per step, capped at COIN_FX_PITCH_CAP semitones
# (7 ≈ 1.5x) — the cashwalk-style "rising jingle" math.
static func combo_pitch(combo: int) -> float:
	var semis := minf(float(maxi(combo, 0)) * GameConfig.COIN_FX_PITCH_STEP, GameConfig.COIN_FX_PITCH_CAP)
	return pow(2.0, semis / 12.0)

# Pure static helper (unit-tested): combo -> visual coin count, ramping from
# COIN_FX_BURST_BASE by +1 per combo step up to COIN_FX_BURST_MAX.
static func coin_burst_count(combo: int) -> int:
	return mini(GameConfig.COIN_FX_BURST_BASE + maxi(combo, 0), GameConfig.COIN_FX_BURST_MAX)

# Pure static helper (unit-tested): next combo value after a kill at game time `now`,
# given the previous combo and the previous kill's game time. Both times must come from
# the same unpaused-game-time clock (_run_time) — window inclusion is <= COIN_FX_COMBO_WINDOW.
static func combo_after_kill(prev_combo: int, last_kill_time: float, now: float) -> int:
	if now - last_kill_time <= GameConfig.COIN_FX_COMBO_WINDOW:
		return prev_combo + 1
	return 0

# Pure static helper (unit-tested): defeat-cause -> result-panel one-liner ("" = no line).
static func defeat_cause_text(cause: int) -> String:
	match cause:
		DamageCause.ENEMY_HIT:
			return GameConfig.TEXT_LOSE_CAUSE_ENEMY
		DamageCause.DROWN_DRAIN:
			return GameConfig.TEXT_LOSE_CAUSE_DROWN
	return ""

# Pure static helper (unit-tested): does a next stage exist after `current`?
# Drives the "다음 스테이지" button on the win result panel (absent on the last stage).
static func has_next_stage(current: int, count: int) -> bool:
	return current + 1 < count

# Pure static helper (unit-tested): first-run onboarding hint gate. Only on stage 1
# (index 0), only before the save flag is set, and never headless — the e2e selftests
# boot Main.tscn headless with the live save, and must neither see the overlay nor
# have the flag written under them.
static func should_show_onboarding(stage: int, first_run_done: bool, headless: bool) -> bool:
	return stage == 0 and not first_run_done and not headless

# Coin grant + pickup FX. The LOGICAL grant (_coins / SaveManager) must stay
# synchronous: on a lethal grail hit the kill callback -> take_damage -> died ->
# _finalize_run (commit) all run in the same frame, and the last kill's coin must
# be inside that commit ("combat-lethal-hit-order" selftest pins this). Only the
# PRESENTATION is async — the label bump is deferred to the first coin's arrival.
func _award_coin(kill_pos: Vector3) -> void:
	_coins += 1
	SaveManager.add_coins(1)  # accumulated total hits disk on commit() at round end

	# Combo bookkeeping (kills close together raise pitch, coin count, and a tiny zoom).
	# Measured on _run_time (game time): a pause freezes the clock, so it can neither
	# expire a combo (old wall-clock bug) nor extend one.
	_coin_combo = combo_after_kill(_coin_combo, _coin_combo_last_time, _run_time)
	_coin_combo_last_time = _run_time
	if _coin_combo >= GameConfig.COIN_FX_COMBO_ZOOM_MIN:
		_cam_dir.punch_zoom(GameConfig.COIN_FX_COMBO_ZOOM)  # subtle ramp reward, far below the summon punch

	if is_instance_valid(_hud) and is_instance_valid(_camera):
		# Unproject ONCE at kill time — the camera moves/shakes every frame, so the
		# burst lives purely in 2D after this (no per-frame reprojection wobble).
		var from := _camera.unproject_position(kill_pos + Vector3.UP * 0.5)
		var pitch := combo_pitch(_coin_combo)
		_hud.show_coin_float_text(from)
		_hud.play_coin_burst(from, coin_burst_count(_coin_combo), func() -> void:
			# First coin landed on the pill: NOW the label ticks up, with punch + chime.
			# _coins is read live (not captured), so a burst that outlives a restart
			# resyncs the label to the fresh run's total instead of a stale one.
			if is_instance_valid(_hud):
				_hud.set_coins(_coins)
				_hud.punch_coin_pill()
			AudioManager.sfx("coin_chime", 0.02, pitch))
	else:
		# Fallback (no HUD/camera, e.g. bare selftest actors): old synchronous behavior.
		if is_instance_valid(_hud):
			_hud.set_coins(_coins)
		AudioManager.sfx("coin", 0.08)

func _on_enemy_killed(pos: Vector3) -> void:
	_spawn_death_fx(pos)
	_cam_dir.shake(GameConfig.CAMERA_SHAKE_KILL)
	_award_coin(pos)

func _on_grail_damaged() -> void:
	# Runs only when damage actually applied (CombatResolver pre-checks i-frames), and on
	# a lethal hit it runs BEFORE died -> _on_lose — so the cause is set when _on_lose reads it.
	_last_damage_cause = DamageCause.ENEMY_HIT
	AudioManager.sfx("hit")
	_cam_dir.shake(GameConfig.CAMERA_SHAKE_GRAIL_HIT)

# 호위가 몬스터와 부딪혀 1뎀 입었을 때(CombatResolver.resolve_escorts 콜백). hp<=0이면 전사 처리.
func _on_escort_hit(index: int, hp: int) -> void:
	if not _escorts.has(index):
		return
	var pivot = _escorts[index]
	if hp <= 0:
		# 전사: 폭발 연출 + 제거 + HUD 카드 하이라이트 해제(다시 소환 가능).
		_escorts.erase(index)
		if is_instance_valid(pivot):
			_spawn_death_fx(pivot.global_position)
			pivot.queue_free()
		AudioManager.sfx("hit")
		_cam_dir.shake(GameConfig.CAMERA_SHAKE_ESCORT_DEATH)
		if is_instance_valid(_hud):
			_hud.set_summoned(_summoned_set())
		return
	# 생존: 피격 손맛(스쿼시 + 소리 + 미세 셰이크).
	AudioManager.sfx("hit", 0.06)
	_cam_dir.shake(GameConfig.CAMERA_SHAKE_ESCORT_HIT)
	if is_instance_valid(pivot):
		var t := create_tween()
		t.tween_property(pivot, "scale", Vector3(1.25, 0.75, 1.25), 0.06)
		t.tween_property(pivot, "scale", Vector3.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _update_progress_hud() -> void:
	# 스코어 = 성배마차가 전진한 행 수. BEST는 세션 최고.
	var score := _grail.get_cz()
	if score > _best:
		_best = score
	_hud.set_score(score, _best)

func _drown_player(_cz: int, delta: float) -> void:
	# While submerged: softly drain the escort (Grail) HP shown top-left.
	# The swim hop-lock is NOT latched here — only WaterResolver's voluntary
	# hop-into-open-water path locks hops (chain-hop cheese guard). Forced entries
	# (knockback into water, log carried past the board edge) drain without the
	# lock so a self-rescue hop stays available.
	_drowning_frame = true
	_drown_timer += delta
	# Set the cause BEFORE drain(): a lethal drain runs died -> _on_lose synchronously
	# inside drain(), and _on_lose must already see DROWN_DRAIN.
	_last_damage_cause = DamageCause.DROWN_DRAIN
	_grail.drain(WATER_DROWN_DPS * delta)
	if _state != State.PLAYING:
		# Lethal drain: died -> _on_lose already ran synchronously inside drain().
		# No splash SFX/particles/camera shake/rescue reset on a finished game.
		return
	# 첨벙 연출/사운드는 주기적으로만(첫 잠김 프레임엔 즉시).
	_splash_fx_timer -= delta
	if _splash_fx_timer <= 0.0:
		_spawn_splash_fx(_player.global_position)
		AudioManager.sfx("splash")
		_cam_dir.shake(GameConfig.CAMERA_SHAKE_SPLASH)
		_splash_fx_timer = WATER_SPLASH_INTERVAL
	# 짧게 피해를 입은 뒤, 물에 들어오기 직전 밟고 있던 땅으로 넉백(첨벙 모션)시킨다.
	# _player_last_safe 는 익사 칸 진입 직전의 안전 셀이라, 빠진 자리에서 왔던 땅으로 튕겨 나간다.
	if _drown_timer >= WATER_RESCUE_DELAY:
		_player.splash_reset(_player_last_safe.x, _player_last_safe.y)
		_drown_timer = 0.0
		_splash_fx_timer = 0.0

func _spawn_splash_fx(pos: Vector3) -> void:
	# 익사 첨벙: 파란 물방울이 위로 튀었다 떨어진다.
	var fx := CPUParticles3D.new()
	fx.emitting = true
	fx.one_shot = true
	fx.amount = 16
	fx.lifetime = 0.5
	fx.position = pos + Vector3(0, 0.1, 0)
	fx.mesh = _splash_drop_mesh  # 공유 메시·머티리얼 재사용.
	fx.spread = 55.0
	fx.initial_velocity_min = 2.5
	fx.initial_velocity_max = 4.5
	fx.gravity = Vector3(0, -9, 0)
	add_child(fx)
	var timer := get_tree().create_timer(0.9)
	timer.timeout.connect(func() -> void:
		if is_instance_valid(fx):
			fx.queue_free()
	)

func _on_win() -> void:
	if _state != State.PLAYING:
		return
	_state = State.WIN
	AudioManager.stop_bgm()
	AudioManager.sfx("win")
	SaveManager.mark_stage_cleared(StageState.current)
	_finalize_run()
	_cam_dir.play_victory()          # 도착 무빙: 성배로 push-in + 살짝 요
	_show_letterbox()                # 시네마틱 레터박스 인
	_hud.set_can_pause(false)        # 게임오버 후 일시정지 불가(소프트락 근본 차단 + 레터박스 밑 클릭 방지)
	_freeze_actors()
	# 카메라 무빙을 보여준 뒤 결과 오버레이를 띄운다. 다음 스테이지가 있으면(마지막 제외)
	# "다음 스테이지" 1차 CTA를 함께 노출한다.
	_defer_result(GameConfig.TEXT_RESULT_WIN, Color(0.3, 0.8, 0.3), GameConfig.CAMERA_VICTORY_HOLD,
		"", has_next_stage(StageState.current, StageState.count()))

func _on_lose() -> void:
	if _state != State.PLAYING:
		return
	_state = State.LOSE
	AudioManager.stop_bgm()
	AudioManager.sfx("lose")
	_finalize_run()
	_cam_dir.play_defeat()           # 패배 무빙: 느린 push-in + 하강 틸트
	_show_letterbox()                # 시네마틱 레터박스 인
	_hud.set_can_pause(false)        # 게임오버 후 일시정지 불가(소프트락 근본 차단 + 레터박스 밑 클릭 방지)
	_freeze_actors()
	# 패배 사유 한 줄(적 습격/익사)을 결과 패널로 전달한다.
	_defer_result(GameConfig.TEXT_RESULT_LOSE, Color(1, 0.24, 0), GameConfig.CAMERA_DEFEAT_HOLD,
		defeat_cause_text(_last_damage_cause))

# 종료 카메라 무빙을 보여준 뒤 결과 오버레이를 띄운다(딜레이 동안 상태가 바뀌면 취소).
# detail = 패배 사유 한 줄(""=숨김), show_next = 승리 시 "다음 스테이지" 버튼 노출 여부.
func _defer_result(title: String, color: Color, delay: float, detail: String = "", show_next: bool = false) -> void:
	var want := _state
	get_tree().create_timer(delay).timeout.connect(func() -> void:
		if _state != want:
			return
		if is_instance_valid(_hud) and is_instance_valid(_grail):
			_hud.show_result(title, color, _grail.get_cz(), _coins, _best, detail, show_next))

# 시네마틱 레터박스: 승/패 무빙 동안 상/하 검은 바(HUD 위 레이어)로 감싼다. 결과 패널과 겹치지 않게 얇게.
func _build_letterbox() -> void:
	if not GameConfig.CAMERA_LETTERBOX:
		return
	var layer := CanvasLayer.new()
	layer.layer = 128  # HUD(기본 레이어) 위에 그려 결과 화면을 시네마틱하게 감싼다.
	add_child(layer)
	_lb_top = _make_bar(Control.PRESET_TOP_WIDE)
	_lb_bot = _make_bar(Control.PRESET_BOTTOM_WIDE)
	layer.add_child(_lb_top)
	layer.add_child(_lb_bot)

func _make_bar(preset: int) -> ColorRect:
	var bar := ColorRect.new()
	bar.color = Color(0, 0, 0, 1)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE  # 입력을 막지 않는다(결과 버튼은 아래 HUD).
	# 프리셋이 이미 관련 오프셋을 0으로 둔다(min-size 0) → 바 높이는 _animate_letterbox가 트윈으로 키운다.
	bar.set_anchors_and_offsets_preset(preset)
	return bar

func _show_letterbox() -> void:
	_animate_letterbox(get_viewport().get_visible_rect().size.y * GameConfig.CAMERA_LETTERBOX_FRAC)

func _hide_letterbox() -> void:
	_animate_letterbox(0.0)

func _animate_letterbox(h: float) -> void:
	if _lb_top == null or _lb_bot == null:
		return
	if _lb_tween != null and _lb_tween.is_valid():
		_lb_tween.kill()
	_lb_tween = create_tween().set_parallel(true).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_lb_tween.tween_property(_lb_top, "offset_bottom", h, GameConfig.CAMERA_LETTERBOX_TWEEN)
	_lb_tween.tween_property(_lb_bot, "offset_top", -h, GameConfig.CAMERA_LETTERBOX_TWEEN)

func _finalize_run() -> void:
	# 신기록 갱신 + 라운드 누적 코인을 디스크에 반영.
	var score := _grail.get_cz()
	if SaveManager.report_score(score):
		_best = score
	SaveManager.commit()
	# Coin-label safety net: the label normally updates on the first coin ARRIVAL,
	# so a burst still in flight at run end could leave it behind — pin it here so
	# the result panel and the pill always agree with the committed total.
	if is_instance_valid(_hud):
		_hud.set_coins(_coins)

func _freeze_actors() -> void:
	_grail.freeze()   # clears the invincibility blink so the wagon never freezes invisible
	_player.freeze()  # reverts a lingering Run loop to Idle for the result screen
	for en in _enemies:
		en.set_process(false)

func _restart() -> void:
	# In-place reset instead of reload_current_scene(): keep the
	# WorldEnvironment / DirectionalLight / camera / ground so the directional
	# light is never destroyed and recreated. On the Compatibility (mobile)
	# renderer, recreating the light on scene reload can drop its shadow on
	# subsequent plays; reusing the same light avoids that.
	# NOTE: unverified on a real device — the emulator (ANGLE/SwiftShader) and
	# desktop GL-over-Metal render no directional shadows at all, so this could
	# not be confirmed against the reported symptom here.
	for e in _enemies:
		if is_instance_valid(e):
			e.queue_free()
	_enemies.clear()
	if is_instance_valid(_grail):
		_grail.queue_free()
	if is_instance_valid(_player):
		_player.queue_free()
	if is_instance_valid(_move_guide):
		_move_guide.queue_free()  # 스테일 reticle 누수 방지 — _spawn_actors가 새 것으로 재생성한다.
	if is_instance_valid(_move_trail):
		_move_trail.queue_free()  # 궤적 전체(멀티메시 포함) 해제 → 새 런에서 빈 궤적으로 재생성.

	_state = State.PLAYING
	_enemy_spawner.reset()
	_coins = 0
	_coin_combo = 0
	_coin_combo_last_time = -1.0e9  # fresh run: no combo carry-over across the restart
	_run_time = 0.0
	_last_damage_cause = DamageCause.NONE
	AudioManager.play_bgm("gameplay")
	_hud.reset_pause()  # 게임오버 창에서 일시정지한 채 "다시"를 눌러도 새 게임이 멈춘 채 시작되지 않게
	_hud.set_can_pause(true)  # 새 게임: 일시정지 다시 허용(+버튼 표시)
	_hide_letterbox()   # 레터박스 아웃(재시작)
	_hud.hide_result()
	_hud.dismiss_onboarding_hint()  # 힌트가 아직 떠 있으면 새 런으로 끌고 가지 않는다
	_hud.set_coins(0)
	_hud.set_score(0, _best)
	_spawn_actors()

	# Snap the camera onto the freshly reset actors (resets shake/zoom/mode) + short intro settle.
	_cam_dir.snap(_camera, _grail, _player)
	_cam_dir.play_intro(_camera, false)
