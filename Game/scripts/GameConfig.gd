class_name GameConfig

const DESIGN_WIDTH := 1080
const DESIGN_HEIGHT := 1920

const CAMERA_OFFSET := Vector3(0, 10.5, -10.5)
const CAMERA_LOOK_AHEAD := 10.5
const CAMERA_ORTHO_SIZE := 11.0
const CAMERA_LERP_RATE := 5.0

# --- 시네마틱 카메라(CameraDirector): 정사영/KEEP_WIDTH 프레이밍(19칸 no-crop)은 불변, 그 위에 얹는 연출 레이어 ---
# 셰이크: 트라우마 기반(trauma² 스케일), look_at 이후 화면평면에 가산 → 스무딩 상태를 오염시키지 않는 순수 transient.
const CAMERA_SHAKE_DECAY := 1.8           # 초당 트라우마 감쇠량
const CAMERA_SHAKE_MAX_OFFSET := 0.8      # trauma=1일 때 화면평면 최대 흔들림(월드 유닛)
const CAMERA_SHAKE_MAX_ROLL := 1.4        # trauma=1일 때 최대 롤(도)
const CAMERA_SHAKE_FREQ := 24.0           # 셰이크 의사난수 노이즈 주파수
# 줌: 정사영 size 델타(음수=push-in). zoom-out은 x∈[4,15] 밖 빈 열을 노출하므로 클램프로 억제.
const CAMERA_ZOOM_RETURN := 5.0           # 줌 킥이 0으로 복귀하는 비율
const CAMERA_ZOOM_MIN := 7.5              # push-in 한계(가장 좁게)
const CAMERA_ZOOM_MAX := 12.0             # zoom-out 한계(빈 열 노출 방지)
# 스테이지 인트로 확립샷: 초기 위치를 변위시켜 두면 스무딩이 베이스로 정착(플레이어가 보는 "시점이 잡히는" 연출).
const CAMERA_INTRO_OFFSET := Vector3(0, 4.0, -4.0)  # 첫 진입 시 더 높고 뒤로
const CAMERA_INTRO_SIZE_BOOST := 1.0                # 살짝 넓게 시작(≤ ZOOM_MAX)
# 승리 무빙: 성배로 push-in + 살짝 요(yaw), 결과 오버레이 전 홀드.
const CAMERA_VICTORY_PUSH := 3.0          # 정사영 size 감소(push-in)
const CAMERA_VICTORY_YAW := 10.0          # 성배 기준 요(도)
const CAMERA_VICTORY_LIFT := 0.6          # look 타깃 살짝 위로
const CAMERA_VICTORY_HOLD := 0.9          # 무빙 후 결과 오버레이까지 대기(초)
# 패배 무빙: 느린 push-in + 하강 틸트(내려다보는 느낌).
const CAMERA_DEFEAT_PUSH := 1.6
const CAMERA_DEFEAT_DROP := 1.2           # look 타깃 하강량
const CAMERA_DEFEAT_HOLD := 1.1
# 이벤트 손맛: 트라우마 가산량 / 소환 펀치줌.
const CAMERA_SHAKE_GRAIL_HIT := 0.6
const CAMERA_SHAKE_KILL := 0.28
const CAMERA_SHAKE_ESCORT_HIT := 0.25
const CAMERA_SHAKE_ESCORT_DEATH := 0.42
const CAMERA_SHAKE_SPLASH := 0.2
const CAMERA_SUMMON_PUNCH := 1.2          # 소환 시 push-in 킥(size 델타)
const CAMERA_SUMMON_SHAKE := 0.15
# 인트로 확립샷 전용 이징(su18/gts 레퍼런스의 완만한 확립 무빙 — 팔로우 속도보다 느리고 의도적으로).
const CAMERA_INTRO_DUR := 1.3             # 이 시간 동안 느린 이징 적용(첫 진입)
const CAMERA_INTRO_RATE := 3.0            # 인트로 중 스무딩 rate(< CAMERA_LERP_RATE=5.0 → 더 느긋한 리빌)
# 시네마틱 레터박스(승/패 무빙 동안 상/하 검은 바). 결과 패널과 겹칠 수 있어 플래그로 토글.
const CAMERA_LETTERBOX := true
const CAMERA_LETTERBOX_FRAC := 0.085      # 각 바 높이(뷰포트 높이 대비)
const CAMERA_LETTERBOX_TWEEN := 0.45      # 바 인/아웃 트윈 시간(초)
# 틸트시프트 DOF(mockup2 미니어처 룩): forward_plus(데스크톱) 전용 — gl_compat(폰)/헤드리스는
# 자동 스킵(미지원이라 순수 낭비). 거리 기준은 카메라→포커스 축상 깊이(|CAMERA_OFFSET|≈14.85).
# HUD는 CanvasLayer(2D)라 무영향 — "UI 제외" 계약 유지.
const DOF_TILT_SHIFT := true
const DOF_NEAR_DIST := 10.2      # 이 깊이 안(화면 하단 전경)은 근경 블러로 잠긴다
const DOF_NEAR_TRANS := 2.6
const DOF_FAR_DIST := 19.5       # 이 깊이 밖(화면 상단 원경)은 원경 블러로 잠긴다
const DOF_FAR_TRANS := 5.5
const DOF_AMOUNT := 0.07         # 블러 강도 — 가독성을 지키는 절제된 미니어처감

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
# Mobile semi-auto move (runtime flag, default OFF = one hop per gesture). When ON, a
# directional swipe/drag latches a direction and the hero keeps hopping that way on its
# own; a further swipe re-steers the cruise. A tap NEVER starts a cruise: while cruising a
# tap brakes it, and from rest a tap is a single hop (so a stray tap or a brake-tap that
# races a silent auto-stop can't launch an unbounded march). The in-game HUD toggle button
# flips this; SaveManager persists the choice and GameManager restores it when the game
# scene boots.
static var auto_move_enabled := false

