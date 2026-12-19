extends Control
## 主菜单：单人 / 创建房间 / 加入房间（局域网 IP）。命令行带 --host / --join= 时直接进入游戏。

const GAME_SCENE: String = "res://scenes/game_scene.tscn"

var _name_edit: LineEdit
var _char_buttons: Array[Button] = []
var _map_buttons: Array[Button] = []
var _desc: Label
var _addr_edit: LineEdit
var _port_edit: LineEdit
var _status: Label
var _single_btn: Button
var _backdrop := ShaderMaterial.new()
var _preview: SubViewportContainer
var _guide: Label
var _arena := false
var _transport := 0
var _modes: Array[Button] = []
var _connections: Array[Button] = []
var _network: VBoxContainer


func _ready() -> void:
	CrashReporter.install(get_tree())
	UiTheme.install(get_tree())
	Settings.apply()
	if NetConfig.parse_cmdline():
		_start.call_deferred()
		return
	NetConfig.reset()
	preload("res://presentation/music_manager.gd").cue(self, "res://assets/audio/music/menu.ogg", true, -14.0)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg: ColorRect = ColorRect.new()
	bg.color = Color(0.08, 0.09, 0.12)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.shader = preload("res://presentation/shaders/menu_rift.gdshader")
	bg.material = _backdrop
	add_child(bg)
	_preview = preload("res://ui/menu_preview.gd").new()
	add_child(_preview)
	_preview.size = Vector2(480, 560)
	_guide = Label.new()
	add_child(_guide)
	_guide.size = Vector2(410, 460)
	_guide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_guide.add_theme_font_size_override("font_size", 21)
	_guide.add_theme_color_override("font_color", Color("d2dfed"))
	resized.connect(_layout_sides)
	_layout_sides()
	var box: VBoxContainer = VBoxContainer.new()
	box.anchor_left = 0.5
	box.anchor_right = 0.5
	box.anchor_top = 0.5
	box.anchor_bottom = 0.5
	box.offset_left = -320
	box.offset_right = 320
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.add_theme_constant_override("separation", 8)
	add_child(box)
	var title: Label = Label.new()
	title.text = "裂界清扫者"
	title.add_theme_font_size_override("font_size", 48)  # 像素字体取 12 的倍数最清晰
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	_modes = _selector(box, ["生存挑战", "首领竞技场"], _select_mode)
	var char_row: HBoxContainer = HBoxContainer.new()
	char_row.add_theme_constant_override("separation", 8)
	box.add_child(char_row)
	var char_label: Label = Label.new()
	char_label.text = "角色"
	char_label.custom_minimum_size.x = 80
	char_row.add_child(char_label)
	for id: String in CharacterCatalog.ids():
		var btn: Button = Button.new()
		btn.text = CharacterCatalog.get_def(id).name
		btn.custom_minimum_size = Vector2(110, 46)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(_on_char_select.bind(id))
		char_row.add_child(btn)
		_char_buttons.append(btn)
	var map_row: HBoxContainer = HBoxContainer.new()
	map_row.add_theme_constant_override("separation", 8)
	box.add_child(map_row)
	var map_label: Label = Label.new()
	map_label.text = "地图"
	map_label.custom_minimum_size.x = 80
	map_row.add_child(map_label)
	for id: String in MapCatalog.ids():
		var btn: Button = Button.new()
		btn.text = MapCatalog.get_def(id).name
		btn.custom_minimum_size = Vector2(110, 46)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.tooltip_text = MapCatalog.get_def(id).desc
		btn.pressed.connect(_on_map_select.bind(id))
		map_row.add_child(btn)
		_map_buttons.append(btn)
	_desc = Label.new()
	_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc.add_theme_font_size_override("font_size", 16)
	box.add_child(_desc)
	_connections = _selector(box, ["单人", "P2P 联机", "局域网"], _select_connection)
	_single_btn = _button(box, "开始挑战", _start_single)
	_network = VBoxContainer.new()
	_network.add_theme_constant_override("separation", 8)
	box.add_child(_network)
	_name_edit = _field(_network, "名字", NetConfig.player_name)
	_port_edit = _field(_network, "端口", str(NetConfig.DEFAULT_PORT))
	_addr_edit = _field(_network, "主机 IP", NetConfig.address)
	var room := HBoxContainer.new()
	room.add_theme_constant_override("separation", 8)
	_network.add_child(room)
	_button(room, "创建房间", _create_room).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(room, "加入房间", _join_room).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var extra_row: HBoxContainer = HBoxContainer.new()
	extra_row.add_theme_constant_override("separation", 8)
	box.add_child(extra_row)
	for pair: Array in [["天赋树", func() -> void: add_child(TalentPanel.build(NetConfig.character_id))],
			["排行榜", _show_leaderboard],
			["成就", func() -> void: add_child(AchievementsPanel.new())],
			["设置", func() -> void: add_child(SettingsPanel.new())],
			["关于", func() -> void: add_child(LicensesPanel.new())]]:
		var b: Button = _button(extra_row, pair[0], pair[1])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 18)
	_button(box, "退出", func() -> void: get_tree().quit())
	_status = Label.new()
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_status)
	_select_mode(0)
	_select_connection(0)
	_single_btn.grab_focus.call_deferred()  # 手柄：十字键 / 摇杆移动焦点，A 确认
	if not CrashReporter.pending_report.is_empty():
		_show_crash_notice(CrashReporter.pending_report)
		CrashReporter.pending_report = ""


