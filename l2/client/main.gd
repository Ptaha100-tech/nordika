extends Control
## Клиент «BloodMoon: Dark Side»: обновление, вход, персонажи, мир, настройки, диагностика.

const NetS = preload("res://net.gd")
const WorldS = preload("res://world.gd")
const VERSION := "0.1.0"
const DEFAULT_HOST := "https://nordika-mobile.ru"
const C_BG := Color("1d150e")
const C_PANEL := Color("2f2318")
const C_PANEL2 := Color("473424")
const C_GOLD := Color("e0b85c")
const C_TEXT := Color("e9e4d4")
const C_DIM := Color("9c8e7f")
const C_RED := Color("ff7b6b")
const C_TEAL := Color("7fd6c8")
const RACES := ["Человек", "Эльф", "Тёмный эльф", "Орк", "Гном"]
const CLASSES := ["Воин", "Маг"]
const SEX := ["Мужской", "Женский"]

var cfg := ConfigFile.new()
var logs: PackedStringArray = []
var base := ""
var net: Node
var screen: Control
var overlay: Control
var portrait := false
var world: Node2D
var st := "boot"
var token := ""
var login_name := ""
var chars: Array = []
var skip_autologin := false
var session_pwd := ""
var reconnect_char := 0
var reconnect_n := 0
var kicked := false
var reconnecting := false
var paused_at := 0
var status_lbl: Label
var chars_box: VBoxContainer
var create_msg: Label
var selected_char := 0
var autotest := false
var uitest := false
var at_server := ""

func L(msg: String) -> void:
	var line := "[%s] %s" % [Time.get_time_string_from_system(), msg]
	logs.append(line)
	if logs.size() > 400:
		logs.remove_at(0)
	print(line)

# ================================================================ старт
func _ready() -> void:
	theme = make_theme()
	load_cfg()
	net = NetS.new()
	add_child(net)
	net.opened.connect(_on_ws_open)
	net.packet.connect(_on_packet)
	net.closed.connect(_on_ws_closed)
	apply_settings()
	L("Клиент %s, %s" % [VERSION, OS.get_name()])
	for a in OS.get_cmdline_user_args():
		if a == "--autotest":
			autotest = true
		elif a == "--uitest":
			uitest = true
		elif a.begins_with("--server="):
			at_server = a.substr(9)
	base = resolve_base()
	L("Сервер: " + base)
	sfx = SfxS.new()
	add_child(sfx)
	sfx.setup(cfg)
	get_tree().node_added.connect(_on_node_added)
	var ovl := CanvasLayer.new()
	ovl.layer = 10
	add_child(ovl)
	overlay = Control.new()
	overlay.theme = theme
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ovl.add_child(overlay)
	get_window().size_changed.connect(_on_resize)
	_on_resize()
	if autotest:
		run_autotest()
		return
	if uitest:
		show_login()
		await get_tree().process_frame
		show_diag()
		await get_tree().process_frame
		print("UITEST diag children: ", overlay.get_child_count(), " rect ", overlay.get_global_rect())
		show_settings()
		await get_tree().process_frame
		print("UITEST settings children: ", overlay.get_child_count())
		get_tree().quit()
		return
	show_loader()

func _on_resize() -> void:
	var s := get_window().size
	var p := s.y > s.x
	get_window().content_scale_size = Vector2i(720, 1280) if p else Vector2i(1280, 720)
	if p != portrait:
		portrait = p
		if st == "login":
			show_login()
		elif st == "chars":
			show_chars()

func resolve_base() -> String:
	if at_server != "":
		return at_server
	if OS.has_feature("web"):
		var o = JavaScriptBridge.eval("window.location.origin", true)
		if typeof(o) == TYPE_STRING and o != "":
			return o
	return str(cfg.get_value("net", "host", DEFAULT_HOST)).rstrip("/")

func ws_url() -> String:
	var u := base
	if u.begins_with("https://"):
		u = "wss://" + u.substr(8)
	elif u.begins_with("http://"):
		u = "ws://" + u.substr(7)
	return u + "/ws"

func _on_node_added(n: Node) -> void:
	if n is BaseButton and not (n is OptionButton):
		(n as BaseButton).pressed.connect(func(): sfx.play("click", -4.0, 0.03))

func load_cfg() -> void:
	cfg.load("user://settings.cfg")

func save_cfg() -> void:
	cfg.save("user://settings.cfg")

func apply_settings() -> void:
	Engine.max_fps = int(cfg.get_value("gfx", "fps", 60))
	var q := int(cfg.get_value("gfx", "quality", 1))
	get_viewport().msaa_2d = Viewport.MSAA_4X if q >= 2 else Viewport.MSAA_DISABLED
	var vol := float(cfg.get_value("snd", "volume", 0.8))
	AudioServer.set_bus_volume_db(0, linear_to_db(max(vol, 0.0001)))
	if sfx != null:
		sfx.set_volumes(float(cfg.get_value("snd", "music", 0.6)), float(cfg.get_value("snd", "sfx", 0.9)))

# ================================================================ оформление
const SfxS := preload("res://sfx.gd")
var sfx: Node
var _fonts := {}
var _skins := {}
var _symbols: Font = null

func font(kind: String) -> Font:
	if _fonts.has(kind):
		return _fonts[kind]
	var f: Font = null
	match kind:
		"body": f = load("res://art/fonts/FiraSans-Regular.ttf")
		"bold": f = load("res://art/fonts/FiraSans-SemiBold.ttf")
		"head":
			var fv := FontVariation.new()
			fv.base_font = load("res://art/fonts/Lora-Variable.ttf")
			fv.variation_opentype = {2003265652: 700}
			f = fv
	# запасной шрифт для значков в никах (₪ ℳ ★ ╬ ♔ и т.п.), которых нет в основных
	var base: Font = f.base_font if f is FontVariation else f
	if base != null:
		if _symbols == null:
			_symbols = load("res://art/fonts/Symbols.ttf")
		base.fallbacks = [_symbols]
	_fonts[kind] = f
	return f

