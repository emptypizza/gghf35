extends Node2D

# KIT CRASH!! — render + input half, ported from kit-crash.html (canvas prototype).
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
const GREEN_TOP := 560.0
const ROAD_TOP := 604.0

# ── session best, carried across runs like the HTML `bestEver` (session-only, no SaveManager) ──
static var best_ever := 0.0

# ── sim class + constants, resolved at runtime (never a parse-level KitCrashSim reference) ──
var _sim_cls                       # loaded GDScript; untyped on purpose
var _font: Font

# sim-derived constants (untyped; filled in _ready from _sim_cls)
var GROUND_Y = 620.0
var PX_PER_M = 15.0
var LAUNCH_X = 360.0
var HOLD_BOOST = 0.18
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

# palette for KIT RUSH buildings: {body, win, style}
var _palette: Array = []
var _rain: Array = []              # rainbow stripe colours

func _ready() -> void:
	_sim_cls = load("res://scripts/KitCrashSim.gd")
	_font = load("res://assets/fonts/Pretendard-Regular.otf") as Font
	# pull render-facing constants from the single source of truth (the sim)
	GROUND_Y = float(_sim_cls.GROUND_Y)
	PX_PER_M = float(_sim_cls.PX_PER_M)
	LAUNCH_X = float(_sim_cls.LAUNCH_X)
	HOLD_BOOST = float(_sim_cls.HOLD_BOOST)
	SMASH_MAX = int(_sim_cls.SMASH_MAX)
	BOOST_MAX = float(_sim_cls.BOOST_MAX)
	ANGLE_MIN = float(_sim_cls.ANGLE_MIN)
	ANGLE_MAX = float(_sim_cls.ANGLE_MAX)

	_palette = [
		{"body": Color("9b9b9b"), "win": Color("ffffff"), "style": "band"},
		{"body": Color("2c4c86"), "win": Color("ffffff"), "style": "stripe"},
		{"body": Color("f6e5a3"), "win": Color("ffffff"), "style": "grid"},
		{"body": Color("c0622d"), "win": Color("ffffff"), "style": "grid"},
		{"body": Color("b9b9b9"), "win": Color("e8e8e8"), "style": "grid"},
	]
	_rain = [Color("e53935"), Color("fb8c00"), Color("fdd835"),
		Color("43a047"), Color("1e88e5"), Color("8e24aa")]

	_fit = _compute_fit()
	# BGM: keep the menu loop on the internal title; game entry swaps to gameplay.
	AudioManager.play_bgm("lobby")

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
		if g.phase == "fly" and g.grounded and _boost_held:
			g.set_boost(false)
		_drain_events(g)
	queue_redraw()

# Emergent SFX driven off the sim event log (launch / box / stop). Input-driven sounds
# (angle/power/smash) are played directly in the input handlers, so they are skipped here.
func _drain_events(g) -> void:
	while _ev_seen < g.events.size():
		var ev: String = g.events[_ev_seen]
		_ev_seen += 1
		if ev == "launch":
			_sfx("hit")
		elif ev == "box:kit":
			_sfx("power_up")
		elif ev == "box:rainbow":
			_sfx("coin_chime")
		elif ev == "box:wet":
			_sfx("splash")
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
		AudioManager.play_bgm("lobby")
		return true
	return false

func _reset_input() -> void:
	_press_t = -1.0
	_boost_held = false
	_ev_seen = 0
	_last_dt = 0.016

# ══════════════════════════════════════════════════════════════════
#  DRAW
# ══════════════════════════════════════════════════════════════════
func _draw() -> void:
	_fit = _compute_fit()
	_btns.clear()
	var now := _clock()

	# letterbox (body #1c1c1c) then the sky fills the design rect (#A8DCEF)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	draw_rect(Rect2(Vector2.ZERO, get_viewport_rect().size), Color("1c1c1c"), true)
	draw_set_transform_matrix(_fit)
	draw_rect(Rect2(0, 0, DW, DH), Color("a8dcef"), true)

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
	var shx := (randf() - 0.5) * float(g.shake)
	var shy := (randf() - 0.5) * float(g.shake)
	var world := _fit.translated_local(Vector2(shx, shy - camy * 0.9))

	_draw_clouds(world, camx)
	_draw_buildings(world, camx)
	_draw_ground(world, camx)
	for b in g.boxes:
		_draw_box(world, b, camx)
	_draw_rainbow_trail(world, g, camx)
	if g.phase == "crash":
		_draw_bike_rider(world, float(g.bike_x) - camx, GROUND_Y)
	if g.phase == "angle" or g.phase == "power":
		_draw_bike_rider(world, float(g.px) - 560.0 - camx, GROUND_Y)
	var flail: float = float(g.t) if g.phase == "fly" else 0.0
	var spin: float = float(g.spin) if g.phase == "fly" else 0.0
	_draw_stickman(world, float(g.px) - camx, float(g.py), spin, flail, false)
	_draw_crash_fx(world, g, camx)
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

