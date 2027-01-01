class_name Game
extends Node3D
## Le jeu : un monde ouvert à visiter, sans histoire ni mission. À pied, en vol, en véhicule, en TER ou en BRT.

enum { MENU, PLAY, PANEL }
const START := Vector3(-149.6, 0, -667.6)          # parvis de la gare de Dakar
const START_YAW := 0.2
static var me: Game
var mode := MENU
var world: World
var hero: Hero
var rig: Rig
var controls: Controls
var state := State.new()
var hud: Hud
var touch: TouchPad
var menus: Menus
var sound: Sound
var ride: Ride                       # véhicule conduit
var rides := {}                      # nom -> Ride
var coach: Variant = null            # rame de TER ou bus BRT où l'on est monté
var playing := false
var waypoint := Vector3.INF
var way_name := ""
var bubbles: Array = []              # [Callable position, texte, temps]
var act := {}
var act2 := {}
var bot := false                     # essais automatiques : pas de fondu ni d'attente
var _fade: ColorRect
var _fade_label: Label
var _scan_t := 0.0
var _step := 0
var _rain: MeshInstance3D
var _sand: Image
var _fps := []
var _fps_t := 0.0
var _auto_up := 0
var _slow := 0
var _menu_t := 0.0
var _hit_cool := 0.0
var _greeted := {}
var _safe := Vector3.ZERO
var _busy := false
var _hold := Vector3.INF             # quartier en cours de chargement pendant un voyage
var _late := false                   # le sol n'est pas prêt devant le joueur : on attend
var _late_v := Vector3.ZERO
var _mouse_in := false
var _mouse_ask := false
var _mouse_t := 0.0
var _dry: Array[Transform3D] = []    # deux dernières positions du véhicule, les quatre roues au sol
var _dry_t := 0.0
var _tune_t := 0.0
var _edge_t := 0.0
var falls := 0                       # chutes hors du sol ou dans l'eau, suivies par les essais
var _horn: AudioStreamPlayer


func _ready() -> void:
	me = self
	process_priority = 10
	Prefs.read()
	Places.load_all()
	Ui.big = 1.16 if Prefs.big_text else 1.0
	Engine.max_fps = Prefs.fps
	get_tree().auto_accept_quit = false
	var cl := CanvasLayer.new()
	cl.layer = 9
	add_child(cl)
	_fade = ColorRect.new()
	_fade.color = Ui.DEEP
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.theme = Ui.build()
	cl.add_child(_fade)
	_fade_label = Ui.label("DAKAR LIFE", 78, Ui.YELLOW, "title")
	_fade_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fade_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_fade.add_child(_fade_label)
	await get_tree().process_frame
	await get_tree().process_frame
	_boot()
	menus.home()
	world.city.opened()
	await fade_in()


func _boot() -> void:
	sound = Sound.new(self)
	add_child(sound)
	Ui.click = func() -> void: sound.play("clic", -8.0)
	world = World.new()
	world.level = Prefs.quality if Prefs.quality >= 0 else Quality.guess()
	add_child(world)
	world.fleet.guests = func() -> Array: return rides.values()
	controls = Controls.new()
	controls.sensitivity = Prefs.sensitivity
	controls.invert = Prefs.invert
	add_child(controls)
	rig = Rig.new()
	rig.controls = controls
	rig.auto_follow = Prefs.follow
	add_child(rig)
	world.cam = rig.cam
	world.set_level(world.level)
	hero = Hero.new()
	hero.controls = controls
	hero.rig = rig
	hero.crowd = world.crowd
	hero.ground = func(p: Vector3) -> float: return maxf(world.region.h(p.x, p.z), 0.0)
	hero.edge = _inside
	add_child(hero)
	rig.hero = hero
	hero.set_active(false)
	hero.landed.connect(func(v: float) -> void:
		sound.play("atterrit", clampf(-16.0 + v, -14.0, -3.0))
		if v > 9.0:
			rig.shake = 0.7)
	hero.jumped.connect(func() -> void: sound.play("saut", -12.0))
	hud = Hud.new(self)
	add_child(hud)
	touch = TouchPad.new(self)
	add_child(touch)
	menus = Menus.new(self)
	add_child(menus)
	_sand = (load("res://assets/tex/sand.png") as Texture2D).get_image()
	_drops()
	world.traffic.horn.connect(func(p: Vector3, m: int) -> void: sound.at("klaxon_moto" if m >= 9 else ("klaxon_bus" if m in [6, 7, 8] else "klaxon"), p, -2.0, randf_range(0.92, 1.08)))
	world.traffic.bus_stopped.connect(func(p: Vector3) -> void: sound.at("bus_porte", p, -4.0))
	world.crowd.bumped.connect(func(d: Crowd.Ped) -> void:
		if mode == PLAY:
			world.crowd.say(d, Chatter.BUMP[randi() % Chatter.BUMP.size()], 1.8))
	hud.root.visible = false
	_menu_open()
	sound.music("menu")


func _drops() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	var r := RandomNumberGenerator.new()
	r.seed = 5
	for i in 1800:
		var s := Color(r.randf(), r.randf(), r.randf(), r.randf())
		for q: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(1, 1), Vector2(-1, 0), Vector2(1, 1), Vector2(-1, 1)]:
			st.set_custom(0, s)
			st.set_uv(Vector2(q.x * 0.5 + 0.5, q.y))
			st.add_vertex(Vector3(q.x, q.y, 0))
	_rain = MeshInstance3D.new()
	_rain.mesh = st.commit()
	_rain.custom_aabb = AABB(Vector3(-50000, -200, -50000), Vector3(100000, 9800, 100000))
	var rm := ShaderMaterial.new()
	rm.shader = load("res://shaders/rain.gdshader")
	_rain.material_override = rm
	_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rain.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_rain.visible = false
	add_child(_rain)


