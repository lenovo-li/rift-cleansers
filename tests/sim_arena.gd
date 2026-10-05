extends SceneTree
## Boss 竞技场模式无头测试：30秒自动游戏，验证核心功能

var _session: GameSession = null
var _spawner: Node3D = null
var _arena: Node = null
var _start_time: float = 0.0
var _last_report: float = 0.0
const TEST_DURATION: float = 20.0

func _initialize() -> void:
	BossArenaConfig.is_arena_mode = true
	BossArenaConfig.selected_skills.clear()
	for s in ["shield_bash", "whirlwind", "taunt", "charge", "ground_slam", "reflect_aura"]:
		BossArenaConfig.selected_skills.append(s)
	NetConfig.character_id = "iron_guard"
	NetConfig.map_id = "ashen_city"
	print("[arena_test] Boss 竞技场测试启动")
	change_scene_to_file("res://scenes/game_scene.tscn")

func _process(delta: float) -> bool:
	if _session == null:
		_session = root.find_child("GameSession", true, false) as GameSession
		if _session == null:
			return false
		_start_time = Time.get_ticks_msec() / 1000.0
	
	if _spawner == null:
		_spawner = root.find_child("EnemySpawner", true, false) as Node3D
	
	if _arena == null:
		_arena = root.find_child("BossArena", true, false) as Node
		if _arena != null:
			print("[arena_test] ✓ Boss 竞技场控制器已初始化")
	
	var elapsed: float = Time.get_ticks_msec() / 1000.0 - _start_time
	
	if elapsed - _last_report >= 5.0:
		_report_status()
		_last_report = elapsed
	
	if elapsed >= TEST_DURATION:
		_report_final()
		quit(0)
		return true
	
	return false

func _report_status() -> void:
	if _arena == null:
		return
	var mode: Node = _arena.get("arena_mode")
	if mode == null:
		return
	var stats: Dictionary = mode.get_stats()
	var game_time: float = _session.get_game_time() if _session != null else 0.0
	print("[arena_test] t=%.0fs | Boss击杀:%d 存活:%d | 小怪:%d/50 | 下个Boss:%.0fs" % [
		game_time, stats.get("bosses_killed", 0), stats.get("bosses_alive", 0),
		stats.get("minions_spawned", 0), stats.get("next_boss_in", 0.0)])

func _report_final() -> void:
	print("\n[arena_test] ========== 测试结果 ==========")
	if _arena == null:
		print("[arena_test] ❌ FAIL: Boss 竞技场未初始化")
		return
	var mode: Node = _arena.get("arena_mode")
	if mode == null:
		print("[arena_test] ❌ FAIL: arena_mode为空")
		return
	var stats: Dictionary = mode.get_stats()
	var boss_count: int = stats.get("boss_spawn_count", 0)
	var bosses_killed: int = stats.get("bosses_killed", 0)
	var bosses_alive: int = stats.get("bosses_alive", 0)
	var minions: int = stats.get("minions_spawned", 0)
	
	print("[arena_test] 最终统计:")
	print("[arena_test]   Boss已刷出: %d" % boss_count)
	print("[arena_test]   Boss击杀: %d" % bosses_killed)
	print("[arena_test]   Boss存活: %d" % bosses_alive)
	print("[arena_test]   小怪总数: %d / 50" % minions)
	
	var player: Node = root.get_tree().get_first_node_in_group("players")
	if player != null:
		var ability_system = player.get("ability_system")
		if ability_system != null:
			print("[arena_test]   玩家技能: %d 个已装备" % ability_system.equipped.size())
	
	var passed: bool = true
	if boss_count < 1:
		print("[arena_test] ❌ FAIL: 应该刷出至少1个Boss（10秒触发）")
		passed = false
	if minions > 50:
		print("[arena_test] ❌ FAIL: 小怪超过上限 (%d > 50)" % minions)
		passed = false
	if boss_count >= 2 and bosses_killed == 0 and bosses_alive < 2:
		print("[arena_test] ❌ FAIL: Boss消失了但没有被击杀记录")
		passed = false
	
	if passed:
		print("[arena_test] ✅ PASS: Boss竞技场基础功能正常")
	print("[arena_test] =====================================\n")