# Move-trail damage-over-time (LoL Singed poison-trail style): an enemy standing on a
# painted trail cell takes this much HP per second (fractional damage accumulates until a
# whole point lands). 2.0 kills a weak enemy (HP 1) in ~0.5s — a single crossed cell — and
# a strong enemy (HP 2-3) in ~1-1.5s of trail contact. 0 disables the DoT.
const TRAIL_DOT_DPS := 2.0

# --- Move-trail vanish (paint-order tail wipe) ---
# Stroke-end wipe: cells fade out one by one in PAINT order (staggered quadratic
# ease-outs); the stagger span is capped so any stroke finishes within SPAN_MAX + CELL
# (0.82s). DoT contract: "if you can see paint, it burns". Full mechanics and tuning
# rationale live in MoveTrail.gd's header and the grail-escort design.md — single source.
const TRAIL_FADE_CELL_SECONDS := 0.22     # per-cell fade duration (quadratic ease-out)
const TRAIL_FADE_STAGGER_SECONDS := 0.05  # delay between successive cells starting to fade
const TRAIL_FADE_SPAN_MAX_SECONDS := 0.6  # cap on first-to-last fade-start span

# --- Coin pickup FX (cashwalk-style fly-to-pill burst on enemy kill) ---
# Visual coins pop outward at the kill's screen position, then fly along a bezier
# arc into the top-right coin pill. The label update is deferred to the FIRST coin
# arrival (chime + pill punch land together). All distances are design-canvas px.
const COIN_FX_BURST_BASE := 4          # visual coins per kill at combo 0
const COIN_FX_BURST_MAX := 7           # visual coin cap as the combo grows
const COIN_FX_POP_RADIUS_MIN := 40.0   # outward pop distance range
const COIN_FX_POP_RADIUS_MAX := 90.0
const COIN_FX_POP_TIME := 0.14         # pop-out duration (s)
const COIN_FX_STAGGER := 0.045         # per-coin flight start stagger (s)
const COIN_FX_FLY_TIME := 0.4          # bezier flight time to the pill (s)
const COIN_FX_ARC_FRAC := 0.22         # bezier control-point sideways offset (fraction of flight distance)
const COIN_FX_COMBO_WINDOW := 2.0      # kills within this window raise the combo (s)
const COIN_FX_PITCH_STEP := 1.0        # chime pitch rise per combo step (semitones)
const COIN_FX_PITCH_CAP := 7.0         # chime pitch cap (semitones; 7 ≈ 1.5x)
const COIN_FX_COMBO_ZOOM_MIN := 3      # combo count where the tiny punch zoom starts
const COIN_FX_COMBO_ZOOM := 0.45       # gentle push-in kick (ortho size delta, well below CAMERA_SUMMON_PUNCH)
const COIN_FX_FLOAT_RISE := 90.0       # "+1" float text rise (px)
const COIN_FX_FLOAT_TIME := 0.6        # "+1" float text lifetime (s)
const COIN_FX_TICK_DB := -6.0          # per-arrival tick loudness offset (dB, quiet under the chime)

