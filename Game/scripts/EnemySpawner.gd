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
		# 물 레인(강)은 거부하고 재추첨한다. 지상 적이 강에 스폰되면 도하 금지 가드(LaneConfig.ground_step)는
		# 육지 출발일 때만 적용돼 물을 그냥 걸어서 통과한다 → "지상 적은 강을 못 건넌다" 계약 위반.
		# 비행 적(bat)은 셀 선택 뒤 Enemy.init에서 정해지므로 여기선 종을 모른다 → 물 거부가 전 스폰에 적용된다
		# (비행 적이 강 위에 스폰될 기회를 약간 잃지만, 강 위 직진은 이동 중에 그대로 유지되므로 손실은 경미).
		if manhattan >= GameConfig.ENEMY_MIN_SPAWN_DISTANCE and not LaneConfig.is_water(cz):
			return cell
	return fallback_spawn_cell(grail_cell)

static func fallback_spawn_cell(grail_cell: Vector2i) -> Vector2i:
	var gz := grail_cell.y
	var zdir := 1 if gz <= GridUtil.ROWS - 1 - GameConfig.ENEMY_MIN_SPAWN_DISTANCE else -1
	var fcz := GridUtil.clamp_row(gz + zdir * GameConfig.ENEMY_MIN_SPAWN_DISTANCE)
	# 물 레인(강)이면 zdir 방향으로 첫 비-물 행까지 밀어낸다(지상 적이 강에 스폰되지 않도록).
	# 강은 소수 행뿐이라 항상 비-물 행이 존재 → 계약(언제나 유효 셀 반환)을 유지한다.
	fcz = _nonwater_row(fcz, zdir)
	var fcx := grail_cell.x
	var deficit := GameConfig.ENEMY_MIN_SPAWN_DISTANCE - absi(fcz - gz)
	if deficit > 0:
		var xdir := 1 if grail_cell.x <= (GridUtil.COLS - 1) / 2 else -1
		fcx = GridUtil.clamp_col(grail_cell.x + xdir * deficit)
	return Vector2i(fcx, fcz)

# start_z에서 zdir 방향으로 첫 비-물(강 아님) 행을 찾는다. 보드 끝에 닿으면 반대 방향으로 스캔.
# 강은 소수 행(LaneConfig.RIVER_BANDS)뿐이라 반드시 비-물 행이 존재 → 언제나 유효 행을 반환한다.
static func _nonwater_row(start_z: int, zdir: int) -> int:
	if not LaneConfig.is_water(start_z):
		return start_z
	var z := start_z + zdir
	while z >= 0 and z < GridUtil.ROWS:
		if not LaneConfig.is_water(z):
			return z
		z += zdir
	z = start_z - zdir  # zdir 방향이 전부 물/경계였다면 반대 방향으로.
	while z >= 0 and z < GridUtil.ROWS:
		if not LaneConfig.is_water(z):
			return z
		z -= zdir
	return GridUtil.clamp_row(start_z)  # 도달 불가(안전 폴백).
