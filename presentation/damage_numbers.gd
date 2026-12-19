class_name DamageNumbers extends RefCounted
## 飘字：Label3D 池（上限 60），上浮 + 淡出。大伤害更大更黄，燃烧橙色，玩家受伤红色。
## 主机/单人在 Enemy.take_damage 里调用；联机客户端根据快照血量下降估算后调用。

const POOL_SIZE: int = 60
const LIFE: float = 0.7
const BIG_DAMAGE: float = 50.0

enum Kind { NORMAL, BIG, BURN, PLAYER, CRIT, ICE, POISON, LIGHTNING }
const COLORS: Array[Color] = [
	Color(1, 1, 1),           # NORMAL - 白色
	Color(1.0, 0.85, 0.2),    # BIG - 黄色
	Color(1.0, 0.55, 0.15),   # BURN - 橙色
	Color(1.0, 0.3, 0.3),     # PLAYER - 红色
	Color(1.0, 0.9, 0.0),     # CRIT - 金色
	Color(0.4, 0.8, 1.0),     # ICE - 冰蓝
	Color(0.5, 0.9, 0.3),     # POISON - 毒绿
	Color(0.7, 0.5, 1.0)      # LIGHTNING - 紫电
]
const SIZES: Array[int] = [52, 68, 48, 72, 96, 64, 60, 68]

static var _pool: Array[Label3D] = []
static var _next: int = 0
static var _cells := {}
static var _window := -1
static var _host: Node = null
## 设置界面开关（默认开）。
static var enabled: bool = true


static func spawn(parent: Node, pos: Vector3, amount: float, kind: int = -1) -> void:
	if not enabled or parent == null or not parent.is_inside_tree() or amount < 0.5:
		return
	if DisplayServer.get_name() == "headless":
		return
	if kind < 0:
		kind = Kind.BIG if amount >= BIG_DAMAGE else Kind.NORMAL
	var cell := Vector3i(floori(pos.x / 3.0), kind, floori(pos.z / 3.0))
	if kind in [Kind.NORMAL, Kind.BIG]:
		var window := int(Time.get_ticks_msec() / 120)
		if window != _window or not is_instance_valid(_host) or not _host.is_ancestor_of(parent) and parent != _host:
			_window = window
			_cells.clear()
		var prior = _cells.get(cell)
		if is_instance_valid(prior):
			var total := float(prior.get_meta("total")) + amount
			prior.set_meta("total", total)
			prior.text = "Σ%d" % roundi(total)
			return
	var label: Label3D = _acquire(parent)
	if kind in [Kind.NORMAL, Kind.BIG]:
		_cells[cell] = label
		label.set_meta("total", amount)
		label.set_meta("cell", cell)
	label.text = str(roundi(amount))
	label.modulate = COLORS[kind]
	label.font_size = SIZES[kind]
	label.outline_size = 12 if kind != Kind.CRIT else 16
	var jitter: Vector3 = Vector3(randf_range(-0.6, 0.6), 0.0, randf_range(-0.3, 0.3))
	label.global_position = pos + Vector3(0, 2.2, 0) + jitter
	label.visible = true
	# 暴击特效：更大、带弹性动画
	var is_crit: bool = (kind == Kind.CRIT)
	label.scale = Vector3.ONE * (1.8 if is_crit else (1.4 if kind == Kind.BIG else 1.0))
	var tw: Tween = label.create_tween().set_parallel(true)
	label.set_meta("motion", tw)
	tw.tween_property(label, "global_position:y", label.global_position.y + (2.0 if is_crit else 1.6), LIFE).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(label, "scale", Vector3.ONE * (1.2 if is_crit else 1.0), 0.15).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tw.tween_property(label, "modulate:a", 0.0, LIFE * 0.5).set_delay(LIFE * 0.5)
	# 暴击额外旋转效果
	if is_crit:
		tw.tween_property(label, "rotation:y", randf() * PI, LIFE * 0.3)
	tw.chain().tween_callback(func() -> void: label.visible = false)


static func _acquire(parent: Node) -> Label3D:
	var host: Node = parent.get_tree().current_scene if parent.get_tree().current_scene else parent
	if _host != host or not is_instance_valid(_host):
		_host = host
		_pool.clear()
		_next = 0
	if _pool.size() < POOL_SIZE:
		var l: Label3D = Label3D.new()
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.fixed_size = false
		l.pixel_size = 0.01
		l.outline_modulate = Color(0, 0, 0, 0.85)
		l.render_priority = 10
		_host.add_child(l)
		_pool.append(l)
		return l
	# 池满：复用最早的一个（中断它的动画）
	var reuse: Label3D = _pool[_next]
	_next = (_next + 1) % POOL_SIZE
	var motion: Tween = reuse.get_meta("motion")
	if motion.is_valid():
		motion.kill()
	if reuse.has_meta("cell"):
		var old: Vector3i = reuse.get_meta("cell")
		if _cells.get(old) == reuse:
			_cells.erase(old)
		reuse.remove_meta("cell")
	reuse.rotation = Vector3.ZERO
	return reuse
