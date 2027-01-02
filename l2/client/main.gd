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
	lg.texture = load("res://art/brand/logo_bm.webp")
	lg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	lg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	lg.custom_minimum_size = Vector2(0, 300 if portrait else 230)
	parent.add_child(lg)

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
	var p := frame_box(22.0)
	p.custom_minimum_size = Vector2(620, 0)
	cc.add_child(p)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	p.add_child(vb)
	vb.add_child(mk_label(title, 26, C_GOLD, true))
	return vb

## Большое резное окно на весь экран: заголовок, чипы справа, кнопка закрытия, тёмный фон с замком.
## Возвращает тело окна; win_head — строка справа в шапке, куда можно добавить плашки.
var win_head: HBoxContainer
func big_window(title: String, sub := "", on_close := Callable()) -> VBoxContainer:
	for c in overlay.get_children():
		c.queue_free()
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.66)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.add_child(dim)
	overlay.mouse_filter = Control.MOUSE_FILTER_PASS
	var vp := get_viewport_rect().size
	var cc := center_in(dim)
	var p := PanelContainer.new()
	var sb := nine("panel", 0.3, 114, 114, 114, 114, Color.WHITE, true)
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 16
	sb.content_margin_bottom = 18
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = vp - Vector2(16, 16) if portrait else vp - Vector2(28, 20)
	p.clip_contents = true
	cc.add_child(p)
	var bg := TextureRect.new()
	bg.texture = load("res://art/brand/win_bg.jpg")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(bg)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 8)
	p.add_child(outer)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	outer.add_child(head)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 0)
	head.add_child(tv)
	var tl := flat_label(title, 30 if not portrait else 26, Color("f3e3b0"))
	tl.add_theme_font_size_override("font_size", 30 if not portrait else 26)
	tv.add_child(tl)
	if sub != "":
		tv.add_child(flat_label(sub, 16, C_GOLD))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	win_head = HBoxContainer.new()
	win_head.add_theme_constant_override("separation", 8)
	head.add_child(win_head)
	head.add_child(close_btn(on_close if on_close.is_valid() else close_modal))
	var ln := ColorRect.new()
	ln.color = Color(C_GOLD, 0.55)
	ln.custom_minimum_size = Vector2(0, 2)
	outer.add_child(ln)
	var body := VBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	outer.add_child(body)
	return body

## Квадратная резная кнопка с крестом
var server_rates := "x1"
var server_drop := "x1"

## Крупная карточка раздела: значок, заголовок, пояснение
func big_card(title: String, sub: String, icon: Control, cb: Callable, minh := 190.0) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, minh)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.size_flags_vertical = Control.SIZE_EXPAND_FILL
	b.focus_mode = Control.FOCUS_NONE
	for sn in ["normal", "hover", "pressed", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.03, 0.025, 0.025, 0.93) if sn != "hover" else Color(0.07, 0.055, 0.04, 0.95)
		sb.border_color = Color(C_GOLD, 0.55 if sn != "hover" else 0.95)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(8)
		b.add_theme_stylebox_override(sn, sb)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.pressed.connect(cb)
	var mc := MarginContainer.new()
	mc.set_anchors_preset(Control.PRESET_FULL_RECT)
	mc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k in ["left", "right", "top", "bottom"]:
		mc.add_theme_constant_override("margin_" + k, 12)
	b.add_child(mc)
	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 2)
	mc.add_child(vb)
	var ic := CenterContainer.new()
	ic.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ic.add_child(icon)
	vb.add_child(ic)
	var t := flat_label(title, 28, Color("f3e3b0"))
	vb.add_child(t)
	var sl := flat_label(sub, 15, Color("c9b98a"))
	sl.clip_text = true
	sl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	vb.add_child(sl)
	return b

