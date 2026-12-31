extends Node
# Загрузчик приложения. Если с сервера пришло обновление игры (client-N.pck новее самого приложения),
# подключает его до запуска основной сцены. Загрузчик остаётся жить всё время работы приложения:
# когда обновление скачано уже во время работы, он без закрытия приложения заменяет код и открывает игру заново.

var _main: Node = null

func _ready() -> void:
	Engine.set_meta("native_build", build_of_app())   # номер сборки самого приложения (до подключения обновлений игры)
	Engine.set_meta("boot", self)
	if OS.has_feature("android") or OS.get_cmdline_user_args().has("--patchtest"):
		_apply_patch()
	_start.call_deferred()

static func build_of_app() -> int:
	return int(FileAccess.get_file_as_string("res://build.txt").strip_edges())

func _start() -> void:
	var ps: PackedScene = ResourceLoader.load("res://main.tscn", "", ResourceLoader.CACHE_MODE_REPLACE)
	_main = ps.instantiate()
	get_tree().root.add_child(_main)

## Применить только что скачанное обновление без выхода из приложения.
func reload_game() -> void:
	if _main != null and is_instance_valid(_main):
		_main.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	_apply_patch()
	# уже загруженные скрипты подменяем на месте: так новый код подхватывается без перезапуска
	var dir := DirAccess.open("res://")
	if dir != null:
		for f in dir.get_files():
			if f.ends_with(".gd") and f != "boot.gd":
				var sc = load("res://" + f)
				if sc is GDScript:
					sc.source_code = FileAccess.get_file_as_string("res://" + f)
					sc.reload(true)
	_start()

func _apply_patch() -> void:
	var dir := DirAccess.open("user://updates")
	if dir == null:
		return
	var apk := int(Engine.get_meta("native_build", 0))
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
