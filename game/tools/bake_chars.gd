extends SceneTree
## Convertit les personnages (.dkc, sortis de tools/chars/export_chars.py) en ressources Godot.
## Usage : godot --headless --path game -s res://tools/bake_chars.gd -- <dossier>

var base := 0
var buf: PackedByteArray


func part(a: Array) -> PackedByteArray:
	return buf.slice(base + int(a[0]), base + int(a[0]) + int(a[1]))


func open(path: String) -> Dictionary:
	buf = FileAccess.get_file_as_bytes(path)
	var n := buf.decode_u32(4)
	base = 8 + n
	return JSON.parse_string(buf.slice(8, 8 + n).get_string_from_utf8())


func common(m: Dictionary) -> Array:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = part(m.v).to_vector3_array()
	a[Mesh.ARRAY_NORMAL] = part(m.nrm).to_vector3_array()
	a[Mesh.ARRAY_TEX_UV] = part(m.uv).to_vector2_array()
	a[Mesh.ARRAY_TEX_UV2] = part(m.uv2).to_vector2_array()
	a[Mesh.ARRAY_INDEX] = part(m.i).to_int32_array()
	return a


func crowd_mesh(m: Dictionary, variant: int) -> ArrayMesh:
	var a := common(m)
	var k1 := part(m.k1)
	for i in int(m.n):
		k1[i * 4 + 3] = variant
	a[Mesh.ARRAY_CUSTOM0] = part(m.k0)
	a[Mesh.ARRAY_CUSTOM1] = k1
	var fmt := (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	var r := ArrayMesh.new()
	r.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, fmt)
	r.custom_aabb = AABB(Vector3(-1.2, -0.2, -1.2), Vector3(2.4, 2.7, 2.4))
	return r


func body_mesh(m: Dictionary) -> ArrayMesh:
	var a := common(m)
	var c := part(m.c)
	var n := int(m.n)
	var col := PackedColorArray()
	col.resize(n)
	for i in n:
		col[i] = Color8(c[i * 4], c[i * 4 + 1], c[i * 4 + 2], c[i * 4 + 3])
	a[Mesh.ARRAY_COLOR] = col
	a[Mesh.ARRAY_BONES] = part(m.bi).to_int32_array()
	a[Mesh.ARRAY_WEIGHTS] = part(m.bw).to_float32_array()
	var r := ArrayMesh.new()
	var shapes: Array[Array] = []
	if m.has("bs"):
		var d := part(m.bs).to_vector3_array()
		r.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_RELATIVE
		for k in 3:
			r.add_blend_shape(["cligne", "bouche", "sourire"][k])
			var b := []
			b.resize(Mesh.ARRAY_MAX)
			b[Mesh.ARRAY_VERTEX] = d.slice(k * n, (k + 1) * n)
			var z := PackedVector3Array()
			z.resize(n)
			b[Mesh.ARRAY_NORMAL] = z
			shapes.append(b)
	r.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, shapes)
	return r


func library(ex: Dictionary, bones: PackedStringArray) -> AnimationLibrary:
	var lib := AnimationLibrary.new()
	for nm: String in ex.clips:
		var info: Array = ex.clips[nm]
		var q := part(ex["q_" + nm].arr).to_float32_array()
		var p := part(ex["p_" + nm].arr).to_vector3_array()
		var n := p.size()
		var nb := bones.size() - 1
		var an := Animation.new()
		var t := 1.0 if info[1] > 0.0 else float(info[0])          # un cycle de marche dure 1 : c'est la distance qui le fait avancer
		an.length = t
		an.loop_mode = Animation.LOOP_LINEAR if info[2] else Animation.LOOP_NONE
		var tp := an.add_track(Animation.TYPE_POSITION_3D)
		an.track_set_path(tp, "Skeleton3D:pelvis")
		for f in n:
			an.position_track_insert_key(tp, t * f / (n - 1), p[f])
		for b in nb:
			var tr := an.add_track(Animation.TYPE_ROTATION_3D)
			an.track_set_path(tr, "Skeleton3D:" + bones[b + 1])
			for f in n:
				var o := (f * nb + b) * 4
				an.rotation_track_insert_key(tr, t * f / (n - 1), Quaternion(q[o], q[o + 1], q[o + 2], q[o + 3]).normalized())
		an.optimize(0.002, 0.004)
		lib.add_animation(nm, an)
	return lib


func _init() -> void:
	var src: String = OS.get_cmdline_user_args()[0]
	var cr := CrowdData.new()
	var rows := 0
	var data := []
	for f in DirAccess.get_files_at(src):
		if not f.ends_with(".dkc"):
			continue
		var h := open(src.path_join(f))
		var ex: Dictionary = h.extra
		if ex.kind == "foule":
			var v := cr.names.size()
			cr.names.append(f.trim_prefix("f_").trim_suffix(".dkc"))
			cr.lod0.append(crowd_mesh(h.meshes.lod0, v))
			cr.lod1.append(crowd_mesh(h.meshes.lod1, v))
			cr.lod2.append(crowd_mesh(h.meshes.lod2, v))
			rows = int(ex.bones.shape[0])
			data.append(part(ex.bones.arr))
			for c: String in ex.clips:
				var i: Array = ex.clips[c]
				cr.clips[c] = [int(i[0]), int(i[1]), float(i[2])]
				if not cr.stride.has(c):
					cr.stride[c] = PackedFloat32Array()
				cr.stride[c].append(float(i[3]))
			continue
		var d := BodyData.new()
		for r: Array in ex.rest:
			d.bone_names.append(r[0])
			d.bone_parents.append(d.bone_names.find(r[1]) if r[1] != "" else -1)
			d.bone_offsets.append(Vector3(r[2], r[3], r[4]))
		d.top = ex.top
		for l in ["lod0", "lod1"]:
			if h.meshes.has(l):
				d.lods.append(body_mesh(h.meshes[l]))
		if ex.has("clips"):
			d.anims = library(ex, d.bone_names)
			d.clips = ex.clips
		ResourceSaver.save(d, "res://assets/chars/%s.res" % f.trim_suffix(".dkc"), ResourceSaver.FLAG_COMPRESS)
	# texture d'os : une bande de 66 colonnes par silhouette, une ligne par image d'animation
	var w := 66
	var n := data.size()
	var out := PackedByteArray()
	for y in rows:
		for v in n:
			out.append_array(data[v].slice(y * w * 8, (y + 1) * w * 8))
	cr.bones = ImageTexture.create_from_image(Image.create_from_data(w * n, rows, false, Image.FORMAT_RGBAH, out))
	ResourceSaver.save(cr, "res://assets/chars/crowd.res", ResourceSaver.FLAG_COMPRESS)
	print("foule : ", n, " silhouettes, ", rows, " poses ; fichiers ", DirAccess.get_files_at("res://assets/chars").size())
	quit()
