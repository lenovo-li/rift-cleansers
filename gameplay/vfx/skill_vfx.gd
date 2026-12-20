class_name SkillVfx extends RefCounted
## 技能视觉特效助手
const Projectiles = preload("res://gameplay/vfx/projectile_fx.gd")

const CONE_COLOR: Color = Color(0.3, 0.6, 1.0, 0.4)
const WHIRL_COLOR: Color = Color(0.3, 1.0, 0.4, 0.3)
const FLAME_COLOR: Color = Color(1.0, 0.35, 0.05, 0.4)

## 联机：主机设置后，每次调用特效都会把参数交给 recorder(event: Array)，由 NetSession 转发给客户端回放。
static var recorder: Callable = Callable()


## 为 true 时 record 不录制：特效内部调用其他已录制特效（如飞行物落地的冲击波）时用，
## 客户端回放外层事件时会自己播放内层效果，避免重复。
static var _mute: bool = false


static func record(event: Array) -> void:
	if recorder.is_valid() and not _mute:
		recorder.call(event)


## 每帧驱动一个特效根节点：step(elapsed, delta) 返回 false 时提前结束；结束后释放 root。
static func _run(root: Node, duration: float, step: Callable) -> void:
	var elapsed: float = 0.0
	while elapsed < duration and is_instance_valid(root) and root.is_inside_tree():
		await root.get_tree().process_frame
		if not is_instance_valid(root):
			return
		var dt: float = root.get_process_delta_time()
		elapsed += dt
		if not step.call(elapsed, dt):
			break
	if is_instance_valid(root):
		root.queue_free()


## 在 groups 里找离 pos 最近（水平距离）且存活的节点。
static func _resolve(tree: SceneTree, groups: Array, pos: Vector3, max_dist: float = 2.5) -> Node3D:
	var best: Node3D = null
	var best_d: float = max_dist * max_dist
	for g: String in groups:
		for n: Node in tree.get_nodes_in_group(g):
			var n3: Node3D = n as Node3D
			if n3 == null or ("is_alive" in n3 and not n3.is_alive) or ("is_dead" in n3 and n3.is_dead):
				continue
			var d: Vector3 = (n3.global_position - pos) * Vector3(1, 0, 1)
			if d.length_squared() < best_d:
				best_d = d.length_squared()
				best = n3
	return best


static func _player_by_slot(tree: SceneTree, slot: int) -> Node3D:
	for p: Node in tree.get_nodes_in_group("players"):
		if int(p.get("net_slot")) == slot:
			return p as Node3D
	return null


static func _make_material(color: Color) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = scaled_color(color)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return mat



static func _add_material(color: Color) -> StandardMaterial3D:
	var mat: StandardMaterial3D = _make_material(color)
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.no_depth_test = false
	return mat


## 盾击 / 斩击：身前一道月牙刀光从一侧扫到另一侧，地面同时扫过一道淡一些的弧光。
## 盾击、影行者普攻、刀扇（扇形时）共用。
static func shield_bash(parent: Node, origin: Vector3, facing: Vector3, radius: float, color: Color = CONE_COLOR) -> void:
	record(["cone", origin, facing, radius, color])
	if not VfxKit.enabled() or parent == null or not parent.is_inside_tree():
		return
	var root: Node3D = Node3D.new()
	parent.add_child(root)
	root.global_transform = Transform3D(VfxKit.facing_basis(facing), Vector3(origin.x, 0.0, origin.z))
	var tint: Color = Color(color, minf(1.0, color.a * 2.2))
	var arcs: Array[MeshInstance3D] = []
	# 腰部高度、略微倾斜的主刀光（随机左右倾，连续挥砍不会完全一样）
	var high: MeshInstance3D = VfxKit.spawn(root, "SlashArc", "slash", tint)
	if high != null:
		high.transform = Transform3D(Basis(Vector3.FORWARD, randf_range(-0.25, 0.25)).scaled(Vector3.ONE * radius), Vector3(0, 0.9, 0))
		arcs.append(high)
	var low: MeshInstance3D = VfxKit.spawn(root, "SlashArc", "slash", Color(tint, tint.a * 0.45))
	if low != null:
		low.transform = Transform3D(Basis.from_scale(Vector3(radius * 1.1, 1.0, radius * 1.1)), Vector3(0, 0.08, 0))
		arcs.append(low)
	var sweep: Callable = func(v: float) -> void:
		for mi: MeshInstance3D in arcs:
			if is_instance_valid(mi):
				mi.set_instance_shader_parameter("progress", v)
	var tw: Tween = root.create_tween()
	tw.tween_method(sweep, 0.0, 1.0, 0.28).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(root.queue_free)


