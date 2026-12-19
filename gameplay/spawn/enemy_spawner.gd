extends Node3D
## M1 敌人生成器：响应 SpawnDirector 的刷怪请求，在玩家视野外生成敌人，并结算死亡（经验、计数、掉落）。

signal enemy_killed(enemy: Enemy)
signal boss_spawned(boss: Boss)
signal boss_defeated(boss_name: String, is_final: bool)

const EnemyScene: PackedScene = preload("res://gameplay/actors/enemy.tscn")
const BossScript: GDScript = preload("res://gameplay/actors/boss.gd")
const BOSS_DEF: EnemyDef = preload("res://content/bosses/corrupted_knight.tres")
## 每张地图的 Boss（MapCatalog.boss -> 定义）
const BOSS_DEFS: Dictionary = {
	"corrupted_knight": BOSS_DEF,
	"frost_lich": preload("res://content/bosses/frost_lich.tres"),
	"sand_colossus": preload("res://content/bosses/sand_colossus.tres"),
	"rotwood_treant": preload("res://content/bosses/rotwood_treant.tres"),
	"ember_tyrant": preload("res://content/bosses/ember_tyrant.tres"),
	"void_reaper": preload("res://content/bosses/void_reaper.tres"),
}
const DEFS: Dictionary = {
	"zombie": preload("res://content/enemies/zombie.tres"),
	"skeleton": preload("res://content/enemies/skeleton.tres"),
	"imp": preload("res://content/enemies/imp.tres"),
	"ghoul": preload("res://content/enemies/ghoul.tres"),
	"necromancer": preload("res://content/enemies/necromancer.tres"),
	"bloater": preload("res://content/enemies/bloater.tres"),
	"ember_guard": preload("res://content/enemies/ember_guard.tres"),
	"frost_wraith": preload("res://content/enemies/frost_wraith.tres"),
	"sand_scarab": preload("res://content/enemies/sand_scarab.tres"),
	"spore_shambler": preload("res://content/enemies/spore_shambler.tres"),
}
const ARENA_HALF: float = 95.0
var profile_grid := false
var last_grid_us := 0
var grid := preload("res://gameplay/spawn/enemy_grid.gd").new()

@export var initial_count: int = 10
@export var spawn_radius: float = 20.0

var kills: int = 0
var total_damage := 0.0
var max_damage := 0.0


func record_damage(amount: float) -> void:
	total_damage += amount
	max_damage = maxf(max_damage, amount)


func summary() -> Dictionary:
	var recovered := 0.0
	var received := 0.0
	for p in PlayerQuery.all(get_tree()):
		recovered += p.stats.recovered
		received += p.stats.damage_received
	return {"damage": int(total_damage), "peak": int(max_damage), "recovered": int(recovered),
		"received": int(received), "bosses": boss_defeats}
## 测试用：固定 Boss 词缀（"none" = 无词缀），空 = 随机
var forced_boss_affix: String = ""
var bosses: Array[Boss] = []  # 当前存活的所有 Boss
var boss_defeats: int = 0  # 已击败的 Boss 数量
## 客户端：由 NetSession 写入的敌人数量和 Boss 信息
var net_enemy_count: int = 0
var net_boss_info: Dictionary = {}
var _next_id: int = 1000
var _director: SpawnDirector = null
var _session: GameSession = null


func _ready() -> void:
	process_physics_priority = -10
	if NetConfig.is_client():
		set_physics_process(false)
		return  # 客户端不生成敌人，敌人来自主机快照
	await get_tree().process_frame
	_director = get_tree().root.find_child("SpawnDirector", true, false) as SpawnDirector
	_session = get_tree().root.find_child("GameSession", true, false) as GameSession
	if _director:
		_director.spawn_requested.connect(spawn_enemy)
		_director.boss_alive_provider = has_boss
		_director.boss_requested.connect(spawn_boss)
	if not BossArenaConfig.is_arena_mode:  # 竞技场的小怪全部由 BossArenaMode 计数生成
		spawn_enemies(initial_count)


