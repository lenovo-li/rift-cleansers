class_name UpgradeSystem extends RefCounted
## 升级选项：新技能 / 技能升级 / 技能替换 / 被动 / 属性加成 / 装备强化，无可选项时退回治疗。
## 选项格式：{type, id, title, desc, weight}
## type ∈ skill_new / skill_up / skill_swap / passive / stat_boost / equip_buff / heal

const CHOICE_COUNT: int = 10
const Chain = preload("res://gameplay/abilities/skill_chain.gd")
const Builds = preload("res://gameplay/progression/build_paths.gd")
## 十张卡的分配：上排固定给技能（3 张旧技能升级 + 2 张新技能/替换），下排给被动 / 属性 / 装备强化。
## 某类不够时互相补位；被动等全部抽完后再用剩余技能卡补满。
const SKILL_UP_SLOTS: int = 3
const SKILL_NEW_SLOTS: int = 2
const MAX_SKILL_CARDS: int = SKILL_UP_SLOTS + SKILL_NEW_SLOTS
## 每次升级可刷新几次
const REFRESH_COUNT: int = 2
const SKILL_TYPES: Array[String] = ["skill_up", "skill_new", "skill_swap", "skill_reset"]
const MAX_SKILLS: int = 6
const HEAL_AMOUNT: float = 200.0
const WEIGHT_SKILL_UP: float = 3.0
const WEIGHT_SKILL_NEW: float = 2.0
const WEIGHT_SKILL_SWAP: float = 1.5
const WEIGHT_PASSIVE: float = 1.5
const WEIGHT_STAT_BOOST: float = 1.2
const WEIGHT_EQUIP_BUFF: float = 1.0

const STAT_BOOSTS: Array[Dictionary] = [
	{"id": "move_speed", "title": "迅捷步伐", "desc": "移速 +15%", "value": 0.15},
	{"id": "attack_speed", "title": "急速打击", "desc": "攻速 +20%", "value": 0.20},
	{"id": "crit", "title": "致命精准", "desc": "暴击率 +8%", "value": 0.08},
]