# ---------- où est le joueur ----------
func at() -> Vector3:
	if coach:
		return coach.seat().origin
	if ride:
		return ride.get_global_transform_interpolated().origin
	return hero.get_global_transform_interpolated().origin if playing else world.focus


func heading() -> float:
	if coach:
		return coach.yaw()
	return ride.global_rotation.y if ride else hero.heading


## Le bord des données : on glisse le long, et on le dit.
func _inside(p: Vector3) -> Vector3:
	var r := world.region
	var q := Vector3(clampf(p.x, r.west + 300.0, r.west + r.nx * 256.0 - 300.0), p.y, clampf(p.z, -(r.south + r.ny * 256.0) + 300.0, -r.south - 300.0))
	if q.distance_squared_to(p) > 0.01 and _edge_t <= 0.0:
		_edge_t = 8.0
		hud.tip("Tu es au bord de la carte.", "map", 4.0)
	return q


# ---------- fondus et voyages ----------
func fade_out(text := "", time := 0.35) -> void:
	_fade_label.text = text
	_fade_label.add_theme_font_size_override("font_size", 46 if text != "DAKAR LIFE" else 78)
	_fade.visible = true
	_fade.mouse_filter = Control.MOUSE_FILTER_STOP
	_fade.color.a = 1.0
	if bot:
		return
	while _fade.modulate.a < 1.0:
		_fade.modulate.a = minf(1.0, _fade.modulate.a + get_process_delta_time() / time)
		await get_tree().process_frame


func fade_in(time := 0.6) -> void:
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not bot:
		while _fade.modulate.a > 0.0:
			_fade.modulate.a = maxf(0.0, _fade.modulate.a - get_process_delta_time() / time)
			await get_tree().process_frame
	_fade.modulate.a = 0.0
	_fade.visible = false


## Charge le quartier autour d'un point, écran masqué.
func bring(p: Vector3, fill := true) -> void:
	var t := Time.get_ticks_msec()
	_hold = p
	world.focus = p
	hero.set_physics_process(false)               # le sol qu'il quitte va disparaître : il ne tombe pas pendant le voyage
	while true:
		var k := minf(world.city.settle(p, 40), world.region.settle(p, 40))
		var ms := Time.get_ticks_msec() - t
		if k >= 1.0 or ms > 40000 and not world.city.by_net():
			break
		if world.city.by_net() and ms > 1500:         # navigateur : tout dépend de la connexion
			_fade_label.add_theme_font_size_override("font_size", 46)
			_fade_label.text = "Le quartier arrive… %d %%" % int(k * 100.0) + ("\nVérifie ta connexion Internet." if ms > 30000 else "")
		await get_tree().process_frame
	world.lines.refresh(true)
	world.marks.refresh()
	for i in 3:
		await get_tree().physics_frame
	hero.set_physics_process(hero.active)
	if fill:
		world.arrive(p)


func _solid(p: Vector3) -> bool:
	return world.city.ready_at(p) and world.region.ready_at(p)


## Filet de sécurité : si le sol devant le joueur n'est pas encore chargé, le jeu attend au lieu de le laisser tomber.
func _ground(p: Vector3, v: Vector3) -> void:
	var late := false
	if _late:                                     # à l'arrêt forcé, on juge sur l'élan d'avant ; à pied, changer de direction libère
		v = _late_v
		var m := controls.move
		if ride == null and (Vector3(cos(rig.yaw), 0, -sin(rig.yaw)) * m.x + Vector3(-sin(rig.yaw), 0, -cos(rig.yaw)) * m.y).dot(v) < 0.1:
			v = Vector3.ZERO
	if not _busy and _hold == Vector3.INF and not hero.flying and coach == null:
		late = not (_solid(p) and _solid(p + v * 0.45) and _solid(p + v * 0.9))
	if late:
		hud.tip("Le quartier se charge…", "map", 0.5)
	if late == _late:
		return
	_late = late
	_late_v = v
	if ride:
		ride.suspend(late)
	elif hero.active:
		hero.speed = 0.0
		hero.velocity = Vector3.ZERO
		hero.person.speed = 0.0
		hero.set_physics_process(not late)


func release() -> void:
	_hold = Vector3.INF
	_dry.clear()


## Place le joueur quelque part, à pied. Avec lift, il arrive en vol à cette hauteur.
func drop_at(p: Vector3, yaw: float, lift := 0.0) -> void:
	_off_board()
	await bring(p)
	act = {}
	act2 = {}
	hud.prompt = {}
	hud.second = {}
	hero.set_active(true)
	if lift > 0.0:
		hero.teleport(Vector3(p.x, maxf(world.region.h(p.x, p.z), 0.0) + lift, p.z), yaw)
		hero.fly(true)
		hero.vel = Vector3.ZERO
		_safe = Vector3(p.x, 0, p.z)
	else:
		hero.fly(false)
		var q := world.stand(p)
		yaw = _free(q, yaw)
		hero.teleport(q, yaw)
		_safe = q
	release()
	rig.yaw = wrapf(yaw + PI, -PI, PI)
	rig.pitch = -0.42 if lift > 0.0 else -0.12
	rig.mode = Rig.FOOT
	rig.cut()


