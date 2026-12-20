class_name PlayerRig extends RefCounted
## 连续权重蒙皮。只同步动作事件，远端用本地位移解算步态。
## +X 为盾手，-Z 为前方。骨骼顺序保证父级先于子级。
const PARENT := {
	"body": "hips", "robe": "hips", "mantle": "body", "head": "body",
	"arm_l": "body", "arm_r": "body", "elbow_l": "arm_l", "elbow_r": "arm_r",
	"hand_l": "elbow_l", "hand_r": "elbow_r", "leg_l": "hips", "leg_r": "hips",
	"shin_l": "leg_l", "shin_r": "leg_r", "foot_l": "shin_l", "foot_r": "shin_r",
}

## 动作 -> 默认时长（秒）
const ACTIONS: Dictionary = {
	"swing": 0.32, "swing_l": 0.32, "bash": 0.35, "cast": 0.35, "raise": 0.5, "spin": 1.0, "slam": 0.55, "roar": 0.5,
}

var parts: Dictionary = {}  # 源部件名 -> 骨骼索引
var skin_mesh: MeshInstance3D
var has_legs: bool = false
var skeleton: Skeleton3D
var _bone := {}
var _sway := 0.0
var _sway_speed := 0.0
var _action: String = ""
var _action_t: float = 0.0
var _action_len: float = 1.0
var archetype := ""
var _blend := 0.0
var _previous := {}


## 关节局部坐标转换到共同绑定姿势，每个角色仅需一个蒙皮网格。
## materials(mesh) 返回该网格每个表面的材质数组。
func build(root: MeshInstance3D, rig: Dictionary, materials: Callable) -> void:
	skeleton = Skeleton3D.new()
	skeleton.name = "Skeleton3D"
	root.add_child(skeleton)
	_bone["hips"] = skeleton.add_bone("hips")
	var origins := {"hips": Vector3(0, 0.9, 0)}
	skeleton.set_bone_rest(0, Transform3D(Basis.IDENTITY, origins.hips))
	for key: String in PARENT:
		if not rig.has(key):
			continue
		var parent: String = PARENT[key]
		var index := skeleton.add_bone(key)
		_bone[key] = index
		origins[key] = rig[key][1]
		skeleton.set_bone_parent(index, _bone[parent])
		skeleton.set_bone_rest(index, Transform3D(Basis.IDENTITY, origins[key] - origins[parent]))
		parts[key] = index
	if _bone.has("mantle"):
		var hem := skeleton.add_bone("hem")
		_bone.hem = hem
		skeleton.set_bone_parent(hem, _bone.mantle)
		skeleton.set_bone_rest(hem, Transform3D(Basis.IDENTITY, Vector3(0, -0.60, 0.22)))
	skeleton.reset_bone_poses()
	skin_mesh = MeshInstance3D.new()
	skin_mesh.name = "HeroSkin"
	skin_mesh.mesh = ModelLibrary.hero_skin(rig, _bone)
	skin_mesh.skin = skeleton.create_skin_from_rest_transforms()
	skin_mesh.skeleton = NodePath("..")
	skin_mesh.extra_cull_margin = 1.2
	var mats: Array = materials.call(skin_mesh.mesh)
	for i in mats.size():
		skin_mesh.set_surface_override_material(i, mats[i])
	skeleton.add_child(skin_mesh)
	has_legs = parts.has("leg_l") and parts.has("leg_r")
	print_verbose("[Survive.Rig] build hero=%s bones=%d" % [archetype, skeleton.get_bone_count()])


func play(action: String, duration: float = -1.0) -> void:
	if not ACTIONS.has(action) or not is_instance_valid(skeleton):
		return
	_previous.clear()
	for key in _bone:
		_previous[key] = skeleton.get_bone_pose_rotation(_bone[key])
	_blend = 0.82 if action == "bash" else 0.0
	_action = action
	_action_len = maxf(0.05, duration if duration > 0.0 else float(ACTIONS.get(action, 0.4)))
	_action_t = 0.0


func is_playing() -> bool:
	return not _action.is_empty()


