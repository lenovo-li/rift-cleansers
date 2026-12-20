extends RefCounted
## 每名玩家独立保存最近两次有效施法。只由主动施法推进，区域跳伤、装备回响均不进栈。
const Catalog = preload("res://gameplay/abilities/skill_catalog.gd")
const WINDOW := 5.0
# 所需印记、留下印记、招式特性。数字只在同一职业内有效。
const MOVES := {
	"shield_bash": [1, 0, "盾缘破甲"],
	"taunt": [0, 1, "聚怪削攻"],
	"whirlwind": [1, 1, "风眼牵引"],
	"charge": [0, 1, "冲锋火径"],
	"ground_slam": [1, 0, "余震滞足"],
	"reflect_aura": [1, 0, "反震推离"],
	"earthquake": [1, 1, "震源聚怪"],
	"iron_wall": [0, 0, "友军护盾"],
	"war_cry": [0, 0, "震慑破甲"],
	"flame_cleave": [0, 1, "灼伤削攻"],
	"fireball": [1, 0, "余烬溅射"],
	"frost_nova": [0, 1, "寒潮聚怪"],
	"ice_lance": [1, 1, "冰刺易伤"],
	"chain_lightning": [0, 1, "传导感电"],
	"meteor": [1, 0, "落点牵引"],
	"storm_field": [0, 0, "电场麻痹"],
	"thunderstorm": [1, 0, "雷云破防"],
	"frost_barrier": [0, 1, "寒甲推离"],
	"arcane_barrage": [1, 1, "魔弹感电"],
	"lava_blast": [0, 0, "熔岩滞足"],
	"shadow_step": [1, 0, "落点留印"],
	"fan_of_knives": [0, 1, "淬毒飞刀"],
	"death_mark": [1, 0, "缚影减速"],
	"blade_flurry": [0, 1, "刀锋淬毒"],
	"smoke_bomb": [1, 0, "烟幕削攻"],
	"execute": [1, 1, "斩杀散毒"],
	"eviscerate": [0, 1, "撕裂破甲"],
	"shadow_clone": [0, 0, "分身引敌"],
	"backstab": [0, 0, "断筋减速"],
	"poison_blade": [1, 1, "毒雾扩散"],
	"holy_nova": [1, 0, "圣光驱散敌群"],
	"smite": [0, 1, "裁决易伤"],
	"sanctuary": [1, 0, "圣域削攻"],
	"divine_shield": [1, 0, "护盾回春"],
	"blessing": [0, 0, "赐福加盾"],
	"divine_intervention": [0, 1, "神威震退"],
	"guardian_angel": [0, 0, "天使净缓"],
	"purify": [1, 1, "净火溅射"],
	"resurrection": [0, 1, "复苏驱敌"],
	"holy_wrath": [1, 1, "圣怒灼烧"],
}
# 印记、接招效果、终结技、终结效果。接招取上招印记，终结取末招印记。
const RUNES := {
	"iron_guard": [["坚守", "全队加盾", "不破城塞", "加盾并震退敌群"], ["战意", "聚拢敌群", "崩山", "重击并撕裂地面"]],
	"elementalist": [["余烬", "引燃目标", "日陨", "爆燃并铺火海"], ["霜印", "扩散感电", "极夜", "冰封并降下冰雨"]],
	"shadow_walker": [["暗印", "群体标记", "追魂", "追斩标记目标"], ["刃毒", "扩散剧毒", "蚀骨", "毒伤追击并续毒"]],
	"cleric": [["祈光", "治疗友军", "晨曦", "治疗并展开圣域"], ["天罚", "削弱敌群", "断罪", "圣击并转化护盾"]],
}

var first := ""
var last := ""
var remaining := 0.0
var point := Vector3.ZERO


static func rune(id: String, incoming := false) -> Array:
	return RUNES[Catalog.DATA[id].hero][MOVES[id][0 if incoming else 1]]


static func follows(a: String, b: String) -> bool:
	return a != b and a in MOVES and b in MOVES and Catalog.DATA[a].hero == Catalog.DATA[b].hero \
			and MOVES[a][1] == MOVES[b][0]


func accepts(id: String) -> bool:
	return remaining > 0.0 and first != id and follows(last, id)


func clear() -> void:
	if not last.is_empty():
		print_verbose("[Survive.Combo] reset last=%s remaining=%.2f" % [last, remaining])
	first = ""
	last = ""
	remaining = 0.0
	point = Vector3.ZERO


func tick(delta: float) -> void:
	if remaining > 0.0:
		remaining -= delta
		if remaining <= 0.0:
			clear()