## 上次异常退出：提示日志位置，可直接打开文件夹（日志只在本机，不上传）。
func _show_crash_notice(report: String) -> void:
	var dialog: ConfirmationDialog = ConfirmationDialog.new()
	dialog.title = "上次游戏异常退出"
	dialog.dialog_text = "已把上次的日志保存到：\n%s\n\n反馈问题时可以附上这个文件。日志只保存在本机，不会上传。" % \
			ProjectSettings.globalize_path(report)
	dialog.ok_button_text = "打开文件夹"
	dialog.cancel_button_text = "知道了"
	dialog.confirmed.connect(func() -> void: OS.shell_open(CrashReporter.report_dir_global()))
	add_child(dialog)
	dialog.popup_centered()


func _field(parent: Node, label: String, value: String) -> LineEdit:
	var row: HBoxContainer = HBoxContainer.new()
	parent.add_child(row)
	var l: Label = Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(90, 0)
	row.add_child(l)
	var e: LineEdit = LineEdit.new()
	e.text = value
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(e)
	return e


func _button(parent: Node, text: String, cb: Callable) -> Button:
	var b: Button = Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 52)
	b.add_theme_font_size_override("font_size", 24)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _read_common() -> void:
	_update_char_buttons()
	NetConfig.player_name = _name_edit.text.strip_edges().left(16) if not _name_edit.text.strip_edges().is_empty() else "玩家"
	NetConfig.port = clampi(int(_port_edit.text), 1024, 65535) if _port_edit.text.is_valid_int() else NetConfig.DEFAULT_PORT
	if NetConfig.reconnect_token.is_empty():
		NetConfig.reconnect_token = NetConfig.generate_token()


func _layout_sides() -> void:
	_preview.position = size * Vector2(0.157, 0.48) - _preview.size / 2.0
	_guide.position = size * Vector2(0.84, 0.5) - _guide.size / 2.0
	_preview.visible = size.x >= 1600
	_guide.visible = size.x >= 1600


func _on_char_select(id: String) -> void:
	NetConfig.character_id = id
	_update_char_buttons()


func _on_map_select(id: String) -> void:
	NetConfig.map_id = id
	_update_char_buttons()


func _selector(parent: Node, labels: Array, handler: Callable) -> Array[Button]:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	var buttons: Array[Button] = []
	for i in labels.size():
		var btn := _button(row, labels[i], handler.bind(i))
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		buttons.append(btn)
	return buttons


func _highlight(buttons: Array[Button], index: int) -> void:
	for i in buttons.size():
		var b := buttons[i]
		if not b.has_meta("caption"):
			b.set_meta("caption", b.text)
		b.text = ("✓ " if i == index else "") + str(b.get_meta("caption"))
		if i == index:
			var active := StyleBoxFlat.new()
			active.bg_color = Color("174353")
			active.border_color = Color("78e0cd")
			active.set_border_width_all(2)
			active.set_corner_radius_all(6)
			for state in ["normal", "hover", "pressed"]:
				b.add_theme_stylebox_override(state, active)
			b.add_theme_color_override("font_color", Color("baffea"))
		else:
			for state in ["normal", "hover", "pressed"]:
				b.remove_theme_stylebox_override(state)
			b.remove_theme_color_override("font_color")


func _select_mode(index: int) -> void:
	_arena = index == 1
	_highlight(_modes, index)
	_single_btn.text = "进入首领竞技场" if _arena else "开始生存挑战"
	_update_char_buttons()


func _select_connection(index: int) -> void:
	_transport = index
	_highlight(_connections, index)
	_single_btn.visible = index == 0
	_network.visible = index != 0
	_port_edit.get_parent().visible = index == 2
	_addr_edit.get_parent().visible = index == 2
	_status.text = ["", "与好友互换连接码，加入时跟随房主的模式和地图。",
			"仅限可信网络，房主需放行 UDP 端口。加入时填写主机 IP。"][index]


func _input(event: InputEvent) -> void:
	if Settings.track_input(event) and is_instance_valid(_guide):
		_update_char_buttons()


