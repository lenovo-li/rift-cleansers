extends RefCounted

const ProjectileScript: GDScript = preload("res://gameplay/actors/enemy_projectile.gd")
const HazardScript: GDScript = preload("res://gameplay/actors/hazard_zone.gd")
const BlastScript: GDScript = preload("res://gameplay/actors/delayed_blast.gd")

## 回放主机录下的特效/音效/生成事件（只显示，不结算）。
static func play(ev: Array, scene: Node, my_slot: int, players_by_slot: Dictionary, enemy_views: EnemyViewPool) -> void:
	match ev[0]:
		"boss_cue":
			preload("res://presentation/boss_cue.gd").play(scene, ev[1], ev[2], ev[3])
		"trace_cast":
			SkillVfx.trace_cast(scene, ev[1], ev[2], ev[3], ev[4], ev[5] if ev.size() > 5 else Vector3.FORWARD, ev[6] if ev.size() > 6 else {})
		"contact":
			SkillVfx.contact(scene, ev[1], ev[2], ev[3], ev[4], ev[5])
		"cone":
			SkillVfx.shield_bash(scene, ev[1], ev[2], ev[3], ev[4])
		"shock":
			SkillVfx.shockwave(scene, ev[1], ev[2], ev[3], ev[4])
		"burst":
			ParticleFx.burst(scene, ev[1], ev[2], ev[3], ev[4])
		"arc":
			SkillVfx.arc(scene, ev[1], ev[2], ev[3])
		"shake":
			if int(ev[2]) == my_slot or int(ev[2]) < 0:
				SkillVfx.shake_local(scene.get_tree(), ev[1])
		"whirl":
			var caster: Node3D = players_by_slot.get(int(ev[1]))
			if caster != null:
				SkillVfx.whirlwind(scene, caster, ev[2], ev[3], ev[4], ev[5] if ev.size() > 5 else "whirl",
						ev[6] if ev.size() > 6 else 1)
		"zone":
			SkillVfx.ground_zone(scene, ev[1], ev[2], ev[3], ev[4], ev[5], ev[6] if ev.size() > 6 else "")
		"missile":
			SkillVfx.missile(scene, ev[1], ev[2], ev[3], ev[4], ev[5], ev[6] if ev.size() > 6 else 1)
		"crack":
			SkillVfx.crack_decal(scene, ev[1], ev[2], ev[3], ev[4])
		"meteor":
			SkillVfx.meteor_fall(scene, ev[1], ev[2], ev[3], ev[4] if ev.size() > 4 else 1)
		"buff":
			SkillVfx.buff(scene, ev[1], ev[2], ev[3], ev[4], ev[5] if ev.size() > 5 else 1)
		"ghost":
			SkillVfx.afterimage(scene, ev[1], ev[2], ev[3], ev[4], ev[5])
		"xslash":
			SkillVfx.execute_slash(scene, ev[1], ev[2], ev[3], ev[4])
		"frost":
			SkillVfx.frost_burst(scene, ev[1], ev[2])
		"spikes":
			SkillVfx.spike_ring(scene, ev[1], ev[2], ev[3], ev[4])
		"pose":
			SkillVfx.pose(scene, ev[1], ev[2], ev[3])
		"rune":
			SkillVfx.rune(scene, ev[1], ev[2], ev[3], ev[4], ev[5], ev[6])
		"spulse":
			SkillVfx.shield_pulse(scene, ev[1], ev[2], ev[3], ev[4])
		"ring":
			SkillVfx.pulse_ring(scene, ev[1], ev[2], ev[3], ev[4])
		"trail":
			SkillVfx.dash_trail(scene, ev[1], ev[2], ev[3], ev[4])
		"pillar":
			SkillVfx.pillar(scene, ev[1], ev[2], ev[3], ev[4])
		"sfx":
			if ev.size() > 2 and ev[2] is Vector3:
				SfxManager.play_at(scene, ev[1], ev[2])
			else:
				SfxManager.play(scene, ev[1])
		"ufx":
			UniqueFx.replay(scene, ev[1], ev[2], ev[3], ev[4], ev[5])
		"dead":
			if enemy_views != null:
				enemy_views.remove(int(ev[1]), true)
		"proj":
			var pr: Node3D = ProjectileScript.new()
			pr.setup(null, ev[2], 0.0, ev[3] if ev.size() > 3 else Color(0.4, 1.0, 0.3))
			pr.visual_only = true
			scene.add_child(pr)
			pr.global_position = ev[1]
		"hazard":
			var hz: Node3D = HazardScript.new()
			hz.setup(ev[2], 0.0, ev[3], ev[4] if ev.size() > 4 else Color(0.6, 0.65, 0.1, 0.35))
			hz.visual_only = true
			scene.add_child(hz)
			hz.global_position = ev[1]
		"blast":
			var bl: Node3D = BlastScript.new()
			bl.setup(ev[2], 0.0, ev[3], "")
			if ev.size() > 4:
				bl.color = ev[4]
			bl.visual_only = true
			if ev.size() > 5:
				bl._elapsed = ev[5]
			scene.add_child(bl)
			bl.global_position = ev[1]
		"telegraph":
			if enemy_views != null:
				enemy_views.show_telegraph(ev[1], ev[2], ev[3], ev[4])
