class_name Quality
extends RefCounted
## Niveaux de qualité. Le niveau « auto » part du matériel puis s'ajuste selon les images par seconde mesurées.

const NAMES := ["Économie", "Équilibré", "Élevé"]
## `lines` plafonne la hauteur de l'image 3D : un écran très fin ne demande pas plus de travail qu'un écran ordinaire.
const LEVELS := [
	{scale = 0.62, lines = 480.0, near = 48.0, mid = 260.0, shadow = 0.0, shadow_size = 1024, msaa = 0, glow = false, peds = 32, cars = 16, far = 7000.0, sec = 190.0, box = 700.0, big = 2600.0, tree = 300.0, sky = 64},
	{scale = 0.80, lines = 720.0, near = 62.0, mid = 320.0, shadow = 46.0, shadow_size = 1536, msaa = 0, glow = true, peds = 60, cars = 28, far = 16000.0, sec = 260.0, box = 1200.0, big = 5000.0, tree = 420.0, sky = 128},
	{scale = 1.00, lines = 1080.0, near = 100.0, mid = 460.0, shadow = 95.0, shadow_size = 2048, msaa = 1, glow = true, peds = 80, cars = 44, far = 40000.0, sec = 380.0, box = 2400.0, big = 9000.0, tree = 560.0, sky = 128},
]


static func guess() -> int:
	if OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios"):
		return 1 if OS.get_processor_count() >= 8 else 0
	if OS.has_feature("web"):
		return 1
	return 2
