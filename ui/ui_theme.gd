class_name UiTheme extends RefCounted
## 系统字体按可用性回退。项目自带中文字库用于缺少系统字体的设备。
const THEME_PATH: String = "res://assets/ui/main_theme.tres"

static var _theme: Theme = null
static var _sound_hook_installed: bool = false


const SKILL_ART := preload("res://assets/ui/skill_atlas.png")
# Explicit positions keep artwork stable if the network catalog is reordered.
const ICON_ROWS := [
	["shield_bash", "whirlwind", "taunt", "charge", "ground_slam"],
	["reflect_aura", "earthquake", "iron_wall", "war_cry", "flame_cleave"],
	["fireball", "ice_lance", "frost_nova", "chain_lightning", "meteor"],
	["storm_field", "thunderstorm", "frost_barrier", "arcane_barrage", "lava_blast"],
	["shadow_step", "fan_of_knives", "death_mark", "blade_flurry", "smoke_bomb"],
	["execute", "eviscerate", "shadow_clone", "backstab", "poison_blade"],
	["holy_nova", "smite", "sanctuary", "divine_shield", "blessing"],
	["divine_intervention", "guardian_angel", "purify", "resurrection", "holy_wrath"],
]


static func skill_icon(id: String) -> AtlasTexture:
	for y in ICON_ROWS.size():
		var x: int = ICON_ROWS[y].find(id)
		if x < 0:
			continue
		var icon := AtlasTexture.new()
		icon.atlas = SKILL_ART
		var cell := SKILL_ART.get_size() / Vector2(5, 8)
		icon.region = Rect2(cell * Vector2(x, y), cell).grow(-6.0)
		icon.filter_clip = true
		return icon
	return null


static func face(names: PackedStringArray, bold := false) -> Font:
	var font := SystemFont.new()
	font.font_names = names
	font.font_weight = 700 if bold else 400
	font.fallbacks = [preload("res://assets/fonts/fusion-pixel-12px-proportional-zh_hans.ttf")]
	return font


static func frame(fill: Color, stroke: Color, margin := 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = stroke
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	if margin > 0:
		style.set_content_margin_all(margin)
	return style


static func get_theme() -> Theme:
	if _theme == null:
		_theme = load(THEME_PATH) as Theme
		_theme.default_font = face(["Microsoft YaHei UI", "Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC"])
		_theme.set_color("font_color", "Label", Color("eae6dc"))
		_theme.set_color("font_color", "Button", Color("e3ded1"))
		_theme.set_color("font_hover_color", "Button", Color("ffdfa4"))
		_theme.set_color("font_focus_color", "Button", Color("ffdfaa"))
		_theme.set_color("font_pressed_color", "Button", Color("fff0c9"))
		_theme.set_stylebox("normal", "Button", frame(Color("101a23e3"), Color("766447"), 5))
		_theme.set_stylebox("hover", "Button", frame(Color("383022"), Color("eabb76"), 5))
		_theme.set_stylebox("pressed", "Button", frame(Color("604325"), Color("ffda91"), 5))
		_theme.set_stylebox("focus", "Button", frame(Color.TRANSPARENT, Color("edc483")))
		_theme.set_stylebox("disabled", "Button", frame(Color("111720c4"), Color("44444b"), 5))
		for type in ["Panel", "PanelContainer"]:
			_theme.set_stylebox("panel", type, frame(Color("0c141ef7"), Color("9a8052"), 8))
		_theme.set_stylebox("normal", "LineEdit", frame(Color("080e17"), Color("54515a"), 7))
	return _theme


## 设为根窗口主题：之后所有 Control（菜单、HUD、面板）默认都用它。
## 同时全局监听按钮添加，自动连接点击音效（只安装一次）。
static func install(tree: SceneTree) -> void:
	tree.root.theme = get_theme()
	# 全局按钮点击音效：只安装一次，避免重复连接
	if not _sound_hook_installed:
		_sound_hook_installed = true
		tree.node_added.connect(func(node: Node) -> void:
			var btn: BaseButton = node as BaseButton
			if btn != null and not btn.has_meta("_ui_sound_connected"):
				btn.set_meta("_ui_sound_connected", true)
				# 立即播放（不用 deferred：按下后面板可能马上被释放）
				btn.pressed.connect(func() -> void:
					# 跳过自己处理音效的按钮（如升级面板的刷新按钮）
					if is_instance_valid(btn) and not btn.has_meta("no_auto_sound"):
						SfxManager.play(btn, "ui_click"))
		)



## 手柄导航：让 root 下第一个可用的按钮获得焦点（之后十字键 / 摇杆移动焦点，A 确认）。
## 用 call_deferred 调用，等面板加进场景树、布局完成后再抓焦点。
static func focus_first(root: Node) -> void:
	if root == null or not root.is_inside_tree():
		return
	for n: Node in root.find_children("*", "BaseButton", true, false):
		var b: BaseButton = n as BaseButton
		if b.is_visible_in_tree() and not b.disabled and b.focus_mode != Control.FOCUS_NONE:
			b.grab_focus()
			return
