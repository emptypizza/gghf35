class_name Player
extends Node3D

var cx: int = GridUtil.COLS / 2 + 1
var cz: int = 0

var _hopping := false
var _swimming := false   # 익사(물에 잠김) 진행 중 — 구조 넉백/통나무 구출 전까지 hop 잠금(물 위 hop 체이닝 치즈 차단)
var _move_token := 0
var _model: Node3D       # pivot 노드 (hop/squash/회전 대상). 안쪽에 빌보드 스프라이트 또는 영웅 glb.
var _anim: AnimationPlayer
var _sprite: Sprite3D    # 4방향 빌보드 주인공(있으면 glb 대신 사용)
var _dir_tex := {}       # "front"/"back"/"left"/"right" -> Texture2D
var _shadow: Node3D      # 바닥 실루엣 그림자(빌보드면 실루엣, glb 폴백이면 blob)

# 주인공 glb 이동 애니메이션 상태(Healer 브랜치에서만 활성 — _move_names가 비면 no-op).
var _move_names: Array = []  # 이동 시 재생할 클립 후보(비어 있으면 이동 애니 배선 꺼짐)
var _moving := false         # 이동 클립(Run) 재생 중인가
var _move_revert_at := 0.0   # 이 시각(초)을 지나 새 hop이 없으면 Idle로 복귀

# Godot forward(local -Z)를 이동 방향으로 돌리기 위한 보정각(+180°).
const MODEL_YAW_OFFSET: float = PI
const HERO_HEIGHT := 1.3            # 1타일보다 살짝 큰 영웅 키(Test Ch ≈1.24와 유사)
const FALLBACK_GLB := "res://scripts/Test Ch.glb"
# 주인공 = Healer 01.glb (전용 리그 · 156클립). 1순위 비주얼. Idle 루프 + 이동 시 Run 재생/복귀.
const HEALER_GLB := "res://scripts/glbs/Healer 01.glb"
const HEALER_HEIGHT := 1.5         # 주인공 존재감(마차 target 1.7 대비 균형). 1타일보다 큼.
const HEALER_IDLE := ["Idle", "Idle01", "Idle02"]
const HEALER_MOVE := ["Run01", "Walk01"]  # hop 중 재생할 이동 클립(첫 존재 클립)
const MOVE_REVERT_SEC := 0.16      # 마지막 hop 후 이 시간 지나면 Idle 복귀(연속 hop이면 계속 밀림)
const ANIM_BLEND := 0.12           # Idle↔이동 크로스페이드(초)
# 주인공은 흰머리(mokup 레퍼런스의 흰머리 검사). Warrior glb의 머리카락 파츠(이름 ha*/hha*)만 흰색으로.
const HAIR_COLOR := Color(0.93, 0.94, 0.97)
const HAIR_PREFIXES := ["hha", "ha"]
# 주인공 = 흰머리 기사(파란 망토·검, 레퍼런스 아트). 4방향 빌보드 스프라이트로 렌더한다.
# Game/build/ 레퍼런스 영상에서 정면/뒷면/좌측 프레임 추출 → 배경 제거 → 공통 높이(440px) 정규화,
# 우측은 좌측 좌우반전. 네 텍스처가 모두 같은 픽셀 높이라 교체해도 월드 스케일·접지가 일정하다.
const KNIGHT_HEIGHT := 1.6
const KNIGHT_TEX := {
	"front": "res://scripts/gen/hero/knight_front.png",
	"back": "res://scripts/gen/hero/knight_back.png",
	"left": "res://scripts/gen/hero/knight_left.png",
	"right": "res://scripts/gen/hero/knight_right.png",
}

func _ready() -> void:
	_build_visual()
	# 발밑 그림자(self 자식 → hop/스쿼시와 무관하게 바닥에 머문다). 빌보드면 실루엣, glb면 blob.
	_install_shadow()
	position = GridUtil.cell_to_world(cx, cz, 0.0)

# 현재 비주얼(빌보드 스프라이트 / glb)에 맞는 바닥 그림자를 단다.
func _install_shadow() -> void:
	if _shadow != null and is_instance_valid(_shadow):
		_shadow.queue_free()
	_shadow = null
	if _sprite != null:
		_shadow = CharacterMesh.make_sprite_shadow(_sprite.texture, KNIGHT_HEIGHT)
	if _shadow == null:
		_shadow = CharacterMesh.make_blob_shadow(0.40)  # glb 폴백: 둥근 blob.
	add_child(_shadow)