## Aller à un endroit de la carte : dans la rue la plus proche, face au lieu, ou au-dessus.
func travel(p: Vector3, nm := "", lift := 0.0) -> void:
	if _busy:
		return
	var view := Vector3.INF
	for d: Dictionary in Places.all:
		if d.n == nm and d.v.is_finite():
			view = d.v
	_busy = true
	menus.close_all()
	await fade_out(nm if nm != "" else "On y va…")
	if lift > 0.0:
		var o := (view - p).normalized() * maxf(lift * 1.5, view.distance_to(p)) if view.is_finite() else Vector3(0, 0, lift * 1.5)
		await drop_at(p + Vector3(o.x, 0, o.z), atan2(-o.x, -o.z), lift)
	elif not world.lines.platform(nm).is_empty():
		var q := world.lines.platform(nm)
		await drop_at(q[0], q[1])
		var turned := _free(q[0], q[1])
		hero.teleport(q[0], turned)
		rig.yaw = wrapf(turned + PI, -PI, PI)
		rig.cut()
	elif view.is_finite():                                         # un point de vue choisi, face au monument
		await drop_at(Vector3(view.x, world.region.h(view.x, view.z), view.z), atan2(p.x - view.x, p.z - view.z))
		rig.pitch = clampf(atan2(world.region.h(p.x, p.z) + 16.0 - at().y, view.distance_to(p)), -0.12, 0.32)      # lever les yeux vers ce qui domine
	else:
		var s := world.region.nearest_street(p, 700.0, false, true)
		if s.is_empty():
			s = world.region.nearest_street(p, 2500.0, false, true)      # le centre d'une commune côtière peut tomber en mer
		if s.is_empty():
			await drop_at(p, 0.0)
		else:
			var side := Vector3(-s.dir.z, 0, s.dir.x)
			if side.dot(p - s.pos) < 0.0:
				side = -side
			var q: Vector3 = s.pos + side * (s.w * 0.5 + (1.1 if s.cls < 9 else 0.0))
			await drop_at(Vector3(q.x, world.region.h(q.x, q.z), q.z), atan2(p.x - q.x, p.z - q.z) if s.d > 2.0 and s.d < 45.0 and Places.nearest(p, ["quartier", "commune"], 3.0).is_empty() else _down(q, s.dir))
	mode = PLAY
	_busy = false
	if nm != "":
		hud.announce(nm, where(at()) if where(at()) != nm else world.region.nearest_street(at(), 200.0, true).get("name", "Région de Dakar"), Ui.YELLOW, 3.5)
	save()
	await fade_in(0.5)


## L'orientation voulue, ou la plus proche qui ne colle pas le nez au mur.
func _free(q: Vector3, yaw: float) -> float:
	for k: float in [0.0, 0.6, -0.6, 1.2, -1.2, 1.9, -1.9, 2.6, -2.6, PI]:
		var a := q + Vector3(0, 1.2, 0)
		var r := PhysicsRayQueryParameters3D.create(a, a + Vector3(sin(yaw + k), 0, cos(yaw + k)) * 2.6, 1)
		if world.get_world_3d().direct_space_state.intersect_ray(r).is_empty():
			return yaw + k
	return yaw


## Regarder le long de la rue, du côté le plus dégagé.
func _down(q: Vector3, d: Vector3) -> float:
	var a := Vector3(q.x, world.region.h(q.x, q.z) + 1.7, q.z)
	var run := [0.0, 0.0]
	for i in 2:
		for k: float in [0.0, 0.12, -0.12]:
			var r := PhysicsRayQueryParameters3D.create(a, a + d.rotated(Vector3.UP, k) * (90.0 if i == 0 else -90.0), 1)
			var h := world.get_world_3d().direct_space_state.intersect_ray(r)
			run[i] += a.distance_to(h.position) if h else 90.0
	return atan2(d.x, d.z) if run[0] >= run[1] else atan2(-d.x, -d.z)


func where(p: Vector3) -> String:
	var q := Places.nearest(p, ["quartier", "commune"], 2600.0)
	return q.n if not q.is_empty() else "Région de Dakar"


# ---------- entrer et sortir ----------
func enter() -> void:
	if _busy:
		return
	_busy = true
	var s := State.read()
	var first := s == null
	state = s if s else State.new()
	await fade_out("Dakar" if first else "On reprend…")
	_wipe()
	var l := world.light
	l.hour = state.hour
	l.day = state.day
	l.cloud = state.weather[0]; l.cloud_target = l.cloud
	l.haze = state.weather[1]; l.haze_target = l.haze
	l.rain = state.weather[2]; l.rain_target = l.rain
	l.keep_weather(600.0)
	menus.close_all()
	hero.dress(state.outfit)
	if first:
		await drop_at(START, START_YAW)
	else:
		await drop_at(state.pos, state.yaw, maxf(state.pos.y - world.region.h(state.pos.x, state.pos.z), 3.0) if state.flying else 0.0)
	playing = true
	mode = PLAY
	for k: String in state.rides:
		if Ride.SPEC.has(k):
			var q: Dictionary = state.rides[k]
			park(k, Vector3(q.pos[0], q.pos[1], q.pos[2]), q.yaw)
	hud.root.visible = true
	_busy = false
	await fade_in(1.0)
	if first:
		hud.tip("Bienvenue à Dakar ! Touche la carte pour aller où tu veux. Le bouton vert te fait voler." if controls.touch else "Bienvenue à Dakar ! %s : voler. %s : carte et téléportation. %s : véhicules, heure, tenues." % [controls.key("fly"), controls.key("map"), controls.key("book")], "explore", 12.0)
	save()


