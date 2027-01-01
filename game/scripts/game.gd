class_name Game
extends Node3D
## Le jeu : démarrage, joueur, véhicules, interactions, temps, sauvegarde. Les autres systèmes s'accrochent ici.

enum { MENU, PLAY, TALK, PANEL, PHOTO, FADE }
const START := Vector3(-149.6, 0, -667.6)          # parvis de la gare, dos à la façade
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
var talk: Talk
var menus: Menus
var sound: Sound
var story: Story
var jobs: Jobs
var cast: Cast
var rooms: Rooms
var limits: Limits
var route: Route
var ride: Ride                       # véhicule conduit
var rides := {}                      # nom -> Ride
var room := ""                       # intérieur occupé
var playing := false                 # une partie est chargée
var waypoint := Vector3.INF
var bubbles: Array = []              # [Callable position, texte, temps]
var act := {}
var act2 := {}
var comfort := 1.0
var bot := false                     # contrôles automatiques : pas de fondu ni d'attente
var _fade: ColorRect
var _fade_label: Label
var _scan_t := 0.0
var _route_t := 0.0
var _route_to := Vector3.INF
var _step := 0
var _ring: MeshInstance3D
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
var falls := 0                       # chutes hors du sol ou dans l'eau, suivies par les essais
var _horn: AudioStreamPlayer
signal arrived_at(id: String)


func _ready() -> void:
	me = self
	process_priority = 10
	Prefs.read()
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
	add_child(hero)
	rig.hero = hero
	hero.set_active(false)
	hero.landed.connect(_landed)
	hero.jumped.connect(func() -> void: sound.play("saut", -12.0))
	route = Route.new(world.roads)
	route.clear = _in_sight
	limits = Limits.new(self)
	add_child(limits)
	cast = Cast.new(self)
	add_child(cast)
	rooms = Rooms.new(self)
	add_child(rooms)
	hud = Hud.new(self)
	add_child(hud)
	touch = TouchPad.new(self)
	add_child(touch)
	talk = Talk.new(self)
	add_child(talk)
	jobs = Jobs.new(self)
	add_child(jobs)
	story = Story.new(self)
	add_child(story)
	menus = Menus.new(self)
	add_child(menus)
	_sand = (load("res://assets/tex/sand.png") as Texture2D).get_image()
	_props()
	world.traffic.horn.connect(func(p: Vector3, m: int) -> void: sound.at("klaxon_moto" if m >= 9 else ("klaxon_bus" if m in [6, 7, 8] else "klaxon"), p, -2.0, randf_range(0.92, 1.08)))
	world.traffic.bus_stopped.connect(func(p: Vector3) -> void: sound.at("bus_porte", p, -4.0))
	world.crowd.bumped.connect(func(d: Crowd.Ped) -> void:
		if mode == PLAY:
			world.crowd.say(d, Chatter.BUMP[randi() % Chatter.BUMP.size()], 1.8))
	world.crowd.startled.connect(func(_d: Crowd.Ped) -> void:
		if mode == PLAY and ride:
			state.renown(-0.4)
			jobs.jolt(0.04))
	world.light.new_day.connect(func(n: int) -> void: story.dawn(n))
	hud.root.visible = false
	_menu_open()
	sound.music("menu")


func _props() -> void:
	_ring = MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 1.0
	c.bottom_radius = 1.0
	c.height = 1.7
	c.radial_segments = 28
	c.rings = 1
	c.cap_top = false
	c.cap_bottom = false
	_ring.mesh = c
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/ring.gdshader")
	_ring.material_override = m
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_ring.visible = false
	add_child(_ring)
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
	_rain.custom_aabb = AABB(Vector3(-3000, -200, -3000), Vector3(6000, 800, 6000))
	var rm := ShaderMaterial.new()
	rm.shader = load("res://shaders/rain.gdshader")
	_rain.material_override = rm
	_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rain.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_rain.visible = false
	add_child(_rain)


# ---------- où est le joueur ----------
func at() -> Vector3:
	if ride:
		return ride.get_global_transform_interpolated().origin
	return hero.get_global_transform_interpolated().origin if playing else world.focus


func heading() -> float:
	if ride:
		return ride.global_rotation.y
	return hero.heading


