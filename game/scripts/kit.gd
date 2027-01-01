class_name Kit
extends RefCounted
## Petit atelier de maillages pour les lignes : faces planes, boîtes, balayages. Matières : voir line.gdshader.

enum { MAT, GLASS, LAMP, BALLAST, SCREEN, CONCRETE, CABIN, PAINT, TAIL, RAIL }
var v := PackedVector3Array()
var n := PackedVector3Array()
var c := PackedColorArray()
var u := PackedVector2Array()
var u2 := PackedVector2Array()
var ix := PackedInt32Array()


## Face vue de l'extérieur : bas gauche, bas droite, haut droite, haut gauche.
func quad(a: Vector3, b: Vector3, d: Vector3, e: Vector3, col: Color, m := MAT, slide := 0.0, q := [], both := false) -> void:
	var o := v.size()
	var w := (d - a).cross(b - a)
	if w.length_squared() < 1e-9:
		w = (e - a).cross(d - a)
	w = -w.normalized()
	for p: Vector3 in [a, b, d, e]:
		v.append(p)
		n.append(w)
		c.append(col)
		u.append(Vector2(m, slide))
	if q.is_empty():
		u2.append_array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
	else:
		u2.append_array(q)
	ix.append_array([o, o + 2, o + 1, o, o + 3, o + 2])
	if both:
		quad(b, a, e, d, col, m, slide, q)


func box(p: Vector3, s: Vector3, col: Color, m := MAT, faces := "xXyYzZ", slide := 0.0) -> void:
	var h := s * 0.5
	var k := func(x: float, y: float, z: float) -> Vector3: return p + Vector3(x * h.x, y * h.y, z * h.z)
	if "Z" in faces: quad(k.call(-1, -1, 1), k.call(1, -1, 1), k.call(1, 1, 1), k.call(-1, 1, 1), col, m, slide)
	if "z" in faces: quad(k.call(1, -1, -1), k.call(-1, -1, -1), k.call(-1, 1, -1), k.call(1, 1, -1), col, m, slide)
	if "X" in faces: quad(k.call(1, -1, 1), k.call(1, -1, -1), k.call(1, 1, -1), k.call(1, 1, 1), col, m, slide)
	if "x" in faces: quad(k.call(-1, -1, -1), k.call(-1, -1, 1), k.call(-1, 1, 1), k.call(-1, 1, -1), col, m, slide)
	if "Y" in faces: quad(k.call(-1, 1, 1), k.call(1, 1, 1), k.call(1, 1, -1), k.call(-1, 1, -1), col, m, slide, [Vector2(p.x - h.x, p.z + h.z), Vector2(p.x + h.x, p.z + h.z), Vector2(p.x + h.x, p.z - h.z), Vector2(p.x - h.x, p.z - h.z)])
	if "y" in faces: quad(k.call(-1, -1, -1), k.call(1, -1, -1), k.call(1, -1, 1), k.call(-1, -1, 1), col, m, slide)


## Poteau ou roue : prisme entre deux points.
func tube(a: Vector3, b: Vector3, r: float, col: Color, m := MAT, sides := 8, caps := true) -> void:
	var d := (b - a).normalized()
	var x := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
	var y := d.cross(x)
	for i in sides:
		var s := TAU * i / sides
		var t := TAU * (i + 1) / sides
		var p := (x * cos(s) + y * sin(s)) * r
		var q := (x * cos(t) + y * sin(t)) * r
		quad(a + p, a + q, b + q, b + p, col, m)
		if caps:
			quad(b, b + p, b + q, b + q, col, m)
			quad(a, a + q, a + p, a + p, col, m)


func mesh() -> ArrayMesh:
	var r := ArrayMesh.new()
	if v.is_empty():
		return r
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_COLOR] = c
	a[Mesh.ARRAY_TEX_UV] = u
	a[Mesh.ARRAY_TEX_UV2] = u2
	a[Mesh.ARRAY_INDEX] = ix
	r.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return r


