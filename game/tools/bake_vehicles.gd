extends SceneTree
## Convertit vehicules.dkc (sorti de tools/vehicles/build.py) en ressource Godot.
## godot --headless --path game -s res://tools/bake_vehicles.gd -- <vehicules.dkc>

var base := 0
var buf: PackedByteArray


func part(a: Array) -> PackedByteArray:
	return buf.slice(base + int(a[0]), base + int(a[0]) + int(a[1]))


func _init() -> void:
	buf = FileAccess.get_file_as_bytes(OS.get_cmdline_user_args()[0])
	var n := buf.decode_u32(4)
	base = 8 + n
	var h: Dictionary = JSON.parse_string(buf.slice(8, 8 + n).get_string_from_utf8())
	var d := VehicleData.new()
	d.dims = h.extra
	for k: String in h.meshes:
		var m: Dictionary = h.meshes[k]
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = part(m.v).to_vector3_array()
		a[Mesh.ARRAY_NORMAL] = part(m.nrm).to_vector3_array()
		a[Mesh.ARRAY_TEX_UV] = part(m.uv).to_vector2_array()
		a[Mesh.ARRAY_TEX_UV2] = part(m.uv2).to_vector2_array()
		a[Mesh.ARRAY_INDEX] = part(m.i).to_int32_array()
		a[Mesh.ARRAY_CUSTOM0] = part(m.k0)
		var r := ArrayMesh.new()
		r.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		d.meshes[k] = r
	ResourceSaver.save(d, "res://assets/vehicles/vehicles.res", ResourceSaver.FLAG_COMPRESS)
	print("véhicules : ", d.meshes.size(), " maillages")
	quit()