# 单个快照整数，两个栏位各 3 位，剩余时间精度 0.1 秒。只同步 HUD，不回放伤害。
func snapshot(slots: Array) -> int:
	if last.is_empty():
		return 0
	return (slots.find(first) + 1) | ((slots.find(last) + 1) << 3) | (ceili(remaining * 10) << 6)


func restore(value: int, slots: Array) -> void:
	var i := (value & 7) - 1
	var j := ((value >> 3) & 7) - 1
	if j < 0 or j >= slots.size() or i >= slots.size() or (value >> 6) <= 0 or (i >= 0 and not follows(slots[i], slots[j])):
		clear()
		return
	first = slots[i] if i >= 0 else ""
	last = slots[j]
	remaining = minf(WINDOW, (value >> 6) * 0.1)


func resolve(id: String, ctx: SkillContext, result: Dictionary, level := 1) -> void:
	if id not in MOVES or result.is_empty():
		return
	# 空挥不吃印记，位移、辅助、布置区域在出手时即有效。
	if result.get("hits", 0) <= 0 and ctx.new_zones.is_empty() and ctx.new_strikes.is_empty() \
			and id not in ["charge", "reflect_aura", "iron_wall", "frost_barrier"] and "support" not in Catalog.DATA[id].tags:
		print_verbose("[Survive.Combo] miss id=%s" % id)
		return
	var depth := (2 if first.is_empty() else 3) if accepts(id) else 1
	var center: Vector3 = result.get("center", result.get("end_position", ctx.origin))
	if id == "death_mark":
		center = result.marked[0]
	elif id in ["fireball", "smite", "arcane_barrage", "ice_lance", "poison_blade", "chain_lightning", "shield_bash"] and ctx.contact_strength > 0:
		center = ctx.contact_position
	center.y = 0
	var tier := int(result.get("tier", 1))
	# 每一级都推进印记成长，跨进化点不回退，8 级后不再放大群体控制。
	var power := 1.0 + 0.06 * (mini(level, 8) - 1) + 0.06 * (tier - 1)
	var info := {"depth": depth, "point": center, "from": point if depth > 1 else ctx.origin,
			"label": MOVES[id][2], "rune": MOVES[id][1]}
	result.combo = info
	_signature(id, ctx, center, power, tier)
	if depth > 1:
		info.label = rune(last)[1]
		_link(ctx, center, rune(last)[0], power)
	if depth == 3:
		info.label = rune(id)[2]
		_finish(ctx, center, rune(id)[2], power, result)
		clear()
	else:
		first = last if depth == 2 else ""
		last = id
		point = center
		remaining = WINDOW
	print_verbose("[Survive.Combo] cast=%s depth=%d effect=%s" % [id, depth, info.label])


# 限制次生效果的目标数量，避免高密度怪潮里反应成本随总敌人数成倍增长。
static func _near(ctx: SkillContext, center: Vector3, radius: float, limit: int) -> Array:
	var targets := ctx.targets_in_radius(center, radius * minf(1.5, ctx.area_mult))
	if targets.size() > limit:
		targets.sort_custom(func(a, b): return center.distance_squared_to(a.global_position) < center.distance_squared_to(b.global_position))
		targets.resize(limit)
	return targets


static func _move_enemy(t: Variant, center: Vector3, force: float) -> void:
	if t.has_method("apply_knockback"):
		var offset: Vector3 = (t.global_position - center) * Vector3(1, 0, 1)
		t.apply_knockback(offset.normalized() * force)


static func _aid(ctx: SkillContext, shield: float, healing: float, radius := 9.0) -> void:
	for ally in ctx.allies_in_radius(ctx.origin, radius):
		if shield > 0:
			ally.stats.add_shield(shield * ctx.heal_mult)
		if healing > 0:
			ally.heal(healing * ctx.heal_mult)


