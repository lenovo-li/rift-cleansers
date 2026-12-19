extends RefCounted

## [slot, 名字, 位置, 朝向角, 生命, 最大生命, 护盾, 怒气, 倒地, 救援进度, 托管, 已确认输入序号,
##  闪避冷却, 光环剩余, 技能等级[6], 技能冷却[6], 角色 id]
static func players(players_by_slot: Dictionary) -> Array:
	var out: Array = []
	for slot: int in players_by_slot:
		var p: CharacterBody3D = players_by_slot[slot]
		var levels: PackedByteArray = PackedByteArray()
		var cds: PackedFloat32Array = PackedFloat32Array()
		for id: String in p.ability_system.pool():
			levels.append(p.ability_system.get_level(id))
			cds.append(p.ability_system.get_cooldown_remaining(id))
		out.append([slot, p.display_name, p.global_position, p.rotation.y, p.stats.health, p.stats.max_health,
			p.stats.shield, p.stats.rage, p.is_dead, p.revive_progress, p.ai_controlled, p.net_input_seq,
			p.dodge_cooldown_remaining, p.stats.aura_remaining, levels, cds, p.character_id,
			p.stats.bonus_move_speed, p.stats.bonus_attack_speed, p.stats.bonus_crit, p.stats.equipment_power,
			p.speed_mult()])
	return out


## [时间, 等级, 经验, 进行中, 击杀, 敌人数, Boss信息, {slot: [装备{id: 品质}, 被动, 强化{id: 等级}]}, 掉落物, 竞技场状态]
static func world(players_by_slot: Dictionary, scene: Node, session: GameSession, spawner: Node) -> Array:
	var loadouts: Dictionary = {}
	for slot: int in players_by_slot:
		var p: CharacterBody3D = players_by_slot[slot]
		loadouts[slot] = [p.stats.equipment, p.stats.passives.keys(), p.stats.equipment_enhance]

	# Boss竞技场状态（如果启用）
	var arena_stats: Dictionary = {}
	var arena_controller: Node = scene.get_node_or_null("BossArena")
	if arena_controller != null:
		var arena_mode: Node = arena_controller.get("arena_mode")
		if arena_mode != null:
			arena_stats = arena_mode.get_stats()

	return [session.get_game_time(), session.get_player_level(), session.get_player_exp(), session.is_running,
		spawner.kills, spawner.get_enemy_count(), spawner.get_boss_info(), loadouts, _pickups_state(scene.get_tree()), arena_stats]


static func _pickups_state(tree: SceneTree) -> Array:
	var out: Array = []
	for n: Node in tree.get_nodes_in_group("pickups"):
		out.append([n.get_instance_id(), n.kind, n.item_id, n.global_position, n.item_quality])
	return out
