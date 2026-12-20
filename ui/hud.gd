extends Control
## 战斗 HUD：生命/护盾/怒气/经验条、时间、技能栏（冷却）、装备与被动列表、Boss 血条、提示消息。
## 全部用代码搭建，数据每帧从玩家、会话、生成器读取。

const SKILL_KEYS: Array[String] = ["空格", "Q", "E", "R", "F", "C"]  # 默认键（技能栏数量）；显示用 key_label()
const COMPACT_ITEMS: int = 8  # 紧凑模式显示的装备数量
const COMPACT_HEIGHT: int = 280  # 紧凑模式装备栏高度
const EXPANDED_HEIGHT: int = 500  # 展开模式装备栏高度（两列）


## 技能栏第 i 格当前绑定的按键名（设置里可改键）。
static func key_label(i: int) -> String:
	if Settings.using_pad():
		return Settings.PAD_NAMES["skill_%d" % i]
	var code: int = Settings.key_of("skill_%d" % i)
	return "空格" if code == KEY_SPACE else Settings.key_name(code)
const BAR_WIDTH: float = 360.0

var player: Node = null
var session: GameSession = null
var spawner: Node = null
var net: NetSession = null

var _hp_bar: ProgressBar
var _shield_bar: ProgressBar
var _status_timer := 0.0
var _auto_status := ""
var _shield_label: Label
var _rage_bar: ProgressBar
var _exp_bar: ProgressBar
var _info_label: Label
var _stats_label: Label  # 敌人数常驻
var _items_label: RichTextLabel
var _items_expanded: bool = false  # Tab 展开装备栏
var _combo_label: Label
var _finisher: Label
var _finish_time := 0.0
var _skill_panels: Array[Dictionary] = []
var _boss_box: PanelContainer
var _boss_hint: Label
var _boss_phase := -1
var _boss_reveal: Tween
var _boss_bar: ProgressBar
var _boss_label: Label
var _boss_indicator: Control  # Boss 屏幕外箭头指示器
var _boss_indicator_arrow: Polygon2D
var _boss_position: Vector3 = Vector3.ZERO  # 当前 Boss 的位置
var _boss_indicator_time: float = 0.0  # 箭头显示时长（Boss 出现后 10 秒内显示）
var _boss_entity := -1
const BOSS_INDICATOR_DURATION: float = 10.0
var _toast: Label
var _toast_time: float = 0.0
var _team_label: Label
var _downed_label: Label
var _debug_label: Label
var _vignette: ColorRect
var _vignette_mat: ShaderMaterial
var _hurt_pulse: float = 0.0
var _level_flash: ColorRect