# ---------- fondus et voyages ----------
func fade_out(text := "", time := 0.35) -> void:
	_fade_label.text = text
	_fade_label.add_theme_font_size_override("font_size", 46 if text != "DAKAR LIFE" else 78)
	_fade.visible = true
	_fade.mouse_filter = Control.MOUSE_FILTER_STOP
	if bot:
		_fade.color.a = 1.0
		return
	while _fade.color.a < 1.0 or _fade.modulate.a < 1.0:
		var k := get_process_delta_time() / time
		_fade.color.a = 1.0
		_fade.modulate.a = minf(1.0, _fade.modulate.a + k)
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
		var k := world.city.settle(p, 60)
		var ms := Time.get_ticks_msec() - t
		if k >= 1.0 or ms > 40000 and not world.city.by_net():
			break
		if world.city.by_net() and ms > 1500:         # navigateur : tout dépend de la connexion
			_fade_label.add_theme_font_size_override("font_size", 46)
			_fade_label.text = "Le quartier arrive… %d %%" % int(k * 100.0) + ("\nVérifie ta connexion Internet." if ms > 30000 else "")
		await get_tree().process_frame
	for i in 3:
		await get_tree().physics_frame
	hero.set_physics_process(hero.active)
	if fill:
		world.arrive(p)


## Filet de sécurité : si le sol devant le joueur n'est pas encore chargé (réseau ou stockage lent), le jeu attend au lieu de le laisser tomber.
func _ground(p: Vector3, v: Vector3) -> void:
	var late := false
	if _late:                                     # à l'arrêt forcé, on juge sur l'élan d'avant ; à pied, changer de direction libère
		v = _late_v
		var m := controls.move
		if ride == null and (Vector3(cos(rig.yaw), 0, -sin(rig.yaw)) * m.x + Vector3(-sin(rig.yaw), 0, -cos(rig.yaw)) * m.y).dot(v) < 0.1:
			v = Vector3.ZERO
	if room == "" and not _busy and _hold == Vector3.INF:
		late = not (world.city.ready_at(p) and world.city.ready_at(p + v * 0.45) and world.city.ready_at(p + v * 0.9))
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


## Le voyage est fini : la ville se charge de nouveau autour du joueur.
func release() -> void:
	_hold = Vector3.INF
	_dry.clear()


## Place le joueur quelque part, à pied.
func drop_at(p: Vector3, yaw: float) -> void:
	await bring(p)
	act = {}                                      # ce qu'on pouvait faire là-bas ne vaut plus ici
	act2 = {}
	hud.prompt = {}
	hud.second = {}
	var q := world.stand(p)
	hero.set_active(true)
	hero.teleport(q, yaw)
	release()
	_safe = q
	rig.yaw = wrapf(yaw + PI, -PI, PI)
	rig.pitch = -0.12
	rig.mode = Rig.FOOT
	rig.cut()


# ---------- parties ----------
func new_game(first: String) -> void:
	if _busy:
		return
	_busy = true
	await fade_out("Dakar, un matin…")
	_wipe()
	state = State.new()
	state.name = first if first.strip_edges() != "" else "Modou"
	_bind()
	world.light.hour = 7.55
	world.light.day = 1
	world.light.rain = 0.0; world.light.rain_target = 0.0; world.light.cloud = 0.3; world.light.cloud_target = 0.3; world.light.haze = 0.3; world.light.haze_target = 0.3
	world.light.keep_weather(420.0)                  # le premier matin est beau : le temps tourne plus tard
	menus.close_all()
	hero.dress("jean")
	await drop_at(START, START_YAW)
	playing = true
	mode = PLAY
	hud._shown_money = state.money
	story.begin()
	hud.root.visible = true
	_busy = false
	await fade_in(1.2)
	save(true)


func resume() -> bool:
	if _busy:
		return false
	var s := State.read()
	if s == null:
		return false
	_busy = true
	await fade_out("On reprend…")
	_wipe()
	state = s
	_bind()
	var l := world.light
	l.hour = s.hour
	l.day = s.day
	l.cloud = s.weather[0]; l.cloud_target = l.cloud
	l.haze = s.weather[1]; l.haze_target = l.haze
	l.rain = s.weather[2]; l.rain_target = l.rain
	l.keep_weather(150.0)
	menus.close_all()
	hero.dress(s.outfit)
	await drop_at(s.pos, s.yaw)
	playing = true
	mode = PLAY
	hud._shown_money = state.money
	story.restore()
	for k: String in s.rides:
		var q: Dictionary = s.rides[k]
		park(k, Vector3(q.pos[0], q.pos[1], q.pos[2]), q.yaw)
	if s.room != "":
		rooms.enter(s.room, true)
	hud.root.visible = true
	_busy = false
	await fade_in(0.9)
	return true


