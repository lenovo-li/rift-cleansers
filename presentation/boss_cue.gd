extends Node3D
## One host event per cue. All geometry, movement and lighting are local.
const PALETTES := {
	"corrupted_knight": [Color("ff4357"), 8],
	"frost_lich": [Color("75dfff"), 6],
	"sand_colossus": [Color("ffbd58"), 4],
	"rotwood_treant": [Color("a4ed63"), 7],
	"ember_tyrant": [Color("ff6926"), 10],
	"void_reaper": [Color("b782ff"), 5],
}
var _gate := MeshInstance3D.new()
var _spires := MultiMeshInstance3D.new()
var _light := OmniLight3D.new()
var _stage: int
var _count: int
var _size: float


static func play(parent: Node, pos: Vector3, variant: String, stage: int) -> void:
	SkillVfx.record(["boss_cue", pos, variant, stage])
	if not VfxKit.enabled() or not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	var cue := new()
	parent.add_child(cue)
	cue.global_position = Vector3(pos.x, 0.096, pos.z)
	cue._start(variant, stage)


func _start(variant: String, stage: int) -> void:
	var palette: Array = PALETTES.get(variant, PALETTES.corrupted_knight)
	var tint: Color = palette[0]
	_count = palette[1]
	_stage = stage
	_size = [4.8, 5.8, 5.0, 6.45][stage]
	var duration: float = [0.92, 1.27, 0.82, 1.08][stage]
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * 2.0
	_gate.mesh = plane
	var sigil := ShaderMaterial.new()
	sigil.shader = preload("res://presentation/shaders/boss_gate.gdshader")
	_gate.material_override = sigil
	_gate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_gate)
	_gate.set_instance_shader_parameter("tint", tint)
	_gate.set_instance_shader_parameter("rays", float(_count))
	var crystal := CylinderMesh.new()
	crystal.top_radius = 0.012
	crystal.bottom_radius = 0.19
	crystal.height = 1.0
	crystal.radial_segments = 5
	crystal.rings = 0
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint.darkened(0.38)
	mat.emission_enabled = true
	mat.emission = tint
	mat.emission_energy_multiplier = 0.76
	crystal.material = mat
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = crystal
	batch.instance_count = _count * 2
	_spires.multimesh = batch
	_spires.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_spires)
	_light.light_color = tint
	_light.omni_range = 8.0
	_light.position.y = 2.1
	add_child(_light)
	_frame(0)
	var tw := create_tween()
	tw.tween_method(_frame, 0.0, 1.0, duration)
	tw.tween_callback(queue_free)
	print_verbose("[Survive.BossCue] begin variant=%s stage=%d" % [variant, stage])


func _frame(t: float) -> void:
	var fade := 1.0 - smoothstep(0.44, 1.0, t)
	var open := 1.0 - pow(1.0 - t, 4.0)
	var angle := t * (0.54 if _stage != 0 else -1.5)
	var r := _size * (lerpf(1.0, 0.14, t * t) if _stage == 0 else lerpf(0.26, 1.0, open))
	_gate.scale = Vector3(r, 1, r)
	_gate.rotation.y = angle
	_gate.set_instance_shader_parameter("age", t)
	_light.light_energy = 5.2 * fade * (0.3 + open)
	for i in _count * 2:
		var theta := TAU * i / (_count * 2) + angle
		var height := (3.4 if i % 2 == 0 else 1.46) * sin(PI * pow(t, 0.67))
		if _stage == 0:
			height *= 1.0 + t
		var axis := Basis(Vector3.UP, theta)
		var origin := axis.z * (r * 0.75) + Vector3.UP * (height * 0.49 + t * t * 2.45)
		var tilt := -0.55 * t if _stage == 0 else 0.32 * open
		var width := maxf(0.01, fade * open)
		var shard_basis := (axis * Basis(Vector3.RIGHT, tilt)).scaled_local(Vector3(width, maxf(0.01, height), width))
		_spires.multimesh.set_instance_transform(i, Transform3D(shard_basis, origin))


func _exit_tree() -> void:
	print_verbose("[Survive.BossCue] released stage=", _stage)
