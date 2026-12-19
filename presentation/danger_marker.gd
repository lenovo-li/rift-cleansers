extends MeshInstance3D
## Shared by host and replay. Danger remains visible independently of ally FX opacity.
static var _material: ShaderMaterial


func _init(radius: float, color: Color, blast: bool) -> void:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = preload("res://presentation/shaders/danger.gdshader")
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * (2.0 * radius)
	mesh = plane
	position.y = 0.065
	material_override = _material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	set_instance_shader_parameter("tint", color)
	set_instance_shader_parameter("blast", blast)