func _bind() -> void:
	state.changed.connect(_changed)
	state.levelled.connect(func(k: String, l: int) -> void:
		hud.toast("%s : niveau %d" % [State.SKILLS[k], l], "trending_up", Ui.YELLOW, 4.0)
		sound.play("niveau", -6.0))
	state.ranked.connect(func(r: int) -> void:
		hud.announce(State.RANKS[r], "Ta réputation au Plateau a changé", Ui.YELLOW, 4.0)
		sound.play("niveau", -4.0))


func _changed(what: String, d: float) -> void:
	if not playing:
		return
	if what == "money":
		hud.flash("money")
		hud.toast(("+" if d > 0 else "") + Ui.francs(int(d)), "payments", Ui.GREEN.lightened(0.4) if d > 0 else Ui.RED.lightened(0.25), 2.6)
		sound.play("pieces" if d > 0 else "paie", -8.0)
	elif what == "body":
		hud.flash("body")
	elif what == "hurt":
		hud.flash("hurt")
	elif what.begins_with("trust:") and absf(d) >= 1.0:
		hud.toast("%s %s%d" % [Cast.NAMES[what.substr(6)], "+" if d > 0 else "−", absi(int(d))], "favorite", Ui.RED.lightened(0.25) if d > 0 else Ui.MUTED, 3.0)


func _wipe() -> void:
	playing = false
	_late = false
	if room != "":
		rooms.leave(true)
	ride = null
	for k: String in rides:
		rides[k].queue_free()
	rides.clear()
	cast.clear()
	jobs.reset()
	story.reset()
	bubbles.clear()
	waypoint = Vector3.INF
	_route_to = Vector3.INF
	hud.path = PackedVector3Array()
	hud.toasts.clear()
	hud.banner = {}
	hud.gauge = {}
	talk.shut()
	hero.frozen = false
	hero.goal = Vector3.INF
	controls.clear()


func save(silent := false) -> bool:
	if not playing or _busy or mode == TALK:
		return false
	var s := state
	var p := at() if room == "" else rooms.outside()
	if ride:
		var e: Variant = ride.exit_spot(world)
		if e != null:
			p = e
	s.pos = p
	s.yaw = heading()
	s.room = room
	s.hour = world.light.hour
	s.day = world.light.day
	s.weather = [world.light.cloud, world.light.haze, world.light.rain]
	s.rides = {}
	for k: String in rides:
		var t: Vector3 = rides[k].global_position
		s.rides[k] = {pos = [t.x, t.y, t.z], yaw = rides[k].global_rotation.y}
	var ok := s.write()
	if not silent:
		hud.toast("Partie sauvegardée" if ok else "La sauvegarde a échoué", "save" if ok else "info", Ui.SKY if ok else Ui.RED, 2.4)
	return ok


func to_menu() -> void:
	if _busy:
		return
	save(true)
	_busy = true
	await fade_out("DAKAR LIFE")
	_wipe()
	hero.set_active(false)
	mode = MENU
	_menu_open()
	hud.root.visible = false
	touch.root.visible = false
	menus.close_all()
	menus.home()
	_busy = false
	await fade_in()


func quit() -> void:
	if playing:
		save(true)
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
				save(true)
				menus.pause()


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


func board(r: Ride) -> void:
	if ride or _busy or mode != PLAY:
		return
	_busy = true
	hero.frozen = true
	var side := r.global_transform * Vector3(r.width * 0.5 + 0.42, 0, 0.1 if r.has_cabin else 0.0)
	if not bot:
		var other := r.global_transform * Vector3(-r.width * 0.5 - 0.42, 0, 0.1)
		if hero.global_position.distance_to(other) + 0.6 < hero.global_position.distance_to(side) or not r.has_cabin:
			side = other if hero.global_position.distance_to(other) < hero.global_position.distance_to(side) else side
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
	story.boarded(r)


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
	if not jobs.may_leave():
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
	story.left(r)


