class_name SkateParks
extends Node3D
## Districts P1 to P7: all the skate architecture. Geometry lives in world/parks/, primitives in SkateKit.

const Kit := preload("res://world/skate_kit.gd")
const PARTS: Array = [
	preload("res://world/parks/plaza.gd"), preload("res://world/parks/cut.gd"), preload("res://world/parks/yard.gd"),
	preload("res://world/parks/heights.gd"), preload("res://world/parks/hq.gd"), preload("res://world/parks/loop.gd"),
	preload("res://world/parks/rooftops.gd"),
	preload("res://world/parks/plaza_art.gd"), preload("res://world/parks/arena.gd"), preload("res://world/parks/hideout.gd"),
	preload("res://world/parks/walls.gd"), preload("res://world/parks/layers.gd"), preload("res://world/parks/edges.gd"), preload("res://world/parks/den.gd"),
	preload("res://world/parks/grime.gd"), preload("res://world/parks/ground.gd"),
	preload("res://world/parks/secrets.gd"),
]

var kit: Kit


func build(city: Node3D) -> void:
	kit = Kit.new(self, city)
	for part: GDScript in PARTS:
		part.call("build", kit)
	kit.flush()
