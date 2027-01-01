extends SceneTree
## roads.dkc (tools/bake/roads_bin.py) -> assets/data/roads.res


func _init() -> void:
	var buf := FileAccess.get_file_as_bytes(OS.get_cmdline_user_args()[0])
	var n := buf.decode_u32(4)
	var h: Dictionary = JSON.parse_string(buf.slice(8, 8 + n).get_string_from_utf8())
	var r := Roads.new()
	for k: String in h.arrays:
		var a: Array = h.arrays[k]
		var b := buf.slice(8 + n + int(a[0]), 8 + n + int(a[0]) + int(a[1]))
		var v: Variant = b.to_int32_array() if a[2] == "int32" else (b.to_vector3_array() if a[3] == 3 else b.to_float32_array())
		assert(k in r, k)
		r.set(k, v)
	r.names = PackedStringArray(h.names)
	r.stop_names = PackedStringArray(h.stops)
	r.find_rings()
	ResourceSaver.save(r, "res://assets/data/roads.res", ResourceSaver.FLAG_COMPRESS)
	print("réseau : ", r.lane_len.size(), " voies, ", r.ped_len.size(), " trottoirs, ", r.names.size(), " rues")
	quit()
