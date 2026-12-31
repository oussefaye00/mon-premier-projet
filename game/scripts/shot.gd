extends Node3D
## Banc de prises de vue pour les contrôles : charge la ville, se place, photographie, mesure.
## godot --path game res://scenes/shot.tscn -- <sortie> <heure> x,z,hauteur,cap,site [autres vues]

var city: City
var light: Daylight
var cam: Camera3D


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	city = City.new()
	light = Daylight.new()
	cam = Camera3D.new()
	cam.fov = 62
	cam.far = 4500
	cam.near = 0.15
	add_child(light)
	add_child(city)
	add_child(cam)
	light.paused = true
	light.hour = float(a[1])
	var q: Dictionary = Quality.LEVELS[2]
	city.near_r = q.near
	city.mid_r = q.mid
	light.set_quality(q)
	light.env.sky.process_mode = Sky.PROCESS_MODE_QUALITY
	get_viewport().msaa_3d = Viewport.MSAA_2X
	var k := 0
	for v in a.slice(2):
		if v.begins_with("rain"):
			light.rain = 1.0; light.rain_target = 1.0; light.cloud = 1.0; light.cloud_target = 1.0
			continue
		if v.begins_with("haze"):
			light.haze = 1.0; light.haze_target = 1.0
			continue
		var p := v.split_floats(",")
		var pos := Vector3(p[0], 0, p[1])
		var t := Time.get_ticks_msec()
		while city.settle(pos, 60000) < 1.0:
			pass
		var tl := Time.get_ticks_msec() - t
		await get_tree().physics_frame
		await get_tree().physics_frame
		var h := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(pos + Vector3(0, 200, 0), pos + Vector3(0, -50, 0)))
		pos.y = (h.position.y if h else 5.0) + p[2]
		cam.position = pos
		cam.rotation_degrees = Vector3(p[4], -p[3], 0)       # cap en degrés : 0 nord, 90 est
		light.apply(true)
		for i in 4:
			await get_tree().process_frame
		var f := "%s_%d.png" % [a[0], k]
		get_viewport().get_texture().get_image().save_png(f)
		print("%s  sol %.1f  dessins %d  triangles %d  textures %d Mo  tampons %d Mo  chargement %d ms" % [f.get_file(), h.position.y if h else -99.0, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / 1048576, tl])
		k += 1
	get_tree().quit()
