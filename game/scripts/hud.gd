class_name Hud
extends CanvasLayer
## Ce que voit le joueur en jeu : mini-carte, énergie, santé, argent, heure, objectif, bulles, action possible.

const R := 92.0                      # rayon de la mini-carte
var g: Game
var root: Control
var map_rect: ColorRect
var over: Control                    # repères de la mini-carte
var top: Control                     # jauges
var live: Control                    # bulles, repères dans le monde, messages
var toasts: Array = []               # [texte, icône, couleur, temps]
var banner := {}
var hint := {}
var prompt := {}                     # {label, icon, key}
var second := {}                     # deuxième action possible (véhicule)
var goal := Vector3.INF
var goal_icon := "star"
var goal_text := ""
var goal_title := ""
var _goal_rect := Rect2()
var _mark_rect := Rect2()
var goal_dist := -1.0
var gauge := {}                      # {label, icon, value, color}
var path := PackedVector3Array()
var blips: Array = []                # [position, icône, couleur]
var street := ""
var _slow := 0.0
var _goal_t := 9.0
var _shown_money := 0.0
var _flash := {}
var safe := Rect2(0, 0, 1280, 720)


func _init(game: Game) -> void:
	g = game
	layer = 1


func _ready() -> void:
	root = Control.new()
	root.theme = Ui.build()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	map_rect = ColorRect.new()
	map_rect.size = Vector2(R * 2, R * 2)
	map_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/minimap.gdshader")
	m.set_shader_parameter("map", load("res://assets/tex/minimap.png"))
	map_rect.material = m
	root.add_child(map_rect)
	over = _layer(_draw_over)
	top = _layer(_draw_top)
	live = _layer(_draw_live)


func _layer(fn: Callable) -> Control:
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(fn)
	root.add_child(c)
	return c


## Vrai si ce point de l'écran est sur la mini-carte.
func on_map(p: Vector2) -> bool:
	return map_rect.is_visible_in_tree() and p.distance_to(map_rect.position + map_rect.size * 0.5) < R


# ---------- messages ----------
func toast(text: String, ico := "info", color := Ui.CREAM, time := 3.4) -> void:
	for t: Array in toasts:
		if t[0] == text:
			t[3] = time
			return
	toasts.append([text, ico, color, time, 0.0])
	if toasts.size() > 5:
		toasts.pop_front()


func announce(title: String, sub: String, color := Ui.YELLOW, time := 4.5) -> void:
	banner = {title = title, sub = sub, color = color, t = 0.0, time = time}


func tip(text: String, ico := "touch_app", time := 7.0) -> void:
	hint = {text = text, icon = ico, t = time, age = 0.0}


func set_goal(title: String, text: String) -> void:
	if goal_text != text or goal_title != title:
		goal_title = title
		goal_text = text
		_goal_t = 0.0


func flash(what: String) -> void:
	_flash[what] = 1.0


# ---------- image ----------
func tick(dt: float) -> void:
	safe = Ui.safe(root)
	var o := safe.position + Vector2(16, 14)
	map_rect.position = o
	var me := g.at()
	var m: ShaderMaterial = map_rect.material
	m.set_shader_parameter("center", MapView.uv(me))
	m.set_shader_parameter("rot", -g.rig.yaw)
	m.set_shader_parameter("span", span() / 1536.0)
	m.set_shader_parameter("dim", g.world.light.night * 0.8)
	_goal_t += dt
	for i in range(toasts.size() - 1, -1, -1):
		toasts[i][3] -= dt
		toasts[i][4] += dt
		if toasts[i][3] <= 0.0:
			toasts.remove_at(i)
	if not banner.is_empty() and g.mode != Game.TALK:
		banner.t += dt
		if banner.t > banner.time:
			banner = {}
	if not hint.is_empty():
		hint.t -= dt
		hint.age += dt
		if hint.t <= 0.0:
			hint = {}
	for k: String in _flash.keys():
		_flash[k] -= dt * 1.4
		if _flash[k] <= 0.0:
			_flash.erase(k)
	_shown_money = lerpf(_shown_money, g.state.money, 1.0 - exp(-dt * 7.0))
	if absf(_shown_money - g.state.money) < 2.0:
		_shown_money = g.state.money
	_slow -= dt
	if _slow <= 0.0:
		_slow = 0.12
		street = g.world.roads.street(me)
		top.queue_redraw()
	over.queue_redraw()
	live.queue_redraw()


func span() -> float:
	return 150.0 if g.ride else 100.0


