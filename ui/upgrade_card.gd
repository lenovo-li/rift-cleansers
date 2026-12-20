extends PanelContainer
## 升级选择的单张卡牌：按键号、类型标签、技能图标或徽记、标题、描述。
## 颜色按选项类型区分；进化档位（★）用金色边框。悬浮放大、按下缩小。
## 子节点都是代码创建的（没有 owner），所以用成员变量引用，不能用 find_child。

signal clicked

const CARD_SIZE: Vector2 = Vector2(280, 344)
const TYPE_INFO: Dictionary = {
	"skill_swap": ["技能替换", Color(0.4, 0.8, 0.85)],
	"skill_new": ["新技能", Color(0.35, 0.75, 1.0)],
	"skill_up": ["技能升级", Color(0.45, 0.6, 1.0)],
	"stat_boost": ["属性提升", Color("6edcd2")],
	"equip_buff": ["装备强化", Color("f3a767")],
	"passive": ["被动", Color(0.75, 0.45, 1.0)],
	"heal": ["治疗", Color(0.35, 0.9, 0.5)],
}
const EVOLVE_COLOR: Color = Color(1.0, 0.8, 0.3)

var _style: StyleBoxFlat
var _key: Label
var _badge: Label
var _icon_style: StyleBoxFlat
var _art: TextureRect
var _emblem: Control
var _accent := Color.WHITE
var _entrance: Tween
var _divider: ColorRect
var _title: Label
var _desc: Label
var _combo: Label
var _hover: bool = false
var _pressed: bool = false
var _highlight: bool = false  # 手柄焦点高亮


func _ready() -> void:
	custom_minimum_size = CARD_SIZE
	pivot_offset = CARD_SIZE * 0.5
	resized.connect(func() -> void: pivot_offset = size * 0.5)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_style = StyleBoxFlat.new()
	_style.bg_color = Color("0b1422fa")
	_style.set_corner_radius_all(8)
	_style.set_border_width_all(1)
	_style.shadow_color = Color(0, 0, 0, 0.5)
	_style.shadow_size = 10
	_style.content_margin_left = 18
	_style.content_margin_right = 18
	_style.content_margin_top = 14
	_style.content_margin_bottom = 18
	add_theme_stylebox_override("panel", _style)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	var top: HBoxContainer = HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(top)
	_key = _label(top, 21, Color("f5dba4"))
	_key.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_badge = _label(top, 18, Color.WHITE)
	_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	# 技能插画与文字徽记
	var center: CenterContainer = CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(center)
	var icon: PanelContainer = PanelContainer.new()
	icon.custom_minimum_size = Vector2(106, 106)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon_style = StyleBoxFlat.new()
	_icon_style.set_corner_radius_all(8)
	_icon_style.set_border_width_all(1)
	icon.add_theme_stylebox_override("panel", _icon_style)
	center.add_child(icon)
	_art = TextureRect.new()
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.add_child(_art)
	_emblem = preload("res://ui/upgrade_emblem.gd").new()
	_emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.add_child(_emblem)
	_title = _label(box, 24, Color(0.95, 0.97, 1.0))
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_divider = ColorRect.new()
	_divider.custom_minimum_size = Vector2(0, 1)
	_divider.color = Color(1, 1, 1, 0.15)
	_divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_divider)
	_desc = _label(box, 19, Color("d3deeb"))
	_desc.add_theme_constant_override("line_spacing", 4)
	_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_combo = _label(box, 16, Color("ffe2a7"))
	_combo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_combo.add_theme_stylebox_override("normal", UiTheme.frame(Color("252438"), Color("715939"), 3))


func _label(parent: Node, font_size: int, color: Color) -> Label:
	var l: Label = Label.new()
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 2)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


