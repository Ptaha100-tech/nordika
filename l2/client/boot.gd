extends Node
# Загрузчик приложения. Если с сервера пришло обновление игры (client-N.pck новее самого приложения), подключает его
# и только потом открывает основную сцену. Этот файл не должен меняться: он нужен, чтобы старые приложения могли обновляться.

func _ready() -> void:
	Engine.set_meta("native_build", build_of_app())   # номер сборки самого приложения (до подключения обновлений игры)
	if OS.has_feature("android") or OS.get_cmdline_user_args().has("--patchtest"):
		_apply_patch()
	get_tree().change_scene_to_file.call_deferred("res://main.tscn")

static func build_of_app() -> int:
	return int(FileAccess.get_file_as_string("res://build.txt").strip_edges())

func _apply_patch() -> void:
	var dir := DirAccess.open("user://updates")
	if dir == null:
		return
	var apk := build_of_app()
	var best := 0
	var best_name := ""
	for f in dir.get_files():
		if f.begins_with("client-") and f.ends_with(".pck"):
			var n := int(f.trim_prefix("client-").trim_suffix(".pck"))
			if n > best:
				best = n
				best_name = f
	if best > apk and best_name != "":
		if ProjectSettings.load_resource_pack("user://updates/" + best_name, true):
			print("Подключено обновление игры ", best)
		else:
			push_warning("Не удалось подключить обновление " + best_name)