## Рамка с градиентом, закруглёнными углами и тонкой светлой кромкой. Рисуется в коде один раз и запоминается.
func skin(top: Color, bot: Color, border: Color, r := 10, hl := 0.14, margin := 10.0) -> StyleBoxTexture:
	var key := "%s|%s|%s|%d|%.2f|%.0f" % [top.to_html(true), bot.to_html(true), border.to_html(true), r, hl, margin]
	if _skins.has(key):
		return _skins[key]
	var sz := 48
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var half := Vector2(sz, sz) * 0.5
	for y in sz:
		for x in sz:
			var q := (Vector2(x + 0.5, y + 0.5) - half).abs() - (half - Vector2(r, r))
			var d := Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - r
			var a := clampf(0.5 - d, 0.0, 1.0)
			if a <= 0.0:
				continue
			var c := top.lerp(bot, float(y) / float(sz - 1))
			if d > -1.6:
				c = c.lerp(border, clampf(d + 1.6, 0.0, 1.0))
			elif y >= 2 and y <= 3 and d < -2.0:
				c = c.lightened(hl)
			c.a *= a
			img.set_pixel(x, y, c)
	var sb := StyleBoxTexture.new()
	sb.texture = ImageTexture.create_from_image(img)
	sb.texture_margin_left = r + 2
	sb.texture_margin_right = r + 2
	sb.texture_margin_top = r + 2
	sb.texture_margin_bottom = r + 2
	sb.set_content_margin_all(margin)
	_skins[key] = sb
	return sb

func make_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 18
	t.default_font = font("body")
	t.set_font("font", "Button", font("bold"))
	ThemeDB.fallback_font = font("bold")
	t.set_color("font_color", "Label", C_TEXT)
	var gold := Color("8f7a43")
	t.set_stylebox("normal", "Button", skin(Color("70543d"), Color("4d3826"), gold, 9, 0.14, 10))
	t.set_stylebox("hover", "Button", skin(Color("876b4b"), Color("614631"), Color("c9a85a"), 9, 0.16, 10))
	t.set_stylebox("pressed", "Button", skin(Color("3b2b1d"), Color("5b422e"), Color("c9a85a"), 9, 0.0, 10))
	t.set_stylebox("disabled", "Button", skin(Color("3b2d21"), Color("302319"), Color("4f4237"), 9, 0.0, 10))
	var fo := StyleBoxFlat.new()
	fo.bg_color = Color(0, 0, 0, 0)
	fo.set_corner_radius_all(9)
	fo.set_border_width_all(2)
	fo.border_color = C_GOLD
	t.set_stylebox("focus", "Button", fo)
	t.set_color("font_color", "Button", C_TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", C_DIM)
	var le := StyleBoxFlat.new()
	le.bg_color = Color("231911")
	le.set_corner_radius_all(6)
	le.set_content_margin_all(10)
	le.set_border_width_all(1)
	le.border_color = Color(0.702, 0.612, 0.505, 0.5)
	t.set_stylebox("normal", "LineEdit", le)
	t.set_stylebox("focus", "LineEdit", le)
	t.set_color("font_color", "LineEdit", C_TEXT)
	t.set_stylebox("normal", "TextEdit", le)
	t.set_stylebox("focus", "TextEdit", le)
	t.set_color("font_color", "TextEdit", C_TEXT)
	t.set_color("font_readonly_color", "TextEdit", C_TEXT)
	return t

func mk_label(text: String, size := 18, col := C_TEXT, center := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if size >= 24:
		l.add_theme_font_override("font", font("head"))
	if center:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

func mk_btn(text: String, cb: Callable, minw := 0, minh := 52) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(minw, minh)
	b.pressed.connect(cb)
	return b

func mk_panel(pad := 18) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", skin(Color(0.267, 0.202, 0.149, 0.97), Color(0.156, 0.115, 0.080, 0.97), Color("a98c47"), 14, 0.08, float(pad)))
	return p

func new_screen() -> Control:
	if is_instance_valid(world):
		world.queue_free()
		world = null
	if is_instance_valid(screen):
		screen.queue_free()
	screen = Control.new()
	screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(screen)
	move_child(screen, 0)
	var bg := ColorRect.new()
	bg.color = C_BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen.add_child(bg)
	var glow := TextureRect.new()
	var gt := GradientTexture2D.new()
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 1.0)
	gt.fill_to = Vector2(0.5, 0.0)
	var gr := Gradient.new()
	gr.colors = PackedColorArray([Color(0.85, 0.5, 0.2, 0.42), Color(0.368, 0.279, 0.206, 0.18), Color(0, 0, 0, 0)])
	gr.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	gt.gradient = gr
	gt.width = 256
	gt.height = 256
	glow.texture = gt
	glow.stretch_mode = TextureRect.STRETCH_SCALE
	glow.set_anchors_preset(Control.PRESET_FULL_RECT)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(glow)
	return screen

func center_in(parent: Control) -> CenterContainer:
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(cc)
	return cc

func corner_buttons(root: Control) -> void:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	root.add_child(hb)
	hb.add_child(mk_btn("Настройки", show_settings, 140, 44))
	hb.add_child(mk_btn("Диагностика", show_diag, 150, 44))
	hb.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 16)
	var v := mk_label("Версия %s" % VERSION, 14, C_DIM)
	v.autowrap_mode = TextServer.AUTOWRAP_OFF
	root.add_child(v)
	v.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 16)

