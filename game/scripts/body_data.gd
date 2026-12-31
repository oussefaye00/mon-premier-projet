class_name BodyData
extends Resource
## Un personnage à squelette : le joueur (et ses tenues) ou un personnage de l'histoire.

@export var bone_names: PackedStringArray
@export var bone_parents: PackedInt32Array
@export var bone_offsets: PackedVector3Array
@export var lods: Array[ArrayMesh] = []
@export var top := 1.8
@export var anims: AnimationLibrary          # vide pour une tenue : les gestes sont ceux du corps principal
@export var clips := {}                      # nom -> [durée, foulée, boucle, glissement mesuré en cm]
