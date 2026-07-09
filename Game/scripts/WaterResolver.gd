class_name WaterResolver

const BOARD_EDGE_PAD := 0.6

static func update(player: Player, logs: Array, delta: float, drowned: Callable) -> void:
	if player == null:
		return
	var pcx := player.cx
	var pcz := player.cz
	if not LaneConfig.is_drown_cell(pcx, pcz):
		return
	if player.is_hopping():
		# Mid-hop into open water still counts as drowning: the logical cell is the
		# hop destination, so chained hops can no longer reset the drown timer and
		# walk across rivers/broken bridges for free. A hop landing on a log is
		# exempt (the log catches the player on touchdown).
		if log_at(logs, GridUtil.cell_to_world(pcx, pcz, 0.0).x, pcz) == null:
			drowned.call(pcz, delta)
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