func title_block(parent: Container) -> void:
	var lg := TextureRect.new()
	lg.texture = load("res://art/hud/logo.png")
	lg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	lg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	lg.custom_minimum_size = Vector2(0, 150 if portrait else 96)
	parent.add_child(lg)
	parent.add_child(mk_label("BLOODMOON", 44, C_GOLD, true))
	parent.add_child(mk_label("DARK SIDE", 20, Color("c8493c"), true))
	parent.add_child(mk_label("Онлайн-игра · опыт ×10 · классические правила", 16, C_DIM, true))

# ================================================================ окна
func modal(title: String) -> VBoxContainer:
	for c in overlay.get_children():
		c.queue_free()
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.add_child(dim)
	overlay.mouse_filter = Control.MOUSE_FILTER_PASS
	var cc := center_in(dim)
	var p := mk_panel(20)
	p.custom_minimum_size = Vector2(620, 0)
	cc.add_child(p)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	p.add_child(vb)
	vb.add_child(mk_label(title, 26, C_GOLD, true))
	return vb

func close_modal() -> void:
	for c in overlay.get_children():
		c.queue_free()
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE

func show_message(title: String, text: String) -> void:
	var vb := modal(title)
	vb.add_child(mk_label(text, 18, C_TEXT, true))
	vb.add_child(mk_btn("Понятно", close_modal, 0, 52))

func row(parent: Container, label: String, ctl: Control) -> void:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	var l := mk_label(label, 18)
	l.custom_minimum_size = Vector2(220, 0)
	hb.add_child(l)
	ctl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(ctl)
	parent.add_child(hb)

func show_settings() -> void:
	var vb := modal("Настройки")
	var q := OptionButton.new()
	for n in ["Низкое (быстрее)", "Среднее", "Высокое (сглаживание)"]:
		q.add_item(n)
	q.selected = int(cfg.get_value("gfx", "quality", 1))
	row(vb, "Графика", q)
	var f := OptionButton.new()
	f.add_item("30 кадров/с (экономия заряда)")
	f.add_item("60 кадров/с")
	f.selected = 0 if int(cfg.get_value("gfx", "fps", 60)) <= 30 else 1
	row(vb, "Частота кадров", f)
	var s := HSlider.new()
	s.min_value = 0
	s.max_value = 1
	s.step = 0.05
	s.value = float(cfg.get_value("snd", "volume", 0.8))
	s.custom_minimum_size = Vector2(0, 30)
	row(vb, "Громкость", s)
	var sm := HSlider.new()
	sm.min_value = 0
	sm.max_value = 1
	sm.step = 0.05
	sm.value = float(cfg.get_value("snd", "music", 0.6))
	sm.custom_minimum_size = Vector2(0, 30)
	row(vb, "Музыка", sm)
	var sx := HSlider.new()
	sx.min_value = 0
	sx.max_value = 1
	sx.step = 0.05
	sx.value = float(cfg.get_value("snd", "sfx", 0.9))
	sx.custom_minimum_size = Vector2(0, 30)
	row(vb, "Звуки", sx)
	var fp := CheckBox.new()
	fp.text = "Показывать FPS"
	fp.button_pressed = bool(cfg.get_value("ui", "fps", false))
	row(vb, "Интерфейс", fp)
	var dn := CheckBox.new()
	dn.text = "Смена дня и ночи"
	dn.button_pressed = bool(cfg.get_value("gfx", "daynight", true))
	row(vb, "Мир", dn)
	var host: LineEdit = null
	if not OS.has_feature("web"):
		host = LineEdit.new()
		host.text = str(cfg.get_value("net", "host", DEFAULT_HOST))
		row(vb, "Адрес сервера", host)
	if world != null:
		vb.add_child(mk_btn("Настроить интерфейс и управление", func():
			close_modal()
			world.start_hud_edit(), 0, 48))
	vb.add_child(mk_label("Язык: русский", 14, C_DIM))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	vb.add_child(hb)
	var ok := mk_btn("Сохранить", func():
		cfg.set_value("gfx", "quality", q.selected)
		cfg.set_value("gfx", "fps", 30 if f.selected == 0 else 60)
		cfg.set_value("snd", "volume", s.value)
		cfg.set_value("snd", "music", sm.value)
		cfg.set_value("snd", "sfx", sx.value)
		cfg.set_value("ui", "fps", fp.button_pressed)
		cfg.set_value("gfx", "daynight", dn.button_pressed)
		if host != null:
			cfg.set_value("net", "host", host.text.strip_edges().rstrip("/"))
			base = resolve_base()
		save_cfg()
		apply_settings()
		L("Настройки сохранены")
		close_modal(), 0, 52)
	ok.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(ok)
	var cl := mk_btn("Отмена", close_modal, 0, 52)
	cl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(cl)

func device_text() -> String:
	var mem := OS.get_memory_info()
	var t := "BloodMoon: Dark Side, версия %s\n" % VERSION
	t += "Система: %s %s, устройство: %s\n" % [OS.get_name(), OS.get_version(), OS.get_model_name()]
	t += "Godot: %s\n" % Engine.get_version_info().get("string", "?")
	t += "Видео: %s\n" % RenderingServer.get_video_adapter_name()
	t += "Окно: %s, режим: %s\n" % [str(DisplayServer.window_get_size()), "браузер" if OS.has_feature("web") else "приложение"]
	t += "Память: %d МБ\n" % [int(mem.get("physical", 0)) / 1048576]
	t += "Сервер: %s\nСостояние: %s\n" % [base, st]
	return t

func show_diag() -> void:
	var vb := modal("Диагностика устройства")
	var te := TextEdit.new()
	te.editable = false
	te.custom_minimum_size = Vector2(0, 340)
	te.text = device_text() + "\n--- Журнал ---\n" + "\n".join(logs)
	te.scroll_vertical = 100000
	vb.add_child(te)
	var info := mk_label("", 15, C_TEAL, true)
	vb.add_child(info)
	vb.add_child(mk_btn("Скопировать лог и написать в поддержку", func():
		var txt := te.text
		DisplayServer.clipboard_set(txt)
		info.text = "Скопировано в буфер обмена, отправляю в поддержку…"
		var res: Dictionary = await http(HTTPClient.METHOD_POST, "/api/diag", {"text": txt, "device": OS.get_name(), "login": login_name})
		info.text = "Лог скопирован и отправлен в поддержку." if res.get("ok", false) else "Лог скопирован. Отправить не удалось: " + str(res.get("error", "нет связи")), 0, 56))
	vb.add_child(mk_btn("Закрыть", close_modal, 0, 52))