## Плитка: значок сверху, подпись снизу, резная плашка
func tile_btn(text: String, icon: Control, cb: Callable, minsize := Vector2(0, 98), fs := 15) -> Button:
	var b := Button.new()
	b.custom_minimum_size = minsize
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.focus_mode = Control.FOCUS_NONE
	var n := "normal"
	for sn in ["normal", "hover", "pressed", "disabled"]:
		var md := Color(0.86, 0.84, 0.84)
		if sn == "hover":
			md = Color(1.12, 1.06, 1.0)
		elif sn == "pressed":
			md = Color(0.62, 0.6, 0.6)
		elif sn == "disabled":
			md = Color(0.5, 0.5, 0.5, 0.7)
		b.add_theme_stylebox_override(sn, nine("btn", 0.5, 34, 18, 34, 18, md))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.pressed.connect(cb)
	var mc := MarginContainer.new()
	mc.set_anchors_preset(Control.PRESET_FULL_RECT)
	mc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k in ["left", "right"]:
		mc.add_theme_constant_override("margin_" + k, 4)
	mc.add_theme_constant_override("margin_top", 8)
	mc.add_theme_constant_override("margin_bottom", 6)
	b.add_child(mc)
	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 4)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mc.add_child(vb)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vb.add_child(icon)
	var l := flat_label(text, fs, C_TEXT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	vb.add_child(l)
	return b

## Вкладка: активная — золотая плашка, остальные тёмные
func tab_style(b: Button, active: bool, fs := 18) -> void:
	for sn in ["normal", "hover", "pressed", "disabled"]:
		var md := Color(0.86, 0.84, 0.84)
		if sn == "hover":
			md = Color(1.12, 1.06, 1.0)
		elif sn == "pressed":
			md = Color(0.62, 0.6, 0.6)
		var sb: StyleBoxTexture
		if active:
			sb = nine("gold", 0.34, 125, 36, 125, 36, Color(1.0, 0.96, 0.9) if sn != "pressed" else Color(0.75, 0.7, 0.66))
			sb.content_margin_left = 24
			sb.content_margin_right = 24
		else:
			sb = nine("btn", 0.55, 34, 18, 34, 18, md)
			sb.content_margin_left = 14
			sb.content_margin_right = 14
		b.add_theme_stylebox_override(sn, sb)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_font_size_override("font_size", fs)
	var fc := Color("3a1c06") if active else C_TEXT
	for k in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(k, fc)
	b.focus_mode = Control.FOCUS_NONE

func close_btn(cb: Callable) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(56, 48)
	style_dark_btn(b)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	var x := Control.new()
	x.set_anchors_preset(Control.PRESET_FULL_RECT)
	x.mouse_filter = Control.MOUSE_FILTER_IGNORE
	x.draw.connect(func():
		var c := x.size * 0.5
		var d := 9.0
		x.draw_line(c + Vector2(-d, -d), c + Vector2(d, d), Color("f3e3b0"), 3.0, true)
		x.draw_line(c + Vector2(-d, d), c + Vector2(d, -d), Color("f3e3b0"), 3.0, true))
	b.add_child(x)
	return b

## Плашка в шапке окна: монета (по желанию) и текст
func head_chip(text: String, coin := true, col := Color("f3e3b0")) -> PanelContainer:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.04, 0.035, 0.92)
	sb.border_color = C_LINE
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(22)
	sb.content_margin_left = 12
	sb.content_margin_right = 16
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	pc.add_theme_stylebox_override("panel", sb)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	pc.add_child(hb)
	if coin:
		var cn := Control.new()
		cn.custom_minimum_size = Vector2(24, 24)
		cn.draw.connect(func():
			cn.draw_circle(Vector2(12, 12), 11, Color("a8761e"))
			cn.draw_circle(Vector2(12, 12), 9, Color("f0c23e"))
			cn.draw_arc(Vector2(12, 12), 6, 0.4, 5.4, 16, Color("b8861f"), 2.0))
		hb.add_child(cn)
	var l := flat_label(text, 22, col)
	l.add_theme_font_size_override("font_size", 22)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(l)
	return pc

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
func http(method: int, path: String, body = null, raw := false, prog := Callable()) -> Dictionary:
	var r := HTTPRequest.new()
	# обычные запросы живут 20 секунд; большие файлы качаются без общего лимита,
	# но обрываются, если 25 секунд подряд не пришло ни байта
	r.timeout = 0.0 if prog.is_valid() else 20.0
	r.accept_gzip = false
	add_child(r)
	var headers := PackedStringArray(["Content-Type: application/json"])
	var data := "" if body == null else JSON.stringify(body)
	var e := r.request(base + path, headers, method, data)
	if e != OK:
		r.queue_free()
		return {"ok": false, "error": "Нет связи с сервером (код %d)" % e}
	var res: Array
	if prog.is_valid():
		var fin := [false, []]
		r.request_completed.connect(func(a, b, c, d):
			fin[0] = true
			fin[1] = [a, b, c, d])
		var last := -1
		var stall := 0.0
		while not fin[0]:
			await get_tree().create_timer(0.4).timeout
			if not is_instance_valid(r):
				return {"ok": false, "error": "Нет связи с сервером"}
			var got: int = r.get_downloaded_bytes()
			if got != last:
				last = got
				stall = 0.0
			else:
				stall += 0.4
			prog.call(got)
			if stall > 25.0:
				r.cancel_request()
				r.queue_free()
				return {"ok": false, "error": "Нет связи с сервером", "_res": -1}
		res = fin[1]
	else:
		res = await r.request_completed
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
	entry_bg(root, 0.1)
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
		var base_done := done
		var res: Dictionary = {}
		for attempt in 4:
			res = await http(HTTPClient.METHOD_GET, "/updates/" + rel.uri_encode(), null, true, func(got: int):
				if is_instance_valid(bar):
					bar.value = base_done + float(got)
					lbl.text = "Обновление: %s / %s МБ" % [mb(base_done + float(got)), mb(total)])
			if not is_instance_valid(lbl):
				return
			if res.get("ok", false) and res.bytes.size() == int(f.size):
				break
			res = {"ok": false}
			L("Загрузка %s: попытка %d не удалась" % [rel, attempt + 1])
			lbl.text = "Связь прервалась, пробую ещё раз…"
			await get_tree().create_timer(1.5).timeout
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
# ================================================================ вход и выбор героя: общий стиль
const C_LINE := Color("8a6a2c")
const C_INK := Color(0.045, 0.036, 0.03, 0.92)
const C_HP := Color("b3262b")
const C_MPC := Color("2f6fc4")
const C_XP := Color("8a6bd6")

## Фон со сценой, затемнение и виньетка
func entry_bg(root: Control, dim := 0.32) -> void:
	var t := TextureRect.new()
	t.texture = load("res://art/brand/login_bg_p.jpg" if portrait else "res://art/brand/login_bg.jpg")
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	t.set_anchors_preset(Control.PRESET_FULL_RECT)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(t)
	var sh := ColorRect.new()
	sh.color = Color(0.02, 0.012, 0.01, dim)
	sh.set_anchors_preset(Control.PRESET_FULL_RECT)
	sh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(sh)
	var vg := TextureRect.new()
	var gt := GradientTexture2D.new()
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 1.0)
	var gr := Gradient.new()
	gr.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0.05), Color(0, 0, 0, 0.7)])
	gr.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	gt.gradient = gr
	gt.width = 256
	gt.height = 256
	vg.texture = gt
	vg.stretch_mode = TextureRect.STRETCH_SCALE
	vg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vg.set_anchors_preset(Control.PRESET_FULL_RECT)
	vg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(vg)

func dark_style(bg: Color, border: Color, bw := 2, r := 3) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_border_width_all(bw)
	sb.border_color = border
	sb.set_corner_radius_all(r)
	return sb

## Картинка интерфейса из art/ui, заранее уменьшенная до нужного размера
func ui_tex(name: String, sc := 1.0) -> Texture2D:
	var key := "ui%s@%s" % [name, str(sc)]
	if _skins.has(key):
		return _skins[key]
	var img: Image = (load("res://art/ui/%s.png" % name) as Texture2D).get_image()
	if sc != 1.0:
		img.resize(maxi(2, roundi(img.get_width() * sc)), maxi(2, roundi(img.get_height() * sc)), Image.INTERPOLATE_LANCZOS)
	var t := ImageTexture.create_from_image(img)
	_skins[key] = t
	return t

## Девятипятнашка из резной картинки: поля l,t,r,b заданы в пикселях оригинала
func nine(name: String, sc: float, l: float, t: float, r: float, b: float, mod := Color.WHITE, tile := false) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = ui_tex(name, sc)
	sb.texture_margin_left = l * sc
	sb.texture_margin_top = t * sc
	sb.texture_margin_right = r * sc
	sb.texture_margin_bottom = b * sc
	sb.modulate_color = mod
	if tile:
		sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
		sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
	return sb

