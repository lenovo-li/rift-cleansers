extends SceneTree
## 技能特效截图巡检（需要真实渲染，不要加 --headless）：
##   godot --path . --script res://tests/vfx_showcase.gd -- --char=iron_guard --level=5 --out=C:/tmp/vfx
## 依次施放该角色的技能（每个前刷一圈敌人），在施放后若干时刻截图，外加一张跑动截图。

var _char: String = "iron_guard"
var _level: int = 5
var _out: String = "user://vfx_shots"
var _scene: Node = null
var _player: Node = null
var _skills: Array[String] = []
var _index: int = -1
var _t: float = 0.0
var _shots: Array[float] = [0.15, 0.5, 0.91, 1.35]
var _shot_i: int = 0
var _attack_t: float = 0.0
class ErrorLog extends Logger:
	var failed := false

	func _log_error(_fn: String, _file: String, _line: int, _code: String, _why: String,
			_notify: bool, kind: int, _trace: Array[ScriptBacktrace]) -> void:
		if kind != Logger.ERROR_TYPE_WARNING:
			failed = true

var _only := PackedStringArray()
var _errors := ErrorLog.new()
var _finishing := false
const SLOT_TIME: float = 2.4


func _init() -> void:
	OS.add_logger(_errors)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--char="):
			_char = arg.get_slice("=", 1)
		elif arg.begins_with("--level="):
			_level = int(arg.get_slice("=", 1))
		elif arg.begins_with("--out="):
			_out = arg.get_slice("=", 1)
		elif arg.begins_with("--only="):
			_only = arg.get_slice("=", 1).split(",")
	DirAccess.make_dir_recursive_absolute(_out)
	Talents.enabled = false
	NetConfig.character_id = _char
	_scene = (load("res://scenes/game_scene.tscn") as PackedScene).instantiate()
	_scene.auto_pick_upgrades = true
	_scene.record_runs = false
	root.add_child(_scene)
	_player = _scene.get_node("PlayerM1")


## 玩家 _ready 之后（第一帧）才有 ability_system。
func _setup_skills() -> void:
	_scene._session.level_up.disconnect(_scene._on_level_up)  # 固定巡检技能栏
	_player.auto_cast = false  # 存档里可能开着自动施放，会把别的技能混进截图
	var cdef: Dictionary = CharacterCatalog.get_def(_char)
	for id: String in cdef.skills:
		if _only.is_empty() or id in _only:
			_skills.append(id)
	if _skills.is_empty() or (not _only.is_empty() and _skills.size() != _only.size()):
		push_error("[vfx] invalid selection")
		_finish()


func _finish() -> void:
	_finishing = true
	_scene._music.stop()
	_scene.queue_free()
	await process_frame
	await create_timer(0.6, true, false, true).timeout
	OS.remove_logger(_errors)
	print("[vfx] done failed=", _errors.failed)
	quit(1 if _errors.failed else 0)


func _spawn_ring() -> void:
	var spawner: Node = _scene.get_node("EnemySpawner")
	var p: Vector3 = _player.global_position
	for i in 10:
		var a: float = TAU * i / 10.0
		spawner.spawn_enemy("zombie", [], p + Vector3(sin(a), 0, -cos(a)) * 5.0 + Vector3(0, 0, -2.0), 0.5)


func _shot(tag: String) -> void:
	var img: Image = root.get_viewport().get_texture().get_image()
	img.resize(img.get_width() / 2, img.get_height() / 2)
	var err := img.save_png("%s/%s_L%d_%s.png" % [_out, _char, _level, tag])
	if err != OK:
		push_error("[vfx] save %s err=%d" % [tag, err])


func _process(delta: float) -> bool:
	if _finishing:
		return false
	_player.stats.health = _player.stats.max_health
	_t += delta
	if _skills.is_empty():
		_setup_skills()
	if _index < 0:
		# 热身：先跑一段看身体动作，再站定让普攻打一圈敌人
		_player.move_override = Vector3(1, 0, -0.3) if _t < 1.6 else Vector3.ZERO
		if _t > 1.5 and _shot_i == 0:
			_shot("run")
			_shot_i = 1
			_spawn_ring()
		# 普攻：敌人刷出后主动打一次，再按普攻特效的时间点截图
		if _shot_i == 1 and _t > 1.8:
			_player.auto_attack()
			_player.attack_timer = 99.0
			_shot_i = 2
			_attack_t = _t
		if _shot_i >= 2 and _shot_i < 5 and _t > _attack_t + 0.06 * (_shot_i - 1):
			_shot("attack_%d" % _shot_i)
			_shot_i += 1
		if _t > 2.6:
			_player.move_override = Vector3.ZERO
			_next()
		return false
	if _shot_i < _shots.size() and _t >= _shots[_shot_i]:
		_shot("%d_%s_%d" % [_index, _skills[_index], _shot_i])
		_shot_i += 1
	if _t >= SLOT_TIME:
		_next()
		if _index >= _skills.size():
			_finish()
	return false


func _next() -> void:
	_index += 1
	_t = 0.0
	_shot_i = 0
	if _index >= _skills.size():
		return
	# 清理上一个技能的残留：敌人尸体、地面区域、特效节点
	for e: Node in get_nodes_in_group("enemies"):
		e.queue_free()
	_player.ability_system.zones.clear()
	_player.ability_system.strikes.clear()
	# 只管理测试技能，不删除场景中的网格、音效、飘字与粒子池。
	for old: String in _player.ability_system.equipped.duplicate():
		_player.ability_system.remove_skill(old)
	_spawn_ring()
	var id: String = _skills[_index]
	_player.ability_system.add_skill(SkillFactory.create(id))
	_player.ability_system.set_level(id, _level)
	_player.ability_system.set_cooldown_remaining(id, 0.0)
	_player.facing = Vector3.FORWARD
	_player.rotation.y = 0.0
	var r: Dictionary = _player.cast_skill(id)
	if r.is_empty():
		_errors.failed = true
	print("[vfx] cast %s -> %s" % [id, "ok" if not r.is_empty() else "FAILED"])
