extends SceneTree
## Render all four playable rigs in one frame for silhouette and material checks.
func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 600)
	root.content_scale_size = Vector2i(1920, 600)
	var out := "user://"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out)
	var bg := ColorRect.new()
	bg.size = Vector2(1920, 600)
	bg.color = Color("16212f")
	root.add_child(bg)
	var idx := 0
	for id in CharacterCatalog.ids():
		var view := preload("res://ui/menu_preview.gd").new()
		bg.add_child(view)
		view.position = Vector2(480 * idx, 20)
		view.select(id)
		if view._rig.parts.size() < 4:
			quit(1)
			return
		idx += 1
	for i in 24:
		await process_frame
	var err := root.get_texture().get_image().save_png(out.path_join("lineup.png"))
	print("[Art.Lineup] heroes=%d save=%d" % [idx, err])
	for view in bg.get_children():
		view.set_process(false)
		for child in view._view.get_children():
			if child is Camera3D:
				child.fov = 46
		var action: String = {"iron_guard": "bash", "shadow_walker": "swing",
				"cleric": "raise", "elementalist": "cast"}[view._id]
		view._rig.play(action)
		for step in (4 if action == "bash" else 10):
			view._rig.update(1.0 / 60.0, 0, 0, 0, 0)
	await process_frame
	await process_frame
	err |= root.get_texture().get_image().save_png(out.path_join("actions.png"))
	for view in bg.get_children():
		view._root.rotation.y = 2.74
		for i in 36:
			view._rig.update(1.0 / 60.0, i * 0.24, 1.0, 0, 0)
	await process_frame
	await process_frame
	err |= root.get_texture().get_image().save_png(out.path_join("mantles.png"))
	quit(0 if err == OK and idx == 4 else 1)