## 每帧：phase 跑动相位，run 0-1 跑动强度，punch 受击 0-1，down 倒地 0-1。
func update(delta: float, phase: float, run: float, punch: float, down: float, dash := false) -> void:
	if parts.is_empty():
		return
	var swing: float = sin(phase) * run
	# 基础：走跑时手脚交替摆动；静止时手臂自然下垂轻晃
	var leg: float = swing * 0.56
	var arm_l: Vector3 = Vector3(-swing * 0.38, 0, 0)
	var arm_r: Vector3 = Vector3(swing * 0.38, 0, 0)
	var body: Vector3 = Vector3(0, sin(phase) * 0.08 * run, 0)  # 跑动时扭腰
	var head: Vector3 = Vector3(0, -body.y * 0.8, 0)
	var idle := (1.0 - run) * (1.0 - down)
	var breath := sin(phase * 1.3) * idle
	body.x += 0.035 * breath
	arm_l.z += 0.04 * breath
	arm_r.z -= 0.04 * breath
	match archetype:
		"iron_guard":
			arm_l.x += 0.32 * idle
			body.y -= 0.09 * idle
		"shadow_walker":
			body.x -= 0.18 * (1.0 - down)
			arm_r.x -= run * 0.25
		"elementalist":
			arm_l.x += 0.55 * idle + 0.08 * breath
			arm_l.z += 0.25 * idle
		"cleric":
			arm_r.x += 0.45 * idle
			head.x -= 0.09 * idle
	_blend = minf(1.0, _blend + delta / minf(0.075, _action_len * 0.25))
	if down > 0.2:
		_action = ""
	# 受击：上身后仰、手臂张开
	if punch > 0.0:
		body.x += punch * 0.35
		head.x += punch * 0.25
		arm_l.z += punch * 0.5
		arm_r.z -= punch * 0.5
	# 倒地（根节点已侧躺）：手臂摊开、腿微屈
	if down > 0.0:
		arm_l.z += down * 1.1
		arm_r.z -= down * 0.9
		leg = lerpf(leg, 0.3, down)
	var t := clampf((_action_t + delta) / _action_len, 0.0, 1.0)
	var weight := sin(t * PI) if is_playing() else 0.0
	var spin := t * maxf(1, roundf(_action_len * 9.0 / TAU)) * TAU if _action == "spin" else 0.0
	var crouch := smoothstep(0.26, 0.53, t) * (1.0 - smoothstep(0.57, 1.0, t)) if _action == "slam" else 0.0
	var drive := 1.0 if dash else run
	_pose("hips", Vector3(0, spin - 0.09 * swing, -swing * 0.033))
	# A critically damped response keeps fabric behind the shoulders on abrupt stops.
	var goal := -0.43 * drive + 0.055 * sin(phase - 0.75) - 0.19 * punch
	var step := minf(delta, 0.05)
	var offset := _sway - goal
	var rate := _sway_speed + 12.0 * offset
	_sway = goal + (offset + rate * step) * exp(-12.0 * step)
	_sway_speed = (_sway_speed - 12.0 * rate * step) * exp(-12.0 * step)
	_pose("mantle", Vector3(_sway * 0.72, -body.y * 0.5, -0.065 * swing))
	# Delayed follow-through on the free hem during braking and direction changes.
	var ripple := sin(phase - 1.4) * (0.045 + drive * 0.115)
	_pose("hem", Vector3(_sway * 0.34 - _sway_speed * 0.05 + ripple, 0.09 * swing, ripple * 0.42))
	_pose("robe", Vector3(-drive * 0.13, 0.05 * swing, 0.035 * swing))
	for side in ["l", "r"]:
		var sign_x := 1.0 if side == "l" else -1.0
		var bend := 0.06 + drive * (0.35 - 0.18 * swing * sign_x)
		var wrist := -bend * 0.7
		if _action == "cast" or _action == "raise" or _action == "roar":
			bend += 0.32 * weight
			var lift := _ease_out(minf(t / (0.3 if _action == "cast" else 0.35), 1.0))
			lift *= 1.0 - smoothstep(0.7, 1.0, t)
			var angle := 1.8 if _action == "cast" else 2.64
			wrist -= angle * lift if side == "r" else 0.37 * weight
		elif _action == "bash" and side == "l":
			wrist -= 1.03 * (1.0 - smoothstep(0.1, 0.7, t))
		elif _action in ["swing", "swing_l", "slam"]:
			bend += 0.69 * sin(PI * minf(t / 0.55, 1.0))
			wrist += 0.43 * sin(t * TAU)
		_pose("elbow_" + side, Vector3(bend, 0, 0))
		_pose("hand_" + side, Vector3(wrist, 0, 0))
	if dash:
		arm_l.x -= 0.5
		arm_r.x -= 0.64
	if not _action.is_empty():
		_action_t += delta
		_apply_action(t, arm_l, arm_r, body, head)
		if _action_t >= _action_len:
			_action = ""
	else:
		_pose("arm_l", arm_l)
		_pose("arm_r", arm_r)
		_pose("body", body)
		_pose("head", head)
	if has_legs:
		# Positive X brings the thigh forward. Knee flexion draws the heel back.
		var fold := 0.52 * crouch + 0.34 * down
		var lowest := 0.9
		for side in ["l", "r"]:
			var sign_x := 1.0 if side == "l" else -1.0
			var recovery := maxf(0.0, cos(phase) * sign_x)
			var knee := fold + run * (0.09 + 0.92 * recovery * recovery)
			var thigh := sign_x * leg + knee * 0.48
			if dash:
				thigh = sign_x * 0.54
				knee = 0.53
			_pose("leg_" + side, Vector3(thigh, 0, 0))
			_pose("shin_" + side, Vector3(-knee, 0, 0))
			_pose("foot_" + side, Vector3(knee - thigh - recovery * run * 0.32, 0, 0))
			var foot := skeleton.get_bone_global_pose(_bone["foot_" + side])
			lowest = minf(lowest, foot.origin.y)
		# Anchor the stance foot, retaining the root transform for gameplay and networking.
		var hips := skeleton.get_bone_pose_position(0)
		hips.y = clampf(hips.y + 0.11 - lowest, 0.72, 0.96)
		skeleton.set_bone_pose_position(0, hips)