func _wipe() -> void:
	playing = false
	_late = false
	_off_board()
	for k: String in rides:
		rides[k].queue_free()
	rides.clear()
	bubbles.clear()
	waypoint = Vector3.INF
	hud.toasts.clear()
	hud.banner = {}
	hero.frozen = false
	hero.goal = Vector3.INF
	controls.clear()


## Quitte véhicule, train ou bus, sans animation.
func _off_board() -> void:
	coach = null
	rig.seat = Callable()
	if ride:
		var r := ride
		ride = null
		var d := r.driver
		r.leave()
		if d:
			d.queue_free()
		r.freeze = true


func save() -> bool:
	if not playing or _hold != Vector3.INF:
		return false
	var s := state
	s.pos = at()
	if ride:
		var e: Variant = ride.exit_spot(world)
		if e != null:
			s.pos = e
	s.flying = hero.flying and ride == null and coach == null
	s.yaw = heading()
	s.hour = world.light.hour
	s.day = world.light.day
	s.weather = [world.light.cloud, world.light.haze, world.light.rain]
	s.rides = {}
	for k: String in rides:
		var t: Vector3 = rides[k].global_position
		s.rides[k] = {pos = [t.x, t.y, t.z], yaw = rides[k].global_rotation.y}
	return s.write()


func to_menu() -> void:
	if _busy:
		return
	save()
	_busy = true
	await fade_out("DAKAR LIFE")
	_wipe()
	hero.fly(false)
	hero.set_active(false)
	mode = MENU
	await bring(Vector3(-118, 0, -620), false)
	release()
	_menu_open()
	hud.root.visible = false
	touch.root.visible = false
	menus.close_all()
	menus.home()
	_busy = false
	await fade_in()


func quit() -> void:
	if playing:
		save()
	Prefs.write()
	get_tree().quit()


func _notification(what: int) -> void:
	if world == null or menus == null:
		if what == NOTIFICATION_WM_CLOSE_REQUEST:
			get_tree().quit()
		return
	match what:
		NOTIFICATION_WM_CLOSE_REQUEST: quit()
		NOTIFICATION_WM_GO_BACK_REQUEST: menus.back()
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			if playing and mode == PLAY and not bot and (OS.has_feature("mobile") or OS.has_feature("web")):
				save()
				menus.pause()


# ---------- voler ----------
func toggle_fly() -> void:
	if ride or coach or _busy or not hero.active or _late:
		return
	hero.fly(not hero.flying)
	if hero.flying:
		hud.toast("Mode vol : regarde où tu veux aller", "keyboard_double_arrow_up", Ui.YELLOW, 2.6)
		sound.play("saut", -8.0)
	_scan_t = 0.0


func next_gear() -> void:
	hero.gear = (hero.gear + 1) % Hero.FLY.size()
	hud.toast("Vitesse %d sur %d : %d km/h" % [hero.gear + 1, Hero.FLY.size(), int(Hero.FLY[hero.gear] * 3.6)], "speed", Ui.SKY, 2.0)


# ---------- véhicules ----------
func park(id: String, p: Vector3, yaw: float) -> Ride:
	var r: Ride = rides.get(id)
	if r == null:
		r = Ride.build(id, world.fleet, Fleet.paints[4] if id == "compacte" else (Fleet.paints[3] if id == "moto" else Color.WHITE))
		r.controls = controls
		r.shocked.connect(_crash.bind(r))
		add_child(r)
		rides[id] = r
	r.place(p, yaw)
	r.freeze = true
	return r


## Fait venir un véhicule dans la rue la plus proche, et y monte.
func summon(id: String) -> void:
	if _busy or coach:
		return
	menus.close_all()
	if ride:
		_off_board()
		hero.set_active(true)
	var p := at()
	var s := world.region.nearest_street(p, 260.0)
	if s.is_empty():
		hud.toast("Aucune rue près d'ici", "do_not_disturb_on", Ui.RED, 2.4)
		return
	_busy = true
	await fade_out("")
	hero.fly(false)
	await bring(s.pos)
	var f: Vector3 = s.dir if s.dir.dot(hero.facing()) >= 0.0 else -s.dir
	var q: Vector3 = s.pos + Vector3(-f.z, 0, f.x) * (minf(s.w * 0.25, 1.8) if s.w > 5.0 else 0.0)
	var y := world.high_ground(Vector3(q.x, world.region.h(q.x, q.z), q.z)).y
	if absf(y - world.region.h(q.x, q.z)) > 1.5:
		y = world.region.h(q.x, q.z)
	var r := park(id, Vector3(q.x, y + 0.4, q.z), atan2(f.x, f.z))
	release()
	_safe = Vector3(q.x, y, q.z)
	_busy = false
	hero.set_active(true)
	hero.teleport(Vector3(q.x, y, q.z), atan2(f.x, f.z))
	await board(r, true)
	await fade_in(0.4)


