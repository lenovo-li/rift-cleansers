extends RefCounted
## 物理帧开始时建立只读快照。分离与近战查询共用桶。
const CELL := 1.5
var frame := -1
var enemies: Array[Node] = []
var _cells: Dictionary[Vector2i, Array] = {}
var _buckets: Array[Array] = []
var _positions := PackedVector3Array()
var _radii := PackedFloat32Array()
var _push := PackedVector3Array()
var _next_separation := -1
var _largest_radius := 0.0


func rebuild(nodes: Array[Node]) -> void:
	frame = Engine.get_physics_frames()
	enemies = nodes
	_cells.clear()
	_largest_radius = 0.0
	var n := nodes.size()
	var solve := frame >= _next_separation
	if solve:
		_next_separation = frame + (3 if n >= 750 else (2 if n >= 300 else 1))
	if _positions.size() < n:
		_positions.resize(n + 64)
		_radii.resize(n + 64)
		_push.resize(n + 64)
	for i in n:
		var e := nodes[i] as Enemy
		var pos := e.global_position
		pos.y = 0
		var cell := Vector2i(floori(pos.x / CELL), floori(pos.z / CELL))
		if solve:
			_positions[i] = pos
			_radii[i] = 0.4 * e.def.body_scale if e.def else 0.4
			_accumulate(i, pos)
			_largest_radius = maxf(_largest_radius, _radii[i])
		if not _cells.has(cell):
			var k := _cells.size()
			if k >= _buckets.size():
				_buckets.append([])
			_buckets[k].clear()
			_cells[cell] = _buckets[k]
		_cells[cell].append(i)
	if solve:
		for i in n:
			if not nodes[i] is Boss:
				(nodes[i] as Enemy).separation = _push[i]


func _accumulate(i: int, pos: Vector3) -> void:
	var force := Vector3.ZERO
	# Only earlier actors are in the grid. Bound the scan by their largest radius.
	# This also covers oversized bosses across more than one cell.
	var radius_i := _radii[i]
	var reach := radius_i + _largest_radius
	var first_z := floori((pos.z - reach) / CELL)
	var end_z := floori((pos.z + reach) / CELL) + 1
	for x in range(floori((pos.x - reach) / CELL), floori((pos.x + reach) / CELL) + 1):
		for z in range(first_z, end_z):
			var bucket: Variant = _cells.get(Vector2i(x, z))
			if bucket == null:
				continue
			for j: int in bucket:
				var delta := pos - _positions[j]
				var radius := radius_i + _radii[j]
				var d2 := delta.length_squared()
				if d2 >= radius * radius:
					continue
				if d2 < 0.0001:
					delta = Vector3.RIGHT.rotated(Vector3.UP, (i * 31 + j) * 2.4) * 0.01
					d2 = 0.0001
				var impulse := delta * (1.0 / sqrt(d2) - 1.0 / radius)
				force += impulse
				_push[j] -= impulse
	_push[i] = force


func candidates(center: Vector3, radius: float) -> Array[Node]:
	var indices: Array[int] = []
	var width := ceili(radius * 2 / CELL) + 1
	if width * width >= enemies.size():
		return enemies
	for x in range(floori((center.x - radius) / CELL), floori((center.x + radius) / CELL) + 1):
		for z in range(floori((center.z - radius) / CELL), floori((center.z + radius) / CELL) + 1):
			var bucket: Variant = _cells.get(Vector2i(x, z))
			if bucket != null:
				indices.append_array(bucket)
	indices.sort() # 同距目标和顺劈仍按原场景顺序选择
	var result: Array[Node] = []
	for i in indices:
		result.append(enemies[i])
	return result
