extends HBoxContainer
## Boss 竞技场模式专用 UI 组件
## 显示：Boss击杀进度、存活数、小怪计数、下个Boss倒计时

var _boss_kill_label: Label
var _boss_alive_label: Label
var _minion_label: Label
var _next_boss_label: Label

var arena_mode: RefCounted = null  # BossArenaMode 引用


func _ready() -> void:
	custom_minimum_size = Vector2(300, 60)
	
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	add_child(vbox)
	
	# Boss 击杀进度
	_boss_kill_label = Label.new()
	_boss_kill_label.add_theme_font_size_override("font_size", 18)
	_boss_kill_label.text = "🏆 Boss 击杀: 0 / 8"
	vbox.add_child(_boss_kill_label)
	
	# Boss 存活数
	_boss_alive_label = Label.new()
	_boss_alive_label.add_theme_font_size_override("font_size", 16)
	_boss_alive_label.text = "⚠️  当前存活: 0"
	vbox.add_child(_boss_alive_label)
	
	# 小怪计数
	_minion_label = Label.new()
	_minion_label.add_theme_font_size_override("font_size", 14)
	_minion_label.text = "👾 小怪: 0 / 50"
	vbox.add_child(_minion_label)
	
	# 下个 Boss 倒计时
	_next_boss_label = Label.new()
	_next_boss_label.add_theme_font_size_override("font_size", 14)
	_next_boss_label.text = "⏱️  下个 Boss: --"
	vbox.add_child(_next_boss_label)


func _process(_delta: float) -> void:
	if arena_mode == null or not arena_mode.get("is_active"):
		return
	
	var stats: Dictionary = arena_mode.get_stats()
	
	# 更新 Boss 击杀
	_boss_kill_label.text = "🏆 Boss 击杀: %d / 8" % stats.bosses_killed
	
	# 更新存活数，3个时显示警告色
	var alive: int = stats.bosses_alive
	if alive >= 3:
		_boss_alive_label.add_theme_color_override("font_color", Color(1.0, 0.3, 0.3))
		_boss_alive_label.text = "⚠️  当前存活: %d (危险！)" % alive
	else:
		_boss_alive_label.remove_theme_color_override("font_color")
		_boss_alive_label.text = "⚠️  当前存活: %d" % alive
	
	# 更新小怪计数
	_minion_label.text = "👾 小怪: %d / 50" % stats.minions_spawned
	
	# 更新下个 Boss 倒计时
	var next_time: float = stats.next_boss_in
	if next_time > 0.0:
		var minutes: int = int(next_time) / 60
		var seconds: int = int(next_time) % 60
		_next_boss_label.text = "⏱️  下个 Boss: %d:%02d" % [minutes, seconds]
	else:
		_next_boss_label.text = "⏱️  下个 Boss: 即将出现"