func board(r: Ride, at_once := false) -> void:
	if ride or _busy or mode != PLAY:
		return
	_busy = true
	hero.frozen = true
	if not bot and not at_once:
		var side := r.global_transform * Vector3(r.width * 0.5 + 0.42, 0, 0.1 if r.has_cabin else 0.0)
		var other := r.global_transform * Vector3(-r.width * 0.5 - 0.42, 0, 0.1)
		if hero.global_position.distance_to(other) + (0.6 if r.has_cabin else 0.0) < hero.global_position.distance_to(side):
			side = other
		hero.goal = side
		var t := 0.0
		while hero.goal != Vector3.INF and t < 1.6:
			t += get_physics_process_delta_time()
			await get_tree().physics_frame
		hero.goal = Vector3.INF
		var to := r.global_position - hero.global_position
		hero.heading = atan2(to.x, to.z)
		hero.person.gesture("interact")
		sound.play("portiere" if r.has_cabin else "clef", -6.0)
		await get_tree().create_timer(0.45).timeout
	hero.set_active(false)
	hero.frozen = false
	ride = r
	_dry.clear()
	r.freeze = false
	var p: Person = null
	if r.has_cabin:
		p = Person.make("hero_jean", Wardrobe.hero_look(state.outfit), 0)
		p.wear(load("res://assets/chars/%s.res" % Wardrobe.OUTFITS[state.outfit].body), Wardrobe.hero_look(state.outfit))
	r.board(p)
	rig.car = r
	rig.follow(Rig.CAR)
	rig.yaw = wrapf(r.global_rotation.y + PI, -PI, PI)
	sound.play("demarrage" if r.has_cabin else "demarrage_moto", -6.0)
	controls.clear()
	_scan_t = 0.0
	_busy = false


func leave() -> void:
	if ride == null or _busy:
		return
	if absf(ride.fwd_speed) > 2.2:
		hud.toast("Arrête-toi d'abord", "do_not_disturb_on", Ui.RED, 1.8)
		return
	var p: Variant = ride.exit_spot(world)
	if p == null:
		hud.toast("Pas de place pour descendre ici", "do_not_disturb_on", Ui.RED, 2.0)
		return
	var r := ride
	ride = null
	var d := r.driver
	r.leave()
	if d:
		d.queue_free()
	r.linear_velocity = Vector3.ZERO
	r.angular_velocity = Vector3.ZERO
	hero.set_active(true)
	var q: Vector3 = p
	hero.teleport(q, r.global_rotation.y)
	rig.follow(Rig.FOOT)
	sound.play("portiere" if r.has_cabin else "clef", -6.0)
	controls.clear()
	get_tree().create_timer(0.5).timeout.connect(func() -> void:
		if is_instance_valid(r) and ride != r:
			r.freeze = true)


func _crash(k: float, _other: Object, r: Ride) -> void:
	if r == ride:
		sound.play("choc", clampf(-14.0 + k * 3.0, -14.0, 0.0), randf_range(0.85, 1.1))
		rig.shake = clampf(k * 0.22, 0.2, 1.0)


# ---------- TER et BRT ----------
func ride_coach(c: Variant) -> void:
	hero.set_active(false)
	coach = c
	rig.seat = c.seat
	rig.follow(Rig.RIDER)
	rig.yaw = wrapf(c.yaw() + PI * 0.5, -PI, PI)
	rig.pitch = -0.05
	controls.clear()
	sound.play("bus_porte", -4.0)
	hud.announce(c.line_name(), "Prochain arrêt : " + c.next_name(), c.color(), 4.0)
	_scan_t = 0.0


func leave_coach() -> void:
	if not coach.open():
		hud.toast("On descend à l'arrêt : " + coach.next_name(), "do_not_disturb_on", Ui.YELLOW, 2.2)
		return
	var q: Transform3D = coach.door()
	coach = null
	rig.seat = Callable()
	hero.set_active(true)
	hero.teleport(q.origin, q.basis.get_euler().y)
	_safe = q.origin
	rig.follow(Rig.FOOT)
	sound.play("bus_porte", -4.0)
	controls.clear()


# ---------- boucle ----------
func _process(dt: float) -> void:
	if menus == null:
		return
	dt = minf(dt, 0.1)
	match mode:
		MENU: _menu_view(dt)
		_: _play(dt)
	rig.update(dt)
	if ride:
		ride.inside(rig.mode == Rig.CAR and rig.car_view == 2 and ride.has_cabin, world.level == 2)
	_air()
	world.draw()
	_quality(dt)
	_rain.visible = world.light.rain > 0.02
	if _rain.visible:
		(_rain.material_override as ShaderMaterial).set_shader_parameter("amount", world.light.rain)
		(_rain.material_override as ShaderMaterial).set_shader_parameter("eye", rig.cam.global_position)


## En altitude, l'air est plus clair et on voit plus loin.
func _air() -> void:
	var y := rig.cam.global_position.y
	var k := clampf((y - 60.0) / 1500.0, 0.0, 1.0)
	world.light.thin = lerpf(1.0, 0.30, sqrt(k))
	world.light.env.fog_density = world.light.fog * world.light.thin
	rig.cam.near = lerpf(0.12, 1.2, clampf((y - world.region.h(rig.cam.global_position.x, rig.cam.global_position.z) - 25.0) / 80.0, 0.0, 1.0)) if hero.flying else 0.12
	rig.cam.far = lerpf(world.far(), 46000.0, k)


func _menu_open() -> void:
	var l := world.light                       # une fois pour toutes : ensuite, l'heure et le temps sont ceux de la visite
	l.paused = true
	l.hour = 8.6
	l.rain = 0.0; l.rain_target = 0.0; l.cloud = 0.34; l.cloud_target = 0.34; l.haze = 0.25; l.haze_target = 0.25
	_menu_view(0.0)
	world.arrive(Vector3(-118, 0, -620))