func _ellipse_pts(cx: float, cy: float, rx: float, ry: float, rot: float, n := 22) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var cr := cos(rot)
	var sr := sin(rot)
	for i in range(n):
		var a := TAU * i / float(n)
		var ex := cos(a) * rx
		var ey := sin(a) * ry
		pts.append(Vector2(cx + ex * cr - ey * sr, cy + ex * sr + ey * cr))
	return pts

func _fill_ellipse(cx: float, cy: float, rx: float, ry: float, rot: float, col: Color) -> void:
	draw_colored_polygon(_ellipse_pts(cx, cy, rx, ry, rot), col)

func _stroke_ellipse(cx: float, cy: float, rx: float, ry: float, rot: float, col: Color, w: float) -> void:
	var pts := _ellipse_pts(cx, cy, rx, ry, rot)
	pts.append(pts[0])
	draw_polyline(pts, col, w)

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

func _bseed(i: int) -> float:
	# 1:1 with the HTML bseed(): uint32 hash → [0,1). & 0xFFFFFFFF emulates >>>0.
	var s := (i * 2654435761) & 0xFFFFFFFF
	var x := (s ^ (s >> 13)) & 0xFFFFFFFF
	return float(x % 1000) / 1000.0

# ── world layers ──
func _draw_clouds(base: Transform2D, camx: float) -> void:
	draw_set_transform_matrix(base)
	draw_rect(Rect2(0, 84, DW, 34), Color(1, 1, 1, 0.55), true)
	draw_rect(Rect2(0, 140, DW, 20), Color(1, 1, 1, 0.55), true)
	var gap := 700.0
	var start := floori((camx * 0.2 - 200.0) / gap)
	for i in range(start, start + 4):
		var x := i * gap - camx * 0.2 + float((i * 137) % 180)
		var y := 70.0 + float((i * 89) % 60)
		_fill_ellipse(x, y, 64, 22, 0.0, Color(1, 1, 1))
		_fill_ellipse(x + 44, y - 12, 40, 18, 0.0, Color(1, 1, 1))

func _draw_buildings(base: Transform2D, camx: float) -> void:
	draw_set_transform_matrix(base)
	var par := 0.55
	var seg := 310.0
	var start := floori((camx * par - 200.0) / seg)
	for i in range(start, start + 7):
		var r1 := _bseed(i)
		var r2 := _bseed(i + 7777)
		var r3 := _bseed(i + 31313)
		var p = _palette[int(r1 * _palette.size())]
		var h := 190.0 + r2 * 260.0
		var w := 170.0 + r3 * 120.0
		var x := i * seg - camx * par
		var b := GREEN_TOP
		draw_rect(Rect2(x, b - h, w, h), p.body, true)
		var wc: Color = p.win
		match String(p.style):
			"band":
				var y := b - h + 26.0
				while y < b - 24.0:
					draw_rect(Rect2(x + 18, y, w - 36, 24), wc, true)
					y += 52.0
			"stripe":
				var y := b - h + 22.0
				while y < b - 18.0:
					draw_rect(Rect2(x, y, w, 16), wc, true)
					y += 44.0
			_:
				var y := b - h + 24.0
				while y < b - 30.0:
					var wx := x + 20.0
					while wx < x + w - 40.0:
						draw_rect(Rect2(wx, y, 30, 34), wc, true)
						wx += 56.0
					y += 58.0