## 填入选项（UpgradeSystem 的 {type, id, title, desc}）；index 从 0 开始。
func set_choice(choice: Dictionary, index: int) -> void:
	var type: String = choice.get("type", "")
	var info: Array = TYPE_INFO.get(type, ["强化", Color(0.5, 0.6, 0.8)])
	var desc: String = choice.get("desc", "")
	var evolve: bool = desc.begins_with("★")
	var color: Color = EVOLVE_COLOR if evolve else info[1]
	_key.text = " 0" if index == 9 else " " + str(index + 1)
	_badge.text = "进化！" if evolve else info[0]
	if choice.get("recommended", false):
		_badge.text = "推荐 · " + _badge.text
		color = Color(0.44, 0.94, 0.78) if not evolve else color
	_badge.add_theme_color_override("font_color", color)
	# 类型已由标签说明，标题去掉「新技能：」「被动：」前缀
	var title: String = choice.get("title", "")
	for prefix: String in ["新技能：", "被动："]:
		title = title.trim_prefix(prefix)
	_title.text = title.trim_prefix("替换：")
	_title.add_theme_font_size_override("font_size", 20 if _title.text.length() >= 12 else 24)
	_desc.text = desc
	if not str(choice.get("path_hint", "")).is_empty():
		_desc.text += "\n◆ " + str(choice.path_hint)
	_combo.text = choice.get("combo_hint", "")
	_combo.visible = not _combo.text.is_empty()
	_combo.add_theme_font_size_override("font_size", 14 if _combo.text.length() > 15 else 16)
	_desc.add_theme_font_size_override("font_size", 17 if _combo.visible else 19)
	tooltip_text = title + "\n" + _desc.text
	if _combo.visible:
		tooltip_text += "\n" + _combo.text
	var ability_id: String = str(choice.get("id", "")).split("→")[-1]
	_art.texture = UiTheme.skill_icon(ability_id) if type.begins_with("skill_") else null
	_art.visible = _art.texture != null
	_emblem.visible = not _art.visible
	_emblem.select("heal" if type == "heal" else ability_id, color)
	_accent = color
	_divider.color = Color(color, 0.36)
	_key.add_theme_color_override("font_color", color.lightened(0.35))
	_title.add_theme_color_override("font_color", Color("ffe3a8") if evolve else Color("f2f5fc"))
	queue_redraw()
	_icon_style.bg_color = color.darkened(0.55)
	_icon_style.border_color = color
	_style.border_color = color
	_style.bg_color = Color("0b1422fc").lerp(color.darkened(0.77), 0.24)
	_hover = false
	_pressed = false


func reveal(delay: float) -> void:
	if _entrance != null and _entrance.is_valid():
		_entrance.kill()
	modulate.a = 0.0
	scale = Vector2.ONE * 0.91
	_entrance = create_tween().set_parallel(true)
	_entrance.tween_property(self, "modulate:a", 1.0, 0.19).set_delay(delay)
	_entrance.tween_property(self, "scale", Vector2.ONE, 0.26).set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _draw() -> void:
	var lit := _hover or _highlight
	var ink := _accent.lightened(0.23) if lit else _accent
	var mid := size.x * 0.5
	for i in 22:
		draw_rect(Rect2(3,3+i*6,size.x-6,6),Color(ink, (0.16 if lit else 0.09) * (1.0-i/22.0)))
	draw_line(Vector2(16,2),Vector2(size.x-16,2),ink,3.0 if lit else 1.5,true)
	draw_rect(Rect2(17,13,32,32),Color(ink,0.13))
	draw_rect(Rect2(17,13,32,32),Color(ink,0.65),false,1.0)
	for side in [-1,1]:
		var x: float = mid + side * 68
		draw_line(Vector2(x,108),Vector2(mid+side*106,108),Color(ink,0.56),1.2,true)
		draw_colored_polygon(PackedVector2Array([Vector2(x,101),Vector2(x+6,108),Vector2(x,115),Vector2(x-6,108)]),ink)
		var end := Vector2(mid+side*(mid-9),size.y-9)
		draw_polyline(PackedVector2Array([end+Vector2(-side*20,0),end,end-Vector2(0,20)]),Color(ink,0.76),1.6,true)
	if lit:
		draw_rect(Rect2(Vector2(5,5),size-Vector2(10,10)),Color(ink,0.4),false,1.2)


## 手柄焦点高亮（升级面板手柄模式下调用）
func set_highlight(on: bool) -> void:
	_highlight = on
	queue_redraw()


func _process(delta: float) -> void:
	if _entrance != null and _entrance.is_running():
		return
	var target: float = (1.035 if (_hover or _highlight) else 1.0) * (0.95 if _pressed else 1.0)
	scale = scale.lerp(Vector2.ONE * target, clampf(delta * 14.0, 0.0, 1.0))
	_style.shadow_size = 18 if (_hover or _highlight) else 10


func _gui_input(event: InputEvent) -> void:
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb == null or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if mb.pressed:
		_pressed = true
	elif _pressed:
		_pressed = false
		if _hover:
			clicked.emit()
	accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_ENTER:
		if not _hover and is_inside_tree():
			SfxManager.play(self, "ui_hover")
		_hover = true
		queue_redraw()
	elif what == NOTIFICATION_MOUSE_EXIT:
		_hover = false
		queue_redraw()
		_pressed = false
