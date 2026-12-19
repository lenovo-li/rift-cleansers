extends SceneTree
## 发布相关界面截图（需要真实渲染）：godot --path . --script res://tests/release_showcase.gd -- --out=C:/tmp/rel
## 主菜单、设置面板、关于与许可证、成就面板，以及游戏内画质低 / 高对比。

var _out: String = "user://release_shots"
var _map_id := MapCatalog.DEFAULT_ID
var _step: int = 0
var _t: float = 0.0
var _node: Node = null


func _init() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--map="):
			_map_id = arg.get_slice("=", 1)
		if arg.begins_with("--out="):
			_out = arg.get_slice("=", 1)
	DirAccess.make_dir_recursive_absolute(_out)
	SaveData.reset("user://release_showcase_save.json")  # 不动玩家存档
	Talents.enabled = false
	_load("res://scenes/menu.tscn")


func _load(path: String) -> void:
	if _node != null:
		_node.queue_free()
	_node = (load(path) as PackedScene).instantiate()
	if "record_runs" in _node:
		_node.auto_pick_upgrades = true
		_node.record_runs = false
	root.add_child(_node)
	current_scene = _node


func _shot(name: String) -> void:
	root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_out, name])
	print("[shot] %s" % name)


func _overlay(panel: Control, name: String) -> void:
	_node.add_child(panel)
	await create_timer(0.6).timeout
	_shot(name)
	panel.queue_free()


func _overlay_lan() -> void:
	await create_timer(0.4).timeout
	_shot("lan")
	_node._select_mode(0)
	_node._select_connection(0)


func _process(delta: float) -> bool:
	_t += delta
	if _t < 1.0 or _step < 0:
		return false
	_t = 0.0
	match _step:
		0:
			_shot("menu")
			_node._select_mode(1)
			_node._select_connection(2)
			_overlay_lan()
		1: _overlay(SettingsPanel.new(), "settings")
		2: _overlay(LicensesPanel.new(), "licenses")
		3:
			SaveData.data().achievements["first_win"] = "2026-10-01"
			_overlay(AchievementsPanel.new(), "achievements")
		4:
			NetConfig.map_id = _map_id
			Settings.data().quality = Settings.QUALITY_LOW
			_load("res://scenes/game_scene.tscn")
		6:
			print("[q] low shadow=", _node.get_node("Sun").shadow_enabled, " q=", Settings.quality())
			_shot("game_low")
		7: Settings.set_value("quality", Settings.QUALITY_HIGH)
		8:
			print("[q] high shadow=", _node.get_node("Sun").shadow_enabled, " q=", Settings.quality())
			_shot("game_high")
			var blast := preload("res://gameplay/actors/delayed_blast.gd").new()
			blast.setup(3.3, 0, 1.6, "preview")
			blast.position.x = 4.8
			blast.visual_only = true
			_node.add_child(blast)
			var hazard := preload("res://gameplay/actors/hazard_zone.gd").new()
			hazard.position.x = -5
			hazard.visual_only = true
			_node.add_child(hazard)
		9:
			_shot("danger")
			var deck := HBoxContainer.new()
			deck.add_theme_constant_override("separation", 24)
			_node.add_child(deck)
			for id: String in ["shield_bash", "whirlwind", "charge"]:
				var card := preload("res://ui/upgrade_card.gd").new()
				deck.add_child(card)
				var skill: Skill = SkillFactory.create(id)
				card.set_choice({"type": "skill_new", "id": id, "title": skill.display_name,
						"desc": UpgradeSystem._new_skill_desc(id)}, deck.get_child_count() - 1)
			deck.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		10:
			_shot("upgrade")
			SaveData.reset()
			DirAccess.remove_absolute(ProjectSettings.globalize_path("user://release_showcase_save.json"))
			_step = -2
			_shutdown()
	_step += 1
	return false

func _shutdown() -> void:
	_node._music.stop()
	_node.queue_free()
	await process_frame
	await create_timer(0.6, true, false, true).timeout
	print("[shot] released")
	quit()
