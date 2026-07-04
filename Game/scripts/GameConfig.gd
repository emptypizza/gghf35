class_name GameConfig

const DESIGN_WIDTH := 1080
const DESIGN_HEIGHT := 1920

const CAMERA_OFFSET := Vector3(0, 10.5, -10.5)
const CAMERA_LOOK_AHEAD := 10.5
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
	# get_display_safe_area()는 스크린(디스플레이) 절대좌표를 돌려준다. 창이 원점이 아닌 모니터
	# (멀티모니터: 예 x=3840)에 떠 있으면 safe.position이 "창 기준 인셋"이 아니라 스크린 오프셋이라,
	# 그대로 쓰면 좌/상 여백이 폭주해 좌상단 패널(HP 바 등)이 화면 밖으로 밀려난다.
	# → 창 위치를 빼서 창 기준 인셋으로 환산하고 음수는 0으로 클램프한다(모바일 노치/헤드리스엔 영향 없음).
	var win_pos := DisplayServer.window_get_position()
	var sx := float(DESIGN_WIDTH) / float(window_size.x)
	var sy := float(DESIGN_HEIGHT) / float(window_size.y)
	var inset_left := maxf(0.0, float(safe.position.x - win_pos.x))
	var inset_top := maxf(0.0, float(safe.position.y - win_pos.y))
	var inset_right := maxf(0.0, float((win_pos.x + window_size.x) - (safe.position.x + safe.size.x)))
	var inset_bottom := maxf(0.0, float((win_pos.y + window_size.y) - (safe.position.y + safe.size.y)))
	margins["left"] = maxf(HUD_MARGIN_X, inset_left * sx + HUD_SAFE_EXTRA)
	margins["right"] = maxf(HUD_MARGIN_X, inset_right * sx + HUD_SAFE_EXTRA)
	margins["top"] = maxf(HUD_MARGIN_TOP, inset_top * sy + HUD_SAFE_EXTRA)
	margins["bottom"] = maxf(HUD_MARGIN_BOTTOM, inset_bottom * sy + HUD_SAFE_EXTRA)
	return margins