# ================================================================ HTTP
func http(method: int, path: String, body = null, raw := false) -> Dictionary:
	var r := HTTPRequest.new()
	r.timeout = 20.0
	r.accept_gzip = false
	add_child(r)
	var headers := PackedStringArray(["Content-Type: application/json"])
	var data := "" if body == null else JSON.stringify(body)
	var e := r.request(base + path, headers, method, data)
	if e != OK:
		r.queue_free()
		return {"ok": false, "error": "Нет связи с сервером (код %d)" % e}
	var res: Array = await r.request_completed
	r.queue_free()
	if res[0] != HTTPRequest.RESULT_SUCCESS:
		L("HTTP %s: сбой запроса, код результата %d" % [path, res[0]])
		return {"ok": false, "error": "Нет связи с сервером", "_res": res[0]}
	var code: int = res[1]
	var bytes: PackedByteArray = res[3]
	if raw:
		return {"ok": code == 200, "bytes": bytes, "_code": code}
	var j = JSON.parse_string(bytes.get_string_from_utf8())
	if typeof(j) != TYPE_DICTIONARY:
		j = {}
	j["_code"] = code
	if not j.has("ok"):
		j["ok"] = code == 200 and not j.has("error")
	return j

# ================================================================ загрузчик
func show_loader() -> void:
	st = "loader"
	var root := new_screen()
	corner_buttons(root)
	var cc := center_in(root)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	vb.custom_minimum_size = Vector2(560, 0)
	cc.add_child(vb)
	title_block(vb)
	vb.add_child(Control.new())
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 22)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.55)
	bg.set_corner_radius_all(6)
	var fl := StyleBoxFlat.new()
	fl.bg_color = C_GOLD
	fl.set_corner_radius_all(6)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fl)
	vb.add_child(bar)
	var lbl := mk_label("Подключение к серверу…", 18, C_TEXT, true)
	vb.add_child(lbl)
	status_lbl = lbl
	run_update(bar, lbl)

## вышла новая версия самого приложения: просим скачать и поставить поверх (данные и вход сохранятся)
func show_native_update() -> void:
	st = "native_update"
	var root := new_screen()
	var cc := center_in(root)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 16)
	vb.custom_minimum_size = Vector2(560, 0)
	cc.add_child(vb)
	title_block(vb)
	vb.add_child(mk_label("Вышла новая версия приложения", 24, C_GOLD, true))
	vb.add_child(mk_label("Нажмите «Скачать»: файл загрузится, затем откройте его и подтвердите установку поверх старого. Аккаунт и герои сохранятся.", 17, C_TEXT, true))
	vb.add_child(mk_btn("Скачать и установить", func(): OS.shell_open(base + "/bloodmoon.apk"), 0, 56))
	vb.add_child(mk_btn("Проверить снова", func(): show_loader(), 0, 48))

func mb(v: float) -> String:
	return "%.1f" % (v / 1048576.0)

func run_update(bar: ProgressBar, lbl: Label) -> void:
	L("Проверка обновлений")
	var m: Dictionary = await http(HTTPClient.METHOD_GET, "/api/manifest")
	if not is_instance_valid(lbl):
		return
	if not m.get("ok", false) or not m.has("files"):
		L("Манифест недоступен: " + str(m))
		lbl.text = "Не удалось связаться с сервером (результат %s, ответ %s)" % [str(m.get("_res", "-")), str(m.get("_code", "-"))]
		lbl.add_theme_color_override("font_color", C_RED)
		var vb := lbl.get_parent()
		var rb := mk_btn("Повторить", func(): show_loader(), 220, 52)
		vb.add_child(rb)
		return
	if OS.has_feature("android"):
		var sv: Dictionary = await http(HTTPClient.METHOD_GET, "/api/status")
		var need := int((sv.get("version", {}) as Dictionary).get("minNative", 0))
		var have := int(Engine.get_meta("native_build", -1))
		if have >= 0 and need > have:
			L("Приложение устарело: сборка %d, нужна %d" % [have, need])
			show_native_update()
			return
	var files: Array = m.files
	var total := 0.0
	for f in files:
		total += float(f.size)
	var done := 0.0
	bar.max_value = max(total, 1.0)
	for f in files:
		var rel: String = str(f.path)
		if rel.contains("..") or rel.begins_with("/"):
			continue
		var local := "user://updates/" + rel
		if FileAccess.file_exists(local) and FileAccess.get_sha256(local) == str(f.sha256):
			done += float(f.size)
			continue
		lbl.text = "Обновление: %s / %s МБ" % [mb(done), mb(total)]
		var res: Dictionary = await http(HTTPClient.METHOD_GET, "/updates/" + rel.uri_encode(), null, true)
		if not is_instance_valid(lbl):
			return
		if not res.get("ok", false):
			L("Не скачался файл " + rel)
			lbl.text = "Ошибка загрузки файла " + rel
			lbl.add_theme_color_override("font_color", C_RED)
			lbl.get_parent().add_child(mk_btn("Повторить", func(): show_loader(), 220, 52))
			return
		DirAccess.make_dir_recursive_absolute(local.get_base_dir())
		var fh := FileAccess.open(local, FileAccess.WRITE)
		if fh != null:
			fh.store_buffer(res.bytes)
			fh.close()
		done += float(f.size)
		bar.value = done
	bar.value = bar.max_value
	lbl.text = "Обновление: %s / %s МБ" % [mb(total), mb(total)]
	L("Обновление завершено, файлов: %d" % files.size())
	if OS.has_feature("android"):
		var cur := int(FileAccess.get_file_as_string("res://build.txt").strip_edges())
		var newest := 0
		for f in files:
			var nm := str(f.path)
			if nm.begins_with("client-") and nm.ends_with(".pck"):
				newest = maxi(newest, int(nm.trim_prefix("client-").trim_suffix(".pck")))
		if newest > cur:
			L("Установлено обновление игры %d (было %d), перезапуск" % [newest, cur])
			var boot = Engine.get_meta("boot", null)
			if boot != null and boot.has_method("reload_game"):
				lbl.text = "Игра обновлена. Запускаю новую версию…"
				await get_tree().create_timer(1.0).timeout
				boot.reload_game()   # заменит код на месте, приложение не закроется
				return
			lbl.text = "Игра обновлена. Приложение закроется: откройте его снова."
			await get_tree().create_timer(2.5).timeout
			get_tree().quit()
			return
	await get_tree().create_timer(0.4).timeout
	if st == "loader":
		show_login()

