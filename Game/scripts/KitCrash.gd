extends Node2D

# Gangnam Crash!! — render + input half, reskinned from the KIT CRASH canvas port.
# The pure simulation lives in KitCrashSim.gd and is loaded at runtime (never referenced
# by name here, per the standalone parse-check constraint). This node owns everything the
# HTML's "DOM / 렌더 / 입력" section did: _draw() replays the canvas world/HUD/panels, and
# _unhandled_input() replays the pointer/keyboard state machine.
#
# Design space is 1280x720 (the canvas). Every frame we compute a fit transform that scales
# and centres the design space inside the (portrait 1080x1920) project viewport, draw through
# it, and inverse-map input positions back into design space. Buttons are immediate-mode rects
# hit-tested against a per-frame list, exactly like the HTML `btns` array.

# ── render-only constants (NOT in the sim; W/H/greenTop/roadTop live here) ──
const DW := 1280.0
const DH := 720.0
const GREEN_TOP := 500.0
const ROAD_TOP := 540.0
const BG_PANEL_H := 500.0
const BG_PANEL_W := 888.0
const BG_PANEL_SEAM := 24.0
const BG_SEAM_STEPS := 6
const FX_CELL := 256.0
const EXPLOSION_FRAMES := 6
const SMOKE_FRAMES := 4
const EXPLOSION_FRAME_TIME := 0.09
const SMOKE_FRAME_TIME := 0.12
const WET_FLASH_TIME := 0.16
const FX_SHAKE_DECAY := 24.0
const CRANE_RELEASE_RATIO := 0.72
const LETTERBOX_HINT_MIN := 96.0

# ── session best, carried across runs like the HTML `bestEver` (session-only, no SaveManager) ──
static var best_ever := 0.0

# ── sim class + constants, resolved at runtime (never a parse-level KitCrashSim reference) ──
var _sim_cls                       # loaded GDScript; untyped on purpose
var _font: Font
var _taxi_tex: Texture2D
var _crane_body_tex: Texture2D
var _crane_boom_tex: Texture2D
var _explosion_tex: Texture2D
var _smoke_tex: Texture2D
var _backgrounds: Array[Texture2D] = []
var _traffic_tex: Dictionary = {}

# sim-derived constants (untyped; filled in _ready from _sim_cls)
var GROUND_Y = 620.0
var PX_PER_M = 15.0
var LAUNCH_X = 360.0
var HOLD_BOOST = 0.18
var CRASH_TIME = 0.72
var SMASH_MAX = 3
var BOOST_MAX = 100.0
var ANGLE_MIN = 12.0
var ANGLE_MAX = 78.0

# ── screen / run state ──
var _screen := "title"             # title | howto | game
var _game                          # sim instance or null; untyped
var _run_seed := 1
var _fit := Transform2D.IDENTITY
var _btns: Array = []              # [{x,y,w,h,id}] rebuilt every _draw

# input state machine (mirrors HTML pressT / boostHeld)
var _press_t := -1.0
var _boost_held := false
var _last_dt := 0.016
var _ev_seen := 0                  # cursor into _game.events for emergent SFX
var _hit_seen: Dictionary = {}     # box index -> true; renderer-only transition memory
var _impact_fx: Array = []         # [{x,y,kind,age}], never fed back into the sim
var _fx_shake := 0.0

var _rain: Array = []              # rainbow stripe colours

func _ready() -> void:
	_sim_cls = load("res://scripts/KitCrashSim.gd")
	_font = load("res://assets/fonts/Pretendard-Regular.otf") as Font
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_load_gangnam_art()
	# pull render-facing constants from the single source of truth (the sim)
	GROUND_Y = float(_sim_cls.GROUND_Y)
	PX_PER_M = float(_sim_cls.PX_PER_M)
	LAUNCH_X = float(_sim_cls.LAUNCH_X)
	HOLD_BOOST = float(_sim_cls.HOLD_BOOST)
	CRASH_TIME = float(_sim_cls.CRASH_TIME)
	SMASH_MAX = int(_sim_cls.SMASH_MAX)
	BOOST_MAX = float(_sim_cls.BOOST_MAX)
	ANGLE_MIN = float(_sim_cls.ANGLE_MIN)
	ANGLE_MAX = float(_sim_cls.ANGLE_MAX)

	_rain = [Color("e53935"), Color("fb8c00"), Color("fdd835"),
		Color("43a047"), Color("1e88e5"), Color("8e24aa")]

	_fit = _compute_fit()
	# BGM: keep the menu loop on the internal title; game entry swaps to gameplay.
	AudioManager.play_bgm("lobby")

func _load_gangnam_art() -> void:
	var root := "res://assets/kitcrash/gangnam/"
	_taxi_tex = load(root + "vehicles/taxi-orange.png") as Texture2D
	_crane_body_tex = load(root + "launcher/crane-body.png") as Texture2D
	_crane_boom_tex = load(root + "launcher/crane-boom.png") as Texture2D
	_explosion_tex = load(root + "fx/explosion-sheet.png") as Texture2D
	_smoke_tex = load(root + "fx/smoke-sheet.png") as Texture2D
	_traffic_tex = {
		"kit": load(root + "vehicles/bus-blue.png") as Texture2D,
		"rainbow": load(root + "vehicles/delivery-van-red.png") as Texture2D,
		"wet": load(root + "vehicles/traffic-gray.png") as Texture2D,
	}
	for filename in ["background-a.png", "background-b.png", "background-c.png"]:
		_backgrounds.append(load(root + "backgrounds/" + filename) as Texture2D)

func _clock() -> float:
	return Time.get_ticks_msec() / 1000.0

# Session-local SFX mute (M key), mirroring the HTML `muted` flag: gates only this
# minigame's own sfx — never BGM, never the persisted AudioManager/SaveManager setting.
static var sfx_muted := false

func _sfx(event: String) -> void:
	if sfx_muted:
		return
	AudioManager.sfx(event)

func _compute_fit() -> Transform2D:
	var vp := get_viewport_rect().size
	var s: float = min(vp.x / DW, vp.y / DH)
	var ox := (vp.x - DW * s) * 0.5
	var oy := (vp.y - DH * s) * 0.5
	return Transform2D(0.0, Vector2(s, s), 0.0, Vector2(ox, oy))

