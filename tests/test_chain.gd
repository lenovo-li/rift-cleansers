extends RefCounted

const FakeTarget = preload("res://tests/test_character_skills.gd").FakeTarget


func _ctx(targets: Array) -> SkillContext:
	var ctx := SkillContext.new()
	ctx.targets = targets
	return ctx

const Chain = preload("res://gameplay/abilities/skill_chain.gd")
const FakeFriend = preload("res://tests/test_new_characters.gd").FakeAlly


func _cast(system: AbilitySystem, id: String) -> Dictionary:
	var ctx := _ctx([FakeTarget.new(Vector3.FORWARD), FakeTarget.new(Vector3.FORWARD * 2)])
	ctx.allies = [FakeFriend.new(Vector3.ZERO, 500.0)]
	return system.cast(id, ctx)


func test_tree_all_triples() -> String:
	var total := 0
	var endings := {}
	var roles := [{}, {}, {}]
	for hero in CharacterCatalog.CHARACTERS.values():
		if not Chain.follows(hero.starting[0], hero.starting[1]):
			return "起始技能无法连招"
		for a in hero.skills:
			for b in hero.skills:
				if not Chain.follows(a, b):
					continue
				for c in hero.skills:
					if a == c or not Chain.follows(b, c):
						continue
					var system := AbilitySystem.new()
					for id in [a, b, c]:
						system.add_skill(SkillFactory.create(id))
					for i in 3:
						var id: String = system.slot_id(i)
						var result := _cast(system, id)
						if result.get("combo", {}).get("depth", 0) != i + 1:
							return "连招失败 %s / %s" % [system.equipped, id]
						roles[i][id] = true
						if i == 2:
							endings[result.combo.label] = true
					if system.chain.remaining > 0.0:
						return "终结后未清空"
					total += 1
	print("[Survive.Combo] triples=%d finishers=%d" % [total, endings.size()])
	for role in roles:
		if role.size() != 40:
			return "存在无法参与某一段的技能"
	return "" if endings.size() == 8 else "无法触发全部终结"


func test_chain_lifecycle() -> String:
	var system := AbilitySystem.new()
	for id in ["fireball", "frost_nova", "meteor", "ice_lance"]:
		system.add_skill(SkillFactory.create(id))
	_cast(system, "fireball")
	if not _cast(system, "fireball").is_empty():
		return "冷却未阻止重复起手"
	system.cast("ice_lance", SkillContext.new())
	if system.chain.last != "fireball":
		return "空挥消耗了印记"
	_cast(system, "frost_nova")
	var mirror := Chain.new()
	mirror.restore(system.chain.snapshot(system.equipped), system.equipped)
	if mirror.accepts("fireball") or not mirror.accepts("meteor") or mirror.first != "fireball":
		return "快照状态不一致或允许重复技能"
	system.replace_skill("fireball", SkillFactory.create("storm_field"))
	if system.chain.remaining != 0:
		return "换下起手后仍能终结"
	_cast(system, "storm_field")
	system.tick(Chain.WINDOW + 0.1, [])
	if not system.chain.last.is_empty():
		return "连招超时未清空"
	return "" if not Chain.follows("fireball", "taunt") else "跨职业连招"


func test_combo_effects() -> String:
	var chain := Chain.new()
	var target := FakeTarget.new(Vector3.FORWARD)
	var ctx := _ctx([target])
	var ally := FakeFriend.new(Vector3.ZERO)
	ctx.allies = [ally]
	chain.resolve("shield_bash", ctx, {"hits": 1})
	chain.resolve("taunt", ctx, {"hits": 1})
	if ally.stats.shield <= 0 or not target.status.is_weakened():
		return "聚怪削攻或坚守没有生效"
	chain.resolve("whirlwind", ctx, {"hits": 1})
	if target.damage_taken <= 0 or ctx.new_zones.is_empty() or ctx.new_zones[0].kind != "earthquake":
		return "崩山没有产生重击与地震"
	chain.resolve("fireball", ctx, {"hits": 1})
	chain.resolve("frost_nova", ctx, {"hits": 1})
	chain.resolve("ice_lance", ctx, {"hits": 1})
	if not target.status.is_frozen() or not target.status.is_shocked() or target.status.burn_remaining <= 0:
		return "元素连锁状态异常"
	return ""