# ================================================================ вход
func show_login(msg := "") -> void:
	st = "login"
	net.close_now()
	var root := new_screen()
	corner_buttons(root)
	var cc := center_in(root)
	var hb: BoxContainer = VBoxContainer.new() if portrait else HBoxContainer.new()
	hb.add_theme_constant_override("separation", 22)
	cc.add_child(hb)
	var accs: Dictionary = cfg.get_value("auth", "accounts", {})
	var user := LineEdit.new()
	var pw := LineEdit.new()
	var rem := CheckBox.new()
	var auto := CheckBox.new()
	if accs.size() > 0:
		var pa := mk_panel(14)
		pa.custom_minimum_size = Vector2(470 if portrait else 250, 0)
		hb.add_child(pa)
		var av := VBoxContainer.new()
		av.add_theme_constant_override("separation", 8)
		pa.add_child(av)
		av.add_child(mk_label("Сохранённые аккаунты", 16, C_DIM))
		for k in accs.keys():
			var key: String = k
			var b := mk_btn(key, func():
				user.text = key
				pw.text = str(accs[key])
				rem.button_pressed = true, 0, 46)
			av.add_child(b)
	var panel := mk_panel(24)
	panel.custom_minimum_size = Vector2(470, 0)
	hb.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	panel.add_child(vb)
	title_block(vb)
	var info := mk_label("Сервер: …", 15, C_DIM, true)
	vb.add_child(info)
	user.placeholder_text = "Логин"
	user.max_length = 20
	user.text = str(cfg.get_value("auth", "last", ""))
	vb.add_child(user)
	pw.placeholder_text = "Пароль"
	pw.secret = true
	pw.max_length = 40
	var last: String = user.text
	if accs.has(last):
		pw.text = str(accs[last])
	vb.add_child(pw)
	rem.text = "Запомнить пароль"
	rem.button_pressed = bool(cfg.get_value("auth", "remember", false))
	vb.add_child(rem)
	auto.text = "Входить автоматически"
	auto.button_pressed = bool(cfg.get_value("auth", "auto", false))
	vb.add_child(auto)
	var err := mk_label(msg, 16, C_RED, true)
	vb.add_child(err)
	var go := func(register: bool):
		var lg := user.text.strip_edges()
		var pwd := pw.text
		if lg.length() < 3 or pwd.length() < 6:
			err.text = "Логин от 3 символов, пароль от 6"
			return
		err.text = ""
		cfg.set_value("auth", "remember", rem.button_pressed)
		cfg.set_value("auth", "auto", auto.button_pressed)
		cfg.set_value("auth", "last", lg)
		var a: Dictionary = cfg.get_value("auth", "accounts", {})
		if rem.button_pressed:
			a[lg] = pwd
		else:
			a.erase(lg)
		cfg.set_value("auth", "accounts", a)
		save_cfg()
		do_login(lg, pwd, register, err)
	var bh := HBoxContainer.new()
	bh.add_theme_constant_override("separation", 10)
	vb.add_child(bh)
	var b1 := mk_btn("Войти", func(): go.call(false), 0, 56)
	b1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bh.add_child(b1)
	var b2 := mk_btn("Регистрация", func(): go.call(true), 0, 56)
	b2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bh.add_child(b2)
	pw.text_submitted.connect(func(_t): go.call(false))
	if OS.has_feature("web"):
		vb.add_child(mk_btn("Скачать приложение для Android", func(): OS.shell_open(base + "/bloodmoon.apk"), 0, 44))
	status_lbl = err
	var s: Dictionary = await http(HTTPClient.METHOD_GET, "/api/status")
	if is_instance_valid(info):
		if s.get("ok", false):
			info.text = "%s · онлайн %s%s · опыт %s" % [s.get("name", "Сервер"), str(int(s.get("online", 0))), (" (+%d ботов)" % int(s.get("bots", 0)) if int(s.get("bots", 0)) > 0 else ""), str(s.get("rates", "x1"))]
		else:
			info.text = "Сервер недоступен"
			info.add_theme_color_override("font_color", C_RED)
	if msg == "" and not skip_autologin and bool(cfg.get_value("auth", "auto", false)) and accs.has(last) and st == "login":
		await get_tree().create_timer(0.6).timeout
		if st == "login" and not skip_autologin:
			L("Автовход: " + last)
			do_login(last, str(accs[last]), false, err)