func _ready() -> void:
	UiTheme.install(get_tree())
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 最底层：暗角和升级闪光，不挡其他 HUD
	_vignette = ColorRect.new()
	_vignette_mat = ShaderMaterial.new()
	_vignette_mat.shader = preload("res://presentation/shaders/vignette.gdshader")
	_vignette.material = _vignette_mat
	_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_vignette)
	_level_flash = ColorRect.new()
	_level_flash.color = Color(1.0, 0.85, 0.4, 0.0)
	_level_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_level_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_level_flash)
	var vitals := PanelContainer.new()
	vitals.position = Vector2(26, 24)
	vitals.add_theme_stylebox_override("panel", UiTheme.frame(Color("09111de6"), Color("97734b"), 15))
	add_child(vitals)
	var top_left := VBoxContainer.new()
	top_left.add_theme_constant_override("separation", 5)
	vitals.add_child(top_left)
	_hp_bar = _bar(top_left, Color("c73c43"), 16)
	_shield_bar = _bar(top_left, Color("62dffc"), 6.0)
	_shield_bar.max_value = CharacterStats.MAX_SHIELD
	_shield_label = _label(top_left, 16)
	_rage_bar = _bar(top_left, Color(1.0, 0.55, 0.1), 10.0)
	_exp_bar = _bar(top_left, Color(0.3, 0.6, 1.0), 10.0)
	_info_label = _label(top_left, 17)
	_info_label.add_theme_color_override("font_color", Color("eed4a6"))
	_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	# 右上角：敌人数常驻在最上面一行，装备栏在它下方（不会被装备列表挤掉）
	_stats_label = _label(self, 20)
	_stats_label.add_theme_color_override("font_color", Color("f7e1bd"))
	_place(_stats_label, Vector4(1, 0, 1, 0), Vector4(-460, 24, -26, 52))
	_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	# 装备栏：默认紧凑显示前 COMPACT_ITEMS 件，Tab 展开为两列完整列表
	_items_label = _rich_label(self, 16)
	_place(_items_label, Vector4(1, 0, 1, 0), Vector4(-300, 60, -26, 60 + COMPACT_HEIGHT))
	_items_label.text = ""

	_build_skill_bar()
	_build_boss_bar()

	_team_label = _label(top_left, 16)
	_downed_label = _label(self, 36)
	_place(_downed_label, Vector4(0.5, 0.5, 0.5, 0.5), Vector4(-400, 80, 400, 160))
	_downed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_downed_label.add_theme_color_override("font_color", Color(1.0, 0.45, 0.4))
	_debug_label = _label(self, 15)
	_place(_debug_label, Vector4(1, 1, 1, 1), Vector4(-460, -260, -16, -16))
	_debug_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_debug_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_debug_label.visible = false

	_toast = _label(self, 30)
	_place(_toast, Vector4(0.5, 0, 0.5, 0), Vector4(-500, 150, 500, 210))
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_theme_color_override("font_outline_color", Color.BLACK)
	_toast.add_theme_constant_override("outline_size", 6)


func _bar(parent: Node, color: Color, height: float = 22.0) -> ProgressBar:
	var bar: ProgressBar = ProgressBar.new()
	bar.custom_minimum_size = Vector2(BAR_WIDTH, height)
	bar.show_percentage = false
	var fill: StyleBoxFlat = StyleBoxFlat.new()
	fill.bg_color = color
	var bg: StyleBoxFlat = StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.6)
	bar.add_theme_stylebox_override("fill", fill)
	bar.add_theme_stylebox_override("background", bg)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(bar)
	return bar


func _label(parent: Node, font_size: int) -> Label:
	var l: Label = Label.new()
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("outline_size", 4)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


## 右对齐的富文本标签（装备列表按品质着色）。
func _rich_label(parent: Node, font_size: int) -> RichTextLabel:
	var l: RichTextLabel = RichTextLabel.new()
	l.bbcode_enabled = true
	l.scroll_active = false
	l.add_theme_font_size_override("normal_font_size", font_size)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("outline_size", 4)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


## 显式设置锚点（左、上、右、下）和偏移，不依赖父节点在 _ready 时的尺寸。
static func _place(c: Control, anchors: Vector4, offsets: Vector4) -> void:
	c.anchor_left = anchors.x
	c.anchor_top = anchors.y
	c.anchor_right = anchors.z
	c.anchor_bottom = anchors.w
	c.offset_left = offsets.x
	c.offset_top = offsets.y
	c.offset_right = offsets.z
	c.offset_bottom = offsets.w


## 受伤：暗角脉冲，伤害越大越明显。
func flash_hurt(amount: float) -> void:
	_hurt_pulse = maxf(_hurt_pulse, clampf(amount / 60.0, 0.25, 0.8))


func flash_level_up() -> void:
	_level_flash.color.a = 0.14
	var tw: Tween = _level_flash.create_tween()
	tw.tween_property(_level_flash, "color:a", 0.0, 0.5)


func show_toast(text: String, seconds: float = 2.5) -> void:
	_toast.text = text
	_toast_time = seconds
	_toast.modulate.a = 1.0


func show_finisher(id: String) -> void:
	var effect := UpgradeSystem.Chain.rune(id)
	_finisher.text = "%s     /     %s" % [effect[2], effect[3]]
	_finish_time = 1.35
	_finisher.show()


