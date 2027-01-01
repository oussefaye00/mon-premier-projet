class_name Daylight
extends Node3D
## Soleil, lune, ciel, brume et météo. Une journée de jeu dure 48 minutes réelles.

const LAT := deg_to_rad(14.67)
const DAY_SECONDS := 2880.0
var hour := 7.6
var day := 1
var speed := 1.0
var paused := false
var flow := true                 # le joueur peut arrêter l'horloge
var haze := 0.35
var cloud := 0.30
var rain := 0.0                 # intensité actuelle
var rain_target := 0.0
var _gl := RenderingServer.get_current_rendering_method() == "gl_compatibility"
var indoor := false:             # dans une pièce : pas de soleil direct ni de brume, une lumière douce et chaude
	set(v):
		indoor = v
		sun.visible = not v
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR if v else Environment.AMBIENT_SOURCE_SKY
		env.fog_enabled = not v
var cloud_target := 0.30
var haze_target := 0.35
var night := 0.0
var dusk := 0.0
var sun: DirectionalLight3D
var env: Environment
var sky_mat: ShaderMaterial
var world_env: WorldEnvironment
var _since := 9.0
var drift := 0.0
var fog := 0.0001
var thin := 1.0                  # en altitude, l'air est plus clair
var rng := RandomNumberGenerator.new()
var _weather_t := 0.0
signal new_day(n: int)


func _ready() -> void:
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1 = 0.22
	sun.directional_shadow_blend_splits = false
	sun.directional_shadow_max_distance = 95.0
	sun.directional_shadow_fade_start = 0.85
	sun.shadow_bias = 0.05
	sun.shadow_normal_bias = 1.4
	sun.light_angular_distance = 0.0
	add_child(sun)
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var s := Sky.new()
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/sky.gdshader")
	sky_mat.set_shader_parameter("clouds", load("res://assets/tex/nuages.png"))
	s.sky_material = sky_mat
	s.radiance_size = Sky.RADIANCE_SIZE_128
	s.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env.sky = s
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 7.0
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_sky_affect = 0.0
	env.fog_sun_scatter = 0.12
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.15
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.set_glow_level(0, 0.0)
	env.set_glow_level(2, 0.8)
	env.set_glow_level(4, 0.5)
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.08
	env.adjustment_contrast = 1.04
	world_env = WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)
	rng.randomize()
	apply(true)


static func sun_at(h: float) -> Vector3:
	var ha := (h - 12.6) / 24.0 * TAU          # midi solaire vers 12 h 36 dans le jeu
	var dec := deg_to_rad(-6.0)
	var alt_s := sin(LAT) * sin(dec) + cos(LAT) * cos(dec) * cos(ha)
	var e := -cos(dec) * sin(ha)
	var n := cos(LAT) * sin(dec) - sin(LAT) * cos(dec) * cos(ha)
	return Vector3(e, alt_s, -n).normalized()


func clock() -> String:
	return "%02d:%02d" % [int(hour), int(fmod(hour, 1.0) * 60.0)]


## Fait passer des heures (trajet, repas, sieste) ; minuit change bien le jour.
func pass_time(h: float) -> void:
	hour += h
	if hour >= 24.0:
		hour -= 24.0
		day += 1
		new_day.emit(day)


func _process(dt: float) -> void:
	if not paused:
		if flow:
			pass_time(dt * 24.0 / DAY_SECONDS * speed)
		_weather_t -= dt * speed
		if _weather_t <= 0.0:
			change_weather()
	drift += dt * 0.0011
	# le ciel se charge avant l'averse ; à l'éclaircie, la pluie cesse avant que les nuages s'ouvrent
	rain = move_toward(rain, rain_target if rain_target < rain or cloud > 0.70 else rain, dt * 0.05)
	cloud = move_toward(cloud, cloud_target if cloud_target > cloud or rain < 0.15 else cloud, dt * 0.02)
	haze = move_toward(haze, haze_target, dt * 0.01)
	_since += dt                                     # le ciel suit l'heure du jeu, pas l'horloge du téléphone
	if _since > 1.2 or speed > 3.0:
		apply()


## Garde le temps qu'il fait pendant ce nombre de secondes.
func keep_weather(s: float) -> void:
	_weather_t = s


func change_weather() -> void:
	_weather_t = rng.randf_range(260.0, 560.0)
	var r := rng.randf()
	if r < 0.50:
		cloud_target = rng.randf_range(0.15, 0.40); haze_target = rng.randf_range(0.2, 0.4); rain_target = 0.0
	elif r < 0.72:
		cloud_target = rng.randf_range(0.5, 0.8); haze_target = 0.3; rain_target = 0.0
	elif r < 0.88:
		cloud_target = 0.2; haze_target = rng.randf_range(0.7, 1.0); rain_target = 0.0       # harmattan
	else:
		cloud_target = 1.0; haze_target = 0.2; rain_target = rng.randf_range(0.6, 1.0)


