extends RefCounted
## 一次施法只解析一次已拥有技能。独立于移动、输入和网络预测。

static func prepare(skill_id: String, ctx: SkillContext, ability_system: AbilitySystem, stats: CharacterStats) -> void:
	var skill_ids: Array[String] = []
	for sid: String in ability_system.pool():
		if ability_system.get_skill(sid) != null:
			skill_ids.append(sid)

	# 元素共鸣
	var has_crystal: bool = stats.has_equipment("resonance_crystal")
	var resonances: Dictionary = ElementalResonance.calculate(skill_ids, has_crystal)
	# 特殊效果存入 element_mods
	for elem: String in resonances:
		var level: int = resonances[elem]
		match elem:
			"fire":
				if level >= ElementalResonance.MAJOR:
					ctx.element_mods["ignite_mult"] = 1.5
				if level >= ElementalResonance.PERFECT:
					ctx.element_mods["dot_mult"] = 1.3
			"ice":
				if level >= ElementalResonance.MAJOR:
					ctx.element_mods["freeze_threshold"] = 45.0
				if level >= ElementalResonance.PERFECT:
					ctx.element_mods["shatter_aoe"] = true
			"lightning":
				if level >= ElementalResonance.MAJOR:
					ctx.chain_bonus += 1
				if level >= ElementalResonance.PERFECT:
					ctx.element_mods["reaction_cd_mult"] = 0.7
			"wind":
				if level >= ElementalResonance.MAJOR:
					ctx.element_mods["swirl_mult"] = 1.3
				if level >= ElementalResonance.PERFECT:
					ctx.knockback_mult *= 1.3
			"poison":
				if level >= ElementalResonance.MAJOR:
					ctx.element_mods["poison_mult"] = 1.3
				if level >= ElementalResonance.PERFECT:
					ctx.element_mods["poison_heal_mult"] = 2.0
			"shadow":
				if level >= ElementalResonance.MAJOR:
					ctx.marked_crit_bonus = 0.2
				if level >= ElementalResonance.PERFECT:
					ctx.execute_bonus = 0.05
			"holy":
				if level >= ElementalResonance.MAJOR:
					ctx.heal_mult *= 1.2
	# 设置技能元素
	var elem: String = Elements.of(skill_id)
	ctx.element = elem
	ctx.intensity = Elements.intensity_of(skill_id)
	if resonances.has(elem):
		ctx.damage_mult *= ElementalResonance.damage_mult(elem, resonances[elem])
	var syn: Dictionary = SkillSynergy.bonuses_for(skill_id, skill_ids)
	ctx.damage_mult *= syn.damage * EquipmentEffects.damage_mult(stats, skill_id)

	# 合并装备 element_mods（不覆盖共鸣设置的值）
	var equip_mods: Dictionary = EquipmentEffects.element_mods(stats, skill_id)
	for k: String in equip_mods:
		if k == "dot_mult":
			ctx.element_mods[k] = ctx.element_mods.get(k, 1.0) * syn.dot * float(equip_mods[k])
		elif not ctx.element_mods.has(k):
			ctx.element_mods[k] = equip_mods[k]
		else:
			# intensity_mult 等需要叠乘的
			if k.ends_with("_mult"):
				ctx.element_mods[k] = float(ctx.element_mods[k]) * float(equip_mods[k])

	ctx.cc_mult *= syn.cc
	ctx.chain_bonus += syn.chain + EquipmentEffects.chain_bonus(stats)
	ctx.knockback_mult *= EquipmentEffects.knockback_mult(stats)
	ctx.shatter_mult = EquipmentEffects.shatter_mult(stats)
	ctx.area_mult *= EquipmentEffects.area_mult(stats, skill_id)
	ctx.heal_mult *= EquipmentEffects.heal_mult(stats)
	if ctx.element_mods.has("intensity_mult"):
		ctx.intensity *= float(ctx.element_mods["intensity_mult"])
	# 双元素/三元素装备
	ctx.extra_elements = EquipmentEffects.extra_elements(stats, elem, ctx.intensity)

	if skill_id == "taunt":
		ctx.area_mult = stats.taunt_radius_multiplier()
	UpgradeSystem.Builds.apply(skill_id, ability_system.equipped, ctx)


static func after_cast(player: CharacterBody3D, skill_id: String, ctx: SkillContext, result: Dictionary) -> void:
	var stats: CharacterStats = player.stats
	var ability_system: AbilitySystem = player.ability_system
	# 持续延长：zone 持续时间 +50%
	if stats.has_equipment("duration_extension") and SkillSynergy.has_tag(skill_id, "dot"):
		for z: GroundZone in ctx.new_zones:
			z.remaining *= 1.5

	# 吸血印记：技能伤害的15%转化为生命
	if stats.has_equipment("vampire_sigil"):
		player.heal(float(result.get("damage", 0.0)) * 0.15)

	# 超频核心：消耗5%当前生命
	if stats.has_equipment("overclock_core") and stats.health > 0.0:
		stats.health = maxf(1.0, stats.health - stats.health * 0.05)

	# 冷却返还：击杀标记敌人返还20%冷却（立即生效）
	if stats.has_equipment("cooldown_return") and ctx.marked_kills > 0:
		for sid: String in ability_system.pool():
			var cd := ability_system.get_cooldown_remaining(sid)
			if cd > 0.0:
				ability_system.set_cooldown_remaining(sid, cd * 0.8)

	# 回响打击与连锁反应：延迟处理（async）
	if stats.has_equipment("echo_strikes") or (stats.has_equipment("chain_reaction") and SkillSynergy.has_tag(skill_id, "aoe")):
		_delayed(player, skill_id, ctx, result)


static func _delayed(player: CharacterBody3D, skill_id: String, ctx: SkillContext, result: Dictionary) -> void:
	var center := Vector3.ZERO
	var count := 0
	for target in ctx.hit_log:
		if is_instance_valid(target):
			center += target.global_position
			count += 1
	if count == 0:
		return
	center /= count
	await player.get_tree().create_timer(1.0, false).timeout
	if not is_instance_valid(player) or not player.is_inside_tree() or player.is_dead:
		return
	var stats: CharacterStats = player.stats
	# 回响打击：1秒后再次触发40%伤害
	if stats.has_equipment("echo_strikes") and ctx.hit_log.size() > 0:
		var damage: float = float(result.get("damage", 0.0)) * 0.4 / maxi(1, ctx.hit_log.size())
		for t: Variant in ctx.hit_log:
			if is_instance_valid(t) and t.is_alive:
				t.take_damage(damage)
	# 连锁反应：范围技能命中3+敌人触发二次爆炸
	if stats.has_equipment("chain_reaction") and SkillSynergy.has_tag(skill_id, "aoe"):
		if ctx.hit_log.size() >= 3:
			var damage: float = float(result.get("damage", 0.0)) * 0.3 / maxi(1, ctx.hit_log.size())
			for t: Variant in player.get_tree().get_nodes_in_group("enemies"):
				if is_instance_valid(t) and t.is_alive:
					var d: float = (t.global_position - center).length()
					if d <= 3.0:
						t.take_damage(damage)
			SkillVfx.pulse_ring(player._fx_parent, center, 3.0, Color(1, 0.6, 0.2, 0.6), 0.25)
