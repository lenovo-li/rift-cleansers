extends Boss
class_name VoidMage
## Boss 竞技场：虚空法师 - 远程弹幕型
## 中距离，虚空弹、裂隙、五芒星阵、弹幕扫射、全屏脉冲

const KEEP_DIST_MIN: float = 8.0
const KEEP_DIST_MAX: float = 14.0
const TELEPORT_HP_INTERVAL: float = 0.15  # 每降低15%血量传送一次

var _vm_bolt: float = 0.0
var _vm_rift: float = 0.0
var _vm_penta: float = 0.0
var _vm_barrage: float = 0.0
var _vm_pulse: float = 0.0
var _last_teleport_hp: float = 1.0


func _custom_variant(delta: float, dir: Vector3, dist: float) -> Variant:
	# 传送机制
	var hp_ratio: float = health_ratio()
	if _last_teleport_hp - hp_ratio >= TELEPORT_HP_INTERVAL:
		_teleport_near()
		_last_teleport_hp = hp_ratio
	
	# 第1阶段（100%-60%）
	_vm_bolt -= delta
	if _vm_bolt <= 0.0:
		_vm_bolt = 2.5
		_shoot_void_bolt(dir)
	
	_vm_rift -= delta
	if _vm_rift <= 0.0:
		_vm_rift = 10.0
		_spawn_void_rifts()
	
	# 第2阶段（60%-30%）
	if phase >= 2:
		_vm_penta -= delta
		if _vm_penta <= 0.0:
			_vm_penta = 12.0
			_spawn_pentagram()
	
	# 第3阶段（30%-0%）
	if phase >= 3:
		_vm_barrage -= delta
		if _vm_barrage <= 0.0:
			_vm_barrage = 6.0
			_shoot_void_barrage(dir)
		
		_vm_pulse -= delta
		if _vm_pulse <= 0.0:
			_vm_pulse = 20.0
			_cast_void_pulse()
	
	# 保持中等距离
	if dist < KEEP_DIST_MIN:
		return -dir * move_speed() * 0.7
	elif dist > KEEP_DIST_MAX:
		return dir * move_speed() * 0.7
	else:
		return Vector3.ZERO


func _teleport_near() -> void:
	var offset: Vector3 = Vector3(randf_range(-5.0, 5.0), 0, randf_range(-5.0, 5.0))
	var new_pos: Vector3 = global_position + offset
	if MapBase.current != null:
		new_pos = MapBase.current.find_free(new_pos, 1.0)
	global_position = new_pos
	# 传送特效（紫色粒子）
	SkillVfx.burst(effects_parent, "void", global_position + Vector3(0, 1, 0), 1.5)


func _shoot_void_bolt(dir: Vector3) -> void:
	var bolt: Node3D = ProjectileScript.new()
	bolt.speed = 15.0
	bolt.hit_radius = 1.0  # 大型能量球
	bolt.slow = 0.0
	bolt.setup(self, dir, 120.0 * damage_mult, Color(0.6, 0.2, 0.8), 0.5)
	effects_parent.add_child(bolt)
	bolt.global_position = global_position + Vector3(0, 1.2, 0)


func _spawn_void_rifts() -> void:
	for _i in 3:
		var target: Node3D = PlayerQuery.nearest_alive(get_tree(), global_position)
		if target == null:
			break
		var pos: Vector3 = target.global_position + Vector3(randf_range(-3.0, 3.0), 0, randf_range(-3.0, 3.0))
		_zones_on_position(pos, 2.5, 0.4, 0.8, 30.0, 4.0, Color(0.4, 0.1, 0.6, 0.5), "虚空裂隙")


func _zones_on_position(pos: Vector3, radius: float, slow: float, fuse: float, dps: float, duration: float, color: Color, source: String) -> void:
	await get_tree().create_timer(fuse).timeout
	if not is_alive:
		return
	var z: Node3D = HazardScript.new()
	z.setup(radius, slow, duration, color)
	z.dps = dps * damage_mult
	z.source_name = source
	effects_parent.add_child(z)
	z.global_position = Vector3(pos.x, 0.0, pos.z)


func _spawn_pentagram() -> void:
	play_attack(EnemyAnimator.Kind.CAST, 1.0)
	var center: Vector3 = global_position
	# 五芒星五个角
	for i in 5:
		var angle: float = i * TAU / 5.0 - PI * 0.5  # 顶点朝上
		var corner: Vector3 = center + Vector3(cos(angle), 0, sin(angle)) * 10.0
		await get_tree().create_timer(0.3).timeout
		if not is_alive:
			return
		var to_center: Vector3 = (center - corner).normalized()
		var bolt: Node3D = ProjectileScript.new()
		bolt.speed = 18.0
		bolt.hit_radius = 0.8
		bolt.slow = 0.0
		bolt.setup(self, to_center, 110.0 * damage_mult, Color(0.5, 0.1, 0.7), 0.4)
		effects_parent.add_child(bolt)
		bolt.global_position = corner + Vector3(0, 1.0, 0)


func _shoot_void_barrage(dir: Vector3) -> void:
	play_attack(EnemyAnimator.Kind.CAST, 3.0)
	# 连续3秒，每0.3秒一发，扫射-45°到+45°
	for i in 10:
		await get_tree().create_timer(0.3).timeout
		if not is_alive:
			return
		var sweep_angle: float = deg_to_rad(lerp(-45.0, 45.0, i / 9.0))
		var sweep_dir: Vector3 = dir.rotated(Vector3.UP, sweep_angle)
		var bolt: Node3D = ProjectileScript.new()
		bolt.speed = 18.0
		bolt.hit_radius = 0.7
		bolt.slow = 0.0
		bolt.setup(self, sweep_dir, 90.0 * damage_mult, Color(0.6, 0.15, 0.75), 0.35)
		effects_parent.add_child(bolt)
		bolt.global_position = global_position + Vector3(0, 1.2, 0)


func _cast_void_pulse() -> void:
	play_attack(EnemyAnimator.Kind.WINDUP, 2.0)
	# 2秒蓄力，周身紫光
	SkillVfx.pulse_ring(effects_parent, global_position, 3.0, Color(0.6, 0.2, 0.9), 2.0)
	await get_tree().create_timer(2.0).timeout
	if not is_alive:
		return
	
	# 全屏大范围攻击（20米）
	_blast(global_position, 20.0, 0.0, 200.0, Color(0.5, 0.1, 0.8, 0.6), "虚空脉冲")
	SkillVfx.shockwave(effects_parent, global_position, 20.0, Color(0.6, 0.2, 0.9), 0.8)