func do_login(lg: String, pwd: String, register: bool, err: Label) -> void:
	st = "connecting"
	login_name = lg
	err.add_theme_color_override("font_color", C_TEAL)
	if register:
		err.text = "Регистрация…"
		var r: Dictionary = await http(HTTPClient.METHOD_POST, "/api/register", {"login": lg, "password": pwd})
		if not r.get("ok", false):
			st = "login"
			if is_instance_valid(err):
				err.add_theme_color_override("font_color", C_RED)
				err.text = str(r.get("error", "Не удалось зарегистрироваться"))
			return
	if is_instance_valid(err):
		err.text = "Вход…"
	var j: Dictionary = await http(HTTPClient.METHOD_POST, "/api/login", {"login": lg, "password": pwd})
	if not j.get("ok", false) or not j.has("token"):
		st = "login"
		L("Ошибка входа: " + str(j.get("error", "?")))
		if is_instance_valid(err):
			err.add_theme_color_override("font_color", C_RED)
			err.text = str(j.get("error", "Не удалось войти"))
		return
	token = str(j.token)
	session_pwd = pwd
	kicked = false
	if is_instance_valid(err):
		err.text = "Подключение к игровому миру…"
	var e: int = net.open_url(ws_url())
	L("Подключение: " + ws_url())
	if e != OK:
		st = "login"
		if is_instance_valid(err):
			err.add_theme_color_override("font_color", C_RED)
			err.text = "Не удалось открыть соединение"

func _on_ws_open() -> void:
	L("Соединение открыто")
	net.send_str(0x01, token)

func _on_ws_closed(reason: String) -> void:
	L("Соединение закрыто: " + reason)
	if reconnecting and (st == "connecting" or st == "enter"):
		# попытка переподключения не удалась — пробуем ещё
		_reconnect()
		return
	if st == "world" and not kicked and session_pwd != "" and reconnect_char != 0 and reconnect_n < 8:
		_reconnect()
		return
	if st == "world" or st == "chars" or st == "connecting" or st == "enter":
		skip_autologin = true
		show_login(reason if reason != "" else "Связь с сервером потеряна")

# ================================================================ пакеты
## связь оборвалась (телефон засыпал, сеть моргнула): тихо входим заново тем же героем
func _reconnect() -> void:
	reconnect_n += 1
	if reconnect_n > 8:
		reconnecting = false
		skip_autologin = true
		show_login("Связь с сервером потеряна")
		return
	reconnecting = true
	L("Переподключение, попытка %d" % reconnect_n)
	if is_instance_valid(world):
		world.show_banner("Связь прервана. Переподключение… (%d)" % reconnect_n)
	await get_tree().create_timer(minf(1.0 + reconnect_n, 6.0)).timeout
	if not reconnecting:
		return
	st = "connecting"
	var j: Dictionary = await http(HTTPClient.METHOD_POST, "/api/login", {"login": login_name, "password": session_pwd})
	if not j.get("ok", false) or not j.has("token"):
		if str(j.get("error", "")).begins_with("Нет связи"):
			_reconnect()
		else:
			reconnecting = false
			skip_autologin = true
			show_login(str(j.get("error", "Войдите заново")))
		return
	token = str(j.token)
	if net.open_url(ws_url()) != OK:
		_reconnect()

## приложение свернули и развернули: связь могла умереть, пока телефон спал, — сразу входим заново
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		paused_at = Time.get_ticks_msec()
	elif what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_WM_WINDOW_FOCUS_IN:
		if st == "world" and not kicked and session_pwd != "" and reconnect_char != 0 and not reconnecting:
			var away := Time.get_ticks_msec() - paused_at if paused_at > 0 else 0
			paused_at = 0
			if not net.is_open() or away > 20000:
				L("Приложение развернули (%d с): проверяю связь" % (away / 1000))
				reconnect_n = 0
				net.close_now()
				_reconnect()

## сервер сам закрыл тихую связь (телефон спал): это не изгнание, входим заново
const SOFT_KICKS := ["Нет связи", "Сессия входа устарела, войдите заново", "Слишком много запросов", "Ошибка пакета"]

func _on_packet(op: int, r: StreamPeerBuffer) -> void:
	if op == 0x1F:
		var why := NetS.read_str(r)
		L("Сервер отключил: " + why)
		if st == "world" and session_pwd != "" and reconnect_char != 0 and why in SOFT_KICKS and reconnect_n < 8:
			net.close_now()
			_reconnect()
			return
		kicked = true
		reconnecting = false
		skip_autologin = true
		net.close_now()
		show_login(why)
		return
	if st == "world":
		if is_instance_valid(world):
			world.on_packet(op, r)
		return
	match op:
		0x01:
			L("Авторизация принята")
		0x02:
			chars = []
			var n := r.get_u8()
			for i in n:
				var c := {}
				c.id = r.get_32()
				c.name = NetS.read_str(r)
				c.race = r.get_u8(); c.cls = r.get_u8(); c.sex = r.get_u8()
				c.level = r.get_32()
				c.exp = r.get_64()
				chars.append(c)
			if reconnecting and (st == "connecting" or st == "chars"):
				for c in chars:
					if int(c.id) == reconnect_char:
						selected_char = reconnect_char
						st = "enter"
						net.send_i32(0x05, selected_char)
						return
				reconnecting = false
				show_chars()
				return
			if st == "connecting" or st == "chars":
				show_chars()
		0x03:
			net.send_frame(0x02)
		0x04:
			var why := NetS.read_str(r)
			if is_instance_valid(create_msg):
				create_msg.text = why
		0x05:
			var id := r.get_32()
			enter_world()