## 跟随施法者的持续光环（anchored 区域）。style 与四档进化（tier 1/3/5/8）：
## whirl   旋风带 + 环绕巨剑：3 段巨剑更亮；5 段第三道外圈旋风 + 4 把剑；8 段剑身转为火焰、沿圈喷火
## blades  飞刀环：3 段 8 把；5 段内外两圈反向；8 段刀身血红、沿圈溅火花
## storm   法阵 + 落雷：3 段落雷更密；5 段反向旋转的第二层法阵；8 段落雷变粗并周期性冲击波
## reflect 护罩 + 法阵：3 段格栅护罩；5 段环绕盾纹（对应光环伤害）；8 段 6 面盾纹 + 外圈能量环
static func whirlwind(parent: Node, caster: Node3D, radius: float, duration: float, color: Color = WHIRL_COLOR,
		style: String = "whirl", tier: int = 1) -> void:
	record(["whirl", int(caster.get("net_slot")), radius, duration, color, style, tier])
	if not VfxKit.enabled() or parent == null or not parent.is_inside_tree():
		return
	var root: Node3D = Node3D.new()
	parent.add_child(root)
	root.global_position = Vector3(caster.global_position.x, 0.0, caster.global_position.z)
	var tint: Color = Color(color, 1.0)
	var spin: float = 5.0
	var counter: Array[Node3D] = []  # 反向旋转的子节点
	match style:
		"whirl":
			var rings: int = 3 if tier >= 5 else 2
			for i in rings:
				var sw: MeshInstance3D = VfxKit.spawn(root, "Swirl", "slash",
						Color(Color(1.0, 0.55, 0.2) if tier >= 8 and i == rings - 1 else tint, 0.8 - 0.2 * i))
				if sw != null:
					var s: float = 1.0 - 0.2 * i if i < 2 else 1.18
					sw.transform = Transform3D(Basis(Vector3.UP, PI * i).scaled(Vector3(radius, 1.0 + 0.3 * i, radius) * s),
							Vector3(0, 0.15 + 0.35 * mini(i, 1), 0))
					sw.set_instance_shader_parameter("progress", -1.0)
			var swords: int = 4 if tier >= 5 else 2
			for i in swords:
				var sword: MeshInstance3D = VfxKit.spawn(root, "Greatsword", "solid",
						Color(1.0, 0.6, 0.3) if tier >= 8 else Color(0.9, 1.0, 0.95))
				if sword != null:
					var a: float = TAU * i / swords
					var out: Vector3 = Vector3(sin(a), 0, cos(a))
					# 剑尖朝外、剑身平躺，随根节点旋转扫过一圈
					sword.transform = Transform3D(Basis.looking_at(out, Vector3.UP).scaled(Vector3.ONE * radius * 0.42),
							out * radius * 0.15 + Vector3(0, 0.9, 0))
					sword.set_instance_shader_parameter("glow", 2.2 if tier >= 3 else 1.2)
			spin = 9.0 if tier < 8 else 11.0
		"blades":
			var sw: MeshInstance3D = VfxKit.spawn(root, "Swirl", "slash", Color(tint, 0.5))
			if sw != null:
				sw.transform = Transform3D(Basis.from_scale(Vector3(radius, 0.8, radius)), Vector3(0, 0.3, 0))
				sw.set_instance_shader_parameter("progress", -1.0)
			var blade_tint: Color = Color(1.0, 0.35, 0.4) if tier >= 8 else Color(0.95, 0.9, 1.0)
			var n: int = 8 if tier >= 3 else 6
			for ring in (2 if tier >= 5 else 1):
				var holder: Node3D = root
				if ring == 1:
					holder = Node3D.new()
					root.add_child(holder)
					counter.append(holder)
				for i in n:
					var dagger: MeshInstance3D = VfxKit.spawn(holder, "Dagger", "solid", blade_tint)
					if dagger != null:
						var a: float = TAU * (i + 0.5 * ring) / n
						var out: Vector3 = Vector3(sin(a), 0, cos(a))
						var tangent: Vector3 = Vector3.UP.cross(out) * (1.0 if ring == 0 else -1.0)
						dagger.transform = Transform3D(Basis.looking_at(tangent, Vector3.UP).scaled(Vector3.ONE * 1.3),
								out * radius * (0.8 if ring == 0 else 0.45) + Vector3(0, 1.0 - 0.3 * ring, 0))
						dagger.set_instance_shader_parameter("glow", 1.4 if tier < 8 else 2.4)
			spin = 7.0
		"storm":
			for layer in (2 if tier >= 5 else 1):
				var holder: Node3D = root
				if layer == 1:
					holder = Node3D.new()
					root.add_child(holder)
					counter.append(holder)
				var rune: MeshInstance3D = VfxKit.spawn(holder, VfxKit.decal_mesh(), "decal", Color(tint, 0.9 - 0.3 * layer),
						"rune_circle" if layer == 0 else "glow_ring")
				if rune != null:
					var rr: float = radius * (1.0 if layer == 0 else 0.6)
					rune.transform = Transform3D(Basis.from_scale(Vector3(rr, 1.0, rr)), Vector3(0, 0.06 + 0.02 * layer, 0))
					rune.set_instance_shader_parameter("pulse", 0.25)
			var sw: MeshInstance3D = VfxKit.spawn(root, "Swirl", "slash", Color(tint, 0.35 if tier < 3 else 0.55))
			if sw != null:
				sw.transform = Transform3D(Basis.from_scale(Vector3(radius, 2.2, radius)), Vector3(0, 0.2, 0))
				sw.set_instance_shader_parameter("progress", -1.0)
			spin = 1.2
		"reflect":
			var dome: MeshInstance3D = VfxKit.spawn(root, "Dome", "fresnel", tint)
			if dome != null:
				dome.transform = Transform3D(Basis.from_scale(Vector3(radius, radius * 0.75, radius)), Vector3.ZERO)
			if tier >= 3:
				var lattice: MeshInstance3D = VfxKit.spawn(root, "LatticeDome", "fresnel", Color(tint, 0.9))
				if lattice != null:
					lattice.transform = Transform3D(Basis.from_scale(Vector3(radius, radius * 0.75, radius) * 1.02), Vector3.ZERO)
			var rune: MeshInstance3D = VfxKit.spawn(root, VfxKit.decal_mesh(), "decal", Color(tint, 0.7), "pulse_sigil")
			if rune != null:
				rune.transform = Transform3D(Basis.from_scale(Vector3(radius, 1.0, radius)), Vector3(0, 0.06, 0))
			if tier >= 5:
				var shields: int = 6 if tier >= 8 else 3
				for i in shields:
					var sh: MeshInstance3D = VfxKit.spawn(root, "ShieldRune", "solid", Color(1.0, 0.85, 0.45))
					if sh != null:
						var a: float = TAU * i / shields
						var out: Vector3 = Vector3(sin(a), 0, cos(a))
						sh.transform = Transform3D(Basis.looking_at(-out, Vector3.UP).scaled(Vector3.ONE * 1.4),
								out * radius * 1.05 + Vector3(0, 1.0, 0))
						sh.set_instance_shader_parameter("glow", 1.6)
			if tier >= 8:
				var outer: MeshInstance3D = VfxKit.spawn(root, VfxKit.decal_mesh(), "decal", Color(1.0, 0.55, 0.25, 0.8), "glow_ring")
				if outer != null:
					outer.transform = Transform3D(Basis.from_scale(Vector3(radius, 1, radius) * 1.3), Vector3(0, 0.07, 0))
					outer.set_instance_shader_parameter("pulse", 0.3)
			spin = 0.8 if tier < 5 else 1.6
	var fx_timer: Array[float] = [0.0, 0.0]
	var caster_id: int = caster.get_instance_id()  # 施法者可能中途离开（断线），不直接捕获
	var step: Callable = func(t: float, dt: float) -> bool:
		var cs: Node3D = instance_from_id(caster_id) as Node3D
		if cs == null or not cs.is_inside_tree():
			return false
		root.global_position = Vector3(cs.global_position.x, 0.0, cs.global_position.z)
		root.rotate_y(dt * spin)
		for h: Node3D in counter:
			h.rotate_y(-dt * spin * 2.5)
		var f: float = clampf(t / 0.2, 0.0, 1.0) * clampf((duration - t) / 0.4, 0.0, 1.0)
		for c: Node in root.find_children("*", "GeometryInstance3D", true, false):
			(c as GeometryInstance3D).set_instance_shader_parameter("fade", f)
		fx_timer[0] -= dt
		fx_timer[1] -= dt
		match style:
			"storm":
				if fx_timer[0] <= 0.0:
					fx_timer[0] = randf_range(0.12, 0.3) * (0.6 if tier >= 3 else 1.0)
					var a: float = randf() * TAU
					var p: Vector3 = root.global_position + Vector3(cos(a), 0, sin(a)) * radius * sqrt(randf())
					var bolt: Color = Color(0.85, 0.85, 1.0, 1.0) if tier >= 8 else Color(0.75, 0.8, 1.0, 1.0)
					_arc_impl(parent, p + Vector3(randf_range(-0.8, 0.8), 4.5, randf_range(-0.8, 0.8)), p + Vector3(0, 0.1, 0), bolt, false)
					if tier >= 8:
						_arc_impl(parent, p + Vector3(randf_range(-0.8, 0.8), 4.5, randf_range(-0.8, 0.8)), p + Vector3(0, 0.1, 0), bolt, false)
					ParticleFx.burst(parent, "spark", p + Vector3(0, 0.3, 0), 0.6 if tier < 8 else 0.9, Color(0.7, 0.8, 1.0))
				if tier >= 8 and fx_timer[1] <= 0.0:
					fx_timer[1] = 1.0
					_shockwave_local(parent, root.global_position, radius, Color(0.6, 0.7, 1.0, 0.8), 0.5)
			"whirl":
				if tier >= 8 and fx_timer[0] <= 0.0:
					fx_timer[0] = 0.1
					var a: float = randf() * TAU
					ParticleFx.burst(parent, "fire", root.global_position + Vector3(cos(a), 0.5, sin(a)) * radius * 0.85, 0.4,
							Color(1.0, 0.5, 0.15))
			"blades":
				if tier >= 8 and fx_timer[0] <= 0.0:
					fx_timer[0] = 0.15
					var a: float = randf() * TAU
					ParticleFx.burst(parent, "spark", root.global_position + Vector3(cos(a), 1.0, sin(a)) * radius * 0.8, 0.5,
							Color(1.0, 0.4, 0.45))
			"reflect":
				if tier >= 5 and fx_timer[0] <= 0.0:
					fx_timer[0] = 0.5  # 与光环伤害节奏一致
					_shockwave_local(parent, root.global_position, radius, Color(1.0, 0.8, 0.35, 0.6), 0.4)
		return true
	_run(root, duration, step)


## 不录制的冲击波（持续特效内部周期性播放；客户端回放外层特效时自己播放）。
static func _shockwave_local(parent: Node, center: Vector3, radius: float, color: Color, duration: float) -> void:
	var was: bool = _mute
	_mute = true
	shockwave(parent, center, radius, color, duration)
	_mute = was


