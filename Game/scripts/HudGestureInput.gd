class_name HudGestureInput
extends RefCounted

signal direction_resolved(dir: Vector2i, glyph: String, tap: bool)

# -1 means no finger is currently latched. On desktop, emulate_touch_from_mouse
# (project.godot) converts the mouse to screen touch/drag events with index 0,
# so this index-latching path also covers mouse input.
const NO_TOUCH := -1

var _swipe_active := false
var _swipe_moved := false
var _swipe_start := Vector2.ZERO
var _swipe_index := NO_TOUCH

func handle_event(event: InputEvent, paused: bool) -> void:
	if paused:
		# A gesture must not span a pause: clear any latch so the release we
		# drop here can't leave a stuck finger that swallows the next touch.
		_swipe_active = false
		_swipe_index = NO_TOUCH
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			# Latch the first finger down; ignore any additional fingers so a
			# second touch cannot hijack the in-progress swipe's start point.
			if _swipe_active:
				return
			_swipe_active = true
			_swipe_moved = false
			_swipe_start = touch.position
			_swipe_index = touch.index
		elif _swipe_active and touch.index == _swipe_index:
			# Only the latched finger's release completes the gesture; a
			# different finger lifting is ignored (and the latch is cleared here).
			_swipe_active = false
			_swipe_index = NO_TOUCH
			if not _swipe_moved:
				var resolved := resolve_delta(touch.position - _swipe_start)
				direction_resolved.emit(resolved["dir"], resolved["glyph"], resolved["tap"])
	elif event is InputEventScreenDrag and _swipe_active:
		var drag := event as InputEventScreenDrag
		if drag.index != _swipe_index:
			return
		var d := drag.position - _swipe_start
		if d.length() >= GameConfig.HUD_DRAG_STEP:
			var resolved := resolve_delta(d)
			direction_resolved.emit(resolved["dir"], resolved["glyph"], resolved["tap"])
			_swipe_start = drag.position
			_swipe_moved = true

# "tap" distinguishes a stationary tap (below HUD_SWIPE_MIN) from a directional swipe/drag.
# Semi-auto move needs this: a swipe steers the cruise, while a tap either starts a forward
# cruise (at rest) or brakes it (while cruising) — see the GameManager hop_requested wiring.
static func resolve_delta(delta: Vector2) -> Dictionary:
	if delta.length() < GameConfig.HUD_SWIPE_MIN:
		return {"dir": Vector2i(0, 1), "glyph": "↑", "tap": true}
	if absf(delta.x) > absf(delta.y):
		return {"dir": Vector2i(-1, 0), "glyph": "←", "tap": false} if delta.x > 0.0 else {"dir": Vector2i(1, 0), "glyph": "→", "tap": false}
	return {"dir": Vector2i(0, 1), "glyph": "↑", "tap": false} if delta.y < 0.0 else {"dir": Vector2i(0, -1), "glyph": "↓", "tap": false}
