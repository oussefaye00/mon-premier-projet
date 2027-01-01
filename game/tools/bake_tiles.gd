extends SceneTree
## Convertit les fichiers .dkl (sortis de tools/bake) en ressources Godot compressées.
## Usage : godot --headless --path game -s res://tools/bake_tiles.gd -- <dossier> [numéro nombre]

const CARS := ["berline", "compacte", "suv", "pickup", "taxi", "van"]
const FMT := (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES
var base := 0
var buf: PackedByteArray


func part(a: Array) -> PackedByteArray:
	return buf.slice(base + int(a[0]), base + int(a[0]) + int(a[1]))


func mesh(d: Dictionary, name: String) -> ArrayMesh:
	if not d.has(name):
		return null
	var m: Dictionary = d[name]
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = part(m.v).to_vector3_array()
	arr[Mesh.ARRAY_NORMAL] = part(m.nrm).to_vector3_array()
	arr[Mesh.ARRAY_TEX_UV] = part(m.uv).to_vector2_array()
	var c := part(m.c)
	var n := int(m.n)
	var col := PackedColorArray()
	col.resize(n)
	for i in n:
		col[i] = Color8(c[i * 4], c[i * 4 + 1], c[i * 4 + 2], c[i * 4 + 3])
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_CUSTOM0] = part(m.k)
	arr[Mesh.ARRAY_INDEX] = part(m.i).to_int32_array()
	var r := ArrayMesh.new()
	r.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, FMT)
	return r


func open(path: String) -> Dictionary:
	buf = FileAccess.get_file_as_bytes(path)
	var n := buf.decode_u32(4)
	base = 8 + n
	return JSON.parse_string(buf.slice(8, 8 + n).get_string_from_utf8())


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var src := a[0]
	var part_i := int(a[1]) if a.size() > 1 else 0
	var part_n := int(a[2]) if a.size() > 2 else 1
	var t0 := Time.get_ticks_msec()
	var files := DirAccess.get_files_at(src)
	var k := 0
	var bytes := 0
	for f in files:
		if not f.ends_with(".dkl"):
			continue
		k += 1
		if k % part_n != part_i:
			continue
		var h := open(src.path_join(f))
		var ex: Dictionary = h.extra
		if ex.has("origins"):                         # far, objets, reperes : plusieurs maillages dans un même fichier
			var far := FarData.new()
			for nm: String in h.meshes:
				far.names.append(nm)
				far.origins.append(Vector3(ex.origins[nm][0], ex.origins[nm][1], ex.origins[nm][2]))
				far.meshes.append(mesh(h.meshes, nm))
			ResourceSaver.save(far, "res://assets/tiles/far.res" if f == "far.dkl" else "res://assets/region/%s.res" % f.get_basename(), ResourceSaver.FLAG_COMPRESS)
			continue
		var id := "%d_%d" % [int(ex.i), int(ex.j)]
		var mid := TileMid.new()
		mid.origin = Vector3(ex.o[0], ex.o[1], ex.o[2])
		mid.ground = mesh(h.meshes, "ground")
		mid.mid = mesh(h.meshes, "mid")
		mid.trees = mesh(h.meshes, "mcut")
		for t: Array in ex.parked:
			mid.parked.append_array([CARS.find(t[0]), t[1], t[2], t[3], t[4], t[5]])
		ResourceSaver.save(mid, "res://assets/tiles/m_%s.res" % id, ResourceSaver.FLAG_COMPRESS)
		var nr := TileNear.new()
		nr.near = mesh(h.meshes, "near")
		nr.det = mesh(h.meshes, "det")
		nr.cut = mesh(h.meshes, "cut")
		if ex.has("col"):
			nr.col = ConcavePolygonShape3D.new()
			nr.col.set_faces(part(ex.col.arr).to_vector3_array())
		ResourceSaver.save(nr, "res://assets/tiles/n_%s.res" % id, ResourceSaver.FLAG_COMPRESS)
	print("lot ", part_i, " : ", (Time.get_ticks_msec() - t0) / 1000.0, " s")
	quit()