# ── main loop (requestAnimationFrame equivalent) ──
func _process(delta: float) -> void:
	if _screen == "game" and _game != null:
		var g = _game
		var now := _clock()
		# hold → boost: checked per frame, exactly like the HTML frame() body
		if _press_t >= 0.0 and not _boost_held and (now - _press_t) >= HOLD_BOOST \
				and g.phase == "fly" and not g.grounded:
			_boost_held = true
			g.set_boost(true)
		var dt: float = min(delta, 0.033)
		_last_dt = dt
		g.step(dt)
		_advance_impact_fx(g, dt)
		if g.phase == "fly" and g.grounded and _boost_held:
			g.set_boost(false)
		_drain_events(g)
	queue_redraw()

func _advance_impact_fx(g, dt: float) -> void:
	for i in range(g.boxes.size()):
		var b = g.boxes[i]
		if bool(b.hit) and not _hit_seen.has(i):
			_hit_seen[i] = true
			var kind := String(b.type)
			_impact_fx.append({
				"x": float(b.x),
				"y": GROUND_Y - (72.0 if kind == "kit" else 58.0),
				"kind": kind,
				"age": 0.0,
			})
			_fx_shake = maxf(_fx_shake, 8.0 if kind == "kit" else 5.0)
	for fx in _impact_fx:
		fx.age = float(fx.age) + dt
	_impact_fx = _impact_fx.filter(func(fx) -> bool:
		var lifetime := WET_FLASH_TIME + SMOKE_FRAMES * SMOKE_FRAME_TIME \
			if String(fx.kind) == "wet" else EXPLOSION_FRAMES * EXPLOSION_FRAME_TIME
		return float(fx.age) < lifetime)
	_fx_shake = maxf(0.0, _fx_shake - FX_SHAKE_DECAY * dt)

# Emergent SFX driven off the sim event log (launch / box / stop). Input-driven sounds
# (angle/power/smash) are played directly in the input handlers, so they are skipped here.
func _drain_events(g) -> void:
	while _ev_seen < g.events.size():
		var ev: String = g.events[_ev_seen]
		_ev_seen += 1
		if ev == "launch":
			_sfx("hit")
		elif ev == "box:kit":
			_sfx("hit")
		elif ev == "box:rainbow":
			_sfx("power_up")
		elif ev == "box:wet":
			_sfx("lose")
		elif ev.begins_with("stop:"):
			best_ever = maxf(best_ever, float(g.best))
			_sfx("win" if g.new_best else "lose")

# ── input ──
func _unhandled_input(event: InputEvent) -> void:
	# emulate_touch_from_mouse is on, so every click also arrives as a touch event.
	# Handle touch only; ignore the paired mouse-button event to avoid double firing.
	if event is InputEventMouseButton:
		return
	if event is InputEventScreenTouch:
		var dpos: Vector2 = _fit.affine_inverse() * event.position
		if event.pressed:
			_on_press(dpos)
		else:
			_on_release()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey:
		if event.echo:
			return
		if event.pressed:
			if event.keycode == KEY_M:
				sfx_muted = not sfx_muted
				get_viewport().set_input_as_handled()
			elif event.keycode == KEY_SPACE:
				_on_space_press()
				get_viewport().set_input_as_handled()
		else:
			if event.keycode == KEY_SPACE:
				_on_release()

func _on_press(dpos: Vector2) -> void:
	var id := _hit_btn(dpos)
	if id != "":
		_action(id)
		return
	if _screen != "game" or _game == null:
		return
	var g = _game
	if g.phase == "angle":
		g.lock_angle()
		_sfx("hop")
	elif g.phase == "power":
		g.lock_power()
		_sfx("swipe")
	elif g.phase == "fly":
		_press_t = _clock()
		_boost_held = false

func _on_release() -> void:
	if _screen != "game" or _game == null:
		return
	var g = _game
	if g.phase == "fly" and _press_t >= 0.0:
		if _boost_held:
			g.set_boost(false)
		elif g.do_smash():
			_sfx("swipe")
	_press_t = -1.0
	_boost_held = false

func _on_space_press() -> void:
	if _screen != "game" or _game == null:
		if _screen == "title":
			_action("start")
		return
	var g = _game
	if g.phase == "angle":
		g.lock_angle()
		_sfx("hop")
	elif g.phase == "power":
		g.lock_power()
		_sfx("swipe")
	elif g.phase == "fly":
		_press_t = _clock()
		_boost_held = false
	elif g.phase == "stopped" and g.stopped_t > 0.9:
		_action("retry")

func _hit_btn(dpos: Vector2) -> String:
	for b in _btns:
		if dpos.x >= b.x and dpos.x <= b.x + b.w and dpos.y >= b.y and dpos.y <= b.y + b.h:
			return String(b.id)
	return ""

func _action(id: String) -> bool:
	_sfx("button")
	if id == "start" or id == "retry":
		_run_seed += 1
		_game = _sim_cls.new(_run_seed, best_ever)
		_screen = "game"
		_reset_input()
		AudioManager.play_bgm("gameplay")
		return true
	if id == "howto":
		_screen = "howto"
		return true
	if id == "closeHowto":
		_screen = "title"
		return true
	if id == "title":
		if _game != null and not _game.result.is_empty():
			best_ever = maxf(best_ever, float(_game.result["best"]))
		_screen = "title"
		_game = null
		_reset_input()
		AudioManager.play_bgm("lobby")
		return true
	if id == "quit":
		if _screen == "title":
			# On the internal title, the red X leaves the minigame back to the main title.
			get_tree().change_scene_to_file("res://Title.tscn")
			return true
		# In-game red X mirrors the HTML 'quit': back to the internal title, best preserved.
		if _game != null and not _game.result.is_empty():
			best_ever = maxf(best_ever, float(_game.result["best"]))
		_screen = "title"
		_game = null
		_reset_input()
		AudioManager.play_bgm("lobby")
		return true
	return false

func _reset_input() -> void:
	_press_t = -1.0
	_boost_held = false
	_ev_seen = 0
	_last_dt = 0.016
	_hit_seen.clear()
	_impact_fx.clear()
	_fx_shake = 0.0