const TEXT_HQ := "도터 본부"
const TEXT_BEST_PREFIX := "최고"
const TEXT_DRAG_HINT := "드래그해서 이동"
const TEXT_EDIT := "편집"
const TEXT_CLOSE := "닫기"
const TEXT_PAUSED := "일시정지"
const TEXT_TAP_RESUME := "탭하여 계속"
const TEXT_RETRY := "다시"
const TEXT_STAGE := "스테이지"
const TEXT_RESULT_WIN := "도착!"
const TEXT_RESULT_LOSE := "임무 실패"
const TEXT_NEXT_STAGE := "다음 스테이지"
# Defeat-cause one-liners on the lose result panel (GameManager.defeat_cause_text).
const TEXT_LOSE_CAUSE_ENEMY := "성배가 습격당했습니다"
const TEXT_LOSE_CAUSE_DROWN := "용사가 물에 빠져 호위력이 소진됐습니다"
# First-run onboarding hint (stage 1 only, once per save): goal line + auto-dismiss timeout.
const TEXT_GOAL_HINT := "성배마차를 포탈까지 호위하세요"
const ONBOARD_HINT_SECONDS := 6.0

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
	# Convert window px -> canvas units with the REAL canvas size, not the fixed design
	# size: aspect="expand" grows the canvas on one axis (e.g. 20:9 phone 1080x2400 →
	# canvas 2400 tall, factor 1.0 — using 1920/2400 would under-apply insets by ~20%).
	var canvas_size := Vector2(float(DESIGN_WIDTH), float(DESIGN_HEIGHT))
	var loop := Engine.get_main_loop()
	if loop is SceneTree and (loop as SceneTree).root != null:
		var visible_size := (loop as SceneTree).root.get_visible_rect().size
		if visible_size.x > 0.0 and visible_size.y > 0.0:
			canvas_size = visible_size
	var sx := canvas_size.x / float(window_size.x)
	var sy := canvas_size.y / float(window_size.y)
	var inset_left := maxf(0.0, float(safe.position.x - win_pos.x))
	var inset_top := maxf(0.0, float(safe.position.y - win_pos.y))
	var inset_right := maxf(0.0, float((win_pos.x + window_size.x) - (safe.position.x + safe.size.x)))
	var inset_bottom := maxf(0.0, float((win_pos.y + window_size.y) - (safe.position.y + safe.size.y)))
	margins["left"] = maxf(HUD_MARGIN_X, inset_left * sx + HUD_SAFE_EXTRA)
	margins["right"] = maxf(HUD_MARGIN_X, inset_right * sx + HUD_SAFE_EXTRA)
	margins["top"] = maxf(HUD_MARGIN_TOP, inset_top * sy + HUD_SAFE_EXTRA)
	margins["bottom"] = maxf(HUD_MARGIN_BOTTOM, inset_bottom * sy + HUD_SAFE_EXTRA)
	return margins
