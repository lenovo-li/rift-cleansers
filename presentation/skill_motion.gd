extends RefCounted
## 一张共享条带网格。顶点着色器按招式弯折成弧刃、焰舌、晶簇、分叉雷击和羽翼。
const Pool = preload("res://gameplay/vfx/mesh_pool.gd")
enum Shape { CUT, SPIRAL, ICE, BOLT, WINGS, FLAME, BEAM, WARD, PULL, FAN, BRIDGE }
# 形态、轨迹数、扭转量、高度/半径、持续时间
const FORMS := {
	"shield_bash": [Shape.CUT, 3, 1.22, 0.84, 0.59],
	"whirlwind": [Shape.SPIRAL, 4, 2.5, 0.9, 0.94],
	"taunt": [Shape.PULL, 10, 0.48, 0.36, 0.72],
	"charge": [Shape.FAN, 5, 0.46, 0.5, 0.52],
	"ground_slam": [Shape.ICE, 12, 0.18, 0.48, 0.80],
	"reflect_aura": [Shape.WARD, 5, 1.5, 1.0, 1.0],
	"earthquake": [Shape.ICE, 15, -0.28, 0.58, 0.98],
	"iron_wall": [Shape.WARD, 8, 0.3, 1.34, 1.1],
	"war_cry": [Shape.SPIRAL, 6, -1.05, 1.1, 0.80],
	"flame_cleave": [Shape.CUT, 4, 1.32, 0.65, 0.66],
	"fireball": [Shape.FLAME, 9, 0.76, 1.18, 0.78],
	"ice_lance": [Shape.FAN, 7, 0.72, 0.82, 0.62],
	"frost_nova": [Shape.ICE, 16, 0.45, 0.51, 0.95],
	"chain_lightning": [Shape.BOLT, 4, 0.48, 2.6, 0.62],
	"meteor": [Shape.FLAME, 13, 1.12, 1.04, 0.96],
	"storm_field": [Shape.SPIRAL, 5, -2.4, 1.15, 1.2],
	"thunderstorm": [Shape.SPIRAL, 5, -1.42, 0.7, 0.73],
	"frost_barrier": [Shape.ICE, 10, -0.1, 1.02, 1.0],
	"arcane_barrage": [Shape.SPIRAL, 3, 3.3, 1.12, 0.8],
	"lava_blast": [Shape.FLAME, 14, -0.35, 1.5, 1.1],
	"shadow_step": [Shape.CUT, 2, -1.22, 1.0, 0.65],
	"fan_of_knives": [Shape.FAN, 11, 1.32, 0.34, 0.65],
	"death_mark": [Shape.WARD, 4, -1.7, 1.3, 1.15],
	"blade_flurry": [Shape.SPIRAL, 7, 1.48, 0.73, 0.86],
	"smoke_bomb": [Shape.FLAME, 6, -1.8, 0.82, 0.88],
	"execute": [Shape.CUT, 2, 1.54, 1.25, 0.56],
	"eviscerate": [Shape.CUT, 5, -0.9, 0.7, 0.6],
	"shadow_clone": [Shape.SPIRAL, 2, -3.8, 1.2, 1.15],
	"backstab": [Shape.CUT, 1, 1.84, 1.1, 0.48],
	"poison_blade": [Shape.FLAME, 5, 1.6, 0.87, 0.74],
	"holy_nova": [Shape.WINGS, 14, 0.58, 0.9, 1.0],
	"smite": [Shape.BEAM, 6, 1.25, 2.0, 0.78],
	"sanctuary": [Shape.WARD, 12, -0.5, 0.62, 1.38],
	"divine_shield": [Shape.WARD, 6, 2.2, 1.0, 1.1],
	"blessing": [Shape.WINGS, 10, 0.28, 1.34, 1.14],
	"divine_intervention": [Shape.BEAM, 9, -2.0, 1.38, 1.12],
	"guardian_angel": [Shape.WINGS, 16, 0.97, 1.2, 1.34],
	"purify": [Shape.SPIRAL, 6, 1.9, 1.4, 0.91],
	"resurrection": [Shape.WINGS, 12, 1.35, 1.5, 1.4],
	"holy_wrath": [Shape.BOLT, 5, 0.28, 2.0, 0.76],
}
const ENDINGS := {
	"不破城塞": ["iron_wall", "87dcff"], "崩山": ["earthquake", "ff913b"],
	"日陨": ["meteor", "ff5723"], "极夜": ["frost_nova", "6ffcff"],
	"追魂": ["shadow_step", "c088ff"], "蚀骨": ["poison_blade", "83ff45"],
	"晨曦": ["guardian_angel", "ffea98"], "断罪": ["smite", "ffaf47"],
}
static var _pool := Pool.new(28)
static var _grids := {}


