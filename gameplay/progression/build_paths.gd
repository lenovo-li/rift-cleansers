extends RefCounted
## 流派效果只作用于配对技能，替换技能立即重新计算，不写入永久属性。
const PATHS := [
	["壁垒", "shield_bash", "iron_wall", "area_mult", 1.20, "范围 +20%"],
	["风暴之眼", "whirlwind", "taunt", "area_mult", 1.15, "范围 +15%"],
	["地裂", "ground_slam", "earthquake", "damage_mult", 1.20, "伤害 +20%"],
	["熔核", "fireball", "meteor", "damage_mult", 1.18, "伤害 +18%"],
	["极寒", "ice_lance", "frost_nova", "cc_mult", 1.25, "控制时间 +25%"],
	["雷暴", "chain_lightning", "thunderstorm", "chain_bonus", 1, "闪电连锁 +1"],
	["收割", "death_mark", "execute", "crit_chance", 0.12, "暴击率 +12%"],
	["幻影", "shadow_step", "backstab", "damage_mult", 1.22, "伤害 +22%"],
	["刀阵", "blade_flurry", "fan_of_knives", "area_mult", 1.18, "范围 +18%"],
	["恩泽", "holy_nova", "sanctuary", "heal_mult", 1.25, "治疗 +25%"],
	["审判", "smite", "holy_wrath", "damage_mult", 1.22, "伤害 +22%"],
	["庇护", "divine_shield", "blessing", "area_mult", 1.20, "范围 +20%"],
]


static func active(path: Array, skills: Array) -> bool:
	return path[1] in skills and path[2] in skills


static func apply(id: String, skills: Array, ctx: SkillContext) -> void:
	for path: Array in PATHS:
		if (id == path[1] or id == path[2]) and active(path, skills):
			var key: String = path[3]
			if key.ends_with("_mult"):
				ctx[key] *= path[4]
			else:
				ctx[key] += path[4]


static func hint(choice: Dictionary, skills: Array) -> String:
	if not choice.type in ["skill_up", "skill_new", "skill_swap"]:
		return ""
	var pair := str(choice.id).split("→")
	var id := pair[-1]
	for path: Array in PATHS:
		if id == path[1] or id == path[2]:
			var partner: String = path[2] if id == path[1] else path[1]
			if partner in skills and not (pair.size() == 2 and pair[0] == partner):
				return "%s · %s" % [path[0], path[5]]
			return "%s · 搭配%s" % [path[0], SkillFactory.display_name(partner)]
	return ""
