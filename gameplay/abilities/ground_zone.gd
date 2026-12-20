class_name GroundZone extends RefCounted
## 线段形持续伤害区域（例如盾击 8 级的火焰地带）。每 TICK_INTERVAL 秒结算一次。

const TICK_INTERVAL: float = 0.5

var a: Vector3
var b: Vector3
var half_width: float
var tick_interval := TICK_INTERVAL
var single_target := false
var _cursor := 0
var damage_per_tick: float
var remaining: float
## 可选：跟随的对象（需有 global_position）。设置后每次 tick 前把区域平移到它的位置。
var anchor: Object = null
## 可选：命中时附加减速（目标需实现 apply_slow(factor, duration)）。0 表示不减速。
var slow_factor: float = 0.0
var slow_duration: float = 0.0
## 可选：命中时附加燃烧（目标需有 status: StatusEffects）。0 表示不燃烧。
var burn_dps: float = 0.0
## 元素术士：区域伤害是否算重击（引爆燃烧 = 爆燃反应）。
var heavy: bool = false
## 元素系统：区域附着的元素与强度
var element: String = ""
var intensity: float = 0.0
var element_mods: Dictionary = {}
## 表现层用的类型标签（flame / whirl / slam / aura / frost / lightning）。
var kind: String = ""
## 可选：每秒治疗区域内的队友（牧师圣域）。队友需有 is_dead、global_position、heal(float)。
var heal_per_second: float = 0.0
var source_skill := ""
var contact := Vector3.ZERO
var _tick_timer: float = 0.0


## 在 tick 之前调用（tick 会扣减 remaining）。
func tick_heal(delta: float, allies: Array) -> float:
	if heal_per_second <= 0.0 or is_expired():
		return 0.0
	var total: float = 0.0
	for a: Variant in allies:
		if is_instance_valid(a) and not a.is_dead and contains(a.global_position):
			a.heal(heal_per_second * minf(delta, remaining))
			total += heal_per_second * minf(delta, remaining)
	return total


func _init(p_a: Vector3, p_b: Vector3, p_half_width: float, dps: float, duration: float) -> void:
	a = p_a
	b = p_b
	half_width = p_half_width
	damage_per_tick = dps * TICK_INTERVAL
	remaining = duration


func is_expired() -> bool:
	return remaining <= 0.0


## 推进时间并结算伤害，返回本次命中次数。
func tick(delta: float, targets: Array) -> int:
	if is_expired():
		return 0
	if anchor != null and is_instance_valid(anchor):
		var p: Vector3 = anchor.global_position
		b = p + (b - a)
		a = p
	_tick_timer += minf(remaining, delta)
	remaining -= delta
	var hits: int = 0
	while _tick_timer + 0.00001 >= tick_interval:
		_tick_timer -= tick_interval
		for i in targets.size():
			var index := (_cursor + i) % targets.size() if single_target else i
			var t: Variant = targets[index]
			if is_instance_valid(t) and t.is_alive and contains(t.global_position):
				if hits == 0:
					contact = t.global_position
				SkillContext.deal(t, damage_per_tick, false, not source_skill.is_empty())
				# 应用元素（区域每跳附着30%强度）
				if t.is_alive and not element.is_empty():
					Elements.apply(t, element, intensity * 0.3, damage_per_tick, targets, element_mods)
				if heavy and t.is_alive:
					Reactions.ignite(t, targets)  # 目标在燃烧时引爆（爆燃）
				if slow_factor > 0.0 and t.has_method("apply_slow"):
					t.apply_slow(slow_factor, slow_duration)
				if burn_dps > 0.0:
					var s: StatusEffects = Reactions.status_of(t)
					if s != null:
						s.apply_burn(burn_dps, 3.0, intensity * 0.3)
				hits += 1
				if single_target:
					_cursor = index + 1
					break
	return hits


func contains(p: Vector3) -> bool:
	return distance_xz_to_segment(p, a, b) <= half_width


## 点 p 到线段 ab 在 XZ 平面上的距离。
static func distance_xz_to_segment(p: Vector3, seg_a: Vector3, seg_b: Vector3) -> float:
	var ab: Vector2 = Vector2(seg_b.x - seg_a.x, seg_b.z - seg_a.z)
	var ap: Vector2 = Vector2(p.x - seg_a.x, p.z - seg_a.z)
	var len_sq: float = ab.length_squared()
	var t: float = 0.0 if len_sq < 0.000001 else clampf(ap.dot(ab) / len_sq, 0.0, 1.0)
	return (ap - ab * t).length()