## Тёмная резная рамка с рубиновыми уголками
func frame_box(pad := 20.0, crest := false) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := nine("panel", 0.5, 114, 114, 114, 114, Color.WHITE, true)
	var m := maxf(pad, 34.0)
	sb.content_margin_left = m
	sb.content_margin_right = m
	sb.content_margin_top = m + (10.0 if crest else 0.0)
	sb.content_margin_bottom = m
	p.add_theme_stylebox_override("panel", sb)
	if crest:
		p.draw.connect(func():
			var ct := ui_tex("crest", 0.85)
			p.draw_texture(ct, Vector2((p.size.x - ct.get_width()) * 0.5, -33.0)))
	return p

## Высокая панель с рунами (список аккаунтов)
func rune_box() -> PanelContainer:
	var p := PanelContainer.new()
	var sb := nine("left", 1.0, 40, 71, 40, 139, Color.WHITE)
	sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
	sb.content_margin_left = 50.0
	sb.content_margin_right = 50.0
	sb.content_margin_top = 84.0
	sb.content_margin_bottom = 104.0
	p.add_theme_stylebox_override("panel", sb)
	return p

func icon_ctl(kind: String, sz := 26.0, col := C_GOLD) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(sz, sz)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.set_meta("kind", kind)
	c.set_meta("col", col)
	c.draw.connect(func(): _draw_icon(c, str(c.get_meta("kind")), c.get_meta("col")))
	return c

func _draw_icon(c: Control, kind: String, col: Color) -> void:
	var s := minf(c.size.x, c.size.y)
	if s <= 1.0:
		return
	var o := (c.size - Vector2(s, s)) * 0.5
	var u := s / 24.0
	var w := maxf(1.6, 1.9 * u)
	var P := func(x: float, y: float) -> Vector2: return o + Vector2(x, y) * u
	match kind:
		"user":
			c.draw_arc(P.call(12, 8), 4.2 * u, 0, TAU, 24, col, w)
			c.draw_arc(P.call(12, 21), 8.0 * u, PI + 0.35, TAU - 0.35, 16, col, w)
		"users":
			c.draw_arc(P.call(9, 8), 3.6 * u, 0, TAU, 24, col, w)
			c.draw_arc(P.call(9, 20), 7.0 * u, PI + 0.35, TAU - 0.35, 16, col, w)
			c.draw_arc(P.call(17, 9), 3.0 * u, 0, TAU, 20, col, w)
			c.draw_arc(P.call(18, 19), 5.0 * u, PI + 0.5, TAU - 0.2, 12, col, w)
		"lock":
			c.draw_rect(Rect2(P.call(5, 11), Vector2(14, 10) * u), col, false, w)
			c.draw_arc(P.call(12, 11), 4.5 * u, PI, TAU, 16, col, w)
			c.draw_circle(P.call(12, 16), 1.4 * u, col)
		"eye", "eyeoff":
			var up := PackedVector2Array()
			var lo := PackedVector2Array()
			for i in 17:
				var x := 2.0 + 20.0 * float(i) / 16.0
				var yy := 6.0 * sqrt(maxf(0.0, 1.0 - pow((x - 12.0) / 10.0, 2.0)))
				up.append(P.call(x, 12.0 - yy))
				lo.append(P.call(x, 12.0 + yy))
			c.draw_polyline(up, col, w)
			c.draw_polyline(lo, col, w)
			c.draw_arc(P.call(12, 12), 3.2 * u, 0, TAU, 20, col, w)
			if kind == "eyeoff":
				c.draw_line(P.call(4, 20), P.call(20, 4), col, w)
		"trash":
			c.draw_line(P.call(5, 7), P.call(19, 7), col, w)
			c.draw_polyline(PackedVector2Array([P.call(9, 7), P.call(9, 4.5), P.call(15, 4.5), P.call(15, 7)]), col, w)
			c.draw_polyline(PackedVector2Array([P.call(6.5, 7), P.call(7.5, 20), P.call(16.5, 20), P.call(17.5, 7)]), col, w)
			c.draw_line(P.call(10, 10), P.call(10, 17), col, w)
			c.draw_line(P.call(14, 10), P.call(14, 17), col, w)
		"refresh":
			c.draw_arc(P.call(12, 12), 7.0 * u, 0.7, 5.6, 24, col, w)
			var e: Vector2 = P.call(12.0 + 7.0 * cos(5.6), 12.0 + 7.0 * sin(5.6))
			c.draw_line(e, e + Vector2(-1.0, -5.0) * u, col, w)
			c.draw_line(e, e + Vector2(4.6, -1.6) * u, col, w)
		"gear":
			c.draw_arc(P.call(12, 12), 3.2 * u, 0, TAU, 20, col, w)
			c.draw_arc(P.call(12, 12), 7.0 * u, 0, TAU, 28, col, w)
			for k in 8:
				var a := TAU * float(k) / 8.0
				c.draw_line(P.call(12.0 + 7.0 * cos(a), 12.0 + 7.0 * sin(a)), P.call(12.0 + 10.0 * cos(a), 12.0 + 10.0 * sin(a)), col, w * 1.3)
		"help":
			c.draw_arc(P.call(12, 12), 9.5 * u, 0, TAU, 32, col, w)
			c.draw_string(font("bold"), o + Vector2(0.0, 17.5 * u), "?", HORIZONTAL_ALIGNMENT_CENTER, s, int(16.0 * u), col)
		"exit":
			c.draw_polyline(PackedVector2Array([P.call(10, 4), P.call(4, 4), P.call(4, 20), P.call(10, 20)]), col, w)
			c.draw_line(P.call(9, 12), P.call(20, 12), col, w)
			c.draw_polyline(PackedVector2Array([P.call(16, 8), P.call(20, 12), P.call(16, 16)]), col, w)
		"download":
			c.draw_line(P.call(12, 4), P.call(12, 15), col, w)
			c.draw_polyline(PackedVector2Array([P.call(7, 10.5), P.call(12, 15.5), P.call(17, 10.5)]), col, w)
			c.draw_polyline(PackedVector2Array([P.call(4, 17), P.call(4, 20), P.call(20, 20), P.call(20, 17)]), col, w)

func style_dark_btn(b: Button, fs := 22) -> void:
	b.add_theme_stylebox_override("normal", nine("btn", 0.85, 34, 18, 34, 18, Color(0.86, 0.84, 0.84)))
	b.add_theme_stylebox_override("hover", nine("btn", 0.85, 34, 18, 34, 18, Color(1.12, 1.06, 1.0)))
	b.add_theme_stylebox_override("pressed", nine("btn", 0.85, 34, 18, 34, 18, Color(0.62, 0.6, 0.6)))
	b.add_theme_stylebox_override("disabled", nine("btn", 0.85, 34, 18, 34, 18, Color(0.5, 0.5, 0.5, 0.7)))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_font_size_override("font_size", fs)
	b.add_theme_color_override("font_color", C_TEXT)

