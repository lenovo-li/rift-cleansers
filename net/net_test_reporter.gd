extends Node
## 联机测试用：命令行带 --net-report=路径 时每秒把 NetSession.report() 追加到 JSON 文件，
## --quit-after=秒 到时退出。由 tests/net_smoke.py 启动两个进程后对比主机和客户端的记录。

var _path: String = ""
var _quit_after: float = -1.0
var _elapsed: float = 0.0
var _next: float = 1.0
var _interval := 1.0
var _next_write := 1.0
var _history: Array = []
var _checked := 0
var _mismatches := 0
var _net: NetSession = null
var _immortal: bool = false
var _shot_path: String = ""
var _shot_at: float = -1.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for arg: String in OS.get_cmdline_user_args():
		if arg == "--sample-host":
			_interval = 0.2
		elif arg.begins_with("--net-report="):
			_path = arg.get_slice("=", 1)
		elif arg.begins_with("--quit-after="):
			_quit_after = float(arg.get_slice("=", 1))
		elif arg.begins_with("--screenshot="):
			# --screenshot=路径@秒：到时截图（打开 F3 调试面板）
			var spec: String = arg.get_slice("=", 1)
			_shot_path = spec.get_slice("@", 0)
			_shot_at = float(spec.get_slice("@", 1))
		elif arg.begins_with("--stress="):
			# 压力测试：主机把敌人数量维持在 N，玩家不会死
			var director: SpawnDirector = get_parent().get_node("GameSession/SpawnDirector") as SpawnDirector
			director.stress_cap = int(arg.get_slice("=", 1))
			_immortal = true
	if _path.is_empty() and _quit_after < 0.0 and _shot_path.is_empty():
		queue_free()


func _process(delta: float) -> void:
	_elapsed += delta
	if _immortal and not NetConfig.is_client():
		for p: Node in get_tree().get_nodes_in_group("players"):
			p.stats.health = p.stats.max_health
	if _net == null:
		_net = get_parent().get("net") as NetSession
		if _net != null and not _path.is_empty() and NetConfig.is_client():
			_net.test_snapshot = _verify_snapshot
	if _elapsed >= _next and _net != null and not _path.is_empty():
		_next += _interval
		var r: Dictionary = _net.report()
		r["checked"] = _checked
		r["mismatches"] = _mismatches
		r["wall"] = Time.get_unix_time_from_system()
		_history.append(r)
	if not _history.is_empty() and _elapsed >= _next_write:
		_next_write += 1.0
		var f: FileAccess = FileAccess.open(_path, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(_history))
			f.close()
	if not _shot_path.is_empty() and _elapsed >= _shot_at - 0.5 and _shot_at > 0.0:
		var hud: Node = get_parent().get_node("UI/HUD")
		if not hud._debug_label.visible:
			hud.toggle_debug()
		if _elapsed >= _shot_at:
			get_viewport().get_texture().get_image().save_png(_shot_path)
			_shot_at = -1.0
	if _quit_after > 0.0 and _elapsed >= _quit_after:
		set_process(false)
		var tree := get_tree()
		if is_instance_valid(_net):
			_net.shutdown()
		get_parent().queue_free()
		# 报告节点会随场景释放，由场景树持有退出回调。
		tree.create_timer(0.25, true, false, true).timeout.connect(tree.quit.bind(0))


## 每次应用后立即用主机原包核对。玩家与世界分属不同通道，不跨包拼接。
func _verify_snapshot(states: Array, world: Array) -> void:
	var valid := true
	for state: Array in states:
		var p: Node = _net.players_by_slot[state[0]]
		var a: AbilitySystem = p.ability_system
		var order: Array[String] = []
		for idx in state[22]:
			order.append(a.pool()[idx])
		if a.equipped != order or a.loadout_version != state[23]:
			valid = false
		for i in a.pool().size():
			if a.get_level(a.pool()[i]) != state[14][i]:
				valid = false
	if not world.is_empty():
		if _net.session.player_level != world[1]:
			valid = false
		for slot in world[7]:
			var p: Node = _net.players_by_slot.get(int(slot))
			if p != null and p.stats.equipment != world[7][slot][0]:
				valid = false
	_checked += 1
	if not valid:
		_mismatches += 1
		push_error("[Net.Test] snapshot=%d players=%d world=%s" % [_checked, states.size(), not world.is_empty()])
