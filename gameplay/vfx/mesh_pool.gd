extends RefCounted
## 每场景、每类效果各持有一组槽位；仅在 Tween 完成后归还。
var _items: Array[MeshInstance3D] = []
var _capacity: int
var _host: Node


func _init(capacity: int) -> void:
	_capacity = capacity


func acquire(parent: Node, material: Material) -> MeshInstance3D:
	var host := parent.get_tree().current_scene
	if host == null:
		host = parent
	if not is_instance_valid(_host) or _host != host:
		_items.clear()
		_host = host
	for mi in _items:
		if not mi.visible:
			mi.visible = true
			return mi
	if _items.size() >= _capacity:
		return null
	var item := MeshInstance3D.new()
	item.material_override = material
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(item)
	_items.append(item)
	return item


func clear() -> void:
	_items.clear()
	_host = null
