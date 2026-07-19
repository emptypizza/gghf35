class_name Player
extends Node3D

# Emitted only from try_hop (voluntary moves: keyboard, swipe, semi-auto cruise) after the
# logical cell actually advances — knockback/splash_reset/ride don't route through try_hop, so
# forced moves and log drift never fire this. MoveTrail listens to paint the visited cell.
signal hopped(cx: int, cz: int)

var cx: int = GridUtil.COLS / 2 + 1
var cz: int = 0

var _hopping := false
var _swimming := false   # drowning (submerged) in progress — hop locked until rescue knockback / log rescue (blocks over-water hop-chain cheese)
# True while the in-flight move is a player-initiated hop (try_hop) rather than a
# forced move (knockback / splash_reset). WaterResolver latches the swim hop-lock
# only for voluntary hops into open water, so forced entries keep the rescue hop.
var _hop_voluntary := false
# Semi-auto cruise latch (mobile default scheme): while non-ZERO, _process chains a new
# hop in this direction each time the previous one lands. Cleared when a hop can't
# proceed (board edge / swim lock), on forced moves (knockback / splash_reset — the
# player lost control, don't auto-walk back into the hazard), on keyboard input
# (manual override), and by GameManager on a stop tap.
var _auto_dir := Vector2i.ZERO
# In-flight movement tweens, killed by freeze() so nothing keeps sliding or
# squashing the hero across the result screen after the game ends.
var _move_tween: Tween    # try_hop / knockback / splash_reset position tween
var _arc_tween: Tween     # _hop_arc vertical arc tween
var _squash_tween: Tween  # _hop_arc landing squash / splash_reset squash tween
var _move_token := 0
var _model: Node3D       # pivot 노드 (hop/squash/회전 대상). 안쪽에 빌보드 스프라이트 또는 영웅 glb.
var _anim: AnimationPlayer
var _sprite: Sprite3D    # 4방향 빌보드 주인공(있으면 glb 대신 사용)
var _dir_tex := {}       # "front"/"back"/"left"/"right" -> Texture2D
var _shadow: Node3D      # 바닥 실루엣 그림자(빌보드면 실루엣, glb 폴백이면 blob)

# Hero glb move-animation state (active only on the Healer branch — no-op when _move_names is empty).
var _move_names: Array = []  # candidate clips to play while moving (empty = move-anim wiring disabled)
var _moving := false         # whether the move clip (Run) is playing
var _move_revert_at := 0.0   # revert to Idle if no new hop arrives past this time (seconds)

# Godot forward(local -Z)를 이동 방향으로 돌리기 위한 보정각(+180°).
const MODEL_YAW_OFFSET: float = PI
const HERO_HEIGHT := 1.3            # 1타일보다 살짝 큰 영웅 키(Test Ch ≈1.24와 유사)
const FALLBACK_GLB := "res://scripts/Test Ch.glb"
# Hero = procedural voxel swordsman (tools/build_hero_glb.gd — character-parity pass, matches
# the voxel goblin/slime/cart family). TOP visual priority. Static mesh: no AnimationPlayer,
# the pivot hop arc + landing squash carry the motion (goblin/slime precedent). 4-way facing
# via _face_direction yaw (faces -Z at rest, shipped-glb convention).
const HERO_VOXEL_GLB := "res://scripts/glbs/hero_voxel.glb"
const HERO_VOXEL_HEIGHT := 1.4  # above mobs (goblin 1.15), under strong enemy 1.6 / wagon 1.7.
# Fallback hero = Healer 01.glb (dedicated rig, 156 clips). Idle loop + Run playback/revert while moving.
const HEALER_GLB := "res://scripts/glbs/Healer 01.glb"
const HEALER_HEIGHT := 1.5         # hero presence (balanced against the wagon's 1.7 target). Taller than one tile.
const HEALER_IDLE := ["Idle", "Idle01", "Idle02"]
const HEALER_MOVE := ["Run01", "Walk01"]  # move clips to play during a hop (first existing clip wins)
const MOVE_REVERT_SEC := 0.16      # revert to Idle this long after the last hop (chained hops keep pushing it back)
const ANIM_BLEND := 0.12           # Idle<->move crossfade (seconds)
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
	# Top choice: procedural voxel hero (character-parity pass). Static mesh — _anim stays
	# null, so the move-clip wiring below is a natural no-op; hop arc/squash animate the pivot.
	var voxel := CharacterMesh.build(HERO_VOXEL_GLB, HERO_VOXEL_HEIGHT)
	if not voxel.is_empty():
		_sprite = null
		_model = voxel["pivot"]
		add_child(_model)
		_anim = null
		return
	# Fallback: hero = Healer 01.glb (dedicated rig, polished Idle/move animations).
	# CharacterMesh.build returns with the Idle loop already playing. The white-hair recolor is only for the
	# old Warrior fallback, so skip it here and keep the healer's original look. 4-way facing is handled by _face_direction's yaw (pivot).
	var healer := CharacterMesh.build(HEALER_GLB, HEALER_HEIGHT, HEALER_IDLE)
	if not healer.is_empty():
		_sprite = null
		_model = healer["pivot"]
		add_child(_model)
		_anim = healer.get("anim")
		if _anim != null:
			_move_names = HEALER_MOVE  # move-clip wiring is active only on this branch (fallbacks lack Run01, so it stays off).
		return
	# Third-choice fallback: white-haired knight 4-way billboard sprite (reference art). Falls back to the hero glb on failure.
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
	_revert_idle_if_stopped()  # revert to Idle once movement stops (safe even mid-hop — time check only).
	if _hopping:
		return
	# 누르고 있으면 hop 완료 후 다음 프레임에 연속 hop (키보드는 수동 모드 — 제스처 래치 해제)
	if Input.is_action_pressed("move_up"):
		stop_auto_move()
		try_hop(0, 1)
	elif Input.is_action_pressed("move_down"):
		stop_auto_move()
		try_hop(0, -1)
	elif Input.is_action_pressed("move_left"):
		stop_auto_move()
		try_hop(1, 0)
	elif Input.is_action_pressed("move_right"):
		stop_auto_move()
		try_hop(-1, 0)
	elif _auto_dir != Vector2i.ZERO:
		_auto_step()

