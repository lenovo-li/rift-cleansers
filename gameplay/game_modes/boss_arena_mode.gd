class_name BossArenaMode extends Node
## Boss 竞技场模式：技巧型走位挑战
## 核心机制：
## - 开局前选择6个技能（已激活，1级）
## - 10秒后第一个Boss出现，每2分钟刷新一个新Boss
## - 最多同时3个Boss存在
## - 小怪极少（全局50只上限，10只同时存活）
## - Boss血量1.3x，伤害2.0x，经验1.8x
## - 胜利条件：生存15分钟 或 击杀8个Boss

signal boss_spawn_scheduled(time_remaining: float)
signal boss_spawned(boss: Boss, index: int)
signal victory_achieved(reason: String)

const FIRST_BOSS_DELAY: float = 10.0
const BOSS_INTERVAL: float = 120.0  # 2分钟
const MAX_BOSSES_ALIVE: int = 3
const MAX_MINIONS_TOTAL: int = 150  # 增加到150只总数
const MAX_MINIONS_ALIVE: int = 30   # 同时30只存活
const MINION_SPAWN_INTERVAL: float = 5.0  # 每5秒刷4-6只
const VICTORY_TIME: float = 900.0  # 15分钟
const VICTORY_BOSS_KILLS: int = 8

## Boss 生成概率
const BOSS_TYPE_WEIGHTS: Dictionary = {
	"melee": 0.3,      # 近战压制型
	"ranged": 0.5,     # 远程弹幕型
	"hybrid": 0.2,     # 混合战术型
}

const MELEE_BOSSES: Array[String] = ["corrupted_knight", "sand_colossus", "void_reaper"]
const RANGED_BOSSES: Array[String] = ["frost_lich", "ember_tyrant"]  # storm_archer / void_mage 需要模型
const HYBRID_BOSSES: Array[String] = ["rotwood_treant"]

var is_active: bool = false
var game_session: GameSession = null
var spawner: Node3D = null
var player_count_provider: Callable = Callable()  # 提供玩家数量的回调

var boss_timer: float = FIRST_BOSS_DELAY
var minion_timer: float = 5.0  # 第一波小怪稍晚一点
var minions_spawned_total: int = 0
var bosses_killed: int = 0
var bosses_alive: Array[Boss] = []
var boss_spawn_count: int = 0  # 已刷出的Boss数量

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func initialize(session: GameSession, enemy_spawner: Node3D) -> void:
	game_session = session
	spawner = enemy_spawner
	GameSession.seed_stream(_rng, "boss_arena_mode")
	
	# 连接spawner的信号
	if spawner.has_signal("boss_spawned"):
		spawner.boss_spawned.connect(_on_boss_spawned)
	if spawner.has_signal("boss_defeated"):
		spawner.boss_defeated.connect(_on_boss_defeated)


func start_mode() -> void:
	is_active = true
	boss_timer = FIRST_BOSS_DELAY
	minion_timer = 5.0
	minions_spawned_total = 0
	bosses_killed = 0
	bosses_alive.clear()
	boss_spawn_count = 0
	print("[BossArenaMode] 模式已启动，%d秒后第一个Boss" % FIRST_BOSS_DELAY)


func update(delta: float) -> void:
	if not is_active or game_session == null or not game_session.is_running:
		return
	
	var game_time: float = game_session.get_game_time()
	
	# 检查胜利条件
	_check_victory(game_time)
	
	# Boss 生成
	boss_timer -= delta
	if boss_timer <= 0.0 and bosses_alive.size() < MAX_BOSSES_ALIVE:
		_spawn_boss()
		boss_timer = BOSS_INTERVAL
		boss_spawn_count += 1
	
	# 小怪生成（极少量）
	if minions_spawned_total < MAX_MINIONS_TOTAL:
		minion_timer -= delta
		if minion_timer <= 0.0:
			_spawn_minions()
			minion_timer = MINION_SPAWN_INTERVAL


func _check_victory(game_time: float) -> void:
	# 时间胜利
	if game_time >= VICTORY_TIME:
		victory_achieved.emit("生存 15 分钟")
		if game_session != null:
			game_session.end_game("生存 15 分钟！", true)
		is_active = false
	
	# 击杀胜利
	if bosses_killed >= VICTORY_BOSS_KILLS:
		victory_achieved.emit("击杀 %d 个 Boss" % VICTORY_BOSS_KILLS)
		if game_session != null:
			game_session.end_game("击杀 %d 个 Boss！" % VICTORY_BOSS_KILLS, true)
		is_active = false


func _spawn_boss() -> void:
	if spawner == null:
		return
	
	# 选择Boss类型
	var boss_id: String = _pick_boss_type()
	
	# 使用spawner的spawn_boss，传入当前已刷出的Boss序号
	if spawner.has_method("spawn_boss_arena"):
		spawner.spawn_boss_arena(boss_spawn_count, boss_id)
	else:
		# 回退到普通spawn_boss
		spawner.spawn_boss(boss_spawn_count)
	
	print("[BossArenaMode] 刷出第 %d 个Boss: %s" % [boss_spawn_count + 1, boss_id])