# ══════════════════════════════════════════════════════════════════
#  DRAW
# ══════════════════════════════════════════════════════════════════
func _draw() -> void:
	_fit = _compute_fit()
	_btns.clear()
	var now := _clock()

	# A portrait-safe presentation shell surrounds the fixed landscape playfield.
	_draw_letterbox_shell()
	draw_set_transform_matrix(_fit)
	draw_rect(Rect2(0, 0, DW, DH), Color("139be8"), true)

	if _screen == "title" or _screen == "howto":
		_draw_title(now)
		if _screen == "howto":
			_draw_howto()
		return

	if _game == null:
		return
	var g = _game

	var camx: float = maxf(0.0, float(g.px) - 380.0)
	var camy: float = minf(0.0, float(g.py) - 300.0)
	var total_shake: float = float(g.shake) + _fx_shake
	var shx := (randf() - 0.5) * total_shake
	var shy := (randf() - 0.5) * total_shake
	var world := _fit.translated_local(Vector2(shx, shy - camy * 0.9))

	_draw_gangnam_background(world, camx)
	_draw_ground(world, camx)
	for b in g.boxes:
		_draw_box(world, b, camx)
	_draw_rainbow_trail(world, g, camx)
	if g.phase == "angle" or g.phase == "power" or g.phase == "crash":
		_draw_crane_launcher(world, g, camx)
	var spin: float = float(g.spin) if g.phase == "fly" else 0.0
	_draw_taxi(world, g, camx, spin)
	_draw_crash_fx(world, g, camx)
	_draw_impact_fx(world, camx)
	_draw_pops(world, g, camx, _last_dt)

	# HUD (unshaken, design space)
	if g.phase == "angle" or g.phase == "power":
		_draw_gauge(g)
		_draw_target(g, now)
	if float(g.py) < -40.0:
		draw_set_transform_matrix(_fit)
		var alt := roundi((GROUND_Y - float(g.py)) / PX_PER_M)
		_txt(float(g.px) - camx - 20.0, 40.0, "▲ %dm" % alt, 24, Color("d8262b"), HORIZONTAL_ALIGNMENT_LEFT, true)
	_draw_records(g)
	_draw_aerial(g)
	_draw_sfx_status()
	_draw_close_x()
	if g.phase == "stopped":
		_draw_stop_banner(g)
		_draw_result(g)

# ── low-level helpers ──
func _txt(x: float, y: float, txt: String, size: int, col: Color,
		align := HORIZONTAL_ALIGNMENT_LEFT, bold := false,
		out_px := 0.0, out_col := Color(0, 0, 0, 0)) -> void:
	# Draws with the currently-set canvas transform. Alignment is emulated by measuring the
	# string (canvas textAlign center/right → offset the left origin). y is the baseline.
	var w := _font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var dx := 0.0
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		dx = -w * 0.5
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		dx = -w
	var pos := Vector2(x + dx, y)
	if out_px > 0.0:
		draw_string_outline(_font, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size, int(round(out_px)), out_col)
	elif bold:
		# approximate "Arial Black" weight with a thin same-colour outline
		draw_string_outline(_font, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size, maxi(1, int(round(size * 0.045))), col)
	draw_string(_font, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)

func _screen_txt(x: float, y: float, txt: String, size: int, col: Color,
		align := HORIZONTAL_ALIGNMENT_LEFT, outline := 0) -> void:
	draw_set_transform_matrix(Transform2D.IDENTITY)
	var width := _font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var left := x
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		left -= width * 0.5
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		left -= width
	var pos := Vector2(left, y)
	if outline > 0:
		draw_string_outline(_font, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline,
			Color(0.01, 0.05, 0.09, 0.9))
	draw_string(_font, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)

func _draw_letterbox_shell() -> void:
	var viewport_size := get_viewport_rect().size
	draw_set_transform_matrix(Transform2D.IDENTITY)
	draw_rect(Rect2(Vector2.ZERO, viewport_size), Color("071b2d"), true)
	var scale := _fit.x.length()
	var playfield_size := Vector2(DW, DH) * scale
	var top_band := _fit.origin.y
	var bottom_start := _fit.origin.y + playfield_size.y
	var bottom_band := viewport_size.y - bottom_start
	if top_band < LETTERBOX_HINT_MIN or bottom_band < LETTERBOX_HINT_MIN:
		return

	# The project stays portrait-first; these bands make the landscape minigame
	# intentional and provide useful controls without changing its 1280x720 rules.
	draw_rect(Rect2(0, top_band - 10.0, viewport_size.x, 10.0), Color("ef3b2d"), true)
	draw_rect(Rect2(0, bottom_start, viewport_size.x, 10.0), Color("f4c542"), true)
	var title_size := clampi(roundi(viewport_size.x * 0.070), 42, 72)
	var body_size := clampi(roundi(viewport_size.x * 0.034), 24, 38)
	_screen_txt(viewport_size.x * 0.5, top_band * 0.47, "강남 크래시!!", title_size,
		Color("ff4b3e"), HORIZONTAL_ALIGNMENT_CENTER, 6)
	_screen_txt(viewport_size.x * 0.5, top_band * 0.47 + title_size * 0.95,
		"가로 화면에 최적화된 코믹 아케이드 미니게임", body_size,
		Color("d8ecf8"), HORIZONTAL_ALIGNMENT_CENTER)
	_screen_txt(viewport_size.x * 0.5, bottom_start + bottom_band * 0.37,
		"짧게 탭  급강하   ·   길게 누르기  부스트", body_size,
		Color("f8fbff"), HORIZONTAL_ALIGNMENT_CENTER)
	_screen_txt(viewport_size.x * 0.5, bottom_start + bottom_band * 0.37 + body_size * 1.75,
		"M  효과음 켜기/끄기   ·   화면을 가로로 돌리면 더 크게 플레이",
		maxi(20, body_size - 5), Color("9fc7dd"), HORIZONTAL_ALIGNMENT_CENTER)
	if sfx_muted:
		_screen_txt(viewport_size.x * 0.5,
			bottom_start + bottom_band * 0.37 + body_size * 3.35,
			"현재 효과음 꺼짐", maxi(20, body_size - 3), Color("ffcf4a"),
			HORIZONTAL_ALIGNMENT_CENTER)

