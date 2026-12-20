extends SceneTree
## Render each non-skill emblem plus swap, recommendation, evolution and new-skill cards.
var chosen_index := -1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := "user://"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out)
	UiTheme.install(self)
	var game := (load("res://scenes/game_scene.tscn") as PackedScene).instantiate()
	game.record_runs = false
	root.add_child(game)
	current_scene = game
	var panel: Control = game.get_node("UI/UpgradePanel")
	panel.chosen.disconnect(game._on_upgrade_chosen)
	for frame in 15:
		await process_frame
	panel.chosen.connect(func(_choice, index): chosen_index = index)
	var offers := []
	for id in ItemCatalog.PASSIVES:
		var data: Dictionary = ItemCatalog.PASSIVES[id]
		offers.append({"type":"passive", "id":id, "title":data.name, "desc":data.desc})
	for boost in UpgradeSystem.STAT_BOOSTS:
		offers.append({"type":"stat_boost", "id":boost.id, "title":boost.title, "desc":boost.desc})
	offers.append({"type":"equip_buff", "id":"power", "title":"装备强化 Lv2", "desc":"提升装备效果"})
	offers.append({"type":"heal", "id":"", "title":"治疗 200", "desc":"回复生命值"})
	offers.append({"type":"skill_up", "id":"ice_lance", "title":"冰枪 Lv2 → Lv3", "desc":"★ 进化到第 2 段  伤害 +10%  范围 +5%", "recommended":true})
	for page in 2:
		if page == 1:
			offers[0] = {"type":"skill_new", "id":"meteor", "title":"学习 陨石", "desc":"短暂延迟后砸向目标区域，击退敌群", "recommended":true}
			offers[1] = {"type":"skill_swap", "id":"frost_nova→chain_lightning", "title":"替换：冰霜新星 → 连锁闪电", "desc":"雷电在邻近敌人之间连续弹跳，继承原技能等级"}
		panel.pause_game = page == 1
		if page == 0:
			panel.show_remote(offers, 1, 2)
		else:
			panel.close()
			panel.roll_choices = func(): return offers
			panel.request()
		if paused != (page == 1):
			push_error("[Upgrade.Art] incorrect pause state")
			quit(1)
			return
		panel._set_focus(9)
		for i in 42:
			await process_frame
		for c in panel._cards:
			if not panel.get_global_rect().encloses(c.get_global_rect()):
				push_error("[Upgrade.Art] clipped " + str(c.get_global_rect()))
				quit(1)
				return
			if not c._art.visible and c._emblem.symbol not in c._emblem.KEYS:
				push_error("[Upgrade.Art] missing emblem " + c._emblem.symbol)
				quit(1)
				return
		var err := root.get_texture().get_image().save_png(out.path_join("cards%d.png" % page))
		print("[Upgrade.Art] page=%d cards=%d save=%d" % [page, panel._cards.size(), err])
		if err != OK:
			quit(1)
			return
	panel.close()
	panel.request()
	panel.open_tree()
	var tree: Control = panel._book
	var key := InputEventKey.new()
	key.pressed = true
	for code in [KEY_RIGHT, KEY_DOWN, KEY_RIGHT, KEY_DOWN, KEY_LEFT, KEY_UP]:
		key.keycode = code
		panel._unhandled_input(key)
	for frame in 6:
		await process_frame
	var ok: bool = tree.visible and paused and chosen_index == -1 and tree.columns[0].size() == 10
	ok = ok and UpgradeSystem.Chain.follows(tree.route[0], tree.route[1]) and UpgradeSystem.Chain.follows(tree.route[1], tree.route[2])
	var saved := root.get_texture().get_image().save_png(out.path_join("tree.png"))
	print("[Upgrade.Art] tree=", tree.route, " valid=", ok, " save=", saved)
	key.keycode = KEY_ESCAPE
	panel._unhandled_input(key)
	if not ok or saved != OK or tree.visible or not paused:
		quit(1)
		return
	panel.roll_choices = func(): return UpgradeSystem.roll_choices(game._player.ability_system, game._player.stats, game._rng)
	panel._on_refresh()
	for frame in 40:
		await process_frame
	root.get_texture().get_image().save_png(out.path_join("routes.png"))
	key.keycode = KEY_0
	key.pressed = true
	panel._unhandled_input(key)
	print("[Upgrade.Art] picked=", chosen_index)
	var valid := chosen_index == 9 and not panel.visible and not paused
	panel.open_tree()
	valid = valid and panel.visible and paused
	key.keycode = KEY_K
	panel._unhandled_input(key)
	valid = valid and not panel.visible and not paused
	print("[Upgrade.Art] standalone return=", valid)
	game._music.stop()
	game.queue_free()
	await process_frame
	await create_timer(0.6, true, false, true).timeout
	quit(0 if valid else 1)