# HUD gesture entry point (GameManager forwards hop_requested here). Manual default
# scheme: every gesture is exactly one hop. With the HUD auto-move toggle ON
# (GameConfig.auto_move_enabled): only a directional swipe/drag latches (or steers) the
# cruise; a tap never launches one. A tap brakes a running cruise, or hops a single step
# from rest — so a stray desktop click (emulate_touch_from_mouse) or a brake-tap that
# races a silent auto-stop hops once instead of starting an unbounded march.
func apply_gesture(dir: Vector2i, tap: bool) -> void:
	if not GameConfig.auto_move_enabled:
		try_hop(dir.x, dir.y)
		return
	if tap:
		if is_auto_moving():
			stop_auto_move()
		else:
			try_hop(dir.x, dir.y)
	else:
		set_auto_move(dir)

# Latch the semi-auto cruise toward dir and hop right away (same first-hop feel as a
# manual gesture). The FIRST hop of a fresh gesture is deliberate — it is taken even
# into open water, so the player can swipe to time a log/bridge crossing. Continuation
# hops (chained by _process) brake at the water's edge instead (see _auto_step). If a
# hop is already in flight, only the latch changes — _process chains the new direction
# once the current hop lands (mid-air steering).
func set_auto_move(dir: Vector2i) -> void:
	_auto_dir = dir
	if not _hopping:
		var before := Vector2i(cx, cz)
		try_hop(dir.x, dir.y)
		if Vector2i(cx, cz) == before:
			stop_auto_move()  # refused on the very first hop (edge / swim lock): nothing to cruise

func stop_auto_move() -> void:
	_auto_dir = Vector2i.ZERO

func is_auto_moving() -> bool:
	return _auto_dir != Vector2i.ZERO

# One auto-chained continuation hop (fired by _process after a landing). Brakes the
# cruise rather than auto-marching into a drown cell — the player must deliberately
# swipe to time a log/bridge crossing. Bridge columns are not drown cells, so a straight
# cruise up the bridge keeps crossing. Also brakes when the hop is refused (board edge /
# swim lock) so the hero never grinds against a wall.
func _auto_step() -> void:
	var tcx := GridUtil.clamp_col(cx + _auto_dir.x)
	var tcz := GridUtil.clamp_row(cz + _auto_dir.y)
	if LaneConfig.is_drown_cell(tcx, tcz):
		stop_auto_move()
		return
	var before := Vector2i(cx, cz)
	try_hop(_auto_dir.x, _auto_dir.y)
	if Vector2i(cx, cz) == before:
		stop_auto_move()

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
	hopped.emit(cx, cz)  # voluntary move committed → MoveTrail paints this cell
	_hopping = true
	_hop_voluntary = true  # player-initiated: WaterResolver may latch the swim lock mid-air.
	_play_move()  # on the Healer glb, start the move (Run) clip — _process reverts to Idle once hopping stops.
	AudioManager.sfx("hop", 0.06)
	_move_token += 1
	var move_token := _move_token
	var target := GridUtil.cell_to_world(cx, cz, 0.0)
	var tween := create_tween()
	_move_tween = tween
	tween.tween_property(self, "position", target, 0.12).set_trans(Tween.TRANS_SINE)
	tween.tween_callback(func() -> void:
		if move_token == _move_token:
			_hopping = false
	)
	_hop_arc()

func _hop_arc() -> void:
	# Crossy Road식 깡총 점프 + 착지 스쿼시 (모델 로컬 변형만, 그리드 로직과 무관).
	var arc := create_tween()
	_arc_tween = arc
	arc.tween_property(_model, "position:y", 0.35, 0.06).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	arc.tween_property(_model, "position:y", 0.0, 0.06).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	var base := Vector3.ONE
	var squash := create_tween()
	_squash_tween = squash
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