## 地面区域（非跟随）。kind：flame 地裂 + 持续火苗；frost 冰刺丛；smoke 烟团；holy 旋转法阵 + 光柱；slam 地裂尘土。
## 线段形区域（盾击 8 段火焰带、火球燃烧线）沿线段铺一条并在线上冒火。
static func ground_zone(parent: Node, a: Vector3, b: Vector3, half_width: float, duration: float, color: Color = FLAME_COLOR,
		kind: String = "") -> void:
	record(["zone", a, b, half_width, duration, color, kind])
	if not VfxKit.enabled() or parent == null or not parent.is_inside_tree():
		return
	var dir: Vector3 = (b - a) * Vector3(1, 0, 1)
	var length: float = dir.length()
	var line: bool = length >= 0.01
	var root: Node3D = Node3D.new()
	parent.add_child(root)
	var mid: Vector3 = (a + b) * 0.5
	root.global_transform = Transform3D(VfxKit.facing_basis(dir) if line else Basis.IDENTITY, Vector3(mid.x, 0.0, mid.z))
	var base := VfxKit.spawn(root, VfxKit.decal_mesh(), "zone", color)
	base.position = Vector3(0, 0.054, 0)
	base.scale = Vector3(half_width, 1, half_width + length * 0.5)
	base.set_instance_shader_parameter("extension", length * 0.5 / maxf(half_width, 0.01))
	var tint: Color = Color(color, 1.0)
	var decor: Array[Node3D] = []
	if not line:
		match kind:
			"flame", "slam":
				var crack: MeshInstance3D = VfxKit.spawn(root, VfxKit.decal_mesh(), "decal",
						Color(1.0, 0.4, 0.1, 0.5) if kind == "flame" else Color(0.8, 0.55, 0.3, 0.22), "crack")
				if crack != null:
					crack.transform = Transform3D(Basis(Vector3.UP, randf() * TAU).scaled(Vector3(half_width, 1, half_width) * 1.1),
							Vector3(0, 0.07, 0))
			"frost":
				var n: int = clampi(int(half_width * 2.5), 5, 12)
				for i in n:
					var sp: MeshInstance3D = VfxKit.spawn(root, "IceSpikes", "solid", Color(0.85, 0.95, 1.0))
					if sp == null:
						continue
					var ang: float = TAU * i / n + randf_range(-0.2, 0.2)
					var r: float = half_width * randf_range(0.35, 0.85)
					var s: float = randf_range(0.5, 0.9)
					sp.transform = Transform3D(Basis(Vector3.UP, randf() * TAU), Vector3(cos(ang), 0, sin(ang)) * r)
					sp.scale = Vector3(s, 0.01, s)
					sp.set_instance_shader_parameter("glow", 0.9)
					sp.create_tween().tween_property(sp, "scale", Vector3(s, s, s), 0.3).set_delay(i * 0.02) \
							.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			"smoke":
				for i in 7:
					var puff: MeshInstance3D = VfxKit.spawn(root, "SmokePuff", "solid", Color(0.75, 0.7, 0.85, 0.75))
					if puff == null:
						continue
					var ang: float = TAU * i / 7.0 + randf_range(-0.3, 0.3)
					var r: float = 0.0 if i == 0 else half_width * randf_range(0.35, 0.8)
					var s: float = randf_range(0.9, 1.4) * (1.3 if i == 0 else 1.0)
					puff.transform = Transform3D(Basis(Vector3.UP, randf() * TAU).scaled(Vector3.ONE * 0.05), Vector3(cos(ang), 0, sin(ang)) * r)
					puff.set_instance_shader_parameter("glow", 0.15)
					puff.create_tween().tween_property(puff, "scale", Vector3.ONE * s, 0.35).set_trans(Tween.TRANS_BACK) \
							.set_ease(Tween.EASE_OUT)
					decor.append(puff)
			"holy":
				var rune: MeshInstance3D = VfxKit.spawn(root, VfxKit.decal_mesh(), "decal", Color(tint, 0.9), "rune_circle")
				if rune != null:
					rune.transform = Transform3D(Basis.from_scale(Vector3(half_width, 1, half_width)), Vector3(0, 0.07, 0))
					decor.append(rune)
				var column: MeshInstance3D = VfxKit.spawn(root, "Beam", "beam", Color(tint, 0.12))
				if column != null:
					column.transform = Transform3D(Basis.from_scale(Vector3(half_width, 5.0, half_width)), Vector3.ZERO)
	var fx_timer: Array[float] = [0.0]
	var step: Callable = func(t: float, dt: float) -> bool:
		var f: float = clampf((duration - t) / minf(0.6, duration * 0.5), 0.0, 1.0)
		base.set_instance_shader_parameter("fade", f)
		for c: Node in root.get_children():
			if c is GeometryInstance3D and c != base:
				(c as GeometryInstance3D).set_instance_shader_parameter("fade", f)
		for i in decor.size():
			var d: Node3D = decor[i]
			if is_instance_valid(d):
				d.rotate_y(dt * (0.5 if kind == "holy" else 0.3 * (1 if i % 2 else -1)))
		fx_timer[0] -= dt
		if fx_timer[0] <= 0.0 and f > 0.5:
			var p: Vector3
			if line:
				p = a.lerp(b, randf()) + dir.cross(Vector3.UP).normalized() * randf_range(-half_width, half_width) * 0.6
			else:
				var ang: float = randf() * TAU
				p = Vector3(mid.x, 0, mid.z) + Vector3(cos(ang), 0, sin(ang)) * half_width * sqrt(randf()) * 0.85
			match kind:
				"flame":
					fx_timer[0] = 0.12 if line else 0.18
					ParticleFx.burst(parent, "fire", p + Vector3(0, 0.3, 0), 0.45, Color(1.0, 0.5, 0.15))
				"frost":
					fx_timer[0] = 0.4
					ParticleFx.burst(parent, "shard", p + Vector3(0, 0.4, 0), 0.35, Color(0.7, 0.9, 1.0))
				"smoke":
					fx_timer[0] = 0.3
					ParticleFx.burst(parent, "smoke", p + Vector3(0, 0.6, 0), 0.9, Color(0.4, 0.36, 0.48, 0.6))
				"holy":
					fx_timer[0] = 0.22
					ParticleFx.burst(parent, "star", p + Vector3(0, 0.2, 0), 0.4, Color(1.0, 0.92, 0.55))
				_:
					fx_timer[0] = 999.0
		return true
	_run(root, duration, step)


## 一次性扩散圆盘：从 0 扩到 radius 并淡出（嘲讽、震地、爆燃、碎裂、治疗、爆炸等）。
static func pulse_ring(parent: Node, center: Vector3, radius: float, color: Color, duration: float = 0.35) -> void:
	record(["ring", center, radius, color, duration])
	if not VfxKit.enabled() or parent == null or not parent.is_inside_tree():
		return
	# Blender 渲染的多层能量环贴图，从小扩到 radius
	var mi: MeshInstance3D = VfxKit.decal(parent, "glow_ring", center, radius * 0.1, Color(color, minf(1.0, color.a * 2.0)))
	if mi == null:
		return
	mi.global_position.y = 0.08
	var fade: Callable = func(v: float) -> void: VfxKit.set_fade(mi, v)
	var tween: Tween = mi.create_tween().set_parallel(true)
	tween.tween_property(mi, "scale", Vector3(radius, 1.0, radius), duration).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_method(fade, 1.0, 0.0, duration).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(mi.queue_free)


## 冲锋拖尾：起点到终点的发光长条，快速淡出。
static func dash_trail(parent: Node, a: Vector3, b: Vector3, width: float, color: Color) -> void:
	record(["trail", a, b, width, color])
	if parent == null or not parent.is_inside_tree() or a.distance_to(b) < 0.1:
		return
	var mi: MeshInstance3D = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(width, a.distance_to(b))
	mi.mesh = plane
	parent.add_child(mi)
	_filament(mi, color, false, 0.4)
	var mid: Vector3 = (a + b) * 0.5
	mi.global_transform = Transform3D(VfxKit.aim_basis(b - a), Vector3(mid.x, maxf(mid.y, 0.06), mid.z))
	var tween: Tween = mi.create_tween().set_parallel(true)
	tween.tween_property(mi, "scale", Vector3(0.3, 1.0, 1.0), 0.4)
	tween.chain().tween_callback(mi.queue_free)


