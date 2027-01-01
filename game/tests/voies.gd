extends SceneTree
## Balaye toutes les voies avec le gabarit d'une voiture : rien ne doit se trouver sur la chaussée.
## godot --headless -s res://tests/voies.gd -- <part> <parts>

func _init() -> void:
	call_deferred("_go")


func _go() -> void:
	var a := OS.get_cmdline_user_args()
	var part := int(a[0])
	var parts := int(a[1])
	var w := World.new()
	w.level = 0
	root.add_child(w)
	w.running = false
	w.set_process(false)
	var r := w.roads
	var list := []
	var lanes := 0
	for l in r.lane_len.size():
		if r.open[l] == 0 or r.kind[l] == 1 and r.nexts(l).is_empty():      # ruelles fermées, et mouvements vers une voie supprimée : personne n'y roule
			continue
		lanes += 1
		var s := 0.0
		while s <= r.lane_len[l]:
			var p := r.at(l, s)
			if p.x > -758 and p.x < 630 and p.z > -758 and p.z < 630:
				var t := City.tile_of(p)
				list.append([t.x * 100 + t.y, l, s])
			s += 1.0
	list.sort()
	list = list.slice(list.size() * part / parts, list.size() * (part + 1) / parts)
	var last := -1
	var bad := {}
	var kerb := {}
	var n := 0
	for q: Array in list:
		var p := r.at(q[1], q[2])
		if q[0] != last or not w.city.is_near(p):
			last = q[0]
			while w.city.settle(p, 60000) < 1.0:
				pass
			w.fleet.set_parked(w.city, w.region)
			await physics_frame
			await physics_frame
		n += 1
		var d := r.dir(q[1], q[2])
		if not w.fits(p, d, 0.86):
			var y := w.ground_y(p, 1.2, 1.0)
			var store := bad
			if is_nan(y) or absf(y - p.y) > 0.1:
				store = kerb
			elif w._slot != null:
				(w._slot.shape as BoxShape3D).size = Vector3(1.86, 0.9, 1.4)
				w._slot.transform = Transform3D(Basis(Vector3.UP, atan2(d.x, d.z)), p + Vector3(0, 0.95, 0))
				if w.get_world_3d().direct_space_state.intersect_shape(w._slot, 1).is_empty():
					store = kerb
			var k := "%d" % q[1]
			if not store.has(k):
				store[k] = []
			store[k].append([q[2], p])
	print("part %d : %d points (%d voies au total), %d voies avec un obstacle, %d voies qui mordent un trottoir" % [part, n, lanes, bad.size(), kerb.size()])
	for k: String in bad:
		var l := int(k)
		print("O voie %s type %d rang %d long %.1f, %d points de %.0f à %.0f, premier %s %s" % [k, r.kind[l], r.rank[l], r.lane_len[l], bad[k].size(), bad[k][0][0], bad[k][-1][0], bad[k][0][1].snappedf(0.1), r.names[r.name_id[l]] if r.name_id[l] >= 0 else ""])
	for k: String in kerb:
		var l := int(k)
		if kerb[k].size() > 2:
			print("T voie %s type %d rang %d long %.1f, %d points de %.0f à %.0f, premier %s" % [k, r.kind[l], r.rank[l], r.lane_len[l], kerb[k].size(), kerb[k][0][0], kerb[k][-1][0], kerb[k][0][1].snappedf(0.1)])
	quit(0 if bad.is_empty() else 1)
