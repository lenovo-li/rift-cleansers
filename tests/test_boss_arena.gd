extends RefCounted
## Boss 竞技场模式编译测试

func test_boss_arena_mode_loads() -> String:
	var script: GDScript = load("res://gameplay/game_modes/boss_arena_mode.gd") as GDScript
	if script == null:
		return "boss_arena_mode.gd 加载失败"
	if not script.can_instantiate():
		return "boss_arena_mode.gd 无法实例化"
	return ""


func test_skill_selection_ui_loads() -> String:
	var script: GDScript = load("res://gameplay/game_modes/skill_selection_ui.gd") as GDScript
	if script == null:
		return "skill_selection_ui.gd 加载失败"
	if not script.can_instantiate():
		return "skill_selection_ui.gd 无法实例化"
	return ""


func test_boss_arena_mode_constants() -> String:
	var mode: RefCounted = load("res://gameplay/game_modes/boss_arena_mode.gd").new()
	
	# 验证常量是否正确
	if mode.get("FIRST_BOSS_DELAY") != 10.0:
		return "FIRST_BOSS_DELAY 应该是 10.0"
	
	if mode.get("BOSS_INTERVAL") != 120.0:
		return "BOSS_INTERVAL 应该是 120.0"
	
	if mode.get("MAX_BOSSES_ALIVE") != 3:
		return "MAX_BOSSES_ALIVE 应该是 3"
	
	if mode.get("MAX_MINIONS_TOTAL") != 50:
		return "MAX_MINIONS_TOTAL 应该是 50"
	
	if mode.get("VICTORY_TIME") != 900.0:
		return "VICTORY_TIME 应该是 900.0 (15分钟)"
	
	if mode.get("VICTORY_BOSS_KILLS") != 8:
		return "VICTORY_BOSS_KILLS 应该是 8"
	
	return ""