func _pick_boss_type() -> String:
	var roll: float = _rng.randf()
	
	if roll < BOSS_TYPE_WEIGHTS.melee:
		# 近战型
		return MELEE_BOSSES[_rng.randi() % MELEE_BOSSES.size()]
	elif roll < BOSS_TYPE_WEIGHTS.melee + BOSS_TYPE_WEIGHTS.ranged:
		# 弹幕型（暂时用现有Boss，后续添加storm_archer和void_mage）
		var available: Array[String] = ["frost_lich", "ember_tyrant"]
		return available[_rng.randi() % available.size()]
	else:
		# 混合型
		return HYBRID_BOSSES[_rng.randi() % HYBRID_BOSSES.size()]


func _spawn_minions() -> void:
	if spawner == null:
		return

	# 计算当前存活小怪数量
	var current_alive: int = _count_alive_minions()

	# 获取玩家数量，动态调整小怪上限
	var player_count: int = int(player_count_provider.call()) if player_count_provider.is_valid() else 1
	player_count = maxi(1, player_count)
	var scaled_max_alive: int = MAX_MINIONS_ALIVE + 10 * (player_count - 1)  # 每多一个玩家+10只

	if current_alive >= scaled_max_alive:
		return

	# 每次刷4-6只
	var count: int = mini(_rng.randi_range(4, 6), MAX_MINIONS_TOTAL - minions_spawned_total)
	count = mini(count, scaled_max_alive - current_alive)

	if count <= 0:
		return

	for i in count:
		_spawn_single_minion()
		minions_spawned_total += 1

	if minions_spawned_total >= MAX_MINIONS_TOTAL:
		print("[BossArenaMode] 小怪已达上限(%d)，停止刷怪" % MAX_MINIONS_TOTAL)


func _spawn_single_minion() -> void:
	if spawner == null or not spawner.has_method("spawn_enemy"):
		return
	
	# 70% 基础，20% 远程，10% 精英
	var roll: float = _rng.randf()
	var enemy_id: String = "zombie"
	var elite_mods: Array = []
	
	if roll < 0.7:
		# 基础小怪
		var basic: Array[String] = ["zombie", "skeleton", "ghoul"]
		enemy_id = basic[_rng.randi() % basic.size()]
	elif roll < 0.9:
		# 远程小怪
		enemy_id = "necromancer"
	else:
		# 精英小怪
		var basic: Array[String] = ["zombie", "skeleton"]
		enemy_id = basic[_rng.randi() % basic.size()]
		elite_mods = [SpawnDirector.ELITE_MODS[_rng.randi() % SpawnDirector.ELITE_MODS.size()]]
	
	spawner.spawn_enemy(enemy_id, elite_mods)


func _count_alive_minions() -> int:
	if spawner == null:
		return 0
	
	var count: int = 0
	for child in spawner.get_children():
		if child is Enemy and not (child is Boss):
			var e: Enemy = child as Enemy
			if e.is_alive:
				count += 1
	
	return count


func _on_boss_spawned(boss: Boss) -> void:
	if not is_active:
		return

	# 应用Boss竞技场的数值调整
	# 注意：spawn_boss_arena已经应用了coop_scale，health_scale已经在_ready中应用过
	# 我们需要额外乘以1.3倍，所以重新计算血量
	var arena_health_mult: float = 1.3
	boss.max_health *= arena_health_mult
	boss.current_health = boss.max_health
	boss.damage_mult = 2.0    # 竞技场伤害2.0倍
	boss.allow_summons = false  # 禁止召唤（小怪总数受控）

	bosses_alive.append(boss)
	boss_spawned.emit(boss, boss_spawn_count)

	var player_count: int = int(player_count_provider.call()) if player_count_provider.is_valid() else 1
	print("[BossArenaMode] Boss生成：玩家数=%d, 血量=%.0f, 伤害倍率=%.1f" % [
		player_count, boss.max_health, boss.damage_mult])

	# 监听Boss死亡
	if not boss.died.is_connected(_on_boss_died):
		boss.died.connect(func(_e: Enemy) -> void: _on_boss_died(boss))


func _on_boss_defeated(boss_name: String, is_final: bool) -> void:
	if not is_active:
		return
	
	bosses_killed += 1
	print("[BossArenaMode] Boss击杀进度: %d / %d" % [bosses_killed, VICTORY_BOSS_KILLS])


func _on_boss_died(boss: Boss) -> void:
	bosses_alive.erase(boss)


func get_stats() -> Dictionary:
	return {
		"bosses_killed": bosses_killed,
		"bosses_alive": bosses_alive.size(),
		"minions_spawned": minions_spawned_total,
		"next_boss_in": boss_timer,
		"boss_spawn_count": boss_spawn_count,
	}


func get_mode_name() -> String:
	return "Boss 竞技场"


func get_mode_description() -> String:
	return "技巧型走位挑战：高伤害弹幕必须躲避，装备只是辅助"