## 兼容旧接口：生成 count 只腐尸。
func spawn_enemies(count: int) -> void:
	for i in count:
		spawn_enemy("zombie", [])


func spawn_enemy(enemy_id: String, elite_mods: Array, center: Variant = null, radius: float = -1.0) -> Enemy:
	var enemy: Enemy = EnemyScene.instantiate() as Enemy
	# 双词缀：组合字符串 "mod1+mod2"
	var mod_str: String = ""
	if elite_mods.size() == 1:
		mod_str = str(elite_mods[0])
	elif elite_mods.size() >= 2:
		mod_str = "%s+%s" % [elite_mods[0], elite_mods[1]]
	# 普通怪共享只读定义，数值缩放存于实例。首领会自定义技能参数，仍独立复制。
	# 敌人随游戏时间、玩家等级、玩家数量变强
	var scaling: Dictionary = _director.enemy_scaling_full(_session.get_game_time()) if _director != null and _session != null else {"health": 1.0, "damage": 1.0}
	enemy.spawn_damage_scale = scaling.damage
	enemy.setup(DEFS.get(enemy_id, DEFS["zombie"]), mod_str, null, get_parent())
	enemy.health_scale *= scaling.health
	_add(enemy, center, radius)
	return enemy


## 根据 Boss 序号选择变体：6 个不同的 Boss，难度递增
func _pick_boss_variant(boss_index: int) -> String:
	return SpawnDirector.Rules.boss_id(boss_index, NetConfig.map_id)


func has_boss() -> bool:
	return not bosses.is_empty()


func spawn_boss(boss_index: int) -> Boss:
	return spawn_boss_arena(boss_index, "")


## Boss 竞技场模式专用：可指定 Boss 类型
func spawn_boss_arena(boss_index: int, boss_id: String = "") -> Boss:
	var enemy: Node = EnemyScene.instantiate()
	enemy.set_script(BossScript)
	var boss: Boss = enemy as Boss
	
	# 如果没指定boss_id，使用默认序列
	if boss_id.is_empty():
		boss_id = _pick_boss_variant(boss_index)
	
	# 复制 Boss def 避免修改共享资源
	var def_copy: EnemyDef = (BOSS_DEFS.get(boss_id, BOSS_DEF) as EnemyDef).duplicate()
	# 获取当前等级
	var player_level: int = _session.get_player_level() if _session != null else 1
	# 伤害缩放：等级 10 后每级 +2%
	var level_damage_scale: float = 1.0 + maxf(0.0, float(player_level - 10)) * 0.02
	# 应用伤害缩放到 def（attack_damage 和 special_value）
	def_copy.attack_damage *= level_damage_scale
	def_copy.special_value *= level_damage_scale
	boss.setup(def_copy, "", null, get_parent())
	if forced_boss_affix.is_empty():
		boss.affix = Boss.AFFIXES.pick_random()
	else:
		boss.affix = "" if forced_boss_affix == "none" else forced_boss_affix
	# Boss 血量和伤害缩放：序号递增 + 玩家数量 + 玩家等级
	var order_scale: float = 1.0 + float(boss_index) * 0.4
	var player_count: int = PlayerQuery.all(get_tree()).size()
	var coop_scale: float = 1.0 + 0.6 * float(player_count - 1)
	# 血量缩放：等级 10 后每级 +3%
	var level_health_scale: float = 1.0 + maxf(0.0, float(player_level - 10)) * 0.03
	boss.health_scale = order_scale * coop_scale * level_health_scale
	boss.boss_index = boss_index
	boss.summon_requested.connect(_on_boss_summon)
	_add(boss, null, 18.0)
	bosses.append(boss)
	boss_spawned.emit(boss)
	return boss