## Position sur la mini-carte (pixels depuis son centre) d'un point du monde.
func _mini(p: Vector3) -> Vector2:
	var me := g.at()
	var d := Vector2(p.x - me.x, p.z - me.z) * (R * 0.90 / span())
	return d.rotated(g.rig.yaw)


func _draw_over() -> void:
	var c := map_rect.position + Vector2(R, R)
	var lim := R * 0.88
	if path.size() > 1:
		var last := Vector2.INF
		for p in path:
			var q := _mini(p)
			if last != Vector2.INF:
				var a := last.limit_length(lim)
				var b := q.limit_length(lim)
				if (last.length() < lim or q.length() < lim) and a.distance_to(b) > 0.4:
					over.draw_line(c + a, c + b, Ui.DEEP, 7.0, true)
			last = q
		last = Vector2.INF
		for p in path:
			var q := _mini(p)
			if last != Vector2.INF and (last.length() < lim or q.length() < lim):
				over.draw_line(c + last.limit_length(lim), c + q.limit_length(lim), Ui.SKY, 4.0, true)
			last = q
	for b: Array in blips:
		var q := _mini(b[0])
		if q.length() < lim - 4.0:
			_badge(over, c + q, b[1], b[2], 11.0)
	if goal != Vector3.INF:
		var q := _mini(goal)
		_badge(over, c + q.limit_length(lim), goal_icon, Ui.RED, 13.0)
	# nord
	var n := Vector2(0, -R * 0.93).rotated(g.rig.yaw)
	over.draw_circle(c + n, 11, Ui.DEEP)
	_text(over, c + n + Vector2(0, 6), "N", 16, Ui.CREAM, "label", 700, HORIZONTAL_ALIGNMENT_CENTER, 0)
	# joueur
	var h := g.heading() - g.rig.yaw
	var f := Vector2(sin(h), cos(h))
	var s := Vector2(-f.y, f.x)
	over.draw_colored_polygon(PackedVector2Array([c + f * 15, c - f * 9 + s * 11, c - f * 4, c - f * 9 - s * 11]), Ui.DEEP)
	over.draw_colored_polygon(PackedVector2Array([c + f * 11.5, c - f * 6.4 + s * 7.6, c - f * 2.6, c - f * 6.4 - s * 7.6]), Ui.YELLOW)


func _badge(on: CanvasItem, p: Vector2, ico: String, color: Color, r: float) -> void:
	on.draw_circle(p, r + 2.0, Ui.CREAM, true, -1.0, true)
	on.draw_circle(p, r, color, true, -1.0, true)
	var f := Ui.font("icon")
	var s := int(r * 1.45)
	on.draw_string(f, p + Vector2(-s * 0.5, s * 0.5), Icons.ch(ico), HORIZONTAL_ALIGNMENT_LEFT, -1, s, Ui.CREAM if color.get_luminance() < 0.6 else Ui.INK)