func _build_skill_bar() -> void:
	add_to_group("combo_hud")
	_finisher = _label(self, 24)
	_finisher.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_finisher.add_theme_color_override("font_color", Color("ffda88"))
	_place(_finisher, Vector4(0.5, 1, 0.5, 1), Vector4(-334, -252, 334, -208))
	_finisher.hide()
	_combo_label = _label(self, 20)
	_combo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_combo_label.add_theme_stylebox_override("normal", UiTheme.frame(Color("091321e6"), Color("675435"), 4))
	_place(_combo_label, Vector4(0.5, 1, 0.5, 1), Vector4(-275, -202, 275, -164))
	_combo_label.hide()
	var row := HBoxContainer.new()
	_place(row, Vector4(0.5, 1, 0.5, 1), Vector4(-355, -150, 355, -22))
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	add_child(row)
	for i in SKILL_KEYS.size():
		var panel := Panel.new()
		panel.custom_minimum_size = Vector2(100, 128)
		var style := UiTheme.frame(Color("070f1bec"), Color("9e8055"))
		style.set_border_width_all(2)
		panel.add_theme_stylebox_override("panel", style)
		row.add_child(panel)
		var icon := TextureRect.new()
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		panel.add_child(icon)
		_place(icon, Vector4.ZERO, Vector4(4, 4, 96, 96))
		var timer := _label(panel, 26)
		_place(timer, Vector4.ZERO, Vector4(0, 28, 100, 75))
		timer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		timer.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var key := _label(panel, 15)
		key.add_theme_stylebox_override("normal", UiTheme.frame(Color("060a12ec"), Color("987345"), 3))
		key.add_theme_color_override("font_color", Color("ffe2a4"))
		_place(key, Vector4.ZERO, Vector4(-3, -3, 25, 23))
		key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var caption := _label(panel, 15)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_place(caption, Vector4.ZERO, Vector4(1, 98, 99, 126))
		var cd := ColorRect.new()
		cd.color = Color("ffcc74")
		cd.position = Vector2(4, 94)
		panel.add_child(cd)
		_skill_panels.append({"panel": panel, "style": style, "name": caption, "cd": cd,
			"icon": icon, "timer": timer, "key": key, "id": "", "cooling": false})


func _build_boss_bar() -> void:
	_boss_box = PanelContainer.new()
	_place(_boss_box, Vector4(0.5, 0, 0.5, 0), Vector4(-372, 24, 372, 135))
	_boss_box.add_theme_stylebox_override("panel", UiTheme.frame(Color("090d16ed"), Color("b79056"), 12))
	_boss_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_boss_box)
	var column := VBoxContainer.new()
	_boss_box.add_child(column)
	_boss_label = _label(column, 24)
	_boss_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_label.add_theme_color_override("font_color", Color("ffe2a4"))
	_boss_bar = _bar(column, Color("b92440"), 15.0)
	_boss_bar.step = 0.0
	for point: float in [0.3, 0.6]:
		var marker := ColorRect.new()
		marker.color = Color("ffdc8d")
		marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_boss_bar.add_child(marker)
		_place(marker, Vector4(point, 0, point, 1), Vector4(-2, -2, 2, 2))
	_boss_hint = _label(column, 18)
	_boss_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_box.visible = false

	# Boss 屏幕外箭头指示器
	_boss_indicator = Control.new()
	_boss_indicator.set_anchors_preset(Control.PRESET_FULL_RECT)
	_boss_indicator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_boss_indicator)
	_boss_indicator_arrow = Polygon2D.new()
	_boss_indicator_arrow.polygon = PackedVector2Array([Vector2(-20, -30), Vector2(20, -30), Vector2(0, 0)])
	_boss_indicator_arrow.color = Color(0.9, 0.1, 0.2, 0.85)
	_boss_indicator.add_child(_boss_indicator_arrow)
	_boss_indicator.visible = false


