class_name CameraRig

# 팔로우 카메라의 순수 베이스-포즈 math(무상태). 시네마틱 연출(셰이크·인트로·승/패 무빙 등)은
# 상태를 보유한 CameraDirector가 이 헬퍼 위에 얹어 구현한다. 이 파일은 "어디를 보는가"만 담당한다.

static func setup(camera: Camera3D) -> void:
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = GameConfig.CAMERA_ORTHO_SIZE
	camera.keep_aspect = Camera3D.KEEP_WIDTH

# 추적 포커스: 성배(마차)와 용사의 중점.
static func focus_of(grail: Grail, player: Player) -> Vector3:
	return (grail.position + player.position) * 0.5

# 포커스에 대한 베이스 카메라 위치(고정 오프셋: 높이 + 뒤로 당김).
static func base_position(focus: Vector3) -> Vector3:
	return focus + GameConfig.CAMERA_OFFSET

# 카메라가 바라볼 지점: 포커스보다 +z 앞(look-ahead) → 진행 레인이 위쪽으로 길게 차게 한다.
static func look_target(focus: Vector3) -> Vector3:
	return focus + Vector3(0, 0, GameConfig.CAMERA_LOOK_AHEAD)
