extends SceneTree
## 快进至关键时点，验证场景中的生成、叠加、死亡、奖励与六波结算。非胜率测试。
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		printerr("[Timeline] FAIL " + message)


func _run() -> void:
	NetConfig.map_id = "frost_wastes"
	Talents.enabled = false
	GameSession.simulation_seed = 351
	var game := preload("res://scenes/game_scene.tscn").instantiate()
	game.auto_pick_upgrades = true
	game.record_runs = false
	root.add_child(game)
	current_scene = game
	await process_frame
	await process_frame
	var session: GameSession = game._session
	var director: SpawnDirector = game._director
	var spawner: Node = game._spawner
	var player: Node = game._player
	spawner.forced_boss_affix = "none"
	for i in SpawnDirector.BOSS_TIMES.size():
		session.game_time = SpawnDirector.BOSS_TIMES[i]
		director._process(1.0)
		_check(spawner.has_boss(), "missing boss %d" % i)
		if not spawner.has_boss():
			break
		var boss: Boss = spawner.bosses[-1]
		boss.play_attack(EnemyAnimator.Kind.WINDUP, 0.6)
		var decoded := NetCodec.decode_enemies(NetCodec.encode_enemies([boss]))[0]
		_check(decoded.type == boss.variant and decoded.motion > 0, "snapshot %d" % i)
		if i == 0:
			_check(boss.variant == "frost_lich", "map boss")
			continue
		if i == 1:
			spawner.bosses[0].take_damage(1e9)
			_check(spawner.has_boss() and director.recovery_until == 0, "overlap")
		player.stats.health = player.stats.max_health * 0.5
		boss.take_damage(1e9)
		if i < SpawnDirector.BOSS_TIMES.size() - 1:
			_check(director.recovery_until > session.game_time and player.stats.health_ratio() > 0.59, "recovery")
			_check(session.is_running, "premature termination")
		await process_frame
	_check(session.victory and spawner.boss_defeats == 6 and game._game_over_panel != null, "victory")
	print("[Timeline] %s bosses=%d" % ["FAIL" if failed else "PASS", spawner.boss_defeats])
	paused = false
	game.queue_free()
	await process_frame
	quit(1 if failed else 0)
