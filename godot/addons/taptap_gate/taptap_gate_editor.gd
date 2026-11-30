@tool
extends EditorPlugin
## Registers the export plugin. Nothing here runs in the game.

var _export: EditorExportPlugin


func _enter_tree() -> void:
	_export = preload("taptap_gate_export.gd").new()
	add_export_plugin(_export)


func _exit_tree() -> void:
	remove_export_plugin(_export)
	_export = null
