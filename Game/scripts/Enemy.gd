class_name Enemy
extends Node3D

var speed: float = 1.6
var speed_mul: float = 1.0  # 스테이지 난이도 배수(GameManager가 스폰 시 설정)
var hp: int = 0
var stun: float = 0.0
var trail_dot: float = 0.0  # 색칠된 궤적 위에서 누적되는 도트 피해(신지드 독장판식). 정수 넘으면 take_hit.

var _grail: Grail
var _visual: Node3D          # 흔들림/회전 대상 (glb pivot · 박스 · 스프라이트)
var _model: Node3D           # glb 모드일 때 pivot(=_visual). 이동 방향 facing 대상.
var _anim: AnimationPlayer   # glb 모드일 때만
var _mesh: MeshInstance3D    # 프리미티브 모드일 때만
var _sprite: Sprite3D        # sprite-forge 생성 시트가 있을 때만
var _shadow_sprite: Sprite3D # 스프라이트 모드의 바닥 실루엣 그림자(프레임 동기화 대상)
var _anim_t: float = 0.0
var _cell: Vector2i
var _target_pos: Vector3
var _has_target := false
var _flying := false         # bat 등 비행 적: 물 위를 직진(우회 안 함). 지상 적은 다리로 우회.
var _bob := false            # 정적 glb(애니 없음)일 때만 절차적 bob/breathing으로 생동감 부여.
var _base_y := 0.0           # glb 몸통 기준 높이(비행 적은 띄움). bob는 이 값 주위로 진동.

# 적 메시 우선순위(일반 몹): ① 몬스터 glb(있으면) → ② 스프라이트 시트 → ③ 프리미티브 박스.
# 강한 적은 Boogeyman glb(크고 느림).
const ENEMY_STRONG_GLB := "res://scripts/glbs/Boogeyman 01.glb"
const STRONG_HEIGHT := 1.6
const MODEL_YAW_OFFSET := PI

# 일반 몬스터 "종(species)" 목록 — 각 종은 glb(디스크에 있으면 우선, 방향 회전+bob으로 3D)
# 또는 픽셀 시트로 렌더된다. 종 단위로 고르므로 goblin.glb만 있어도 slime/skeleton/bat은
# 시트를 유지해 다양성이 산다. glb를 glbs/에 떨궈 넣기만 하면 그 종만 자동 3D 업그레이드
# (Enemy.gd 무수정 — 현재 goblin.glb는 build_goblin_glb.gd 절차 복셀, AI 생성물로 교체 가능).
# native 높이는 glb마다 제각각이라 CharacterMesh.NATIVE_HEIGHT에 실측값을 등록해야 한다.
const SPECIES := [
	{"glb": "res://scripts/glbs/goblin.glb", "height": 1.15, "flying": false, "sheet": "res://scripts/gen/goblin/sheet-transparent.png"},
	{"glb": "res://scripts/glbs/slime.glb", "height": 0.9, "flying": false, "sheet": "res://scripts/gen/slime/sheet-transparent.png"},
	{"glb": "res://scripts/glbs/skeleton.glb", "height": 1.25, "flying": false, "sheet": "res://scripts/gen/skeleton/sheet-transparent.png"},
	{"glb": "res://scripts/glbs/bat.glb", "height": 0.8, "flying": true, "sheet": "res://scripts/gen/bat/sheet-transparent.png"},
]
const FLYING_GLB_Y := 1.0  # 비행 glb 몸통 기준 높이(그림자는 지면 유지 → 부양감).

# 재활용 폴백: AI 몬스터 glb가 아직 없을 때 지상 잡몹은 보유 Boogeyman glb를 작게 써서 "방향별 3D"를
# 지금 당장 만족시킨다(강한 적 1.6보다 작은 1.1 → 강·약 구분 유지). Warrior=주인공,
# Wizard=영웅이라 적으로 재활용 시 혼동 → Boogeyman만 안전. AI glb가 glbs/에 들어오면
# NORMAL_GLBS 분기가 우선이라 자동으로 그쪽으로 업그레이드된다.
const REUSE_GROUND_GLB := "res://scripts/glbs/Boogeyman 01.glb"
const REUSE_GROUND_HEIGHT := 1.1
const BAT_SHEET := "res://scripts/gen/bat/sheet-transparent.png"
const FLYING_REUSE_CHANCE := 0.3  # 재활용 모드에서 비행 잡몹(bat 스프라이트) 비율(물 위 직진 + 다양성 유지).