# ================================================================ персонажи
func show_chars(create := false) -> void:
	st = "chars"
	var root := new_screen()
	corner_buttons(root)
	var cc := center_in(root)
	var hb: BoxContainer = VBoxContainer.new() if portrait else HBoxContainer.new()
	hb.add_theme_constant_override("separation", 22)
	cc.add_child(hb)
	var left := mk_panel(18)
	left.custom_minimum_size = Vector2(640 if portrait else 420, 380 if portrait else 480)
	hb.add_child(left)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 8)
	left.add_child(lv)
	lv.add_child(mk_label("Ваши персонажи", 24, C_GOLD))
	chars_box = VBoxContainer.new()
	chars_box.add_theme_constant_override("separation", 8)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.custom_minimum_size = Vector2(0, 200 if portrait else 320)
	sc.add_child(chars_box)
	chars_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lv.add_child(sc)
	if chars.size() == 0:
		create = true
	if selected_char == 0 or not chars.any(func(c): return c.id == selected_char):
		selected_char = chars[0].id if chars.size() > 0 else 0
	for c in chars:
		var cid: int = c.id
		var b := mk_btn("%s\nур. %d · %s %s" % [c.name, c.level, RACES[c.race], CLASSES[c.cls]], func():
			selected_char = cid
			show_chars(), 0, 64)
		var ic := hero_tex(int(c.race), int(c.cls))
		if ic != null:
			b.icon = ic
			b.expand_icon = true
			b.add_theme_constant_override("icon_max_width", 52)
			b.add_theme_constant_override("h_separation", 12)
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if cid == selected_char and not create:
			b.add_theme_color_override("font_color", C_GOLD)
		chars_box.add_child(b)
	if chars.size() < 7:
		lv.add_child(mk_btn("Создать персонажа", func(): show_chars(true), 0, 52))
	lv.add_child(mk_btn("Выйти из аккаунта", func():
		skip_autologin = true
		net.close_now()
		show_login(), 0, 46))
	var right := mk_panel(22)
	right.custom_minimum_size = Vector2(640 if portrait else 480, 480)
	hb.add_child(right)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 12)
	right.add_child(rv)
	if create:
		build_create(rv)
	else:
		var cur: Dictionary = {}
		for c in chars:
			if c.id == selected_char:
				cur = c
		rv.add_child(mk_label(str(cur.get("name", "")), 30, C_GOLD, true))
		rv.add_child(mk_label("Уровень %d · %s · %s" % [cur.level, RACES[cur.race], CLASSES[cur.cls]], 18, C_DIM, true))
		var pv := make_hero_view(int(cur.race), int(cur.cls), 250.0)
		rv.add_child(pv)
		var play := mk_btn("Играть", func(): select_char(), 0, 64)
		play.add_theme_font_size_override("font_size", 24)
		rv.add_child(play)
		var cid2: int = cur.id
		rv.add_child(mk_btn("Удалить персонажа", func(): confirm_delete(cid2, str(cur.name)), 0, 46))
	status_lbl = null

func hero_tex(race: int, cls: int) -> Texture2D:
	var path := "res://art/units/c_%d_%d.png" % [clampi(race, 0, 4), clampi(cls, 0, 1)]
	return load(path) if ResourceLoader.exists(path) else null

## Герой на экране выбора: мягкое свечение и тень рисуются на подложке, сам персонаж лежит поверх обычной картинкой
func make_hero_view(race: int, cls: int, min_h: float) -> Control:
	var pv := Control.new()
	pv.custom_minimum_size = Vector2(0, min_h)
	var spr := TextureRect.new()
	spr.texture = hero_tex(race, cls)
	spr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	spr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	spr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spr.set_anchors_preset(Control.PRESET_FULL_RECT)
	spr.offset_top = 6
	spr.offset_bottom = -10
	pv.add_child(spr)
	pv.set_meta("spr", spr)
	pv.draw.connect(func():
		var h := minf(pv.size.y - 16.0, 250.0)
		if h < 40.0:
			return
		var cx := pv.size.x * 0.5
		var foot := pv.size.y - 14.0
		for k in 7:
			pv.draw_circle(Vector2(cx, foot - h * 0.45), h * (0.62 - k * 0.07), Color(0.95, 0.75, 0.35, 0.035))
		pv.draw_set_transform(Vector2(cx, foot), 0.0, Vector2(1.0, 0.28))
		pv.draw_circle(Vector2.ZERO, h * 0.36, Color(0, 0, 0, 0.45))
		pv.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE))
	return pv

func set_hero_view(pv: Control, race: int, cls: int) -> void:
	(pv.get_meta("spr") as TextureRect).texture = hero_tex(race, cls)

func confirm_delete(id: int, name: String) -> void:
	var vb := modal("Удалить персонажа?")
	vb.add_child(mk_label("Персонаж «%s» будет удалён без возможности восстановления." % name, 18, C_TEXT, true))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	vb.add_child(hb)
	var yes := mk_btn("Удалить", func():
		close_modal()
		net.send_i32(0x04, id), 0, 52)
	yes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(yes)
	var no := mk_btn("Отмена", close_modal, 0, 52)
	no.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(no)

func build_create(rv: VBoxContainer) -> void:
	rv.add_child(mk_label("Новый персонаж", 28, C_GOLD, true))
	var pv := make_hero_view(0, 0, 150.0 if portrait else 190.0)
	rv.add_child(pv)
	var name_e := LineEdit.new()
	name_e.placeholder_text = "Имя (3–14 букв или цифр)"
	name_e.max_length = 14
	rv.add_child(name_e)
	var race := OptionButton.new()
	for r in RACES:
		race.add_item(r)
	row(rv, "Раса", race)
	var cls := OptionButton.new()
	for c in CLASSES:
		cls.add_item(c)
	row(rv, "Класс", cls)
	var sex := OptionButton.new()
	for s in SEX:
		sex.add_item(s)
	row(rv, "Пол", sex)
	race.item_selected.connect(func(_i): set_hero_view(pv, race.selected, cls.selected))
	cls.item_selected.connect(func(_i): set_hero_view(pv, race.selected, cls.selected))
	var hint := mk_label("Воин: крепкий боец ближнего боя. Маг: меньше здоровья, но больше силы заклинаний.", 15, C_DIM)
	rv.add_child(hint)
	create_msg = mk_label("", 16, C_RED, true)
	rv.add_child(create_msg)
	rv.add_child(mk_btn("Создать", func():
		var nm := name_e.text.strip_edges()
		if nm.length() < 3:
			create_msg.text = "Имя от 3 символов"
			return
		var w := NetS.W()
		NetS.put_str(w, nm)
		w.put_u8(race.selected)
		w.put_u8(cls.selected)
		w.put_u8(sex.selected)
		net.send_frame(0x03, w.data_array), 0, 56))
	if chars.size() > 0:
		rv.add_child(mk_btn("Назад", func(): show_chars(), 0, 46))

