class_name MapView
extends Control
## Carte de toute la région : on la fait glisser, on zoome jusqu'aux maisons, on touche un lieu ou n'importe quel point.

const WEST := -15104.0
const NORTH := 25856.0
const W := 50432.0                   # mètres couverts
const H := 36096.0
var g: Game
var tex: Texture2D
var center := Vector2.ZERO           # point du monde (x, z) au milieu de l'écran
var zoom := 0.2                      # pixels par mètre
var only := ""                       # genre de lieux montré, vide : les principaux
var pick := Vector3.INF
var pick_name := ""
var _fine: Node2D                    # rues et maisons, tracées une fois par secteur
var _over: Control
var _done := {}                      # secteur -> Node2D
var _names := {}                     # secteur -> [[texte, position, angle, longueur]]
var _drag := {}                      # doigt -> position
var _pinch := 0.0
var _moved := 0.0
signal picked(p: Vector3, nm: String)


func _init(game: Game) -> void:
	g = game
	tex = load("res://assets/region/carte.webp")
	clip_contents = true
	focus_mode = Control.FOCUS_ALL


static func uv(p: Vector3) -> Vector2:
	return Vector2((p.x - WEST) / W, (p.z + NORTH) / H)


func _ready() -> void:
	_fine = Node2D.new()
	add_child(_fine)
	_over = Control.new()
	_over.set_anchors_preset(Control.PRESET_FULL_RECT)
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.draw.connect(_marks)
	add_child(_over)
	var p := g.at()
	center = Vector2(p.x, p.z)
	resized.connect(_clampit)


func to_px(p: Vector2) -> Vector2:
	return (p - center) * zoom + size * 0.5


func to_world(q: Vector2) -> Vector2:
	return (q - size * 0.5) / zoom + center


func _clampit() -> void:
	if size.y < 50.0:
		return
	zoom = clampf(zoom, minf(size.x / W, size.y / H) * 0.98, 3.0)
	var half := size * 0.5 / zoom
	var a := Vector2(WEST, -NORTH)
	var s := Vector2(W, H)
	for i in 2:
		center[i] = clampf(center[i], a[i] + half[i], a[i] + s[i] - half[i]) if half[i] * 2.0 < s[i] else a[i] + s[i] * 0.5
	_fine.position = size * 0.5 - center * zoom
	_fine.scale = Vector2.ONE * zoom
	_fine.visible = zoom > 0.34
	queue_redraw()
	_over.queue_redraw()


func scale_at(k: float, q: Vector2) -> void:
	var w := to_world(q)
	zoom *= k
	_clampit()
	center += w - to_world(q)
	_clampit()


## Amène un lieu au milieu et le choisit.
func show_place(p: Vector3, nm: String) -> void:
	center = Vector2(p.x, p.z)
	zoom = maxf(zoom, 0.5)
	_choose(p, nm)


func _choose(p: Vector3, nm: String) -> void:
	pick = p
	pick_name = nm
	_clampit()
	picked.emit(p, nm)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		scale_at(1.22 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 0.82, e.position)
		accept_event()
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and _drag.size() < 2:
		if e.pressed:
			_moved = 0.0
		elif _moved < 12.0:
			_tap(e.position)
		accept_event()
	elif e is InputEventMouseMotion and (e.button_mask & MOUSE_BUTTON_MASK_LEFT) and _drag.size() < 2:
		_moved += e.relative.length()
		center -= e.relative / zoom
		_clampit()
		accept_event()


func _input(e: InputEvent) -> void:                 # pincement à deux doigts
	if not is_visible_in_tree():
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			_drag[e.index] = e.position
		else:
			_drag.erase(e.index)
		_pinch = 0.0
	elif e is InputEventScreenDrag:
		_drag[e.index] = e.position
		if _drag.size() == 2:
			var v: Array = _drag.values()
			var d: float = (v[0] as Vector2).distance_to(v[1])
			if _pinch > 0.0:
				scale_at(d / _pinch, (v[0] + v[1]) * 0.5 - global_position)
			_pinch = d
			_moved = 99.0