func _text(on: CanvasItem, p: Vector2, s: String, size: int, color := Ui.CREAM, which := "label", weight := 600, align := HORIZONTAL_ALIGNMENT_LEFT, outline := 5, width := -1.0) -> float:
	var f := Ui.font(which, weight)
	var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var q := p
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		q.x -= w * 0.5
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		q.x -= w
	if outline:
		on.draw_string_outline(f, q, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline, Color(Ui.DEEP, 0.85 * color.a))
	on.draw_string(f, q, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
	return w


func _icon(on: CanvasItem, p: Vector2, ico: String, size: int, color := Ui.CREAM, outline := 5) -> void:
	var f := Ui.font("icon")
	if outline:
		on.draw_string_outline(f, p, Icons.ch(ico), HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline, Color(Ui.DEEP, 0.85 * color.a))
	on.draw_string(f, p, Icons.ch(ico), HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func _pill(on: CanvasItem, r: Rect2, color: Color, radius := 12, edge := Color.TRANSPARENT, border := 0) -> void:
	on.draw_style_box(_sb(color, radius, edge, border), r)

static var _boxes := {}

static func _sb(color: Color, radius: int, edge: Color, border: int) -> StyleBoxFlat:
	var k := "%s%d%s%d" % [color.to_html(), radius, edge.to_html(), border]
	if not _boxes.has(k):
		if _boxes.size() > 200:
			_boxes.clear()
		_boxes[k] = Ui.box(color, radius, border, edge, Vector4.ZERO)
	return _boxes[k]


func _bar(p: Vector2, w: float, v: float, color: Color, ico: String, hot: float) -> void:
	var c := color.lerp(Color.WHITE, clampf(hot, 0.0, 1.0) * 0.7)
	_icon(top, p + Vector2(0, 21), ico, 25, c)
	var r := Rect2(p + Vector2(32, 5), Vector2(w, 15))
	_pill(top, r.grow(3), Color(Ui.DEEP, 0.85), 9)
	_pill(top, r, Color(1, 1, 1, 0.16), 7)
	if v > 0.01:
		_pill(top, Rect2(r.position, Vector2(maxf(w * v, 14.0), r.size.y)), c, 7)
		top.draw_rect(Rect2(r.position + Vector2(6, 3), Vector2(maxf(w * v - 12.0, 1.0), 3)), Color(1, 1, 1, 0.28))


func _draw_top() -> void:
	var s := g.state
	var o := safe.position + Vector2(16 + R * 2 + 14, 16)
	_bar(o, 150, s.health, Ui.RED, "favorite", _flash.get("hurt", 0.0))
	var low := s.energy < 0.15 and fmod(Time.get_ticks_msec() * 0.001, 0.7) < 0.35
	_bar(o + Vector2(0, 28), 150, s.energy, Ui.RED if low else Ui.YELLOW, "bolt", _flash.get("body", 0.0))
	if g.hero.stamina < 0.99 and g.ride == null:
		var r := Rect2(o + Vector2(32, 55), Vector2(150 * g.hero.stamina, 5))
		top.draw_rect(Rect2(r.position - Vector2(1, 1), Vector2(152, 7)), Color(Ui.DEEP, 0.7))
		top.draw_rect(r, Ui.SKY)
	var y := 86.0
	_icon(top, o + Vector2(0, y), "payments", 26, Ui.GREEN.lightened(0.35))
	_text(top, o + Vector2(34, y - 1), Ui.francs(int(round(_shown_money))), 28, Ui.CREAM.lerp(Ui.YELLOW, _flash.get("money", 0.0)), "label", 700)
	var l := g.world.light
	var ico := "rainy" if l.rain > 0.25 else ("nightlight" if l.night > 0.5 else ("foggy" if l.haze > 0.75 else ("cloud" if l.cloud > 0.6 else "sunny")))
	_icon(top, o + Vector2(0, y + 32), ico, 26, Ui.YELLOW if ico == "sunny" else Ui.SKY)
	_text(top, o + Vector2(34, y + 31), l.clock() + "   Jour %d" % l.day, 22, Ui.CREAM, "label", 600)
	if street != "":
		# centré sous la carte ; un nom long part du bord de l'écran au lieu d'en sortir
		var long := Ui.font("label", 600).get_string_size(street, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x > (R + 10) * 2.0
		_text(top, safe.position + Vector2(6.0 if long else 16.0 + R, 14 + R * 2 + 22), street, 18, Ui.CREAM, "label", 600, HORIZONTAL_ALIGNMENT_LEFT if long else HORIZONTAL_ALIGNMENT_CENTER)
	if Prefs.show_fps:
		_text(top, safe.position + Vector2(20, safe.size.y - 12), "%d images/s · %s" % [Engine.get_frames_per_second(), Quality.NAMES[g.world.level]], 18, Ui.SKY)


func _draw_live() -> void:
	var cam := g.rig.cam
	var vp := live.size
	_bubbles(cam)
	_mark_rect = Rect2()
	_marker(cam, vp)
	_objective(vp)
	_prompts(vp)
	_messages(vp)


func _bubbles(cam: Camera3D) -> void:
	var list := []
	for b: Array in g.world.crowd.bubbles:
		var p: Vector3 = b[0].pos + Vector3(0, 1.98 * b[0].size - (0.45 if b[0].clip.begins_with("sit") else 0.0), 0)
		var d := cam.global_position.distance_to(p)
		if d < 15.0 and not cam.is_position_behind(p):
			list.append([d, p, b, Color(Ui.CREAM, 0.95)])
	for n: Array in g.bubbles:                    # personnages de l'histoire, passagers
		var p: Vector3 = n[0].call()
		if not cam.is_position_behind(p):
			list.append([0.5, p, n, Color(Ui.YELLOW, 0.96)])
	list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var f := Ui.font("text", 500)
	var fs := int(19 * Ui.big)
	# la plus proche se place d'abord ; les autres montent pour l'éviter, ou attendent qu'il y ait de la place
	var taken: Array[Rect2] = [_goal_rect, _mark_rect, Rect2(safe.position, Vector2(16 + R * 2 + 206, R * 2 + 46))]
	var out := []
	for q: Array in list.slice(0, 8):
		var b: Array = q[2]
		if b.size() < 4:
			b.append(0.0)                        # apparition progressive
		var c := cam.unproject_position(q[1])
		if q[0] > 1.0 and (c.x < safe.position.x or c.x > safe.end.x or c.y > safe.end.y - (230.0 if g.controls.touch else 90.0)):
			b[3] = 0.0                           # il parle hors du champ : sa bulle recouvrirait les commandes
			continue
		var sz := f.get_multiline_string_size(b[1], HORIZONTAL_ALIGNMENT_LEFT, 272, fs)
		var r := Rect2(c + Vector2(-sz.x * 0.5 - 13, -sz.y - 32), sz + Vector2(26, 16))
		r.position.x = clampf(r.position.x, safe.position.x + 6, maxf(safe.end.x - r.size.x - 6, 6))
		r.position.y = clampf(r.position.y, safe.position.y + 60, safe.end.y - 140)
		var free := false
		var up := 0.0
		while up < 110.0 and not free and r.position.y - up >= safe.position.y + 8:
			var t := Rect2(r.position - Vector2(0, up), r.size).grow(3)
			free = true
			for o: Rect2 in taken:
				if o.intersects(t):
					free = false
			up += 0.0 if free else 18.0
		if q[0] > 1.0 and (not free or out.size() >= 4):      # un personnage de l'histoire parle toujours
			b[3] = 0.0
			continue
		if free:
			r.position.y -= up
		taken.append(r)
		b[3] = move_toward(b[3], 1.0, get_process_delta_time() * 7.0)
		var a: float = minf(b[2] * 3.0, 1.0) * clampf((15.0 - q[0]) * 0.4, 0.0, 1.0) * b[3]
		var col: Color = q[3]
		col.a *= a
		if a < 0.02:
			continue
		var tip := clampf(c.x, r.position.x + 18, r.end.x - 18)
		live.draw_colored_polygon(PackedVector2Array([Vector2(tip - 9, r.end.y - 0.5), Vector2(tip + 9, r.end.y - 0.5), Vector2(tip, clampf(c.y - 5.0, r.end.y + 11.0, r.end.y + 80.0))]), col)
		out.append([r, col, b[1], a])
	for o: Array in out:                         # les bulles passent par-dessus les pointes de leurs voisines
		_pill(live, o[0], o[1], 13)
		live.draw_multiline_string(f, (o[0] as Rect2).position + Vector2(13, 7 + f.get_ascent(fs)), o[2], HORIZONTAL_ALIGNMENT_LEFT, 272, fs, -1, Color(Ui.INK, o[3]))


func _marker(cam: Camera3D, vp: Vector2) -> void:
	if goal == Vector3.INF or g.mode != Game.PLAY:
		return
	var p := goal
	var d := g.at().distance_to(p)
	if d < 4.0:
		return
	var c := cam.unproject_position(p)
	var inside := safe.grow(-70)
	if cam.is_position_behind(p):
		var v := cam.global_transform.basis.inverse() * (p - cam.global_position)
		c = vp * 0.5 + Vector2(v.x, -v.y).normalized() * 2000.0
	var on := inside.has_point(c)
	if not on:
		var m := inside.get_center()
		var e := c - m
		var k := minf(inside.size.x * 0.5 / maxf(absf(e.x), 0.001), inside.size.y * 0.5 / maxf(absf(e.y), 0.001))
		c = m + e * minf(k, 1.0)
		if c.y < 220.0 and c.x < 420.0:             # ne recouvre pas la mini-carte
			c = Vector2(420.0, c.y) if c.x > 210 else Vector2(c.x, 240.0)
	var bob := sin(Time.get_ticks_msec() * 0.004) * 3.0 if on else 0.0
	c.y += bob
	_mark_rect = Rect2(c + Vector2(-34, -46), Vector2(68, 74))
	live.draw_colored_polygon(PackedVector2Array([c + Vector2(-9, 12), c + Vector2(9, 12), c + Vector2(0, 26)]), Ui.CREAM)
	_badge(live, c, goal_icon, Ui.RED, 16)
	_text(live, c + Vector2(0, -24), _far(d), 19, Ui.CREAM, "label", 700, HORIZONTAL_ALIGNMENT_CENTER)


static func _far(d: float) -> String:
	return "%d m" % int(round(d / 5.0) * 5) if d < 950.0 else ("%.1f km" % (d / 1000.0)).replace(".", ",")


func _objective(vp: Vector2) -> void:
	_goal_rect = Rect2()
	if goal_text == "" or g.mode == Game.TALK:
		return
	var f := Ui.font("text", 500)
	var fs := int(22 * Ui.big)
	var dist := "" if goal_dist < 0.0 else _far(goal_dist)
	var room := vp.x - 2.0 * maxf(safe.position.x + 16 + R * 2 + 210, 420.0)
	var w := minf(f.get_string_size(goal_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x, room)
	var sz := f.get_multiline_string_size(goal_text, HORIZONTAL_ALIGNMENT_LEFT, w + 4, fs)
	var pop := clampf(_goal_t * 3.0, 0.0, 1.0)
	var glow := clampf(1.6 - _goal_t * 0.5, 0.0, 1.0)
	var r := Rect2(vp.x * 0.5 - sz.x * 0.5 - 18, safe.position.y + 12 - 60 * (1.0 - ease(pop, 0.3)), sz.x + 36, sz.y + 40)
	_goal_rect = r
	_pill(live, r, Color(Ui.NIGHT, 0.80), 14, Color(Ui.YELLOW, glow), 3 if glow > 0.02 else 0)
	var tw := _text(live, r.position + Vector2(18, 23), goal_title.to_upper(), 16, Ui.YELLOW, "label", 700, HORIZONTAL_ALIGNMENT_LEFT, 0)
	if dist != "" and tw + 60 < sz.x + 10:
		_text(live, Vector2(r.end.x - 18, r.position.y + 23), dist, 17, Ui.SKY, "label", 700, HORIZONTAL_ALIGNMENT_RIGHT, 0)
	live.draw_multiline_string(f, r.position + Vector2(18, 28 + f.get_ascent(fs)), goal_text, HORIZONTAL_ALIGNMENT_LEFT, w + 4, fs, -1, Ui.CREAM)
	if not gauge.is_empty():
		var q := Rect2(vp.x * 0.5 - 120, r.end.y + 12, 240, 16)
		_pill(live, q.grow(4), Color(Ui.DEEP, 0.85), 10)
		_pill(live, Rect2(q.position, Vector2(maxf(q.size.x * gauge.value, 10.0), 16)), gauge.color, 7)
		_icon(live, q.position + Vector2(-34, 20), gauge.icon, 26, gauge.color)
		_text(live, Vector2(q.end.x + 12, q.position.y + 15), gauge.label, 18, Ui.CREAM, "label", 600)


func _prompts(vp: Vector2) -> void:
	if g.mode != Game.PLAY:
		return
	if g.ride:
		var k := "%d" % int(absf(g.ride.fwd_speed) * 3.6)
		var p := Vector2(safe.end.x - 40, safe.end.y - 30) if not g.controls.touch else Vector2(vp.x * 0.5 + 60, safe.end.y - 26)
		_text(live, p, "km/h", 18, Ui.CREAM, "label", 600, HORIZONTAL_ALIGNMENT_RIGHT)
		_text(live, p + Vector2(-46, 0), k, 52, Ui.CREAM, "title", 500, HORIZONTAL_ALIGNMENT_RIGHT, 8)
		_text(live, p + Vector2(0, -28), "R" if g.ride.gear == 0 else ("%d" % g.ride.gear), 24, Ui.YELLOW, "label", 700, HORIZONTAL_ALIGNMENT_RIGHT)
	if g.controls.touch:
		return
	var list := []
	for q: Dictionary in [prompt, second]:
		if not q.is_empty():
			list.append(q)
	var x := 0.0
	var ws := []
	for q: Dictionary in list:
		var w := Ui.font("label", 600).get_string_size(q.label, HORIZONTAL_ALIGNMENT_LEFT, -1, 25).x + 78 + maxf(0.0, (q.key as String).length() - 1) * 11
		ws.append(w)
		x += w + 14
	x = vp.x * 0.5 - (x - 14) * 0.5
	for i in list.size():
		var q: Dictionary = list[i]
		var r := Rect2(x, safe.end.y - 76, ws[i], 50)
		_pill(live, r, Color(Ui.NIGHT, 0.88), 25, Ui.YELLOW, 3)
		var kw := 34 + maxf(0.0, (q.key as String).length() - 1) * 11
		_pill(live, Rect2(r.position + Vector2(8, 8), Vector2(kw, 34)), Ui.YELLOW, 9)
		_text(live, r.position + Vector2(8 + kw * 0.5, 33), q.key, 22, Ui.INK, "label", 700, HORIZONTAL_ALIGNMENT_CENTER, 0)
		_text(live, r.position + Vector2(kw + 20, 34), q.label, 25, Ui.CREAM, "label", 600, HORIZONTAL_ALIGNMENT_LEFT, 0)
		x += ws[i] + 14


func _messages(vp: Vector2) -> void:
	var y := safe.position.y + (96.0 if g.controls.touch else 22.0)
	for i in range(toasts.size() - 1, -1, -1):
		var t: Array = toasts[i]
		var a := minf(clampf(t[3] * 2.5, 0.0, 1.0), clampf(t[4] * 6.0, 0.0, 1.0))
		var w := Ui.font("label", 600).get_string_size(t[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
		if safe.end.x - w - 82 < _goal_rect.end.x and y < _goal_rect.end.y + 8:      # trop long pour tenir à côté de l'objectif : dessous
			y = _goal_rect.end.y + 8
		var r := Rect2(safe.end.x - w - 74 + (1.0 - a) * 40, y, w + 58, 42)
		_pill(live, r, Color(Ui.NIGHT, 0.86 * a), 21)
		_icon(live, r.position + Vector2(12, 32), t[1], 24, Color(t[2], a), 0)
		_text(live, r.position + Vector2(44, 28), t[0], 22, Color(Ui.CREAM, a), "label", 600, HORIZONTAL_ALIGNMENT_LEFT, 0)
		y += 48
	if not hint.is_empty() and g.mode == Game.PLAY:
		var f := Ui.font("text", 500)
		var fs := int(22 * Ui.big)
		var sz := f.get_multiline_string_size(hint.text, HORIZONTAL_ALIGNMENT_LEFT, 524, fs)
		var a := minf(clampf(hint.t * 2.0, 0.0, 1.0), clampf(hint.age * 4.0, 0.0, 1.0))
		var r := Rect2(vp.x * 0.5 - sz.x * 0.5 - 40, safe.end.y - 170 - sz.y, sz.x + 80, sz.y + 28)
		_pill(live, r, Color(Ui.BLUE, 0.92 * a), 16)
		_icon(live, r.position + Vector2(14, 22 + sz.y * 0.5), hint.icon, 32, Color(Ui.YELLOW, a), 0)
		live.draw_multiline_string(f, r.position + Vector2(58, 14 + f.get_ascent(fs)), hint.text, HORIZONTAL_ALIGNMENT_LEFT, 524, fs, -1, Color(Ui.CREAM, a))
	if not banner.is_empty() and g.mode != Game.TALK:
		var a := minf(clampf((banner.time - banner.t) * 2.0, 0.0, 1.0), clampf(banner.t * 3.0, 0.0, 1.0))
		var w := maxf(Ui.font("title").get_string_size(banner.title, HORIZONTAL_ALIGNMENT_LEFT, -1, 56).x, Ui.font("label", 600).get_string_size(banner.sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x) + 120
		var h := 128.0
		var r := Rect2(vp.x * 0.5 - w * 0.5, vp.y * 0.32 - h * 0.5, w, h * ease(a, 0.4))
		live.draw_rect(r, Color(Ui.NIGHT, 0.9 * a))
		var n := int(w / 26.0)
		for i in n:
			var c: Color = [Ui.YELLOW, Ui.RED, Ui.CREAM, Ui.SKY][i % 4]
			c.a = a
			var px := r.position.x + (i + 0.0) * w / n
			var u := w / n
			live.draw_colored_polygon(PackedVector2Array([Vector2(px, r.position.y), Vector2(px + u, r.position.y), Vector2(px + u * 0.5, r.position.y - 16)]), c)
			live.draw_colored_polygon(PackedVector2Array([Vector2(px, r.end.y), Vector2(px + u, r.end.y), Vector2(px + u * 0.5, r.end.y + 16)]), c)
		if a > 0.6:
			var b := (a - 0.6) / 0.4
			_text(live, Vector2(vp.x * 0.5, r.position.y + 66), banner.title, 56, Color(banner.color, b), "title", 500, HORIZONTAL_ALIGNMENT_CENTER, 8)
			_text(live, Vector2(vp.x * 0.5, r.position.y + 104), banner.sub, 26, Color(Ui.CREAM, b), "label", 600, HORIZONTAL_ALIGNMENT_CENTER, 0)
