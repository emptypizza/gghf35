class_name CameraRig

static func setup(camera: Camera3D) -> void:
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = GameConfig.CAMERA_ORTHO_SIZE
	camera.keep_aspect = Camera3D.KEEP_WIDTH

static func update(camera: Camera3D, grail: Grail, player: Player, delta: float) -> void:
	if camera == null or grail == null or player == null:
		return
	var focus := (grail.position + player.position) * 0.5
	var desired := focus + GameConfig.CAMERA_OFFSET
	camera.position = camera.position.lerp(desired, 1.0 - exp(-GameConfig.CAMERA_LERP_RATE * delta))
	camera.look_at(focus + Vector3(0, 0, GameConfig.CAMERA_LOOK_AHEAD), Vector3.UP)

static func snap(camera: Camera3D, grail: Grail, player: Player) -> void:
	if camera == null or grail == null or player == null:
		return
	var focus := (grail.position + player.position) * 0.5
	camera.position = focus + GameConfig.CAMERA_OFFSET
