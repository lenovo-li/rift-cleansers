class_name CharacterStats extends RefCounted
## 铁卫的战斗属性：生命、护盾、怒气、格挡，以及被动模块和装备带来的规则修改。
## 纯逻辑：由玩家节点持有并每帧 tick；便于单元测试和日后主机权威结算。

const BLOCK_CHANCE: float = 0.15
const RAGE_MAX: float = 100.0
const RAGE_PER_HIT_TAKEN: float = 8.0
const RAGE_PER_HIT_DEALT: float = 1.5
const RAGE_DECAY: float = 3.0  # 每秒
const REVENGE_DURATION: float = 5.0
const SPIKED_SHIELD_DAMAGE: float = 60.0
const LEECH_RATIO: float = 0.15
const BASE_DODGE_COOLDOWN: float = 3.0
const MAX_SHIELD: float = 200.0
const HEALTH_REGEN: float = 4.0  # 每秒
const SHIELD_CORE_INTERVAL: float = 4.0
const SHIELD_CORE_AMOUNT: float = 25.0

## 格挡率（天赋「堡垒」会提高）
var block_chance: float = BLOCK_CHANCE
var max_health: float = 1000.0
var health: float = 1000.0
var shield: float = 0.0
var rage: float = 0.0
var passives: Dictionary = {}   # passive_id -> true
var equipment: Dictionary = {}  # equipment_id -> quality (0-4)
var equipment_enhance: Dictionary = {}  # equipment_id -> enhance_level (legendary only)
var _quality_bonus: Dictionary = {}
var revenge_remaining: float = 0.0
var aura_remaining: float = 0.0
var aura_reflect: float = 0.0
var aura_reduction: float = 0.0
## 祝福（牧师）：限时伤害与攻速加成。
var blessing_remaining: float = 0.0
var blessing_bonus: float = 0.0
## 天赋：伤害倍率、每秒回复加成（开局由 Talents.apply 写入）。
var talent_damage_mult: float = 1.0
var regen_bonus: float = 0.0
## 装备：护盾核心计时、回光返照是否已用掉
var shield_core_timer: float = 0.0
var second_wind_used: bool = false
## 升级「属性加成」（文档 10 §7 STAT_BOOST）：永久移速/攻速/暴击加成
var bonus_move_speed: float = 0.0
var bonus_attack_speed: float = 0.0
var bonus_crit: float = 0.0
## 升级「装备强化」（EQUIPMENT_BUFF）：每层 → 每件装备 +3% 伤害、+2% 冷却缩减
var equipment_power: int = 0
## 战吼（铁卫）：限时攻速 / 移速 / 伤害加成
var war_cry_remaining: float = 0.0
var war_cry_attack_speed: float = 0.0
var war_cry_move_speed: float = 0.0
var war_cry_damage: float = 0.0
## 铁壁 8 段：光环反弹伤害时回复该比例的最大生命（每次受击）
var aura_heal_ratio: float = 0.0
## 守护天使：剩余秒数、触发时回复比例、触发后无敌秒数
var guardian_remaining: float = 0.0
var guardian_heal_ratio: float = 0.0
var guardian_invuln: float = 0.0


func set_guardian(duration: float, heal_ratio: float, invuln: float) -> void:
	guardian_remaining = maxf(guardian_remaining, duration)
	guardian_heal_ratio = maxf(guardian_heal_ratio, heal_ratio)
	guardian_invuln = maxf(guardian_invuln, invuln)


## 致命伤时触发守护：回复生命并消耗守护。返回触发后的无敌秒数；没有触发返回 -1。
func try_guardian() -> float:
	if health > 0.0 or guardian_remaining <= 0.0:
		return -1.0
	health = maxf(1.0, max_health * guardian_heal_ratio)
	guardian_remaining = 0.0
	guardian_heal_ratio = 0.0
	var invuln: float = guardian_invuln
	guardian_invuln = 0.0
	return invuln


func set_war_cry(duration: float, attack_speed: float, move_speed: float, damage: float) -> void:
	war_cry_remaining = maxf(war_cry_remaining, duration)
	war_cry_attack_speed = maxf(war_cry_attack_speed, attack_speed)
	war_cry_move_speed = maxf(war_cry_move_speed, move_speed)
	war_cry_damage = maxf(war_cry_damage, damage)


## 移速倍率：属性加成 + 战吼。
func move_speed_multiplier() -> float:
	var mult: float = 1.0 + bonus_move_speed + quality_bonus("move_speed")
	if war_cry_remaining > 0.0:
		mult *= 1.0 + war_cry_move_speed
	return mult


## 装备强化 + 装备品质带来的技能冷却倍率。
func equipment_cooldown_multiplier() -> float:
	return (1.0 - quality_bonus("cooldown")) / (1.0 + 0.02 * equipment_power * equipment.size())


## 回光返照：若本次伤害会致死且还没用过，保住 1 点生命并回复 30%。返回是否触发。
func try_second_wind() -> bool:
	if health > 0.0 or second_wind_used or not has_equipment("second_wind"):
		return false
	second_wind_used = true
	health = max_health * 0.3
	return true


