extends RefCounted
## 注册顺序也是联机技能池索引。物理技能显式使用空元素。脚本文件名与 ID 一致。
const TIERS: Array[int] = [1, 3, 5, 8]
const DATA := {
	"shield_bash": {"summary": "举盾猛撞，击退前方的敌人", "hero": "iron_guard", "element": "", "tags": ["single", "cc"]},
	"whirlwind": {"summary": "旋风跟随移动，持续切割身边的敌人", "hero": "iron_guard", "element": "wind", "tags": ["aoe", "dot"], "intensity": 15.0},
	"taunt": {"summary": "把周围敌人拉到身前，方便集中攻击", "hero": "iron_guard", "element": "", "tags": ["cc", "defensive"]},
	"charge": {"summary": "向前冲锋，把沿途敌人撞向两侧", "hero": "iron_guard", "element": "fire", "tags": ["mobility", "single"]},
	"ground_slam": {"summary": "重击地面，伤害并减速周围敌人", "hero": "iron_guard", "element": "", "tags": ["aoe", "cc"]},
	"reflect_aura": {"summary": "减免受到的伤害，并反弹给攻击者", "hero": "iron_guard", "element": "", "tags": ["defensive"]},
	"earthquake": {"summary": "引发持续地震，减速并伤害范围内的敌人", "hero": "iron_guard", "element": "", "tags": ["aoe", "cc"]},
	"iron_wall": {"summary": "大幅减伤并反弹伤害", "hero": "iron_guard", "element": "", "tags": ["defensive", "cc"]},
	"war_cry": {"summary": "提升自己和附近队友的攻速与移速", "hero": "iron_guard", "element": "shadow", "tags": ["aoe", "support"]},
	"flame_cleave": {"summary": "向前挥砍，在地面留下持续燃烧的火带", "hero": "iron_guard", "element": "fire", "tags": ["aoe", "burst"]},
	"fireball": {"summary": "向最近的敌人发射火球，爆炸并点燃敌群", "hero": "elementalist", "element": "fire", "tags": ["single", "dot"]},
	"ice_lance": {"summary": "冰枪穿透并击退沿途敌人，可触发碎裂", "hero": "elementalist", "element": "ice", "tags": ["single", "cc"]},
	"frost_nova": {"summary": "释放寒气，伤害并大幅减速周围敌人", "hero": "elementalist", "element": "ice", "tags": ["aoe", "cc"], "intensity": 30.0},
	"chain_lightning": {"summary": "雷电在邻近敌人之间连续弹跳", "hero": "elementalist", "element": "lightning", "tags": ["chain", "burst"]},
	"meteor": {"summary": "短暂延迟后砸向目标区域，击退敌群", "hero": "elementalist", "element": "fire", "tags": ["aoe", "burst"], "intensity": 45.0},
	"storm_field": {"summary": "在脚下形成持续放电的区域", "hero": "elementalist", "element": "lightning", "tags": ["aoe", "dot"], "intensity": 15.0},
	"thunderstorm": {"summary": "召唤雷暴，持续打击区域内的敌人", "hero": "elementalist", "element": "lightning", "tags": ["aoe", "dot"]},
	"frost_barrier": {"summary": "获得护盾并冻伤周围敌人", "hero": "elementalist", "element": "ice", "tags": ["cc", "defensive"]},
	"arcane_barrage": {"summary": "连续发射多枚追击最近敌人的魔弹", "hero": "elementalist", "element": "", "tags": ["single", "burst"]},
	"lava_blast": {"summary": "喷发熔岩，灼烧周围敌人", "hero": "elementalist", "element": "fire", "tags": ["aoe", "dot"]},
	"shadow_step": {"summary": "闪到敌人身后突袭，优先瞄准强敌", "hero": "shadow_walker", "element": "shadow", "tags": ["mobility", "burst"]},
	"fan_of_knives": {"summary": "向敌群投出扇形飞刀", "hero": "shadow_walker", "element": "", "tags": ["aoe"]},
	"death_mark": {"summary": "标记生命最高的敌人，使其承受更多伤害", "hero": "shadow_walker", "element": "shadow", "tags": ["single", "burst"]},
	"blade_flurry": {"summary": "利刃随身环绕，持续切割近身敌人", "hero": "shadow_walker", "element": "", "tags": ["aoe", "burst"]},
	"smoke_bomb": {"summary": "短暂无敌，烟幕会减速并伤害敌人", "hero": "shadow_walker", "element": "shadow", "tags": ["cc", "defensive"]},
	"execute": {"summary": "重斩濒死或被标记的目标，造成三倍伤害", "hero": "shadow_walker", "element": "shadow", "tags": ["single", "burst"]},
	"eviscerate": {"summary": "重击近身敌人，对残血目标伤害翻倍", "hero": "shadow_walker", "element": "", "tags": ["single", "burst"]},
	"shadow_clone": {"summary": "召出随身分身，持续挥砍身边的敌人", "hero": "shadow_walker", "element": "shadow", "tags": ["summon", "aoe"]},
	"backstab": {"summary": "突袭最近的敌人，造成高额单体伤害", "hero": "shadow_walker", "element": "shadow", "tags": ["single", "burst"]},
	"poison_blade": {"summary": "向最近的敌人投掷毒刃，使其中毒", "hero": "shadow_walker", "element": "poison", "tags": ["single", "dot"]},
	"holy_nova": {"summary": "伤害周围敌人，同时治疗自己和队友", "hero": "cleric", "element": "holy", "tags": ["aoe", "support"]},
	"smite": {"summary": "光柱重击最近的敌群，可引爆燃烧", "hero": "cleric", "element": "holy", "tags": ["single", "burst"]},
	"sanctuary": {"summary": "展开圣域，治疗友军并减速和伤害敌人", "hero": "cleric", "element": "holy", "tags": ["aoe", "support"], "intensity": 10.0},
	"divine_shield": {"summary": "为自己和附近队友施加护盾", "hero": "cleric", "element": "holy", "tags": ["defensive", "support"]},
	"blessing": {"summary": "提高自己和附近队友的伤害与攻速", "hero": "cleric", "element": "holy", "tags": ["support"]},
	"divine_intervention": {"summary": "按最大生命比例治疗附近队友和自己", "hero": "cleric", "element": "holy", "tags": ["support", "burst"]},
	"guardian_angel": {"summary": "让范围内友军抵挡一次致命伤并回血", "hero": "cleric", "element": "holy", "tags": ["support", "defensive"]},
	"purify": {"summary": "净化友军异常状态并治疗，同时灼烧敌人", "hero": "cleric", "element": "holy", "tags": ["support", "aoe"]},
	"resurrection": {"summary": "复活倒地队友，无人倒地时改为全队加盾", "hero": "cleric", "element": "holy", "tags": ["support"]},
	"holy_wrath": {"summary": "重创最近的敌人，对精英造成额外伤害", "hero": "cleric", "element": "holy", "tags": ["single", "burst"]},
}


static func pool(hero: String) -> Array[String]:
	var ids: Array[String] = []
	for id: String in DATA:
		if DATA[id].hero == hero:
			ids.append(id)
	return ids
