class_name CombatResolver

const HIT_DISTANCE := 0.6

static func resolve(enemies: Array, player: Player, grail: Grail, enemy_killed: Callable, grail_damaged: Callable) -> void:
	if player == null or grail == null:
		return
	for i in range(enemies.size() - 1, -1, -1):
		# Stop resolving once the grail is dead: a lethal hit already ran the whole
		# lose path synchronously (died -> _on_lose -> commit), so no post-defeat
		# SFX/coins/knockbacks/second `died` may fire — for the grail branch AND
		# the player branch alike.
		if grail.hp <= 0.0:
			return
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

		if e.stun <= 0.0 and e.position.distance_to(grail.position) < HIT_DISTANCE:
			if grail.is_invincible():
				e.knockback(e.position - grail.position)
				continue
			# Fire the hit/kill feedback BEFORE the damage: a lethal take_damage()
			# synchronously runs the whole lose path (SaveManager commit), which
			# must already include this kill's coin, and the hit SFX must not
			# play after the defeat jingle.
			var pos := e.global_position
			e.queue_free()
			enemies.remove_at(i)
			grail_damaged.call()
			enemy_killed.call(pos)
			grail.take_damage()
			if grail.hp <= 0.0:
				return  # lethal hit: the lose path ran synchronously inside take_damage().

# 호위(성배마차 수행원) NPC ↔ 적 충돌. 닿으면 서로 1씩 피해를 준다:
#   적 = take_hit()(1뎀, 죽으면 enemy_killed로 코인/FX), 호위 = meta "hp" -1.
# 호위 HP=0이면 escort_hit(index, 0)으로 GM에 전사 위임(연출·HUD·소환해제는 GM 처리).
# 적은 넉백+기절(0.5s)로 같은 프레임 연타를 막는다(수행원 기본 HP 3 → 3번 부딪히면 사망).
static func resolve_escorts(enemies: Array, escorts: Dictionary, enemy_killed: Callable, escort_hit: Callable) -> void:
	if escorts.is_empty():
		return
	for index in escorts.keys():
		var esc = escorts.get(index)
		if not is_instance_valid(esc):
			continue
		var esc_pos: Vector3 = esc.global_position
		for i in range(enemies.size() - 1, -1, -1):
			var e: Enemy = enemies[i]
			if not is_instance_valid(e):
				enemies.remove_at(i)
				continue
			if e.stun > 0.0:
				continue
			# 적 위치는 .position(적은 GameManager(원점) 자식이라 world와 동일, resolve()와 동일 관례).
			# 호위는 grail 자식이라 esc_pos는 반드시 global_position을 써야 한다.
			if e.position.distance_to(esc_pos) >= HIT_DISTANCE:
				continue
			# 적에게 1 피해(잡몹은 즉사, 강한 적은 넉백).
			if e.take_hit():
				var pos := e.position
				e.queue_free()
				enemies.remove_at(i)
				enemy_killed.call(pos)
			else:
				e.knockback(e.position - esc_pos)
			# 호위에게 1 피해.
			var hp := int(esc.get_meta("hp", 3)) - 1
			esc.set_meta("hp", hp)
			escort_hit.call(index, hp)
			if hp <= 0:
				break  # 이 호위는 전사 → 다음 호위로.
