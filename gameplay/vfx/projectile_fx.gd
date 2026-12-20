extends RefCounted
## 飞行物、落点和陨石演出；事件仍经 SkillVfx 统一录制。

static func missile(parent: Node, kind: String, a: Vector3, b: Vector3, color: Color, size: float = 1.0, tier: int = 1) -> void:
	SkillVfx.record(["missile", kind, a, b, color, size, tier])
	if not VfxKit.enabled() or parent == null or not parent.is_inside_tree() or a.distance_to(b) < 0.1:
		return
	var travel: float = a.distance_to(b) / float(SkillVfx.MISSILE_SPEED.get(kind, 40.0))
	var root: Node3D = Node3D.new()
	parent.add_child(root)
	root.global_transform = Transform3D(VfxKit.aim_basis(b - a), a)
	var tint: Color = Color(color, 1.0)
	var grow: float = 1.0 + 0.12 * (tier - 1) if tier > 1 else 1.0  # 8 段约 1.8 倍
	var body: MeshInstance3D = null
	var extra: MeshInstance3D = null
	var trail_len: float = 2.0
	var trail_r: float = 0.2
	match kind:
		"fire":
			body = VfxKit.spawn(root, VfxKit.sphere(), "fresnel", tint)
			if body != null:
				body.scale = Vector3.ONE * 0.38 * grow
			if tier >= 5:
				# 5 段起火球外裹一层逆向旋转的火焰风带
				extra = VfxKit.spawn(root, "Swirl", "slash", Color(1.0, 0.6, 0.2, 0.9))
				if extra != null:
					extra.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5).scaled_local(Vector3(0.55, 0.8, 0.55) * grow), Vector3(0, 0, 0.3))
					extra.set_instance_shader_parameter("progress", -1.0)
			trail_len = 3.0 * grow
			trail_r = 0.3 * grow
		"ice":
			body = VfxKit.spawn(root, "IceLance", "solid", Color(0.85, 0.97, 1.0))
			if body != null:
				body.scale = Vector3.ONE * 1.1 * grow
				body.set_instance_shader_parameter("glow", 1.2 + 0.15 * tier)
			trail_len = 2.5 * grow
			trail_r = 0.12 * grow
		"knife":
			body = VfxKit.spawn(root, "Dagger", "solid", tint)
			if body != null:
				body.scale = Vector3.ONE * 1.2 * minf(grow, 1.4)
				body.set_instance_shader_parameter("glow", 1.0 + 0.2 * tier)
			trail_len = 1.4
			trail_r = 0.06
		"crystal":
			body = VfxKit.spawn(root, "Crystal", "solid", tint)
			if body != null:
				body.scale = Vector3.ONE * 2.0
				body.set_instance_shader_parameter("glow", 2.6)
			trail_len = 2.4
			trail_r = 0.16
		"holy":
			body = VfxKit.spawn(root, "HolyCross", "solid", Color(1.0, 0.95, 0.8))
			if body != null:
				body.scale = Vector3.ONE * 1.7
				body.set_instance_shader_parameter("glow", 2.4)
			trail_len = 2.0
			trail_r = 0.2
		_:
			body = VfxKit.spawn(root, VfxKit.sphere(), "fresnel", tint)
			if body != null:
				body.scale = Vector3.ONE * 0.2
			trail_len = 1.6
			trail_r = 0.12
	# 拖尾：光柱网格躺倒，从飞行物向后（+Z）延伸，越往后越淡
	var trail: MeshInstance3D = VfxKit.spawn(root, "Beam", "beam", Color(tint, 0.9))
	if trail != null:
		trail.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5).scaled_local(Vector3(trail_r, trail_len, trail_r)), Vector3.ZERO)
	var puffs: Array[int] = [0]
	var puff_count: float = 3.0 + (3.0 if tier >= 5 else 0.0)
	var fly: Callable = func(t: float) -> void:
		if not is_instance_valid(root):
			return
		root.global_position = a.lerp(b, t)
		if body != null:
			match kind:
				"knife": body.rotation.z = t * 14.0      # 沿飞行方向滚转
				"crystal": body.rotation.z = t * 9.0
				"holy": body.rotation.y = t * 10.0       # 平躺的十字自转
		if extra != null:
			extra.rotation.y = -t * 12.0
		if kind == "fire" and int(t * puff_count) > puffs[0]:
			puffs[0] = int(t * puff_count)
			ParticleFx.burst(parent, "fire", root.global_position, 0.35 * grow, Color(1.0, 0.55, 0.15))
	var tw: Tween = root.create_tween()
	tw.tween_method(fly, 0.0, 1.0, travel)
	var source := SkillVfx.source_slot
	tw.tween_callback(func() -> void:
		var previous := SkillVfx.source_slot
		SkillVfx.source_slot = source
		root.queue_free()
		SkillVfx.flash_contact(parent, b, b - a, 1, SkillVfx.scaled_color(color))
		_missile_impact(parent, kind, b, color, size, tier)
		SkillVfx.source_slot = previous)


