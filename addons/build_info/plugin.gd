@tool
extends EditorPlugin
## Подключает BuildInfoExportPlugin: номер сборки вписывается сам при каждом экспорте.

var _export_plugin: EditorExportPlugin

func _enter_tree() -> void:
	_export_plugin = preload("res://addons/build_info/build_info_export_plugin.gd").new()
	add_export_plugin(_export_plugin)

func _exit_tree() -> void:
	if _export_plugin != null:
		remove_export_plugin(_export_plugin)
		_export_plugin = null