func _process(delta: float) -> void:
	if _finish_time > 0:
		_finish_time = maxf(0.0, _finish_time - delta)
		_finisher.modulate.a = minf(_finish_time * 3.0, 1.0)
		_finisher.visible = _finish_time > 0
	if _toast_time > 0.0:
		_toast_time -= delta
		_toast.modulate.a = clampf(_toast_time / 0.5, 0.0, 1.0)
	if player == null or session == null:
		return

	# Boss 箭头指示器倒计时
	if _boss_indicator_time > 0.0:
		_boss_indicator_time -= delta

	# 鼠标光标：瞄准模式显示准星，否则显示箭头
	if player.mouse_aim_active:
		Input.set_default_cursor_shape(Input.CURSOR_CROSS)
	else:
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)

	var stats: CharacterStats = player.stats
	# 低于 35% 生命时常驻暗角，越低越重；受伤脉冲叠加
	var low: float = clampf((0.35 - stats.health_ratio()) / 0.35, 0.0, 1.0) * 0.75
	_hurt_pulse = maxf(0.0, _hurt_pulse - delta * 2.5)
	_vignette_mat.set_shader_parameter("intensity", maxf(low, _hurt_pulse))
	_hp_bar.max_value = stats.max_health
	_hp_bar.value = maxf(stats.health, move_toward(_hp_bar.value, stats.health, stats.max_health * 1.6 * delta))
	_shield_bar.value = stats.shield
	_shield_label.text = "生命 %d/%d   护盾 %d   怒气 %d%s" % [stats.health, stats.max_health, stats.shield, stats.rage,
			"   [光环 %.1fs]" % stats.aura_remaining if stats.aura_remaining > 0.0 else ""]
	_rage_bar.value = stats.rage
	var level: int = session.get_player_level()
	_exp_bar.max_value = session.get_exp_required(level)
	_exp_bar.value = session.get_player_exp()
	var t: float = session.get_game_time()
	var dodge: String = "就绪" if player.dodge_cooldown_remaining <= 0.0 else "%.1fs" % player.dodge_cooldown_remaining
	_status_timer -= delta
	if _status_timer <= 0:
		_status_timer = 0.2
		_auto_status = _get_auto_cast_status() if player.auto_cast else ""
	_info_label.text = "Lv%d   %d:%02d   击杀 %d   闪避[%s] %s%s" % [level, int(t / 60.0), int(t) % 60,
			spawner.kills if spawner else 0, Settings.dash_label(), dodge,
			"   [自动施放%s]" % _auto_status if player.auto_cast else ""]
	_stats_label.text = "敌人  %d" % [spawner.get_enemy_count() if spawner else 0]
	if not BossArenaConfig.is_arena_mode:
		_stats_label.text += "   " + SpawnDirector.Rules.clock(t)
	_update_skills()
	_update_items(stats)
	_update_boss()
	_update_boss_indicator()
	_update_team()
	if _debug_label.visible:
		_debug_label.text = net.debug_text() if net != null else "[单人] F3 调试（联机时显示网络状态）"
		_debug_label.text += "\nFPS  %d" % Engine.get_frames_per_second()


## 获取自动施放状态提示文本
func _get_auto_cast_status() -> String:
	if player == null or not player.auto_cast:
		return ""
	var enemies: Array = get_tree().get_nodes_in_group("enemy_views" if NetConfig.is_client() else "enemies")
	var r: float = 12.0 if player.attack_kind == "bolt" else 6.0
	var near: int = 0
	for e: Node in enemies:
		if e is Node3D and (e as Node3D).global_position.distance_squared_to(player.global_position) < r * r:
			near += 1
			if near >= 5:
				break

	if near == 0:
		return ": 等待敌人"

	# 检查技能冷却
	var abilities: AbilitySystem = player.ability_system
	var all_cd: bool = true
	for id: String in abilities.equipped:
		if abilities.can_cast(id):
			# 特殊条件检查
			if (id == "reflect_aura" or id == "smoke_bomb") and near < 5:
				continue
			if id == "divine_intervention" and not _someone_needs_rescue():
				continue
			all_cd = false
			break

	if all_cd:
		return ": CD中"

	return ""


