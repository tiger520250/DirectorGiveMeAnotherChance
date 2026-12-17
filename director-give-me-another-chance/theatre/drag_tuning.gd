extends PanelContainer
## Local development controls, displayed over the rehearsal stage only.
const PRESETS := {
	"利落": [0.75,1.5,1.5,0.4,1.35,0.55,1.3],
	"均衡": [1.0,1.0,1.0,1.0,1.0,1.0,1.0],
	"布偶": [1.3,0.9,0.95,1.5,0.75,1.3,0.85],
}
const NAMES := {"weight":"重量", "drive":"加速", "brake":"刹车", "inertia":"惯性", "damping":"阻尼", "coupling":"联动", "hold":"回稳"}
const STORAGE := "user://drag_tuning.cfg"
var motor
var sliders := {}
var values := {}
var slots := ConfigFile.new()
var message: Label
var stage


func _ready() -> void:
	stage = get_parent().get_parent()
	motor = stage.body.motor
	hide()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("291c27f8")
	style.border_color = Color("dcab63")
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(16)
	add_theme_stylebox_override("panel", style)
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Noto Sans CJK SC", "Droid Sans Fallback", "PingFang SC"])
	theme = Theme.new()
	theme.default_font = font
	theme.default_font_size = 18
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation",9)
	add_child(list)
	var title := _row(list)
	_label(title, "排练室   /   操控手感", 230)
	_button(title, "关闭", hide)
	var presets := _row(list)
	var defaults := []
	for key in NAMES: defaults.append(motor.DEFAULTS[key])
	_button(presets, "重布偶", apply.bind(defaults, "重布偶"))
	for key in PRESETS: _button(presets, key, apply.bind(PRESETS[key], key))
	for key in NAMES:
		var row := _row(list)
		_label(row, NAMES[key], 52)
		var slider := HSlider.new()
		slider.min_value = 0.0 if key in ["inertia","coupling"] else 0.5
		slider.max_value = 2.0
		slider.step = 0.05
		slider.custom_minimum_size = Vector2(185,30)
		row.add_child(slider)
		sliders[key] = slider
		values[key] = _label(row, "", 54)
		slider.value_changed.connect(_set_value.bind(key))
		slider.value = motor.settings[key]
	var save_row := _row(list)
	var load_row := _row(list)
	if FileAccess.file_exists(STORAGE): slots.load(STORAGE)
	for slot in ["A","B","C"]:
		_button(save_row, "保存 " + slot, save_slot.bind(slot))
		_button(load_row, "读取 " + slot, load_slot.bind(slot))
	message = _label(list,"当前手感   /   重布偶",290)
	_place()
	get_viewport().size_changed.connect(_place)


func _place() -> void:
	var area := get_viewport_rect().size
	var fit := minf(1.0, (area.y-24.0)/maxf(500,get_combined_minimum_size().y))
	scale = Vector2.ONE * fit
	position = Vector2(area.x-get_combined_minimum_size().x*fit-16,12)


func _row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",8)
	parent.add_child(row)
	return row


func _label(parent: Control, text: String, width: int) -> Label:
	var label := Label.new()
	label.text = text
	label.custom_minimum_size.x = width
	label.add_theme_color_override("font_color",Color("ffdda1"))
	parent.add_child(label)
	return label


func _button(parent: Control, text: String, action: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(action)
	parent.add_child(button)


func _set_value(value: float, key: String) -> void:
	motor.settings[key] = value
	values[key].text = "%.2f" % value
	if message: message.text = "已微调   ·   可保存至 A / B / C"


func apply(profile: Array, caption: String) -> void:
	if profile.size() != NAMES.size(): return
	var i := 0
	for key in NAMES:
		sliders[key].value = profile[i]
		i += 1
	message.text = "当前手感   /   " + caption


func save_slot(slot: String) -> void:
	for key in NAMES: slots.set_value(slot, key, motor.settings[key])
	message.text = "已保存   /   " + slot if slots.save(STORAGE) == OK else "未能写入配置"


func load_slot(slot: String) -> void:
	if not slots.has_section(slot):
		message.text = slot + "   ·   尚未保存"
		return
	var profile := []
	for key in NAMES: profile.append(slots.get_value(slot,key,1.0))
	apply(profile,slot)


func available() -> bool:
	return stage.can_perform() and stage.show_run.state == "" and not stage.detail.visible and not stage.room.panel_open and not stage.room.dancing()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F3 and available():
		visible = not visible
		if visible: _place()
		get_viewport().set_input_as_handled()


func _process(_dt: float) -> void:
	if visible and not available(): hide()