func dark_btn(text: String, cb: Callable, minh := 58, fs := 22) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, minh)
	style_dark_btn(b, fs)
	b.pressed.connect(cb)
	return b

## Кнопка меню с рисованным значком слева
func side_btn(icon: String, text: String, cb: Callable) -> Button:
	var b := dark_btn(text, cb, 66, 22)
	var ic := icon_ctl(icon, 28.0)
	b.add_child(ic)
	_pin_icon(ic, 18.0, 28.0, false)
	return b

## Значок внутри кнопки: по вертикали в центре, по горизонтали слева (x) или по центру
func _pin_icon(ic: Control, x: float, sz: float, centered: bool) -> void:
	ic.anchor_top = 0.5
	ic.anchor_bottom = 0.5
	ic.offset_top = -sz * 0.5
	ic.offset_bottom = sz * 0.5
	if centered:
		ic.anchor_left = 0.5
		ic.anchor_right = 0.5
		ic.offset_left = -sz * 0.5
		ic.offset_right = sz * 0.5
	else:
		ic.anchor_left = 0.0
		ic.anchor_right = 0.0
		ic.offset_left = x
		ic.offset_right = x + sz

func gold_btn(text: String, cb: Callable, minh := 72, fs := 32) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, minh)
	b.add_theme_stylebox_override("normal", nine("gold", 0.68, 125, 36, 125, 36, Color(0.93, 0.9, 0.88)))
	b.add_theme_stylebox_override("hover", nine("gold", 0.68, 125, 36, 125, 36, Color(1.15, 1.1, 1.05)))
	b.add_theme_stylebox_override("pressed", nine("gold", 0.68, 125, 36, 125, 36, Color(0.7, 0.66, 0.64)))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_font_override("font", font("head"))
	b.add_theme_font_size_override("font_size", fs)
	for k in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(k, Color("fff3d6"))
	b.add_theme_color_override("font_outline_color", Color("4a1c06"))
	b.add_theme_constant_override("outline_size", 7)
	b.pressed.connect(cb)
	return b

## Поле ввода со значком слева (и «глазом» для пароля)
func field_box(icon: String, le: LineEdit, eye := false) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := nine("field", 0.66, 50, 26, 50, 26)
	sb.content_margin_left = 30
	sb.content_margin_right = 24
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	p.add_theme_stylebox_override("panel", sb)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	p.add_child(hb)
	hb.add_child(icon_ctl(icon, 28.0))
	var e := StyleBoxEmpty.new()
	e.set_content_margin_all(6)
	le.add_theme_stylebox_override("normal", e)
	le.add_theme_stylebox_override("focus", e)
	le.add_theme_font_size_override("font_size", 24)
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	le.custom_minimum_size = Vector2(0, 48)
	hb.add_child(le)
	if eye:
		var eb := Button.new()
		eb.flat = true
		eb.focus_mode = Control.FOCUS_NONE
		eb.custom_minimum_size = Vector2(48, 48)
		var ic := icon_ctl("eye", 28.0)
		eb.add_child(ic)
		_pin_icon(ic, 0.0, 28.0, true)
		eb.pressed.connect(func():
			le.secret = not le.secret
			ic.set_meta("kind", "eye" if le.secret else "eyeoff")
			ic.queue_redraw())
		hb.add_child(eb)
	return p

## Квадратик-галочка в золотой рамке
func check_icon(on: bool) -> Texture2D:
	var key := "chk" + str(on)
	if _skins.has(key):
		return _skins[key]
	var img: Image = ui_tex("chk", 0.85).get_image()
	var n := img.get_width()
	if on:
		var gold := Color("ffd76a")
		var pts := [Vector2(0.24, 0.52), Vector2(0.43, 0.72), Vector2(0.78, 0.28)]
		for q in 2:
			var a: Vector2 = pts[q] * n
			var b: Vector2 = pts[q + 1] * n
			for t in 40:
				var c := a.lerp(b, float(t) / 39.0)
				for dx in range(-1, 2):
					for dy in range(-1, 2):
						var x := int(c.x) + dx
						var y := int(c.y) + dy
						if x >= 0 and y >= 0 and x < n and y < img.get_height():
							img.set_pixel(x, y, gold)
	var tex := ImageTexture.create_from_image(img)
	_skins[key] = tex
	return tex

func line_sep() -> ColorRect:
	var l := ColorRect.new()
	l.color = Color(0.54, 0.42, 0.17, 0.55)
	l.custom_minimum_size = Vector2(0, 2)
	return l

func flat_label(text: String, size := 18, col := C_TEXT) -> Label:
	var l := mk_label(text, size, col)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func avatar_ctl(letter: String, sz := 60.0, ring := C_GOLD) -> Control:
	var a := Control.new()
	a.custom_minimum_size = Vector2(sz, sz)
	a.mouse_filter = Control.MOUSE_FILTER_IGNORE
	a.draw.connect(func():
		var c := a.size * 0.5
		var r := minf(a.size.x, a.size.y) * 0.5 - 3.0
		a.draw_circle(c, r, Color(0.12, 0.085, 0.04))
		a.draw_arc(c, r, 0, TAU, 40, ring, 3.0)
		a.draw_arc(c, r - 5.0, 0, TAU, 40, Color(ring, 0.35), 1.5)
		var f := font("bold")
		var fs := int(r * 1.05)
		var tw := f.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		a.draw_string(f, Vector2(c.x - tw * 0.5, c.y + fs * 0.35), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, C_GOLD))
	return a