func _arc_pts(cx: float, cy: float, r: float, a0: float, a1: float, n := 24) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(n + 1):
		var a := a0 + (a1 - a0) * i / float(n)
		pts.append(Vector2(cx + cos(a) * r, cy + sin(a) * r))
	return pts

# Fill a possibly-concave polygon via ear-clipping (arrow, star lid, etc.).
func _fill_poly(points: PackedVector2Array, col: Color) -> void:
	var idx := Geometry2D.triangulate_polygon(points)
	if idx.is_empty():
		draw_colored_polygon(points, col)
		return
	var i := 0
	while i < idx.size():
		var tri := PackedVector2Array([points[idx[i]], points[idx[i + 1]], points[idx[i + 2]]])
		draw_colored_polygon(tri, col)
		i += 3

func _stroke_closed(points: PackedVector2Array, col: Color, w: float) -> void:
	var pts := points.duplicate()
	pts.append(pts[0])
	draw_polyline(pts, col, w)

func _draw_square_sprite(base: Transform2D, texture: Texture2D, pos: Vector2,
		size: float, anchor_y: float, rotation := 0.0, flip_x := false,
		modulate := Color.WHITE) -> void:
	if texture == null:
		return
	var m := base.translated_local(pos).rotated_local(rotation)
	if flip_x:
		m = m.scaled_local(Vector2(-1.0, 1.0))
	draw_set_transform_matrix(m)
	draw_texture_rect(texture, Rect2(-size * 0.5, -size * anchor_y, size, size),
		false, modulate)

# ── world layers ──
func _draw_gangnam_background(base: Transform2D, camx: float) -> void:
	draw_set_transform_matrix(base)
	draw_rect(Rect2(0, 0, DW, BG_PANEL_H), Color("139be8"), true)
	if _backgrounds.is_empty():
		return
	var parallax_x := camx * 0.22
	var stride := BG_PANEL_W - BG_PANEL_SEAM
	var start := floori(parallax_x / stride) - 1
	var sign_labels := ["강남대로", "교통 안내", "서울 광장"]
	for i in range(start, start + 5):
		var panel_index := posmod(i, _backgrounds.size())
		var tex := _backgrounds[panel_index]
		var x := i * stride - parallax_x
		var source_size := tex.get_size()
		var seam_source_w := source_size.x * BG_PANEL_SEAM / BG_PANEL_W
		var seam_slice := BG_PANEL_SEAM / BG_SEAM_STEPS
		var source_slice := seam_source_w / BG_SEAM_STEPS
		# Cross-fade the first 48px over the previous panel, then draw the
		# remaining source opaque. This hides abrupt generated-plate boundaries.
		for seam_i in range(BG_SEAM_STEPS):
			var alpha := float(seam_i + 1) / BG_SEAM_STEPS
			draw_texture_rect_region(tex,
				Rect2(x + seam_i * seam_slice, 0, seam_slice + 1.0, BG_PANEL_H),
				Rect2(seam_i * source_slice, 0, source_slice + 1.0, source_size.y),
				Color(1, 1, 1, alpha))
		draw_texture_rect_region(tex,
			Rect2(x + BG_PANEL_SEAM, 0, BG_PANEL_W - BG_PANEL_SEAM + 1.0, BG_PANEL_H),
			Rect2(seam_source_w, 0, source_size.x - seam_source_w, source_size.y))
		# Generated plates keep signs blank; exact Korean labels are rendered here.
		draw_rect(Rect2(x + 272.0, 150.0, 118.0, 42.0), Color("27445c"), true)
		draw_rect(Rect2(x + 272.0, 150.0, 118.0, 42.0), Color("d5e7f2"), false, 2.0)
		_txt(x + 331.0, 178.0, sign_labels[panel_index], 17, Color("f7fbff"),
			HORIZONTAL_ALIGNMENT_CENTER, true)

func _draw_ground(base: Transform2D, camx: float) -> void:
	draw_set_transform_matrix(base)
	draw_rect(Rect2(0, GREEN_TOP, DW, ROAD_TOP - GREEN_TOP), Color("d7dde0"), true)
	draw_rect(Rect2(0, GREEN_TOP, DW, 8), Color("edf2f4"), true)
	draw_rect(Rect2(0, ROAD_TOP, DW, DH - ROAD_TOP), Color("303a43"), true)
	draw_rect(Rect2(0, ROAD_TOP, DW, 6), Color("f4d35e"), true)

	# Rush-hour traffic stays in the far lane. These copies are decorative only and
	# smaller/darker than the foreground collision vehicles.
	var traffic_gap := 360.0
	var traffic_start := floori((camx * 0.72 - 120.0) / traffic_gap)
	for i in range(traffic_start, traffic_start + 6):
		var x := i * traffic_gap - camx * 0.72 + 120.0
		var kind: String = ["kit", "rainbow", "wet"][posmod(i, 3)]
		if kind == "wet":
			draw_set_transform_matrix(base)
			var source := Rect2(170, 205, 170, 110)
			draw_texture_rect_region(_traffic_tex["wet"] as Texture2D,
				Rect2(x - 52, 520, 104, 62), source, Color(0.72, 0.78, 0.82, 0.72))
		else:
			var anchor := 0.666 if kind == "kit" else 0.752
			_draw_square_sprite(base, _traffic_tex[kind] as Texture2D, Vector2(x, 582),
				104.0 if kind == "kit" else 88.0, anchor, 0.0, kind == "kit",
				Color(0.72, 0.78, 0.82, 0.72))

	draw_set_transform_matrix(base)
	for lane_y in [604.0, 684.0]:
		var dash_start := floori((camx - 100.0) / 180.0)
		for i in range(dash_start, dash_start + 10):
			var x := i * 180.0 - camx
			draw_rect(Rect2(x, lane_y, 92, 7), Color(0.92, 0.94, 0.95, 0.86), true)

	# Repeating zebra crossings sell the intersection without adding collision geometry.
	var crossing_gap := 1120.0
	var crossing_start := floori((camx - 180.0) / crossing_gap)
	for i in range(crossing_start, crossing_start + 3):
		var x := i * crossing_gap - camx + 260.0
		for stripe in range(8):
			draw_rect(Rect2(x + stripe * 24.0, ROAD_TOP + 12.0, 13.0, DH - ROAD_TOP - 22.0),
				Color(0.93, 0.95, 0.96, 0.82), true)