func _crash(k: float, other: Object, r: Ride) -> void:
	if r != ride:
		return
	sound.play("choc", clampf(-14.0 + k * 3.0, -14.0, 0.0), randf_range(0.85, 1.1))
	rig.shake = clampf(k * 0.22, 0.2, 1.0)
	jobs.jolt(clampf(k * 0.06, 0.03, 0.35))
	if k > 5.0:
		state.hurt(clampf((k - 4.0) * 0.035, 0.0, 0.25))
	if other is AnimatableBody3D and k > 1.0:
		state.renown(-1.5)
		hud.toast("Accrochage : ta réputation en prend un coup", "directions_car", Ui.RED, 3.0)


func _landed(v: float) -> void:
	sound.play("atterrit", clampf(-16.0 + v, -14.0, -3.0))
	if v > 8.2:
		var h := clampf((v - 8.2) * 0.075, 0.03, 0.5)
		state.hurt(h)
		rig.shake = 0.7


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
	if room == "":
		world.draw()
	_quality(dt)
	if room == "" and world.light.rain > 0.02:
		_rain.visible = true
		(_rain.material_override as ShaderMaterial).set_shader_parameter("amount", world.light.rain)
		(_rain.material_override as ShaderMaterial).set_shader_parameter("eye", rig.cam.global_position)
	else:
		_rain.visible = false


## Peuple d'un coup la place qu'on voit derrière le menu.
func _menu_open() -> void:
	var l := world.light                       # une fois pour toutes : ensuite, l'heure et le temps sont ceux de la partie chargée
	l.paused = true
	l.hour = 8.6
	l.rain = 0.0; l.rain_target = 0.0; l.cloud = 0.34; l.cloud_target = 0.34; l.haze = 0.25; l.haze_target = 0.25
	_menu_view(0.0)
	world.arrive(Vector3(-118, 0, -620))


## Fond du menu : le rond-point de la gare, au matin. La partie commence au même endroit, donc ses dalles sont déjà chargées.
## La gare reste dans la moitié droite de l'image, à côté des boutons.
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
	if room == "" and _hold == Vector3.INF:
		world.focus = p
	var v := Vector3.ZERO
	if ride:
		v = ride.linear_velocity
		world.city.ahead = v * 2.2
	else:
		world.city.ahead = hero.velocity * 1.4
	world.light.paused = mode in [TALK, PANEL] or not playing
	_ground(p, v)
	_surround(p, v)
	_body(dt)
	_inputs(dt)
	cast.tick(dt)
	story.tick(dt)
	jobs.tick(dt)
	rooms.tick(dt)
	limits.tick(dt)
	_scan_t -= dt
	if _scan_t <= 0.0:
		_scan_t = 0.12
		_scan(p)
	_guide(dt, p)
	for i in range(bubbles.size() - 1, -1, -1):
		bubbles[i][2] -= dt
		if bubbles[i][2] <= 0.0:
			bubbles.remove_at(i)
	hud.root.visible = mode in [PLAY, TALK]
	hud.tick(dt)
	touch.tick(dt)
	sound.street(dt)
	sound.motor(ride if mode in [PLAY, TALK] else null, dt)
	_tunes(dt)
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
	if room == "" and p.y < -0.9 and not _busy and _hold == Vector3.INF:
		_soaked()


## La musique de rue laisse de longs moments à la ville : deux tours de morceau, puis une minute et demie de sons d'ambiance.
func _tunes(dt: float) -> void:
	if room != "":
		sound.music("interieur")
	elif jobs.busy_tune() != "":
		sound.music(jobs.busy_tune())
	else:
		_tune_t = fmod(_tune_t + dt, 240.0)
		sound.music(("nuit" if world.light.night > 0.55 else "jour") if _tune_t < 150.0 else "")