func _someone_needs_rescue() -> bool:
	for p: Node in get_tree().get_nodes_in_group("players"):
		if p.is_dead or p.stats.health_ratio() < 0.45:
			return true
	return false


func toggle_debug() -> void:
	_debug_label.visible = not _debug_label.visible


## 队友列表 + 自己倒地时的提示。
func _update_team() -> void:
	if player.is_dead:
		var multi: bool = PlayerQuery.all(get_tree()).size() > 1
		_downed_label.text = "你倒下了！" + ("等待队友救援  %d%%" % int(player.revive_progress * 100.0) if multi else "")
	else:
		_downed_label.text = ""
	var lines: PackedStringArray = []
	for p: Node in get_tree().get_nodes_in_group("players"):
		if p == player:
			continue
		var state: String = "倒地 %d%%" % int(p.revive_progress * 100.0) if p.is_dead else "%d/%d" % [p.stats.health, p.stats.max_health]
		lines.append("%s  %s%s" % [p.display_name, state, "  [AI]" if p.ai_controlled else ""])
	_team_label.visible = not lines.is_empty()
	_team_label.text = "\n".join(lines)


func _update_skills() -> void:
	var abilities: AbilitySystem = player.ability_system
	var chain := abilities.chain
	var finish := not chain.first.is_empty()
	var accent := Color("ffd28c") if finish else Color("72ffe1")
	_combo_label.visible = chain.remaining > 0
	var hints := PackedStringArray()
	for i in _skill_panels.size():
		var p: Dictionary = _skill_panels[i]
		p.key.text = key_label(i)
		var id: String = abilities.slot_id(i)
		var skill: Skill = abilities.get_skill(id) if not id.is_empty() else null
		if p.id != id:
			p.id = id
			p.icon.texture = UiTheme.skill_icon(id)
			p.cooling = false
		if skill == null:
			p.panel.modulate = Color(1, 1, 1, 0.54)
			p.style.border_color = Color("796b59")
			p.timer.text = "◇"
			p.name.text = ""
			p.cd.visible = false
			continue
		if p.panel.modulate.a < 1.0:
			p.panel.modulate = Color.WHITE
		var remaining: float = abilities.get_cooldown_remaining(id)
		if remaining <= 0.0 and p.cooling:
			p.panel.modulate = Color(1.6, 1.5, 1.3)
			p.panel.create_tween().tween_property(p.panel, "modulate", Color.WHITE, 0.2)
		p.cooling = remaining > 0
		p.timer.text = "%.1f" % remaining if p.cooling else ""
		p.icon.modulate = Color("56596b") if p.cooling else Color.WHITE
		p.name.text = "%s · %d" % [skill.display_name, skill.level]
		p.cd.visible = p.cooling
		if p.cooling:
			var progress := 1.0 - remaining / maxf(skill.get_cooldown(), 0.001)
			p.cd.size = Vector2(92 * clampf(progress, 0, 1), 4)
		p.style.border_color = Color("796b59") if p.cooling else Color("eac47d")
		if chain.accepts(id) and not p.cooling:
			p.style.border_color = accent
			hints.append("%s %s" % [p.key.text, UpgradeSystem.Chain.rune(id)[2] if finish else skill.display_name])
	if _combo_label.visible:
		_combo_label.add_theme_color_override("font_color", accent)
		var cue := "暂无可接招式" if hints.is_empty() else "   ".join(hints)
		_combo_label.add_theme_font_size_override("font_size", 16 if cue.length() > 25 else 20)
		_combo_label.text = "%s   %.1fs    %s    %s" % [UpgradeSystem.Chain.rune(chain.last)[0], chain.remaining, "终结" if finish else "接招", cue]


