extends SceneTree
## Retire des dalles les voitures garées qui mordent sur une voie de circulation, qui serrent un carrefour ou qui barrent le chemin
## des passants. Dans un virage, on laisse un demi-mètre de plus : un joueur au volant coupe un peu.
## À relancer après toute reconstruction des dalles ou du réseau :
##   godot --headless -s res://tools/ungarer.gd -- [essai]
## « essai » compte sans rien écrire.

func _init() -> void:
	call_deferred("_go")


## Deux rectangles orientés, vus de dessus, se touchent-ils ? (centre, axe long, demi-longueur, demi-largeur)
static func touch(a: Vector2, u: Vector2, al: float, aw: float, b: Vector2, v: Vector2, bl: float, bw: float) -> bool:
	var d := b - a
	for ax: Vector2 in [u, u.orthogonal(), v, v.orthogonal()]:
		var ra := al * absf(u.dot(ax)) + aw * absf(u.orthogonal().dot(ax))
		var rb := bl * absf(v.dot(ax)) + bw * absf(v.orthogonal().dot(ax))
		if absf(d.dot(ax)) > ra + rb:
			return false
	return true


func _go() -> void:
	var test := "essai" in OS.get_cmdline_user_args()
	var r: Roads = load("res://assets/data/roads.res")
	var dims: Dictionary = (load("res://assets/vehicles/vehicles.res") as VehicleData).dims
	var wide := func(mix: Array) -> float:
		var m := 0.0
		for k: Variant in mix:
			m = maxf(m, dims[str(k[0]) if k is Array else str(k)].W)
		return m * 0.5 + 0.06
	var half := [wide.call(Traffic.MIX_SMALL), wide.call(Traffic.MIX_SMALL), wide.call(Traffic.MIX_BIG), wide.call(Traffic.MIX_BIG)]
	var grid := {}
	for l in r.lane_len.size():
		if r.open[l] == 0:
			continue
		var s := 0.0
		while s <= r.lane_len[l]:
			var p := r.at(l, s)
			var d := r.dir(l, s)
			var c := Vector2i(floori(p.x / 6.0), floori(p.z / 6.0))
			if not grid.has(c):
				grid[c] = []
			var end := minf(s, r.lane_len[l] - s)
			var more := 0.55 if r.kind[l] == 1 else lerpf(0.45, 0.0, clampf((end - 9.0) / 4.0, 0.0, 1.0))
			grid[c].append([0, Vector2(p.x, p.z), Vector2(d.x, d.z).normalized(), 0.35, half[r.rank[l]] + more, p.y, l])
			s += 0.5
	for l in r.ped_len.size():
		var s := 0.0
		while s <= r.ped_len[l]:
			var p := r.ped_at(l, s)
			var c := Vector2i(floori(p.x / 6.0), floori(p.z / 6.0))
			if not grid.has(c):
				grid[c] = []
			grid[c].append([1, Vector2(p.x, p.z), Vector2.RIGHT, 0.16, 0.16, p.y, l])
			s += 0.4
	var total := 0
	var out := [0, 0]
	var files := 0
	for f in DirAccess.get_files_at("res://assets/tiles"):
		if not f.begins_with("m_") or not f.ends_with(".res"):
			continue
		var t: TileMid = load("res://assets/tiles/" + f)
		var keep := PackedFloat32Array()
		for i in range(0, t.parked.size(), 6):
			total += 1
			var p := t.origin + Vector3(t.parked[i + 1], t.parked[i + 2], t.parked[i + 3])
			var q: Dictionary = dims[Fleet.MODELS[int(t.parked[i])]]
			var x := Fleet.parked_xf(p, t.parked[i + 4])
			var ax := Vector2(x.basis.z.x, x.basis.z.z).normalized()
			var c := Vector2i(floori(p.x / 6.0), floori(p.z / 6.0))
			var why := -1
			for dx in [-1, 0, 1]:
				for dz in [-1, 0, 1]:
					for e: Array in grid.get(c + Vector2i(dx, dz), []):
						if why != 0 and absf(e[5] - p.y) < 2.5 and touch(Vector2(p.x, p.z), ax, q.L * 0.5, q.W * 0.5, e[1], e[2], e[3], e[4]):
							why = e[0]
			if why < 0:
				keep.append_array(t.parked.slice(i, i + 6))
			else:
				out[why] += 1
		if keep.size() != t.parked.size():
			files += 1
			if not test:
				t.parked = keep
				ResourceSaver.save(t, t.resource_path, ResourceSaver.FLAG_COMPRESS)
	print("%d garées, %d mordent sur une voie, %d barrent un trottoir ou un passage ; %d dalles %s ; demi-largeurs %s" % [total, out[0], out[1], files, "à corriger" if test else "corrigées", half])
	quit()
