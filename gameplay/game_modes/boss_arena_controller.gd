extends Node
## Boss 竞技场游戏场景控制器
## 在普通游戏场景基础上启用 Boss 竞技场模式

const BossArenaModeScript: GDScript = preload("res://gameplay/game_modes/boss_arena_mode.gd")
const BossArenaHUDScript: GDScript = preload("res://ui/boss_arena_hud.gd")

var arena_mode: Node = null
var arena_hud: Control = null
var _selected_skills: Array[String] = []


func setup_arena_mode(game_scene: Node, selected_skills: Array[String]) -> void:
	_selected_skills = selected_skills
	
	# 创建 Boss 竞技场模式
	arena_mode = BossArenaModeScript.new()
	game_scene.add_child(arena_mode)
	
	# 获取必要的节点引用
	var session: GameSession = game_scene.get_node("GameSession")
	var spawner: Node3D = game_scene.get_node("EnemySpawner")
	
	# 初始化模式
	arena_mode.initialize(session, spawner)
	
	# 应用经验倍率
	if session != null:
		session.exp_bonus += 0.8  # Boss竞技场经验1.8倍 = 基础 + 0.8
	
	# 禁用普通模式的 SpawnDirector
	var director: Node = game_scene.get_node_or_null("GameSession/SpawnDirector")
	if director != null:
		director.process_mode = Node.PROCESS_MODE_DISABLED
	
	# 创建 Boss 竞技场 HUD
	var ui_layer: Control = game_scene.get_node("UI")
	arena_hud = BossArenaHUDScript.new()
	arena_hud.arena_mode = arena_mode
	# 放置在右上角
	arena_hud.anchor_left = 1.0
	arena_hud.anchor_top = 0.0
	arena_hud.anchor_right = 1.0
	arena_hud.anchor_bottom = 0.0
	arena_hud.offset_left = -320
	arena_hud.offset_top = 10
	arena_hud.offset_right = -10
	arena_hud.offset_bottom = 80
	ui_layer.add_child(arena_hud)
	
	print("[BossArenaController] 模式已设置，选定技能: %s" % str(_selected_skills))


func start_arena_mode() -> void:
	if arena_mode != null:
		arena_mode.start_mode()


func update_arena_mode(delta: float) -> void:
	if arena_mode != null:
		arena_mode.update(delta)


func apply_selected_skills(player: Node) -> void:
	"""在玩家ready后应用选定的技能"""
	if player == null or _selected_skills.is_empty():
		return
	
	var ability_system = player.ability_system
	if ability_system == null:
		push_error("[BossArenaController] 玩家没有 ability_system")
		return
	
	# 激活选定的技能（1级）
	for skill_id: String in _selected_skills:
		var skill: Skill = SkillFactory.create(skill_id)
		if skill != null:
			ability_system.add_skill(skill)
			print("[BossArenaController] 激活技能: %s" % skill.display_name)
		else:
			push_warning("[BossArenaController] 无法创建技能: %s" % skill_id)