static func _signature(id: String, ctx: SkillContext, center: Vector3, power: float, tier: int) -> void:
	# 5 级新星已结算强化击退，保留击退速度，避免被一级牵引覆盖。
	if tier >= 5 and id in ["frost_nova", "holy_nova"]:
		return
	match id:
		"charge":
			var trail := GroundZone.new(ctx.origin, center, 0.85, 8.0 * power * ctx.damage_mult, 1.6)
			trail.kind = "flame"
			ctx.new_zones.append(trail)
			return
		"iron_wall", "blessing":
			_aid(ctx, 12.0 * power, 0.0)
			return
		"divine_shield":
			_aid(ctx, 0.0, 10.0 * power)
			return
		"guardian_angel":
			for ally in ctx.allies_in_radius(ctx.origin, 9.0):
				if "status" in ally:
					ally.status.slow_remaining = 0.0
					ally.status.slow_factor = 0.0
			return
	var targets: Array
	if id in ["shield_bash", "ice_lance", "chain_lightning", "arcane_barrage", "fan_of_knives", "backstab", "eviscerate", "flame_cleave"]:
		targets = ctx.hit_log.slice(0, 6)
	else:
		targets = _near(ctx, center, 3.5, 6)
	for t in targets:
		if not is_instance_valid(t) or not t.is_alive:
			continue
		var st := Reactions.status_of(t)
		match id:
			"whirlwind", "earthquake", "meteor", "shadow_clone", "frost_nova":
				_move_enemy(t, center, -5.0 if id == "meteor" else -3.5)
			"reflect_aura", "frost_barrier", "holy_nova", "divine_intervention", "resurrection":
				_move_enemy(t, center, 6.0 if id == "resurrection" else 3.0)
			"ground_slam", "storm_field", "lava_blast", "death_mark", "backstab":
				ctx.slow(t, 0.85 if id == "ground_slam" else 0.45, 1.25 * power)
		if st == null:
			continue
		match id:
			"shield_bash", "war_cry", "ice_lance", "thunderstorm", "shadow_step", "eviscerate", "smite":
				st.apply_mark(0.12, 2.5 * power)
			"taunt", "flame_cleave", "smoke_bomb", "sanctuary":
				st.apply_weakened(0.18, 2.5 * power)
			"fireball", "purify", "holy_wrath":
				st.apply_burn(6.0 * power * ctx.damage_mult, 2.0, 8.0)
			"chain_lightning", "arcane_barrage":
				st.apply_shocked(2, 2.0 * power, 8.0)
			"fan_of_knives", "poison_blade", "blade_flurry", "execute":
				st.apply_poisoned(5.0 * power * ctx.damage_mult, 2.0, 0.25, 6.0)


static func _link(ctx: SkillContext, center: Vector3, token: String, power: float) -> void:
	match token:
		"坚守":
			_aid(ctx, 16.0 * power, 0.0, INF)
			return
		"祈光":
			_aid(ctx, 0.0, 18.0 * power)
			return
	for t in _near(ctx, center, 5.0, 8):
		if token == "战意":
			_move_enemy(t, center, -7.0 * power)
		var st := Reactions.status_of(t)
		if st == null:
			continue
		match token:
			"余烬": st.apply_burn(12.0 * power * ctx.damage_mult, 3.0, 24.0)
			"霜印": st.apply_shocked(3, 3.5 * power, 22.0)
			"暗印": st.apply_mark(0.25, 4.0 * power)
			"刃毒": st.apply_poisoned(10.0 * power * ctx.damage_mult, 3.0, 0.5, 25.0)
			"天罚": st.apply_weakened(0.3, 3.0 * power)


static func _finish(ctx: SkillContext, center: Vector3, title: String, power: float, result: Dictionary) -> void:
	var targets := _near(ctx, center, 5.5, 10)
	var field := GroundZone.new(center, center, 3.8, 12.0 * ctx.damage_mult * power, 2.1)
	match title:
		"不破城塞": _aid(ctx, 38.0 * power, 0.0)
		"崩山": field.kind = "earthquake"
		"日陨": field.kind = "flame"
		"极夜": field.kind = "frost"
		"晨曦":
			field.kind = "holy"
			field.heal_per_second = 12.0 * power * ctx.heal_mult
			_aid(ctx, 0.0, 16.0 * power)
		"断罪": _aid(ctx, minf(36.0, targets.size() * 8.0) * power, 0.0)
	if title in ["崩山", "日陨", "极夜", "晨曦"]:
		field.element = {"崩山": "", "日陨": "fire", "极夜": "ice", "晨曦": "holy"}[title]
		field.intensity = 12.0
		field.slow_factor = 0.45 if title in ["崩山", "极夜"] else 0.0
		field.slow_duration = 0.7
		ctx.new_zones.append(field)
	for t in targets:
		if not t.is_alive:
			continue
		var st := Reactions.status_of(t)
		var damage := 28.0
		match title:
			"不破城塞":
				_move_enemy(t, center, 9.0)
				continue
			"晨曦": continue
			"极夜":
				if st != null:
					st.apply_frozen(1.6 * float(t.freeze_resist if "freeze_resist" in t else 1.0))
				continue
			"追魂": damage = 66.0 if st != null and st.is_marked() else 20.0
			"蚀骨":
				if st != null:
					damage += minf(50.0, st.poisoned_dps * minf(2.0, st.poisoned_remaining))
					st.apply_poisoned(10.0 * power * ctx.damage_mult, 3.0)
			"断罪": damage = 42.0
		var dealt := ctx.hit(t, damage * power, title in ["日陨", "崩山"])
		result.damage = float(result.get("damage", 0.0)) + dealt
		result.hits = int(result.get("hits", 0)) + 1