static func _grid(count: int) -> ArrayMesh:
	if _grids.has(count):
		return _grids[count]
	var vertices := PackedVector3Array()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	for i in count:
		for j in 33:
			var k := vertices.size()
			for side in 2:
				vertices.append(Vector3(i, 0, 0))
				uv.append(Vector2(j / 32.0, side))
			if j < 32:
				indices.append_array(PackedInt32Array([k, k+1, k+2, k+1, k+3, k+2]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.custom_aabb = AABB(Vector3(-3, -1, -3), Vector3(6, 5, 6))
	_grids[count] = mesh
	print_verbose("[Survive.Motion] created ribbons=%d" % count)
	return mesh


static func warmup(root: Node3D) -> void:
	for form in FORMS.values():
		_grid(form[1])
	var sample := VfxKit.spawn(root, _grid(3), "motion", Color.TRANSPARENT)
	if sample != null:
		sample.set_instance_shader_parameter("form", Vector4(Shape.CUT, 3, 1, 1))
		sample.set_instance_shader_parameter("age", 0.4)


static func clear() -> void:
	print_verbose("[Survive.Motion] release grids=%d" % _grids.size())
	_pool.clear()
	_grids.clear()


static func _emit(parent: Node, point: Vector3, direction: Vector3, form: Array, radius: float, tint: Color, delay: float) -> void:
	var mi := _pool.acquire(parent, VfxKit.material("motion"))
	if mi == null:
		print_verbose("[Survive.Motion] budget full, skip shape=%d" % form[0])
		return
	mi.mesh = _grid(form[1])
	var yaw := atan2(-direction.x, -direction.z) if direction.length_squared() > 0.001 else 0.0
	mi.global_transform = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * radius), Vector3(point.x, 0.13, point.z))
	mi.set_instance_shader_parameter("tint", tint)
	mi.set_instance_shader_parameter("form", Vector4(form[0], form[1], form[2], form[3]))
	mi.set_instance_shader_parameter("age", 0.0)
	var tween := mi.create_tween()
	tween.tween_method(func(t: float): mi.set_instance_shader_parameter("age", t), 0.0, 1.0, form[4]).set_delay(delay)
	tween.tween_callback(mi.hide)


static func play(parent: Node, id: String, point: Vector3, facing: Vector3, radius: float, tint: Color, delay: float, info: Dictionary) -> void:
	var form: Array = FORMS[id]
	if info.has("angle"):
		form = form.duplicate()
		form[2] = info.angle
	_emit(parent, point, facing, form, info.get("extent", radius), tint, delay)
	if info.get("depth", 0) < 2:
		return
	var center: Vector3 = info.point
	var offset: Vector3 = (center - info.from) * Vector3(1, 0, 1)
	var distance := offset.length()
	if distance > 1.0:
		_emit(parent, info.from, offset, [Shape.BRIDGE, 2, 1.0, minf(0.55, 2.4 / distance), 0.45], distance, tint, 0.0)
	else:
		_emit(parent, center, facing, [Shape.SPIRAL, 2, -3.5, 1.2, 0.6], 2.1, tint, 0.04)
	if info.depth == 3 and ENDINGS.has(info.label):
		var ending: Array = ENDINGS[info.label]
		_emit(parent, center, facing, FORMS[ending[0]], 5.15, Color(ending[1], tint.a), 0.24)