## Dit à la circulation et à la foule où se trouve le joueur.
func _surround(p: Vector3, v: Vector3) -> void:
	var t := world.traffic
	t.obstacles.clear()
	if room != "":
		world.crowd.hero = Vector3.INF
		world.crowd.car = {}
		return
	if ride:
		_box(ride, v.length())
		var f := ride.global_basis.z
		f.y = 0.0
		world.crowd.car = {pos = p, dir = f.normalized(), v = ride.fwd_speed, half_l = ride.length * 0.5, half_w = ride.width * 0.5}
		world.crowd.hero = Vector3.INF
	else:
		t.obstacles.append([p, 0.4, 0.0])
		if hero.speed > 0.6:                    # il va traverser : les voitures le voient venir
			t.obstacles.append([p + hero.facing() * hero.speed * 0.7, 0.35, 0.0])
		world.crowd.car = {}
		world.crowd.hero = p
	for k: String in rides:
		if rides[k] != ride and rides[k].global_position.distance_to(p) < 160.0:
			_box(rides[k], 0.0)
	t.mine = _heading_for(ride) if ride else []
	# choc avec un véhicule en marche
	if ride == null and _hit_cool <= 0.0 and mode == PLAY:
		for c in t.cars:
			if c.v < 1.4 or c.xf.origin.distance_squared_to(p) > 90.0:
				continue
			var q := c.xf.affine_inverse() * p
			var d: Dictionary = world.fleet.data.dims[Fleet.MODELS[c.model]]
			if absf(q.x) < d.W * 0.5 + 0.3 and q.z > d.L * 0.5 - 0.7 and q.z < d.L * 0.5 + 0.38 and q.y > -0.8 and q.y < 1.6:
				_hit_cool = 2.5
				state.hurt(clampf(c.v * 0.05, 0.06, 0.45))
				rig.shake = 0.9
				sound.play("choc", -8.0)
				hero.person.gesture("land")
				hud.toast("Attention à la route !", "directions_car", Ui.RED, 2.4)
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


func _body(dt: float) -> void:
	var s := state
	if mode == PLAY:
		var use := 0.0
		if ride == null:
			var d := hero.speed
			use = 0.00016 + (0.0 if d < 0.4 else (0.00030 if d < 2.0 else (0.0011 if d < 5.0 else 0.0026)))
			use *= 1.0 - s.level("marche") * 0.05
			var m := hero.walked
			hero.walked = 0.0
			s.stats.metres = float(s.stats.metres) + m
			s.skills.marche = float(s.skills.marche)
			if m > 0.0:
				s.train("marche", m * 0.010)
		else:
			use = 0.00020
			s.train("volant", absf(ride.fwd_speed) * dt * 0.006 * (0.0 if ride.skid > 0.3 else 1.0))
		var before := s.energy
		s.energy = maxf(0.0, s.energy - use * dt)
		if before > 0.15 and s.energy <= 0.15:
			hud.tip("Tu fatigues. Mange, bois un café Touba ou va dormir.", "bolt", 6.0)
		if s.energy > 0.5 and s.health < 1.0 and s.health > 0.0:
			s.health = minf(1.0, s.health + dt * 0.0016)
	hero.energy = s.energy
	if ride:
		ride.grip_bonus = s.level("volant") * 0.012
	if s.health <= 0.0 and not _busy and mode == PLAY:
		_faint()
	# bruit des pas
	if ride == null and hero.active and hero.is_on_floor() and hero.speed > 0.5:
		var n := int(hero.person.travelled * 2.0)
		if n != _step:
			_step = n
			var soft := room == "" and sandy(hero.global_position) > 0.45
			sound.play("pas_sable" if soft else "pas_dalle", lerpf(-22.0, -11.0, clampf(hero.speed / 6.0, 0.0, 1.0)), randf_range(0.92, 1.08))
		if hero.global_position.distance_squared_to(_safe) > 9.0:
			_safe = hero.global_position


func sandy(p: Vector3) -> float:
	var u := MapView.uv(p) * 512.0
	if u.x < 0.0 or u.y < 0.0 or u.x >= 512.0 or u.y >= 512.0:
		return 1.0
	return _sand.get_pixel(int(u.x), int(u.y)).r


