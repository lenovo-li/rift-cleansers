extends RefCounted

const Music = preload("res://presentation/music_manager.gd")
const Rules = preload("res://core/systems/run_rules.gd")


func test_music_midpoint_interruption_and_exit() -> String:
	var music := Music.new()
	music._ready()
	music._process(Music.FADE_TIME)
	music.update_state(10, false)
	music._process(Music.FADE_TIME / 2)
	var power := music._players[0].volume_linear ** 2 + music._players[1].volume_linear ** 2
	var before := music._players[0].volume_linear
	music.update_state(10, true)
	music._process(0)
	var after := music._players[0].volume_linear
	music.update_state(4, false)
	var stuck := music._state == Music.State.BOSS
	music.free()
	if power < 0.075 or power > 0.09 or not is_equal_approx(before, after):
		return "交叉淡化功率或中途切曲不连续"
	return "回差区内未退出首领音乐" if stuck else ""


func test_timeline_boss_overlap_and_recovery() -> String:
	var director := SpawnDirector.new()
	var session := GameSession.new()
	var live := []
	var wave := []
	director.initialize(session, 42)
	director.boss_alive_provider = func() -> bool: return not live.is_empty()
	director.boss_requested.connect(func(i: int) -> void: live.append(i))
	director.spawn_requested.connect(func(id: String, _mods: Array[String]) -> void: wave.append(id))
	session.start_game()
	director.alive_count = 120
	session.game_time = 180
	director._process(1.0)
	session.game_time = 187
	director._process(1.0)
	var first_ok := live == [0] and wave.is_empty()
	session.game_time = 900
	director.alive_count = 500
	director._process(1.0)
	live.pop_back()
	session.game_time = 908
	director._process(1.0)
	var overlap_ok := live.size() == 4 and wave.is_empty()
	live.clear()
	director.recovery_until = 910
	director._process(1.0)
	var rest_ok := wave.is_empty()
	session.game_time = 911
	director._process(1.0)
	director.free()
	session.free()
	return "" if first_ok and overlap_ok and rest_ok and not wave.is_empty() else "首领存活/恢复/曲线分支异常"


func test_survival_rules_and_legacy_board() -> String:
	for map in MapCatalog.ids():
		var seen := {}
		for i in Rules.TIMES.size():
			seen[Rules.boss_id(i, map)] = true
		if seen.size() != Rules.TIMES.size() or Rules.boss_id(0, map) != MapCatalog.get_def(map).boss:
			return "首领顺序不正确: " + map
	if Rules.score(true, 1090, 50, 1000) <= Rules.score(true, 1150, 50, 1000):
		return "胜利奖励没有体现末波用时"
	var saved := SaveData.migrate({"version": 2, "leaderboard": [{"score": 123}]})
	return "" if saved.legacy_board[0].score == 123 and saved.leaderboard.is_empty() else "旧榜迁移失败"


func test_enemy_motion_snapshot() -> String:
	var enemy := Enemy.new()
	enemy.def = preload("res://content/bosses/void_reaper.tres")
	enemy.play_attack(EnemyAnimator.Kind.WINDUP, 0.6)
	var flags := enemy.motion_flags()
	enemy.free()
	return "" if (flags >> 4) == 15 and ((flags >> 2) & 3) == EnemyAnimator.Kind.WINDUP else "蓄力相位丢失"


func test_freeze_actual_enemy_and_boss() -> String:
	var enemy := Enemy.new()
	var boss := Boss.new()
	boss.freeze_resist = 0.3
	enemy.status.ice_intensity = 90.0
	boss.status.ice_intensity = 90.0
	var normal := Reactions.freeze(enemy)
	var resisted := Reactions.freeze(boss)
	var frozen := enemy.status.is_frozen() and boss.status.is_frozen()
	enemy.free()
	boss.free()
	return "" if frozen and is_equal_approx(resisted.duration, normal.duration * 0.3) else "冰冻抗性结算异常"


func test_build_pairs_and_swaps() -> String:
	for path in UpgradeSystem.Builds.PATHS:
		var ctx := SkillContext.new()
		var key: String = path[3]
		var initial: float = ctx[key]
		UpgradeSystem.Builds.apply(path[1], [path[1]], ctx)
		if ctx[key] != initial:
			return "单技能不应激活 " + path[0]
		UpgradeSystem.Builds.apply(path[1], [path[1], path[2]], ctx)
		if ctx[key] <= initial:
			return "组合未激活 " + path[0]
	return ""