## Строка сохранённого аккаунта: выбрать / удалить
func account_row(key: String, selected: bool, has_pw: bool, rates: String, on_pick: Callable, on_del: Callable) -> Control:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 92)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var edge := C_GOLD if selected else Color(0.3, 0.24, 0.14)
	b.add_theme_stylebox_override("normal", dark_style(Color(0.075, 0.058, 0.043, 0.95), edge, 2 if selected else 1))
	b.add_theme_stylebox_override("hover", dark_style(Color(0.13, 0.10, 0.07, 0.97), C_GOLD))
	b.add_theme_stylebox_override("pressed", dark_style(Color(0.04, 0.03, 0.02, 0.98), C_GOLD))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.pressed.connect(on_pick)
	var mc := MarginContainer.new()
	mc.set_anchors_preset(Control.PRESET_FULL_RECT)
	mc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for m in ["left", "right", "top", "bottom"]:
		mc.add_theme_constant_override("margin_" + m, 12)
	b.add_child(mc)
	var row_h := HBoxContainer.new()
	row_h.add_theme_constant_override("separation", 12)
	row_h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mc.add_child(row_h)
	row_h.add_child(avatar_ctl(key.substr(0, 1).to_upper(), 58.0, C_GOLD if selected else Color("6b5424")))
	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var nm := flat_label(key, 24, C_TEXT)
	nm.clip_text = true
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_child(nm)
	vb.add_child(flat_label(rates, 16, Color("b59b5a")))
	row_h.add_child(vb)
	if has_pw:
		row_h.add_child(icon_ctl("lock", 24.0, Color("b59b5a")))
	hb.add_child(b)
	var d := Button.new()
	d.custom_minimum_size = Vector2(70, 92)
	d.add_theme_stylebox_override("normal", dark_style(Color(0.075, 0.058, 0.043, 0.95), Color(0.3, 0.24, 0.14), 1))
	d.add_theme_stylebox_override("hover", dark_style(Color(0.2, 0.08, 0.06, 0.97), C_RED))
	d.add_theme_stylebox_override("pressed", dark_style(Color(0.1, 0.03, 0.02, 0.98), C_RED))
	d.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	d.pressed.connect(on_del)
	var ti := icon_ctl("trash", 30.0, Color("b59b5a"))
	d.add_child(ti)
	_pin_icon(ti, 0.0, 30.0, true)
	hb.add_child(d)
	return hb

func show_updates() -> void:
	var vb := modal("Обновления")
	vb.add_child(mk_label("Версия игры: %s" % VERSION, 18, C_TEXT, true))
	var have := int(Engine.get_meta("native_build", -1))
	if have >= 0:
		vb.add_child(mk_label("Сборка приложения: %d" % have, 16, C_DIM, true))
	vb.add_child(mk_label("Игра сама обновляется при запуске. Можно проверить прямо сейчас.", 17, C_TEXT, true))
	vb.add_child(mk_btn("Проверить обновления", func():
		close_modal()
		show_loader(), 0, 56))
	vb.add_child(mk_btn("Закрыть", close_modal, 0, 48))

func show_support() -> void:
	var vb := modal("Техническая поддержка")
	vb.add_child(mk_label("Если что-то не работает, напишите в Telegram: @AlexAmbrela.\nУкажите, где играете (браузер или Android), что произошло, и приложите снимок экрана.", 18, C_TEXT, true))
	vb.add_child(mk_btn("Диагностика устройства", func():
		close_modal()
		show_diag(), 0, 52))
	vb.add_child(mk_btn("Закрыть", close_modal, 0, 48))

