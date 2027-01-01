extends SceneTree
## Chaque son demandé par le jeu existe, chaque fichier sert.

func _init() -> void:
	var src := ""
	for f in DirAccess.get_files_at("res://scripts"):
		if f.ends_with(".gd"):
			src += FileAccess.get_file_as_string("res://scripts/" + f)
	var bank := {}
	var bad := 0
	for f in ResourceLoader.list_directory(Sound.DIR):
		bank[f.get_basename()] = true
		var k := f.get_basename()
		if not (src.contains('"%s"' % k) or src.contains('"%s"' % k.rstrip("0123456789"))):
			bad += 1
			print("  jamais utilisé : ", k)
	for m in RegEx.create_from_string("sound\\.(?:play|at|loop|music)\\(\"([a-z_0-9]+)\"").search_all(src):
		var k := m.get_string(1)
		if not (bank.has(k) or bank.has(k + "1") or bank.has(k + "0")):
			bad += 1
			print("  son absent : ", k)
	print("TOUT EST BON (%d sons)" % bank.size() if bad == 0 else "ÉCHECS : %d" % bad)
	quit(1 if bad else 0)