## 天降光柱（牧师惩击）：滚动能量的光柱从宽到窄收束，底部闪一下法阵。
static func pillar(parent: Node, pos: Vector3, radius: float, height: float, color: Color) -> void:
	record(["pillar", pos, radius, height, color])
	if parent == null or not parent.is_inside_tree():
		return
	var beam: MeshInstance3D = VfxKit.spawn(parent, "Beam", "beam", Color(color, 1.0))
	if beam == null:
		return
	beam.global_transform = Transform3D(Basis.from_scale(Vector3(radius * 1.6, height * 1.6, radius * 1.6)), Vector3(pos.x, 0.0, pos.z))
	var rune: MeshInstance3D = VfxKit.decal(parent, "rune_circle", pos, radius * 2.5, Color(color, 0.9))
	var tw: Tween = beam.create_tween().set_parallel(true)
	tw.tween_property(beam, "scale", Vector3(radius * 0.25, height * 1.6, radius * 0.25), 0.5).set_ease(Tween.EASE_IN) \
			.set_trans(Tween.TRANS_QUAD)
	tw.tween_method(func(v: float) -> void: VfxKit.set_fade(beam, v), 1.0, 0.0, 0.5).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(beam.queue_free)
	VfxKit.fade_out(rune, 0.6)


# ---------- M3：打击感特效（全部经 record 录制，联机客户端同样回放） ----------

const ShockwaveShader: Shader = preload("res://presentation/shaders/shockwave.gdshader")
const DissolveShader: Shader = preload("res://presentation/shaders/dissolve.gdshader")
const MAX_GHOSTS: int = 40

static var _shock_mat: ShaderMaterial = null
static var _dissolve_mat: ShaderMaterial = null
const MeshPool = preload("res://gameplay/vfx/mesh_pool.gd")
static var _ghost_pool := MeshPool.new(MAX_GHOSTS)
static var _wave_pool := MeshPool.new(24)


static func _noise_tex() -> NoiseTexture2D:
	return VfxKit.noise()


## 冲击波环：从中心扩散到 radius，带噪声扰动（震地、盾击 5 段、爆燃、Boss 阶段）。
static func shockwave(parent: Node, center: Vector3, radius: float, color: Color, duration: float = 0.45) -> void:
	record(["shock", center, radius, color, duration])
	if parent == null or not parent.is_inside_tree() or not VfxKit.enabled():
		return
	if _shock_mat == null:
		_shock_mat = ShaderMaterial.new()
		_shock_mat.shader = ShockwaveShader
		_shock_mat.set_shader_parameter("noise_tex", _noise_tex())
	var mi := _wave_pool.acquire(parent, _shock_mat)
	if mi == null:
		return
	if mi.mesh == null:
		mi.mesh = PlaneMesh.new()
	mi.scale = Vector3(radius * 1.1, 1.0, radius * 1.1)
	mi.global_position = Vector3(center.x, 0.1, center.z)
	mi.set_instance_shader_parameter("wave_color", scaled_color(color))
	mi.set_instance_shader_parameter("progress", 0.0)
	var tw: Tween = mi.create_tween()
	# 线性时间；半径的 ease-out 在 shader 里做，淡出不会被提前
	tw.tween_method(func(v: float) -> void: mi.set_instance_shader_parameter("progress", v), 0.0, 1.0, duration)
	tw.tween_callback(mi.hide)


## 粒子爆发（见 ParticleFx.PRESETS）。
static func burst(parent: Node, preset: String, pos: Vector3, scale: float = 1.0, color: Color = Color(0, 0, 0, 0)) -> void:
	record(["burst", preset, pos, scale, color])
	ParticleFx.burst(parent, preset, pos, scale, color)


## 锯齿电弧（盾击 3 段连锁、连锁闪电）：a 到 b 之间的折线（离地 1 米），闪两下后消失，两端溅火花。
static func arc(parent: Node, a: Vector3, b: Vector3, color: Color) -> void:
	record(["arc", a, b, color])
	_arc_impl(parent, a + Vector3(0, 1, 0), b + Vector3(0, 1, 0), color, true)


## 不录制的电弧（端点已是世界坐标）。雷暴光环的随机落雷也用它。
static func _arc_impl(parent: Node, a: Vector3, b: Vector3, color: Color, sparks: bool) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	if not VfxKit.enabled() or a.is_equal_approx(b):
		return
	var ribbon := MeshInstance3D.new()
	var mesh := ImmediateMesh.new()
	var length := a.distance_to(b)
	var n := clampi(ceili(length * 2.4), 5, 24)
	var side := (b - a).cross(Vector3.UP).normalized()
	if side.length_squared() < 0.01:
		side = Vector3.RIGHT
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in n + 1:
		var t := float(i) / n
		var offset := Vector3.ZERO
		if i != 0 and i != n:
			offset = side * randf_range(-0.29, 0.29) + Vector3.UP * randf_range(-0.19, 0.19)
		var center := (b - a) * t + offset
		var width := side * randf_range(0.22, 0.37)
		mesh.surface_set_uv(Vector2(0, t))
		mesh.surface_add_vertex(center - width)
		mesh.surface_set_uv(Vector2(1, t))
		mesh.surface_add_vertex(center + width)
	mesh.surface_end()
	ribbon.mesh = mesh
	parent.add_child(ribbon)
	ribbon.global_position = a
	_filament(ribbon, color, true, 0.26)
	if sparks:
		ParticleFx.burst(parent, "spark", b, 0.5, Color(color, 1.0))


static var _filament_mat: ShaderMaterial


static func _filament(mi: MeshInstance3D, color: Color, bolt: bool, duration: float) -> void:
	if _filament_mat == null:
		_filament_mat = ShaderMaterial.new()
		_filament_mat.shader = preload("res://presentation/shaders/filament.gdshader")
	mi.material_override = _filament_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_instance_shader_parameter("tint", scaled_color(color))
	mi.set_instance_shader_parameter("bolt", bolt)
	var tw := mi.create_tween()
	var fade := func(v: float) -> void: mi.set_instance_shader_parameter("fade", v)
	if bolt:
		tw.tween_method(fade, 1.0, 0.18, duration * 0.2)
		tw.tween_method(fade, 0.18, 1.0, duration * 0.2)
	tw.tween_method(fade, 1.0, 0.0, duration * (0.6 if bolt else 1.0))
	if bolt:
		tw.tween_callback(mi.queue_free)


enum Fall { COLLAPSE, ASCEND, BREAK, BURST }


static func fall_mode(id: String) -> int:
	match id:
		"frost_wraith", "necromancer", "frost_lich", "void_reaper": return Fall.ASCEND
		"skeleton", "sand_scarab", "sand_colossus", "rotwood_treant": return Fall.BREAK
		"imp", "bloater", "spore_shambler", "ember_tyrant": return Fall.BURST
	return Fall.COLLAPSE


