extends HBoxContainer
## Boss 竞技场模式专用 UI 组件
## 显示：Boss击杀进度、存活数、小怪计数、下个Boss倒计时

var _boss_kill_label: Label
var _boss_alive_label: Label
var _minion_label: Label
var _next_boss_label: Label

var arena_mode: Node = null  # BossArenaMode 引用（主机）
var _client_stats: Dictionary = {}  # 客户端缓存的竞技场统计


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
	var stats: Dictionary = {}

	# 主机：从arena_mode获取实时数据
	if arena_mode != null and arena_mode.get("is_active"):
		stats = arena_mode.get_stats()
	# 客户端：使用缓存的统计数据
	elif not _client_stats.is_empty():
		stats = _client_stats
	else:
		return

	# 更新 Boss 击杀
	_boss_kill_label.text = "🏆 Boss 击杀: %d / 8" % stats.get("bosses_killed", 0)

	# 更新存活数，3个时显示警告色
	var alive: int = stats.get("bosses_alive", 0)
	if alive >= 3:
		_boss_alive_label.add_theme_color_override("font_color", Color(1.0, 0.3, 0.3))
		_boss_alive_label.text = "⚠️  当前存活: %d (危险！)" % alive
	else:
		_boss_alive_label.remove_theme_color_override("font_color")
		_boss_alive_label.text = "⚠️  当前存活: %d" % alive

	# 更新小怪计数
	_minion_label.text = "👾 小怪: %d / 150" % stats.get("minions_spawned", 0)

	# 更新下个 Boss 倒计时
	var next_time: float = stats.get("next_boss_in", 0.0)
	if next_time > 0.0:
		var minutes: int = int(next_time) / 60
		var seconds: int = int(next_time) % 60
		_next_boss_label.text = "⏱️  下个 Boss: %d:%02d" % [minutes, seconds]
	else:
		_next_boss_label.text = "⏱️  下个 Boss: 即将出现"


## 客户端：更新缓存的竞技场统计（从NetSession接收）
func update_client_stats(stats: Dictionary) -> void:
	_client_stats = stats