# generate2dsprite 파이프라인으로 만든 일반 몬스터 스프라이트 시트들(2x2 idle 빌보드).
# 존재하는 것 중 하나를 랜덤으로 골라 써서 잡몹 종류에 변화를 준다. 하나도 없으면 프리미티브 폴백.
# 생성: 마젠타 raw(make_*.py) → venv `generate2dsprite.py process` → 각 폴더 sheet-transparent.png.
const GEN_SHEETS := [
	"res://scripts/gen/goblin/sheet-transparent.png",
	"res://scripts/gen/slime/sheet-transparent.png",
	"res://scripts/gen/skeleton/sheet-transparent.png",
	"res://scripts/gen/bat/sheet-transparent.png",
]
const GEN_COLS := 2
const GEN_ROWS := 2

func init(grail: Grail, start_cell: Vector2i, hp_val: int) -> void:
	_grail = grail
	_cell = start_cell
	hp = hp_val

func _ready() -> void:
	_build_visual()
	position = GridUtil.cell_to_world(_cell.x, _cell.y, 0.0)
	_pick_next_target()

func _build_visual() -> void:
	var is_strong := hp >= 2
	speed = 1.4 if is_strong else 1.6
	# 강한 적(보스): Boogeyman 3D 메시 유지(크고 애니 보유 — 목업의 검은 거미형 보스와 일치).
	if is_strong and _build_glb():
		return
	# 일반 몹: 종 단위 선택 — 그 종의 glb가 있으면 3D(방향 회전+bob), 없으면 그 종의 픽셀 시트.
	if not is_strong and _build_species():
		return
	# 종 에셋이 하나도 없을 때만: Boogeyman 재활용(지상)/bat 시트(비행) → 프리미티브.
	if not is_strong and _build_reuse_glb():
		return
	if _build_sprite(is_strong, "" if is_strong else BAT_SHEET):
		return
	_build_primitive(is_strong)

# 일반 몹 메시: SPECIES에서 에셋(glb 또는 시트)이 있는 종을 랜덤으로 골라 렌더한다.
# glb가 있으면 우선(_model 세팅 → _process가 이동 방향 회전, 정적 메시는 절차 bob),
# 없으면 그 종의 시트. glb 로드 실패 시 같은 종의 시트로 한 번 더 폴백한다.
func _build_species() -> bool:
	var avail: Array = []
	for s in SPECIES:
		if ResourceLoader.exists(String(s["glb"])) or ResourceLoader.exists(String(s["sheet"])):
			avail.append(s)
	if avail.is_empty():
		return false
	var chosen: Dictionary = avail[randi() % avail.size()]
	if ResourceLoader.exists(String(chosen["glb"])) and _build_glb_entry(chosen):
		return true
	return _build_sprite(false, String(chosen["sheet"]))

# 종 에셋이 전무할 때의 재활용 폴백: 일부는 비행 bat 스프라이트(false 반환 → 호출부가 처리),
# 나머지는 지상 Boogeyman을 작게(1.1) 써서 "방향별 3D"를 유지한다.
func _build_reuse_glb() -> bool:
	if randf() < FLYING_REUSE_CHANCE:
		return false
	return _build_glb_entry({"glb": REUSE_GROUND_GLB, "height": REUSE_GROUND_HEIGHT, "flying": false})

# entry={glb,height,flying} 한 건으로 _model/그림자/회전·bob 상태를 세팅. AI glb·재활용 공용.
func _build_glb_entry(entry: Dictionary) -> bool:
	var built := CharacterMesh.build(String(entry["glb"]), float(entry["height"]))
	if built.is_empty():
		return false
	_model = built["pivot"]
	_visual = _model
	_anim = built.get("anim")
	_flying = bool(entry.get("flying", false))
	_base_y = FLYING_GLB_Y if _flying else 0.0
	_bob = _anim == null  # 애니가 없는 정적 메시만 절차적 bob.
	if _anim != null:
		CharacterMesh.play_loop(_anim, ["Walk01", "Walk", "Move01", "Chase01", "Run01", "Idle"])
	_model.position.y = _base_y
	add_child(_model)
	add_child(CharacterMesh.make_blob_shadow(0.45))  # 일반 glb: blob 접지 그림자(directional 그림자도 받음).
	return true

