extends Node3D
## 敌方投射物：直线飞行，命中玩家造成伤害。默认是食尸鬼的酸液（慢速 + 命中减速），可以走位躲开。
## Boss 竞技场的弹幕 Boss 通过 speed / homing / spin / hit_radius / slow 定制（追踪箭、螺旋箭阵、大型虚空弹）。

signal dodged(projectile: Node3D)
signal hit_player(projectile: Node3D)

const SPEED: float = 9.0
const LIFETIME: float = 2.5
const HIT_RADIUS: float = 0.9
## 近距离擦身：飞过玩家这么近（米）且没命中，算一次躲避（技巧追踪）
const NEAR_MISS_RADIUS: float = 2.0

var speed: float = SPEED
var lifetime: float = LIFETIME
var hit_radius: float = HIT_RADIUS
## 命中减速（酸液 0.3；弹幕 Boss 设为 0）
var slow: float = 0.3
## 追踪：每秒最多转向的角度（弧度），0 = 不追踪
var homing: float = 0.0
## 螺旋：每秒绕 Y 轴旋转飞行方向的角度（弧度）
var spin: float = 0.0
var _source: Node = null
var _dir: Vector3 = Vector3.FORWARD
var _damage: float = 10.0
var _life: float = LIFETIME
var _source_name: String = "酸液"
var _min_dist: float = INF
## 客户端回放用：只显示、不结算伤害。
var visual_only: bool = false


func setup(source: Node, dir: Vector3, damage: float, color: Color, size: float = 0.3) -> void:
	_source = source
	_dir = dir
	_damage = damage
	if source != null and source.has_method("get_display_name"):
		_source_name = "%s的%s" % [source.get_display_name(), "酸液" if source is not Boss else "弹幕"]
	var mi: MeshInstance3D = MeshInstance3D.new()
	var sphere: SphereMesh = SphereMesh.new()
	sphere.radius = size
	sphere.height = size * 2.0
	mi.mesh = sphere
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = mat
	add_child(mi)


func _ready() -> void:
	_life = lifetime
	add_to_group("enemy_projectiles")


func direction() -> Vector3:
	return _dir


func _physics_process(delta: float) -> void:
	_life -= delta
	if _life <= 0.0:
		_finish_miss()
		return
	if spin != 0.0:
		_dir = _dir.rotated(Vector3.UP, spin * delta)
	if homing > 0.0 and not visual_only:
		var target: Node3D = PlayerQuery.nearest_alive(get_tree(), global_position)
		if target != null:
			var want: Vector3 = ((target.global_position - global_position) * Vector3(1, 0, 1)).normalized()
			var ang: float = _dir.signed_angle_to(want, Vector3.UP)
			_dir = _dir.rotated(Vector3.UP, clampf(ang, -homing * delta, homing * delta))
	global_position += _dir * speed * delta
	if visual_only:
		return
	# 撞墙（障碍物挡住投射物：追踪箭可以绕柱子躲）
	if MapBase.current != null and MapBase.current.is_blocked(global_position, 0.1):
		_finish_miss()
		return
	for p: Node3D in PlayerQuery.alive(get_tree()):
		var d: float = (p.global_position - global_position).length()
		_min_dist = minf(_min_dist, d)
		if d < hit_radius:
			p.take_damage(_damage, _source_name)
			if slow > 0.0:
				p.apply_slow(slow, 1.5)
			hit_player.emit(self)
			queue_free()
			return


## 没命中就消失：如果曾经从玩家身边擦过，算一次躲避。
func _finish_miss() -> void:
	if not visual_only and _min_dist < NEAR_MISS_RADIUS:
		dodged.emit(self)
	queue_free()