## Copy pose and orientation before releasing the actor. Clients use their interpolated view.
static func death(parent: Node, source: MeshInstance3D, id: String, color: Color, elite: bool) -> void:
	if not VfxKit.enabled() or not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	var mode := fall_mode(id)
	var mid := source.global_position + Vector3.UP * 0.73 * source.scale.x
	var preset: String = ["debris", "magic", "shard", "smoke"][mode]
	if id in ["imp", "ember_tyrant"]:
		preset = "fire"
	ParticleFx.burst(parent, preset, mid, 1.0 if elite else 0.65, color)
	if elite:
		ParticleFx.burst(parent, "star", mid, 0.64, color)
	if source.mesh == null:
		return
	if _dissolve_mat == null:
		_dissolve_mat = ShaderMaterial.new()
		_dissolve_mat.shader = DissolveShader
		_dissolve_mat.set_shader_parameter("noise_tex", _noise_tex())
		print_verbose("[Survive.Fall] initialized capacity=%d" % MAX_GHOSTS)
	var mi := _ghost_pool.acquire(parent, _dissolve_mat)
	if mi == null:
		return
	mi.mesh = source.mesh
	mi.global_transform = source.global_transform
	mi.extra_cull_margin = 2.5
	mi.set_instance_shader_parameter("progress", 0.0)
	mi.set_instance_shader_parameter("mode", mode)
	mi.set_instance_shader_parameter("edge_color", color.lightened(0.25))
	mi.set_instance_shader_parameter("base_color", color if source.mesh is PrimitiveMesh else Color.WHITE)
	for key in ["anim_a", "anim_b"]:
		var pose = source.get_instance_shader_parameter(key)
		mi.set_instance_shader_parameter(key, pose if pose is Vector4 else Vector4.ZERO)
	var duration: float = [0.66, 0.8, 0.59, 0.43][mode]
	var tw := mi.create_tween()
	tw.tween_method(func(t: float) -> void: mi.set_instance_shader_parameter("progress", t), 0.0, 1.0, duration * (1.23 if elite else 1.0))
	tw.tween_callback(mi.hide)


static var _contacts := MeshPool.new(16)
static var _contact_material: ShaderMaterial
static var _quad: QuadMesh


## Capture world positions and owner now, since the target may die before the missile arrives.
static func contact(parent: Node, origin: Vector3, pos: Vector3, strength: int, tint: Color, flight := "") -> void:
	record(["contact", origin, pos, strength, tint, flight])
	if not VfxKit.enabled() or not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	var color := scaled_color(Color("ff9a2b") if strength == 3 else tint)
	var local := source_slot == local_slot
	var direction := pos - origin
	if MISSILE_SPEED.has(flight):
		var delay: float = direction.length() / MISSILE_SPEED[flight]
		parent.create_tween().tween_callback(_strike.bind(parent, pos, direction, strength, color, local)).set_delay(delay)
	else:
		_strike(parent, pos, direction, strength, color, local)


static func _strike(parent: Node, pos: Vector3, direction: Vector3, strength: int, tint: Color, local: bool) -> void:
	if local and shake_enabled:
		var camera := parent.get_viewport().get_camera_3d()
		if camera and camera.has_method("kick"):
			camera.kick(direction, 1.6 * strength)
	if local and strength == 3:
		HitStop.trigger(parent.get_tree(), 0.032)
	flash_contact(parent, pos + Vector3.UP, direction, strength, tint)


static func flash_contact(parent: Node, pos: Vector3, direction: Vector3, strength: int, tint: Color) -> void:
	if _contact_material == null:
		_contact_material = ShaderMaterial.new()
		_contact_material.shader = preload("res://presentation/shaders/contact.gdshader")
		_quad = QuadMesh.new()
		_quad.size = Vector2.ONE * 2.2
		print_verbose("[Survive.Contact] created pool capacity=16")
	var mi := _contacts.acquire(parent, _contact_material)
	if not mi:
		return
	mi.mesh = _quad
	mi.extra_cull_margin = 1.5
	mi.global_position = pos
	mi.set_instance_shader_parameter("tint", tint)
	mi.set_instance_shader_parameter("age", 0.0)
	mi.set_instance_shader_parameter("power", 0.56 + 0.43 * strength)
	mi.set_instance_shader_parameter("tilt", atan2(direction.z * 0.7, direction.x) + 0.24)
	var tw := mi.create_tween()
	tw.tween_method(func(t: float) -> void: mi.set_instance_shader_parameter("age", t), 0.0, 1.0, 0.10 + strength * 0.04)
	tw.tween_callback(mi.hide)


# Pattern family, number of facets, hue, radius. One shared, pooled draw per cast.
const TRACES := {
	"shield_bash": [0, 5, "77d7ff", 3.0], "whirlwind": [4, 3, "ffaf53", 3.4],
	"taunt": [0, 9, "ff8856", 3.1], "charge": [0, 4, "ffe6a1", 2.8],
	"ground_slam": [6, 8, "ffab51", 4.6], "reflect_aura": [0, 6, "69dfff", 2.2],
	"earthquake": [6, 13, "ed8833", 5.3], "iron_wall": [0, 8, "afdeff", 2.6],
	"war_cry": [0, 12, "ff6756", 3.6], "flame_cleave": [1, 4, "ff632b", 3.6],
	"fireball": [1, 7, "ff6c1e", 3.0], "ice_lance": [2, 4, "72ceff", 2.2],
	"frost_nova": [2, 6, "72ecff", 5.6], "chain_lightning": [3, 5, "948cff", 2.6],
	"meteor": [6, 10, "ff5c26", 5.3], "storm_field": [3, 7, "577fff", 3.8],
	"thunderstorm": [3, 11, "c2a7ff", 4.7], "frost_barrier": [2, 8, "abf8ff", 3.3],
	"arcane_barrage": [5, 3, "bc86ff", 2.5], "lava_blast": [1, 9, "f84419", 4.4],
	"shadow_step": [4, 2, "bd6cff", 2.9], "fan_of_knives": [4, 9, "e2c5ff", 3.8],
	"death_mark": [5, 4, "ff3780", 1.9], "blade_flurry": [4, 6, "df7cff", 3.0],
	"smoke_bomb": [1, 4, "9e78ff", 3.1], "execute": [4, 2, "ff2658", 3.5],
	"eviscerate": [4, 3, "ff4e75", 2.7], "shadow_clone": [4, 4, "a673fd", 3.2],
	"backstab": [4, 1, "fb4eb5", 2.7], "poison_blade": [4, 5, "8eff59", 2.5],
	"holy_nova": [5, 8, "ffcd68", 4.5], "smite": [5, 4, "fff0b4", 3.0],
	"sanctuary": [5, 12, "83ffbf", 4.8], "divine_shield": [0, 6, "fff2ae", 2.5],
	"blessing": [5, 5, "ffd55c", 2.7], "divine_intervention": [5, 10, "ffc46a", 4.2],
	"guardian_angel": [5, 6, "ffefa4", 3.6], "purify": [5, 7, "52fce1", 3.4],
	"resurrection": [5, 9, "ffeea4", 4.8], "holy_wrath": [3, 8, "ffdb77", 3.3],
}
const Motion = preload("res://presentation/skill_motion.gd")
static var _traces := MeshPool.new(18)


static func trace_cast(parent: Node, id: String, point: Vector3, tier: int, delay: float,
		facing := Vector3.FORWARD, combo := {}) -> void:
	if not TRACES.has(id):
		return
	record(["trace_cast", id, point, tier, delay, facing, combo])
	if not VfxKit.enabled() or not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	if combo.get("depth", 0) == 3 and source_slot == local_slot:
		parent.get_tree().call_group("combo_hud", "show_finisher", id)
	var spec: Array = TRACES[id]
	var tint := scaled_color(Color(spec[2], 0.74))
	if tint.a <= 0.0:
		return
	var radius := float(spec[3]) * (1.0 + minf(tier - 1, 7) * 0.032)
	Motion.play(parent, id, point, facing, radius, tint, delay, combo)
	tint.a *= 0.59
	if delay > 0.0:
		parent.create_tween().tween_callback(_draw_trace.bind(parent, point, spec, tier, tint)).set_delay(delay)
	else:
		_draw_trace(parent, point, spec, tier, tint)


static func _draw_trace(parent: Node, point: Vector3, spec: Array, tier: int, tint: Color) -> void:
	var mi := _traces.acquire(parent, VfxKit.material("trace"))
	if mi == null:
		return
	var radius := float(spec[3]) * (0.78 + minf(tier, 8) * 0.035)
	mi.mesh = VfxKit.decal_mesh()
	mi.global_position = Vector3(point.x, 0.086, point.z)
	mi.scale = Vector3(radius, 1, radius)
	mi.set_instance_shader_parameter("tint", tint)
	mi.set_instance_shader_parameter("design", Vector4(spec[0], spec[1], tier, -1 if int(spec[1]) % 2 else 1))
	mi.set_instance_shader_parameter("age", 0.0)
	var tw := mi.create_tween()
	tw.tween_method(func(age: float) -> void: mi.set_instance_shader_parameter("age", age), 0.0, 1.0, 0.36 + 0.025 * tier)
	tw.tween_callback(mi.hide)


