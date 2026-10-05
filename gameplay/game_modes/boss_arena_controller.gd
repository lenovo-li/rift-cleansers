extends Node
## Boss 竞技场游戏场景控制器
## 在普通游戏场景基础上启用 Boss 竞技场模式

const BossArenaModeScript: GDScript = preload("res://gameplay/game_modes/boss_arena_mode.gd")
const BossArenaHUDScript: GDScript = preload("res://ui/boss_arena_hud.gd")
const CharacterCatalog: GDScript = preload("res://content/characters/character_catalog.gd")

var arena_mode: Node = null
var arena_hud: Control = null
var _selected_skills: Array[String] = []


## 静态方法：为客户端创建 Boss 竞技场 HUD
static func create_hud(mode: Node) -> Control:
	var hud: Control = BossArenaHUDScript.new()
	hud.arena_mode = mode
	hud.anchor_left = 1.0
	hud.anchor_top = 0.0
	hud.anchor_right = 1.0
	hud.anchor_bottom = 0.0
	hud.offset_left = -320
	hud.offset_top = 10
	hud.offset_right = -10
	hud.offset_bottom = 80
	return hud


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

	# 禁用普通模式的 SpawnDirector
	var director: Node = game_scene.get_node_or_null("GameSession/SpawnDirector")
	if director != null:
		director.process_mode = Node.PROCESS_MODE_DISABLED
	
	# 创建 Boss 竞技场 HUD
	var ui_layer: Node = game_scene.get_node("UI")
	arena_hud = create_hud(arena_mode)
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
	if player == null:
		return

	# 根据玩家角色ID获取技能列表
	var char_id: String = player.character_id if "character_id" in player else ""
	if char_id.is_empty():
		push_warning("[BossArenaController] 玩家没有character_id")
		return

	var char_def: Dictionary = CharacterCatalog.get_def(char_id)
	var skills_to_apply: Array[String] = []

	# 获取该角色的前6个技能
	if char_def.has("skills") and char_def.skills.size() >= 6:
		for i in range(6):
			skills_to_apply.append(char_def.skills[i])
	else:
		# 回退到起始技能
		for s in char_def.get("starting", []):
			skills_to_apply.append(s)

	var ability_system = player.get("ability_system")
	if ability_system == null:
		push_error("[BossArenaController] 玩家没有 ability_system")
		return

	# 激活选定的技能（1级）
	for skill_id: String in skills_to_apply:
		var skill: Skill = SkillFactory.create(skill_id)
		if skill != null:
			ability_system.add_skill(skill)
			print("[BossArenaController] %s 激活技能: %s" % [char_id, skill.display_name])
		else:
			push_warning("[BossArenaController] 无法创建技能: %s" % skill_id)
