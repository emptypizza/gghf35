class_name GameConfig

const DESIGN_WIDTH := 1080
const DESIGN_HEIGHT := 1920

const CAMERA_OFFSET := Vector3(0, 12, -8.5)
const CAMERA_LOOK_AHEAD := 8.5
const CAMERA_ORTHO_SIZE := 11.0
const CAMERA_LERP_RATE := 5.0

const ENEMY_MIN_SPAWN_DISTANCE := 10
const ENEMY_SPAWN_DISTANCE_BAND := 6
const ENEMY_SPAWN_ATTEMPTS := 24
const DEFAULT_MAX_ENEMIES := 6
const DEFAULT_SPAWN_INTERVAL := 2.5
const DEFAULT_STRONG_CHANCE := 0.15
const DEFAULT_ENEMY_SPEED_MUL := 1.0

const HUD_MARGIN_X := 28.0
const HUD_MARGIN_TOP := 36.0
const HUD_MARGIN_BOTTOM := 40.0
const HUD_SAFE_EXTRA := 10.0
const HUD_SWIPE_MIN := 70.0
const HUD_DRAG_STEP := 110.0

const TEXT_HQ := "도터 본부"
const TEXT_BEST_PREFIX := "최고"
const TEXT_DRAG_HINT := "드래그해서 이동"
const TEXT_EDIT := "편집"
const TEXT_CLOSE := "닫기"
const TEXT_PAUSED := "일시정지"
const TEXT_RETRY := "다시"
const TEXT_STAGE := "스테이지"
const TEXT_RESULT_WIN := "도착!"
const TEXT_RESULT_LOSE := "임무 실패"

const HUD_FRAME_TEXTURE := "res://assets/ui/hud_frame.png"

static func safe_margins() -> Dictionary:
	var margins := {
		"left": HUD_MARGIN_X,
		"right": HUD_MARGIN_X,
		"top": HUD_MARGIN_TOP,
		"bottom": HUD_MARGIN_BOTTOM,
	}
	if DisplayServer.get_name() == "headless":
		return margins
	var window_size := DisplayServer.window_get_size()
	if window_size.x <= 0 or window_size.y <= 0:
		return margins
	var safe := DisplayServer.get_display_safe_area()
	if safe.size.x <= 0 or safe.size.y <= 0:
		return margins
	var sx := float(DESIGN_WIDTH) / float(window_size.x)
	var sy := float(DESIGN_HEIGHT) / float(window_size.y)
	var safe_right := window_size.x - (safe.position.x + safe.size.x)
	var safe_bottom := window_size.y - (safe.position.y + safe.size.y)
	margins["left"] = maxf(HUD_MARGIN_X, float(safe.position.x) * sx + HUD_SAFE_EXTRA)
	margins["right"] = maxf(HUD_MARGIN_X, float(safe_right) * sx + HUD_SAFE_EXTRA)
	margins["top"] = maxf(HUD_MARGIN_TOP, float(safe.position.y) * sy + HUD_SAFE_EXTRA)
	margins["bottom"] = maxf(HUD_MARGIN_BOTTOM, float(safe_bottom) * sy + HUD_SAFE_EXTRA)
	return margins
