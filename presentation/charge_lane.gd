extends MeshInstance3D
## The swept hit area is a capsule, including the start and end caps.
const RADIUS := 2.5
const WINDUP := 1.0


func _init(distance: float) -> void:
	var lane := PlaneMesh.new()
	lane.size = Vector2(2.0 * RADIUS, distance + 2.0 * RADIUS)
	mesh = lane
	var material := ShaderMaterial.new()
	material.shader = preload("res://presentation/shaders/charge_lane.gdshader")
	material_override = material
	set_instance_shader_parameter("distance_m", distance)
	set_instance_shader_parameter("radius", RADIUS)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	top_level = true


func place(center: Vector3, direction: Vector3) -> void:
	global_transform = Transform3D(VfxKit.aim_basis(direction), Vector3(center.x, 0.083, center.z))
	visible = true


func remaining(seconds: float) -> void:
	set_instance_shader_parameter("progress", clampf(1.0 - seconds / WINDUP, 0.0, 1.0))
