class_name MapView
extends Control
## Carte complète : déplacement, zoom, noms de rues, lieux, itinéraire, repère posé d'un appui.

const SIDE := 1536.0                 # mètres couverts par la carte
const WEST := -832.0
static var _names: Array = []        # [texte, position, angle, longueur]
var g: Game
var tex: Texture2D
var center := Vector2.ZERO           # point du monde (x, z) au milieu de l'écran
var zoom := 0.7                      # pixels par mètre
var _drag := {}                      # doigt -> position
var _pinch := 0.0
var _moved := 0.0
var _hover := ""
var _fresh := true
signal picked(p: Vector3)


func _init(game: Game) -> void:
	g = game
	tex = load("res://assets/tex/minimap.png")
	clip_contents = true
	focus_mode = Control.FOCUS_ALL


static func uv(p: Vector3) -> Vector2:
	return Vector2(p.x - WEST, p.z - WEST) / SIDE


func _ready() -> void:
	if _names.is_empty():
		_collect()
	var p := g.at()
	center = Vector2(p.x, p.z)
	resized.connect(func() -> void:
		if _fresh and size.y > 50.0:           # à l'ouverture, on voit le quartier ; dézoomer montre toute la carte
			_fresh = false
			zoom = maxf(zoom, minf(size.x, size.y) / SIDE * 1.4)
		_clampit())


## Une étiquette par rue, sur son plus long tronçon droit, répétée si la rue est longue.
func _collect() -> void:
	var r := g.world.roads
	var by := {}
	for l in r.lane_len.size():
		if r.kind[l] == 0 and r.name_id[l] >= 0 and r.lane_len[l] > 24.0:
			var n := r.names[r.name_id[l]]
			if n == "":
				continue
			if not by.has(n):
				by[n] = []
			by[n].append([r.lane_len[l], r.at(l, r.lane_len[l] * 0.5), r.dir(l, r.lane_len[l] * 0.5)])
	for n: String in by:
		var L: Array = by[n]
		L.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
		var kept := []
		for q: Array in L:
			var ok := true
			for k: Array in kept:
				if (k[1] as Vector3).distance_to(q[1]) < 260.0:
					ok = false
			if ok:
				kept.append(q)
				if q[1].x < Limits.X0 or q[1].x > Limits.X1 or q[1].z < Limits.Z0 or q[1].z > Limits.Z1:
					continue
				var a := atan2(q[2].z, q[2].x)
				if absf(a) > PI * 0.5:
					a = wrapf(a + PI, -PI, PI)
				_names.append([n, Vector2(q[1].x, q[1].z), a, q[0]])


func to_px(p: Vector2) -> Vector2:
	return (p - center) * zoom + size * 0.5


func to_world(q: Vector2) -> Vector2:
	return (q - size * 0.5) / zoom + center


func _clampit() -> void:
	zoom = clampf(zoom, minf(size.x, size.y) / SIDE * 0.95, 4.5)
	var half := size * 0.5 / zoom                 # l'écran reste rempli par la carte tant qu'elle est assez grande
	for i in 2:
		center[i] = clampf(center[i], WEST + half[i], WEST + SIDE - half[i]) if half[i] * 2.0 < SIDE else WEST + SIDE * 0.5
	queue_redraw()


func scale_at(k: float, q: Vector2) -> void:
	var w := to_world(q)
	zoom *= k
	_clampit()
	center += w - to_world(q)
	_clampit()


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		scale_at(1.18 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 0.85, e.position)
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
	if not is_visible_in_tree() or not has_focus():
		return
	var m := Vector2(Input.get_axis("ui_left", "ui_right"), Input.get_axis("ui_up", "ui_down"))
	if m != Vector2.ZERO:
		center += m * dt * 420.0 / zoom
		_clampit()