func _build_visual() -> void:
	_move_names = []
	_moving = false
	# 1순위: 주인공 = Healer 01.glb (전용 리그 · 완성도 있는 Idle/이동 애니메이션).
	# CharacterMesh.build가 Idle 루프까지 걸어 반환한다. 흰머리 recolor는 구 Warrior 폴백 전용이라
	# 여기선 적용하지 않고 힐러 본래 룩을 살린다. 4방향 회전은 _face_direction의 yaw(pivot)로 처리.
	var healer := CharacterMesh.build(HEALER_GLB, HEALER_HEIGHT, HEALER_IDLE)
	if not healer.is_empty():
		_sprite = null
		_model = healer["pivot"]
		add_child(_model)
		_anim = healer.get("anim")
		if _anim != null:
			_move_names = HEALER_MOVE  # 이 브랜치에서만 이동 클립 배선 활성(폴백엔 Run01이 없어 배선 끔).
		return
	# 2순위 폴백: 흰머리 기사 4방향 빌보드 스프라이트(레퍼런스 아트). 실패 시 영웅 glb로 폴백.
	var spr := CharacterMesh.build_billboard(KNIGHT_TEX["front"], KNIGHT_HEIGHT)
	if spr != null:
		_dir_tex.clear()
		for d in KNIGHT_TEX.keys():
			if ResourceLoader.exists(KNIGHT_TEX[d]):
				_dir_tex[d] = load(KNIGHT_TEX[d])
		_sprite = spr
		# 강 통나무 위에서 주인공이 항상 통나무보다 앞(위 레이어)에 그려지게 한다.
		# 강 밴드는 2칸 폭이라, 먼 행(z7/z18)에 타면 가까운 행(z6/z17)의 통나무가 카메라에 더
		# 가까워 깊이상 주인공을 가린다(기술적으로는 옳은 깊이). Crossy Road처럼 주인공을 늘 위로:
		# 블렌드 큐로 옮기고(깊이 기록 안 함) render_priority를 통나무보다 높게 준다. 나무·마차·포탈은
		# build_billboard 기본, 적 스프라이트는 Enemy._build_sprite에서 OPAQUE_PREPASS로 깊이를
		# 기록하므로 깊이 테스트로 주인공을 정상적으로 가린다(통나무만 blend 큐라 늘 아래).
		spr.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
		spr.render_priority = CharacterMesh.PRIORITY_PLAYER
		var pivot := Node3D.new()
		pivot.add_child(spr)
		_model = pivot
		add_child(_model)
		_anim = null
		return
	# 폴백: 활성 영웅(HeroRoster) glb를 CharacterMesh로 자동 fit. 없으면 Test Ch로 폴백.
	_sprite = null
	var hero = HeroRoster.active_hero()
	var built := CharacterMesh.build(hero.glb, HERO_HEIGHT)
	if built.is_empty():
		built = CharacterMesh.build(FALLBACK_GLB, HERO_HEIGHT)
	if built.is_empty():
		_model = Node3D.new()  # 최후 폴백: 빈 pivot (게임 로직은 유지).
		add_child(_model)
		return
	_model = built["pivot"]
	add_child(_model)
	_anim = built.get("anim")
	# 머리카락 파츠만 골라 흰색으로(glb 폴백 시).
	var model = built.get("model")
	if model != null:
		CharacterMesh.recolor_parts(model, HAIR_PREFIXES, HAIR_COLOR)

func _process(_delta: float) -> void:
	_revert_idle_if_stopped()  # 이동이 멎으면 Idle로 되돌린다(hop 중에도 안전 — 시간 갱신만).
	if _hopping:
		return
	# 누르고 있으면 hop 완료 후 다음 프레임에 연속 hop
	if Input.is_action_pressed("move_up"):
		try_hop(0, 1)
	elif Input.is_action_pressed("move_down"):
		try_hop(0, -1)
	elif Input.is_action_pressed("move_left"):
		try_hop(1, 0)
	elif Input.is_action_pressed("move_right"):
		try_hop(-1, 0)

func try_hop(dx: int, dz: int) -> void:
	if _hopping or _swimming:
		return
	_face_direction(dx, dz)  # 경계에 막혀도 누른 방향은 바라본다
	var nx := GridUtil.clamp_col(cx + dx)
	var nz := GridUtil.clamp_row(cz + dz)
	if nx == cx and nz == cz:
		return  # 경계에 막힘
	cx = nx
	cz = nz
	_hopping = true
	_play_move()  # Healer glb면 이동(Run) 클립 재생 시작 — hop이 멎으면 _process가 Idle로 복귀.
	AudioManager.sfx("hop", 0.06)
	_move_token += 1
	var move_token := _move_token
	var target := GridUtil.cell_to_world(cx, cz, 0.0)
	var tween := create_tween()
	tween.tween_property(self, "position", target, 0.12).set_trans(Tween.TRANS_SINE)
	tween.tween_callback(func() -> void:
		if move_token == _move_token:
			_hopping = false
	)
	_hop_arc()

