class_name HudGestureInput
extends RefCounted

signal direction_resolved(dir: Vector2i, glyph: String)

var _swipe_active := false
var _swipe_moved := false
var _swipe_start := Vector2.ZERO

func handle_event(event: InputEvent, paused: bool) -> void:
	if paused:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_swipe_active = true
			_swipe_moved = false
			_swipe_start = event.position
		elif _swipe_active:
			_swipe_active = false
			if not _swipe_moved:
				var resolved := resolve_delta(event.position - _swipe_start)
				direction_resolved.emit(resolved["dir"], resolved["glyph"])
	elif event is InputEventScreenDrag and _swipe_active:
		var drag := event as InputEventScreenDrag
		var d := drag.position - _swipe_start
		if d.length() >= GameConfig.HUD_DRAG_STEP:
			var resolved := resolve_delta(d)
			direction_resolved.emit(resolved["dir"], resolved["glyph"])
			_swipe_start = drag.position
			_swipe_moved = true

static func resolve_delta(delta: Vector2) -> Dictionary:
	if delta.length() < GameConfig.HUD_SWIPE_MIN:
		return {"dir": Vector2i(0, 1), "glyph": "↑"}
	if absf(delta.x) > absf(delta.y):
		return {"dir": Vector2i(-1, 0), "glyph": "←"} if delta.x > 0.0 else {"dir": Vector2i(1, 0), "glyph": "→"}
	return {"dir": Vector2i(0, 1), "glyph": "↑"} if delta.y < 0.0 else {"dir": Vector2i(0, -1), "glyph": "↓"}