func _draw_box(base: Transform2D, b, camx: float) -> void:
	var x := float(b.x) - camx
	if x < -240.0 or x > DW + 240.0 or bool(b.hit):
		return
	var kind := String(b.type)
	if kind == "kit":
		_draw_square_sprite(base, _traffic_tex[kind] as Texture2D, Vector2(x, GROUND_Y),
			174.0, 0.666, 0.0, true)
	elif kind == "rainbow":
		_draw_square_sprite(base, _traffic_tex[kind] as Texture2D, Vector2(x, GROUND_Y),
			148.0, 0.752)
	else:
		draw_set_transform_matrix(base)
		draw_texture_rect_region(_traffic_tex[kind] as Texture2D,
			Rect2(x - 126.0, GROUND_Y - 70.0, 252.0, 70.0),
			Rect2(26, 205, 460, 110))

func _taxi_render_position(g, camx: float) -> Vector2:
	if g.phase != "crash":
		return Vector2(float(g.px) - camx, float(g.py))
	var u: float = clampf(float(g.crash_t) / CRASH_TIME, 0.0, 1.0)
	var eased := u * u * (3.0 - 2.0 * u)
	return Vector2(float(g.px) - camx - (1.0 - eased) * 44.0,
		GROUND_Y - sin(u * PI) * 72.0)

func _draw_taxi(base: Transform2D, g, camx: float, spin: float) -> void:
	var pos := _taxi_render_position(g, camx)
	var rotation := spin
	if g.phase == "crash":
		var u: float = clampf(float(g.crash_t) / CRASH_TIME, 0.0, 1.0)
		rotation = -0.42 * sin(u * PI)
	_draw_square_sprite(base, _taxi_tex, pos, 150.0, 0.69, rotation)

func _draw_crane_boom(base: Transform2D, pivot: Vector2, angle: float) -> Vector2:
	var boom_size := 300.0
	var m := base.translated_local(pivot).rotated_local(angle)
	draw_set_transform_matrix(m)
	draw_texture_rect(_crane_boom_tex,
		Rect2(-boom_size * (26.0 / 512.0), -boom_size * 0.5, boom_size, boom_size), false)
	return pivot + Vector2(cos(angle), sin(angle)) * 268.0

func _draw_crane_launcher(base: Transform2D, g, camx: float) -> void:
	var body_x := 154.0 - camx
	var pivot := Vector2(112.0 - camx, GROUND_Y - 88.0)
	_draw_square_sprite(base, _crane_body_tex, Vector2(body_x, GROUND_Y),
		318.0, 0.668)
	var launch_angle: float = float(g.angle)
	if g.phase == "angle":
		launch_angle = ANGLE_MIN + float(g.gauge) * (ANGLE_MAX - ANGLE_MIN)
	var boom_angle := -deg_to_rad(launch_angle)
	if g.phase == "power":
		boom_angle -= sin(_clock() * 24.0) * 0.008 * float(g.gauge)
	var release_u := 0.0
	if g.phase == "crash":
		release_u = clampf(float(g.crash_t) / CRASH_TIME, 0.0, 1.0)
		var eased := release_u * release_u * (3.0 - 2.0 * release_u)
		boom_angle = lerpf(boom_angle, -0.05, eased)
	var tip := _draw_crane_boom(base, pivot, boom_angle)
	var taxi_pos := _taxi_render_position(g, camx)
	draw_set_transform_matrix(base)
	var taxi_hook := taxi_pos + Vector2(0, -66)
	var released: bool = g.phase == "crash" and release_u >= CRANE_RELEASE_RATIO
	if released:
		# The hook snaps free at the same moment as the launch starburst.
		draw_line(tip, tip + Vector2(10, 34), Color("31383d"), 4.0)
		draw_arc(tip + Vector2(12, 39), 8.0, -PI * 0.2, PI * 0.85, 12,
			Color("f0b323"), 4.0)
	elif g.phase == "power":
		var tension := float(g.gauge)
		var cable := PackedVector2Array()
		var delta := taxi_hook - tip
		var perpendicular := Vector2(-delta.y, delta.x).normalized()
		for cable_i in range(9):
			var cable_t := cable_i / 8.0
			var wobble := sin(_clock() * 30.0 + cable_i * 1.8) \
				* lerpf(5.0, 1.0, tension) * sin(cable_t * PI)
			cable.append(tip.lerp(taxi_hook, cable_t) + perpendicular * wobble)
		draw_polyline(cable, Color("192126"), 4.0 + tension * 2.0)
		draw_polyline(cable, Color(0.95, 0.71, 0.16, 0.35 + tension * 0.45), 1.5)
		draw_circle(taxi_hook, 6.0 + tension * 2.0, Color("f0b323"))
	else:
		draw_line(tip, taxi_hook, Color("31383d"), 4.0)
		draw_circle(taxi_hook, 5.0, Color("f0b323"))

func _draw_rainbow_trail(base: Transform2D, g, camx: float) -> void:
	if float(g.rainbow) <= 0.0:
		return
	draw_set_transform_matrix(base)
	var a: float = minf(1.0, float(g.rainbow) * 1.6)
	for i in range(6):
		var c: Color = _rain[i]
		c.a = a * 0.85
		draw_rect(Rect2(float(g.px) - camx - 150.0, float(g.py) - 64.0 + i * 8, 120, 7), c, true)

func _draw_fx_cell(base: Transform2D, texture: Texture2D, world_pos: Vector2,
		frame: int, draw_size: float, modulate := Color.WHITE) -> void:
	if texture == null:
		return
	var col := frame % 2
	var row := floori(frame / 2.0)
	draw_set_transform_matrix(base)
	draw_texture_rect_region(texture,
		Rect2(world_pos - Vector2.ONE * draw_size * 0.5, Vector2.ONE * draw_size),
		Rect2(col * FX_CELL, row * FX_CELL, FX_CELL, FX_CELL), modulate)