func _process(dt: float) -> void:
	if not is_visible_in_tree():
		return
	if has_focus():
		var m := Vector2(Input.get_axis("ui_left", "ui_right"), Input.get_axis("ui_up", "ui_down"))
		if m != Vector2.ZERO:
			center += m * dt * 420.0 / zoom
			_clampit()
	if _fine.visible:
		_sketch()


## Trace quelques secteurs par image, du centre vers les bords, et oublie les plus éloignés.
func _sketch() -> void:
	var r := g.world.region
	var a := r.sec_of(Vector3(to_world(Vector2.ZERO).x, 0, to_world(size).y))
	var b := r.sec_of(Vector3(to_world(size).x, 0, to_world(Vector2.ZERO).y))
	var mid := Vector2(a + b) * 0.5
	var todo: Array[Vector2i] = []
	for i in range(maxi(a.x, 0), mini(b.x, r.nx - 1) + 1):
		for j in range(maxi(a.y, 0), mini(b.y, r.ny - 1) + 1):
			if not _done.has(Vector2i(i, j)):
				todo.append(Vector2i(i, j))
	todo.sort_custom(func(p: Vector2i, q: Vector2i) -> bool: return (Vector2(p) - mid).length_squared() < (Vector2(q) - mid).length_squared())
	var t := Time.get_ticks_usec()
	for id in todo:
		var n := Node2D.new()
		n.draw.connect(func() -> void: r.paint(n, id, Transform2D.IDENTITY))
		_fine.add_child(n)
		_done[id] = n
		_names[id] = _label(r.streets(id))
		if Time.get_ticks_usec() - t > 5000:
			break
	if not todo.is_empty():
		_over.queue_redraw()
	if _done.size() > 420:
		for id: Vector2i in _done.keys():
			if (Vector2(id) - mid).length() > 16.0:
				_done[id].queue_free()
				_done.erase(id)
				_names.erase(id)


func _label(edges: Array) -> Array:
	var best := {}
	for e: Array in edges:
		var pts: PackedVector3Array = e[0]
		if e[4] == "" or pts.size() < 2:
			continue
		var l := pts[0].distance_to(pts[-1])
		if l > 25.0 and (not best.has(e[4]) or best[e[4]][3] < l):
			var k := pts.size() / 2
			var u := pts[k - 1]
			var v := pts[k]
			var ang := atan2(v.z - u.z, v.x - u.x)
			best[e[4]] = [e[4], Vector2((u.x + v.x) * 0.5, (u.z + v.z) * 0.5), wrapf(ang + PI, -PI, PI) if absf(ang) > PI * 0.5 else ang, l, e[1]]
	return best.values()


func shown() -> Array:
	if only != "":
		return Places.all.filter(func(d: Dictionary) -> bool: return d.f == only)
	return Places.all.filter(func(d: Dictionary) -> bool: return d.f in (["monument", "culture", "commune"] if zoom < 0.12 else (["monument", "culture", "commune", "gare", "TER", "marché", "sport", "port", "culte"] if zoom < 0.3 else Places.ORDER)))


func _tap(q: Vector2) -> void:
	var best := 30.0
	var hit := {}
	for m: Dictionary in shown():
		var d := to_px(Vector2(m.pos.x, m.pos.z)).distance_to(q)
		if d < best:
			best = d
			hit = m
	if hit.is_empty():
		var w := to_world(q)
		var s := g.world.region.nearest_street(Vector3(w.x, 0, w.y), 90.0, true) if zoom > 0.15 else {}
		_choose(Vector3(w.x, 0, w.y), s.get("name", ""))
	else:
		_choose(hit.pos, hit.n)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("2b6f93"))
	draw_texture_rect(tex, Rect2(to_px(Vector2(WEST, -NORTH)), Vector2(W, H) * zoom), false)