static func reset_counters() -> void:
	Motion.clear()
	_traces.clear()
	if _contact_material:
		print_verbose("[Survive.Contact] released pool")
	_contacts.clear()
	_contact_material = null
	_quad = null
	_shock_mat = null
	_dissolve_mat = null
	print_verbose("[Survive.Fall] release pool")
	_ghost_pool.clear()
	_wave_pool.clear()


## 震屏。slot >= 0 时只震该槽位玩家的屏幕（联机时由主机转发给对应客户端）。
static func shake(tree: SceneTree, strength: float, _slot: int = -1) -> void:
	shake_local(tree, strength)


## 设置里关闭震屏时为 false（Settings.apply 写入）。
static var shake_enabled: bool = true

## 技能特效透明度缩放（0.3-1.0），降低可减少眼花缭乱（Settings.apply 写入）。
static var vfx_opacity_scale: float = 1.0
static var teammate_opacity: float = 0.6
static var local_slot := 0
# 仅在同步生成技能表现时设置。-1 为环境与敌方预警，延迟回调需捕获并恢复来源。
static var source_slot := -1


static func scaled_color(color: Color) -> Color:
	if source_slot < 0:
		return color
	var opacity := vfx_opacity_scale
	if source_slot != local_slot:
		opacity *= teammate_opacity
	return Color(color, color.a * opacity)


static func shake_local(tree: SceneTree, strength: float) -> void:
	if tree == null or tree.root == null or not shake_enabled:
		return
	var cam: Camera3D = tree.root.get_viewport().get_camera_3d()
	if cam and cam.has_method("shake"):
		cam.shake(strength)


## 盾击四段视觉进化（文档 05 §5「四档视觉成长」）：
## 1 段 小而清楚：蓝色刀光 + 火花；3 段 更亮 + 连锁电弧（由技能结果给出）；
## 5 段 形态质变：刀光变大 + 蓝色冲击波；8 段 环境级：橙红刀光 + 火焰 + 大冲击波。
static func shield_bash_tiered(parent: Node, origin: Vector3, facing: Vector3, radius: float, tier: int,
		hit_points: Array, chain_links: Array) -> void:
	var cone: Color = CONE_COLOR
	match tier:
		3: cone = Color(0.45, 0.75, 1.0, 0.55)
		5: cone = Color(0.55, 0.85, 1.0, 0.6)
		8: cone = Color(1.0, 0.5, 0.15, 0.6)
	shield_bash(parent, origin, facing, radius, cone)
	for p: Vector3 in hit_points:
		burst(parent, "spark", p + Vector3(0, 1, 0), 1.0 if tier < 8 else 1.3,
				Color(1.0, 0.6, 0.2) if tier >= 8 else Color(0.7, 0.9, 1.0))
	for link: Array in chain_links:
		arc(parent, link[0], link[1], Color(0.6, 0.85, 1.0, 0.9))
	if tier >= 5:
		shockwave(parent, origin + facing * radius * 0.6, radius * 1.5,
				Color(1.0, 0.55, 0.2, 1.0) if tier >= 8 else Color(0.5, 0.8, 1.0, 1.0))
	if tier >= 8:
		for i in 3:
			burst(parent, "fire", origin + facing * radius * (0.3 + 0.3 * i), 1.0)


## 陨石落地爆炸（冲击波 + 火焰爆裂 + 焦黑地裂 + 可选的第二圈冲击波）。
static func meteor_impact(parent: Node, center: Vector3, radius: float, second_wave: bool) -> void:
	shockwave(parent, center, radius, Color(1.0, 0.4, 0.1, 1.0), 0.5)
	burst(parent, "fire", center + Vector3(0, 0.8, 0), radius * 0.15, Color(1.0, 0.5, 0.1))
	burst(parent, "debris", center + Vector3(0, 0.5, 0), radius * 0.2, Color(0.35, 0.25, 0.2))
	crack_decal(parent, center, radius * 0.9, Color(1.0, 0.45, 0.1), 2.5)
	if second_wave:
		await parent.get_tree().create_timer(0.25).timeout
		if is_instance_valid(parent):
			shockwave(parent, center, radius * 1.6, Color(1.0, 0.5, 0.2, 0.6), 0.4)


# ---------- 技能特效精修：Blender 生成的特效网格（vfx_kit.glb）+ 着色器 ----------

## 飞行物：kind -> 飞行速度（米/秒）。伤害在施放瞬间已结算，这里只是表现，飞行时间都很短。
const MISSILE_SPEED: Dictionary = {"fire": 34.0, "ice": 46.0, "knife": 40.0, "bolt": 55.0, "crystal": 50.0, "holy": 42.0}


## 地裂焦痕：先亮后暗、慢慢消失（陨石、火球落点）。
static func crack_decal(parent: Node, pos: Vector3, radius: float, color: Color, duration: float) -> void:
	record(["crack", pos, radius, color, duration])
	if not VfxKit.enabled():
		return
	var mi: MeshInstance3D = VfxKit.decal(parent, "crack", pos, radius, Color(color, 0.45))
	if mi == null:
		return
	mi.rotate_y(randf() * TAU)
	var tw: Tween = mi.create_tween()
	tw.tween_method(func(v: float) -> void: VfxKit.set_fade(mi, v), 1.0, 0.35, duration * 0.3)
	tw.tween_method(func(v: float) -> void: VfxKit.set_fade(mi, v), 0.35, 0.0, duration * 0.7)
	tw.tween_callback(mi.queue_free)


## 飞行物：从 a 飞到 b，落地播放命中效果。kind：
## fire 火球 / ice 冰枪 / knife 飞刀 / bolt 法球 / crystal 元素水晶（术士普攻）/ holy 圣光十字（牧师普攻）。
## size 为命中效果的大小（火球爆炸半径等）；tier 1-8 放大飞行物、拖尾和落地效果。
## 落地效果不单独录制，客户端回放飞行物时自己播放。
static func missile(parent: Node, kind: String, a: Vector3, b: Vector3, color: Color, size: float = 1.0, tier: int = 1) -> void:
	Projectiles.missile(parent, kind, a, b, color, size, tier)


static func meteor_fall(parent: Node, center: Vector3, radius: float, delay: float, tier: int = 1) -> void:
	Projectiles.meteor_fall(parent, center, radius, delay, tier)