func _draw_impact_fx(base: Transform2D, camx: float) -> void:
	for fx in _impact_fx:
		var x := float(fx.x) - camx
		if x < -240.0 or x > DW + 240.0:
			continue
		var kind := String(fx.kind)
		var age := float(fx.age)
		var pos := Vector2(x, float(fx.y))
		var lifetime := WET_FLASH_TIME + SMOKE_FRAMES * SMOKE_FRAME_TIME \
			if kind == "wet" else EXPLOSION_FRAMES * EXPLOSION_FRAME_TIME
		var wreck_alpha := clampf(1.0 - age / lifetime, 0.0, 1.0) * 0.72
		var wreck_modulate := Color(0.34, 0.34, 0.34, wreck_alpha)
		# Keep a darkened vehicle silhouette under the effect instead of popping
		# the target out on the exact collision frame.
		if kind == "kit":
			_draw_square_sprite(base, _traffic_tex[kind] as Texture2D,
				Vector2(x, GROUND_Y + 5.0), 174.0, 0.666, -0.10, true,
				wreck_modulate)
		elif kind == "rainbow":
			_draw_square_sprite(base, _traffic_tex[kind] as Texture2D,
				Vector2(x + 10.0, GROUND_Y + 4.0), 148.0, 0.752, 0.08, false,
				wreck_modulate)
		else:
			draw_set_transform_matrix(base)
			draw_texture_rect_region(_traffic_tex[kind] as Texture2D,
				Rect2(x - 126.0, GROUND_Y - 66.0, 252.0, 70.0),
				Rect2(26, 205, 460, 110), wreck_modulate)
		if kind == "wet":
			if age < WET_FLASH_TIME:
				var flash_frame := mini(1, int(age / (WET_FLASH_TIME * 0.5)))
				_draw_fx_cell(base, _explosion_tex, pos, flash_frame, 116.0)
			else:
				var smoke_frame := mini(SMOKE_FRAMES - 1,
					int((age - WET_FLASH_TIME) / SMOKE_FRAME_TIME))
				_draw_fx_cell(base, _smoke_tex, pos, smoke_frame, 148.0)
		elif kind == "kit":
			var frame := mini(EXPLOSION_FRAMES - 1, int(age / EXPLOSION_FRAME_TIME))
			# Bus impact rises vertically as a two-stage fire column.
			_draw_fx_cell(base, _explosion_tex, pos, frame, 218.0)
			_draw_fx_cell(base, _explosion_tex, pos + Vector2(0, -72),
				maxi(0, frame - 1), 164.0, Color(1, 0.92, 0.78, 0.92))
		else:
			var frame := mini(EXPLOSION_FRAMES - 1, int(age / EXPLOSION_FRAME_TIME))
			# Delivery impact rolls forward in the taxi's travel direction.
			for burst_i in range(3):
				_draw_fx_cell(base, _explosion_tex,
					pos + Vector2(burst_i * 48.0, -burst_i * 10.0),
					maxi(0, frame - burst_i), 168.0 - burst_i * 28.0,
					Color(1, 1, 1, 1.0 - burst_i * 0.16))

func _draw_crash_fx(base: Transform2D, g, camx: float) -> void:
	if g.phase != "crash" or float(g.crash_t) < CRASH_TIME * CRANE_RELEASE_RATIO:
		return
	var taxi_pos := _taxi_render_position(g, camx)
	var x := taxi_pos.x
	var y := taxi_pos.y - 30.0
	# starburst
	draw_set_transform_matrix(base.translated_local(Vector2(x, y)))
	var star := PackedVector2Array()
	for i in range(12):
		var a := i / 12.0 * TAU
		var rr := 20.0 if (i % 2) == 1 else 48.0
		star.append(Vector2(cos(a) * rr, sin(a) * rr))
	_fill_poly(star, Color("fbe13b"))
	_stroke_closed(star, Color("caa50a"), 3)
	draw_set_transform_matrix(base.translated_local(Vector2(x, y - 70.0)).rotated_local(-0.12))
	_txt(0, 0, "발사!!", 42, Color("d8262b"), HORIZONTAL_ALIGNMENT_CENTER,
		false, 5.0, Color("fbe13b"))

