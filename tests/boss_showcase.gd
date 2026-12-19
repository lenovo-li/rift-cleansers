extends SceneTree
## Exercise the actual boss, HUD, phase signals and charge warning under a fixed render clock.
var _out := "user://"
var _failed := false


func _init() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(_out)
	_run.call_deferred()


func _shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	var err := root.get_texture().get_image().save_png(_out.path_join("boss_" + label + ".png"))
	_failed = _failed or err != OK
	print("[BossCheck] ", label, " save=", err)


func _run() -> void:
	seed(189)
	var game := (load("res://scenes/game_scene.tscn") as PackedScene).instantiate()
	game.auto_pick_upgrades = true
	game.record_runs = false
	root.add_child(game)
	current_scene = game
	var player: Node = game.get_node("PlayerM1")
	player.attack_timer = 120
	player.auto_cast = false
	var spawner: Node = game.get_node("EnemySpawner")
	spawner.forced_boss_affix = "none"
	await create_timer(0.5).timeout
	# Route the real spawn signal through a fixed position for repeatable captures.
	spawner.boss_spawned.disconnect(game._on_boss_spawned)
	spawner.boss_spawned.connect(func(spawned: Boss) -> void:
		spawned.global_position = Vector3(-6, 0, -6)
		game._on_boss_spawned(spawned))
	var boss: Boss = spawner.spawn_boss_arena(0, "corrupted_knight")
	boss.allow_summons = false
	boss._charge_timer = 0.8
	await create_timer(0.43).timeout
	await _shot("arrival")
	boss.take_damage(boss.max_health * 0.48)
	await create_timer(0.35).timeout
	await _shot("phase")
	_failed = _failed or boss.phase != 2
	await create_timer(1.28).timeout
	await _shot("charge")
	_failed = _failed or boss._charge_state != 1 or not boss._telegraph.visible
	await create_timer(1.15).timeout
	boss.take_damage(boss.max_health * 0.31)
	await create_timer(0.42).timeout
	await _shot("rage")
	_failed = _failed or boss.phase != 3
	await create_timer(0.94).timeout
	boss.take_damage(boss.max_health)
	await create_timer(0.24).timeout
	await _shot("fall")
	_failed = _failed or not spawner.bosses.is_empty()
	game._music.stop()
	game.queue_free()
	await create_timer(0.72, true, false, true).timeout
	print("[BossCheck] ", "FAIL" if _failed else "PASS")
	quit(1 if _failed else 0)