## Fond du menu : le rond-point de la gare, au matin.
func _menu_view(dt: float) -> void:
	_menu_t += dt
	var a := sin(_menu_t * 0.055)
	var p := Vector3(-105.0 + a * 11.0, 6.9 + cos(_menu_t * 0.041) * 0.9, -585.5 - absf(a) * 1.5)
	if _hold == Vector3.INF:
		world.focus = Vector3(-118, 0, -620)
	var h := deg_to_rad(-50.0 - a * 5.0)
	rig.mode = Rig.FREE
	rig.cam.global_transform = Transform3D(Basis.looking_at(Vector3(sin(h), 0.035, -cos(h)), Vector3.UP), p)
	rig._fov = 56.0


func _play(dt: float) -> void:
	if not playing:
		return
	var p := at()
	_hit_cool -= dt
	_edge_t -= dt
	if _hold == Vector3.INF:
		world.focus = p
	var v := Vector3.ZERO
	if ride:
		v = ride.linear_velocity
		world.ahead(v * 2.2)
	elif coach:
		world.ahead(coach.velocity() * 3.0)
	else:
		v = hero.vel if hero.flying else hero.velocity
		world.ahead((v * 1.4).limit_length(500.0))
	world.light.paused = mode == PANEL
	_ground(p, v)
	_surround(p, v)
	if ride == null and hero.active and not hero.flying:
		state.metres += hero.walked
		if hero.is_on_floor() and hero.speed > 0.5:       # bruit des pas
			var n := int(hero.person.travelled * 2.0)
			if n != _step:
				_step = n
				sound.play("pas_sable" if sandy(hero.global_position) > 0.45 else "pas_dalle", lerpf(-22.0, -11.0, clampf(hero.speed / 6.0, 0.0, 1.0)), randf_range(0.92, 1.08))
		if hero.global_position.distance_squared_to(_safe) > 9.0 and hero.is_on_floor() and p.y > 0.3:
			_safe = hero.global_position
	hero.walked = 0.0
	_inputs()
	_scan_t -= dt
	if _scan_t <= 0.0:
		_scan_t = 0.12
		_scan(p)
	if waypoint != Vector3.INF and Vector2(waypoint.x - p.x, waypoint.z - p.z).length() < 14.0:
		waypoint = Vector3.INF
		hud.toast("Repère atteint", "flag", Ui.SKY)
	for i in range(bubbles.size() - 1, -1, -1):
		bubbles[i][2] -= dt
		if bubbles[i][2] <= 0.0:
			bubbles.remove_at(i)
	hud.root.visible = mode == PLAY and not hud.hidden
	hud.tick(dt)
	touch.tick(dt)
	sound.street(dt)
	sound.motor(ride if mode == PLAY else null, dt)
	_tune_t = fmod(_tune_t + dt, 240.0)               # la musique laisse de longs moments à la ville
	sound.music(("nuit" if world.light.night > 0.55 else "jour") if _tune_t < 150.0 else "")
	for k: String in rides:                      # un véhicule garé ne bouge pas, et ne tombe pas quand le sol n'est plus chargé
		var r: Ride = rides[k]
		r.rain = world.light.rain
		r.lights_on = world.light.night > 0.3 or world.light.rain > 0.6
		r.visible = r == ride or r.global_position.distance_to(p) < 260.0
	if ride and ride.on_ground == 4 and p.y > 0.6:
		_dry_t -= dt
		if _dry_t <= 0.0:
			_dry_t = 0.7
			_dry.append(ride.global_transform)
			if _dry.size() > 2:
				_dry.pop_front()
	if p.y < -0.9 and not _busy and _hold == Vector3.INF and not hero.flying and coach == null:
		_soaked()


## Dit à la circulation et à la foule où se trouve le joueur.
func _surround(p: Vector3, v: Vector3) -> void:
	var t := world.traffic
	t.obstacles.clear()
	t.others = world.lines.obstacles(p, 130.0)
	t.mine = []
	world.crowd.car = {}
	world.crowd.hero = Vector3.INF
	if coach or hero.flying and p.y > world.region.h(p.x, p.z) + 3.0:
		return
	if ride:
		_box(ride, v.length())
		var f := ride.global_basis.z
		f.y = 0.0
		world.crowd.car = {pos = p, dir = f.normalized(), v = ride.fwd_speed, half_l = ride.length * 0.5, half_w = ride.width * 0.5}
	else:
		t.obstacles.append([p, 0.4, 0.0])
		if hero.speed > 0.6:                    # il va traverser : les voitures le voient venir
			t.obstacles.append([p + hero.facing() * hero.speed * 0.7, 0.35, 0.0])
		world.crowd.hero = p
	for k: String in rides:
		if rides[k] != ride and rides[k].global_position.distance_to(p) < 160.0:
			_box(rides[k], 0.0)
	if ride:
		t.mine = _heading_for(ride)
	elif _hit_cool <= 0.0 and mode == PLAY:       # une voiture touche le piéton : elle l'écarte, sans le blesser
		for c in t.cars:
			if c.v < 1.4 or c.xf.origin.distance_squared_to(p) > 90.0:
				continue
			var q := c.xf.affine_inverse() * p
			var d: Dictionary = world.fleet.data.dims[Fleet.MODELS[c.model]]
			if absf(q.x) < d.W * 0.5 + 0.3 and q.z > d.L * 0.5 - 0.7 and q.z < d.L * 0.5 + 0.38 and q.y > -0.8 and q.y < 1.6:
				_hit_cool = 2.5
				rig.shake = 0.6
				sound.play("choc", -10.0)
				var side := c.xf.basis.x * signf(q.x if absf(q.x) > 0.01 else 1.0)
				hero.global_position += Vector3(side.x, 0, side.z) * 0.5
				break


