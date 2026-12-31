class_name CrowdData
extends Resource
## La foule : une silhouette = trois maillages. Les poses sont dans une texture d'os commune.

@export var names: PackedStringArray
@export var lod0: Array[ArrayMesh] = []
@export var lod1: Array[ArrayMesh] = []
@export var lod2: Array[ArrayMesh] = []
@export var bones: ImageTexture
@export var clips := {}                      # nom -> [première ligne, images, durée]
@export var stride := {}                     # nom -> foulée par silhouette
