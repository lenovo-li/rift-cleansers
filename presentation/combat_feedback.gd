extends RefCounted
## 只消费施法结果，不更改角色位移、属性或技能状态。

# Abilities without a damage event still have an audible moment of activation.
const ACTIVATIONS := ["taunt", "reflect_aura", "iron_wall", "war_cry", "frost_barrier",
	"smoke_bomb", "holy_nova", "sanctuary", "divine_shield", "blessing", "divine_intervention",
	"guardian_angel", "purify", "resurrection"]
const FLIGHTS := {"fireball": "fire", "ice_lance": "ice", "fan_of_knives": "knife"}


static func impact_delay(id: String, distance: float) -> float:
	if FLIGHTS.has(id):
		return distance / float(SkillVfx.MISSILE_SPEED[FLIGHTS[id]])
	if id == "arcane_barrage":
		return 0.73  # UniqueFx charge + first missile flight.
	return 0.0


static func play(player: CharacterBody3D, parent: Node, skill_id: String, result: Dictionary, ctx: SkillContext) -> void:
	var tier: int = int(result.get("tier", 1))
	var skill: Skill = player.ability_system.get_skill(skill_id)
	var intensity: float = skill.vfx_intensity() if skill != null else 1.0
	var hits: int = int(result.get("hits", 0))
	if ctx.contact_strength > 0:
		var flight: String = FLIGHTS.get(skill_id, "")
		var delay := impact_delay(skill_id, ctx.origin.distance_to(ctx.contact_position))
		SfxManager.impact(parent, "impact_" + skill_id, ctx.contact_position, delay, ctx.contact_strength == 3)
		if flight.is_empty() or ctx.contact_strength == 3:
			var element := Elements.of(skill_id)
			var color := Elements.color(element) if not element.is_empty() else Color("ffbd69")
			SkillVfx.contact(parent, ctx.origin, ctx.contact_position, ctx.contact_strength, color, flight)
	elif skill_id == "death_mark" and hits > 0:
		SfxManager.impact(parent, "impact_death_mark", result.marked[0], 0.0, false)
	elif skill_id in ACTIVATIONS:
		SfxManager.impact(parent, "impact_" + skill_id, ctx.origin, 0.07, false)
	var combo: Dictionary = result.get("combo", {}).duplicate()
	if combo.get("depth", 0) == 2:
		SfxManager.impact(parent, "chain_link", combo.point, 0.07, false)
	elif combo.get("depth", 0) == 3:
		SfxManager.impact(parent, SfxManager.ENDING_SOUNDS[combo.label], combo.point, 0.24, false)
	if skill_id != "meteor" or result.has("center"):
		var point := ctx.origin
		if skill_id in ["fireball", "arcane_barrage"] and not result.get("impacts", []).is_empty():
			point = result.impacts[0]
		elif skill_id == "death_mark" and hits > 0:
			point = result.marked[0]
		elif skill_id in ["shield_bash", "charge", "flame_cleave", "ice_lance", "shadow_step",
				"chain_lightning", "execute", "eviscerate", "backstab", "poison_blade", "smite", "holy_wrath"]:
			point = ctx.contact_position if ctx.contact_strength > 0 else ctx.origin
		if skill_id == "meteor":
			point = result.center
		var delay := float(result.delay) if skill_id == "meteor" else impact_delay(skill_id, ctx.origin.distance_to(point))
		var direction: Vector3 = result.get("aim", ctx.flat_facing())
		if skill_id in ["holy_nova", "guardian_angel", "resurrection", "blessing"]:
			direction = Vector3.FORWARD
		if skill_id == "charge":
			point = result.end_position
		if skill_id == "taunt":
			combo.extent = minf(8.0, float(result.radius) * 0.68)
		elif skill_id == "fan_of_knives":
			combo.extent = minf(8.0, float(result.radius) * 0.83)
			combo.angle = 2.0 * float(result.half_angle)
		SkillVfx.trace_cast(parent, skill_id, point, tier, delay, direction, combo)
	match skill_id:
		"shield_bash":
			if hits > 0:
				player._shake(0.2 + 0.05 * tier)
				HitStop.trigger(player.get_tree(), 0.03 + 0.005 * tier)
		"taunt":
			SfxManager.play(parent, "shield_up")
		"charge":
			if hits > 0:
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
		"ice_lance":
			SfxManager.play(parent, "ice_cast")
		"frost_nova":
			SfxManager.play(parent, "ice_shatter")
			player._shake(0.2)
		"chain_lightning":
			SfxManager.play(parent, "lightning_cast")
		"shadow_step":
			if result.get("path", []).size() >= 2:
				if hits > 0:
					HitStop.trigger(player.get_tree(), 0.03)
		"execute":
			if result.has("center"):
				if result.executed:
					HitStop.trigger(player.get_tree(), 0.06)
					player._shake(0.25 + (0.15 if tier >= 8 else 0.0))
		"smite":
			SfxManager.play(parent, "lightning_cast")
		"holy_nova":
			SfxManager.play(parent, "heal_cast")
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
			player._shake(0.2)
		"thunderstorm":
			SfxManager.play(parent, "sk_thunderstorm")
			player._shake(0.25)
		"frost_barrier":
			SfxManager.play(parent, "sk_frost_barrier")
		"arcane_barrage":
			SfxManager.play(parent, "sk_arcane_barrage")
		"lava_blast":
			SfxManager.play(parent, "sk_lava_blast")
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
