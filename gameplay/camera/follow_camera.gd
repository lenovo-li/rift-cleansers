extends Camera3D
## 俯视跟随相机：只跟随目标位置，不跟随目标旋转。支持重击时的短暂震屏。
## 在编辑器中摆好的相机相对目标的偏移会被保留下来。
## 滚轮缩放：最近可到 0.5 倍距离，最远为当前设定距离（1.0 倍），平滑插值过渡。

@export var target_path: NodePath = NodePath("../PlayerM1")
@export var shake_decay: float = 3.0
@export var zoom_step: float = 0.1     # 每档滚轮缩放 10%（1.0 → 0.9 → 0.8 ... → 0.5，共 6 档）
@export var min_zoom: float = 0.5      # 最小缩放倍率（最近）
@export var max_zoom: float = 1.0      # 最大缩放倍率（最远）
@export var zoom_smoothness: float = 8.0  # 缩放插值速度

var _target: Node3D = null
var _offset: Vector3 = Vector3.ZERO
var _base_offset: Vector3 = Vector3.ZERO  # 初始偏移（作为 max_zoom 时的距离）
var _impact := Vector3.ZERO
var _impact_speed := Vector3.ZERO
var _shake_clock := 0.0
var _trauma: float = 0.0
var _zoom_target: float = 0.7  # 目标缩放倍率
var _zoom_current: float = 0.7 # 当前缩放倍率（平滑插值）


func _ready() -> void:
	_target = get_node_or_null(target_path) as Node3D
	if _target != null:
		_offset = global_position - _target.global_position
		_base_offset = _offset


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_zoom_target = clampf(_zoom_target - zoom_step, min_zoom, max_zoom)
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_zoom_target = clampf(_zoom_target + zoom_step, min_zoom, max_zoom)
			get_viewport().set_input_as_handled()


func shake(strength: float) -> void:
	_trauma = minf(1.0, _trauma + strength)


func kick(direction: Vector3, strength: float) -> void:
	var flat := Vector3(direction.x, 0, direction.z)
	_impact_speed = (_impact_speed + flat.normalized() * strength).limit_length(8.0)


func _process(delta: float) -> void:
	if _target == null:
		return
	# 平滑插值到目标缩放
	_zoom_current = lerpf(_zoom_current, _zoom_target, clampf(delta * zoom_smoothness, 0.0, 1.0))
	_offset = _base_offset * _zoom_current

	if not SkillVfx.shake_enabled:
		_impact = Vector3.ZERO
		_impact_speed = Vector3.ZERO
		_trauma = 0.0
	# Analytic spring is independent of render rate. Never rotate the aim plane.
	var v := _impact_speed + 22.0 * _impact
	_impact = (_impact + v * delta) * exp(-22.0 * delta)
	_impact_speed = (_impact_speed - 22.0 * delta * v) * exp(-22.0 * delta)
	var jitter := _impact
	if _trauma > 0.0:
		_shake_clock = fmod(_shake_clock + delta, TAU)
		var amount := _trauma * _trauma * 0.48
		jitter += Vector3(sin(_shake_clock * 87.0), 0, cos(_shake_clock * 71.0)) * amount
		_trauma = maxf(0.0, _trauma - shake_decay * delta)
	global_position = _target.global_position + _offset + jitter
