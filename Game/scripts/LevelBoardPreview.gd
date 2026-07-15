class_name LevelBoardPreview
extends Control

var level: Dictionary = {}

const C_GRASS_A := Color(0.42, 0.66, 0.28)
const C_GRASS_B := Color(0.36, 0.58, 0.24)
const C_RIVER_A := Color(0.18, 0.49, 0.76)
const C_RIVER_B := Color(0.14, 0.40, 0.66)
const C_PATH_A := Color(0.64, 0.48, 0.30)
const C_PATH_B := Color(0.56, 0.41, 0.26)
const C_PLANK := Color(0.58, 0.39, 0.20)
const C_BROKEN := Color(0.55, 0.27, 0.22)
const C_START := Color(0.92, 0.78, 0.38)
const C_GOAL := Color(0.32, 0.78, 1.0)

func set_level(lv: Dictionary) -> void:
	level = lv.duplicate(true)
	queue_redraw()

func _draw() -> void:
	var broken: Array = level.get("broken_bridges", [])
	var cell := minf(size.x / float(GridUtil.COLS), size.y / float(GridUtil.ROWS))
	if cell <= 0.0:
		return
	var origin := Vector2((size.x - cell * GridUtil.COLS) * 0.5, (size.y - cell * GridUtil.ROWS) * 0.5)
	for z in range(GridUtil.ROWS):
		var y := origin.y + float(GridUtil.ROWS - 1 - z) * cell
		var lane := LaneConfig.lane_type(z)
		for x in range(GridUtil.COLS):
			var p := origin + Vector2(float(x) * cell, y - origin.y)
			var fill := C_GRASS_A if ((x + z) % 2 == 0) else C_GRASS_B
			if lane == LaneConfig.LaneType.RIVER:
				if LaneConfig.is_bridge_col(x) and not broken.has(z):
					fill = C_PLANK
				else:
					fill = C_RIVER_A if ((x + z) % 2 == 0) else C_RIVER_B
			elif lane == LaneConfig.LaneType.PATH:
				fill = C_PATH_A if ((x + z) % 2 == 0) else C_PATH_B
			draw_rect(Rect2(p, Vector2(cell + 0.5, cell + 0.5)), fill)
			if lane == LaneConfig.LaneType.RIVER and LaneConfig.is_bridge_col(x) and broken.has(z):
				var plank := Rect2(p + Vector2(cell * 0.18, cell * 0.42), Vector2(cell * 0.64, cell * 0.18))
				draw_rect(plank, C_BROKEN)
	# 출발 마차 / 포탈 표시.
	var center := LaneConfig.bridge_center()
	var start_pos := origin + Vector2((float(center) - 0.65) * cell, float(GridUtil.ROWS - 1) * cell + cell * 0.12)
	draw_rect(Rect2(start_pos, Vector2(cell * 1.8, cell * 0.72)), C_START)
	var goal_pos := origin + Vector2((float(center) - 1.0) * cell, cell * 0.08)
	draw_rect(Rect2(goal_pos, Vector2(cell * 3.0, cell * 0.84)), C_GOAL)
	# 그리드 라인.
	var grid_col := Color(0, 0, 0, 0.15)
	for x in range(GridUtil.COLS + 1):
		var gx := origin.x + float(x) * cell
		draw_line(Vector2(gx, origin.y), Vector2(gx, origin.y + cell * GridUtil.ROWS), grid_col, 1.0)
	for z in range(GridUtil.ROWS + 1):
		var gy := origin.y + float(z) * cell
		draw_line(Vector2(origin.x, gy), Vector2(origin.x + cell * GridUtil.COLS, gy), grid_col, 1.0)