func _picto_runner(base: Transform2D, x: float, y: float, s: float) -> void:
	var m := base.translated_local(Vector2(x, y)).scaled_local(Vector2(s, s))
	draw_set_transform_matrix(m)
	var c := Color("111111")
	draw_circle(Vector2(6, -14), 3.4, c)
	draw_line(Vector2(4, -10), Vector2(-2, 2), c, 3)
	draw_line(Vector2(-2, 2), Vector2(-8, 10), c, 3)
	draw_line(Vector2(-2, 2), Vector2(6, 8), c, 3)
	draw_line(Vector2(4, -8), Vector2(12, -2), c, 3)
	draw_line(Vector2(4, -8), Vector2(-6, -4), c, 3)

func _picto_bike(base: Transform2D, x: float, y: float, s: float) -> void:
	var m := base.translated_local(Vector2(x, y)).scaled_local(Vector2(s, s))
	draw_set_transform_matrix(m)
	var c := Color("111111")
	draw_arc(Vector2(-10, 6), 7, 0, TAU, 20, c, 2.6)
	draw_arc(Vector2(10, 6), 7, 0, TAU, 20, c, 2.6)
	draw_polyline(PackedVector2Array([
		Vector2(-10, 6), Vector2(-2, -4), Vector2(8, -4),
		Vector2(10, 6), Vector2(-2, 6), Vector2(-2, -4)]), c, 2.6)

func _draw_ground(base: Transform2D, camx: float) -> void:
	draw_set_transform_matrix(base)
	draw_rect(Rect2(0, GREEN_TOP, DW, ROAD_TOP - GREEN_TOP), Color("3cb44a"), true)
	draw_rect(Rect2(0, ROAD_TOP, DW, DH - ROAD_TOP), Color("c2611c"), true)
	var gap := 460.0
	var start := floori((camx - 100.0) / gap)
	for i in range(start, start + 5):
		_picto_runner(base, i * gap - camx + 120.0, GREEN_TOP + 22.0, 1.15)
		_picto_bike(base, i * gap - camx + 320.0, DH - 46.0, 1.5)
		if _bseed(i + 909) < 0.4:
			draw_set_transform_matrix(base)
			var sx := i * gap - camx + 200.0
			_fill_poly(PackedVector2Array([
				Vector2(sx, ROAD_TOP), Vector2(sx + 130, ROAD_TOP),
				Vector2(sx + 170, DH), Vector2(sx + 40, DH)]), Color("282828", 0.85))

func _draw_box(base: Transform2D, b, camx: float) -> void:
	var x := float(b.x) - camx
	var y: float = GROUND_Y - 6.0
	if x < -100.0 or x > DW + 100.0:
		return
	var m := base.translated_local(Vector2(x, y))
	draw_set_transform_matrix(m)
	var a := 0.35 if bool(b.hit) else 1.0
	var w := 64.0
	var h := 52.0
	var is_wet := String(b.type) == "wet"
	var body := Color("8f8f8f") if is_wet else Color("d9a94e")
	var lid := Color("a8a8a8") if is_wet else Color("e8c177")
	var edge := Color("7a5a1e")
	body.a = a
	lid.a = a
	edge.a = a
	draw_rect(Rect2(-w / 2, -h, w, h), body, true)
	draw_rect(Rect2(-w / 2, -h, w, h), edge, false, 2)
	var lid_poly := PackedVector2Array([
		Vector2(-w / 2, -h), Vector2(-w / 2 + 12, -h - 14),
		Vector2(w / 2 + 12, -h - 14), Vector2(w / 2, -h)])
	_fill_poly(lid_poly, lid)
	_stroke_closed(lid_poly, edge, 2)
	if String(b.type) == "rainbow":
		for i in range(6):
			var rc: Color = _rain[i]
			rc.a = a
			draw_rect(Rect2(-w / 2 + 6, -h + 8 + i * 6, w - 12, 5), rc, true)
	else:
		var cc := Color("666666") if is_wet else Color("cc3333")
		cc.a = a
		draw_line(Vector2(-16, -h - 8), Vector2(16, -h - 8), cc, 3)