func _marks() -> void:
	var c := _over
	var view := Rect2(Vector2.ZERO, size).grow(30)
	# lignes du TER et du BRT
	for l: Dictionary in g.world.lines.list:
		var pts := PackedVector2Array()
		var k := maxi(1, int(3.0 / (zoom * 8.0)))
		for i in range(0, l.p.size(), k):
			pts.append(to_px(Vector2(l.p[i].x, l.p[i].z)))
		c.draw_polyline(pts, Color(Ui.CREAM, 0.9), 6.0, true)
		c.draw_polyline(pts, l.color, 3.5, true)
	# lieux : les plus importants d'abord, jamais un nom sur l'autre
	var fl := Ui.font("label", 700)
	var used: Array[Rect2] = []
	var tags := []
	var spots := shown().filter(func(m: Dictionary) -> bool: return view.has_point(to_px(Vector2(m.pos.x, m.pos.z))))
	spots.sort_custom(func(m: Dictionary, n: Dictionary) -> bool: return Places.ORDER.find(m.f) < Places.ORDER.find(n.f))
	var kept := []
	for m: Dictionary in spots:
		var q := to_px(Vector2(m.pos.x, m.pos.z))
		var r := Rect2(q - Vector2(13, 13), Vector2(26, 26))
		if only == "" and used.any(func(o: Rect2) -> bool: return o.intersects(r)):
			continue
		used.append(r)
		kept.append([q, m])
	for z: Array in kept:
		var q: Vector2 = z[0]
		var m: Dictionary = z[1]
		var w := fl.get_string_size(m.n, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
		for o: Vector2 in [Vector2(-w * 0.5, 34), Vector2(-w * 0.5, -22), Vector2(20, 6), Vector2(-w - 20, 6)]:
			var r := Rect2(q + o - Vector2(3, 17), Vector2(w + 6, 23))
			if not used.any(func(u: Rect2) -> bool: return u.intersects(r)):
				used.append(r)
				tags.append([q + o, m.n])
				break
	# rues
	if _fine.visible and zoom > 0.55:
		var f := Ui.font("label", 600)
		for id: Vector2i in _names:
			for n: Array in _names[id]:
				var q := to_px(n[1])
				if not view.has_point(q) or n[3] * zoom < (60.0 if n[4] > 5 else 35.0):
					continue
				var fs := 15 if zoom < 1.2 else 19
				var w := f.get_string_size(n[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				var ext := Vector2(absf(cos(n[2])) * w + 14, absf(sin(n[2])) * w + 14)
				var r := Rect2(q - ext * 0.5, ext)
				if used.any(func(u: Rect2) -> bool: return u.intersects(r)):
					continue
				used.append(r)
				c.draw_set_transform(q, n[2])
				c.draw_string_outline(f, Vector2(-w * 0.5, fs * 0.36), n[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, Color("fffdf4"))
				c.draw_string(f, Vector2(-w * 0.5, fs * 0.36), n[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("5a4632"))
				c.draw_set_transform(Vector2.ZERO)
	for i in range(kept.size() - 1, -1, -1):
		g.hud._badge(c, kept[i][0], Places.KINDS[kept[i][1].f][1], Places.KINDS[kept[i][1].f][2], 13)
	for t: Array in tags:
		c.draw_string_outline(fl, t[0], t[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 7, Ui.CREAM)
		c.draw_string(fl, t[0], t[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Ui.DEEP)
	if g.waypoint != Vector3.INF:
		g.hud._badge(c, to_px(Vector2(g.waypoint.x, g.waypoint.z)), "flag", Ui.BLUE, 15)
	if pick != Vector3.INF:
		var q := to_px(Vector2(pick.x, pick.z))
		c.draw_arc(q, 24, 0, TAU, 32, Ui.RED, 5, true)
		c.draw_circle(q, 5, Ui.RED, true, -1, true)
	# joueur
	var me := g.at()
	var q := to_px(Vector2(me.x, me.z))
	var h := g.heading()
	var d := Vector2(sin(h), cos(h))
	var s := Vector2(-d.y, d.x)
	c.draw_circle(q, 19, Color(Ui.DEEP, 0.35), true, -1, true)
	c.draw_colored_polygon(PackedVector2Array([q + d * 18, q - d * 11 + s * 13, q - d * 5, q - d * 11 - s * 13]), Ui.DEEP)
	c.draw_colored_polygon(PackedVector2Array([q + d * 13.5, q - d * 7.5 + s * 9, q - d * 3, q - d * 7.5 - s * 9]), Ui.YELLOW)