func show_login(msg := "") -> void:
	st = "login"
	net.close_now()
	var root := new_screen()
	entry_bg(root, 0.08)
	var accs: Dictionary = cfg.get_value("auth", "accounts", {})
	var user := LineEdit.new()
	var pw := LineEdit.new()
	var rem := CheckBox.new()
	var auto := CheckBox.new()
	var err := mk_label(msg, 18, C_RED, true)
	var reg := [false]
	var rates := ["Опыт ×10"]
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for m in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + m, 24 if portrait else 30)
	margin.add_theme_constant_override("margin_top", 18 if portrait else 24)
	margin.add_theme_constant_override("margin_bottom", 18 if portrait else 24)
	root.add_child(margin)
	var cols: BoxContainer = VBoxContainer.new() if portrait else HBoxContainer.new()
	cols.add_theme_constant_override("separation", 16 if portrait else 26)
	margin.add_child(cols)

	# --- сохранённые аккаунты
	var acc_panel: PanelContainer = frame_box(16.0) if portrait else rune_box()
	acc_panel.custom_minimum_size = Vector2(0, 230) if portrait else Vector2(350, 0)
	acc_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var av := VBoxContainer.new()
	av.add_theme_constant_override("separation", 10)
	acc_panel.add_child(av)
	var ah := HBoxContainer.new()
	ah.add_theme_constant_override("separation", 10)
	ah.add_child(icon_ctl("users", 30.0))
	var ahl := mk_label("Аккаунты", 24, C_GOLD)
	ahl.autowrap_mode = TextServer.AUTOWRAP_OFF
	ah.add_child(ahl)
	av.add_child(ah)
	av.add_child(line_sep())
	var asc := ScrollContainer.new()
	asc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	asc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	av.add_child(asc)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 10)
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	asc.add_child(rows)
	var rf := [Callable()]   # в массиве, чтобы функция могла вызывать саму себя
	rf[0] = func():
		for c in rows.get_children():
			c.queue_free()
		var a: Dictionary = cfg.get_value("auth", "accounts", {})
		if a.size() == 0:
			rows.add_child(mk_label("Сохранённых аккаунтов пока нет. Отметьте «Запомнить пароль», и аккаунт появится здесь.", 16, C_DIM))
		for k in a.keys():
			var key: String = k
			rows.add_child(account_row(key, key == user.text, true, rates[0], func():
				user.text = key
				pw.text = str(a[key])
				rem.button_pressed = true
				rf[0].call(), func():
				var a2: Dictionary = cfg.get_value("auth", "accounts", {})
				a2.erase(key)
				cfg.set_value("auth", "accounts", a2)
				save_cfg()
				if user.text == key:
					pw.text = ""
				rf[0].call()))

	# --- центр: логотип и форма
	var center := VBoxContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.add_theme_constant_override("separation", 6)
	var lg := TextureRect.new()
	lg.texture = load("res://art/brand/logo_bm.webp")
	lg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	lg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	lg.custom_minimum_size = Vector2(0, 300 if portrait else 176)
	center.add_child(lg)
	var form := frame_box(22.0, true)
	form.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	center.add_child(form)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	form.add_child(vb)
	var info := mk_label("Сервер: …", 17, C_DIM, true)
	vb.add_child(info)
	user.placeholder_text = "Логин"
	user.max_length = 20
	user.text = str(cfg.get_value("auth", "last", ""))
	vb.add_child(field_box("user", user))
	pw.placeholder_text = "Пароль"
	pw.secret = true
	pw.max_length = 40
	var last: String = user.text
	if accs.has(last):
		pw.text = str(accs[last])
	vb.add_child(field_box("lock", pw, true))
	var ch := HBoxContainer.new()
	ch.add_theme_constant_override("separation", 18)
	rem.text = "Запомнить пароль"
	rem.button_pressed = bool(cfg.get_value("auth", "remember", false))
	auto.text = "Входить автоматически"
	auto.button_pressed = bool(cfg.get_value("auth", "auto", false))
	for cb in [rem, auto]:
		cb.add_theme_font_size_override("font_size", 17)
		for sn in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
			cb.add_theme_stylebox_override(sn, StyleBoxEmpty.new())
		cb.add_theme_icon_override("unchecked", check_icon(false))
		cb.add_theme_icon_override("checked", check_icon(true))
		cb.add_theme_constant_override("h_separation", 10)
		ch.add_child(cb)
	vb.add_child(ch)
	# автовход с отсчётом
	var auto_row := HBoxContainer.new()
	auto_row.add_theme_constant_override("separation", 12)
	auto_row.visible = false
	var avb := VBoxContainer.new()
	avb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	avb.alignment = BoxContainer.ALIGNMENT_CENTER
	var auto_lbl := mk_label("", 18, C_TEXT)
	auto_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	avb.add_child(auto_lbl)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.custom_minimum_size = Vector2(0, 10)
	bar.add_theme_stylebox_override("background", dark_style(Color(0.02, 0.016, 0.012, 0.95), Color(0.3, 0.24, 0.14), 1, 3))
	var fl := StyleBoxFlat.new()
	fl.bg_color = C_GOLD
	fl.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("fill", fl)
	avb.add_child(bar)
	auto_row.add_child(avb)
	var cancel := dark_btn("Отмена", func(): pass, 52, 20)
	cancel.custom_minimum_size = Vector2(130, 52)
	auto_row.add_child(cancel)
	vb.add_child(auto_row)
	vb.add_child(err)
	var go := func(register: bool):
		var lgn := user.text.strip_edges()
		var pwd := pw.text
		if lgn.length() < 3 or pwd.length() < 6:
			err.text = "Логин от 3 символов, пароль от 6"
			return
		err.text = ""
		cfg.set_value("auth", "remember", rem.button_pressed)
		cfg.set_value("auth", "auto", auto.button_pressed)
		cfg.set_value("auth", "last", lgn)
		var a: Dictionary = cfg.get_value("auth", "accounts", {})
		if rem.button_pressed:
			a[lgn] = pwd
		else:
			a.erase(lgn)
		cfg.set_value("auth", "accounts", a)
		save_cfg()
		do_login(lgn, pwd, register, err)
	var enter := gold_btn("Войти", func(): go.call(reg[0]), 72, 32)
	vb.add_child(enter)
	var links := HBoxContainer.new()
	links.alignment = BoxContainer.ALIGNMENT_CENTER
	links.add_theme_constant_override("separation", 18)
	var l_new := LinkButton.new()
	l_new.text = "Новый аккаунт"
	var l_forgot := LinkButton.new()
	l_forgot.text = "Забыли пароль?"
	for lb in [l_new, l_forgot]:
		lb.add_theme_font_size_override("font_size", 19)
		lb.add_theme_color_override("font_color", Color("d8b868"))
		lb.add_theme_color_override("font_hover_color", Color.WHITE)
		lb.focus_mode = Control.FOCUS_NONE
	l_new.pressed.connect(func():
		reg[0] = not reg[0]
		enter.text = "Создать аккаунт" if reg[0] else "Войти"
		l_new.text = "Уже есть аккаунт" if reg[0] else "Новый аккаунт"
		err.add_theme_color_override("font_color", C_TEAL)
		err.text = "Придумайте логин и пароль (от 6 символов) и нажмите «Создать аккаунт»" if reg[0] else "")
	l_forgot.pressed.connect(func(): show_message("Забыли пароль?", "Пароль сбрасывает администратор. Напишите в Telegram @AlexAmbrela: логин и имя вашего героя."))
	links.add_child(l_new)
	links.add_child(mk_label("·", 20, C_DIM))
	links.add_child(l_forgot)
	vb.add_child(links)
	pw.text_submitted.connect(func(_t): go.call(reg[0]))

	# --- правая колонка: кнопки
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 12)
	side.alignment = BoxContainer.ALIGNMENT_END
	var grid: Container = GridContainer.new() if portrait else VBoxContainer.new()
	if portrait:
		(grid as GridContainer).columns = 2
		grid.add_theme_constant_override("h_separation", 12)
		grid.add_theme_constant_override("v_separation", 12)
	else:
		grid.add_theme_constant_override("separation", 12)
	for bt in [side_btn("refresh", "Обновления", show_updates), side_btn("gear", "Настройки", show_settings), side_btn("help", "Тех. поддержка", show_support)]:
		bt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(bt)
	var last_btn: Button
	if OS.has_feature("web"):
		last_btn = side_btn("download", "Для Android", func(): OS.shell_open(base + "/bloodmoon.apk"))
	else:
		last_btn = side_btn("exit", "Выйти из игры", func(): get_tree().quit())
	last_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(last_btn)
	side.add_child(grid)
	var ver := mk_label("Версия %s" % VERSION, 14, C_DIM, true)
	ver.autowrap_mode = TextServer.AUTOWRAP_OFF
	side.add_child(ver)
	if portrait:
		cols.add_child(center)
		cols.add_child(acc_panel)
		cols.add_child(side)
	else:
		side.custom_minimum_size = Vector2(310, 0)
		cols.add_child(acc_panel)
		cols.add_child(center)
		cols.add_child(side)
	rf[0].call()
	rem.toggled.connect(func(_on): rf[0].call())

	status_lbl = err
	var cancelled := [false]
	cancel.pressed.connect(func():
		cancelled[0] = true
		auto_row.visible = false)
	_login_status(info, rates, rf[0])
	if msg == "" and not skip_autologin and auto.button_pressed and accs.has(last) and st == "login":
		auto_row.visible = true
		var t := 3.0
		while t > 0.0 and st == "login" and not cancelled[0] and is_instance_valid(bar) and not skip_autologin:
			auto_lbl.text = "Автовход: %s через %d с" % [last, ceili(t)]
			bar.value = (3.0 - t) / 3.0
			await get_tree().create_timer(0.1).timeout
			t -= 0.1
		if st == "login" and not cancelled[0] and not skip_autologin and is_instance_valid(err):
			auto_row.visible = false
			L("Автовход: " + last)
			do_login(last, str(accs[last]), false, err)

