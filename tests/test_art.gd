extends RefCounted


func test_skill_icons() -> String:
	var regions := {}
	var bounds := Rect2(Vector2.ZERO, UiTheme.SKILL_ART.get_size())
	for id in preload("res://gameplay/abilities/skill_catalog.gd").DATA:
		var icon := UiTheme.skill_icon(id)
		if icon == null or not bounds.encloses(icon.region) or regions.has(icon.region):
			return "missing, repeated or out of bounds: " + id
		regions[icon.region] = true
	return ""


func test_playable_rigs() -> String:
	for id in CharacterCatalog.ids():
		var rig := ModelLibrary.rig(CharacterCatalog.get_def(id).model)
		if rig.size() < 4:
			return "missing rig parts: " + id
	return ""


func test_skeletal_hierarchy_and_interruptions() -> String:
	for id in CharacterCatalog.ids():
		var owner := MeshInstance3D.new()
		var rig := PlayerRig.new()
		rig.archetype = id
		rig.build(owner, ModelLibrary.rig(CharacterCatalog.get_def(id).model), func(_mesh): return [])
		var sk := rig.skeleton
		var valid := sk.get_bone_count() == (16 if id in ["iron_guard", "shadow_walker"] else 11)
		for joint in rig.parts:
			var index := sk.find_bone(joint)
			valid = valid and sk.get_bone_name(sk.get_bone_parent(index)) == PlayerRig.PARENT[joint]
		for action in PlayerRig.ACTIONS:
			rig.play(action)
			for step in 8:
				rig.update(0.021, step * 0.6, 0.85, 0, 0)
				for i in sk.get_bone_count():
					var pose := sk.get_bone_global_pose(i)
					valid = valid and pose.is_finite() and is_equal_approx(pose.basis.determinant(), 1.0)
		rig.update(0.02, 0, 0, 0, 1)
		owner.free()
		if not valid or rig.is_playing():
			return "incorrect skeleton or interrupted action: " + id
	return ""


func test_charge_lane_and_phase_markers() -> String:
	var lane := preload("res://presentation/charge_lane.gd").new(16)
	lane.remaining(0.25)
	var valid := (lane.mesh as PlaneMesh).size == Vector2(5, 21)
	lane.free()
	if not valid:
		return "冲锋预警没有覆盖首尾半圆"
	if Boss.phase_for_ratio(0.6) != 2 or Boss.phase_for_ratio(0.3) != 3:
		return "血条刻度和阶段切换阈值不同步"
	return ""