func _draw_stickman(base: Transform2D, x: float, y: float, spin: float, flail: float, ghost: bool) -> void:
	var m := base.translated_local(Vector2(x, y - 34.0)).rotated_local(spin)
	draw_set_transform_matrix(m)
	var stroke := Color(0.47, 0.47, 0.47, 0.5) if ghost else Color("222222")
	var fill := Color(1, 1, 1, 0.7) if ghost else Color(1, 1, 1)
	var f0 := sin(flail * 10.0 + 0.0 * 1.9) * 0.9
	var f1 := sin(flail * 10.0 + 1.0 * 1.9) * 0.9
	var f2 := sin(flail * 10.0 + 2.0 * 1.9) * 0.9
	var f3 := sin(flail * 10.0 + 3.0 * 1.9) * 0.9
	draw_line(Vector2(0, -6), Vector2(16 * cos(f0), 10 + 8 * sin(f0)), stroke, 2.5)
	draw_line(Vector2(0, -6), Vector2(-16 * cos(f1), 10 + 8 * sin(f1)), stroke, 2.5)
	draw_line(Vector2(0, 16), Vector2(14 * cos(f2), 34), stroke, 2.5)
	draw_line(Vector2(0, 16), Vector2(-14 * cos(f3), 34), stroke, 2.5)
	_fill_ellipse(0, 4, 13, 17, 0.0, fill)
	_stroke_ellipse(0, 4, 13, 17, 0.0, stroke, 2.5)
	draw_circle(Vector2(0, -22), 15, fill)
	draw_arc(Vector2(0, -22), 15, 0, TAU, 28, stroke, 2.5)
	draw_circle(Vector2(4, -24), 2.2, Color("111111"))
	draw_circle(Vector2(10, -23), 2.2, Color("111111"))

func _draw_bike_rider(base: Transform2D, x: float, y: float) -> void:
	var m := base.translated_local(Vector2(x, y))
	draw_set_transform_matrix(m)
	var stroke := Color("222222")
	var fill := Color(1, 1, 1)
	draw_arc(Vector2(-22, -14), 15, 0, TAU, 26, stroke, 3)
	draw_arc(Vector2(22, -14), 15, 0, TAU, 26, stroke, 3)
	draw_polyline(PackedVector2Array([
		Vector2(-22, -14), Vector2(-4, -34), Vector2(16, -34),
		Vector2(22, -14), Vector2(-4, -14), Vector2(-4, -34)]), stroke, 3)
	_fill_ellipse(2, -46, 10, 13, 0.3, fill)
	_stroke_ellipse(2, -46, 10, 13, 0.3, stroke, 3)
	draw_circle(Vector2(8, -64), 11, fill)
	draw_arc(Vector2(8, -64), 11, 0, TAU, 24, stroke, 3)
	draw_circle(Vector2(12, -66), 1.8, Color("111111"))
	draw_circle(Vector2(16, -65), 1.8, Color("111111"))

func _draw_rainbow_trail(base: Transform2D, g, camx: float) -> void:
	if float(g.rainbow) <= 0.0:
		return
	draw_set_transform_matrix(base)
	var a: float = minf(1.0, float(g.rainbow) * 1.6)
	for i in range(6):
		var c: Color = _rain[i]
		c.a = a * 0.85
		draw_rect(Rect2(float(g.px) - camx - 150.0, float(g.py) - 64.0 + i * 8, 120, 7), c, true)

func _draw_crash_fx(base: Transform2D, g, camx: float) -> void:
	if g.phase != "crash" or float(g.bike_x) < float(g.px) - 60.0:
		return
	var x := float(g.px) - camx
	var y: float = GROUND_Y - 50.0
	# starburst
	draw_set_transform_matrix(base.translated_local(Vector2(x, y)))
	var star := PackedVector2Array()
	for i in range(12):
		var a := i / 12.0 * TAU
		var rr := 36.0 if (i % 2) == 1 else 78.0
		star.append(Vector2(cos(a) * rr, sin(a) * rr))
	_fill_poly(star, Color("fbe13b"))
	_stroke_closed(star, Color("caa50a"), 3)
	# CRASH!!! wordmark
	draw_set_transform_matrix(base.translated_local(Vector2(x, y - 120.0)).rotated_local(-0.12))
	_txt(0, 0, "CRASH!!!", 56, Color("d8262b"), HORIZONTAL_ALIGNMENT_CENTER, false, 5.0, Color("fbe13b"))
	# ZuBAAAAAN!
	draw_set_transform_matrix(base.translated_local(Vector2(x - 40.0, y - 56.0)).rotated_local(-0.06))
	_txt(0, 0, "ZuBAAAAAN!", 34, Color("111111"), HORIZONTAL_ALIGNMENT_CENTER, true)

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
		_txt(float(p.x) - camx, float(p.y) - 40.0 * float(p.t), String(p.text), size, col, HORIZONTAL_ALIGNMENT_CENTER, true)

