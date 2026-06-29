class_name EnemySpawner
extends RefCounted

var max_enemies := GameConfig.DEFAULT_MAX_ENEMIES
var spawn_interval := GameConfig.DEFAULT_SPAWN_INTERVAL
var strong_chance := GameConfig.DEFAULT_STRONG_CHANCE
var enemy_speed_mul := GameConfig.DEFAULT_ENEMY_SPEED_MUL
var _timer := 0.0

func configure(stage_cfg: Dictionary) -> void:
	spawn_interval = float(stage_cfg.get("spawn_interval", spawn_interval))
	max_enemies = int(stage_cfg.get("max_enemies", max_enemies))
	strong_chance = float(stage_cfg.get("strong_chance", strong_chance))
	enemy_speed_mul = float(stage_cfg.get("enemy_speed_mul", enemy_speed_mul))

func reset() -> void:
	_timer = 0.0

func tick(delta: float, parent: Node, grail: Grail, active_count: int) -> Enemy:
	if grail == null or active_count >= max_enemies:
		return null
	_timer += delta
	if _timer < spawn_interval:
		return null
	_timer = 0.0
	return spawn(parent, grail)

func spawn(parent: Node, grail: Grail) -> Enemy:
	var enemy := Enemy.new()
	var hp: int = randi_range(2, 3) if randf() < strong_chance else 1
	enemy.init(grail, choose_spawn_cell(Vector2i(grail.cx, grail.get_cz())), hp)
	enemy.speed_mul = enemy_speed_mul
	parent.add_child(enemy)
	return enemy

static func choose_spawn_cell(grail_cell: Vector2i) -> Vector2i:
	var cell := grail_cell
	for guard in GameConfig.ENEMY_SPAWN_ATTEMPTS:
		var ang := randf() * TAU
		var dist := GameConfig.ENEMY_MIN_SPAWN_DISTANCE + randf() * GameConfig.ENEMY_SPAWN_DISTANCE_BAND
		var cx := GridUtil.clamp_col(grail_cell.x + roundi(cos(ang) * dist))
		var cz := GridUtil.clamp_row(grail_cell.y + roundi(sin(ang) * dist))
		cell = Vector2i(cx, cz)
		var manhattan := absi(cx - grail_cell.x) + absi(cz - grail_cell.y)
		if manhattan >= GameConfig.ENEMY_MIN_SPAWN_DISTANCE:
			return cell
	return fallback_spawn_cell(grail_cell)

static func fallback_spawn_cell(grail_cell: Vector2i) -> Vector2i:
	var gz := grail_cell.y
	var zdir := 1 if gz <= GridUtil.ROWS - 1 - GameConfig.ENEMY_MIN_SPAWN_DISTANCE else -1
	var fcz := GridUtil.clamp_row(gz + zdir * GameConfig.ENEMY_MIN_SPAWN_DISTANCE)
	var fcx := grail_cell.x
	var deficit := GameConfig.ENEMY_MIN_SPAWN_DISTANCE - absi(fcz - gz)
	if deficit > 0:
		var xdir := 1 if grail_cell.x <= (GridUtil.COLS - 1) / 2 else -1
		fcx = GridUtil.clamp_col(grail_cell.x + xdir * deficit)
	return Vector2i(fcx, fcz)
