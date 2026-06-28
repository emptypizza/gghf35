extends Node

const DESIGN_WIDTH := 1080
const DESIGN_HEIGHT := 1920
const MIN_WIDTH := 360
const MIN_HEIGHT := 640
const TARGET_USABLE_HEIGHT_RATIO := 0.9
const MAX_USABLE_WIDTH_RATIO := 0.95
const ASPECT_RATIO := float(DESIGN_WIDTH) / float(DESIGN_HEIGHT)

func _ready() -> void:
	# 프레임 페이싱(끊김 완화): vsync로 리프레시에 맞춰 그리고 60fps로 상한을 둬
	# 프레임 타임을 일정하게 유지한다(모바일 발열 스로틀로 인한 끊김도 줄인다).
	# headless(CLI 검증/셀프테스트)에서는 적용하지 않아야 한다 — max_fps는 더미 서버에서도
	# 메인 루프를 throttle하므로, --quit-after N 헤드리스 구동이 60fps로 느려지면 안 된다.
	if DisplayServer.get_name() != "headless":
		Engine.max_fps = 60
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)

	if DisplayServer.get_name() == "headless" or OS.has_feature("mobile"):
		return

	var screen := DisplayServer.window_get_current_screen()
	var usable := DisplayServer.screen_get_usable_rect(screen)
	if usable.size.x <= 0 or usable.size.y <= 0:
		return

	var max_width := maxi(1, floori(usable.size.x * MAX_USABLE_WIDTH_RATIO))
	var max_height := maxi(1, floori(usable.size.y * TARGET_USABLE_HEIGHT_RATIO))
	var height := max_height
	var width := roundi(height * ASPECT_RATIO)

	if width > max_width:
		width = max_width
		height = roundi(width / ASPECT_RATIO)

	if max_width >= MIN_WIDTH and max_height >= MIN_HEIGHT and (width < MIN_WIDTH or height < MIN_HEIGHT):
		width = MIN_WIDTH
		height = MIN_HEIGHT

	var size := Vector2i(width, height)
	DisplayServer.window_set_size(size)
	DisplayServer.window_set_position(usable.position + (usable.size - size) / 2)
