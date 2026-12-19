extends RefCounted


func test_skill_opacity_and_danger() -> String:
	var saved := [SkillVfx.source_slot, SkillVfx.local_slot, SkillVfx.vfx_opacity_scale, SkillVfx.teammate_opacity]
	SkillVfx.local_slot = 2
	SkillVfx.vfx_opacity_scale = 0.5
	SkillVfx.teammate_opacity = 0.4
	var result := ""
	for slot in [-1, 2, 0]:
		SkillVfx.source_slot = slot
		var actual := SkillVfx.scaled_color(Color(1, 0, 0, 0.8))
		if not is_equal_approx(actual.a, {-1: 0.8, 2: 0.4, 0: 0.16}[slot]):
			result = "特效来源错误 slot=%d" % slot
	SkillVfx.source_slot = saved[0]
	SkillVfx.local_slot = saved[1]
	SkillVfx.vfx_opacity_scale = saved[2]
	SkillVfx.teammate_opacity = saved[3]
	return result


func test_control_prompt_deadzone() -> String:
	var before := Settings._pad_active
	Settings._pad_active = false
	var motion := InputEventJoypadMotion.new()
	motion.axis_value = 0.1
	var drift := Settings.track_input(motion)
	motion.axis_value = 0.8
	var pad := Settings.track_input(motion)
	var key := InputEventKey.new()
	key.pressed = true
	var keyboard := Settings.track_input(key)
	Settings._pad_active = before
	return "" if not drift and pad and keyboard else "手柄漂移或键盘切换错误"