func _build_glb() -> bool:
	var built := CharacterMesh.build(ENEMY_STRONG_GLB, STRONG_HEIGHT, ["Idle", "Idle01", "Idle02"])
	if built.is_empty():
		return false
	_model = built["pivot"]
	_visual = _model
	_anim = built.get("anim")
	# 강한 적은 늘 성배를 향해 묵직하게 전진 → Walk 루프.
	if _anim != null:
		CharacterMesh.play_loop(_anim, ["Walk01", "Chase01", "Run01", "Idle"])
	add_child(_model)
	add_child(CharacterMesh.make_blob_shadow(0.55))  # 큰 적: 둥근 blob 접지 그림자(glb는 directional 그림자도 받음).
	return true

func _build_sprite(is_strong: bool, force_sheet := "") -> bool:
	var chosen := ""
	if force_sheet != "" and ResourceLoader.exists(force_sheet):
		chosen = force_sheet  # 재활용 모드의 비행 잡몹: bat 시트 우선.
	else:
		var avail: Array = []
		for p in GEN_SHEETS:
			# Strong enemies must stay grounded (contract: they path around water),
			# so the random fallback never picks the flying bat sheet for them.
			if is_strong and p.contains("/bat/"):
				continue
			if ResourceLoader.exists(p):
				avail.append(p)
		if avail.is_empty():
			return false
		chosen = avail[randi() % avail.size()]
	_flying = chosen.contains("/bat/")  # 박쥐는 비행 → 물 위를 직진(우회 안 함)
	var tex: Texture2D = load(chosen)
	if tex == null:
		return false
	_sprite = Sprite3D.new()
	_sprite.texture = tex
	_sprite.hframes = GEN_COLS
	_sprite.vframes = GEN_ROWS
	_sprite.frame = 0
	_sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_sprite.shaded = false
	_sprite.transparent = true
	# 깊이를 기록(OPAQUE_PREPASS)해 blend 큐로 옮긴 주인공(깊이 미기록)이 근접 행의 적을
	# 잘못 덮어 그리지 않게 한다. 나무·마차·성배마차 빌보드(build_billboard 기본값)와 동일.
	_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_OPAQUE_PREPASS
	# 한 프레임이 대략 1.2타일 높이가 되도록(일반 몹도 또렷이 읽히게 키움).
	var frame_px: float = float(tex.get_height()) / float(GEN_ROWS)
	_sprite.pixel_size = (1.5 if is_strong else 1.2) / maxf(frame_px, 1.0)
	# 비행 적은 공중에 떠 보이게 몸통만 띄운다(그림자는 지면 유지 → 부양감).
	_sprite.position = Vector3(0, 1.15 if _flying else 0.62, 0)
	add_child(_sprite)
	_visual = _sprite
	# 같은 시트로 바닥 실루엣 그림자(현재 프레임을 _process에서 동기화).
	var sprite_h: float = 1.5 if is_strong else 1.2
	_shadow_sprite = CharacterMesh.make_sprite_shadow(tex, sprite_h, "height", GEN_COLS, GEN_ROWS)
	if _shadow_sprite != null:
		add_child(_shadow_sprite)
	return true

func _build_primitive(is_strong: bool) -> void:
	var body_size: float = 0.9 if is_strong else 0.6

	_mesh = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(body_size, body_size, body_size)
	_mesh.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.35, 0.12, 0.45) if is_strong else Color(0.5, 0.1, 0.1)
	_mesh.material_override = mat
	add_child(_mesh)
	_visual = _mesh
	add_child(CharacterMesh.make_blob_shadow(0.5 if is_strong else 0.38))  # 프리미티브 폴백 접지 그림자.

	var eye_offset: float = 0.23 if is_strong else 0.15
	var eye_y: float = 0.16 if is_strong else 0.1
	var eye_z := body_size * 0.5 + 0.01
	var eye_size := Vector3(0.14, 0.14, 0.06) if is_strong else Vector3(0.1, 0.1, 0.05)

	for ex in [-eye_offset, eye_offset]:
		var eye := MeshInstance3D.new()
		var ebox := BoxMesh.new()
		ebox.size = eye_size
		eye.mesh = ebox
		var emat := StandardMaterial3D.new()
		emat.albedo_color = Color.WHITE
		eye.material_override = emat
		eye.position = Vector3(ex, eye_y, eye_z)
		_mesh.add_child(eye)  # 몸통의 자식 → 기절 흔들림(_mesh 회전)에 눈도 함께 돈다

