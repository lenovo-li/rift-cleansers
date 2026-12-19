class_name GameSession extends Node
## 游戏会话：计时、暂停、经验与升级、胜负。
## 普通模式按 RunRules 时间线击败全部首领；竞技场独立判定。

signal game_started
signal game_over(reason: String, victory: bool)
signal level_up(new_level: int)

var game_time: float = 0.0
var is_running: bool = false
var victory: bool = false
var end_reason: String = ""
var player_level: int = 1
var player_exp: float = 0.0
## 多人：返回玩家人数。等级共享、击杀数约为人数倍，经验按人数均分以保持单人的升级节奏。
var player_count_provider: Callable = Callable()
## 经验获取加成（主机本地玩家的「智慧」天赋）
var exp_bonus: float = 0.0

## 测试入口在实例化游戏场景前设置，正常游戏使用独立的随机序列。
static var simulation_seed: int = -1


static func seed_stream(rng: RandomNumberGenerator, stream: String) -> void:
	if simulation_seed < 0:
		rng.randomize()
	else:
		rng.seed = hash([simulation_seed, stream])


func start_game() -> void:
	game_time = 0.0
	is_running = true
	victory = false
	end_reason = ""
	player_level = 1
	player_exp = 0.0
	game_started.emit()


func _process(delta: float) -> void:
	if not is_running:
		return
	game_time += delta


func end_game(reason: String, is_victory: bool = false) -> void:
	if not is_running:
		return
	is_running = false
	victory = is_victory
	end_reason = reason
	game_over.emit(reason, is_victory)


func add_experience(amount: float) -> void:
	if not is_running:
		return
	var n: int = maxi(1, int(player_count_provider.call())) if player_count_provider.is_valid() else 1
	player_exp += amount * get_exp_multiplier() * (1.0 + exp_bonus) / float(n)

	var required: float = get_exp_required(player_level)
	while player_exp >= required:
		player_exp -= required
		player_level += 1
		level_up.emit(player_level)
		required = get_exp_required(player_level)


## 新公式：15 + 5L + 0.3L²（降低基础需求和增长，目标：20分钟达到45-50级）。
func get_exp_required(level: int) -> float:
	return 15.0 + float(level) * 5.0 + 0.3 * float(level * level)


func get_exp_multiplier() -> float:
	# 延长加成时间：前2分钟双倍，2-5分钟1.5倍
	if game_time < 120.0:
		return 2.0
	elif game_time < 300.0:
		return 1.5
	return 1.0


func get_game_time() -> float:
	return game_time


func get_player_level() -> int:
	return player_level


func get_player_exp() -> float:
	return player_exp
