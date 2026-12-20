extends SceneTree
## 固定 30 帧巡检八种终结。用耐打的靶怪保持三次施法都有目标，不修改技能等级或伤害。
const ROUTES := [
	["shield_bash", "taunt", "whirlwind", "崩山"],
	["taunt", "shield_bash", "iron_wall", "不破城塞"],
	["fireball", "frost_nova", "ice_lance", "极夜"],
	["fireball", "frost_nova", "meteor", "日陨"],
	["shadow_step", "fan_of_knives", "execute", "蚀骨"],
	["shadow_step", "fan_of_knives", "death_mark", "追魂"],
	["holy_nova", "smite", "holy_wrath", "断罪"],
	["holy_nova", "smite", "sanctuary", "晨曦"],
]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Talents.enabled = false
	GameSession.simulation_seed = 351
	UiTheme.install(self)
	var count := 0
	var failed := false
	for route in ROUTES:
		NetConfig.character_id = Skill.Catalog.DATA[route[0]].hero
		var game := preload("res://scenes/game_scene.tscn").instantiate()
		game.auto_pick_upgrades = true
		game.record_runs = false
		root.add_child(game)
		current_scene = game
		var p: Node = game.get_node("PlayerM1")
		var spawner: Node = game.get_node("EnemySpawner")
		var hud: Node = game.get_node("UI")
		var label := Label.new()
		hud.add_child(label)
		label.position = Vector2(390, 80)
		label.size = Vector2(1140, 62)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 34)
		label.add_theme_color_override("font_color", Color("ffdf9c"))
		label.add_theme_constant_override("outline_size", 7)
		var names := PackedStringArray()
		for id in route.slice(0, 3):
			names.append(SkillFactory.display_name(id))
			if not p.ability_system.get_skill(id):
				p.ability_system.add_skill(SkillFactory.create(id))
		label.text = "    →    ".join(names)
		game.get_node("Camera")._zoom_target = 0.51
		p.auto_cast = false
		p.attack_timer = 99.0
		game._session.level_up.disconnect(game._on_level_up)
		for i in 12:
			var pos: Vector3 = p.global_position + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 12) * (3.0 if i % 2 == 0 else 5.0)
			var enemy: Enemy = spawner.spawn_enemy("zombie", [], pos, 0.2)
			enemy.current_health = 450
			enemy.max_health = 450
		for frame in 150:
			p.stats.health = p.stats.max_health
			game._hud._toast.hide()
			if frame in [16, 50, 84]:
				var i := [16, 50, 84].find(frame)
				var result: Dictionary = p.cast_skill(route[i], false)
				var info: Dictionary = result.get("combo", {})
				if info.get("depth", 0) != i + 1 or (i == 2 and info.label != route[3]):
					push_error("[Survive.Showcase] route=%s step=%d actual=%s" % [route, i, info])
					failed = true
				else:
					count += 1
					if i == 2:
						print("[Survive.Showcase] finish=", info.label)
			await process_frame
		game._music.stop()
		game.queue_free()
		await process_frame
	await create_timer(0.6, true, false, true).timeout
	print("[Survive.Showcase] casts=%d failed=%s" % [count, failed])
	quit(1 if failed or count != 24 else 0)
