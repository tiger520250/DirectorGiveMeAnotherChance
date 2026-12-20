extends Node2D
const Definition = preload("res://props/core/prop_definition.gd")

var placement_id := ""
var home: Vector2
@export var definition: Definition:
	set(value):
		definition = value
		if value:
			_apply_definition(value)
			queue_redraw()

func _apply_definition(_data: Definition) -> void:
	pass

func _ready() -> void:
	home = position

func _draw() -> void:
	if definition:
		definition.paint(self)