func _init(p_max_health: float = 1000.0) -> void:
	max_health = p_max_health
	health = p_max_health


func has_passive(id: String) -> bool:
	return passives.has(id)


func has_equipment(id: String) -> bool:
	return equipment.has(id)


## 装备品质（0-4）
func equipment_quality(id: String) -> int:
	return int(equipment.get(id, 0))


## 装备强化等级（传说品质）
func equipment_enhance_level(id: String) -> int:
	return int(equipment_enhance.get(id, 0))


func add_passive(id: String) -> void:
	passives[id] = true


## 添加装备或升级品质/强化。initial_quality：首次拾取的品质。
func add_equipment(id: String, initial_quality: int = 0) -> void:
	if not equipment.has(id):
		# 首次获得：设置初始品质
		equipment[id] = clampi(initial_quality, 0, 4)
	else:
		# 重复拾取：升品质或强化
		var q: int = equipment_quality(id)
		if q < 4:
			# 品质未满：升品质（或取掉落品质和当前品质的较大值）
			equipment[id] = maxi(q + 1, initial_quality)
		else:
			# 传说品质：强化
			equipment_enhance[id] = equipment_enhance.get(id, 0) + 1
	refresh_quality_bonus()


## 缓存的品质加成（add_equipment / 联机同步装备后调用 refresh_quality_bonus 更新）
func quality_bonus(key: String) -> float:
	return float(_quality_bonus.get(key, 0.0))


func refresh_quality_bonus() -> void:
	_quality_bonus = equipment_quality_bonuses()


## 装备品质加成：按品质和强化等级计算全局属性加成
## 返回 {damage, cooldown, area, crit, move_speed}
func equipment_quality_bonuses() -> Dictionary:
	const QUALITY_DAMAGE: Array[float] = [0.0, 0.03, 0.06, 0.10, 0.15]  # 普通0、优秀+3%...传说+15%
	const QUALITY_CDR: Array[float] = [0.0, 0.0, 0.03, 0.05, 0.08]      # 稀有开始有冷却缩减
	const QUALITY_AREA: Array[float] = [0.0, 0.0, 0.0, 0.05, 0.08]      # 史诗开始有范围
	const QUALITY_CRIT: Array[float] = [0.0, 0.0, 0.0, 0.03, 0.05]      # 史诗开始有暴击
	const QUALITY_MOVE: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.05]       # 传说才有移速

	var damage: float = 0.0
	var cdr: float = 0.0
	var area: float = 0.0
	var crit: float = 0.0
	var move: float = 0.0

	for id: String in equipment:
		var q: int = equipment_quality(id)
		damage += QUALITY_DAMAGE[q]
		cdr += QUALITY_CDR[q]
		area += QUALITY_AREA[q]
		crit += QUALITY_CRIT[q]
		move += QUALITY_MOVE[q]

		# 传说品质的强化：每级 +2% 伤害、+1% 冷却缩减
		if q == 4:
			var enh: int = equipment_enhance_level(id)
			damage += float(enh) * 0.02
			cdr += float(enh) * 0.01

	return {
		"damage": damage,
		"cooldown": minf(cdr, 0.4),  # 冷却缩减上限 40%
		"area": area,
		"crit": crit,
		"move_speed": move,
	}


func is_alive() -> bool:
	return health > 0.0


func health_ratio() -> float:
	return health / max_health


## 输出伤害倍率：狂怒强化（怒气>80 +30%）、狂战头盔（生命<50% +40%），乘算。
func damage_multiplier() -> float:
	var mult: float = talent_damage_mult
	if blessing_remaining > 0.0:
		mult *= 1.0 + blessing_bonus
	if has_passive("rage_damage") and rage > 80.0:
		mult *= 1.3
	if has_equipment("berserker_helm") and health_ratio() < 0.5:
		mult *= 1.4
	if has_equipment("war_drum"):
		mult *= 1.15
	if has_equipment("glass_cannon"):
		mult *= 1.3
	if has_equipment("arcane_tome"):
		mult *= 1.2
	if war_cry_remaining > 0.0:
		mult *= 1.0 + war_cry_damage
	if equipment_power > 0:
		mult *= 1.0 + 0.03 * equipment_power * equipment.size()
	mult *= 1.0 + quality_bonus("damage")
	return mult


## 自动攻击间隔倍率：复仇（受击后 5 秒攻速 +20%）、祝福（攻速 +bonus）。
func attack_interval_multiplier() -> float:
	var speed: float = 1.2 if has_passive("revenge") and revenge_remaining > 0.0 else 1.0
	if blessing_remaining > 0.0:
		speed *= 1.0 + blessing_bonus
	if has_equipment("swift_gloves"):
		speed *= 1.25  # 间隔 -20% = 速度 ×1.25
	speed *= 1.0 + bonus_attack_speed
	if war_cry_remaining > 0.0:
		speed *= 1.0 + war_cry_attack_speed
	return 1.0 / speed


