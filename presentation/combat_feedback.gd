extends RefCounted
## 只消费施法结果，不更改角色位移、属性或技能状态。

static func play(player: CharacterBody3D, parent: Node, skill_id: String, result: Dictionary, ctx: SkillContext) -> void:
	var tier: int = int(result.get("tier", 1))
	var skill: Skill = player.ability_system.get_skill(skill_id)
	var intensity: float = skill.vfx_intensity() if skill != null else 1.0
	var hits: int = int(result.get("hits", 0))
	if ctx.contact_strength > 0:
		var flight: String = {"fireball": "fire", "ice_lance": "ice", "fan_of_knives": "knife"}.get(skill_id, "")
		if flight.is_empty() or ctx.contact_strength == 3:
			var element := Elements.of(skill_id)
			var color := Elements.color(element) if not element.is_empty() else Color("ffbd69")
			SkillVfx.contact(parent, ctx.origin, ctx.contact_position, ctx.contact_strength, color, flight)
	match skill_id:
		"shield_bash":
			if hits > 0:
				player._shake(0.2 + 0.05 * tier)
				HitStop.trigger(player.get_tree(), 0.03 + 0.005 * tier)
				SfxManager.play(parent, "heavy")
		"taunt":
			SfxManager.play(parent, "shield_up")
		"charge":
			if hits > 0:
				SfxManager.play(parent, "heavy")
				HitStop.trigger(player.get_tree(), 0.04)
			player._shake(0.2 + (0.1 if tier >= 5 else 0.0))
		"ground_slam":
			SfxManager.play(parent, "slam")
			if hits > 0:
				HitStop.trigger(player.get_tree(), 0.06)
			player._shake(0.35 + (0.15 if tier >= 8 else 0.0))
		"reflect_aura":
			SfxManager.play(parent, "shield_up")
		"fireball":
			SfxManager.play(parent, "fire_cast")
			if hits > 0:
				SfxManager.play(parent, "fire_impact")
		"ice_lance":
			SfxManager.play(parent, "ice_cast")
			if hits > 0:
				SfxManager.play(parent, "ice_shatter")
		"frost_nova":
			SfxManager.play(parent, "ice_shatter")
			player._shake(0.2)
		"chain_lightning":
			SfxManager.play(parent, "lightning_cast")
			if hits > 0:
				SfxManager.play(parent, "lightning_hit")
		"shadow_step":
			if result.get("path", []).size() >= 2:
				if hits > 0:
					SfxManager.play(parent, "heavy")
					HitStop.trigger(player.get_tree(), 0.03)
		"execute":
			if result.has("center"):
				if result.executed:
					HitStop.trigger(player.get_tree(), 0.06)
					player._shake(0.25 + (0.15 if tier >= 8 else 0.0))
				SfxManager.play(parent, "heavy")
		"smite":
			SfxManager.play(parent, "lightning_cast")
			if hits > 0:
				SfxManager.play(parent, "explosion_heavy")
		"holy_nova":
			SfxManager.play(parent, "heal_cast")
			if hits > 0:
				SfxManager.play(parent, "explosion_heavy")
		"blessing":
			SfxManager.play(parent, "holy_buff")
		"sanctuary":
			SfxManager.play(parent, "heal_cast")
		"divine_shield":
			SfxManager.play(parent, "shield_up")
		"meteor":
			SfxManager.play(parent, "fire_cast")
		"storm_field":
			SfxManager.play(parent, "lightning_cast")
		"whirlwind":
			if hits > 0:
				SfxManager.play(parent, "heavy")
		"fan_of_knives":
			if hits > 0:
				SfxManager.play(parent, "crit_hit")
		"death_mark":
			SfxManager.play(parent, "crit_hit")
		"blade_flurry":
			if hits > 0:
				SfxManager.play(parent, "crit_hit")
		"divine_intervention":
			SfxManager.play(parent, "holy_buff")
		"earthquake":
			SfxManager.play(parent, "sk_earthquake")
			player._shake(0.4 + 0.1 * tier)
			if hits > 0:
				HitStop.trigger(player.get_tree(), 0.05)
		"iron_wall":
			SfxManager.play(parent, "sk_iron_wall")
		"war_cry":
			SfxManager.play(parent, "sk_war_cry")
			player._shake(0.15)
		"flame_cleave":
			SfxManager.play(parent, "sk_flame_cleave")
			if hits > 0:
				SfxManager.play(parent, "fire_impact")
			player._shake(0.2)
		"thunderstorm":
			SfxManager.play(parent, "sk_thunderstorm")
			player._shake(0.25)
		"frost_barrier":
			SfxManager.play(parent, "sk_frost_barrier")
			if hits > 0:
				SfxManager.play(parent, "ice_shatter")
		"arcane_barrage":
			SfxManager.play(parent, "sk_arcane_barrage")
			if hits > 0:
				SfxManager.play(parent, "crit_hit")
		"lava_blast":
			SfxManager.play(parent, "sk_lava_blast")
			if hits > 0:
				SfxManager.play(parent, "explosion_heavy")
			player._shake(0.3 + 0.1 * tier)
		"eviscerate":
			if result.has("center"):
				SfxManager.play(parent, "sk_eviscerate")
				if result.get("executed", false):
					HitStop.trigger(player.get_tree(), 0.05)
					player._shake(0.3)
		"shadow_clone":
			SfxManager.play(parent, "sk_shadow_clone")
		"backstab":
			if result.has("center"):
				SfxManager.play(parent, "sk_backstab")
				if tier >= 3:
					HitStop.trigger(player.get_tree(), 0.04)
		"poison_blade":
			SfxManager.play(parent, "sk_poison_blade")
		"guardian_angel":
			SfxManager.play(parent, "sk_guardian_angel")
		"purify":
			SfxManager.play(parent, "sk_purify")
			if hits > 0:
				SfxManager.play(parent, "explosion_heavy")
		"resurrection":
			SfxManager.play(parent, "sk_resurrection")
			if int(result.get("revived", 0)) > 0:
				player._shake(0.3)
		"holy_wrath":
			if result.has("center"):
				SfxManager.play(parent, "sk_holy_wrath")
				player._shake(0.25 + 0.1 * tier)
	SkillFx.play(parent, player, skill_id, result, ctx.origin, ctx.flat_facing(), tier, intensity)
	for zone: GroundZone in ctx.new_zones:
		if zone.anchor == null:
			var color: Color = Color(0.6, 0.45, 0.2, 0.3)
			match zone.kind:
				"flame": color = SkillVfx.FLAME_COLOR
				"frost": color = Color(0.5, 0.85, 1.0, 0.3)
				"smoke": color = Color(0.35, 0.3, 0.45, 0.45)
				"holy": color = Color(1.0, 0.9, 0.45, 0.3)
				"thunderstorm": color = Color(0.55, 0.65, 1.0, 0.3)
				"earthquake": color = Color(0.65, 0.5, 0.3, 0.35)
				"shadow": color = Color(0.5, 0.3, 0.8, 0.35)
			SkillVfx.ground_zone(parent, zone.a, zone.b, zone.half_width, zone.remaining, color, zone.kind)
	if skill_id in ["shield_bash", "charge", "shadow_step", "smoke_bomb", "whirlwind", "fan_of_knives",
			"blade_flurry", "execute", "flame_cleave", "eviscerate", "backstab", "poison_blade"]:
		SfxManager.play_whoosh(parent)  # 物理技能的挥舞声；法术类技能各自有施法音
	print_verbose("[Combat.Feedback] %s Lv%d (Tier%d) hits=%d damage=%.0f" % [skill_id, player.ability_system.get_level(skill_id),
			tier, hits, float(result.get("damage", 0.0))])
