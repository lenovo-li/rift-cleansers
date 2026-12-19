extends RefCounted
## 注册顺序也是联机技能池索引。物理技能显式使用空元素。脚本文件名与 ID 一致。
const TIERS: Array[int] = [1, 3, 5, 8]
const DATA := {
	"shield_bash": {"hero": "iron_guard", "element": "", "tags": ["single", "cc"]},
	"whirlwind": {"hero": "iron_guard", "element": "wind", "tags": ["aoe", "dot"], "intensity": 15.0},
	"taunt": {"hero": "iron_guard", "element": "", "tags": ["cc", "defensive"]},
	"charge": {"hero": "iron_guard", "element": "fire", "tags": ["mobility", "single"]},
	"ground_slam": {"hero": "iron_guard", "element": "", "tags": ["aoe", "cc"]},
	"reflect_aura": {"hero": "iron_guard", "element": "", "tags": ["defensive"]},
	"earthquake": {"hero": "iron_guard", "element": "", "tags": ["aoe", "cc"]},
	"iron_wall": {"hero": "iron_guard", "element": "", "tags": ["defensive", "cc"]},
	"war_cry": {"hero": "iron_guard", "element": "shadow", "tags": ["aoe", "support"]},
	"flame_cleave": {"hero": "iron_guard", "element": "fire", "tags": ["aoe", "burst"]},
	"fireball": {"hero": "elementalist", "element": "fire", "tags": ["single", "dot"]},
	"ice_lance": {"hero": "elementalist", "element": "ice", "tags": ["single", "cc"]},
	"frost_nova": {"hero": "elementalist", "element": "ice", "tags": ["aoe", "cc"], "intensity": 30.0},
	"chain_lightning": {"hero": "elementalist", "element": "lightning", "tags": ["chain", "burst"]},
	"meteor": {"hero": "elementalist", "element": "fire", "tags": ["aoe", "burst"], "intensity": 45.0},
	"storm_field": {"hero": "elementalist", "element": "lightning", "tags": ["aoe", "dot"], "intensity": 15.0},
	"thunderstorm": {"hero": "elementalist", "element": "lightning", "tags": ["aoe", "dot"]},
	"frost_barrier": {"hero": "elementalist", "element": "ice", "tags": ["cc", "defensive"]},
	"arcane_barrage": {"hero": "elementalist", "element": "", "tags": ["single", "burst"]},
	"lava_blast": {"hero": "elementalist", "element": "fire", "tags": ["aoe", "dot"]},
	"shadow_step": {"hero": "shadow_walker", "element": "shadow", "tags": ["mobility", "burst"]},
	"fan_of_knives": {"hero": "shadow_walker", "element": "", "tags": ["aoe"]},
	"death_mark": {"hero": "shadow_walker", "element": "shadow", "tags": ["single", "burst"]},
	"blade_flurry": {"hero": "shadow_walker", "element": "", "tags": ["aoe", "burst"]},
	"smoke_bomb": {"hero": "shadow_walker", "element": "shadow", "tags": ["cc", "defensive"]},
	"execute": {"hero": "shadow_walker", "element": "shadow", "tags": ["single", "burst"]},
	"eviscerate": {"hero": "shadow_walker", "element": "", "tags": ["single", "burst"]},
	"shadow_clone": {"hero": "shadow_walker", "element": "shadow", "tags": ["summon", "aoe"]},
	"backstab": {"hero": "shadow_walker", "element": "shadow", "tags": ["single", "burst"]},
	"poison_blade": {"hero": "shadow_walker", "element": "poison", "tags": ["single", "dot"]},
	"holy_nova": {"hero": "cleric", "element": "holy", "tags": ["aoe", "support"]},
	"smite": {"hero": "cleric", "element": "holy", "tags": ["single", "burst"]},
	"sanctuary": {"hero": "cleric", "element": "holy", "tags": ["aoe", "support"], "intensity": 10.0},
	"divine_shield": {"hero": "cleric", "element": "holy", "tags": ["defensive", "support"]},
	"blessing": {"hero": "cleric", "element": "holy", "tags": ["support"]},
	"divine_intervention": {"hero": "cleric", "element": "holy", "tags": ["support", "burst"]},
	"guardian_angel": {"hero": "cleric", "element": "holy", "tags": ["support", "defensive"]},
	"purify": {"hero": "cleric", "element": "holy", "tags": ["support", "aoe"]},
	"resurrection": {"hero": "cleric", "element": "holy", "tags": ["support"]},
	"holy_wrath": {"hero": "cleric", "element": "holy", "tags": ["single", "burst"]},
}


static func pool(hero: String) -> Array[String]:
	var ids: Array[String] = []
	for id: String in DATA:
		if DATA[id].hero == hero:
			ids.append(id)
	return ids
