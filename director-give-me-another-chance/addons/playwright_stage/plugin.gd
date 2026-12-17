@tool
extends EditorPlugin
const PanelScript = preload("res://addons/playwright_stage/workbench.gd")
var desk

func _enter_tree() -> void:
	desk=PanelScript.new()
	EditorInterface.get_editor_main_screen().add_child(desk)
	desk.hide()
	desk.rehearse.connect(_rehearse)

func _exit_tree() -> void:
	if is_instance_valid(desk): desk.queue_free()

func _has_main_screen() -> bool: return true
func _get_plugin_name() -> String: return "剧本工坊"
func _get_plugin_icon() -> Texture2D: return EditorInterface.get_base_control().get_theme_icon("Script", "EditorIcons")
func _make_visible(show: bool) -> void:
	if is_instance_valid(desk): desk.visible=show

func _rehearse() -> void:
	EditorInterface.play_custom_scene("res://addons/playwright_stage/preview.tscn")
