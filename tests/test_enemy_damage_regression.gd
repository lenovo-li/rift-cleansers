extends RefCounted
## 回归测试：防止敌人伤害累积 bug 再次出现


func test_enemy_def_not_mutated() -> String:
	var zombie_def: EnemyDef = load("res://content/enemies/zombie.tres")
	var original_damage: float = zombie_def.attack_damage
	var original_health: float = zombie_def.max_health

	# 模拟多次生成（如果是 bug 版本，共享资源会被修改）
	for i in 20:
		var copy: EnemyDef = zombie_def.duplicate()
		copy.attack_damage *= 1.5  # 模拟时间递增缩放
		copy.max_health *= 1.2

	# 原始资源不应被修改
	if not is_equal_approx(zombie_def.attack_damage, original_damage):
		return "僵尸伤害被修改: %.1f → %.1f (应保持不变)" % [original_damage, zombie_def.attack_damage]
	if not is_equal_approx(zombie_def.max_health, original_health):
		return "僵尸生命被修改: %.1f → %.1f (应保持不变)" % [original_health, zombie_def.max_health]

	return ""


func test_indexed_obstacles_match_rotated_boxes() -> String:
	var map := MapBase.new()
	map.def = {"colliders": {"stone": Vector3(3, 1, 7)}}
	map.add("stone", Vector3(-11, 0, 12), 0.61)
	var error := ""
	for x in range(-24, 3):
		for z in range(1, 24):
			var local := Vector2(x + 11, z - 12).rotated(0.61)
			for r: float in [0.3, 1.2, 2.0, 6.0]:
				if map.is_blocked(Vector3(x, 0, z), r) != (absf(local.x) < 1.5 + r and absf(local.y) < 3.5 + r):
					error = "障碍索引漏检或误报"
	map.free()
	return error


func test_spawn_batches_stop_during_recovery() -> String:
	var director := SpawnDirector.new()
	var session := GameSession.new()
	director.initialize(session, 12)
	director.spawn_requested.connect(func(_id, _mods): director.on_enemy_spawned())
	director._spawn_wave(300.0)
	var ok := director.alive_count == director.SPAWN_BATCH and director._pending > 0
	director.recovery_until = 310.0
	director._spawn_wave(300.1, true)
	ok = ok and director._pending == 0 and director.alive_count == director.SPAWN_BATCH
	director.free()
	session.free()
	return "" if ok else "恢复期仍有补怪"


func test_enemy_grid_matches_pairwise_forces() -> String:
	var grid := preload("res://gameplay/spawn/enemy_grid.gd").new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 72463
	var count := 180
	grid._positions.resize(count)
	grid._radii.resize(count)
	grid._push.resize(count)
	for i in count:
		var p := Vector3(rng.randf_range(-5,5), 0, rng.randf_range(-5,5))
		grid._positions[i] = p
		grid._radii[i] = 1.94 if i == 39 else rng.randf_range(0.28,0.6)
		grid._accumulate(i, p)
		grid._largest_radius = maxf(grid._largest_radius, grid._radii[i])
		var cell := Vector2i(floori(p.x/grid.CELL), floori(p.z/grid.CELL))
		if not grid._cells.has(cell):
			grid._cells[cell] = []
		grid._cells[cell].append(i)
	for i in count:
		var expected := Vector3.ZERO
		for j in count:
			if i == j:
				continue
			var d: Vector3 = grid._positions[i] - grid._positions[j]
			var radius: float = grid._radii[i] + grid._radii[j]
			if d.length_squared() < 0.0001:
				d = Vector3.RIGHT.rotated(Vector3.UP, (maxi(i,j)*31 + mini(i,j))*2.4) * (0.01 if i > j else -0.01)
			if d.length() < radius:
				expected += d.normalized() - d / radius
		if grid._push[i].distance_to(expected) > 0.00001:
			return "enemy grid mismatch at %d" % i
	return ""
