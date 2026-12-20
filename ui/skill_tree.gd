extends Control
## 只展示路线，不修改栏位。用当前职业池和已装备顺序推导每一列。
const Chain = preload("res://gameplay/abilities/skill_chain.gd")
const GOLD := Color("ffce83")
const MINT := Color("83eedb")
const FAINT := Color("a8bbd2")
var system: AbilitySystem
var route := ["", "", ""]
var columns := [[], [], []]
var focus := 0
var _links: Array[PackedVector2Array] = []


func open(abilities: AbilitySystem) -> void:
	system = abilities
	route = ["", "", ""]
	focus = 0
	visible = true
	_update()
	print_verbose("[Survive.Tree] open slots=%s" % [system.equipped])


func _label(content: String, rect: Rect2, px: int, color: Color) -> void:
	var label := Label.new()
	label.position = rect.position
	label.size = rect.size
	label.text = content
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", color)
	add_child(label)


func _button(rect: Rect2, fill: Color, edge: Color, action: Callable) -> Button:
	var btn := Button.new()
	btn.position = rect.position
	btn.size = rect.size
	btn.focus_mode = FOCUS_NONE
	btn.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	btn.add_theme_stylebox_override("normal", UiTheme.frame(fill, edge))
	btn.add_theme_stylebox_override("hover", UiTheme.frame(Color("263e50"), GOLD))
	btn.pressed.connect(action)
	add_child(btn)
	return btn


func _select(col: int, id: String) -> void:
	focus = col
	route[col] = id
	for i in range(col + 1, 3):
		route[i] = ""
	_update()


func _update() -> void:
	for node in get_children():
		remove_child(node)
		node.queue_free()
	_links.clear()
	var pool := system.equipped.duplicate()
	for id in system.pool():
		if id not in pool:
			pool.append(id)
	_label("连招图谱", Rect2(42, 24, 200, 54), 37, GOLD)
	_label("每步限时 5 秒    /    三招不可重复    /    终结后重新起手", Rect2(255, 27, 880, 54), 21, FAINT)
	var back := _button(Rect2(1320, 28, 190, 50), Color("172638"), Color("856f4a"), hide)
	back.text = "返回    K / Esc" if not Settings.using_pad() else "返回    B"
	back.add_theme_font_size_override("font_size", 21)
	var prev := Vector2.ZERO
	for col in 3:
		var x: int = [42, 644, 1122][col]
		var width := 505 if col == 0 else 388
		var options: Array = []
		for id in pool:
			if col == 0 or (Chain.follows(route[col-1], id) and (col < 2 or route[0] != id)):
				options.append(id)
		columns[col] = options
		if route[col] not in options:
			route[col] = options[0]
		var heading: String = ["01    起手   /   留下印记", "02    接招   /   触发印记", "03    终结   /   追加效果"][col]
		_label(heading, Rect2(x, 107, 414, 44), 23, GOLD if focus == col else FAINT)
		var next := Vector2.ZERO
		for i in options.size():
			var id: String = options[i]
			var rect := Rect2(x, 170 + i * 46, width, 40) if col == 0 else Rect2(x, 170 + i * 93, width, 80)
			var selected: bool = route[col] == id
			var owned := id in system.equipped
			var accent := MINT if owned else GOLD
			var btn := _button(rect, Color("1c3943" if owned else "392e25") if selected else Color("101f31"),
					accent if selected else Color("314257"), _select.bind(col, id))
			btn.tooltip_text = Chain.Catalog.DATA[id].summary
			var art := TextureRect.new()
			art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			art.texture = UiTheme.skill_icon(id)
			art.position = rect.position + (Vector2(5, 3) if col == 0 else Vector2(10, 10))
			art.size = Vector2.ONE * (34 if col == 0 else 60)
			art.mouse_filter = MOUSE_FILTER_IGNORE
			add_child(art)
			var mark := "  Lv%d" % system.get_level(id) if owned else ""
			_label(SkillFactory.display_name(id) + mark, Rect2(rect.position + (Vector2(52, 2) if col == 0 else Vector2(82, 5)), Vector2(width - 84, 36)), 20, MINT if owned else Color("f4eee3"))
			var sub := str(Chain.rune(id)[0]) + "  ·  " + str(Chain.MOVES[id][2])
			if col == 1:
				sub = "%s   →   %s" % [Chain.rune(id, true)[1], Chain.rune(id)[0]]
			elif col == 2:
				sub = "%s   ·   %s" % [Chain.rune(id)[2], Chain.rune(id)[3]]
			_label(sub, Rect2(rect.position + (Vector2(246, 4) if col == 0 else Vector2(82, 39)), Vector2(256 if col == 0 else width - 84, 31)), 17, accent if selected else FAINT)
			var y := rect.get_center().y
			if selected:
				next = Vector2(rect.end.x, y)
			if col > 0:
				var mid := (prev.x + rect.position.x) * 0.5
				var line := PackedVector2Array([prev, Vector2(mid, prev.y), Vector2(mid, y), Vector2(x, y)])
				if selected:
					_links.append(line)
				else:
					_links.push_front(line)
		prev = next
	var names := PackedStringArray()
	for id in route:
		names.append(SkillFactory.display_name(id))
	_label("    →    ".join(names), Rect2(44, 650, 1160, 52), 31, GOLD)
	_label("已学技能用青色标出", Rect2(1290, 650, 240, 52), 20, MINT)
	var current: String = route[focus]
	_label("%s    ·    %s    /    %s" % [SkillFactory.display_name(current), Chain.Catalog.DATA[current].summary,
			Chain.MOVES[current][2]], Rect2(44, 713, 1410, 38), 22, Color("f2e9d8"))
	var growth: Array = Chain.Catalog.EVOLUTIONS[current]
	_label("Lv3   %s      /      Lv5   %s      /      Lv8   %s" % growth, Rect2(44, 767, 1200, 38), 20, FAINT)
	_label("点击或用方向键预览", Rect2(1290, 767, 240, 38), 19, FAINT)
	queue_redraw()


func _draw() -> void:
	draw_style_box(UiTheme.frame(Color("081220fd"), Color("967b50")), Rect2(Vector2.ZERO, size))
	for y in [98, 640]:
		draw_line(Vector2(42, y), Vector2(1510, y), Color("594c3d"), 1.5)
	for i in _links.size():
		var active := i >= _links.size() - 2
		draw_polyline(_links[i], GOLD if active else Color("30475b"), 3.0 if active else 1.5, true)


func navigate(event: InputEvent) -> void:
	var key := int(event.keycode) if event is InputEventKey else -1
	var pad := int(event.button_index) if event is InputEventJoypadButton else -1
	if key in [KEY_ESCAPE, KEY_K] or pad in [JOY_BUTTON_B, JOY_BUTTON_X]:
		hide()
		return
	var direction := 0
	if key == KEY_LEFT or pad == JOY_BUTTON_DPAD_LEFT:
		focus = posmod(focus - 1, 3)
	elif key == KEY_RIGHT or pad == JOY_BUTTON_DPAD_RIGHT:
		focus = (focus + 1) % 3
	elif key == KEY_UP or pad == JOY_BUTTON_DPAD_UP:
		direction = -1
	elif key == KEY_DOWN or pad == JOY_BUTTON_DPAD_DOWN:
		direction = 1
	else:
		return
	var options: Array = columns[focus]
	if direction != 0:
		_select(focus, options[posmod(options.find(route[focus]) + direction, options.size())])
	else:
		_update()