## 四档：shield 3 段脚下盾纹、5 段外层格栅；bless 3 段圣光纹、5 段 5 颗光点、8 段头顶光冠；mark 5 段减速环、8 段大血刃。
static func buff(parent: Node, kind: String, pos: Vector3, duration: float, color: Color, tier: int = 1) -> void:
	record(["buff", kind, pos, duration, color, tier])
	if not VfxKit.enabled() or parent == null or not parent.is_inside_tree():
		return
	var target: Node3D = _resolve(parent.get_tree(), ["players"] if kind != "mark" else ["enemies", "enemy_views"], pos)
	if target == null:
		return
	var root: Node3D = Node3D.new()
	parent.add_child(root)
	root.global_position = Vector3(pos.x, 0.0, pos.z)
	var tint: Color = Color(color, 1.0)
	var spin: float = 1.0
	var motes: Array[MeshInstance3D] = []
	var head: MeshInstance3D = null
	var crown: MeshInstance3D = null
	match kind:
		"shield":
			var shells: Array = ["Dome", "LatticeDome"] if tier >= 5 else ["Dome"]
			for part: String in shells:
				var dome: MeshInstance3D = VfxKit.spawn(root, part, "fresnel", tint if part == "Dome" else Color(0.85, 0.95, 1.0))
				if dome != null:
					var s: Vector3 = Vector3(1.3, 1.6, 1.3) * (1.0 if part == "Dome" else 1.03)
					dome.scale = Vector3.ONE * 0.1
					dome.create_tween().tween_property(dome, "scale", s, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			if tier >= 3:
				var sigil: MeshInstance3D = VfxKit.spawn(root, VfxKit.decal_mesh(), "decal", Color(tint, 0.6), "pulse_sigil")
				if sigil != null:
					sigil.transform = Transform3D(Basis.from_scale(Vector3(1.4, 1, 1.4)), Vector3(0, 0.06, 0))
			spin = 0.6
		"bless":
			var rune: MeshInstance3D = VfxKit.spawn(root, VfxKit.decal_mesh(), "decal", Color(tint, 0.6),
					"holy_sigil" if tier >= 3 else "rune_circle")
			if rune != null:
				rune.transform = Transform3D(Basis.from_scale(Vector3(1.1, 1, 1.1)), Vector3(0, 0.06, 0))
			if tier >= 8:
				crown = VfxKit.spawn(root, "Halo", "solid", Color(1.0, 0.9, 0.6))
				if crown != null:
					crown.transform = Transform3D(Basis.from_scale(Vector3.ONE * 1.1), Vector3(0, 2.4, 0))
					crown.set_instance_shader_parameter("glow", 2.0)
			for i in (5 if tier >= 5 else 3):
				var m: MeshInstance3D = VfxKit.spawn(root, VfxKit.sphere(), "fresnel", tint)
				if m != null:
					var a: float = TAU * i / (5.0 if tier >= 5 else 3.0)
					m.transform = Transform3D(Basis.from_scale(Vector3.ONE * 0.12), Vector3(cos(a), 1.0, sin(a)) * Vector3(0.9, 1, 0.9))
					motes.append(m)
			spin = 2.5
		"mark":
			var rune: MeshInstance3D = VfxKit.spawn(root, VfxKit.decal_mesh(), "decal", Color(tint, 0.8), "rune_circle")
			if rune != null:
				rune.transform = Transform3D(Basis.from_scale(Vector3(0.9, 1, 0.9)), Vector3(0, 0.06, 0))
				rune.set_instance_shader_parameter("pulse", 0.3)
			head = VfxKit.spawn(root, "Dagger", "solid", tint)
			if head != null:
				# 刀尖朝下悬在头顶
				head.transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5).scaled(Vector3.ONE * 1.1), Vector3(0, 2.9, 0))
				head.set_instance_shader_parameter("glow", 2.0 + 0.3 * tier)
				if tier >= 8:
					head.scale *= 1.5
			if tier >= 5:
				# 5 段减速：脚下多一圈冰蓝色能量环
				var slow: MeshInstance3D = VfxKit.spawn(root, VfxKit.decal_mesh(), "decal", Color(0.6, 0.8, 1.0, 0.7), "glow_ring")
				if slow != null:
					slow.transform = Transform3D(Basis.from_scale(Vector3(1.2, 1, 1.2)), Vector3(0, 0.07, 0))
			spin = 2.0
	# 按实例 id 跟随：目标（敌人 / 敌人视图）随时可能被释放，lambda 不直接捕获它
	var target_id: int = target.get_instance_id()
	var step: Callable = func(t: float, dt: float) -> bool:
		var tg: Node3D = instance_from_id(target_id) as Node3D
		if tg == null or not tg.is_inside_tree() or ("is_alive" in tg and not tg.is_alive) \
				or ("is_dead" in tg and tg.is_dead):
			return false
		root.global_position = Vector3(tg.global_position.x, 0.0, tg.global_position.z)
		root.rotate_y(dt * spin)
		var f: float = clampf(t / 0.2, 0.0, 1.0) * clampf((duration - t) / 0.5, 0.0, 1.0)
		for c: Node in root.get_children():
			if c is GeometryInstance3D:
				(c as GeometryInstance3D).set_instance_shader_parameter("fade", f)
		for i in motes.size():
			motes[i].position.y = 1.0 + 0.35 * sin(t * 3.0 + i * 2.1)
		if head != null:
			head.position.y = 2.9 + 0.12 * sin(t * 4.0)
		if crown != null:
			crown.rotate_y(-dt * spin * 1.6)
		return true
	_run(root, duration, step)


## 瞬移 / 冲锋残影：沿 a→b 留下 count 个发光的角色剪影，依次淡出（影步、冲锋）。
static func afterimage(parent: Node, slot: int, a: Vector3, b: Vector3, color: Color, count: int = 4) -> void:
	record(["ghost", slot, a, b, color, count])
	if not VfxKit.enabled() or parent == null or not parent.is_inside_tree():
		return
	var player: Node3D = _player_by_slot(parent.get_tree(), slot)
	var mesh: Mesh = player.get("ghost_mesh") as Mesh if player != null else null
	if mesh == null:
		return
	for i in count:
		var t: float = float(i) / maxf(1.0, count - 1.0)
		ghost_at(parent, mesh, a.lerp(b, t), b - a, color, 0.25 + 0.2 * t)


## 角色身体动作（PlayerRig.ACTIONS）：录制后各端让对应槽位的玩家摆出姿势。
static func pose(parent: Node, slot: int, action: String, duration: float = -1.0) -> void:
	record(["pose", slot, action, duration])
	if parent == null or not parent.is_inside_tree():
		return
	var player: Node3D = _player_by_slot(parent.get_tree(), slot)
	if player != null and player.has_method("play_pose"):
		player.play_pose(action, duration)


## 单个残影（不录制）。玩家高速移动时本地也会调用。
static func ghost_at(parent: Node, mesh: Mesh, pos: Vector3, dir: Vector3, color: Color, life: float) -> void:
	var g: MeshInstance3D = VfxKit.spawn(parent, mesh, "fresnel", Color(color, 1.0))
	if g == null:
		return
	g.global_transform = Transform3D(VfxKit.facing_basis(dir), Vector3(pos.x, 0.0, pos.z))
	var tw: Tween = g.create_tween()
	tw.tween_method(func(v: float) -> void: VfxKit.set_fade(g, v), 0.9, 0.0, life)
	tw.tween_callback(g.queue_free)


## 处决：目标身上交叉两道血红刀光（X 形），第二刀略晚。
static func execute_slash(parent: Node, center: Vector3, facing: Vector3, radius: float, color: Color) -> void:
	record(["xslash", center, facing, radius, color])
	if not VfxKit.enabled() or parent == null or not parent.is_inside_tree():
		return
	var root: Node3D = Node3D.new()
	parent.add_child(root)
	root.global_transform = Transform3D(VfxKit.facing_basis(facing), Vector3(center.x, 1.2, center.z))
	for i in 2:
		var pivot: Node3D = Node3D.new()
		root.add_child(pivot)
		pivot.rotation.z = 0.9 if i == 0 else -0.9
		var arc_mi: MeshInstance3D = VfxKit.spawn(pivot, "SlashArc", "slash", Color(color, 1.0))
		if arc_mi == null:
			continue
		# 弧线最前端（半径处）正好落在目标身上
		arc_mi.transform = Transform3D(Basis.from_scale(Vector3.ONE * radius), Vector3(0, 0, radius))
		arc_mi.set_instance_shader_parameter("progress", 0.0)
		var sweep: Callable = func(v: float) -> void: arc_mi.set_instance_shader_parameter("progress", v)
		var tw: Tween = arc_mi.create_tween()
		tw.tween_interval(0.09 * i)
		tw.tween_method(sweep, 0.0, 1.0, 0.25)
	var life: Tween = root.create_tween()
	life.tween_interval(0.45)
	life.tween_callback(root.queue_free)




## 冰霜新星：一圈冰刺从地面刺出再缩回（兼容旧调用）。
static func frost_burst(parent: Node, center: Vector3, radius: float) -> void:
	spike_ring(parent, center, radius, "ice")