func _add(enemy: Enemy, center: Variant, radius: float) -> void:
	enemy.entity_id = _next_id
	enemy.damage_report = record_damage
	_next_id += 1
	enemy.died.connect(_on_enemy_died)
	add_child(enemy)
	if radius == 0.0 and center is Vector3:
		# 事件刷怪：直接用给定位置
		enemy.global_position = center
	else:
		var origin: Vector3 = center if center is Vector3 else _random_player_position()
		var r: float = radius if radius >= 0.0 else spawn_radius + randf() * 10.0
		var angle: float = randf() * TAU
		var pos: Vector3 = origin + Vector3(cos(angle) * r, 0.0, sin(angle) * r)
		pos.x = clampf(pos.x, -ARENA_HALF, ARENA_HALF)
		pos.z = clampf(pos.z, -ARENA_HALF, ARENA_HALF)
		if MapBase.current:
			pos = MapBase.current.find_free(pos, 1.2)
		enemy.global_position = pos
	if _director and not (enemy is Boss):
		_director.on_enemy_spawned()


## 普通刷怪围绕随机一名存活玩家（多人时每个人身边都有怪）。
func _random_player_position() -> Vector3:
	var players: Array[Node3D] = PlayerQuery.alive(get_tree())
	if players.is_empty():
		return Vector3.ZERO
	return players[randi() % players.size()].global_position


func _on_boss_summon(enemy_id: String, count: int, elite_mods: Array, center: Vector3) -> void:
	for _i in count:
		spawn_enemy(enemy_id, elite_mods, center, 4.0 + randf() * 3.0)
	SkillVfx.pulse_ring(get_parent(), center, 7.0, Color(0.6, 0.1, 0.2, 0.4), 0.5)


func _on_enemy_died(enemy: Enemy) -> void:
	kills += 1
	if _session:
		_session.add_experience(enemy.exp_reward)
		for p: Node in get_tree().get_nodes_in_group("players"):
			if p.has_method("get") and p.get("stats") != null:
				p.stats.on_kill()
	if enemy is Boss:
		bosses.erase(enemy)
		boss_defeats += 1
		if not BossArenaConfig.is_arena_mode and bosses.is_empty() and _director and _session and boss_defeats < SpawnDirector.BOSS_TIMES.size():
			_director.recovery_until = _session.get_game_time() + SpawnDirector.Rules.RECOVERY_SECONDS
			for p in PlayerQuery.alive(get_tree()):
				p.heal(p.stats.max_health * 0.1)
			print("[Spawn.Recovery] wave=%d until=%.1f" % [boss_defeats, _director.recovery_until])
		# 6 个 Boss 全部击败才算胜利
		boss_defeated.emit(enemy.get_display_name(), boss_defeats >= SpawnDirector.BOSS_TIMES.size())
	elif _director:
		_director.on_enemy_died()
	enemy_killed.emit(enemy)


func _physics_process(_delta: float) -> void:
	var start := Time.get_ticks_usec() if profile_grid else 0
	grid.rebuild(get_tree().get_nodes_in_group("enemies"))
	if profile_grid:
		last_grid_us = Time.get_ticks_usec() - start


func get_enemy_count() -> int:
	if NetConfig.is_client():
		return net_enemy_count
	return get_tree().get_node_count_in_group("enemies")


## Boss 信息 {name, phase, hp, max_hp, index}；没有 Boss 时为空字典。返回最新的 Boss。
func get_boss_info() -> Dictionary:
	if NetConfig.is_client():
		return net_boss_info
	if bosses.is_empty():
		return {}
	# 返回最后刷出的 Boss（序号最大）
	var latest: Boss = bosses[-1]
	if not is_instance_valid(latest) or not latest.is_alive:
		return {}
	return {
		"name": latest.get_display_name(),
		"variant": latest.variant,
		"phase": latest.phase,
		"hp": latest.current_health,
		"max_hp": latest.max_health,
		"index": latest.boss_index,
		"entity": latest.entity_id,
		"alive": bosses.size(),
		"pos": latest.global_position,
	}
