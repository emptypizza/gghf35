class_name WaterResolver

const BOARD_EDGE_PAD := 0.6

# Owns the swim hop-lock lifecycle: latched ONLY on a voluntary hop toward an
# open drown cell (mid-air, so chained hops can't cross rivers for free), and
# released on any safe logical cell or when a log catches the player. Forced
# entries (knockback into water, log carried past the board edge) drain HP via
# the drowned callback but never latch, keeping the self-rescue hop available.
static func update(player: Player, logs: Array, delta: float, drowned: Callable) -> void:
	if player == null:
		return
	var pcx := player.cx
	var pcz := player.cz
	if not LaneConfig.is_drown_cell(pcx, pcz):
		player.set_swimming(false)  # safe cell (incl. the rescue flight): release the swim hop-lock.
		return
	if player.is_hopping():
		# Mid-hop toward an open drown cell: latch the swim hop-lock IMMEDIATELY
		# (try_hop refuses while swimming -> chain-hop cheese dies here), but do
		# NOT fire the drowned callback in the air — no HP drain, splash FX/SFX or
		# camera shake before touchdown. The standing evaluation below decides at
		# touchdown: log present -> carried (lock released), open water -> the
		# normal drown flow starts. A hop landing on a log stays exempt, and only
		# voluntary hops latch (knockback/splash_reset flights never lock).
		if player.is_voluntary_hop() and log_at(logs, GridUtil.cell_to_world(pcx, pcz, 0.0).x, pcz) == null:
			player.set_swimming(true)
		return
	var carrier := log_at(logs, player.position.x, pcz)
	if carrier != null:
		player.set_swimming(false)  # the log caught the player: riding is safe, hops stay available.
		player.ride(carrier.drift_dx(delta))
		if player.position.x < -BOARD_EDGE_PAD or player.position.x > float(GridUtil.COLS - 1) + BOARD_EDGE_PAD:
			drowned.call(pcz, delta)  # carried past the board edge: drain only, no swim latch.
	else:
		drowned.call(pcz, delta)

static func log_at(logs: Array, world_x: float, cz: int) -> Log:
	for log in logs:
		if is_instance_valid(log) and log.cz == cz and log.covers_x(world_x):
			return log
	return null