func _draw_pops(base: Transform2D, g, camx: float, dt: float) -> void:
	draw_set_transform_matrix(base)
	for p in g.pops:
		p.t = float(p.t) + dt
		if float(p.t) > 1.1:
			continue
		var a: float = maxf(0.0, 1.0 - float(p.t) / 1.1)
		var style := String(p.style)
		var size := 30 if style == "r" else 26
		var col := Color("d8262b") if style == "r" else (Color("555555") if style == "g" else Color("111111"))
		col.a = a
		var text := String(p.text)
		var vehicle_message := false
		if text == "개봉!":
			text = "버스 돌파! 급강하 +1"
			vehicle_message = true
		elif text == "상자 개봉 속도 증가":
			text = "배송차 돌파! 부스트 충전"
			vehicle_message = true
		elif text == "아 잠깐만…":
			text = "정체 구간! 감속"
			vehicle_message = true
		if vehicle_message:
			var message_y := minf(float(p.y) - 72.0 - 40.0 * float(p.t),
				GREEN_TOP - 18.0)
			var message_x := float(p.x) - camx
			var message_w := _font.get_string_size(
				text, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x
			draw_set_transform_matrix(base)
			draw_rect(Rect2(message_x - message_w * 0.5 - 14.0, message_y - 29.0,
				message_w + 28.0, 38.0), Color(1, 1, 1, a * 0.90), true)
			draw_rect(Rect2(message_x - message_w * 0.5 - 14.0, message_y - 29.0,
				message_w + 28.0, 38.0), Color(0.06, 0.12, 0.18, a), false, 2.0)
			_txt(message_x, message_y, text, 28, Color(0.06, 0.12, 0.18, a),
				HORIZONTAL_ALIGNMENT_CENTER, true)
		else:
			_txt(float(p.x) - camx, float(p.y) - 40.0 * float(p.t), text,
				size, col, HORIZONTAL_ALIGNMENT_CENTER, true)

# ── HUD ──
func _draw_records(g) -> void:
	draw_set_transform_matrix(_fit)
	draw_rect(Rect2(840, 14, 360, 76), Color(0.03, 0.10, 0.16, 0.68), true)
	draw_rect(Rect2(840, 14, 360, 76), Color(0.76, 0.90, 0.98, 0.72), false, 2.0)
	var c := Color("f7fbff")
	_txt(980, 44, "최고 기록:", 24, c, HORIZONTAL_ALIGNMENT_RIGHT, true)
	_txt(980, 76, "현재 거리:", 24, c, HORIZONTAL_ALIGNMENT_RIGHT, true)
	_txt(1180, 44, "%.2fm" % best_ever, 24, c, HORIZONTAL_ALIGNMENT_RIGHT, true)
	_txt(1180, 76, "%.2fm" % float(g.dist), 24, c, HORIZONTAL_ALIGNMENT_RIGHT, true)

func _draw_aerial(g) -> void:
	draw_set_transform_matrix(_fit)
	draw_rect(Rect2(16, 16, 276, 120), Color(0.03, 0.10, 0.16, 0.76), true)
	draw_rect(Rect2(16, 16, 276, 120), Color(0.76, 0.90, 0.98, 0.78), false, 2.0)
	_txt(28, 46, "공중 액션", 24, Color("f7fbff"), HORIZONTAL_ALIGNMENT_LEFT, true)
	_txt(28, 79, "급강하", 19, Color("ffb4ad"), HORIZONTAL_ALIGNMENT_LEFT, true)
	for i in range(SMASH_MAX):
		var pip_pos := Vector2(126.0 + i * 30.0, 72.0)
		draw_circle(pip_pos, 10.0, Color("ff554d") if i < int(g.smash) else Color("384957"))
		draw_circle(pip_pos, 10.0, Color("ffd9d4"), false, 2.0)
	_txt(28, 116, "부스트", 19, Color("a8c8ff"), HORIZONTAL_ALIGNMENT_LEFT, true)
	draw_rect(Rect2(106, 96, 142, 18), Color("263746"), true)
	var boost_ratio: float = clampf(float(g.boost) / BOOST_MAX, 0.0, 1.0)
	draw_rect(Rect2(108, 98, 138.0 * boost_ratio, 14), Color("4c82ff"), true)
	draw_rect(Rect2(106, 96, 142, 18), Color("c8dcff"), false, 2.0)
	_txt(256, 114, "%d%%" % ceili(float(g.boost)), 17, Color("f7fbff"),
		HORIZONTAL_ALIGNMENT_RIGHT, true)

func _draw_sfx_status() -> void:
	if not sfx_muted:
		return
	draw_set_transform_matrix(_fit)
	draw_rect(Rect2(512, 16, 196, 40), Color(0.03, 0.10, 0.16, 0.76), true)
	draw_rect(Rect2(512, 16, 196, 40), Color("ffcf4a"), false, 2.0)
	_txt(610, 43, "효과음 꺼짐 · M", 18, Color("ffdc73"),
		HORIZONTAL_ALIGNMENT_CENTER, true)

func _draw_close_x() -> void:
	draw_set_transform_matrix(_fit)
	draw_circle(Vector2(1240, 40), 24, Color("d8262b"))
	draw_line(Vector2(1230, 30), Vector2(1250, 50), Color(1, 1, 1), 6)
	draw_line(Vector2(1250, 30), Vector2(1230, 50), Color(1, 1, 1), 6)
	_btns.append({"x": 1216, "y": 16, "w": 48, "h": 48, "id": "quit"})

func _draw_gauge(g) -> void:
	var gx := float(g.px) - 260.0
	var gy: float = GROUND_Y - 250.0
	var r := 110.0
	var base := _fit.translated_local(Vector2(gx, gy))
	draw_set_transform_matrix(base)
	# white quarter fan: origin → up → arc(-PI/2..0) → right → close
	var fan := PackedVector2Array([Vector2(0, 0)])
	fan.append_array(_arc_pts(0, 0, r, -PI / 2, 0))
	draw_colored_polygon(fan, Color(1, 1, 1))
	var outline := PackedVector2Array([Vector2(0, 0)])
	outline.append_array(_arc_pts(0, 0, r, -PI / 2, 0))
	outline.append(Vector2(0, 0))
	draw_polyline(outline, Color("111111"), 5)
	if g.phase == "power":
		var pie := PackedVector2Array([Vector2(0, 0)])
		pie.append_array(_arc_pts(0, 0, r - 8, -PI / 2, -PI / 2 + float(g.gauge) * PI / 2))
		draw_colored_polygon(pie, Color("e62828", 0.75))
	var ang: float = (ANGLE_MIN + float(g.gauge) * (ANGLE_MAX - ANGLE_MIN)) if g.phase == "angle" else float(g.angle)
	var a := -ang * PI / 180.0
	draw_line(Vector2.ZERO, Vector2(cos(a) * (r - 14), sin(a) * (r - 14)), Color("ee1111"), 6)
	_txt(60, 52, "멈춰!", 30, Color("ee1111"), HORIZONTAL_ALIGNMENT_CENTER, true)
	if g.phase == "power":
		_txt(60, 92, "%dkm/h" % roundi(30.0 + float(g.gauge) * 270.0), 30, Color("ee1111"), HORIZONTAL_ALIGNMENT_CENTER, true)

func _draw_target(g, t: float) -> void:
	draw_set_transform_matrix(_fit)
	var x := float(g.px)
	var y: float = GROUND_Y - 190.0 + sin(t * 4.0) * 10.0
	_txt(x, y - 30.0, "택시", 40, Color("111111"), HORIZONTAL_ALIGNMENT_CENTER, true)
	_fill_poly(PackedVector2Array([
		Vector2(x - 34, y), Vector2(x + 34, y), Vector2(x + 34, y + 26),
		Vector2(x + 58, y + 26), Vector2(x, y + 66),
		Vector2(x - 58, y + 26), Vector2(x - 34, y + 26)]), Color("e8321e"))

func _draw_stop_banner(g) -> void:
	if float(g.stopped_t) > 0.9:
		return
	draw_set_transform_matrix(_fit.translated_local(Vector2(DW / 2, 300)).rotated_local(-0.05))
	_txt(0, 0, "정지!!", 96, Color("e9319a"), HORIZONTAL_ALIGNMENT_CENTER, false, 7.0, Color(1, 1, 1))

func _draw_result(g) -> void:
	if float(g.stopped_t) <= 0.9:
		return
	var w := 760.0
	var h := 380.0
	var x := (DW - w) / 2.0
	var y := 150.0
	draw_set_transform_matrix(_fit)
	draw_rect(Rect2(0, 0, DW, DH), Color(0, 0, 0, 0.25), true)
	draw_rect(Rect2(x, y, w, h), Color(1, 1, 1), true)
	draw_rect(Rect2(x, y, w, h), Color("333333"), false, 3)
	_txt(DW / 2, y + 64, "게임 결과", 40, Color("111111"), HORIZONTAL_ALIGNMENT_CENTER, true)
	var red := Color("d8262b")
	_txt(x + 70, y + 150, "최고 기록:", 30, red, HORIZONTAL_ALIGNMENT_LEFT, true)
	_txt(x + 70, y + 200, "현재 기록:", 30, red, HORIZONTAL_ALIGNMENT_LEFT, true)
	_txt(x + w - 90, y + 150, "%.2fm" % best_ever, 30, red, HORIZONTAL_ALIGNMENT_RIGHT, true)
	_txt(x + w - 90, y + 200, "%.2fm" % float(g.result["dist"]), 30, red, HORIZONTAL_ALIGNMENT_RIGHT, true)
	if g.new_best:
		draw_set_transform_matrix(_fit.translated_local(Vector2(x + w - 150, y + 92)).rotated_local(-0.35))
		_txt(0, 0, "신기록!!!", 30, Color("e8321e"), HORIZONTAL_ALIGNMENT_CENTER, true)
	_button(_fit, x + 150, y + 260, 200, 62, "재시작", Color("2fa84f"), "retry")
	_button(_fit, x + w - 350, y + 260, 200, 62, "시작 화면", Color("d9822b"), "title")

func _button(base: Transform2D, x: float, y: float, w: float, h: float, label: String, color: Color, id: String) -> void:
	draw_set_transform_matrix(base)
	draw_rect(Rect2(x, y, w, h), color, true)
	draw_rect(Rect2(x, y, w, h), Color("222222"), false, 2.5)
	_txt(x + w / 2, y + h / 2 + 10, label, 26, Color(1, 1, 1), HORIZONTAL_ALIGNMENT_CENTER, true)
	_btns.append({"x": x, "y": y, "w": w, "h": h, "id": id})

# ── title / howto ──
func _draw_title_launcher(t: float) -> void:
	var taxi_pos := Vector2(390.0, GROUND_Y - 4.0 + sin(t * 2.0) * 3.0)
	var pivot := Vector2(112.0, GROUND_Y - 88.0)
	_draw_square_sprite(_fit, _crane_body_tex, Vector2(154.0, GROUND_Y),
		318.0, 0.668)
	var boom_angle := -0.62 + sin(t * 0.8) * 0.06
	var tip := _draw_crane_boom(_fit, pivot, boom_angle)
	draw_set_transform_matrix(_fit)
	draw_line(tip, taxi_pos + Vector2(0, -66), Color("31383d"), 4.0)
	draw_circle(taxi_pos + Vector2(0, -66), 5.0, Color("f0b323"))
	_draw_square_sprite(_fit, _taxi_tex, taxi_pos, 150.0, 0.69)

func _draw_title(t: float) -> void:
	_draw_gangnam_background(_fit, t * 40.0)
	_draw_ground(_fit, t * 40.0)
	_draw_title_launcher(t)
	draw_set_transform_matrix(_fit)
	draw_rect(Rect2(390, 88, 580, 180), Color(0.03, 0.10, 0.16, 0.38), true)
	draw_rect(Rect2(390, 88, 580, 180), Color(0.84, 0.94, 1.0, 0.72), false, 3.0)
	var title_y := 188.0 + sin(t * 2.0) * 5.0
	_txt(690, title_y, "강남 크래시!!", 96, Color("d8262b"),
		HORIZONTAL_ALIGNMENT_CENTER, false, 8.0, Color(1, 1, 1))
	_txt(690, 250, "서울 택시를 던져 러시아워를 뚫어라", 26,
		Color(1, 1, 1), HORIZONTAL_ALIGNMENT_CENTER, false, 5.0, Color("263b57"))
	_button(_fit, 980, 320, 240, 66, "게임 시작", Color("4a4a4a"), "start")
	_button(_fit, 980, 404, 240, 66, "게임 방법", Color("2c4c86"), "howto")
	draw_set_transform_matrix(_fit)
	draw_rect(Rect2(0, DH - 44, DW, 44), Color("233a63"), true)
	_txt(24, DH - 14, "강남역풍 가상 사거리 · 브랜드 없는 코믹 아케이드 액션",
		20, Color(1, 1, 1), HORIZONTAL_ALIGNMENT_LEFT, true)
	_draw_sfx_status()
	_draw_close_x()

func _draw_howto() -> void:
	draw_set_transform_matrix(_fit)
	draw_rect(Rect2(0, 0, DW, DH), Color(0, 0, 0, 0.35), true)
	var w := 860.0
	var h := 520.0
	var x := (DW - w) / 2.0
	var y := 80.0
	draw_rect(Rect2(x, y, w, h), Color("fbf6e8"), true)
	draw_rect(Rect2(x, y, w, h), Color("b8342e"), false, 4)
	_txt(DW / 2, y + 62, "게임 방법", 36, Color("111111"), HORIZONTAL_ALIGNMENT_CENTER, true)
	var lines := [
		"1. 클릭 ① — 발사 각도를 멈춘다 (게이지 바늘)",
		"2. 클릭 ② — 발사 파워를 멈춘다 (km/h)",
		"3. 견인 크레인이 택시를 사거리로 내던진다.",
		"4. 공중 짧은 클릭 = 급강하 † ×3 (바운스 강화)",
		"5. 공중 길게 누르기 = 부스트 (파란 게이지 소모)",
		"6. 차량: 버스=급강하 +1 / 배송차=부스트 / 정체 차량=감속",
		"",
		"M = 효과음 끄기 · 최고 기록은 세션 동안만 저장",
	]
	for i in range(lines.size()):
		_txt(x + 64, y + 120 + i * 40, String(lines[i]), 25, Color("111111"), HORIZONTAL_ALIGNMENT_LEFT, false)
	_button(_fit, DW / 2 - 100, y + h - 76, 200, 56, "닫기", Color("4a4a4a"), "closeHowto")