## Un véhicule est vu comme trois disques alignés : il gêne là où il est, pas à deux mètres sur les côtés.
func _box(r: Ride, v: float) -> void:
	var w := r.width * 0.5
	var f := r.global_basis.z * maxf(r.length * 0.5 - w, 0.0)
	for k: float in [1.0, 0.0, -1.0]:
		world.traffic.obstacles.append([r.global_position + f * k, w, v])


## Mouvements de carrefour que le joueur occupe ou va prendre : les autres lui laissent le passage.
func _heading_for(r: Ride) -> Array:
	var o: Array = []
	var p := r.global_position
	var f := r.global_basis.z
	var net := world.roads
	for l in net.lanes_near(p, 16.0):
		var q := net._near(net.lane_pts, net.lane_acc, net.lane_first[l], net.lane_first[l + 1], p)
		var near_end := q.y < 1.8 and net.lane_len[l] - q.x < 5.0 + maxf(r.fwd_speed, 0.0) * 0.9 and net.dir(l, q.x).dot(f) > 0.6
		for t in net.nexts(l):
			if net.kind[t] != 1 or t in o:
				continue
			if near_end and r.fwd_speed > 1.0:
				o.append(t)
				continue
			var u := net._near(net.lane_pts, net.lane_acc, net.lane_first[t], net.lane_first[t + 1], p)
			if u.y < 1.7 and u.x > 0.5 and u.x < net.lane_len[t] - 0.5 and net.dir(t, u.x).dot(f) > 0.55:
				o.append(t)
	return o


func sandy(p: Vector3) -> float:
	var u := (Vector2(p.x, p.z) + Vector2(832, 832)) / 1536.0 * 512.0
	if u.x < 0.0 or u.y < 0.0 or u.x >= 512.0 or u.y >= 512.0:
		return 1.0
	return _sand.get_pixel(int(u.x), int(u.y)).r


func _inputs() -> void:
	var free := mode == PLAY and not _busy
	controls.enabled = free
	var grab := mode == PLAY and not controls.touch and not bot
	var want := Input.MOUSE_MODE_CAPTURED if grab else Input.MOUSE_MODE_VISIBLE
	controls.want_mouse = grab
	if controls.web:
		_web_mouse(grab)
	elif Input.mouse_mode != want and DisplayServer.get_name() != "headless":
		Input.mouse_mode = want
	if not free:
		for a: String in ["act", "ride", "jump", "fly", "fast", "cam"]:
			controls.took(a)
		return
	if hud.hidden and (controls.took("pause") or controls.took("book") or controls.took("map") or controls.took("tap")):      # interface masquée : on la remet d'abord
		hud.hidden = false
		return
	if controls.took("pause"):
		menus.pause()
		return
	if controls.took("map"):
		menus.atlas()
		return
	if controls.took("book"):
		menus.tools()
		return
	if controls.took("fly"):
		toggle_fly()
	if controls.took("fast") and hero.flying:
		next_gear()
	if hero.flying:
		controls.took("jump")
	if controls.took("cam"):
		rig.toggle()
	if controls.took("ride"):
		if coach:
			leave_coach()
		elif ride:
			leave()
		elif not act2.is_empty():
			(act2.fn as Callable).call()
	if controls.took("act") and not act.is_empty():
		(act.fn as Callable).call()
	if ride and controls.horn and not (_horn and _horn.playing):
		sound.play("klaxon_moto" if ride.model == "moto" else "klaxon", -3.0)
		_horn = sound._pool[(sound._next + 9) % 10]
		_shoo()


## Un navigateur ne prête la souris qu'après un clic, et la touche Échap la lui rend : on en profite pour ouvrir la pause.
func _web_mouse(grab: bool) -> void:
	var on := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if not grab:
		if on:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_mouse_in = false
		_mouse_ask = false
		return
	if _mouse_in and not on and mode == PLAY:
		_mouse_in = false
		menus.pause()
		return
	_mouse_in = on
	if not _mouse_ask:
		_mouse_ask = true
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if on or controls.look != Vector2.ZERO:
		_mouse_t = -1e9
	else:
		_mouse_t += get_process_delta_time()
		if _mouse_t > 9.0:
			_mouse_t = -1e9
			hud.tip("Clique dans l'image, puis bouge la souris pour regarder autour de toi.", "touch_app", 7.0)


## Le klaxon écarte les passants devant le véhicule.
func _shoo() -> void:
	var f := ride.global_basis.z
	for d in world.crowd.peds:
		var e := d.pos - ride.global_position
		if e.length() < 9.0 and e.normalized().dot(f) > 0.8 and d.mode == Crowd.WALK and d.on_cross >= 0:
			d.want = maxf(d.want, 1.9)


