class_name CameraDirector
extends RefCounted

# 시네마틱 카메라 레이어. CameraRig(순수 베이스 포즈) 위에 상태를 얹어 스테이지 인트로 확립샷,
# 이벤트 셰이크, 소환 펀치줌, 승리/패배 무빙을 구현한다. 정사영/KEEP_WIDTH 프레이밍(19칸 no-crop)은
# 그대로 유지 — 게임플레이 프레이밍은 불변이고, 여기서 더하는 건 "연출"뿐이다.
#
# 순서가 핵심: (1) 베이스 포즈로 스무딩된 _pos/_look/_size를 갱신 → (2) camera.position/look_at으로
# "절대" 반영 → (3) look_at 이후에 셰이크를 가산한다. 셰이크는 스무딩된 _pos에 피드백되지 않는
# 순수 transient라, 매 프레임 새로 계산되고 look_at이 회전을 리셋한다. (역순이면 셰이크가 무효화된다.)

enum Mode { PLAY, VICTORY, DEFEAT }

var _mode: int = Mode.PLAY
var _pos: Vector3 = Vector3.ZERO          # 스무딩된 베이스 위치(셰이크 미포함)
var _look: Vector3 = Vector3.ZERO         # 스무딩된 look 타깃
var _size: float = GameConfig.CAMERA_ORTHO_SIZE
var _trauma: float = 0.0                   # 셰이크 강도 0..1(매초 감쇠)
var _zoom: float = 0.0                     # 줌 킥(음수=push-in), 0으로 지수 복귀
var _time: float = 0.0
var _ready: bool = false                   # snap으로 초기 포즈가 잡혔는지
var _intro_t: float = 0.0                  # 인트로 확립샷 남은 시간(>0이면 느린 이징)
var _victory_off: Vector3 = Vector3.ZERO   # 승리 무빙 yaw 오프셋(상수 → play_victory에서 1회 계산·캐시)

func setup(camera: Camera3D) -> void:
	CameraRig.setup(camera)

# 프레시 액터에 카메라를 하드-컷으로 앉히고 모든 연출 상태를 리셋한다(재시작 시 스테일 방지).
func snap(camera: Camera3D, grail: Grail, player: Player) -> void:
	if not is_instance_valid(camera) or not is_instance_valid(grail) or not is_instance_valid(player):
		return
	var focus := CameraRig.focus_of(grail, player)
	_pos = CameraRig.base_position(focus)
	_look = CameraRig.look_target(focus)
	_size = GameConfig.CAMERA_ORTHO_SIZE
	_trauma = 0.0
	_zoom = 0.0
	_mode = Mode.PLAY
	_intro_t = 0.0
	_ready = true
	camera.position = _pos
	camera.look_at(_look, Vector3.UP)
	camera.size = _size

# 인트로 확립샷: 초기 포즈를 더 높고 뒤로(+살짝 넓게) 변위 → 스무딩이 베이스로 정착하며
# "시점이 잡히는" 리빌이 된다. 첫 진입은 풀, 재시작은 짧게(full=false).
func play_intro(camera: Camera3D, full: bool) -> void:
	var k := 1.0 if full else 0.42
	_pos += GameConfig.CAMERA_INTRO_OFFSET * k
	_size += GameConfig.CAMERA_INTRO_SIZE_BOOST * k
	_intro_t = GameConfig.CAMERA_INTRO_DUR * (1.0 if full else 0.45)
	# 변위된 인트로 시작 포즈를 즉시 반영해 진입 첫 프레임의 팝(base→변위)을 막는다(look은 snap이 이미 설정).
	if is_instance_valid(camera):
		camera.position = _pos
		camera.size = clampf(_size, GameConfig.CAMERA_ZOOM_MIN, GameConfig.CAMERA_ZOOM_MAX)

func shake(amount: float) -> void:
	_trauma = clampf(_trauma + amount, 0.0, 1.0)

# push-in 킥(항상 안으로). 이미 더 강한 push가 진행 중이면 유지한다.
func punch_zoom(amount: float) -> void:
	_zoom = minf(_zoom, -absf(amount))