# ── HUD ──
func _draw_records(g) -> void:
	draw_set_transform_matrix(_fit)
	var c := Color("111111")
	_txt(980, 44, "BEST RECORD:", 24, c, HORIZONTAL_ALIGNMENT_RIGHT, true)
	_txt(980, 76, "RECORD:", 24, c, HORIZONTAL_ALIGNMENT_RIGHT, true)
	_txt(1180, 44, "%.2fm" % best_ever, 24, c, HORIZONTAL_ALIGNMENT_RIGHT, true)
	_txt(1180, 76, "%.2fm" % float(g.dist), 24, c, HORIZONTAL_ALIGNMENT_RIGHT, true)

func _draw_aerial(g) -> void:
	draw_set_transform_matrix(_fit)
	_txt(28, 52, "AERIAL", 26, Color("8a8a8a"), HORIZONTAL_ALIGNMENT_LEFT, true)
	draw_polyline(PackedVector2Array([
		Vector2(30, 74), Vector2(48, 86), Vector2(66, 74), Vector2(84, 90)]), Color("dd2222"), 6)
	var red := Color("dd2222")
	for i in range(int(g.smash)):
		_txt(100 + i * 20, 92, "†", 22, red, HORIZONTAL_ALIGNMENT_LEFT, true)
	draw_polyline(PackedVector2Array([
		Vector2(30, 112), Vector2(48, 100), Vector2(66, 112), Vector2(84, 98)]), Color("2233cc"), 6)
	_txt(100, 118, "† %d%%" % ceili(float(g.boost)), 22, Color("2233cc"), HORIZONTAL_ALIGNMENT_LEFT, true)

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
	_txt(60, 52, "Press!!", 30, Color("ee1111"), HORIZONTAL_ALIGNMENT_CENTER, true)
	if g.phase == "power":
		_txt(60, 92, "%dkm/h" % roundi(30.0 + float(g.gauge) * 270.0), 30, Color("ee1111"), HORIZONTAL_ALIGNMENT_CENTER, true)

func _draw_target(g, t: float) -> void:
	draw_set_transform_matrix(_fit)
	var x := float(g.px)
	var y: float = GROUND_Y - 190.0 + sin(t * 4.0) * 10.0
	_txt(x, y - 30.0, "TARGET", 40, Color("111111"), HORIZONTAL_ALIGNMENT_CENTER, true)
	_fill_poly(PackedVector2Array([
		Vector2(x - 34, y), Vector2(x + 34, y), Vector2(x + 34, y + 26),
		Vector2(x + 58, y + 26), Vector2(x, y + 66),
		Vector2(x - 58, y + 26), Vector2(x - 34, y + 26)]), Color("e8321e"))

func _draw_stop_banner(g) -> void:
	if float(g.stopped_t) > 0.9:
		return
	draw_set_transform_matrix(_fit.translated_local(Vector2(DW / 2, 300)).rotated_local(-0.05))
	_txt(0, 0, "STOP!!", 96, Color("e9319a"), HORIZONTAL_ALIGNMENT_CENTER, false, 7.0, Color(1, 1, 1))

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
	_txt(x + 70, y + 150, "BEST RECORD:", 30, red, HORIZONTAL_ALIGNMENT_LEFT, true)
	_txt(x + 70, y + 200, "CURRENT:", 30, red, HORIZONTAL_ALIGNMENT_LEFT, true)
	_txt(x + w - 90, y + 150, "%.2fm" % best_ever, 30, red, HORIZONTAL_ALIGNMENT_RIGHT, true)
	_txt(x + w - 90, y + 200, "%.2fm" % float(g.result["dist"]), 30, red, HORIZONTAL_ALIGNMENT_RIGHT, true)
	if g.new_best:
		draw_set_transform_matrix(_fit.translated_local(Vector2(x + w - 150, y + 92)).rotated_local(-0.35))
		_txt(0, 0, "High Score!!!", 30, Color("e8321e"), HORIZONTAL_ALIGNMENT_CENTER, true)
	_button(_fit, x + 150, y + 260, 200, 62, "재시작", Color("2fa84f"), "retry")
	_button(_fit, x + w - 350, y + 260, 200, 62, "시작 화면", Color("d9822b"), "title")

