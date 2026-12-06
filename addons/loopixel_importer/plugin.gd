@tool
extends EditorPlugin

const DockScript = preload("res://addons/loopixel_importer/loopixel_dock.gd")

var _dock: Control = null


func _enter_tree() -> void:
	_dock = DockScript.new()
	_dock.name = "Loopixel"
	_dock.editor_interface = get_editor_interface()
	add_control_to_dock(DOCK_SLOT_RIGHT_UL, _dock)
	add_tool_menu_item("Loopixel: Import Sprite Sheet...", _on_tool_menu_pressed)


func _exit_tree() -> void:
	remove_tool_menu_item("Loopixel: Import Sprite Sheet...")
	if _dock != null:
		remove_control_from_docks(_dock)
		_dock.queue_free()
		_dock = null


func _on_tool_menu_pressed() -> void:
	if _dock != null and _dock.has_method("focus_importer"):
		_dock.focus_importer()
