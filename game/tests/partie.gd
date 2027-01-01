extends SceneTree
## Socle des essais : lance le vrai jeu et offre quelques outils. godot --headless --fixed-fps 60 -s res://tests/<essai>.gd
var g: Game
var bad := 0


func _init() -> void:
	State.home = "user://essai%s/" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(State.home)
	_go.call_deferred()


func _go() -> void:
	g = Game.new() if not ResourceLoader.exists("res://scenes/game.tscn") else load("res://scenes/game.tscn").instantiate()
	g.bot = true
	root.add_child(g)
	while g.menus == null or g.menus.stack.is_empty():
		await process_frame
	root.notify_mouse_entered()
	await run()
	print("ÉCHECS : %d" % bad if bad else "TOUT EST BON")
	for f in DirAccess.get_files_at(State.home):
		DirAccess.remove_absolute(State.home + f)
	DirAccess.remove_absolute(State.home)
	quit(1 if bad else 0)


func run() -> void:
	pass


func check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
	print("  ok   " if ok else "  NON  ", what)


func wait(t: float) -> void:
	for i in int(t * 60.0):
		await process_frame


func click(at: Vector2) -> void:
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = at
		e.global_position = at
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		root.push_input(e, true)
		await process_frame