func _pick_next_target() -> void:
	var grail_cell := Vector2i(_grail.cx, _grail.get_cz())
	# 지상 적은 강을 만나면 다리로 우회한다. 비행 적(bat)은 물 위를 직진.
	var step := GridUtil.step_toward(_cell, grail_cell) if _flying else LaneConfig.ground_step(_cell, grail_cell)
	if step == Vector2i.ZERO:
		_has_target = false
		return
	_cell += step
	_target_pos = GridUtil.cell_to_world(_cell.x, _cell.y, 0.0)
	_has_target = true

func _process(delta: float) -> void:
	_anim_t += delta
	# 스프라이트 모드: idle 프레임 순환.
	if _sprite != null:
		_sprite.frame = int(_anim_t * 5.0) % (GEN_COLS * GEN_ROWS)
		if _shadow_sprite != null:
			_shadow_sprite.frame = _sprite.frame  # 그림자 실루엣도 같은 프레임.
	# 정적 glb(애니 없음): 절차적 bob + 미세 breathing으로 생동감(빌보드 idle 호흡 대체).
	elif _bob and _model != null:
		var amp: float = 0.14 if _flying else 0.06
		var freq: float = 4.0 if _flying else 5.0
		_model.position.y = _base_y + sin(_anim_t * freq) * amp
		var breath: float = 1.0 + sin(_anim_t * freq * 0.5) * 0.03
		_model.scale = Vector3(1.0, breath, 1.0)

	if stun > 0.0:
		stun -= delta
		if _visual != null:
			_visual.rotation = Vector3(0, randf() * 0.5, 0)  # 기절 흔들림
		return

	if not _has_target:
		_pick_next_target()

	# glb 모드: 이동 방향을 바라본다. 스프라이트: 진행 x부호로 좌우반전. 프리미티브: 리셋.
	if _model != null:
		var to := _target_pos - position
		if Vector2(to.x, to.z).length_squared() > 0.000001:
			_model.rotation.y = atan2(to.x, to.z) + MODEL_YAW_OFFSET
	elif _sprite != null:
		var to := _target_pos - position
		if absf(to.x) > 0.02:
			_sprite.flip_h = to.x < 0.0  # 목업 고블린처럼 진행 방향을 바라보게(일부는 좌·일부는 우).
	elif _visual != null:
		_visual.rotation = Vector3.ZERO

	if not _has_target:
		return

	position = position.move_toward(_target_pos, speed * speed_mul * delta)
	if position.distance_to(_target_pos) < 0.01:
		_pick_next_target()

func knockback(away_dir: Vector3) -> void:
	# 기사와 부딪치면 살짝(1칸) 상호 넉백: 적도 1칸, 용사도 1칸으로 대칭.
	var base_pos := GridUtil.cell_to_world(_cell.x, _cell.y, 0.0)
	var pushed := base_pos + away_dir.normalized() * 1.0 * GridUtil.TILE_SIZE
	var cell := GridUtil.world_to_cell(pushed)
	var target := Vector2i(GridUtil.clamp_col(cell.x), GridUtil.clamp_row(cell.y))
	# Ground enemies must never be shoved onto open water (ground_step's on-water
	# branch would then let them walk the river, even across broken-bridge rows).
	# Cancel the push instead (stun still applies); flying enemies keep it.
	# On cancel, snap to the cell the body actually occupies right now — NOT to
	# _cell, which mid-flight is already the next path cell toward the grail, so
	# snapping to it would teleport the enemy forward on a cancelled knockback.
	if not _flying and LaneConfig.is_drown_cell(target.x, target.y):
		var here := GridUtil.world_to_cell(position)
		target = Vector2i(GridUtil.clamp_col(here.x), GridUtil.clamp_row(here.y))
	_cell = target
	position = GridUtil.cell_to_world(_cell.x, _cell.y, 0.0)
	stun = 0.5
	_has_target = false

func take_hit() -> bool:
	hp -= 1
	return hp <= 0