## 动作姿势叠加到基础姿势上。t 为动作进度 0-1；各动作末尾自然回到基础姿势。
func _apply_action(t: float, arm_l: Vector3, arm_r: Vector3, body: Vector3, head: Vector3) -> void:
	var back: float = 1.0 - smoothstep(0.7, 1.0, t)  # 收招权重
	match _action:
		"swing", "swing_l":
			# 举到身后上方 → 向前劈下 → 收回；同时扭腰
			var a: float
			if t < 0.25:
				a = lerpf(0.0, -0.95, _ease_out(t / 0.25))
			elif t < 0.55:
				a = lerpf(-0.95, 1.3, _ease_in((t - 0.25) / 0.3))
			else:
				a = lerpf(1.3, 0.0, _ease_out((t - 0.55) / 0.45))
			var twist: float = lerpf(-0.65, 0.82, smoothstep(0.2, 0.5, t)) * back
			if _action == "swing":
				arm_r = Vector3(a, 0, -0.15)
				body.y += twist
			else:
				arm_l = Vector3(a, 0, 0.15)
				body.y -= twist
			body.x -= 0.15 * sin(t * PI)
		"bash":
			# 盾击立即结算，命中停顿期间保持接触姿势，再回弹收盾。
			var k := 1.0 - smoothstep(0.14, 0.76, t) - 0.12 * sin(PI * smoothstep(0.58, 1.0, t))
			arm_l = arm_l.lerp(Vector3(1.52 * k, -0.18 * k, 0.14), back)
			arm_r.x = lerpf(arm_r.x, -0.4, k)
			body.x -= 0.3 * k
			body.y -= 0.25 * k
		"cast":
			# 持武器的手臂前指，副手张开
			var k: float = _ease_out(minf(t / 0.3, 1.0)) * back
			arm_r = Vector3(lerpf(arm_r.x, 1.5, k), 0, -0.1 * k)
			arm_l = Vector3(lerpf(arm_l.x, 0.6, k), 0, 0.45 * k)
			body.x -= 0.1 * k
		"raise", "roar":
			# 双手高举（新星、祝福、嘲讽）
			var k: float = _ease_out(minf(t / 0.35, 1.0)) * back
			arm_l = Vector3(lerpf(arm_l.x, 2.6, k), 0, 0.35 * k)
			arm_r = Vector3(lerpf(arm_r.x, 2.6, k), 0, -0.35 * k)
			body.x += 0.18 * k
			head.x += 0.3 * k
		"slam":
			# 双手举过头顶 → 砸向地面，身体下蹲前压
			var a: float
			if t < 0.35:
				a = lerpf(0.0, 2.8, _ease_out(t / 0.35))
			elif t < 0.55:
				a = lerpf(2.8, 0.9, _ease_in((t - 0.35) / 0.2))
			else:
				a = lerpf(0.9, 0.0, _ease_out((t - 0.55) / 0.45))
			arm_l = arm_l.lerp(Vector3(a, 0, 0.2), back)
			arm_r = arm_r.lerp(Vector3(a, 0, -0.2), back)
			body.x -= lerpf(-0.12, 0.57, smoothstep(0.3, 0.54, t)) * sin(t * PI)
		"spin":
			# 旋风：身体持续自转、双臂平展
			var k: float = minf(t / 0.1, 1.0) * back
			body.y += 0.31 * k
			arm_l = arm_l.lerp(Vector3(0.3, 0, 1.3), k)
			arm_r = arm_r.lerp(Vector3(0.3, 0, -1.3), k)
			head.y -= body.y * 0.55
	_pose("arm_l", arm_l)
	_pose("arm_r", arm_r)
	_pose("body", body)
	_pose("head", head)


func _pose(key: String, rot: Vector3) -> void:
	if not _bone.has(key):
		return
	var target := Quaternion.from_euler(rot)
	if _blend < 1.0 and _previous.has(key):
		var from: Quaternion = _previous[key]
		target = from.slerp(target, smoothstep(0.0, 1.0, _blend))
	skeleton.set_bone_pose_rotation(_bone[key], target.normalized())


static func _ease_out(x: float) -> float:
	return 1.0 - (1.0 - x) * (1.0 - x)


static func _ease_in(x: float) -> float:
	return x * x