static func _missile_impact(parent: Node, kind: String, p: Vector3, color: Color, size: float, tier: int) -> void:
	if not is_instance_valid(parent):
		return
	var was: bool = SkillVfx._mute
	SkillVfx._mute = true
	match kind:
		"fire":
			SkillVfx.shockwave(parent, p, size, Color(1.0, 0.45, 0.1, 1.0), 0.3)
			SkillVfx.crack_decal(parent, p, size * 0.7, Color(1.0, 0.45, 0.1), 1.5)
			ParticleFx.burst(parent, "fire", p + Vector3(0, 0.3, 0), 0.9 + 0.08 * tier, Color(1.0, 0.55, 0.15))
			ParticleFx.burst(parent, "smoke", p + Vector3(0, 0.6, 0), 0.8, Color(0.3, 0.25, 0.22, 0.6))
			if tier >= 3:
				SkillVfx.rune(parent, p, size * 0.9, Color(1.0, 0.45, 0.1, 0.8), "expand", 0.4, "rune_circle")
			if tier >= 8:
				SkillVfx.shockwave(parent, p, size * 1.5, Color(1.0, 0.7, 0.2, 0.8), 0.45)
				ParticleFx.burst(parent, "debris", p + Vector3(0, 0.4, 0), 0.8, Color(0.3, 0.2, 0.15))
		"ice":
			ParticleFx.burst(parent, "shard", p, 0.8 + 0.06 * tier, Color(0.7, 0.92, 1.0))
			SkillVfx.pulse_ring(parent, p, 1.2 + 0.1 * tier, Color(0.6, 0.9, 1.0, 0.5), 0.25)
			if tier >= 3:
				SkillVfx.spike_ring(parent, p * Vector3(1, 0, 1), 1.4 if tier < 8 else 2.2, "ice", 5 if tier < 8 else 8)
		"knife":
			ParticleFx.burst(parent, "spark", p, 0.5, Color(color, 1.0) if tier >= 8 else Color(0.9, 0.9, 1.0))
		"crystal":
			ParticleFx.burst(parent, "shard", p, 0.35, Color(color, 1.0))
		"holy":
			ParticleFx.burst(parent, "star", p, 0.35, Color(1.0, 0.92, 0.55))
		_:
			ParticleFx.burst(parent, "magic", p, 0.35, Color(color, 1.0))
	SkillVfx._mute = was