func apply(_force := false) -> void:
	_since = 0.0
	var d := sun_at(hour)
	var m := sun_at(fmod(hour + 12.0, 24.0))
	m = Vector3(m.x, absf(m.y) * 0.8 + 0.25, m.z - 0.4).normalized()
	night = smoothstep(0.02, -0.16, d.y)
	dusk = smoothstep(0.42, 0.04, d.y) * (1.0 - smoothstep(-0.10, -0.20, d.y))
	var storm := smoothstep(0.1, 0.9, rain)
	sky_mat.set_shader_parameter("sun_dir", d)
	sky_mat.set_shader_parameter("moon_dir", m)
	sky_mat.set_shader_parameter("night", night)
	sky_mat.set_shader_parameter("dusk", dusk)
	sky_mat.set_shader_parameter("haze", haze)
	sky_mat.set_shader_parameter("cloud", cloud)
	sky_mat.set_shader_parameter("storm", storm)
	sky_mat.set_shader_parameter("drift", drift)
	var up := d.y > -0.03
	var l := d if up else m
	sun.look_at_from_position(Vector3.ZERO, -l, Vector3.UP if absf(l.y) < 0.98 else Vector3.RIGHT)
	if up:
		var k := smoothstep(-0.03, 0.16, d.y)
		sun.light_energy = 1.75 * k * (1.0 - storm * 0.88) * (1.0 - haze * 0.22) * (1.0 - smoothstep(0.55, 1.0, cloud) * 0.35)
		sun.light_color = Color(1.0, 0.58, 0.32).lerp(Color(1.0, 0.93, 0.82), smoothstep(0.0, 0.55, d.y))
	else:
		sun.light_energy = 0.36 * smoothstep(0.03, 0.15, -d.y) * (1.0 - storm * 0.7)
		sun.light_color = Color(0.64, 0.74, 1.0)
	# au lever et au coucher, l'œil s'habitue : la rue garde une vraie clarté, plus bleue que le ciel. La nuit, une lueur
	# de ville remplace en partie la lumière du ciel : on doit toujours voir où l'on marche, et la clarté baisse sans remonter.
	var adapt := smoothstep(0.30, 0.02, d.y)
	env.ambient_light_sky_contribution = lerpf(lerpf(1.0, 0.58, adapt), 0.35, night)
	env.ambient_light_color = Color(0.36, 0.40, 0.58).lerp(Color(0.43, 0.44, 0.55), night)
	env.ambient_light_energy = lerpf(lerpf(1.25, 2.7, adapt), 1.45, night)
	_ambient(storm)
	env.adjustment_saturation = lerpf(1.08, 0.94, night)      # le rendu écrase les tons sombres et les sature : on compense la nuit
	env.adjustment_contrast = lerpf(1.04, 1.0, night)
	if indoor:
		env.ambient_light_color = Color(1.0, 0.95, 0.87).lerp(Color(1.0, 0.80, 0.58), night)
		env.ambient_light_energy = lerpf(0.62, 0.40, night)
	env.background_energy_multiplier = 1.0
	var tone := Color(0.62, 0.70, 0.78).lerp(Color(0.78, 0.70, 0.58), haze)
	tone = tone.lerp(Color(0.62, 0.40, 0.28), dusk * 0.7).lerp(Color(0.33, 0.35, 0.37), storm * 0.8).lerp(Color(0.185, 0.185, 0.225), night)
	env.fog_light_color = tone
	fog = lerpf(0.000035, 0.00075, haze * haze) + storm * 0.0018
	env.fog_density = fog * thin
	env.fog_light_energy = 1.0
	RenderingServer.global_shader_parameter_set("g_night", smoothstep(0.06, -0.06, d.y))      # les lampadaires s'allument au coucher du soleil
	RenderingServer.global_shader_parameter_set("g_wet", smoothstep(0.05, 0.6, rain))
	var gust := smoothstep(0.45, 0.75, cloud) * 0.5 if rain_target > 0.0 else 0.0      # le vent se lève avant l'averse
	RenderingServer.global_shader_parameter_set("g_wind", 1.0 + maxf(rain, gust) * 1.6)
	if _gl:
		env.glow_hdr_threshold = lerpf(1.15, 0.86, night)      # ici l'image est bornée à 1 : la nuit, le halo part de plus bas


## Lumière du ciel reçue selon l'orientation, mesurée dans le jeu : corrige l'addition du soleil sous OpenGL et WebGL, et éclaire les claustras vus de l'intérieur.
func _ambient(storm: float) -> void:
	var part := env.ambient_light_sky_contribution * env.ambient_light_energy
	var glow := env.ambient_light_color.srgb_to_linear() * env.ambient_light_energy * (1.0 - env.ambient_light_sky_contribution)
	var k := Vector3.ONE.lerp(Vector3(0.42, 0.20, 0.17), dusk) * (1.0 - night) * lerpf(1.0, 0.45, storm) * part / 1.25
	var n := Vector3(0.047, 0.063, 0.075) * night * part + Vector3(glow.r, glow.g, glow.b)
	var up := (Vector3(0.327, 0.605, 1.206) + Vector3(0.332, 0.171, -0.216) * haze + Vector3(0.718, 0.559, 0.169) * cloud) * k + n
	var side := (Vector3(0.441, 0.577, 0.783) + Vector3(0.211, 0.081, -0.111) * haze + Vector3(0.273, 0.176, 0.058) * cloud) * k + n
	RenderingServer.global_shader_parameter_set("g_sky_up", Vector4(up.x, up.y, up.z, 1.0 if sun.shadow_enabled and sun.visible else 0.0))
	RenderingServer.global_shader_parameter_set("g_sky_side", side)
	RenderingServer.global_shader_parameter_set("g_sky_dn", Vector3(0.436, 0.382, 0.298) * k + n)


func set_quality(q: Dictionary) -> void:
	sun.shadow_enabled = q.shadow > 0.0
	sun.directional_shadow_max_distance = maxf(q.shadow, 20.0)
	RenderingServer.directional_shadow_atlas_set_size(q.shadow_size, true)
	# sous Vulkan, le filtre « très bas » laisse un grain visible : bord net, ou vraiment doux au niveau élevé
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW if _gl else (RenderingServer.SHADOW_QUALITY_SOFT_LOW if q.shadow > 60.0 else RenderingServer.SHADOW_QUALITY_HARD))
	env.glow_enabled = q.glow
	env.sky.radiance_size = Sky.RADIANCE_SIZE_64 if q.sky <= 64 else Sky.RADIANCE_SIZE_128
