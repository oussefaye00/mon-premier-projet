class_name VehicleData
extends Resource
## Tous les modèles de véhicules : trois niveaux de détail, plus la version « joueur » avec habitacle et vitres.

@export var meshes := {}      # "taxi_0", "taxi_hero", "taxi_vitre"...
@export var dims := {}        # nom -> {L, W, H, R, zf, zr, tx, eye}
