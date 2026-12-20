extends RefCounted
## Convert the authored joint-local pieces to a shared rest-space mesh once per model.
## Keep weapons, plates and fingers rigid. Only cloth and flexible joints share weights.

class Surface:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uv := PackedVector2Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var indices := PackedInt32Array()
	var material: Material

	func append(mesh: Mesh, surface: int, joint: String, origin: Vector3, ids: Dictionary) -> void:
		var data := mesh.surface_get_arrays(surface)
		var start := vertices.size()
		material = mesh.surface_get_material(surface)
		normals.append_array(data[Mesh.ARRAY_NORMAL])
		colors.append_array(data[Mesh.ARRAY_COLOR])
		uv.append_array(data[Mesh.ARRAY_TEX_UV])
		var primary: int = ids[joint]
		var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		for point in points:
			var other := primary
			var weight := 0.0
			var depth := -point.y
			match joint:
				"mantle":
					if depth < 0.35:
						other = ids.body
						weight = 1.0 - smoothstep(0.0, 0.35, depth)
					else:
						other = ids.hem
						weight = smoothstep(0.35, 0.92, depth)
				"robe":
					other = ids.hips
					weight = 1.0 - smoothstep(0.0, 0.72, depth)
				"elbow_l", "elbow_r", "shin_l", "shin_r":
					other = ids[PlayerRig.PARENT[joint]]
					weight = 0.5 * (1.0 - smoothstep(-0.045, 0.096, depth))
				"leg_l", "leg_r":
					other = ids.hips
					weight = 0.6 * (1.0 - smoothstep(-0.045, 0.15, depth))
			vertices.append(point + origin)
			bones.append(primary)
			bones.append(other)
			bones.append(0)
			bones.append(0)
			weights.append(1.0 - weight)
			weights.append(weight)
			weights.append(0.0)
			weights.append(0.0)
		if data[Mesh.ARRAY_INDEX] == null:
			for i in points.size():
				indices.append(start + i)
		else:
			for i in data[Mesh.ARRAY_INDEX]:
				indices.append(start + i)

	func bake(out: ArrayMesh) -> void:
		var data := []
		data.resize(Mesh.ARRAY_MAX)
		data[Mesh.ARRAY_VERTEX] = vertices
		data[Mesh.ARRAY_NORMAL] = normals
		data[Mesh.ARRAY_COLOR] = colors
		data[Mesh.ARRAY_TEX_UV] = uv
		data[Mesh.ARRAY_BONES] = bones
		data[Mesh.ARRAY_WEIGHTS] = weights
		data[Mesh.ARRAY_INDEX] = indices
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
		out.surface_set_material(out.get_surface_count() - 1, material)


static func bake(rig: Dictionary, ids: Dictionary) -> ArrayMesh:
	var surfaces := {}
	for joint: String in rig:
		var mesh: Mesh = rig[joint][0]
		for i in mesh.get_surface_count():
			var slot := mesh.surface_get_material(i).resource_name
			if not surfaces.has(slot):
				surfaces[slot] = Surface.new()
			surfaces[slot].append(mesh, i, joint, rig[joint][1], ids)
	var out := ArrayMesh.new()
	for surface: Surface in surfaces.values():
		surface.bake(out)
	return out
