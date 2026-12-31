class_name TileMid
extends Resource
## Dalle moyenne : sol complet, façades simplifiées, arbres et voitures garées.

@export var ground: ArrayMesh
@export var mid: ArrayMesh
@export var origin: Vector3
@export var trees: ArrayMesh
## Six nombres par voiture : modèle, x, y, z, angle, graine de couleur.
@export var parked: PackedFloat32Array
