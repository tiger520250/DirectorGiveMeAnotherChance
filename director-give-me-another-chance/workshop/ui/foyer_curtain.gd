extends CanvasLayer
## Shared stage cloth, projected across the entire viewport, including wide phones.
var cloth:=preload("res://theatre/house.gd").new()
var shield:=Control.new()
var moving:=false

func _ready() -> void:
	layer=115
	add_child(shield)
	shield.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shield.add_child(cloth)
	cloth.cover=0.0
	shield.resized.connect(_fit)
	_fit()
	hide()

func _fit() -> void:
	cloth.scale=shield.size/Vector2(1600,722)

func _input(event:InputEvent) -> void:
	if moving and not event is InputEventMouseMotion: get_viewport().set_input_as_handled()

func cross(action:Callable, audio:Node) -> void:
	if moving: return
	if DisplayServer.get_name()=="headless":
		action.call()
		return
	moving=true
	show()
	audio.cue("curtain")
	var tween:=create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_method(cloth.pull_cloth.bind(true),0.0,1.0,0.27)
	tween.tween_callback(action)
	tween.tween_interval(0.045)
	tween.tween_method(cloth.pull_cloth.bind(false),1.0,0.0,0.30)
	tween.tween_callback(func():
		hide()
		moving=false)
