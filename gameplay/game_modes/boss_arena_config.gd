class_name BossArenaConfig extends RefCounted
## Boss 竞技场模式配置（跨场景保留）

static var is_arena_mode: bool = false
static var selected_skills: Array[String] = []


static func reset() -> void:
	is_arena_mode = false
	selected_skills.clear()