func _hop_arc() -> void:
	# Crossy Road식 깡총 점프 + 착지 스쿼시 (모델 로컬 변형만, 그리드 로직과 무관).
	var arc := create_tween()
	arc.tween_property(_model, "position:y", 0.35, 0.06).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	arc.tween_property(_model, "position:y", 0.0, 0.06).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	var base := Vector3.ONE
	var squash := create_tween()
	squash.tween_property(_model, "scale", base * Vector3(0.85, 1.2, 0.85), 0.06)
	squash.tween_property(_model, "scale", base * Vector3(1.12, 0.82, 1.12), 0.05)
	squash.tween_property(_model, "scale", base, 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _face_direction(dx: int, dz: int) -> void:
	if _sprite != null:
		# 빌보드는 항상 카메라를 향하므로, 회전 대신 이동 방향에 맞는 텍스처로 교체한다.
		var key := ""
		if dz > 0:
			key = "back"    # 위로(카메라 반대) = 뒷모습
		elif dz < 0:
			key = "front"   # 아래로(카메라 쪽) = 정면
		elif dx > 0:
			key = "left"    # move_left → 좌측 3/4
		elif dx < 0:
			key = "right"   # move_right → 우측(좌측 반전)
		if key != "" and _dir_tex.has(key):
			_sprite.texture = _dir_tex[key]
			if _shadow is Sprite3D:
				(_shadow as Sprite3D).texture = _dir_tex[key]  # 그림자 실루엣도 바라보는 방향에 맞춘다.
		return
	var yaw := atan2(dx, dz) + MODEL_YAW_OFFSET
	_model.rotation = Vector3(0, yaw, 0)

# hop이 시작될 때 이동(Run) 클립으로 전환하고 복귀 타이머를 뒤로 민다. Healer glb 브랜치에서만
# _move_names가 채워지므로, 빌보드(_anim==null)·구 Warrior 폴백(Run01 없음)에선 no-op이라
# play_loop가 엉뚱한 첫 클립(Afk 등)을 트는 일이 없다.
func _play_move() -> void:
	if _anim == null or _move_names.is_empty():
		return
	if not _moving:
		CharacterMesh.play_loop(_anim, _move_names, ANIM_BLEND)
		_moving = true
	_move_revert_at = Time.get_ticks_msec() / 1000.0 + MOVE_REVERT_SEC

# 마지막 hop 후 MOVE_REVERT_SEC이 지나면 Idle로 복귀. 연속 hop이면 _play_move가 타이머를
# 계속 밀어 이동 클립이 유지된다(멈춰야 Idle).
func _revert_idle_if_stopped() -> void:
	if not _moving or _anim == null:
		return
	if Time.get_ticks_msec() / 1000.0 >= _move_revert_at:
		CharacterMesh.play_loop(_anim, HEALER_IDLE, ANIM_BLEND)
		_moving = false

func is_hopping() -> bool:
	return _hopping

# GameManager가 익사 프레임마다 true, 안전 셀로 돌아온 프레임에 false로 되돌린다.
# swimming 동안엔 try_hop이 막혀, 연속 hop으로 강/파괴 다리를 공짜로 건널 수 없다.
func set_swimming(v: bool) -> void:
	_swimming = v

# 종료(승/패) 프리즈: _process가 꺼진 뒤 Run 루프가 결과 화면 내내 남지 않게 즉시 Idle로 복귀.
func freeze() -> void:
	if _moving and _anim != null:
		CharacterMesh.play_loop(_anim, HEALER_IDLE, ANIM_BLEND)
	_moving = false
	set_process(false)

# 통나무에 실려 x축으로 떠내려감 (hop 중이 아닐 때만). 논리 셀 cx도 함께 갱신.
func ride(dx_world: float) -> void:
	if _hopping:
		return
	position.x += dx_world
	cx = GridUtil.clamp_col(roundi(position.x / GridUtil.TILE_SIZE))

# 익사 → 안전한 셀로 첨벙 복귀. 진행 중 hop/탑승을 무효화한다.
func splash_reset(ncx: int, ncz: int) -> void:
	cx = GridUtil.clamp_col(ncx)
	cz = GridUtil.clamp_row(ncz)
	_move_token += 1
	_hopping = true
	var move_token := _move_token
	var target := GridUtil.cell_to_world(cx, cz, 0.0)
	var tween := create_tween()
	tween.tween_property(self, "position", target, 0.18).set_trans(Tween.TRANS_SINE)
	tween.tween_callback(func() -> void:
		if move_token == _move_token:
			_hopping = false
	)
	# 첨벙 스쿼시 피드백.
	var base := Vector3.ONE
	var sp := create_tween()
	sp.tween_property(_model, "scale", base * Vector3(1.3, 0.6, 1.3), 0.08)
	sp.tween_property(_model, "scale", base, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func knockback(away_dir: Vector3) -> void:
	if away_dir.length_squared() < 0.0001:
		return
	var base_pos := GridUtil.cell_to_world(cx, cz, 0.0)
	var pushed := base_pos + away_dir.normalized() * GridUtil.TILE_SIZE
	var cell := GridUtil.world_to_cell(pushed)
	cx = GridUtil.clamp_col(cell.x)
	cz = GridUtil.clamp_row(cell.y)
	_hopping = true
	_move_token += 1
	var move_token := _move_token
	var target := GridUtil.cell_to_world(cx, cz, 0.0)
	var tween := create_tween()
	tween.tween_property(self, "position", target, 0.15).set_trans(Tween.TRANS_SINE)
	tween.tween_callback(func() -> void:
		if move_token == _move_token:
			_hopping = false
	)
