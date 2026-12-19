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
	_view.own_world_3d = true
	add_child(_view)
	var camera := Camera3D.new()
	_view.add_child(camera)
	camera.position = Vector3(0, 1.65, -4.3)
	camera.look_at(Vector3(0, 1.0, 0))
	camera.fov = 36
	var light := DirectionalLight3D.new()
	_view.add_child(light)
	light.rotation_degrees = Vector3(-35, 150, 0)
	light.light_energy = 1.7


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
	_rig.play({"iron_guard": "bash", "shadow_walker": "swing", "cleric": "raise"}.get(id, "cast"), 0.85)


func _materials(mesh: Mesh) -> Array:
	var mats := []
	var team := ModelLibrary.surface_index(mesh, "Team")
	for i in mesh.get_surface_count():
		mats.append(ModelLibrary.material(Color(0.24, 0.8, 1.0) if team == i else Color.WHITE, 0.18))
	return mats


func _process(delta: float) -> void:
	if _rig:
		_time += delta
		_root.rotation.y = 0.38 * sin(_time * 0.57)
		_rig.update(delta, _time * 1.6, 0.0, 0.0, 0.0)