static func roll_choices(abilities: AbilitySystem, stats: CharacterStats, rng: RandomNumberGenerator) -> Array[Dictionary]:
	var pool: Array[Dictionary] = []
	var owned: int = abilities.equipped.size()

	# 技能升级
	for id: String in abilities.equipped:
		var skill: Skill = abilities.get_skill(id)
		if skill != null and skill.level < skill.max_level:
			pool.append(_option("skill_up", id, "%s Lv%d → Lv%d" % [skill.display_name, skill.level, skill.level + 1],
					_tier_hint(skill, skill.level + 1), WEIGHT_SKILL_UP))

	# 新技能
	if owned < MAX_SKILLS:
		for id: String in abilities.pool():
			if abilities.get_skill(id) == null:
				pool.append(_option("skill_new", id, "学习 %s" % SkillFactory.display_name(id),
						_new_skill_desc(id), WEIGHT_SKILL_NEW))

	# 技能替换（满技能时）
	if owned >= MAX_SKILLS:
		for old_id: String in abilities.equipped:
			for new_id: String in abilities.pool():
				if abilities.get_skill(new_id) == null:
					pool.append(_option("skill_swap", "%s→%s" % [old_id, new_id],
							"替换：%s → %s" % [SkillFactory.display_name(old_id), SkillFactory.display_name(new_id)],
							_swap_desc(old_id, new_id), WEIGHT_SKILL_SWAP))

	# 被动
	for id: String in ItemCatalog.PASSIVES:
		if not stats.has_passive(id):
			var p: Dictionary = ItemCatalog.PASSIVES[id]
			pool.append(_option("passive", id, p.name, p.desc, WEIGHT_PASSIVE))

	# 属性加成
	for boost: Dictionary in STAT_BOOSTS:
		pool.append(_option("stat_boost", boost.id, boost.title, boost.desc, WEIGHT_STAT_BOOST))

	# 装备强化
	if stats.equipment.size() > 0:
		var current: int = stats.equipment_power
		var dmg_now: float = 1.0 + 0.03 * current * stats.equipment.size()
		var dmg_next: float = 1.0 + 0.03 * (current + 1) * stats.equipment.size()
		var cd_now: float = 1.0 / (1.0 + 0.02 * current * stats.equipment.size())
		var cd_next: float = 1.0 / (1.0 + 0.02 * (current + 1) * stats.equipment.size())
		pool.append(_option("equip_buff", "power", "装备强化 Lv%d" % (current + 1),
				"伤害 ×%.2f → ×%.2f，冷却 ×%.2f → ×%.2f" % [dmg_now, dmg_next, cd_now, cd_next],
				WEIGHT_EQUIP_BUFF))

	if pool.is_empty():
		return [_option("heal", "", "治疗 %d" % int(HEAL_AMOUNT), "无可升级选项", 1.0)]

	# 按类型分池：旧技能升级 / 新技能（含替换）/ 其他
	var up_pool: Array[Dictionary] = []
	var new_pool: Array[Dictionary] = []
	var other_pool: Array[Dictionary] = []
	for o: Dictionary in pool:
		if o.type == "skill_up":
			up_pool.append(o)
		elif SKILL_TYPES.has(o.type):
			new_pool.append(o)
		else:
			other_pool.append(o)
	# 技能区（上排）：先保底 3 张升级 + 2 张新技能，一类不够由另一类补到 5 张
	var skills: Array[Dictionary] = []
	skills.append_array(_pick_many(up_pool, SKILL_UP_SLOTS, rng))
	# 优先保证至少一张能直接接在现有两招后的新技能，换招先扣除被替换者。
	var finishers: Array[Dictionary] = []
	for choice in new_pool:
		if not route_for(choice, abilities.equipped).is_empty():
			finishers.append(choice)
	if not finishers.is_empty():
		var pick := finishers[rng.randi_range(0, finishers.size() - 1)]
		skills.append(pick)
		new_pool.erase(pick)
	skills.append_array(_pick_many(new_pool, SKILL_NEW_SLOTS - mini(1, finishers.size()), rng))
	skills.append_array(_pick_many(up_pool, MAX_SKILL_CARDS - skills.size(), rng))
	skills.append_array(_pick_many(new_pool, MAX_SKILL_CARDS - skills.size(), rng))
	# 其他区（下排）：被动 / 属性 / 装备强化，不够再用剩下的技能卡补
	var others: Array[Dictionary] = _pick_many(other_pool, CHOICE_COUNT - skills.size(), rng)
	var leftover: Array[Dictionary] = up_pool + new_pool
	others.append_array(_pick_many(leftover, CHOICE_COUNT - skills.size() - others.size(), rng))
	_shuffle(skills, rng)
	_shuffle(others, rng)
	var result: Array[Dictionary] = skills + others

	if result.is_empty():
		result.append(_option("heal", "", "治疗 %d" % int(HEAL_AMOUNT), "", 1.0))

	for option in result:
		option["path_hint"] = Builds.hint(option, abilities.equipped)
		if option.type in SKILL_TYPES:
			var id := str(option.id).split("→")[-1]
			var route := route_for(option, abilities.equipped)
			if not route.is_empty():
				option["combo_hint"] = "%s → %s → %s" % [SkillFactory.display_name(route[0]), SkillFactory.display_name(route[1]), Chain.rune(id)[2]]
			else:
				option["combo_hint"] = "接%s  ·  留%s" % [Chain.rune(id, true)[0], Chain.rune(id)[0]]
	_recommend(result, abilities)
	return result


static func route_for(option: Dictionary, equipped: Array) -> Array:
	var parts := str(option.id).split("→")
	var id := parts[-1]
	for a in equipped:
		if a == id or (parts.size() == 2 and a == parts[0]):
			continue
		for b in equipped:
			if parts.size() == 2 and b == parts[0]:
				continue
			if Chain.follows(a, b) and Chain.follows(b, id):
				return [a, b, id]
	return []


## 仅打标，不改变抽取权重、顺序或快捷键。优先凑成流派和跨过进化阈值。
static func _recommend(options: Array[Dictionary], abilities: AbilitySystem) -> void:
	var scores := {}
	for i in options.size():
		var option := options[i]
		if option.type not in ["skill_up", "skill_new", "skill_swap"]:
			continue
		var parts := str(option.id).split("→")
		var id := parts[-1]
		var owned := abilities.equipped.duplicate()
		if parts.size() == 2:
			owned.erase(parts[0])
		var score := 1
		if option.type != "skill_up" and not route_for(option, abilities.equipped).is_empty():
			score += 7
		if option.type == "skill_up":
			var skill := abilities.get_skill(id)
			score += 4 if skill.level + 1 in skill.get_tier_thresholds() else 1
			owned.erase(id)
		for path in Builds.PATHS:
			if (path[1] == id and path[2] in owned) or (path[2] == id and path[1] in owned):
				score += 6
		for other in owned:
			if not Elements.of(id).is_empty() and Elements.of(id) == Elements.of(other):
				score += 1
		scores[i] = score
	for n in mini(3, scores.size()):
		var best: int = scores.find_key(scores.values().max())
		options[best]["recommended"] = true
		scores.erase(best)