func _update_items(stats: CharacterStats) -> void:
	var lines: PackedStringArray = []
	var equip_list: Array[String] = []

	if not stats.equipment.is_empty():
		for id: String in stats.equipment:
			var q: int = stats.equipment_quality(id)
			var enh: int = stats.equipment_enhance_level(id)
			var name: String = ItemCatalog.equipment_name(id)
			var suffix: String = " +%d" % enh if enh > 0 else ""
			equip_list.append("[color=#%s]%s%s[/color]" % [EquipmentQuality.color(q).to_html(false), name, suffix])

	var full: bool = stats.equipment.size() >= DropSystem.MAX_EQUIPMENT
	var header: String = "装备 %d/%d%s" % [stats.equipment.size(), DropSystem.MAX_EQUIPMENT,
			"（已满，只升品质）" if full else ""]
	var passive_names: PackedStringArray = []
	for id: String in stats.passives:
		passive_names.append(ItemCatalog.passive_name(id))

	var text: String = ""
	if _items_expanded:
		# 展开：两列表格，30 件也放得下
		lines.append("%s  [Tab 收起]" % header)
		var table: String = "[table=2]"
		for item: String in equip_list:
			table += "[cell]%s  [/cell]" % item
		if equip_list.size() % 2 == 1:
			table += "[cell][/cell]"
		table += "[/table]"
		lines.append(table)
		if not passive_names.is_empty():
			lines.append("被动：" + "、".join(passive_names))
		text = "\n".join(lines)
	else:
		if not equip_list.is_empty():
			lines.append(header)
			for i in mini(COMPACT_ITEMS, equip_list.size()):
				lines.append(equip_list[i])
			if equip_list.size() > COMPACT_ITEMS:
				lines.append("…还有 %d 件 [Tab 展开]" % (equip_list.size() - COMPACT_ITEMS))
		if not passive_names.is_empty():
			lines.append("被动 %d [Tab 查看]" % passive_names.size())
		text = "[right]%s[/right]" % "\n".join(lines)
	if _items_label.text != text:  # 避免每帧重新解析 BBCode
		_items_label.text = text


## Tab：展开 / 收起装备栏。展开时向左加宽成两列。
func toggle_items() -> void:
	_items_expanded = not _items_expanded
	var width: float = 560.0 if _items_expanded else 284.0
	var height: int = EXPANDED_HEIGHT if _items_expanded else COMPACT_HEIGHT
	_place(_items_label, Vector4(1, 0, 1, 0), Vector4(-16 - width, 44, -16, 44 + height))
	_items_label.text = ""  # 强制下一帧重建


func _update_boss() -> void:
	var info: Dictionary = spawner.get_boss_info() if spawner else {}
	_boss_box.visible = not info.is_empty()
	if _boss_box.visible:
		var entity: int = info.get("entity", info.get("index", 0))
		var changed := entity != _boss_entity
		if changed:
			_boss_entity = entity
			on_boss_spawned()
		if changed or info.phase != _boss_phase:
			_boss_phase = info.phase
			_reveal_boss(info)
		var ratio := clampf(float(info.hp) / maxf(1.0, float(info.max_hp)), 0, 1)
		_boss_label.text = "◆   %s     ·     %s      %d%%   ◆" % [info.name,
				["Ⅰ", "Ⅱ", "Ⅲ"][clampi(_boss_phase - 1, 0, 2)], ceili(ratio * 100)]
		_boss_bar.max_value = info.max_hp
		_boss_bar.value = info.hp
		# 更新 Boss 位置
		if info.has("pos"):
			_boss_position = info.pos
	else:
		_boss_entity = -1
		_boss_position = Vector3.ZERO