func _login_status(info: Label, rates: Array, refresh: Callable) -> void:
	var s: Dictionary = await http(HTTPClient.METHOD_GET, "/api/status")
	if not is_instance_valid(info):
		return
	if s.get("ok", false):
		var nb := int(s.get("bots", 0))
		info.text = "онлайн %s%s · опыт %s" % [str(int(s.get("online", 0))), (" (+%d бот.)" % nb if nb > 0 else ""), str(s.get("rates", "x1"))]
		rates[0] = "Опыт " + str(s.get("rates", "x1")).replace("x", "×")
		server_rates = str(s.get("rates", "x1"))
		server_drop = str(s.get("drop", "x1"))
		refresh.call()
	else:
		info.text = "Сервер недоступен"
		info.add_theme_color_override("font_color", C_RED)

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
		if st == "login" and paused_at > 0 and Time.get_ticks_msec() - paused_at > 20000:
			paused_at = 0
			L("Приложение развернули на входе: проверяю обновления")
			show_loader()
			return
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
			if r.get_available_bytes() >= 24 * n:
				for c in chars:
					c.maxhp = r.get_32(); c.maxmp = r.get_32(); c.sp = r.get_32()
					c.kills = r.get_32(); c.pk = r.get_32(); c.expp = r.get_32()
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
func stat_bar(text: String, frac: float, fill: Color) -> Control:
	var pb := ProgressBar.new()
	pb.show_percentage = false
	pb.min_value = 0.0
	pb.max_value = 1.0
	pb.value = clampf(frac, 0.0, 1.0)
	pb.custom_minimum_size = Vector2(0, 32)
	pb.add_theme_stylebox_override("background", dark_style(Color(0.09, 0.07, 0.055, 0.95), Color(0.3, 0.24, 0.14), 1, 2))
	var fl := StyleBoxFlat.new()
	fl.bg_color = fill
	fl.set_corner_radius_all(2)
	pb.add_theme_stylebox_override("fill", fl)
	var l := mk_label(text, 17, Color.WHITE, true)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 4)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pb.add_child(l)
	return pb

func char_card(c: Dictionary, selected: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 92)
	var tint := Color(1.18, 1.08, 0.95) if selected else Color(0.82, 0.8, 0.8)
	b.add_theme_stylebox_override("normal", nine("btn", 0.85, 34, 18, 34, 18, tint))
	b.add_theme_stylebox_override("hover", nine("btn", 0.85, 34, 18, 34, 18, Color(1.15, 1.08, 1.0)))
	b.add_theme_stylebox_override("pressed", nine("btn", 0.85, 34, 18, 34, 18, Color(0.62, 0.6, 0.6)))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.pressed.connect(cb)
	var mc := MarginContainer.new()
	mc.set_anchors_preset(Control.PRESET_FULL_RECT)
	mc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for m in ["left", "right", "top", "bottom"]:
		mc.add_theme_constant_override("margin_" + m, 10)
	b.add_child(mc)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mc.add_child(hb)
	var ic := TextureRect.new()
	ic.texture = hero_tex(int(c.race), int(c.cls))
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.custom_minimum_size = Vector2(62, 62)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(ic)
	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var nm := flat_label(str(c.name), 25, C_TEXT)
	nm.clip_text = true
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_child(nm)
	vb.add_child(flat_label("%s · %s" % [CLASSES[int(c.cls)], RACES[int(c.race)]], 16, Color("b59b5a")))
	hb.add_child(vb)
	hb.add_child(flat_label(str(int(c.level)), 34, C_GOLD))
	return b

func show_chars(create := false) -> void:
	st = "chars"
	var root := new_screen()
	entry_bg(root, 0.18)
	if chars.size() == 0:
		create = true
	if selected_char == 0 or not chars.any(func(c): return c.id == selected_char):
		selected_char = chars[0].id if chars.size() > 0 else 0
	var cur: Dictionary = {}
	for c in chars:
		if c.id == selected_char:
			cur = c
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for m in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + m, 24 if portrait else 30)
	margin.add_theme_constant_override("margin_top", 18 if portrait else 24)
	margin.add_theme_constant_override("margin_bottom", 18 if portrait else 24)
	root.add_child(margin)
	var cols: BoxContainer = VBoxContainer.new() if portrait else HBoxContainer.new()
	cols.add_theme_constant_override("separation", 14 if portrait else 24)
	margin.add_child(cols)

	# --- список героев
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 12)
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if not portrait:
		left.custom_minimum_size = Vector2(370, 0)
	var head := VBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	var lst := VBoxContainer.new()
	lst.add_theme_constant_override("separation", 12)
	lst.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	var back := dark_btn("‹  Аккаунт", func():
		skip_autologin = true
		net.close_now()
		show_login(), 54, 20)
	back.custom_minimum_size = Vector2(170, 54)
	top.add_child(back)
	head.add_child(top)
	var th := HBoxContainer.new()
	var tl := mk_label("Персонажи", 40, C_GOLD)
	tl.autowrap_mode = TextServer.AUTOWRAP_OFF
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	th.add_child(tl)
	var cnt := mk_label("%d/7" % chars.size(), 20, C_DIM)
	cnt.autowrap_mode = TextServer.AUTOWRAP_OFF
	th.add_child(cnt)
	head.add_child(th)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	if portrait:
		sc.custom_minimum_size = Vector2(0, 190)
	chars_box = VBoxContainer.new()
	chars_box.add_theme_constant_override("separation", 10)
	chars_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(chars_box)
	lst.add_child(sc)
	for c in chars:
		var cid: int = c.id
		chars_box.add_child(char_card(c, cid == selected_char and not create, func():
			selected_char = cid
			show_chars()))
	var acts := HBoxContainer.new()
	acts.add_theme_constant_override("separation", 12)
	if chars.size() < 7:
		var nb := dark_btn("+  Создать", func(): show_chars(true), 62, 22)
		nb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		acts.add_child(nb)
	if cur.size() > 0 and not create:
		var cid2: int = cur.id
		var cname := str(cur.name)
		var db := dark_btn("Удалить", func(): confirm_delete(cid2, cname), 62, 22)
		db.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		acts.add_child(db)
	lst.add_child(acts)

	# --- герой в центре
	var mid := Control.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var pv: Control = null
	if not create and cur.size() > 0:
		pv = make_hero_view(int(cur.race), int(cur.cls), 260.0 if portrait else 300.0)
		pv.set_meta("maxh", 330.0 if portrait else 470.0)
		pv.set_anchors_preset(Control.PRESET_FULL_RECT)
		mid.add_child(pv)

	# --- сведения справа
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 10)
	right.alignment = BoxContainer.ALIGNMENT_END
	if not portrait:
		right.custom_minimum_size = Vector2(430 if not create else 470, 0)
	if create:
		var fb := frame_box(20.0, true)
		fb.size_flags_vertical = Control.SIZE_EXPAND_FILL if portrait else Control.SIZE_SHRINK_END
		var rv := VBoxContainer.new()
		rv.add_theme_constant_override("separation", 8 if not portrait else 12)
		fb.add_child(rv)
		build_create(rv)
		right.add_child(fb)
	else:
		var nm := mk_label(str(cur.get("name", "")), 42, C_TEXT, portrait)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if portrait else HORIZONTAL_ALIGNMENT_RIGHT
		nm.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		nm.add_theme_constant_override("outline_size", 6)
		nm.autowrap_mode = TextServer.AUTOWRAP_OFF
		nm.clip_text = true
		nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		right.add_child(nm)
		var sub := mk_label("Ур. %d · %s · %s" % [int(cur.level), CLASSES[int(cur.cls)], RACES[int(cur.race)]], 22, C_TEXT)
		sub.horizontal_alignment = nm.horizontal_alignment
		sub.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		sub.add_theme_constant_override("outline_size", 5)
		right.add_child(sub)
		if cur.has("maxhp"):
			var st2 := mk_label("SP %s    PvP %d / PK %d" % [_thousands(int(cur.sp)), int(cur.kills), int(cur.pk)], 17, Color("c4b58e"))
			st2.horizontal_alignment = nm.horizontal_alignment
			st2.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
			st2.add_theme_constant_override("outline_size", 4)
			right.add_child(st2)
			right.add_child(stat_bar("HP %d / %d" % [int(cur.maxhp), int(cur.maxhp)], 1.0, C_HP))
			right.add_child(stat_bar("MP %d / %d" % [int(cur.maxmp), int(cur.maxmp)], 1.0, C_MPC))
			right.add_child(stat_bar("EXP %.2f%%" % (float(cur.expp) / 10.0), float(cur.expp) / 1000.0, C_XP))
		right.add_child(gold_btn("Играть", func(): select_char(), 84, 38))
	if portrait:
		cols.add_child(head)
		cols.add_child(mid)
		cols.add_child(right)
		cols.add_child(lst)
	else:
		left.add_child(head)
		left.add_child(lst)
		cols.add_child(left)
		cols.add_child(mid)
		cols.add_child(right)
	status_lbl = null

