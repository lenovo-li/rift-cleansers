extends SceneTree
## 真实音频时钟下运行，勿加 --headless 或 --fixed-fps。可用 --audio-driver Dummy。
const Replay = preload("res://net/effect_replay.gd")
const Scene = preload("res://scenes/game_scene.tscn")
var _failed := false


func _init() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		push_error("[music-test] " + message)


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		quit(2)
		return
	Talents.enabled = false
	SaveData.reset("user://music_lifecycle.json")
	var counts := []
	for i in 10:
		var scene := Scene.instantiate()
		scene.record_runs = false
		scene.auto_pick_upgrades = true
		root.add_child(scene)
		current_scene = scene
		await process_frame
		var m: Node = scene._music
		var weak_music: WeakRef = weakref(m)
		m.set_process(false)
		m._process(3.0)
		m.update_state(20, false)
		m._process(3.0)
		# 冷启动渲染可能占用数帧，等待音频设备实际混出首段。
		var deadline := Time.get_ticks_msec() + 3000
		while m._players[1].get_playback_position() < 0.25 and Time.get_ticks_msec() < deadline:
			await process_frame
		m.update_state(0, true)
		m._process(3.0)
		var saved: float = m._resume[1]
		_check(saved > 0.05 and not m._players[1].playing, "战斗曲淡出后未保存位置")
		m.update_state(0, false)
		m._process(3.0)
		_check(m._resume[1] == saved, "无关切换重置战斗曲")
		m.update_state(20, false)
		m._process(0.4)
		deadline = Time.get_ticks_msec() + 3000
		while m._players[1].get_playback_position() < saved + 0.1 and Time.get_ticks_msec() < deadline:
			await process_frame
		var resumed: float = m._players[1].get_playback_position()
		var pulse: float = m._pulses[1].get_playback_position()
		_check(resumed >= saved + 0.1 and resumed < saved + 0.6 and absf(pulse - resumed) < 0.065, "续播或鼓层偏移")
		var pos := Vector3(8, 1, -4)
		var events := []
		SfxManager.recorder = func(id: String, point: Variant) -> void: events.append(["sfx", id, point])
		SfxManager.play_at(scene, "boss_phase", pos)
		SfxManager.recorder = Callable()
		_check(events == [["sfx", "boss_phase", pos]], "空间音效录制缺少位置")
		SfxManager._last_played_ms.erase("boss_phase")
		if not events.is_empty():
			Replay.play(events[0], scene, 1, {}, null)
		_check(SfxManager._pool_3d.size() >= 2 and SfxManager._pool_3d[-1].global_position == pos, "空间音效回放位置错误")
		scene.queue_free()
		await process_frame
		await create_timer(0.32, true, false, true).timeout
		_check(weak_music.get_ref() == null, "场景释放后音乐管理器残留")
		var resources := int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT))
		counts.append(resources)
		print("[music-test] run=%d saved=%.3f resumed=%.3f pulse=%.3f resources=%d" % [i + 1, saved, resumed, pulse, resources])
	_check(counts[-1] <= counts[2] + 3, "资源数持续增长")
	print("[music-test] ", "FAIL" if _failed else "PASS")
	quit(1 if _failed else 0)