func _inputs(_dt: float) -> void:
	var free := mode == PLAY and not _busy
	controls.enabled = free or mode == PHOTO
	var grab := (mode == PLAY or mode == PHOTO) and not controls.touch and not bot
	var want := Input.MOUSE_MODE_CAPTURED if grab else Input.MOUSE_MODE_VISIBLE
	controls.want_mouse = grab
	if controls.web:
		_web_mouse(grab)
	elif Input.mouse_mode != want and DisplayServer.get_name() != "headless":
		Input.mouse_mode = want
	if not free:
		if mode == PHOTO:
			if controls.took("act"):
				jobs.shoot()
			elif controls.took("ride") or controls.took("pause"):
				jobs.stop_photo()
			elif controls.took("cam"):
				rig.toggle()
		else:
			controls.took("act"); controls.took("ride"); controls.took("jump")
		return
	if controls.took("pause"):
		menus.pause()
		return
	if controls.took("map"):
		menus.book("carte")
		return
	if controls.took("book"):
		menus.book("missions")
		return
	if controls.took("cam"):
		rig.toggle()
	if controls.took("ride"):
		if ride:
			leave()
		elif not act2.is_empty():
			(act2.fn as Callable).call()
	if controls.took("act") and not act.is_empty():
		(act.fn as Callable).call()
	if ride:
		if controls.horn and not (_horn and _horn.playing):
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
	if mode != PLAY or _busy:
		hud.prompt = {}
		hud.second = {}
		return
	var list: Array = []
	if ride == null:
		var f := hero.facing()
		for id: String in cast.people:
			var q := cast.at(id)
			var d := Vector2(q.x - p.x, q.z - p.z).length()
			if d < 2.5 and absf(q.y - p.y) < 1.6 and story.speaks(id):
				var ahead := (q - p).normalized().dot(f) > 0.1 or d < 0.7
				list.append({label = "Parler à " + Cast.NAMES[id], icon = "forum", d = d - (1.2 if ahead else 0.0), fn = story.meet.bind(id)})
		list.append_array(rooms.actions(p, f))
		list.append_array(jobs.actions(p, f))
		if room == "":
			for k: String in rides:
				var r: Ride = rides[k]
				var q := r.global_transform.affine_inverse() * p
				if absf(q.x) < r.width * 0.5 + 1.4 and absf(q.z) < r.length * 0.5 + 1.0 and absf(q.y) < 1.5 and story.may_drive(k):
					act2 = {label = "Conduire" if k != "moto" else "Monter", icon = "directions_car" if k != "moto" else "two_wheeler", key = controls.key("ride"), fn = board.bind(r)}
			var c := world.crowd
			var v := c.vendor(p)
			if v:
				var kind: String = Crowd.VENDORS[v.kind]
				if not (Goods.STOCK[kind] as Array).is_empty():
					list.append({label = "Acheter", icon = "shopping_bag", d = v.people[0].pos.distance_to(p) * 0.5, fn = _shop.bind(v)})
				elif not _greeted.has(v.people[0]):
					list.append({label = "Saluer", icon = "waving_hand", d = 1.0, fn = _greet.bind(v.people[0])})
			var d := c.facing(p, f)
			if d and not _greeted.has(d) and (v == null or not d in v.people):
				list.append({label = "Saluer", icon = "waving_hand", d = d.pos.distance_to(p) + 0.6, fn = _greet.bind(d)})
			var i := near_stop(p, 4.0)
			if i >= 0:
				list.append({label = "Prendre le bus", icon = "directions_bus", d = 1.6, fn = menus.bus.bind(i)})
			var b := _bench(p)
			if b:
				list.append({label = "S'asseoir", icon = "chair", d = 0.3 + 0.8 * b.pos.distance_to(p), fn = _sit.bind(b)})
	else:
		list.append_array(jobs.drive_actions(p))
		act2 = {label = "Descendre", icon = "logout", key = controls.key("ride"), fn = leave}
	var best := 1e9
	for q: Dictionary in list:
		if q.d < best:
			best = q.d
			act = q
	if ride == null and act2.is_empty():          # deuxième geste possible au même endroit : la photo d'abord, sinon le plus proche
		best = 1e9
		for q: Dictionary in list:
			var w: float = q.d - (50.0 if q.has("photo") and q.d < 2.5 else 0.0)
			if q != act and q.label != act.label and w < best:
				best = w
				act2 = q
		if not act2.is_empty():
			act2.key = controls.key("ride")
	if not act.is_empty():
		act.key = controls.key("act")
	hud.prompt = act
	hud.second = act2 if ride == null else {}


