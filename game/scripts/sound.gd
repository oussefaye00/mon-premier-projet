class_name Sound
extends Node
## Mélangeur : musique, ambiance de rue selon le lieu et l'heure, bruitages dans l'espace. Tous les sons sont fabriqués par tools/audio.

const DIR := "res://assets/audio/"
var g: Game
var _bank := {}
var _pool: Array[AudioStreamPlayer] = []
var _pool3: Array[AudioStreamPlayer3D] = []
var _loops := {}                     # nom -> AudioStreamPlayer
var _music: AudioStreamPlayer
var _music2: AudioStreamPlayer
var _track := ""
var _next := 0
var _next3 := 0
var _voice_t := 0.0
var engine: AudioStreamPlayer
var log := {}                        # nom -> nombre de lectures (contrôles)


func _init(game: Game) -> void:
	g = game
	name = "Sound"
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	for b in ["Musique", "Ambiance", "Effets"]:
		if AudioServer.get_bus_index(b) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, b)
	var low := AudioEffectLowPassFilter.new()
	low.cutoff_hz = 20000.0
	AudioServer.add_bus_effect(AudioServer.get_bus_index("Ambiance"), low)
	for i in 10:
		var p := AudioStreamPlayer.new()
		p.bus = "Effets"
		add_child(p)
		_pool.append(p)
	for i in 10:
		var p := AudioStreamPlayer3D.new()
		p.bus = "Effets"
		p.unit_size = 6.0
		p.max_distance = 90.0
		p.attenuation_filter_cutoff_hz = 9000.0
		add_child(p)
		_pool3.append(p)
	_music = AudioStreamPlayer.new()
	_music2 = AudioStreamPlayer.new()
	for m: AudioStreamPlayer in [_music, _music2]:
		m.bus = "Musique"
		m.volume_db = -60.0
		add_child(m)
	engine = AudioStreamPlayer.new()
	engine.bus = "Effets"
	add_child(engine)
	volumes()


func volumes() -> void:
	for q: Array in [["Musique", Prefs.music], ["Ambiance", Prefs.ambience], ["Effets", Prefs.effects]]:
		var i := AudioServer.get_bus_index(q[0])
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(q[1], 0.0001)))
		AudioServer.set_bus_mute(i, q[1] < 0.01)


func stream(nm: String) -> AudioStream:
	if not _bank.has(nm):
		var p := DIR + nm + ".ogg"
		_bank[nm] = load(p) if ResourceLoader.exists(p) else null
	return _bank[nm]


## Variante au hasard : « pas_dalle » choisit entre pas_dalle1, pas_dalle2...
func _pick(nm: String) -> AudioStream:
	if stream(nm):
		return _bank[nm]
	var n := 1
	while ResourceLoader.exists("%s%s%d.ogg" % [DIR, nm, n + 1]):
		n += 1
	return stream(nm + str(1 + randi() % n))


func play(nm: String, vol := 0.0, pitch := 1.0) -> void:
	log[nm] = int(log.get(nm, 0)) + 1
	var s := _pick(nm)
	if s == null:
		return
	var p := _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stream = s
	p.volume_db = vol
	p.pitch_scale = pitch
	p.play()


func at(nm: String, pos: Vector3, vol := 0.0, pitch := 1.0) -> void:
	if g.rig and g.rig.cam.global_position.distance_to(pos) > 90.0:
		return
	log[nm] = int(log.get(nm, 0)) + 1
	var s := _pick(nm)
	if s == null:
		return
	var p := _pool3[_next3]
	_next3 = (_next3 + 1) % _pool3.size()
	p.global_position = pos
	p.stream = s
	p.volume_db = vol
	p.pitch_scale = pitch
	p.play()


## Boucle à volume visé ; créée à la demande, coupée quand elle devient inaudible.
func loop(nm: String, vol: float, dt: float, pitch := 1.0) -> void:
	var p: AudioStreamPlayer = _loops.get(nm)
	if p == null:
		if vol < 0.01 or stream(nm) == null:
			return
		p = AudioStreamPlayer.new()
		p.stream = stream(nm)
		if p.stream is AudioStreamOggVorbis:
			(p.stream as AudioStreamOggVorbis).loop = true
		p.bus = "Ambiance"
		p.volume_db = -60.0
		add_child(p)
		_loops[nm] = p
		log[nm] = 1
	var now := db_to_linear(p.volume_db)
	now = move_toward(now, vol, dt * 0.8)
	p.volume_db = linear_to_db(maxf(now, 0.0008))
	p.pitch_scale = pitch
	if now > 0.004 and not p.playing:
		p.play(randf() * p.stream.get_length() * 0.8)
	elif now <= 0.004 and vol < 0.01 and p.playing:
		p.stop()


