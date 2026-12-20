extends RefCounted
## 动态音乐：状态切换规则（回差）和双播放器交叉淡入淡出。

const MusicScript: GDScript = preload("res://presentation/music_manager.gd")


func _make() -> Node:
	var m: Node = MusicScript.new()
	m.map_id = "ashen_city"
	m._ready()  # 测试里不进场景树，手动初始化
	return m


func test_state_hysteresis() -> String:
	var m: Node = _make()
	var err: String = ""
	m.update_state(5, false)  # 4-5 只在回差区间，保持探索
	if m._state != m.State.EXPLORE:
		err = "回差区间内不应切到战斗曲"
	m.update_state(6, false)
	if err.is_empty() and m._state != m.State.BATTLE:
		err = "敌人达到 BATTLE_THRESHOLD 应切到战斗曲"
	m.update_state(4, false)
	if err.is_empty() and m._state != m.State.BATTLE:
		err = "战斗中掉到回差区间应保持战斗曲"
	m.update_state(2, false)
	if err.is_empty() and m._state != m.State.EXPLORE:
		err = "敌人降到 EXPLORE_THRESHOLD 以下应回到探索曲"
	m.update_state(0, true)
	if err.is_empty() and m._state != m.State.BOSS:
		err = "Boss 在场应切到 Boss 曲"
	m.free()
	return err


func test_crossfade_swaps_players() -> String:
	var m: Node = _make()
	var before: int = m._active_idx
	m._process(MusicScript.FADE_TIME + 0.1)  # 走完开局淡入
	m.update_state(10, false)
	if m._active_idx == before:
		m.free()
		return "切换曲目时应换到另一个播放器"
	m._process(MusicScript.FADE_TIME * 0.5)
	var mid_new: float = m._players[m._active_idx].volume_db
	var mid_old: float = m._players[1 - m._active_idx].volume_db
	m._process(MusicScript.FADE_TIME)
	var err: String = ""
	if not (mid_new > -80.0 and mid_old > -80.0):
		err = "过渡中途两首都应在播放（新 %.1f 旧 %.1f dB）" % [mid_new, mid_old]
	elif m._is_transitioning or not is_equal_approx(m._players[m._active_idx].volume_db, m._get_target_volume()):
		err = "过渡结束后新曲应在目标音量"
	m.free()
	return err


func test_beat_offset_and_boss_cues() -> String:
	if not is_equal_approx(MusicScript.loop_offset(21.75, 5.0), 1.75):
		return "鼓层未折回循环"
	if MusicScript.loop_offset(-1, 5) != 0 or MusicScript.loop_offset(1, 0) != 0:
		return "无效音频位置"
	for id in ["boss_arrival", "boss_phase", "boss_clear"]:
		var clips := SfxManager._load(id)
		if clips.is_empty() or clips[0].get_length() < 1.0:
			return "缺少首领提示音 " + id
	return ""


func test_weapon_banks() -> String:
	for key in ["auto_slash", "auto_pulse", "auto_bolt_holy", "auto_bolt_crystal",
			"strike_iron", "strike_bone", "strike_arcane", "strike_hide"]:
		if SfxManager._load(key).size() != 5:
			return "缺少武器音色 " + key
	if SfxManager.contact_bank("skeleton", false) != "strike_bone" or SfxManager.contact_bank("skeleton", true) != "strike_iron":
		return "目标材质识别错误"
	return ""


func test_master_limiter() -> String:
	Settings._ensure_limiter()
	Settings._ensure_limiter()
	var count := 0
	for i in AudioServer.get_bus_effect_count(0):
		var fx := AudioServer.get_bus_effect(0, i)
		if fx is AudioEffectHardLimiter and fx.ceiling_db < -1.0:
			count += 1
	return "" if count == 1 else "总线限幅器数量错误 %d" % count


func test_link_and_finish_audio() -> String:
	var cues := ["chain_link"]
	for name in SkillVfx.Motion.ENDINGS:
		var cue: String = SfxManager.ENDING_SOUNDS.get(name, "")
		if cue.is_empty() or cue in cues:
			return "终结音色缺失或重复 " + name
		cues.append(cue)
	for cue in cues:
		var clips := SfxManager._load(cue)
		if clips.size() != 1 or clips[0].get_length() < 0.48:
			return "无法加载连招音效 " + cue
	return ""


func test_every_skill_has_a_unique_impact() -> String:
	var seen := {}
	for id in preload("res://gameplay/abilities/skill_catalog.gd").DATA:
		var clips := SfxManager._load("impact_" + id)
		if clips.size() != 3:
			return "缺少独立音效 " + id
		for clip: AudioStream in clips:
			if seen.has(clip.resource_path) or clip.get_length() < 0.4:
				return "音效重复或截断 " + id
			seen[clip.resource_path] = true
	var feedback := preload("res://presentation/combat_feedback.gd")
	if not is_equal_approx(feedback.impact_delay("ice_lance", 23.0), 0.5):
		return "冰枪落点时序错误"
	return ""