func near_stop(p: Vector3, reach: float) -> int:
	var r := world.roads
	for i in r.stop_pos.size():
		if r.stop_pos[i].distance_to(p) < reach:
			return i
	return -1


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
	state.stats.saluts = int(state.stats.saluts) + 1
	state.train("tchatche", 2.0)
	state.renown(0.25)
	jobs.greeted(d)
	_scan_t = 0.0


func _shop(v: Crowd.Place) -> void:
	var d := v.people[0]
	world.crowd.answer(d, hero.global_position, Chatter.VENDOR[Crowd.VENDORS[v.kind]][0], 4.0)
	if jobs.vendor(v):
		return
	menus.shop(Crowd.VENDORS[v.kind], d)


## S'asseoir : on souffle un peu, le temps passe plus vite, l'énergie remonte doucement.
func _sit(b: Crowd.Place) -> void:
	_busy = true
	hero.frozen = true
	var seat := b.pos + b.basis * Vector3(0.42, 0, 0.55)
	hero.goal = seat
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
	hud.tip("Tu te reposes. Bouge pour te relever.", "chair", 4.0)
	_busy = false
	hud.prompt = {}
	while playing and controls.move.length() < 0.3 and not controls.took("act") and not controls.took("jump") and mode in [PLAY, PANEL]:
		if mode == PLAY:
			world.light.speed = 14.0
			state.energy = minf(0.6, state.energy + get_process_delta_time() * 0.006) if state.energy < 0.6 else state.energy
		_scan_t = 0.5
		await get_tree().process_frame
	world.light.speed = 1.0
	hero.person.hold("")
	hero.person.tweaks.plant = true
	hero.set_physics_process(true)
	hero.frozen = false
	hero.teleport(b.pos + b.basis * Vector3(0.42, 0.05, 0.62), yaw)


func _faint() -> void:
	_busy = true
	if ride:
		var r := ride
		ride = null
		var d := r.driver
		r.leave()
		if d:
			d.queue_free()
		r.freeze = true
	jobs.cancel("Tu t'es évanoui")
	await fade_out("On t'a porté au poste de santé…", 0.8)
	var fee := mini(state.money, 2000)
	if not bot:
		await get_tree().create_timer(1.2).timeout
	await drop_at(rooms.door_out("sante"), Rooms.PLACES.sante[1])
	state.health = 0.7
	state.energy = maxf(state.energy, 0.45)
	world.light.pass_time(3.0)
	if fee > 0:
		state.pay(fee)
	hud.tip("Soins : %s. Fais attention à toi." % Ui.francs(fee), "local_hospital", 7.0)
	hero.frozen = false
	_busy = false
	await fade_in()
	save(true)


## Tombé dans l'eau (ou, par sécurité, hors du sol) : on revient au dernier endroit sûr, au volant si on conduisait.
func _soaked() -> void:
	_busy = true
	falls += 1
	var r := ride
	var x := _dry[0] if r and not _dry.is_empty() else Transform3D(Basis(Vector3.UP, hero.heading), _safe)
	var sea := x.origin.y < 6.0
	await fade_out("Plouf !" if sea else "", 0.25)
	if r and ride == r and not _dry.is_empty():
		await bring(x.origin, false)
		r.linear_velocity = Vector3.ZERO
		r.angular_velocity = Vector3.ZERO
		r.global_transform = Transform3D(Basis(Vector3.UP, x.basis.get_euler().y), x.origin + Vector3.UP * 0.35)
		r.reset_physics_interpolation()
		release()
	else:
		if r:
			ride = null
			if r.driver:
				r.driver.queue_free()
			r.leave()
			park(rides.find_key(r), _safe + Vector3(3, 0.5, 0), 0.0)
		await drop_at(_safe, hero.heading)
	if sea:
		state.energy = maxf(0.0, state.energy - 0.12)
		hud.tip("Nager n'est pas encore possible. Tu as tout de même bu la tasse.", "water_drop", 5.0)
	_busy = false
	await fade_in()