# ---------- ce qu'on peut faire ici ----------
func _scan(p: Vector3) -> void:
	act = {}
	act2 = {}
	hud.prompt = {}
	hud.second = {}
	if mode != PLAY or _busy:
		return
	if coach:
		act2 = {label = "Descendre", icon = "logout", key = controls.key("ride"), fn = leave_coach}
		hud.second = act2
		return
	if ride:
		act2 = {label = "Descendre", icon = "logout", key = controls.key("ride"), fn = leave}
		return
	if hero.flying:
		return
	var f := hero.facing()
	for k: String in rides:
		var r: Ride = rides[k]
		var q := r.global_transform.affine_inverse() * p
		if absf(q.x) < r.width * 0.5 + 1.4 and absf(q.z) < r.length * 0.5 + 1.0 and absf(q.y) < 1.5:
			act2 = {label = "Conduire" if k != "moto" else "Monter", icon = "directions_car" if k != "moto" else "two_wheeler", key = controls.key("ride"), fn = board.bind(r)}
	var list: Array = []
	var c: Variant = world.lines.near(p)
	if c:
		list.append({label = "Monter dans le " + c.kind, icon = "train" if c.kind == "TER" else "directions_bus", d = -5.0, fn = ride_coach.bind(c)})
	var d := world.crowd.facing(p, f)
	if d and not _greeted.has(d):
		list.append({label = "Saluer", icon = "waving_hand", d = d.pos.distance_to(p) + 0.6, fn = _greet.bind(d)})
	var b := _bench(p)
	if b:
		list.append({label = "S'asseoir", icon = "chair", d = 0.3 + 0.8 * b.pos.distance_to(p), fn = _sit.bind(b)})
	var best := 1e9
	for q: Dictionary in list:
		if q.d < best:
			best = q.d
			act = q
	if not act.is_empty():
		act.key = controls.key("act")
	hud.prompt = act
	hud.second = act2


func _bench(p: Vector3) -> Crowd.Place:
	for q in world.crowd.places:
		if q.kind == Crowd.BENCH and q.pos.distance_squared_to(p) < 2.2 and not q.live:
			return q
	return null


func _greet(d: Crowd.Ped) -> void:
	_greeted[d] = true
	if _greeted.size() > 300:
		_greeted.clear()
	hero.person.gesture("greet")
	var to := d.pos - hero.global_position
	hero.heading = atan2(to.x, to.z)
	world.crowd.answer(d, hero.global_position, Chatter.GREET[randi() % Chatter.GREET.size()], 3.0)
	sound.voice("passant%d" % (d.kind))
	_scan_t = 0.0


## S'asseoir : on regarde passer la ville, le temps file.
func _sit(b: Crowd.Place) -> void:
	_busy = true
	hero.frozen = true
	hero.goal = b.pos + b.basis * Vector3(0.42, 0, 0.55)
	var t := 0.0
	while hero.goal != Vector3.INF and t < 2.0:
		t += get_process_delta_time()
		await get_tree().process_frame
	hero.goal = Vector3.INF
	var yaw := b.basis.get_euler().y
	hero.heading = yaw
	hero.global_position = b.pos + b.basis * Vector3(0.42, 0, 0.32)
	hero.person.tweaks.plant = false
	hero.set_physics_process(false)
	hero.person.rotation.y = yaw
	hero.person.speed = 0.0
	hero.person.hold("sit")
	hud.tip("Bouge pour te relever.", "chair", 4.0)
	_busy = false
	while playing and controls.move.length() < 0.3 and not controls.took("act") and not controls.took("jump") and mode in [PLAY, PANEL] and hero.active and _hold == Vector3.INF:
		world.light.speed = 14.0 if mode == PLAY else 1.0
		_scan_t = 0.5
		await get_tree().process_frame
	world.light.speed = 1.0
	hero.person.hold("")
	hero.person.tweaks.plant = true
	hero.frozen = false
	if playing and hero.active and _hold == Vector3.INF:
		hero.set_physics_process(true)
		hero.teleport(b.pos + b.basis * Vector3(0.42, 0.05, 0.62), yaw)


## Tombé dans l'eau (ou, par sécurité, hors du sol) : on revient au dernier endroit sûr, au volant si on conduisait.
func _soaked() -> void:
	_busy = true
	falls += 1
	var r := ride
	var x := _dry[0] if r and not _dry.is_empty() else Transform3D(Basis(Vector3.UP, hero.heading), _safe)
	await fade_out("Plouf !", 0.25)
	if r and not _dry.is_empty():
		await bring(x.origin, false)
		r.linear_velocity = Vector3.ZERO
		r.angular_velocity = Vector3.ZERO
		r.global_transform = Transform3D(Basis(Vector3.UP, x.basis.get_euler().y), x.origin + Vector3.UP * 0.35)
		r.reset_physics_interpolation()
		release()
	else:
		if r:
			_off_board()
			park(rides.find_key(r), _safe + Vector3(3, 0.5, 0), 0.0)
		await drop_at(_safe, hero.heading)
	hud.tip("On ne nage pas encore, mais on peut survoler la mer : %s." % ("touche le bouton ⇈" if controls.touch else "touche " + controls.key("fly")), "water_drop", 5.0)
	_busy = false
	await fade_in()


# ---------- qualité automatique ----------
func _quality(dt: float) -> void:
	if Prefs.quality >= 0 or bot:
		return
	if _busy or _late:                               # un chargement n'est pas une panne : on ne juge que quatre secondes après
		_fps.clear()
		_fps_t = -4.0
		return
	_fps_t += dt
	if _fps_t < 0.0:
		return
	_fps.append(dt)
	if _fps_t < 6.0:
		return
	_fps.sort()
	var worst: float = _fps[int(_fps.size() * 0.85)]
	_fps.clear()
	_fps_t = 0.0
	if worst <= 1.0 / 25.0:
		_slow = 0
		if worst < 1.0 / 52.0 and world.level < Quality.guess() + 1 and world.level < 2 and _auto_up < 2:
			_auto_up += 1
			world.set_level(world.level + 1)
		return
	_slow += 1
	if _slow < 2:                                    # deux mesures lentes de suite avant de changer quoi que ce soit
		return
	_slow = 0
	if world.level > 0:
		world.set_level(world.level - 1)
		_auto_up = 99
	elif world.soft > 0.75:                          # déjà au plus léger : on calcule moins de points
		world.soft -= 0.15