func _button(base: Transform2D, x: float, y: float, w: float, h: float, label: String, color: Color, id: String) -> void:
	draw_set_transform_matrix(base)
	draw_rect(Rect2(x, y, w, h), color, true)
	draw_rect(Rect2(x, y, w, h), Color("222222"), false, 2.5)
	_txt(x + w / 2, y + h / 2 + 10, label, 26, Color(1, 1, 1), HORIZONTAL_ALIGNMENT_CENTER, true)
	_btns.append({"x": x, "y": y, "w": w, "h": h, "id": id})

# ── title / howto ──
func _draw_title(t: float) -> void:
	_draw_clouds(_fit, t * 40.0)
	_draw_buildings(_fit, t * 40.0)
	_draw_ground(_fit, t * 40.0)
	_draw_stickman(_fit, 240, GROUND_Y, 0.0, t * 0.7, false)
	_draw_bike_rider(_fit, 120, GROUND_Y)
	# bobbing "KIT CRASH!" wordmark
	var wbase := _fit.translated_local(Vector2(DW / 2 - 40.0, 200.0))
	draw_set_transform_matrix(wbase)
	var word := "KIT CRASH!"
	for i in range(word.length()):
		var ch := word.substr(i, 1)
		var wx := (i - word.length() / 2.0 + 0.5) * 66.0
		var wy := sin(t * 2.0 + i) * 8.0
		var fill := Color("d8262b") if ch == "!" else Color("2c4c86")
		_txt(wx, wy, ch, 110, fill, HORIZONTAL_ALIGNMENT_CENTER, false, 8.0, Color(1, 1, 1))
	draw_set_transform_matrix(_fit)
	_txt(DW / 2 - 40.0, 268, "믿을만한 자전거 🔁", 26, Color("444444"), HORIZONTAL_ALIGNMENT_CENTER, true)
	_button(_fit, 980, 320, 240, 66, "게임 시작", Color("4a4a4a"), "start")
	_button(_fit, 980, 404, 240, 66, "게임 방법", Color("2c4c86"), "howto")
	draw_set_transform_matrix(_fit)
	draw_rect(Rect2(0, DH - 44, DW, 44), Color("233a63"), true)
	_txt(24, DH - 14, "팀: 그래픽 없는 3인방 × GGHF — KIT RUSH 스타일 · 나나카 크래시 문법", 20, Color(1, 1, 1), HORIZONTAL_ALIGNMENT_LEFT, true)
	_draw_close_x()

func _draw_howto() -> void:
	draw_set_transform_matrix(_fit)
	draw_rect(Rect2(0, 0, DW, DH), Color(0, 0, 0, 0.35), true)
	var w := 860.0
	var h := 470.0
	var x := (DW - w) / 2.0
	var y := 110.0
	draw_rect(Rect2(x, y, w, h), Color("fbf6e8"), true)
	draw_rect(Rect2(x, y, w, h), Color("b8342e"), false, 4)
	_txt(DW / 2, y + 62, "게임 방법", 36, Color("111111"), HORIZONTAL_ALIGNMENT_CENTER, true)
	var lines := [
		"1. 클릭 ① — 발사 각도를 멈춘다 (게이지 바늘)",
		"2. 클릭 ② — 발사 파워를 멈춘다 (km/h)",
		"3. 자전거가 들이받는다. 날아가라.",
		"4. 공중 짧은 클릭 = 급강하 † ×3 (바운스 강화)",
		"5. 공중 길게 누르기 = 부스트 (파란 게이지 소모)",
		"6. 상자: 노랑=개봉 점프 / 무지개=가속 / 회색=아 잠깐만…",
		"",
		"M = 효과음 끄기 · 최고 기록은 세션 동안만 저장",
	]
	for i in range(lines.size()):
		_txt(x + 64, y + 120 + i * 40, String(lines[i]), 25, Color("111111"), HORIZONTAL_ALIGNMENT_LEFT, false)
	_button(_fit, DW / 2 - 100, y + h - 76, 200, 56, "닫기", Color("4a4a4a"), "closeHowto")
