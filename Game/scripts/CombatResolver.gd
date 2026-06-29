class_name CombatResolver

const HIT_DISTANCE := 0.6

static func resolve(enemies: Array, player: Player, grail: Grail, enemy_killed: Callable, grail_damaged: Callable) -> void:
	if player == null or grail == null:
		return
	for i in range(enemies.size() - 1, -1, -1):
		var e: Enemy = enemies[i]
		if not is_instance_valid(e):
			enemies.remove_at(i)
			continue

		if e.stun <= 0.0 and e.position.distance_to(player.position) < HIT_DISTANCE:
			var sep := e.position - player.position
			if e.take_hit():
				var pos := e.global_position
				e.queue_free()
				enemies.remove_at(i)
				player.knockback(-sep)
				enemy_killed.call(pos)
				continue
			e.knockback(sep)
			player.knockback(-sep)
			continue

		if e.position.distance_to(grail.position) < HIT_DISTANCE:
			if grail.take_damage():
				var pos := e.global_position
				e.queue_free()
				enemies.remove_at(i)
				grail_damaged.call()
				enemy_killed.call(pos)
			else:
				e.knockback(e.position - grail.position)