func _thousands(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	for i in s.length():
		if i > 0 and (s.length() - i) % 3 == 0:
			out += " "
		out += s[i]
	return ("-" if n < 0 else "") + out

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
	spr.stretch_mode = TextureRect.STRETCH_SCALE
	spr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pv.add_child(spr)
	pv.set_meta("spr", spr)
	pv.resized.connect(func(): _layout_hero(pv))
	pv.draw.connect(func():
		var h := _hero_h(pv)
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

func _hero_h(pv: Control) -> float:
	return minf(pv.size.y - 24.0, float(pv.get_meta("maxh", 250.0)))

func _layout_hero(pv: Control) -> void:
	var spr := pv.get_meta("spr") as TextureRect
	if spr.texture == null:
		return
	var h := _hero_h(pv)
	var ts := spr.texture.get_size()
	var w := h * ts.x / maxf(1.0, ts.y)
	spr.size = Vector2(w, h)
	spr.position = Vector2((pv.size.x - w) * 0.5, pv.size.y - 14.0 - h)
	pv.queue_redraw()

func set_hero_view(pv: Control, race: int, cls: int) -> void:
	(pv.get_meta("spr") as TextureRect).texture = hero_tex(race, cls)
	_layout_hero(pv)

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
	rv.add_child(mk_label("Новый персонаж", 26, C_GOLD, true))
	var pv := make_hero_view(0, 0, 150.0 if portrait else 120.0)
	pv.set_meta("maxh", 140.0 if portrait else 100.0)
	rv.add_child(pv)
	var name_e := LineEdit.new()
	name_e.placeholder_text = "Имя (3–14 букв или цифр)"
	name_e.max_length = 14
	var fsb := nine("field", 0.6, 50, 26, 50, 26)
	fsb.content_margin_left = 26
	fsb.content_margin_right = 20
	fsb.content_margin_top = 8
	fsb.content_margin_bottom = 8
	name_e.add_theme_stylebox_override("normal", fsb)
	name_e.add_theme_stylebox_override("focus", fsb)
	name_e.add_theme_font_size_override("font_size", 20)
	name_e.custom_minimum_size = Vector2(0, 54)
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
	for ob in [race, cls, sex]:
		style_option(ob)
	race.item_selected.connect(func(_i): set_hero_view(pv, race.selected, cls.selected))
	cls.item_selected.connect(func(_i): set_hero_view(pv, race.selected, cls.selected))
	if portrait:
		var hint := mk_label("Воин: крепкий боец ближнего боя. Маг: меньше здоровья, но больше силы заклинаний.", 15, C_DIM)
		rv.add_child(hint)
	create_msg = mk_label("", 16, C_RED, true)
	rv.add_child(create_msg)
	rv.add_child(gold_btn("Создать", func():
		var nm := name_e.text.strip_edges()
		if nm.length() < 3:
			create_msg.text = "Имя от 3 символов"
			return
		var w := NetS.W()
		NetS.put_str(w, nm)
		w.put_u8(race.selected)
		w.put_u8(cls.selected)
		w.put_u8(sex.selected)
		net.send_frame(0x03, w.data_array), 60, 28))
	if chars.size() > 0:
		rv.add_child(dark_btn("Назад", func(): show_chars(), 48, 20))

## Выпадающий список в резной плашке
func style_option(ob: OptionButton) -> void:
	for sn in ["normal", "hover", "pressed", "focus", "disabled"]:
		if sn == "focus":
			ob.add_theme_stylebox_override(sn, StyleBoxEmpty.new())
			continue
		var m := Color(0.86, 0.84, 0.84)
		if sn == "hover":
			m = Color(1.12, 1.06, 1.0)
		elif sn == "pressed":
			m = Color(0.62, 0.6, 0.6)
		var sb := nine("btn", 0.62, 34, 18, 34, 18, m)
		sb.content_margin_left = 20
		sb.content_margin_right = 26
		sb.content_margin_top = 6
		sb.content_margin_bottom = 6
		ob.add_theme_stylebox_override(sn, sb)
	ob.add_theme_font_size_override("font_size", 20)
	ob.add_theme_color_override("font_color", C_TEXT)
	ob.custom_minimum_size = Vector2(0, 46)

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
