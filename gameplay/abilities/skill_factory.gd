class_name SkillFactory extends RefCounted
const Catalog = preload("res://gameplay/abilities/skill_catalog.gd")
## 无职业时保持原六格默认值。
static var SKILL_IDS: Array[String] = Catalog.pool("iron_guard").slice(0, 6)
static var _scripts := {}


static func create(skill_id: String) -> Skill:
	if not Catalog.DATA.has(skill_id):
		push_error("[Skills.Factory] 未注册技能 " + skill_id)
		return null
	if not _scripts.has(skill_id):
		var script := load("res://gameplay/abilities/%s.gd" % skill_id) as GDScript
		if script == null or not script.can_instantiate():
			push_error("[Skills.Factory] 无法加载 " + skill_id)
			return null
		_scripts[skill_id] = script
	return _scripts[skill_id].new() as Skill


static func display_name(skill_id: String) -> String:
	var s: Skill = create(skill_id)
	return s.display_name if s != null else skill_id
