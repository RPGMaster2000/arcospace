extends Resource
const Shot = preload("res://scripts/presentation/cameras/camera_shot.gd")

@export var gameplay: Array[Shot]
@export var cinematic: Array[Shot]
@export var establishing: Shot
@export var launch: Shot
@export var terminal_reaction: Shot
@export var confrontation: Shot
@export var close_pursuit: Shot
