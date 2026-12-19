extends SubViewportContainer
## 独立小视口只渲染拆件模型，无战斗节点或物理逻辑。
var _rig: PlayerRig
var _root: MeshInstance3D
var _time := 0.0
var _id := ""
var _view := SubViewport.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.size = Vector2i(480, 560)
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.own_world_3d = true
	add_child(_view)
	var camera := Camera3D.new()
	_view.add_child(camera)
	camera.position = Vector3(0, 1.41, -4.52)
	camera.look_at(Vector3(0, 1.105, 0))
	camera.fov = 34
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("b2c7ed")
	env.ambient_light_energy = 0.29
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	camera.environment = env
	_key(Vector3(-39, 147, 0), Color("ffe1b6"), 1.15)
	_key(Vector3(-16, -38, 0), Color("ffae56"), 2.35)
	_key(Vector3(-32, -110, 0), Color("acd9ff"), 0.57)


func _key(angles: Vector3, color: Color, energy: float) -> void:
	var light := DirectionalLight3D.new()
	_view.add_child(light)
	light.rotation_degrees = angles
	light.light_color = color
	light.light_energy = energy


func select(id: String) -> void:
	if id == _id:
		return
	_id = id
	if _root:
		_root.queue_free()
	_root = MeshInstance3D.new()
	_view.add_child(_root)
	_rig = PlayerRig.new()
	_rig.archetype = id
	_rig.build(_root, ModelLibrary.rig(CharacterCatalog.get_def(id).model), _materials)
	print_verbose("[Art.Preview] model=%s parts=%d" % [id, _rig.parts.size()])


func _materials(mesh: Mesh) -> Array:
	var mats := []
	var team := ModelLibrary.surface_index(mesh, "Team")
	for i in mesh.get_surface_count():
		mats.append(ModelLibrary.hero_material(Color("20708d"), true) if team == i else ModelLibrary.hero_material())
	return mats


func _process(delta: float) -> void:
	if _rig:
		_time += delta
		_root.rotation.y = -0.22 + 0.16 * sin(_time * 0.57)
		_rig.update(delta, _time * 1.6, 0.0, 0.0, 0.0)