# ---------- caisses ----------
## Une caisse vide à l'intérieur, avec fenêtres, portes coulissantes côté x positif (gauche du sens de marche, +z) ou négatif (droite), sièges.
## nose : longueur du nez avant ; tail : idem à l'arrière.
static func car(L: float, W: float, H: float, floor_y: float, doors: Array, side: int, nose: float, tail: float, main: Color, band: Color, sill: Color, bus := false) -> Kit:
	var k := Kit.new()
	var w := W * 0.5
	var z0 := -L * 0.5 + tail
	var z1 := L * 0.5 - nose
	var lo := 0.28 if bus else 0.22
	var wy0 := floor_y + (0.72 if bus else 0.85)
	var wy1 := H - 0.72
	var top := H - 0.34
	var dark := Color("15181d")
	var inn := Color("d9d6cc")
	for s: int in [-1, 1]:
		var cuts: Array = []
		if s == side:
			cuts = doors
		var f := func(a: float, b: float, y0: float, y1: float, col: Color, m: int, off := 0.0) -> void:
			var x := float(s) * (w + off)
			if s > 0: k.quad(Vector3(x, y0, b), Vector3(x, y0, a), Vector3(x, y1, a), Vector3(x, y1, b), col, m)
			else: k.quad(Vector3(x, y0, a), Vector3(x, y0, b), Vector3(x, y1, b), Vector3(x, y1, a), col, m)
		var g := func(a: float, b: float, y0: float, y1: float, col: Color) -> void:          # face intérieure
			var x := float(s) * (w - 0.07)
			if s < 0: k.quad(Vector3(x, y0, b), Vector3(x, y0, a), Vector3(x, y1, a), Vector3(x, y1, b), col, CABIN)
			else: k.quad(Vector3(x, y0, a), Vector3(x, y0, b), Vector3(x, y1, b), Vector3(x, y1, a), col, CABIN)
		var z := z0
		var marks: Array = cuts.map(func(q: float) -> Array: return [q - 0.65, q + 0.65])
		marks.append([z1, z1])
		for q: Array in marks:
			var a := z
			var b: float = q[0]
			f.call(a, b, lo, floor_y + 0.12, sill, PAINT)
			f.call(a, b, floor_y + 0.12, wy0, main, PAINT)
			f.call(a, b, wy0 - 0.16, wy0 - 0.02, band, PAINT, 0.006)
			f.call(a, b, wy1, top, main, PAINT)
			g.call(a, b, floor_y, wy0, inn)
			g.call(a, b, wy1, top, inn)
			var c := maxi(1, roundi((b - a) / 1.55))             # fenêtres et montants
			var st := (b - a) / c
			for i in c:
				var p := a + i * st
				f.call(p, p + st, wy0, wy1, dark, GLASS)
				g.call(p - 0.05, p + 0.05, wy0, wy1, Color("8f959a"))
			z = q[1]
		for q: float in cuts:                                     # portes : deux vantaux qui s'écartent, seuil et linteau
			f.call(q - 0.65, q + 0.65, lo, floor_y, sill, PAINT)
			f.call(q - 0.65, q + 0.65, top - 0.22, top, main, PAINT)
			g.call(q - 0.65, q + 0.65, top - 0.22, top, inn)
			for h: int in [-1, 1]:
				var a := minf(q, q + h * 0.65)
				var x := float(s) * (w + 0.02)
				for r: Array in [[floor_y, wy0 - 0.25, band, PAINT], [wy0 - 0.25, top - 0.22, dark, GLASS]]:
					if s > 0: k.quad(Vector3(x, r[0], a + 0.65), Vector3(x, r[0], a), Vector3(x, r[1], a), Vector3(x, r[1], a + 0.65), r[2], r[3], h, [], true)
					else: k.quad(Vector3(x, r[0], a), Vector3(x, r[0], a + 0.65), Vector3(x, r[1], a + 0.65), Vector3(x, r[1], a), r[2], r[3], h, [], true)
	# toit arrondi, dessous, plancher, plafond
	var pr := [Vector2(w, top), Vector2(w * 0.9, H - 0.1), Vector2(w * 0.6, H), Vector2(-w * 0.6, H), Vector2(-w * 0.9, H - 0.1), Vector2(-w, top)]
	for i in 5:
		k.quad(Vector3(pr[i].x, pr[i].y, z1), Vector3(pr[i].x, pr[i].y, z0), Vector3(pr[i + 1].x, pr[i + 1].y, z0), Vector3(pr[i + 1].x, pr[i + 1].y, z1), main.darkened(0.06 if i in [0, 4] else 0.18), PAINT)
	k.quad(Vector3(-w, lo, z0), Vector3(w, lo, z0), Vector3(w, lo, z1), Vector3(-w, lo, z1), Color("1b1c1f"))
	k.quad(Vector3(-w, floor_y, z1), Vector3(w, floor_y, z1), Vector3(w, floor_y, z0), Vector3(-w, floor_y, z0), Color("5b6068"), CABIN)
	k.quad(Vector3(-w, top, z0), Vector3(w, top, z0), Vector3(w, top, z1), Vector3(-w, top, z1), Color("eceae2"), CABIN)
	k.box(Vector3(0, H + 0.14, 0), Vector3(W * 0.62, 0.3, L * 0.34), Color("c9ccce"), MAT, "xXYzZ")
	var q := z0 + 0.9
	while q < z1 - 0.6:                                          # sièges, sauf devant les portes
		if not doors.any(func(d: float) -> bool: return absf(d - q) < 1.15):
			for s: int in [-1, 1]:
				k.box(Vector3(s * (w - 0.55), floor_y + 0.44, q), Vector3(0.86, 0.12, 0.44), band.darkened(0.2), CABIN)
				k.box(Vector3(s * (w - 0.55), floor_y + 0.82, q - 0.24), Vector3(0.86, 0.72, 0.1), band.darkened(0.1), CABIN)
		q += 0.95
	for d: float in doors:
		for s: int in [-1, 1]:
			k.tube(Vector3(s * 0.35, floor_y, d), Vector3(s * 0.35, top, d), 0.02, Color("f2c230"), CABIN, 5, false)
	for e: int in [1, -1]:                                            # bouts : nez profilé, ou intercirculation noire
		var d := nose if e > 0 else tail
		var z := z1 if e > 0 else z0
		if d <= 0.0:
			var a := Vector3(-e * w, lo, z)
			k.quad(Vector3(-e * w, lo, z) if e < 0 else Vector3(-w, lo, z), Vector3(w, lo, z) if e > 0 else Vector3(-w, lo, z), Vector3(e * w, top, z), Vector3(-e * w, top, z), Color("232529"))
			continue
		var tip := z + e * d
		var wt := w * (0.97 if bus else 0.82)
		var P := func(x: float, y: float, zz: float) -> Vector3: return Vector3(x * e, y, zz)
		var rake := d * (0.25 if bus else 0.8)
		var gy := floor_y + (0.45 if bus else 0.75)
		k.quad(P.call(-wt, lo, tip), P.call(wt, lo, tip), P.call(wt, gy, tip), P.call(-wt, gy, tip), band if not bus else main, PAINT)           # calandre
		k.quad(P.call(-wt, gy, tip), P.call(wt, gy, tip), P.call(w * 0.94, top - 0.1, tip - e * rake), P.call(-w * 0.94, top - 0.1, tip - e * rake), dark, GLASS)
		k.quad(P.call(-w * 0.94, top - 0.1, tip - e * rake), P.call(w * 0.94, top - 0.1, tip - e * rake), P.call(w * 0.6, H, z), P.call(-w * 0.6, H, z), main, PAINT)
		for s: int in [-1, 1]:
			var A: Vector3 = P.call(s * w, lo, z)
			var B: Vector3 = P.call(s * wt, lo, tip)
			var C: Vector3 = P.call(s * wt, gy, tip)
			var D: Vector3 = P.call(s * w * 0.94, top - 0.1, tip - e * rake)
			var E: Vector3 = P.call(s * w, top, z)
			var F: Vector3 = P.call(s * w, gy, z)
			if s > 0:
				k.quad(B, A, F, C, sill, PAINT)
				k.quad(C, F, E, D, main, PAINT)
			else:
				k.quad(A, B, C, F, sill, PAINT)
				k.quad(F, C, D, E, main, PAINT)
			k.quad(E, D, P.call(s * w * 0.6, H, z), P.call(s * w * 0.6, H, z), main, PAINT, 0.0, [], true)
			k.box(P.call(s * wt * 0.74, floor_y + 0.18, tip + e * 0.01), Vector3(0.36, 0.16, 0.05), Color.WHITE if e > 0 else Color("c02018"), LAMP if e > 0 else TAIL)
		if bus:
			k.box(P.call(0, top - 0.12, tip - e * rake * 0.9 + e * 0.05), Vector3(1.5, 0.26, 0.06), Color("ffb020"), SCREEN)
	return k