# Switch to the move (Run) clip when a hop starts and push the revert timer back. _move_names is filled
# only on the Healer glb branch, so this is a no-op for billboards (_anim==null) and the old Warrior
# fallback (no Run01) — play_loop never fires a wrong first clip (Afk etc.).
func _play_move() -> void:
	if _anim == null or _move_names.is_empty():
		return
	if not _moving:
		CharacterMesh.play_loop(_anim, _move_names, ANIM_BLEND)
		_moving = true
	_move_revert_at = Time.get_ticks_msec() / 1000.0 + MOVE_REVERT_SEC

# Revert to Idle once MOVE_REVERT_SEC passes after the last hop. Chained hops keep the move clip
# alive because _play_move keeps pushing the timer back (Idle only after stopping).
func _revert_idle_if_stopped() -> void:
	if not _moving or _anim == null:
		return
	if Time.get_ticks_msec() / 1000.0 >= _move_revert_at:
		CharacterMesh.play_loop(_anim, HEALER_IDLE, ANIM_BLEND)
		_moving = false

func is_hopping() -> bool:
	return _hopping

# True only while the current in-flight move came from try_hop. Knockback and
# splash_reset flights return false so WaterResolver never swim-locks a player
# who was pushed into the water (the self-rescue hop must stay available).
func is_voluntary_hop() -> bool:
	return _hopping and _hop_voluntary

# WaterResolver owns this latch: set true mid-air on a voluntary hop toward open
# water, set false on a safe cell or when a log catches the player. While
# swimming, try_hop is refused, so chained hops can't cross rivers/broken
# bridges for free.
func set_swimming(v: bool) -> void:
	_swimming = v

# End-of-game (win/lose) freeze: revert to Idle immediately so the Run loop doesn't linger on the results screen after _process turns off.
func freeze() -> void:
	stop_auto_move()
	# Kill in-flight movement tweens (hop/knockback/splash position, hop arc,
	# squash) so a mid-move hero cannot keep sliding — or stay mid-air/squashed —
	# across the result screen after the game ends.
	_kill_tween(_move_tween)
	_kill_tween(_arc_tween)
	_kill_tween(_squash_tween)
	if _model != null:
		_model.position.y = 0.0
		_model.scale = Vector3.ONE  # settle any interrupted arc/squash pose
	if _moving and _anim != null:
		CharacterMesh.play_loop(_anim, HEALER_IDLE, ANIM_BLEND)
	_moving = false
	set_process(false)

func _kill_tween(t: Tween) -> void:
	if t != null and t.is_valid():
		t.kill()

# 통나무에 실려 x축으로 떠내려감 (hop 중이 아닐 때만). 논리 셀 cx도 함께 갱신.
func ride(dx_world: float) -> void:
	if _hopping:
		return
	position.x += dx_world
	cx = GridUtil.clamp_col(roundi(position.x / GridUtil.TILE_SIZE))

# 익사 → 안전한 셀로 첨벙 복귀. 진행 중 hop/탑승을 무효화한다.
func splash_reset(ncx: int, ncz: int) -> void:
	stop_auto_move()  # forced rescue: never resume the cruise that walked into the water
	cx = GridUtil.clamp_col(ncx)
	cz = GridUtil.clamp_row(ncz)
	_move_token += 1
	_hopping = true
	_hop_voluntary = false  # forced rescue flight: never swim-locks.
	var move_token := _move_token
	var target := GridUtil.cell_to_world(cx, cz, 0.0)
	var tween := create_tween()
	_move_tween = tween
	tween.tween_property(self, "position", target, 0.18).set_trans(Tween.TRANS_SINE)
	tween.tween_callback(func() -> void:
		if move_token == _move_token:
			_hopping = false
	)
	# 첨벙 스쿼시 피드백.
	var base := Vector3.ONE
	var sp := create_tween()
	_squash_tween = sp
	sp.tween_property(_model, "scale", base * Vector3(1.3, 0.6, 1.3), 0.08)
	sp.tween_property(_model, "scale", base, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func knockback(away_dir: Vector3) -> void:
	if away_dir.length_squared() < 0.0001:
		return
	stop_auto_move()  # forced push: the player lost control, drop the cruise latch
	var base_pos := GridUtil.cell_to_world(cx, cz, 0.0)
	var pushed := base_pos + away_dir.normalized() * GridUtil.TILE_SIZE
	var cell := GridUtil.world_to_cell(pushed)
	cx = GridUtil.clamp_col(cell.x)
	cz = GridUtil.clamp_row(cell.y)
	_hopping = true
	_hop_voluntary = false  # forced push: a knockback into water must not swim-lock.
	_move_token += 1
	var move_token := _move_token
	var target := GridUtil.cell_to_world(cx, cz, 0.0)
	var tween := create_tween()
	_move_tween = tween
	tween.tween_property(self, "position", target, 0.15).set_trans(Tween.TRANS_SINE)
	tween.tween_callback(func() -> void:
		if move_token == _move_token:
			_hopping = false
	)