func play_victory() -> void:
	_mode = Mode.VICTORY
	# yaw 오프셋은 상수 → 여기서 1회만 계산(매 프레임 trig 재계산 제거).
	_victory_off = GameConfig.CAMERA_OFFSET.rotated(Vector3.UP, deg_to_rad(GameConfig.CAMERA_VICTORY_YAW))

func play_defeat() -> void:
	_mode = Mode.DEFEAT

func update(camera: Camera3D, grail: Grail, player: Player, delta: float) -> void:
	if not is_instance_valid(camera) or not is_instance_valid(grail) or not is_instance_valid(player):
		return
	if not _ready:
		snap(camera, grail, player)
		return
	_time += delta
	_trauma = maxf(0.0, _trauma - GameConfig.CAMERA_SHAKE_DECAY * delta)
	_zoom *= exp(-GameConfig.CAMERA_ZOOM_RETURN * delta)

	# 모드별 타깃 포즈(스무딩으로 부드럽게 이징된다).
	var tgt_pos: Vector3
	var tgt_look: Vector3
	var tgt_size: float
	match _mode:
		Mode.VICTORY:
			# 성배로 push-in + 살짝 요(성배 주위를 도는 듯한 도착 무빙). off는 play_victory에서 캐시.
			var vf := grail.position
			tgt_pos = vf + _victory_off
			tgt_look = vf + Vector3(0.0, GameConfig.CAMERA_VICTORY_LIFT, GameConfig.CAMERA_LOOK_AHEAD * 0.25)
			tgt_size = GameConfig.CAMERA_ORTHO_SIZE - GameConfig.CAMERA_VICTORY_PUSH
		Mode.DEFEAT:
			# 성배로 느리게 push-in + look 타깃 하강(내려다보는 침울한 무빙).
			var df := grail.position
			tgt_pos = df + GameConfig.CAMERA_OFFSET
			tgt_look = df + Vector3(0.0, -GameConfig.CAMERA_DEFEAT_DROP, GameConfig.CAMERA_LOOK_AHEAD * 0.5)
			tgt_size = GameConfig.CAMERA_ORTHO_SIZE - GameConfig.CAMERA_DEFEAT_PUSH
		_:
			var focus := CameraRig.focus_of(grail, player)
			tgt_pos = CameraRig.base_position(focus)
			tgt_look = CameraRig.look_target(focus)
			tgt_size = GameConfig.CAMERA_ORTHO_SIZE

	# 프레임률 독립 지수 스무딩. 인트로 동안엔 더 느린 rate로 의도적인 확립 무빙(레퍼런스의 완만한 리빌).
	var rate := GameConfig.CAMERA_LERP_RATE
	if _intro_t > 0.0:
		rate = GameConfig.CAMERA_INTRO_RATE
		_intro_t = maxf(0.0, _intro_t - delta)
	var a := 1.0 - exp(-rate * delta)
	_pos = _pos.lerp(tgt_pos, a)
	_look = _look.lerp(tgt_look, a)
	_size = lerpf(_size, tgt_size, a)

	# (2) 베이스 포즈를 절대 반영.
	camera.position = _pos
	camera.look_at(_look, Vector3.UP)
	camera.size = clampf(_size + _zoom, GameConfig.CAMERA_ZOOM_MIN, GameConfig.CAMERA_ZOOM_MAX)

	# (3) 셰이크: look_at 이후에 화면평면(카메라 right/up)으로 가산 + 롤. 순수 transient.
	if _trauma > 0.0:
		var s := _trauma * _trauma
		var basis := camera.global_transform.basis
		var sx := _noise(0.0) * s * GameConfig.CAMERA_SHAKE_MAX_OFFSET
		var sy := _noise(11.3) * s * GameConfig.CAMERA_SHAKE_MAX_OFFSET
		camera.position = _pos + basis.x * sx + basis.y * sy
		var roll := deg_to_rad(_noise(23.7) * s * GameConfig.CAMERA_SHAKE_MAX_ROLL)
		camera.rotate_object_local(Vector3(0, 0, 1), roll)

# 결정론적 의사난수 노이즈(비상관 사인 합, [-1,1]≈). 헤드리스/셀프테스트에서도 안전.
func _noise(seed_offset: float) -> float:
	var t := _time * GameConfig.CAMERA_SHAKE_FREQ + seed_offset
	return sin(t) * 0.6 + sin(t * 2.137 + 1.7) * 0.4
