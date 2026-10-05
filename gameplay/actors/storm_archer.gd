extends Boss
class_name StormArcher
## Boss 竞技场：风暴射手 - 远程弹幕型
## 保持距离，发射各种箭阵：三连箭、散射箭雨、螺旋箭阵、追踪箭、终结齐射

const KEEP_DIST_MIN: float = 12.0
const KEEP_DIST_MAX: float = 18.0

var _sa_triple: float = 0.0
var _sa_scatter: float = 0.0
var _sa_spiral: float = 0.0
var _sa_tracking: float = 0.0
var _sa_volley: float = 0.0


func _custom_variant(delta: float, dir: Vector3, dist: float) -> Variant:
	# 第1阶段（100%-60%）
	_sa_triple -= delta
	if _sa_triple <= 0.0:
		_sa_triple = 3.0
		_shoot_triple_arrow(dir)
	
	_sa_scatter -= delta
	if _sa_scatter <= 0.0:
		_sa_scatter = 8.0
		_shoot_scatter_rain()
	
	# 第2阶段（60%-30%）
	if phase >= 2:
		_sa_spiral -= delta
		if _sa_spiral <= 0.0:
			_sa_spiral = 10.0
			_shoot_spiral_arrows()
	
	# 第3阶段（30%-0%）
	if phase >= 3:
		_sa_tracking -= delta
		if _sa_tracking <= 0.0:
			_sa_tracking = 5.0
			_shoot_tracking_arrows()
		
		_sa_volley -= delta
		if _sa_volley <= 0.0:
			_sa_volley = 15.0
			_shoot_final_volley(dir)
	
	# 保持距离逻辑
	if dist < KEEP_DIST_MIN:
		return -dir * move_speed() * 0.8  # 后退
	elif dist > KEEP_DIST_MAX:
		return dir * move_speed() * 0.6   # 靠近
	else:
		return Vector3.ZERO  # 保持距离


func _shoot_triple_arrow(dir: Vector3) -> void:
	for i in 3:
		var angle: float = deg_to_rad((i - 1) * 15)
		var arrow_dir: Vector3 = dir.rotated(Vector3.UP, angle)
		var arrow: Node3D = ProjectileScript.new()
		arrow.speed = 20.0
		arrow.hit_radius = 0.6
		arrow.slow = 0.0
		arrow.setup(self, arrow_dir, 90.0 * damage_mult, Color(0.4, 0.8, 1.0), 0.25)
		effects_parent.add_child(arrow)
		arrow.global_position = global_position + Vector3(0, 1.5, 0)


func _shoot_scatter_rain() -> void:
	var target: Node3D = PlayerQuery.nearest_alive(get_tree(), global_position)
	if target == null:
		return
	
	for i in 12:
		var offset: Vector3 = Vector3(randf_range(-8.0, 8.0), 0, randf_range(-8.0, 8.0))
		var pos: Vector3 = target.global_position + offset
		_blast(pos, 1.2, 0.8, 70.0, Color(0.6, 0.9, 1.0, 0.4), "散射箭雨")


func _shoot_spiral_arrows() -> void:
	for i in 16:
		var angle: float = i * TAU / 16.0
		var dir: Vector3 = Vector3(cos(angle), 0, sin(angle))
		var arrow: Node3D = ProjectileScript.new()
		arrow.speed = 18.0
		arrow.spin = deg_to_rad(45.0)  # 逆时针旋转
		arrow.hit_radius = 0.6
		arrow.slow = 0.0
		arrow.setup(self, dir, 80.0 * damage_mult, Color(0.5, 0.85, 1.0), 0.28)
		effects_parent.add_child(arrow)
		arrow.global_position = global_position + Vector3(0, 1.5, 0)


func _shoot_tracking_arrows() -> void:
	for i in 5:
		var target: Node3D = PlayerQuery.nearest_alive(get_tree(), global_position)
		if target == null:
			return
		var dir: Vector3 = ((target.global_position - global_position) * Vector3(1, 0, 1)).normalized()
		var arrow: Node3D = ProjectileScript.new()
		arrow.speed = 12.0
		arrow.homing = deg_to_rad(90.0)  # 可转向
		arrow.lifetime = 4.0
		arrow.hit_radius = 0.7
		arrow.slow = 0.0
		arrow.setup(self, dir, 100.0 * damage_mult, Color(0.7, 0.4, 1.0), 0.3)
		effects_parent.add_child(arrow)
		arrow.global_position = global_position + Vector3(0, 1.5, 0) + dir * (i * 0.3)


func _shoot_final_volley(dir: Vector3) -> void:
	play_attack(EnemyAnimator.Kind.WINDUP, 1.5)
	await get_tree().create_timer(1.5).timeout
	if not is_alive:
		return
	
	# 3排×3列密集箭
	for row in 3:
		for col in 3:
			var h_angle: float = deg_to_rad((col - 1) * 10)
			var v_offset: float = (row - 1) * 0.3
			var arrow_dir: Vector3 = dir.rotated(Vector3.UP, h_angle)
			var arrow: Node3D = ProjectileScript.new()
			arrow.speed = 25.0
			arrow.hit_radius = 0.65
			arrow.slow = 0.0
			arrow.setup(self, arrow_dir, 110.0 * damage_mult, Color(0.3, 0.7, 1.0), 0.32)
			effects_parent.add_child(arrow)
			arrow.global_position = global_position + Vector3(0, 1.5 + v_offset, 0)
