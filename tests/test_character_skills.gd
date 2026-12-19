extends RefCounted
## 验证所有角色的技能池都能正常施放（冒烟测试）

class FakeTarget extends RefCounted:
	var global_position: Vector3
	var is_alive: bool = true
	var damage_taken: float = 0.0
	var status: StatusEffects = StatusEffects.new()

	func _init(pos: Vector3) -> void:
		global_position = pos

	func take_damage(amount: float) -> void:
		damage_taken += amount

	func apply_knockback(_impulse: Vector3) -> void:
		pass

	func apply_slow(_factor: float, _duration: float) -> void:
		pass


func _ctx(targets: Array) -> SkillContext:
	var ctx: SkillContext = SkillContext.new()
	ctx.origin = Vector3.ZERO
	ctx.facing = Vector3.FORWARD
	ctx.targets = targets
	ctx.damage_mult = 1.0
	ctx.area_mult = 1.0
	ctx.heal_mult = 1.0
	ctx.allies = []
	return ctx


func test_all_character_skills_castable() -> String:
	var chars: Dictionary = CharacterCatalog.CHARACTERS
	for char_id: String in chars:
		var skills: Array = chars[char_id].get("skills", [])
		for skill_id: String in skills:
			var skill: Skill = SkillFactory.create(skill_id)
			if skill == null:
				return "%s/%s: 工厂无法创建" % [char_id, skill_id]
			skill.set_level(1)
			var targets: Array = [FakeTarget.new(Vector3(5, 0, 0))]
			var result: Dictionary = skill.cast(_ctx(targets))
			if result == null:
				return "%s/%s: cast返回null" % [char_id, skill_id]
	return ""


func test_iron_guard_has_ten_skills() -> String:
	var skills: Array = CharacterCatalog.CHARACTERS.iron_guard.skills
	if skills.size() != 10:
		return "铁卫应有10个技能，实际%d" % skills.size()
	var expected: Array[String] = ["shield_bash", "whirlwind", "taunt", "charge",
			"ground_slam", "reflect_aura", "earthquake", "iron_wall", "war_cry", "flame_cleave"]
	for id: String in expected:
		if not id in skills:
			return "铁卫缺少技能: %s" % id
	return ""


func test_catalog_and_final_tier() -> String:
	var seen := {}
	for hero in CharacterCatalog.CHARACTERS:
		for id in CharacterCatalog.CHARACTERS[hero].skills:
			var data: Dictionary = Skill.Catalog.DATA[id]
			var skill := SkillFactory.create(id)
			if seen.has(id) or skill.skill_id != id or data.hero != hero or not data.has("element"):
				return "技能登记错误 " + id
			seen[id] = true
			if SkillSynergy.get_tags(id).is_empty():
				return "缺失协同 " + id
			for tag in SkillSynergy.get_tags(id):
				if not SkillSynergy.NAMES.has(tag):
					return "未知标签 " + tag
			for lv in [5, 7, 8, 9]:
				skill.set_level(lv)
				if skill.fully_evolved() != (lv >= 8):
					return "%s Lv%d 满段判定错误" % [id, lv]
	return "" if seen.size() == 40 and seen.size() == Skill.Catalog.DATA.size() else "技能数量错误"


func test_lightning_synergy_without_gear() -> String:
	var abilities := AbilitySystem.new()
	for id in ["chain_lightning", "thunderstorm", "storm_field"]:
		abilities.add_skill(SkillFactory.create(id))
	var ctx := _ctx([])
	preload("res://gameplay/actors/cast_modifiers.gd").prepare("thunderstorm", ctx, abilities, CharacterStats.new(900))
	# 三雷共鸣和雷暴组合各加一跳；两个范围标签叠加中共鸣。
	if ctx.chain_bonus != 2 or not is_equal_approx(ctx.damage_mult, 1.35 * 1.16):
		return "雷暴未触发三雷共鸣和范围协同"
	return ""


func test_recommendations_keep_choices() -> String:
	var abilities := AbilitySystem.new()
	abilities.add_skill(SkillFactory.create("shield_bash"))
	abilities.set_level("shield_bash", 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 351
	var choices := UpgradeSystem.roll_choices(abilities, CharacterStats.new(900), rng)
	var recommended := 0
	var skills := 0
	for choice in choices:
		if choice.type.begins_with("skill_"):
			skills += 1
		if choice.get("recommended", false):
			recommended += 1
			if not choice.type.begins_with("skill_"):
				return "错误推荐"
	return "" if choices.size() == 10 and recommended == mini(3, skills) else "升级选项数量错误"


func test_contact_prefers_crit_and_never_double_rolls() -> String:
	var ctx := _ctx([])
	var normal := FakeTarget.new(Vector3.LEFT)
	var heavy := FakeTarget.new(Vector3.RIGHT)
	var crit := FakeTarget.new(Vector3.FORWARD)
	ctx.hit(normal, 10.0)
	ctx.hit(heavy, 10.0, true)
	if ctx.contact_strength != 2 or ctx.contact_position != heavy.global_position:
		return "重击优先级错误"
	ctx.crit_chance = 1.0
	ctx.rng = RandomNumberGenerator.new()
	ctx.hit(crit, 10.0, true, 4.0)
	if ctx.crits != 1 or crit.damage_taken != 40 or ctx.contact_position != crit.global_position:
		return "必暴独立结算错误"
	return ""
