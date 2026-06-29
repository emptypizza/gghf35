class_name WaterResolver

const BOARD_EDGE_PAD := 0.6

static func update(player: Player, logs: Array, delta: float, drowned: Callable) -> void:
	if player == null or player.is_hopping():
		return
	var pcx := player.cx
	var pcz := player.cz
	if not LaneConfig.is_drown_cell(pcx, pcz):
		return
	var carrier := log_at(logs, player.position.x, pcz)
	if carrier != null:
		player.ride(carrier.drift_dx(delta))
		if player.position.x < -BOARD_EDGE_PAD or player.position.x > float(GridUtil.COLS - 1) + BOARD_EDGE_PAD:
			drowned.call(pcz, delta)
	else:
		drowned.call(pcz, delta)

static func log_at(logs: Array, world_x: float, cz: int) -> Log:
	for log in logs:
		if is_instance_valid(log) and log.cz == cz and log.covers_x(world_x):
			return log
	return null

static func safe_row_below(cz: int) -> int:
	for z in range(cz - 1, -1, -1):
		if not LaneConfig.is_water(z):
			return z
	return 0