func _tap(q: Vector2) -> void:
	var w := to_world(q)
	for m: Dictionary in g.landmarks():
		if to_px(Vector2(m.pos.x, m.pos.z)).distance_to(q) < 26.0:
			w = Vector2(m.pos.x, m.pos.z)
	picked.emit(Vector3(w.x, 0, w.y))
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("262f45"))          # au-delà, rien n'est encore construit : ni terre, ni mer
	var a := to_px(Vector2(WEST, WEST))
	draw_texture_rect(tex, Rect2(a, Vector2(SIDE, SIDE) * zoom), false)
	# limite de la zone jouable
	var z0 := to_px(Vector2(Limits.X0, Limits.Z0))
	var z1 := to_px(Vector2(Limits.X1, Limits.Z1))
	var veil := Color(Ui.DEEP, 0.45)
	draw_rect(Rect2(a, Vector2(SIDE * zoom, z0.y - a.y)), veil)
	draw_rect(Rect2(Vector2(a.x, z1.y), Vector2(SIDE * zoom, a.y + SIDE * zoom - z1.y)), veil)
	draw_rect(Rect2(Vector2(a.x, z0.y), Vector2(z0.x - a.x, z1.y - z0.y)), veil)
	draw_rect(Rect2(Vector2(z1.x, z0.y), Vector2(a.x + SIDE * zoom - z1.x, z1.y - z0.y)), veil)
	draw_dashed_line(z0, Vector2(z1.x, z0.y), Ui.RED, 3, 14)
	draw_dashed_line(Vector2(z1.x, z0.y), z1, Ui.RED, 3, 14)
	draw_dashed_line(z1, Vector2(z0.x, z1.y), Ui.RED, 3, 14)
	draw_dashed_line(Vector2(z0.x, z1.y), z0, Ui.RED, 3, 14)
	# noms des lieux : d'abord les grands, jamais l'un sur l'autre ; ceux qui ne tiennent pas apparaissent en zoomant
	var fl := Ui.font("label", 700)
	var used: Array[Rect2] = []
	var tags := []
	var spots := g.landmarks().filter(func(m: Dictionary) -> bool: return Rect2(Vector2.ZERO, size).grow(30).has_point(to_px(Vector2(m.pos.x, m.pos.z))))
	spots.sort_custom(func(m: Dictionary, n: Dictionary) -> bool: return not m.get("small", false) and n.get("small", false))
	for m: Dictionary in spots:
		used.append(Rect2(to_px(Vector2(m.pos.x, m.pos.z)) - Vector2(17, 17), Vector2(34, 34)))
	for i in spots.size():
		var m: Dictionary = spots[i]
		if zoom <= 0.55 and m.get("small", false):
			continue
		var c := to_px(Vector2(m.pos.x, m.pos.z))
		var w := fl.get_string_size(m.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
		for o: Vector2 in [Vector2(-w * 0.5, 36), Vector2(-w * 0.5, -24), Vector2(23, 6), Vector2(-w - 23, 6)]:
			var r := Rect2(c + o - Vector2(3, 17), Vector2(w + 6, 23))
			var free := true
			for j in used.size():
				if j != i and used[j].intersects(r):
					free = false
					break
			if free:
				used.append(r)
				tags.append([c + o, m.name])
				break
	# rues
	var f := Ui.font("label", 600)
	for n: Array in _names:
		if n[3] * zoom < 40.0 and zoom < 1.1:
			continue
		var fs := clampi(int(12.0 + zoom * 4.0), 13, 24)
		var w := f.get_string_size(n[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		if w > n[3] * zoom * 2.4 + 50.0:
			continue
		var c := to_px(n[1])
		var ext := Vector2(absf(cos(n[2])) * w + 14, absf(sin(n[2])) * w + 14)
		var r := Rect2(c - ext * 0.5, ext)
		if not Rect2(Vector2.ZERO, size).intersects(r):
			continue
		var hit := false
		for q in used:
			if q.intersects(r):
				hit = true
				break
		if hit:
			continue
		used.append(r)
		draw_set_transform(c, n[2])
		draw_string_outline(f, Vector2(-w * 0.5, fs * 0.36), n[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, Color("fffdf4"))
		draw_string(f, Vector2(-w * 0.5, fs * 0.36), n[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("5a4632"))
		draw_set_transform(Vector2.ZERO)
	# itinéraire
	var p := g.hud.path
	if p.size() > 1:
		var pts := PackedVector2Array()
		for q in p:
			var x := to_px(Vector2(q.x, q.z))
			if pts.is_empty() or pts[-1].distance_to(x) > 3.0:
				pts.append(x)
		if pts.size() > 1:
			draw_polyline(pts, Ui.DEEP, 9, true)
			draw_polyline(pts, Ui.SKY, 5, true)
	# lieux
	for i in range(spots.size() - 1, -1, -1):
		var m: Dictionary = spots[i]
		g.hud._badge(self, to_px(Vector2(m.pos.x, m.pos.z)), m.icon, m.color, 13 if m.get("small", false) else 16)
	for t: Array in tags:
		draw_string_outline(fl, t[0], t[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 7, Ui.CREAM)
		draw_string(fl, t[0], t[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Ui.DEEP)
	if g.hud.goal != Vector3.INF:
		var c := to_px(Vector2(g.hud.goal.x, g.hud.goal.z))
		draw_arc(c, 24 + sin(Time.get_ticks_msec() * 0.005) * 3, 0, TAU, 32, Ui.RED, 4, true)
		g.hud._badge(self, c, g.hud.goal_icon, Ui.RED, 16)
	if g.waypoint != Vector3.INF:
		g.hud._badge(self, to_px(Vector2(g.waypoint.x, g.waypoint.z)), "flag", Ui.BLUE, 15)
	# joueur
	var me := g.at()
	var c := to_px(Vector2(me.x, me.z))
	var h := g.heading()
	var d := Vector2(sin(h), cos(h))
	var s := Vector2(-d.y, d.x)
	draw_circle(c, 19, Color(Ui.DEEP, 0.35), true, -1, true)
	draw_colored_polygon(PackedVector2Array([c + d * 18, c - d * 11 + s * 13, c - d * 5, c - d * 11 - s * 13]), Ui.DEEP)
	draw_colored_polygon(PackedVector2Array([c + d * 13.5, c - d * 7.5 + s * 9, c - d * 3, c - d * 7.5 - s * 9]), Ui.YELLOW)