## 陨石术：落点出现逐渐收束的琥珀色标记，陨石拖着火尾从高空斜落，delay 秒后正好落地（爆炸由 meteor_impact 播放）。
## 四档：3 段法阵外多一圈能量环；5 段两块小陨石伴随落下；8 段法阵与火尾转为金白色（第二圈冲击波由 meteor_impact 播放）。
static func meteor_fall(parent: Node, center: Vector3, radius: float, delay: float, tier: int = 1) -> void:
	SkillVfx.record(["meteor", center, radius, delay, tier])
	if not VfxKit.enabled() or parent == null or not parent.is_inside_tree():
		return
	var hot: Color = Color(1.0, 0.75, 0.35, 1.0) if tier >= 8 else Color(1.0, 0.57, 0.16, 0.63)
	var rune: MeshInstance3D = VfxKit.decal(parent, "rune_circle", center, radius, hot)
	if rune != null:
		rune.set_instance_shader_parameter("pulse", 0.4)
	if tier >= 3:
		var ring: MeshInstance3D = VfxKit.decal(parent, "glow_ring", center, radius * 1.2, Color(hot, 0.6))
		if ring != null:
			ring.set_instance_shader_parameter("pulse", 0.6)
			VfxKit.fade_out(ring, delay + 0.2, 0.8)
	if tier >= 5:
		for i in 2:
			var off: Vector3 = Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized() * radius * 0.5
			_meteor_rock(parent, center + off, center + off + Vector3(-5.0 + 2.0 * i, 16.0, -3.0 - 3.0 * i), delay * (0.8 + 0.1 * i),
					0.45, hot)
	var start: Vector3 = center + Vector3(-7.5, 17.0, -6.0)
	var mover: Node3D = Node3D.new()
	parent.add_child(mover)
	mover.global_transform = Transform3D(VfxKit.aim_basis(center - start), start)
	var rock: MeshInstance3D = VfxKit.spawn(mover, "Meteor", "solid", Color(1.0, 0.9, 0.85))
	if rock != null:
		rock.scale = Vector3.ONE * clampf(radius * 0.21, 0.72, 1.32)
		rock.set_instance_shader_parameter("glow", 0.42)
	var trail: MeshInstance3D = VfxKit.spawn(mover, "Beam", "beam", Color(1.0, 0.48, 0.12, 0.41) if tier >= 8 else Color(1.0, 0.36, 0.06, 0.39))
	if trail != null:
		var r: float = clampf(radius * 0.25, 0.7, 1.5) * (1.3 if tier >= 8 else 1.0)
		trail.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5).scaled_local(Vector3(r * 0.51, 5.2, r * 0.51)), Vector3.ZERO)
	var puffs: Array[int] = [0]
	var fall: Callable = func(t: float) -> void:
		if not is_instance_valid(mover):
			return
		mover.global_position = start.lerp(center, t)
		if rock != null:
			rock.rotate_object_local(Vector3(0.6, 1.0, 0.3).normalized(), 0.12)
		if int(t * 6.0) > puffs[0]:
			puffs[0] = int(t * 6.0)
			ParticleFx.burst(parent, "fire", mover.global_position, 0.6, Color(1.0, 0.5, 0.15))
	var glow: Callable = func(t: float) -> void:
		if is_instance_valid(rune):
			VfxKit.set_fade(rune, lerpf(0.25, 0.8, t))
			rune.rotate_y(0.03)
	var tw: Tween = mover.create_tween().set_parallel(true)
	tw.tween_method(fall, 0.0, 1.0, delay).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_method(glow, 0.0, 1.0, delay)
	tw.chain().tween_callback(func() -> void:
		mover.queue_free()
		if is_instance_valid(rune):
			VfxKit.fade_out(rune, 0.25))


## 伴随小陨石（不录制，由 meteor_fall 调用）：从 start 落到 end，落地一小团火。
static func _meteor_rock(parent: Node, end: Vector3, start: Vector3, time: float, size: float, color: Color) -> void:
	var mover: Node3D = Node3D.new()
	parent.add_child(mover)
	mover.global_transform = Transform3D(VfxKit.aim_basis(end - start), start)
	var rock: MeshInstance3D = VfxKit.spawn(mover, "Meteor", "solid", Color(1.0, 0.9, 0.85))
	if rock != null:
		rock.scale = Vector3.ONE * size
	var trail: MeshInstance3D = VfxKit.spawn(mover, "Beam", "beam", color)
	if trail != null:
		trail.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5).scaled_local(Vector3(0.35, 5.0, 0.35)), Vector3.ZERO)
	var fall: Callable = func(t: float) -> void:
		mover.global_position = start.lerp(end, t)
		if rock != null:
			rock.rotate_object_local(Vector3(1.0, 0.4, 0.2).normalized(), 0.18)
	var tw: Tween = mover.create_tween()
	tw.tween_method(fall, 0.0, 1.0, time).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	var source := SkillVfx.source_slot
	tw.tween_callback(func() -> void:
		var previous := SkillVfx.source_slot
		SkillVfx.source_slot = source
		mover.queue_free()
		ParticleFx.burst(parent, "fire", end + Vector3(0, 0.4, 0), 0.7, Color(1.0, 0.5, 0.15))
		ParticleFx.burst(parent, "debris", end + Vector3(0, 0.3, 0), 0.5, Color(0.3, 0.22, 0.18))
		SkillVfx.source_slot = previous)


## 附着在目标身上的持续效果。kind：shield 神圣护盾罩；bless 祝福（环绕光点 + 脚下法阵）；mark 死亡标记（头顶倒悬血刃）。
## pos 为施放时目标位置，按位置找回目标节点（主机上是玩家/敌人，客户端上是玩家/敌人视图）。
