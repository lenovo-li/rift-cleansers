extends RefCounted


func test_ordered_loadout_roundtrip() -> String:
	for slot in 6:
		var a := AbilitySystem.new()
		var b := AbilitySystem.new()
		for id in CharacterCatalog.get_def("iron_guard").skills:
			a.skill_pool.append(id)
			b.skill_pool.append(id)
		for i in [0, 2, 1, 4, 3, 5]:
			a.add_skill(SkillFactory.create(a.pool()[i]))
			b.add_skill(SkillFactory.create(a.pool()[i]))
		a.replace_skill(a.slot_id(slot), SkillFactory.create("earthquake"))
		a.set_level("earthquake", 301)
		a.set_cooldown_remaining("earthquake", 2.5)
		var levels := PackedInt32Array()
		var cds := PackedFloat32Array()
		for id in a.pool():
			levels.append(a.get_level(id))
			cds.append(a.get_cooldown_remaining(id))
		NetSession.Snapshot.apply_skills(b, levels, cds, NetSession.Snapshot.layout(a), a.loadout_version)
		if a.equipped != b.equipped or b.loadout_version != a.loadout_version or b.get_level("earthquake") != 301 or b.get_cooldown_remaining("earthquake") != 2.5:
			return "换装后槽位或冷却不一致"
	return ""


func test_late_warning_once() -> String:
	var sync := preload("res://net/danger_sync.gd").new()
	var shown := []
	sync.record(["telegraph", Vector3.ZERO, Vector3.RIGHT, 5.0, 0.8], 2.0)
	sync.apply(sync.active, 2.5, shown.append)
	sync.apply(sync.active, 2.6, shown.append)
	sync.prune(3.0)
	return "" if shown.size() == 1 and is_equal_approx(shown[0][4], 0.3) and sync.active.is_empty() else "预警重复或时长错误"


func test_arena_result_overrides_stale_world() -> String:
	var prior := BossArenaConfig.is_arena_mode
	var net := NetSession.new()
	net.session = GameSession.new()
	net.scene = preload("res://scenes/game_scene.tscn").instantiate()
	net.spawner = net.scene.get_node("EnemySpawner")
	var old_score := SaveData.score_of(true, 240, 8, 35)
	net.rpc_game_over("clear", true, {"arena": true, "rules": NetSession.RULE_VERSION,
			"time": 240.0, "level": 8, "kills": 35, "boss_affix": "berserk", "boss_spawn": 225.0})
	net._apply_world([])
	var ok: bool = BossArenaConfig.is_arena_mode and net.session.victory and net.session.player_level == 8 and net.spawner.kills == 35 and net.session.game_time == 240
	ok = ok and SaveData.score_of(true, 240, 8, 35) == SpawnDirector.Rules.score(true, 240, 8, 35, true)
	BossArenaConfig.is_arena_mode = prior
	net.session.free()
	net.scene.free()
	net.free()
	return "" if ok and old_score == SaveData.score_of(true, 240, 8, 35) else "结算没有采用主机数据"


func test_reconnect_discards_previous_input() -> String:
	var p := preload("res://gameplay/actors/player_m1.gd").new()
	p.apply_net_input(900, Vector3.LEFT, Vector3.LEFT)
	p._consume_net_input()
	p.apply_net_input(901, Vector3.LEFT, Vector3.LEFT)
	p.reset_remote_input()
	var clean := p.net_input_seq == 0 and p.net_move == Vector3.ZERO
	p.apply_net_input(1, Vector3.RIGHT, Vector3.RIGHT)
	p.apply_net_input(1, Vector3.LEFT, Vector3.LEFT)
	p._consume_net_input()
	p._consume_net_input()
	var ok := clean and p.net_input_seq == 1 and p.net_move == Vector3.RIGHT
	p.free()
	return "" if ok else "重连首帧未生效或旧指令残留"


func test_missing_ack_is_not_a_prediction_sample() -> String:
	var p := preload("res://gameplay/actors/player_m1.gd").new()
	p._history.append([5, Vector3.ZERO])
	var ok := not p.server_ack(4, Vector3.LEFT) and p.server_ack(5, Vector3.RIGHT)
	ok = ok and is_equal_approx(p.last_prediction_error, 1.0)
	p.free()
	return "" if ok else "未匹配输入不应计入预测误差"