func _update_char_buttons() -> void:
	var map := MapCatalog.get_def(NetConfig.map_id)
	_backdrop.set_shader_parameter("accent", map.env.ambient)
	_preview.select(NetConfig.character_id)
	var paths := PackedStringArray()
	for path: Array in UpgradeSystem.Builds.PATHS:
		if path[1] in CharacterCatalog.get_def(NetConfig.character_id).skills:
			paths.append("%s  ·  %s + %s" % [path[0], SkillFactory.display_name(path[1]), SkillFactory.display_name(path[2])])
	var goal := "生存 15 分钟或击败 8 位首领即可获胜。" if _arena else "每 3 分钟迎战一位首领。\n击败全部六位首领即可撤离。"
	var move := ""
	for action in ["move_up", "move_left", "move_down", "move_right"]:
		move += Settings.key_name(Settings.key_of(action))
	var controls := "移动  左摇杆    闪避  A\n自动施法  Back    菜单  Start" if Settings.using_pad() else \
			"移动  %s    闪避  %s\n自动施法  T    升级  1–9 / 0" % [move, Settings.dash_label()]
	_guide.text = "行动简报   /   %s\n\n%s\n\n%s\n\n推荐搭配\n\n%s" % [map.name, goal, controls, "\n\n".join(paths)]
	_highlight(_char_buttons, CharacterCatalog.ids().find(NetConfig.character_id))
	_highlight(_map_buttons, MapCatalog.ids().find(NetConfig.map_id))
	if _desc != null:
		_desc.text = "%s\n%s：%s" % [CharacterCatalog.get_def(NetConfig.character_id).desc,
				MapCatalog.get_def(NetConfig.map_id).name, MapCatalog.get_def(NetConfig.map_id).desc]


func _start_single() -> void:
	NetConfig.reset()
	BossArenaConfig.reset()
	BossArenaConfig.is_arena_mode = _arena
	_start()


func _create_room() -> void:
	_read_common()
	BossArenaConfig.reset()
	BossArenaConfig.is_arena_mode = _arena
	NetConfig.mode = NetConfig.Mode.HOST
	NetConfig.p2p = _transport == 1
	print("[Menu] host arena=%s p2p=%s" % [_arena, NetConfig.p2p])
	_start()


func _join_room() -> void:
	if _transport == 1:
		_on_p2p_join()
	else:
		_on_join()


func _on_join() -> void:
	_read_common()
	BossArenaConfig.reset()
	NetConfig.mode = NetConfig.Mode.CLIENT
	NetConfig.address = _addr_edit.text.strip_edges()
	_start()


## P2P 好友：先在菜单里交换连接码，连上房主后再进游戏。
func _on_p2p_join() -> void:
	BossArenaConfig.reset()
	_read_common()
	var panel: P2PPanel = P2PPanel.build(false)
	panel.joined.connect(func() -> void:
		NetConfig.mode = NetConfig.Mode.CLIENT
		NetConfig.p2p = true
		_start())
	add_child(panel)


## 排行榜浮层：前 10 局 + 累计统计，点击任意处关闭。
func _show_leaderboard() -> void:
	var overlay: Button = Button.new()
	overlay.flat = true
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim: ColorRect = ColorRect.new()
	dim.color = Color(0, 0, 0, 0.85)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(dim)
	var label: Label = Label.new()
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.text = leaderboard_text()
	label.add_theme_font_size_override("font_size", 16 if label.text.count("\n") > 25 else 22)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(label)
	overlay.pressed.connect(overlay.queue_free)
	add_child(overlay)


static func leaderboard_text() -> String:
	var d: Dictionary = SaveData.data()
	var lines: PackedStringArray = ["本地排行榜", ""]
	var sections := {"leaderboard": "生存挑战", "arena_board": "首领竞技场", "legacy_board": "旧版记录"}
	for key: String in sections:
		var board: Array = d[key]
		if board.is_empty():
			continue
		lines.append(sections[key])
		for i in board.size():
			var e: Dictionary = board[i]
			lines.append("%2d. %6d 分  %s  %s  %s  %d:%02d  Lv%d  击杀 %d  %s" % [i + 1, e.score,
				CharacterCatalog.get_def(e.char).name, MapCatalog.get_def(e.map).name, "胜" if e.victory else "负",
				int(e.time) / 60, int(e.time) % 60, e.level, e.kills, e.date])
	if lines.size() == 2:
		lines.append("还没有记录，去打一局吧")
	lines.append("")
	lines.append("总局数 %d   胜利 %d   累计击杀 %d   天赋碎片 %d" % [d.runs, d.wins, d.total_kills, d.shards])
	lines.append("")
	lines.append("点击任意处返回")
	return "\n".join(lines)


func _start() -> void:
	get_tree().change_scene_to_file(GAME_SCENE)