func music(nm: String) -> void:
	if nm == _track:
		return
	_track = nm
	var a := _music
	_music = _music2
	_music2 = a
	if nm != "" and stream(nm):
		var s := stream(nm)
		if s is AudioStreamOggVorbis:
			(s as AudioStreamOggVorbis).loop = true
		_music.stream = s
		_music.play()
		log[nm] = int(log.get(nm, 0)) + 1


## Petites syllabes chantées pendant l'écriture du texte : un timbre par personnage, sans parole réelle.
func voice(who: String) -> void:
	if _voice_t > 0.0:
		return
	_voice_t = 0.085
	var h := absi(who.hash())
	play("voix", -13.0, 0.72 + (h % 7) * 0.09 + randf_range(-0.05, 0.05))


func _process(dt: float) -> void:
	_voice_t -= dt
	var on := db_to_linear(_music.volume_db)
	_music.volume_db = linear_to_db(maxf(move_toward(on, 1.0 if _track != "" else 0.0, dt * 0.45), 0.0008))
	var off := db_to_linear(_music2.volume_db)
	_music2.volume_db = linear_to_db(maxf(move_toward(off, 0.0, dt * 0.45), 0.0008))
	if off < 0.004 and _music2.playing:
		_music2.stop()


var _sea := 0.0
var _sea_t := 0.0

## Ambiance du lieu : foule, circulation, mer, oiseaux, grillons, pluie, intérieur.
func street(dt: float) -> void:
	var w := g.world
	var p := g.at()
	var inside := false
	var near := 0.0
	for c in w.traffic.cars:
		var d := c.xf.origin.distance_to(p)
		if d < 60.0:
			near += (1.0 - d / 60.0) * clampf(0.25 + c.v * 0.07, 0.0, 1.0)
	var talk := 0.0
	for d in w.crowd.peds:
		var e := d.pos.distance_to(p)
		if e < 26.0:
			talk += (1.0 - e / 26.0) * (1.0 if d.place else 0.35)
	var k := 0.25 if inside else 1.0
	var day := 1.0 - w.light.night
	loop("rue", clampf(near * 0.16, 0.05, 0.55) * k, dt)
	loop("foule", clampf(talk * 0.055, 0.0, 0.5) * k, dt)
	loop("oiseaux", (0.0 if w.light.rain > 0.3 else 0.20 * day) * k, dt)
	loop("grillons", 0.22 * w.light.night * (1.0 - w.light.rain) * k, dt)
	loop("pluie", w.light.rain * 0.65 * (0.5 if inside else 1.0), dt)
	_sea_t -= dt
	if _sea_t <= 0.0:                      # où est l'eau ? on sonde le terrain autour de soi
		_sea_t = 1.0
		_sea = 0.0
		for r: float in [320.0, 200.0, 110.0, 40.0]:
			var wet := 0
			for i in 8:
				if w.region.h(p.x + sin(i * PI / 4.0) * r, p.z + cos(i * PI / 4.0) * r) < 0.05:
					wet += 1
			if wet > 1:
				_sea = maxf(_sea, (1.0 - r / 400.0) * clampf(wet / 3.0, 0.0, 1.0))
		_sea *= clampf(1.0 - (p.y - 20.0) / 120.0, 0.0, 1.0)
	loop("mer", _sea * 0.28 * k, dt)
	loop("piece", 0.16 if inside else 0.0, dt)


func motor(r: Ride, dt: float) -> void:
	if r == null:
		if engine.playing:
			engine.volume_db -= dt * 60.0
			if engine.volume_db < -50.0:
				engine.stop()
		loop("crissement", 0.0, dt)
		loop("roulement", 0.0, dt)
		return
	var nm := "moteur_moto" if r.model == "moto" else "moteur"
	if stream(nm) == null:
		return
	if engine.stream != stream(nm) or not engine.playing:
		engine.stream = stream(nm)
		(engine.stream as AudioStreamOggVorbis).loop = true
		engine.play()
		log[nm] = 1
	engine.pitch_scale = lerpf(engine.pitch_scale, 0.62 + r.rpm * 1.35, 1.0 - exp(-dt * 10.0))
	engine.volume_db = lerpf(engine.volume_db, lerpf(-15.0, -7.0, clampf(r.rpm * 0.6 + absf(r.throttle) * 0.5, 0.0, 1.0)), 1.0 - exp(-dt * 8.0))
	loop("crissement", clampf(r.skid * 0.8, 0.0, 0.5), dt)
	loop("roulement", clampf(absf(r.fwd_speed) / 26.0, 0.0, 1.0) * 0.35, dt)