# ---------- guidage ----------
func _guide(dt: float, p: Vector3) -> void:
	var q := jobs.goal()
	if q.is_empty():
		q = story.goal()
	hud.goal_icon = q.get("icon", "star")
	var g: Vector3 = q.get("pos", Vector3.INF)
	hud.goal = g + Vector3(0, q.get("up", 2.3), 0) if g != Vector3.INF else Vector3.INF
	if room != "" and g != Vector3.INF and not q.get("inside", false):
		hud.goal = rooms.exit_point() + Vector3(0, 1.6, 0)
	hud.set_goal(q.get("title", ""), q.get("text", ""))
	hud.gauge = jobs.gauge()
	hud.blips = jobs.blips()
	hud.blips.append_array(story.blips())
	_ring.visible = false
	if q.get("ring", 0.0) > 0.0 and g != Vector3.INF and room == "" and g.distance_to(p) < 130.0:
		_ring.visible = true
		_ring.global_position = g + Vector3(0, 0.85, 0)
		_ring.scale = Vector3(q.ring, 1.0, q.ring)
	var to := g
	if waypoint != Vector3.INF:
		if Vector2(waypoint.x - p.x, waypoint.z - p.z).length() < 9.0:
			waypoint = Vector3.INF
			hud.toast("Repère atteint", "flag", Ui.SKY)
		else:
			to = waypoint
	if room != "" or to == Vector3.INF:
		hud.path = PackedVector3Array()
		hud.goal_dist = -1.0
		_route_to = Vector3.INF
		return
	_route_t -= dt
	var off := false
	if hud.path.size() > 1:
		var a := Route.along(hud.path, p)
		off = a[1] > (16.0 if ride else 10.0)
		hud.goal_dist = a[2]
		if a[0] > 6:
			hud.path = hud.path.slice(a[0])
	if _route_to == Vector3.INF or to.distance_to(_route_to) > 6.0 or (off and _route_t <= 0.0) or _route_t < -25.0:
		_route_t = 1.6
		_route_to = to
		var f := ride.global_basis.z if ride else Vector3.ZERO
		hud.path = route.drive(p, to, f) if ride else route.walk(p, to)
		hud.goal_dist = Route.length(hud.path)


## Aucun mur ni bâtiment entre deux points, à hauteur d'épaule : un banc ou un étal ne compte pas.
func _in_sight(a: Vector3, b: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a + Vector3.UP * 1.5, b + Vector3.UP * 1.5, 1)
	q.hit_back_faces = true
	return world.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Lieux affichés sur la carte.
func landmarks() -> Array:
	var L := [
		{name = "Gare de Dakar", icon = "train", color = Ui.BLUE, pos = Vector3(-154, 5, -676)},
		{name = "Place de l'Indépendance", icon = "local_florist", color = Ui.GREEN, pos = Vector3(-28, 19, -14)},
		{name = "Hôtel de Ville", icon = "apartment", color = Ui.BLUE, pos = Vector3(2, 9, -310)},
		{name = "Chambre de Commerce", icon = "apartment", color = Ui.BLUE, pos = Vector3(-96, 18, -110)},
		{name = "Marché Kermel", icon = "storefront", color = Ui.RED, pos = Vector3(308.6, 13, -119.8)},
		{name = "Marché Sandaga", icon = "storefront", color = Ui.RED, pos = Vector3(-641, 25, -84)},
		{name = "Cathédrale", icon = "church", color = Ui.BLUE, pos = Vector3(-632, 29, 436)},
		{name = "Monument Demba et Dupont", icon = "museum", color = Ui.BLUE, pos = Vector3(-120.5, 4, -613), small = true},
		{name = "Gare maritime", icon = "sailing", color = Ui.BLUE, pos = Vector3(115, 4, -513), small = true},
	]
	for d: Dictionary in rooms.doors:
		L.append({name = d.name, icon = d.icon, color = Ui.YELLOW, pos = d.pos, small = true})
	for k: String in rides:
		if story.may_drive(k) and rides[k] != ride:
			L.append({name = {taxi = "Ton taxi", moto = "Moto", compacte = "Voiture louée"}[k], icon = "local_taxi" if k == "taxi" else ("two_wheeler" if k == "moto" else "directions_car"), color = Ui.YELLOW, pos = rides[k].global_position, small = true})
	return L


# ---------- qualité automatique ----------
func _quality(dt: float) -> void:
	if Prefs.quality >= 0 or bot:
		return
	if mode == FADE or _busy or _late:               # un chargement n'est pas une panne : on ne juge que quatre secondes après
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