static func _shuffle(arr: Array[Dictionary], rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Dictionary = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


static func apply(choice: Dictionary, abilities: AbilitySystem, stats: CharacterStats) -> bool:
	match choice.type:
		"skill_new":
			var skill: Skill = SkillFactory.create(choice.id)
			if skill == null or abilities.equipped.size() >= MAX_SKILLS or abilities.get_skill(choice.id) != null:
				return false
			abilities.add_skill(skill)
			return true
		"skill_up":
			var skill: Skill = abilities.get_skill(choice.id)
			if skill == null or skill.level >= skill.max_level:
				return false
			skill.set_level(skill.level + 1)
			return true
		"skill_swap":
			var parts: PackedStringArray = choice.id.split("→")
			if parts.size() != 2:
				return false
			var old_id: String = parts[0]
			var new_id: String = parts[1]
			var old_skill: Skill = abilities.get_skill(old_id)
			if old_skill == null or abilities.get_skill(new_id) != null:
				return false
			var old_level: int = old_skill.level
			var new_skill: Skill = SkillFactory.create(new_id)
			if new_skill == null:
				return false
			new_skill.set_level(old_level)  # 继承旧技能等级
			abilities.replace_skill(old_id, new_skill)
			return true
		"passive":
			stats.add_passive(choice.id)
			return true
		"stat_boost":
			for boost: Dictionary in STAT_BOOSTS:
				if boost.id == choice.id:
					match choice.id:
						"move_speed": stats.bonus_move_speed += boost.value
						"attack_speed": stats.bonus_attack_speed += boost.value
						"crit": stats.bonus_crit += boost.value
					return true
			return false
		"equip_buff":
			stats.equipment_power += 1
			return true
		"heal":
			stats.heal(HEAL_AMOUNT)
			return true
	return false


static func _option(type: String, id: String, title: String, desc: String, weight: float) -> Dictionary:
	return {"type": type, "id": id, "title": title, "desc": desc, "weight": weight}


static func _tier_hint(skill: Skill, next_level: int) -> String:
	var hints: PackedStringArray = []
	if next_level in skill.get_tier_thresholds():
		hints.append("★ 进化到第 %d 段" % (skill.get_tier_thresholds().find(next_level) + 1))
	else:
		hints.append(str(Chain.MOVES[skill.skill_id][2]))
	hints.append("范围 +5%")
	if next_level > 8 and next_level % 2 == 0:
		hints.append("✦ 特效增强")
	if next_level % 10 == 0:
		hints.append("✧ 里程碑爆发")
	return "  ".join(hints)


static func _new_skill_desc(skill_id: String) -> String:
	var elem: String = Elements.of(skill_id)
	var summary: String = Skill.Catalog.DATA[skill_id].summary
	return "%s\n%s" % [summary, Elements.display_name(elem) if not elem.is_empty() else "物理"]


static func _swap_desc(old_id: String, new_id: String) -> String:
	return "%s\n继承原技能等级" % Skill.Catalog.DATA[new_id].summary


## 按权重不放回地抽 count 个（会从 pool 中移除）。
static func _pick_many(pool: Array[Dictionary], count: int, rng: RandomNumberGenerator) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	while out.size() < count and not pool.is_empty():
		var idx: int = _weighted_pick(pool, rng)
		out.append(pool[idx])
		pool.remove_at(idx)
	return out


static func _weighted_pick(pool: Array[Dictionary], rng: RandomNumberGenerator) -> int:
	var total: float = 0.0
	for o: Dictionary in pool:
		total += float(o.weight)
	var r: float = rng.randf() * total
	for i in pool.size():
		r -= float(pool[i].weight)
		if r <= 0.0:
			return i
	return pool.size() - 1
