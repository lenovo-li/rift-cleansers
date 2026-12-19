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
	quit(0 if err == OK and idx == 4 else 1)