func _reveal_boss(info: Dictionary) -> void:
	var variant: String = info.get("variant", "corrupted_knight")
	var palette: Array = preload("res://presentation/boss_cue.gd").PALETTES.get(variant, [Color("ff5050")])
	var tint: Color = palette[0]
	var hint := Boss.phase_hint(variant, _boss_phase)
	if hint.is_empty():
		hint = "首领降临    ·    " + str({
			"corrupted_knight": "与骑士保持距离，优先清理援军",
			"frost_lich": "从扇形冰弹的间隙穿过",
			"sand_colossus": "避开巨像脚下的震地范围",
			"rotwood_treant": "横向移动，躲开连续根刺",
			"ember_tyrant": "避开火球弹道",
			"void_reaper": "留意脚下的虚空裂隙",
		}.get(variant, "留意阶段变化"))
	_boss_hint.text = hint
	_boss_hint.add_theme_color_override("font_color", tint.lightened(0.36))
	var fill := _boss_bar.get_theme_stylebox("fill") as StyleBoxFlat
	fill.bg_color = tint.darkened(0.21)
	if _boss_reveal and _boss_reveal.is_valid():
		_boss_reveal.kill()
	_boss_reveal = _boss_box.create_tween()
	_boss_hint.visible = true
	_boss_box.size.y = 0.0
	_boss_hint.modulate.a = 1.0
	_boss_box.modulate = Color(1.6, 1.36, 1.13)
	_boss_reveal.tween_property(_boss_box, "modulate", Color.WHITE, 0.42)
	_boss_reveal.tween_interval(3.5)
	_boss_reveal.tween_property(_boss_hint, "modulate:a", 0.0, 0.42)
	_boss_reveal.tween_callback(func() -> void:
		_boss_hint.hide()
		_boss_box.size.y = 0.0)


## Boss 屏幕外箭头指示器：Boss 出现后 10 秒内，如果 Boss 不在屏幕内，在屏幕边缘显示指向 Boss 的箭头
func _update_boss_indicator() -> void:
	if _boss_entity < 0 or _boss_indicator_time <= 0.0:
		_boss_indicator.visible = false
		return

	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		_boss_indicator.visible = false
		return

	var screen_pos: Vector2 = cam.unproject_position(_boss_position)
	var viewport_size: Vector2 = get_viewport_rect().size

	# 检查 Boss 是否在屏幕内
	var margin: float = 100.0
	var in_screen: bool = screen_pos.x > -margin and screen_pos.x < viewport_size.x + margin \
						and screen_pos.y > -margin and screen_pos.y < viewport_size.y + margin

	# 检查 Boss 是否在镜头后方
	var cam_to_boss: Vector3 = _boss_position - cam.global_position
	var is_behind: bool = cam_to_boss.dot(-cam.global_transform.basis.z) < 0.0

	if in_screen and not is_behind:
		_boss_indicator.visible = false
		return

	# Boss 在屏幕外，显示箭头
	_boss_indicator.visible = true

	# 计算箭头位置：屏幕中心到 Boss 的方向，限制在屏幕边缘
	var center: Vector2 = viewport_size * 0.5
	var direction: Vector2 = (screen_pos - center).normalized()
	var edge_margin: float = 60.0

	# 计算箭头在屏幕边缘的位置
	var t_x: float = INF
	var t_y: float = INF

	if abs(direction.x) > 0.001:
		t_x = ((viewport_size.x - edge_margin if direction.x > 0 else edge_margin) - center.x) / direction.x

	if abs(direction.y) > 0.001:
		t_y = ((viewport_size.y - edge_margin if direction.y > 0 else edge_margin) - center.y) / direction.y

	var t: float = min(t_x, t_y)
	var arrow_pos: Vector2 = center + direction * t

	# 设置箭头位置和旋转
	_boss_indicator_arrow.position = arrow_pos
	_boss_indicator_arrow.rotation = direction.angle() - PI * 0.5  # 箭头尖默认朝 +y，转到朝外指向 Boss


## Boss 出现时调用，重置箭头计时
func on_boss_spawned() -> void:
	_boss_indicator_time = BOSS_INDICATOR_DURATION