func select_char() -> void:
	if selected_char == 0:
		return
	st = "enter"
	L("Вход в мир, персонаж %d" % selected_char)
	net.send_i32(0x05, selected_char)

func enter_world() -> void:
	if st != "enter":
		return
	var root := new_screen()
	world = WorldS.new()
	root.add_child(world)
	world.setup(self, net)
	st = "world"
	net.send_frame(0x06)
	reconnect_char = selected_char
	reconnect_n = 0
	reconnecting = false
	L("В мире")

func leave_to_chars() -> void:
	# выйти к выбору персонажа: переподключаемся заново (сервер сам закрывает мир при отключении)
	net.close_now()
	st = "connecting"
	var r: Dictionary = await http(HTTPClient.METHOD_POST, "/api/login", {"login": login_name, "password": str(cfg.get_value("auth", "accounts", {}).get(login_name, ""))})
	if r.get("ok", false) and r.has("token"):
		token = str(r.token)
		net.open_url(ws_url())
	else:
		skip_autologin = true
		show_login("Войдите заново")

func logout() -> void:
	skip_autologin = true
	net.send_frame(0x17)
	net.close_now()
	show_login()

# ================================================================ автотест (без экрана)
func run_autotest() -> void:
	var login := "gt%d" % (Time.get_ticks_msec() % 100000)
	var fl := [0]
	var chk := func(ok: bool, msg: String):
		print(("  ok  " if ok else " FAIL ") + msg)
		if not ok:
			fl[0] += 1
	var s: Dictionary = await http(HTTPClient.METHOD_GET, "/api/status")
	chk.call(s.get("ok", false), "статус сервера")
	var m: Dictionary = await http(HTTPClient.METHOD_GET, "/api/manifest")
	chk.call(m.has("files"), "манифест обновлений")
	var rg: Dictionary = await http(HTTPClient.METHOD_POST, "/api/register", {"login": login, "password": "secret12"})
	chk.call(rg.get("ok", false), "регистрация")
	var j: Dictionary = await http(HTTPClient.METHOD_POST, "/api/login", {"login": login, "password": "secret12"})
	chk.call(j.has("token"), "вход, токен")
	token = str(j.get("token", ""))
	login_name = login
	st = "connecting"
	net.open_url(ws_url())
	var t0 := Time.get_ticks_msec()
	while st == "connecting" and Time.get_ticks_msec() - t0 < 4000:
		await get_tree().process_frame
	chk.call(st == "chars", "WebSocket и авторизация")
	var nm := "Tst" + login.substr(2)
	var w := NetS.W()
	NetS.put_str(w, nm)
	w.put_u8(3)
	w.put_u8(0)
	w.put_u8(0)
	net.send_frame(0x03, w.data_array)
	t0 = Time.get_ticks_msec()
	while chars.size() == 0 and Time.get_ticks_msec() - t0 < 3000:
		await get_tree().process_frame
	chk.call(chars.size() == 1, "персонаж создан")
	if chars.size() == 1:
		selected_char = chars[0].id
		st = "chars"
		select_char()
		t0 = Time.get_ticks_msec()
		while st != "world" and Time.get_ticks_msec() - t0 < 3000:
			await get_tree().process_frame
		chk.call(st == "world" and is_instance_valid(world), "вход в мир")
		await get_tree().create_timer(2.0).timeout
		chk.call(world.ents.has(world.me_id) and world.me_id != 0, "свой персонаж получен")
		var mobs := 0
		for id in world.ents:
			if world.ents[id].type == 1:
				mobs += 1
		chk.call(mobs > 0, "монстры видны: %d" % mobs)
		var npcs := 0
		for id in world.ents:
			if world.ents[id].type == 2:
				npcs += 1
		chk.call(npcs == 7, "жители деревни и вывеска Neff видны: %d" % npcs)
		chk.call(world.defs.size() > 10 and world.inv.items.size() >= 3, "сумка получена: %d предметов" % world.inv.items.size())
		chk.call(world.skills.size() > 0 and world.skill_btns.size() > 0, "панель умений: %d" % world.skill_btns.size())
		world.show_inventory()
		await get_tree().process_frame
		chk.call(overlay.get_child_count() > 0, "окно сумки открывается")
		world._close_modal()
		var me: Dictionary = world.ents[world.me_id]
		var p0 := Vector2(me.x, me.y)
		var w2 := NetS.W()
		w2.put_float(p0.x + 150)
		w2.put_float(p0.y)
		net.send_frame(0x10, w2.data_array)
		await get_tree().create_timer(1.5).timeout
		me = world.ents[world.me_id]
		chk.call(Vector2(me.x, me.y).distance_to(p0) > 40.0, "движение: %.0f" % Vector2(me.x, me.y).distance_to(p0))
		var cw := NetS.W()
		cw.put_u8(0)
		NetS.put_str(cw, "Привет, мир!")
		net.send_frame(0x13, cw.data_array)
		await get_tree().create_timer(0.8).timeout
		chk.call(world.chat_log.get_parsed_text().contains("Привет, мир!"), "чат: сообщение вернулось")
		world.do_attack()
		await get_tree().create_timer(0.5).timeout
		chk.call(true, "атака отправлена")
	print("AUTOTEST ", "OK" if fl[0] == 0 else "FAILED (%d)" % fl[0])
	get_tree().quit(0 if fl[0] == 0 else 1)
