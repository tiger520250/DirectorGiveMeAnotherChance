extends Node2D

const VELVET := preload("res://actors/skins/print/velvet.tres")
@onready var actor: ActorRig = $Actor
@onready var first_skin: ActorSkin = actor.skin


func _ready() -> void:
	get_viewport().size_changed.connect(_fit)
	_fit()


func _fit() -> void:
	var available := get_viewport_rect().size
	var canvas := $Stage.texture.get_size() as Vector2
	var ratio := available / canvas
	scale = Vector2.ONE * minf(ratio.x, ratio.y)
	position = (available - scale * canvas) * 0.5


func _unhandled_input(event: InputEvent) -> void:
	if event.device == InputEvent.DEVICE_ID_EMULATION or not event.is_pressed():
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_try_switch(event.position)
	elif event is InputEventScreenTouch and event.index == 0:
		_try_switch(event.position)


func _try_switch(point: Vector2) -> void:
	var local := actor.get_global_transform_with_canvas().affine_inverse() * point
	if Rect2(-240, -262, 480, 500).has_point(local):
		actor.skin = VELVET if actor.skin == first_skin else first_skin