## 一圈尖刺从地面刺出再缩回。style：ice 冰刺（冰霜新星、冰枪落点）/ rock 岩刺（震地、盾击 8 段、处决）。
static func spike_ring(parent: Node, center: Vector3, radius: float, style: String = "ice", count: int = 0) -> void:
	record(["spikes", center, radius, style, count])
	if not VfxKit.enabled() or parent == null or not parent.is_inside_tree():
		return
	var ice: bool = style == "ice"
	var n: int = count if count > 0 else clampi(int(radius * 2.2), 8, 16)
	for i in n:
		var sp: MeshInstance3D = VfxKit.spawn(parent, "IceSpikes" if ice else "RockSpikes", "solid",
				Color(0.38, 0.83, 1.0) if ice else Color(1.0, 0.92, 0.85))
		if sp == null:
			continue
		var a: float = TAU * i / n + randf_range(-0.15, 0.15)
		var r: float = radius * randf_range(0.55, 0.95)
		var s: float = randf_range(0.8, 1.3) * (1.0 if ice else 1.2)
		sp.global_transform = Transform3D(Basis(Vector3.UP, randf() * TAU), center * Vector3(1, 0, 1) + Vector3(cos(a), 0, sin(a)) * r)
		sp.scale = Vector3(s, 0.01, s)
		sp.set_instance_shader_parameter("glow", 1.0 if ice else 0.15)
		var tw: Tween = sp.create_tween()
		tw.tween_interval(r / radius * 0.12)
		tw.tween_property(sp, "scale", Vector3(s, s * (1.95 if ice else 1.2), s), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_interval(0.5 if ice else 0.7)
		tw.tween_property(sp, "scale", Vector3(s, 0.01, s), 0.3).set_ease(Tween.EASE_IN)
		tw.tween_callback(sp.queue_free)
	if not ice:
		ParticleFx.burst(parent, "debris", center + Vector3(0, 0.4, 0), radius * 0.2, Color(0.45, 0.35, 0.25))


## 地面法阵动画。mode：expand 从小扩大并淡出（施法、爆发）；implode 从大收缩到中心（嘲讽拉拢）；
## flash 原地亮起、旋转后淡出（标记、落点）。mask 为地面贴图名（rune_circle / holy_sigil / pulse_sigil / glow_ring）。
static func rune(parent: Node, center: Vector3, radius: float, color: Color, mode: String = "expand", duration: float = 0.5,
		mask: String = "rune_circle") -> void:
	record(["rune", center, radius, color, mode, duration, mask])
	if not VfxKit.enabled() or parent == null or not parent.is_inside_tree():
		return
	var mi: MeshInstance3D = VfxKit.decal(parent, mask, center, radius, Color(color, 1.0))
	if mi == null:
		return
	mi.rotate_y(randf() * TAU)
	var from_s: float = 0.3
	var to_s: float = 1.0
	match mode:
		"implode":
			from_s = 1.5
			to_s = 0.15
		"flash":
			from_s = 0.85
			to_s = 1.05
	mi.scale = Vector3(radius * from_s, 1, radius * from_s)
	var a: float = color.a
	var fade: Callable = func(v: float) -> void:
		# 0→1：前 20% 淡入，后面淡出；同时自转
		VfxKit.set_fade(mi, a * (clampf(v / 0.2, 0.0, 1.0) if mode != "expand" else 1.0) * clampf((1.0 - v) / 0.6, 0.0, 1.0))
		mi.rotate_y(0.04 if mode != "implode" else -0.08)
	var tw: Tween = mi.create_tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(radius * to_s, 1, radius * to_s), duration) \
			.set_ease(Tween.EASE_IN if mode == "implode" else Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_method(fade, 0.0, 1.0, duration)
	tw.chain().tween_callback(mi.queue_free)


## 铁卫普攻：脚下盾纹扩散 + 一圈盾徽向外推开。count 面盾徽；tint 为盾纹颜色（烈焰核心时橙色）。
static func shield_pulse(parent: Node, center: Vector3, radius: float, tint: Color, count: int = 6) -> void:
	record(["spulse", center, radius, tint, count])
	if not VfxKit.enabled() or parent == null or not parent.is_inside_tree():
		return
	var sigil: MeshInstance3D = VfxKit.decal(parent, "pulse_sigil", center, radius * 0.3, Color(tint, 0.8))
	if sigil != null:
		var sfade: Callable = func(v: float) -> void: VfxKit.set_fade(sigil, v)
		var st: Tween = sigil.create_tween().set_parallel(true)
		st.tween_property(sigil, "scale", Vector3(radius, 1, radius), 0.3).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		st.tween_method(sfade, 1.0, 0.0, 0.35).set_ease(Tween.EASE_IN)
		st.chain().tween_callback(sigil.queue_free)
	var spin: float = randf() * TAU
	for i in count:
		var sh: MeshInstance3D = VfxKit.spawn(parent, "ShieldRune", "solid", Color(tint.lerp(Color.WHITE, 0.4), 1.0))
		if sh == null:
			continue
		var a: float = spin + TAU * i / count
		var out: Vector3 = Vector3(sin(a), 0, cos(a))
		var base: Vector3 = center * Vector3(1, 0, 1) + Vector3(0, 0.9, 0)
		sh.global_transform = Transform3D(Basis.looking_at(-out, Vector3.UP), base + out * radius * 0.3)
		sh.set_instance_shader_parameter("glow", 1.5)
		var move: Callable = func(v: float) -> void:
			sh.global_position = base + out * radius * lerpf(0.3, 0.95, v)
			VfxKit.set_fade(sh, 1.0 - v * v)
		var tw: Tween = sh.create_tween()
		tw.tween_method(move, 0.0, 1.0, 0.32).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tw.tween_callback(sh.queue_free)


## 着色器预热：进场时把每种特效材质 × 网格在地面下方各画几帧，避免第一次施放时编译着色器卡顿。
static func warmup(parent: Node, at: Vector3) -> void:
	if not VfxKit.enabled() or parent == null or not parent.is_inside_tree():
		return
	var root: Node3D = Node3D.new()
	parent.add_child(root)
	root.global_position = at + Vector3(0, -3.0, 0)
	Motion.warmup(root)
	var parts: Array = ["SlashArc", "Swirl", "Beam", "Dagger", "Greatsword", "Meteor", "IceLance", "IceSpikes", "Dome",
		"SmokePuff", "ShieldRune", "Crystal", "HolyCross", "Halo", "RockSpikes", "LatticeDome"]
	var i: int = 0
	for part: String in parts:
		for shader: String in ["slash", "fresnel", "beam", "solid"]:
			var mi: MeshInstance3D = VfxKit.spawn(root, part, shader, Color.WHITE)
			if mi != null:
				mi.position = Vector3((i % 8) * 0.3, 0, (i / 8) * 0.3)
				mi.set_instance_shader_parameter("fade", 0.0)
			i += 1
	for mask: String in ["rune_circle", "crack", "pulse_sigil", "holy_sigil", "glow_ring"]:
		var d: MeshInstance3D = VfxKit.spawn(root, VfxKit.decal_mesh(), "decal", Color.WHITE, mask)
		if d != null:
			d.set_instance_shader_parameter("fade", 0.0)
	for s: MeshInstance3D in [VfxKit.spawn(root, VfxKit.sphere(), "fresnel", Color.WHITE)]:
		if s != null:
			s.set_instance_shader_parameter("fade", 0.0)
	for preset: String in ParticleFx.PRESETS:
		ParticleFx.burst(parent, preset, root.global_position, 0.3)
	# 冲击波、电弧、普通加色材质
	_shockwave_local(parent, root.global_position, 1.0, Color(1, 1, 1, 0.0), 0.2)
	_arc_impl(parent, root.global_position, root.global_position + Vector3(1, 0, 0), Color(1, 1, 1, 0.0), false)
	var tree := parent.get_tree()
	for f in 4:
		await tree.process_frame
		if not is_instance_valid(root):
			return  # 快速重开时预热节点随旧场景一起释放
	if is_instance_valid(root):
		root.queue_free()