func set_blessing(duration: float, bonus: float) -> void:
	blessing_remaining = maxf(blessing_remaining, duration)
	blessing_bonus = maxf(blessing_bonus, bonus)


## 聚怪（嘲讽）范围倍率：集结 +30%。
func taunt_radius_multiplier() -> float:
	return 1.3 if has_passive("rally") else 1.0


## 受到伤害倍率：铁皮 -10%。
func damage_taken_multiplier() -> float:
	var mult: float = 1.0
	if has_equipment("iron_skin"):
		mult *= 0.9
	if has_equipment("fortress_plate"):
		mult *= 1.0 - 0.02 * floorf(rage / 10.0)
	return mult


## 闪避冷却：肾上腺注射 -30%。
func dodge_cooldown() -> float:
	return BASE_DODGE_COOLDOWN * (0.7 if has_equipment("adrenaline_injector") else 1.0)


func set_aura(duration: float, reflect: float, reduction: float) -> void:
	aura_remaining = duration
	aura_reflect = reflect
	aura_reduction = reduction


func add_shield(amount: float) -> void:
	shield = minf(MAX_SHIELD, shield + amount)


var recovered := 0.0
var damage_received := 0.0


func heal(amount: float) -> void:
	recovered += maxf(0, minf(amount, max_health - health))
	health = minf(max_health, health + amount)


## 结算一次受到的伤害。block_roll 取 [0,1)，小于格挡率则格挡（便于测试时注入）。
## 返回 {taken, blocked, reflect}：reflect 为应反弹给攻击者的伤害。
func receive_damage(amount: float, block_roll: float) -> Dictionary:
	var result: Dictionary = {"taken": 0.0, "blocked": false, "reflect": 0.0}
	if not is_alive():
		return result
	amount *= damage_taken_multiplier()
	if block_roll < block_chance:
		result.blocked = true
		if has_passive("block_recovery"):
			add_shield(10.0)
		if has_equipment("spiked_shield"):
			result.reflect += SPIKED_SHIELD_DAMAGE
		if has_equipment("vital_bulwark"):
			heal(max_health * 0.03)
		rage = minf(RAGE_MAX, rage + RAGE_PER_HIT_TAKEN)
		revenge_remaining = REVENGE_DURATION
		return result
	var incoming: float = amount
	if aura_remaining > 0.0:
		result.reflect += amount * aura_reflect
		incoming *= 1.0 - aura_reduction
		if aura_heal_ratio > 0.0:
			heal(max_health * aura_heal_ratio)
	if has_equipment("thorn_mail"):
		result.reflect += amount * 0.25
	var absorbed: float = minf(shield, incoming)
	shield -= absorbed
	incoming -= absorbed
	health = maxf(0.0, health - incoming)
	result.taken = incoming
	rage = minf(RAGE_MAX, rage + RAGE_PER_HIT_TAKEN)
	revenge_remaining = REVENGE_DURATION
	return result


## 造成伤害后的回调（命中数、总伤害）：积累怒气（狂怒印记 +50%）；汲取手套吸血 15%。返回治疗量。
func on_damage_dealt(hits: int, total_damage: float, melee: bool) -> float:
	var rage_gain: float = hits * RAGE_PER_HIT_DEALT
	if has_equipment("rage_sigil"):
		rage_gain *= 1.5
	rage = minf(RAGE_MAX, rage + rage_gain)
	if melee and has_equipment("leech_gauntlet") and total_damage > 0.0:
		var amount: float = total_damage * LEECH_RATIO
		var before: float = health
		heal(amount)
		return health - before
	return 0.0


## 击杀回调：战意徽章获得怒气。
func on_kill() -> void:
	if has_equipment("battle_badge"):
		rage = minf(RAGE_MAX, rage + 15.0)


func tick(delta: float) -> void:
	if is_alive():
		heal((HEALTH_REGEN + regen_bonus) * delta)
		if has_equipment("regen_ring"):
			heal(6.0 * delta)
		if has_equipment("shield_core"):
			shield_core_timer -= delta
			if shield_core_timer <= 0.0:
				shield_core_timer = SHIELD_CORE_INTERVAL
				add_shield(SHIELD_CORE_AMOUNT)
	rage = maxf(0.0, rage - RAGE_DECAY * delta)
	revenge_remaining = maxf(0.0, revenge_remaining - delta)
	aura_remaining = maxf(0.0, aura_remaining - delta)
	if aura_remaining <= 0.0:
		aura_heal_ratio = 0.0
	guardian_remaining = maxf(0.0, guardian_remaining - delta)
	if guardian_remaining <= 0.0:
		guardian_heal_ratio = 0.0
		guardian_invuln = 0.0
	war_cry_remaining = maxf(0.0, war_cry_remaining - delta)
	if war_cry_remaining <= 0.0:
		war_cry_attack_speed = 0.0
		war_cry_move_speed = 0.0
		war_cry_damage = 0.0
	blessing_remaining = maxf(0.0, blessing_remaining - delta)
	if blessing_remaining <= 0.0:
		blessing_bonus = 0.0
