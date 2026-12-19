extends SceneTree
## M1 压力测试（文档 07 退出条件「500 敌人 @ 60 FPS」）：真实游戏场景 + 真实敌人节点，渲染开启。
## 用法（不要加 --headless，需要真实渲染）:
##   godot --path . --script res://tests/stress_m1_500.gd -- --count=500 --seconds=15
## 前 5 秒热身不计入；输出平均 FPS、1% 低帧、物理耗时平均值和 P99。

var _count: int = 500
var _seconds: float = 15.0
var _warmup: float = 5.0
var _elapsed: float = 0.0
var _frame_times: Array[float] = []
var _physics_times: Array[float] = []
var _counts: Array[int] = []
var _scene: Node = null
var _player: Node = null
var _done: bool = false
var _last_us := 0
var _seed := 351
var _strict := false
var _grid_us := 0
var _physics_samples := 0
var _last_physics := -1
var _draws := 0


func _init() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--count="):
			_count = int(arg.get_slice("=", 1))
		elif arg.begins_with("--seconds="):
			_seconds = float(arg.get_slice("=", 1))
		elif arg.begins_with("--seed="):
			_seed = int(arg.get_slice("=", 1))
		elif arg == "--strict":
			_strict = true
	if _seconds <= 0 or _count < 1 or DisplayServer.get_name() == "headless":
		printerr("[stress] 需要真实渲染和正数采样参数")
		quit(2)
		return
	seed(_seed)
	GameSession.simulation_seed = _seed
	SaveData.reset("user://stress_settings.json")
	SaveData.data().settings = Settings.defaults()
	Settings.data().vsync = false
	HitStop.enabled = false
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Talents.enabled = false  # 不受玩家存档的天赋影响
	_scene = (load("res://scenes/game_scene.tscn") as PackedScene).instantiate()
	_scene.auto_pick_upgrades = true
	_scene.record_runs = false
	var director: SpawnDirector = _scene.get_node("GameSession/SpawnDirector") as SpawnDirector
	director.stress_cap = _count
	root.add_child(_scene)
	current_scene = _scene
	_player = _scene.get_node("PlayerM1")
	_scene.get_node("EnemySpawner").profile_grid = true
	print("[stress] count=%d seconds=%.0f" % [_count, _seconds])


func _process(_delta: float) -> bool:
	if _done or _scene == null:
		return false
	if _last_us == 0:
		root.mode = Window.MODE_WINDOWED
		root.size = Vector2i(1920, 1080)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var now := Time.get_ticks_usec()
	var delta := (now - _last_us) / 1e6 if _last_us else 0.0
	_last_us = now
	# 玩家不死、绕圈移动，敌人持续追击和挨打
	_player.stats.health = _player.stats.max_health
	_elapsed += delta
	var a: float = _elapsed * 0.5
	_player.move_override = Vector3(-sin(a), 0, cos(a))
	if _elapsed > _warmup:
		_draws = maxi(_draws, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		if Engine.get_physics_frames() != _last_physics:
			_last_physics = Engine.get_physics_frames()
			_grid_us += _scene._spawner.last_grid_us
			_physics_samples += 1
		_counts.append(get_node_count_in_group("enemies"))
		_frame_times.append(delta)
		_physics_times.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	if _elapsed >= _warmup + _seconds:
		_finish()
	return false


func _finish() -> void:
	_done = true
	var enemies: int = get_nodes_in_group("enemies").size()
	var sorted: Array[float] = _frame_times.duplicate()
	sorted.sort()
	var total: float = 0.0
	for t: float in _frame_times:
		total += t
	var avg_fps: float = _frame_times.size() / total
	var worst: Array[float] = sorted.slice(int(sorted.size() * 0.99))
	var worst_avg: float = 0.0
	for t: float in worst:
		worst_avg += t
	var low_fps: float = worst.size() / worst_avg if worst_avg > 0.0 else 0.0
	var physics_ms: float = 0.0
	for t: float in _physics_times:
		physics_ms += t
	physics_ms /= maxf(1.0, _physics_times.size())
	_physics_times.sort()
	var physics_p99: float = _physics_times[int(_physics_times.size() * 0.99)]
	_counts.sort()
	var median := _counts[_counts.size() / 2]
	var ok: bool = avg_fps >= 60.0 and median >= _count * 0.9 and (not _strict or low_fps >= 60.0)
	print("[stress] window=%s seed=%d quality=%d hitstop=%s grid_avg=%.3fms max_draws=%d frame_p99=%.2fms worst=%.2fms strict=%s" % [
		root.size, _seed, Settings.quality(), HitStop.enabled, _grid_us * 0.001 / maxi(1, _physics_samples),
		_draws, sorted[int(sorted.size() * 0.99)] * 1000, sorted[-1] * 1000, _strict])
	print("[stress] target=%d min=%d median=%d max=%d stable60=%s" % [_count, _counts[0], median, _counts[-1], low_fps >= 60.0])
	print("[stress] enemies=%d avg_fps=%.1f 1%%low=%.1f physics_avg=%.2fms physics_p99=%.2fms frames=%d -> %s" % [
		enemies, avg_fps, low_fps, physics_ms, physics_p99, _frame_times.size(), "PASS" if ok else "FAIL"])
	paused = false
	_scene._music.stop()
	_scene.queue_free()
	await process_frame
	await create_timer(0.2, true, false, true).timeout
	quit(0 if ok else 1)
