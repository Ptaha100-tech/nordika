extends Node2D
## Игровой мир: рисование, ввод, интерфейс боя и чата.

const NetS = preload("res://net.gd")
const PROF_NAMES := {1: "Паладин", 2: "Берсерк", 3: "Чародей", 4: "Целитель"}
const WD = preload("res://worlddata.gd")  # города, жители и места монстров: создаёт tools/gen-world.js
const WORLD_W: float = WD.WORLD_W
const WORLD_H: float = WD.WORLD_H
const TOWNS: Array = WD.TOWNS
const MOB_AREAS: Array = WD.MOB_AREAS
const ZONE_R := 1400.0
const VILLAGE := Vector2(2000, 2000)
const VILLAGE_R: float = WD.TOWN_R
const MOB_COLORS := [Color("8a7f72"), Color("7d8b4a"), Color("d8d2bd"), Color("5fa04e"), Color("4f8f8a")]
const C_TEXT := Color("e9e4d4")
const C_DIM := Color("9c8e7f")
const C_GOLD := Color("e0b85c")
const C_TEAL := Color("7fd6c8")

var main: Control
var net: Node
var ents: Dictionary = {}
var me_id := 0
var info: Dictionary = {}
var target_id := 0
const AtmosS := preload("res://atmos.gd")
var atmos: Node = null
var cam: Camera2D
var hud: CanvasLayer
var floats: Array = []
var fxs: Array = []
var fx: Node2D
var shake := 0.0
var last_cast := {"t": 0, "col": Color(1, 1, 1)}
var aura_t := 0.0
var siege: Array = []
var siege_lbl: Label
var marker := Vector2.ZERO
var marker_t := 0.0
var ping_ms := 0
var online := 0
var online_bots := 0
var ping_sent_at := 0
var ping_timer := 0.0
var dead := false
var defs: Dictionary = {}
var slot_names: Array = []
var inv: Dictionary = {"adena": 0, "cap": 60, "items": []}
var skills: Array = []
var quests: Array = []
var cds: Dictionary = {}
var open_kind := ""
var shop_tab := 0
var npc_data: Dictionary = {}
var pending_npc := 0
var hud_root: Control
var chat_panel: PanelContainer
var skill_row: HBoxContainer
var skill_btns: Dictionary = {}
var btn_atk: Button
var btn_stop: Button
var btn_bag: Button
var btn_pvp: Button
var buff_row: GridContainer
var buff_end := {}
var buff_max := 12
var buff_acc := 0.0
const MENU_ICON := {"char": 0, "skills": 1, "bag": 2, "map": 3, "community": 4, "clan": 5, "party": 6, "trade": 7, "rank": 8, "daily": 9, "hud": 10, "settings": 11}
const BUFF_ICON := {1: "s_3", 2: "s_21", 3: "s_14", 4: "s_26", 5: "s_11", 6: "s_16", 7: "s_24", 8: "s_32", 9: "s_25", 10: "s_22", 11: "s_13", 12: "s_30",
	13: "s_35", 14: "s_34", 15: "s_31", 16: "s_19", 17: "s_29", 18: "s_36", 19: "s_27", 20: "s_18", 21: "s_23", 22: "s_2", 23: "s_28", 24: "s_1", 100: "s_40"}
const SET_ICON := {1: "s_3", 2: "s_13", 3: "s_11", 4: "s_21"}
var pvp_lbl: Label
var pvp_on := false
var karma := 0
var btn_hp: Button
var btn_mp: Button
var pot_cd := {"hp": 0, "mp": 0}
var quest_lbl: Label
var map_pin := Vector2(-1, -1)
var map_pin_name := ""
var hint_lbl: Label
var hint_tpl := -1  # житель, над которым рисуется стрелка (-1 нет; -2 любой староста)
var party_lbl: Label
var party: Array = []
var trade: Dictionary = {}
var clan: Dictionary = {}
var clan_tab := 0
var skill_tab := 0
var skill_sel := 0
var bag_tab := 0
## значки кланов: номер клана -> картинка 16x12 (или null, если значка нет)
var emblems: Dictionary = {}
var emb_asked: Dictionary = {}
var emb_px: PackedColorArray = PackedColorArray()
var emb_col := Color("d32f2f")
var emb_grid: Control = null
var emb_up: Button = null

var bar_hp: Control
var bar_mp: Control
var bar_exp: ProgressBar
var lbl_me: Label
var lbl_lv: Label
var lbl_hpv: Label
var lbl_mpv: Label
var hero_face: TextureRect
var face_tpl := -1
var tgt_panel: PanelContainer
var btn_duel: Button
var duel_id := 0
var duel_name := ""
var duel_start := 0.0
var lbl_tgt: Label
var bar_tgt: ProgressBar
var lbl_net: Label
var chat_log: RichTextLabel
var chat_row: HBoxContainer
var chat_edit: LineEdit
var chat_chan: OptionButton
var dead_box: Control
var menu_box: Control
var menu_grids: Array = []
var menu_head: Label
var menu_name: Label
var menu_adena: Label
var menu_btns: Array = []
var mini: Control

func setup(m: Control, n: Node) -> void:
	main = m
	net = n
	cam = Camera2D.new()
	cam.zoom = Vector2(1.15, 1.15)
	cam.position_smoothing_enabled = true
	cam.position_smoothing_speed = 9.0
	cam.limit_left = -300
	cam.limit_top = -300
	cam.limit_right = int(WORLD_W) + 300
	cam.limit_bottom = int(WORLD_H) + 300
	add_child(cam)
	cam.make_current()
	fx = preload("res://fx.gd").new()
	add_child(fx)
	cam.position = VILLAGE
	_build_hud()
	atmos = AtmosS.new()
	add_child(atmos)
	atmos.setup(self)

# ---------------------------------------------------------------- интерфейс
func _bar(col: Color, h: int) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.custom_minimum_size = Vector2(0, h)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.055, 0.038, 0.024, 0.78)
	bg.set_corner_radius_all(maxi(3, h / 3))
	bg.set_border_width_all(1)
	bg.border_color = Color(0.85, 0.72, 0.4, 0.35)
	var fl := StyleBoxFlat.new()
	fl.bg_color = col
	fl.set_corner_radius_all(maxi(3, h / 3))
	fl.set_border_width_all(1)
	fl.border_color = col.lightened(0.3)
	b.add_theme_stylebox_override("background", bg)
	b.add_theme_stylebox_override("fill", fl)
	# глянец: светлая полоса по верхней половине
	var gt := GradientTexture2D.new()
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	var gr := Gradient.new()
	gr.colors = PackedColorArray([Color(1, 1, 1, 0.42), Color(1, 1, 1, 0.0)])
	gt.gradient = gr
	gt.height = 16
	gt.width = 4
	var gl := TextureRect.new()
	gl.texture = gt
	gl.stretch_mode = TextureRect.STRETCH_SCALE
	gl.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	gl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gl.anchor_right = 1.0
	gl.anchor_bottom = 0.55
	gl.offset_left = 2
	gl.offset_right = -2
	gl.offset_top = 1
	b.add_child(gl)
	return b

var hud_tex_cache: Dictionary = {}
func _htex(nm: String) -> Texture2D:
	if hud_tex_cache.has(nm):
		return hud_tex_cache[nm]
	var t: Texture2D = null
	var path := "res://art/hud/%s.png" % nm
	if ResourceLoader.exists(path):
		t = load(path)
	hud_tex_cache[nm] = t
	return t

func _hud_text(pos: Vector2, sz: Vector2, fs: int, al: int) -> Label:
	var l := Label.new()
	var hh := maxf(sz.y, float(fs) + 8.0)
	l.position = Vector2(pos.x, pos.y - (hh - sz.y) / 2.0)
	l.size = Vector2(sz.x, hh)
	l.custom_minimum_size = Vector2(sz.x, hh)
	l.horizontal_alignment = al as HorizontalAlignment
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", Color(1, 0.97, 0.88))
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.02, 0.95))
	l.add_theme_constant_override("outline_size", 4)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.clip_text = true
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

# полоска: рисуем заливку обрезанной по доле (концы не сплющиваются)
func _fillbar(tex: Texture2D, pos: Vector2, sz: Vector2) -> Control:
	var c := Control.new()
	c.position = pos
	c.size = sz
	c.custom_minimum_size = sz
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.set_meta("frac", 1.0)
	c.draw.connect(func():
		var f: float = clampf(float(c.get_meta("frac")), 0.0, 1.0)
		if tex == null or f <= 0.0:
			return
		var tw := float(tex.get_width())
		var th := float(tex.get_height())
		c.draw_texture_rect_region(tex, Rect2(0, 0, c.size.x * f, c.size.y), Rect2(0, 0, tw * f, th)))
	return c

func _set_fill(c: Control, v: float, mx: float) -> void:
	c.set_meta("frac", v / maxf(1.0, mx))
	c.queue_redraw()

func _set_face(tpl: int) -> void:
	if tpl == face_tpl or hero_face == null:
		return
	face_tpl = tpl
	var t: Texture2D = _tex("c_%d_%d" % [tpl / 10, tpl % 10])
	if t == null:
		return
	var at := AtlasTexture.new()
	at.atlas = t
	at.region = Rect2(18, 0, 92, 92)
	hero_face.texture = at
	hero_face.position = Vector2.ZERO
	hero_face.size = hero_face.get_parent().size

func _panel(alpha := 0.72) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", main.skin(Color(0.115, 0.155, 0.245, alpha), Color(0.05, 0.075, 0.13, alpha), Color("8f7a43"), 10, 0.07, 8.0))
	return p

func _put(c: Control, ax: float, ay: float, left: float, top: float, right: float, bottom: float) -> void:
	c.anchor_left = ax
	c.anchor_right = ax
	c.anchor_top = ay
	c.anchor_bottom = ay
	c.offset_left = left
	c.offset_right = right
	c.offset_top = top
	c.offset_bottom = bottom
	c.grow_horizontal = Control.GROW_DIRECTION_BEGIN if ax >= 1.0 else (Control.GROW_DIRECTION_BOTH if ax == 0.5 else Control.GROW_DIRECTION_END)
	c.grow_vertical = Control.GROW_DIRECTION_BEGIN if ay >= 1.0 else Control.GROW_DIRECTION_END

func _build_hud() -> void:
	hud = CanvasLayer.new()
	hud.layer = 3
	add_child(hud)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = main.theme
	hud.add_child(root)

	# персонаж (сверху слева): рамка с портретом и полосками
	var pm := Control.new()
	pm.position = Vector2(6, 4)
	pm.custom_minimum_size = Vector2(311.8, 106.1)
	pm.size = Vector2(311.8, 106.1)
	pm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(pm)
	var face_clip := Control.new()
	face_clip.clip_contents = true
	face_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face_clip.position = Vector2(18.5, 22.8)
	face_clip.size = Vector2(66.3, 66.3)
	pm.add_child(face_clip)
	var fbg := ColorRect.new()
	fbg.color = Color(0.221, 0.171, 0.131)
	fbg.set_anchors_preset(Control.PRESET_FULL_RECT)
	fbg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face_clip.add_child(fbg)
	hero_face = TextureRect.new()
	hero_face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	hero_face.stretch_mode = TextureRect.STRETCH_SCALE
	face_clip.add_child(hero_face)
	var plate := TextureRect.new()
	plate.texture = _htex("hero_panel")
	plate.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	plate.stretch_mode = TextureRect.STRETCH_SCALE
	plate.size = pm.size
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pm.add_child(plate)
	bar_hp = _fillbar(_htex("fill_hp"), Vector2(102.3, 39.3), Vector2(159.5, 15.3))
	bar_mp = _fillbar(_htex("fill_mp"), Vector2(102.3, 63.8), Vector2(159.5, 15.0))
	pm.add_child(bar_hp)
	pm.add_child(bar_mp)
	lbl_hpv = _hud_text(Vector2(102.3, 39.3), Vector2(159.5, 15.3), 12, HORIZONTAL_ALIGNMENT_CENTER)
	lbl_mpv = _hud_text(Vector2(102.3, 63.8), Vector2(159.5, 15.0), 12, HORIZONTAL_ALIGNMENT_CENTER)
	pm.add_child(lbl_hpv)
	pm.add_child(lbl_mpv)
	lbl_lv = _hud_text(Vector2(98.1, 16.8), Vector2(32.3, 11.9), 13, HORIZONTAL_ALIGNMENT_CENTER)
	lbl_me = _hud_text(Vector2(152.7, 15.1), Vector2(79.6, 12.6), 13, HORIZONTAL_ALIGNMENT_CENTER)
	lbl_me.add_theme_color_override("font_color", Color("f3dca0"))
	pm.add_child(lbl_lv)
	pm.add_child(lbl_me)
	bar_exp = _bar(Color("d9b13e"), 4)
	bar_exp.position = Vector2(102.3, 80.4)
	bar_exp.size = Vector2(159.5, 4)
	bar_exp.custom_minimum_size = Vector2(159.5, 4)
	pm.add_child(bar_exp)

	# цель (сверху по центру)
	tgt_panel = _panel()
	tgt_panel.custom_minimum_size = Vector2(260, 0)
	root.add_child(tgt_panel)
	var tv := VBoxContainer.new()
	tgt_panel.add_child(tv)
	lbl_tgt = Label.new()
	tv.add_child(lbl_tgt)
	bar_tgt = _bar(Color("c0392b"), 12)
	tv.add_child(bar_tgt)
	btn_duel = main.mk_btn("Дуэль", _duel_ask, 0, 34)
	btn_duel.visible = false
	tv.add_child(btn_duel)
	_put(tgt_panel, 0.5, 0.0, -130, 10, 130, 60)
	tgt_panel.visible = false

	# сеть и меню (сверху справа)
	var tr := HBoxContainer.new()
	tr.add_theme_constant_override("separation", 8)
	root.add_child(tr)
	lbl_net = Label.new()
	lbl_net.add_theme_font_size_override("font_size", 14)
	lbl_net.add_theme_color_override("font_color", C_DIM)
	lbl_net.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_net.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl_net.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tr.add_child(lbl_net)
	var mb := Button.new()
	mb.text = "Меню"
	mb.custom_minimum_size = Vector2(96, 44)
	mb.pressed.connect(_toggle_menu)
	tr.add_child(mb)
	_put(tr, 1.0, 0.0, -312, 10, -12, 54)
	tr.alignment = BoxContainer.ALIGNMENT_END

	_build_menu(root)
	mini = Control.new()
	mini.clip_contents = true
	mini.mouse_filter = Control.MOUSE_FILTER_STOP
	mini.draw.connect(func():
		_map_draw(mini, false)
		var g := Color(0.83, 0.69, 0.35)
		var r := Rect2(Vector2.ZERO, mini.size)
		mini.draw_rect(r, Color(g, 0.9), false, 2.0)
		mini.draw_rect(r.grow(-4), Color(g, 0.25), false, 1.0)
		var t := 14.0
		for cn in [r.position, Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), r.end]:
			var sx := 1.0 if cn.x < r.size.x * 0.5 else -1.0
			var sy := 1.0 if cn.y < r.size.y * 0.5 else -1.0
			mini.draw_line(cn, cn + Vector2(t * sx, 0), Color(1, 0.88, 0.5), 3.0)
			mini.draw_line(cn, cn + Vector2(0, t * sy), Color(1, 0.88, 0.5), 3.0))
	mini.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			show_world_map())
	root.add_child(mini)
	_put(mini, 1.0, 0.0, -212, 72, -12, 160)
	root.move_child(menu_box, -1)

	# чат (снизу слева)
	var cp := _panel(0.55)
	cp.custom_minimum_size = Vector2(430, 0)
	root.add_child(cp)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 4)
	cp.add_child(cv)
	chat_log = RichTextLabel.new()
	chat_log.bbcode_enabled = true
	chat_log.scroll_following = true
	chat_log.fit_content = false
	chat_log.custom_minimum_size = Vector2(0, 110)
	chat_log.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chat_log.add_theme_font_size_override("normal_font_size", 14)
	cv.add_child(chat_log)
	chat_row = HBoxContainer.new()
	chat_row.visible = false
	cv.add_child(chat_row)
	chat_chan = OptionButton.new()
	for n in ["Обычный", "Крик", "Торговый"]:
		chat_chan.add_item(n)
	chat_row.add_child(chat_chan)
	chat_edit = LineEdit.new()
	chat_edit.placeholder_text = "Сообщение, /ник текст — личное"
	chat_edit.max_length = 180
	chat_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chat_edit.text_submitted.connect(_chat_submit)
	chat_row.add_child(chat_edit)
	var cb := Button.new()
	cb.text = "Чат"
	cb.custom_minimum_size = Vector2(70, 40)
	cb.pressed.connect(_toggle_chat)
	cv.add_child(cb)
	chat_panel = cp

	# кнопки боя (снизу справа)
	btn_atk = Button.new()
	btn_atk.text = ""
	var at_n := StyleBoxTexture.new()
	at_n.texture = _htex("attack")
	var at_p := at_n.duplicate() as StyleBoxTexture
	at_p.modulate_color = Color(0.62, 0.62, 0.7)
	for st in ["normal", "hover", "focus", "disabled"]:
		btn_atk.add_theme_stylebox_override(st, at_n)
	btn_atk.add_theme_stylebox_override("pressed", at_p)
	btn_atk.pressed.connect(do_attack)
	root.add_child(btn_atk)
	joy = Control.new()
	joy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	joy.draw.connect(_joy_draw)
	root.add_child(joy)
	btn_stop = _ring_btn(_htex("hud_stop"), "Стоп", 74, 58, 50)
	btn_stop.pressed.connect(func(): net.send_frame(0x18))
	root.add_child(btn_stop)
	btn_bag = _ring_btn(_htex("hud_bag"), "Сумка", 74, 58, 50)
	btn_bag.pressed.connect(show_inventory)
	root.add_child(btn_bag)
	buff_row = GridContainer.new()
	buff_row.columns = 4
	buff_row.add_theme_constant_override("h_separation", 3)
	buff_row.add_theme_constant_override("v_separation", 3)
	buff_row.position = Vector2(326, 8)
	buff_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(buff_row)
	btn_pvp = Button.new()
	btn_pvp.add_theme_font_size_override("font_size", 15)
	btn_pvp.focus_mode = Control.FOCUS_NONE
	btn_pvp.pressed.connect(func(): _pvp_press())
	root.add_child(btn_pvp)
	pvp_lbl = Label.new()
	pvp_lbl.add_theme_font_size_override("font_size", 13)
	pvp_lbl.add_theme_color_override("font_color", Color("ff6a5a"))
	pvp_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	pvp_lbl.add_theme_constant_override("outline_size", 4)
	pvp_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(pvp_lbl)
	_refresh_pvp()
	btn_hp = _pot_button("hp")
	btn_mp = _pot_button("mp")
	root.add_child(btn_hp)
	root.add_child(btn_mp)
	skill_row = HBoxContainer.new()
	skill_row.add_theme_constant_override("separation", 6)
	skill_row.alignment = BoxContainer.ALIGNMENT_END
	root.add_child(skill_row)
	quest_lbl = Label.new()
	quest_lbl.add_theme_font_size_override("font_size", 14)
	quest_lbl.add_theme_color_override("font_color", Color("e0b85c"))
	quest_lbl.position = Vector2(14, 128)
	quest_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(quest_lbl)
	hint_lbl = Label.new()
	hint_lbl.add_theme_font_size_override("font_size", 14)
	hint_lbl.add_theme_color_override("font_color", Color("9fd4ff"))
	hint_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	hint_lbl.add_theme_constant_override("outline_size", 4)
	hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_lbl.custom_minimum_size = Vector2(300, 0)
	hint_lbl.size = Vector2(300, 10)
	hint_lbl.position = Vector2(14, 262)
	hint_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hint_lbl)
	siege_lbl = Label.new()
	siege_lbl.add_theme_font_size_override("font_size", 14)
	siege_lbl.add_theme_color_override("font_color", Color("ff9a7a"))
	siege_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	siege_lbl.add_theme_constant_override("outline_size", 4)
	siege_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	siege_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	siege_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	siege_lbl.visible = false
	root.add_child(siege_lbl)
	_put(siege_lbl, 0.5, 0.0, -125, 100, 125, 160)
	party_lbl = Label.new()
	party_lbl.add_theme_font_size_override("font_size", 14)
	party_lbl.add_theme_color_override("font_color", Color("8fe0a8"))
	party_lbl.position = Vector2(14, 168)
	party_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(party_lbl)
	hud_root = root
	root.resized.connect(layout)
	layout()
	layout.call_deferred()

	# смерть
	dead_box = ColorRect.new()
	(dead_box as ColorRect).color = Color(0.4, 0, 0, 0.35)
	dead_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	dead_box.visible = false
	root.add_child(dead_box)
	var dc := CenterContainer.new()
	dc.set_anchors_preset(Control.PRESET_FULL_RECT)
	dead_box.add_child(dc)
	var dp := _panel(0.9)
	dc.add_child(dp)
	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 10)
	dp.add_child(dv)
	var dl := Label.new()
	dl.text = "Вы погибли"
	dl.add_theme_font_size_override("font_size", 26)
	dl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dv.add_child(dl)
	var db := Button.new()
	db.text = "Вернуться в деревню"
	db.custom_minimum_size = Vector2(280, 56)
	db.pressed.connect(func(): net.send_frame(0x16))
	dv.add_child(db)
	var dh := Label.new()
	dh.text = "Или дождитесь, пока вас воскресят"
	dh.add_theme_font_size_override("font_size", 14)
	dh.add_theme_color_override("font_color", C_DIM)
	dh.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dv.add_child(dh)

## --- настройка интерфейса, джойстик и управление ---------------------------
const HUD_IDS := ["atk", "stop", "bag", "hp", "mp", "skills", "chat", "pvp", "joy"]
const HUD_NAMES := {"atk": "Атака", "stop": "Стоп", "bag": "Сумка", "hp": "Зелье ХП", "mp": "Зелье МП", "skills": "Умения", "chat": "Чат", "pvp": "PvP", "joy": "Джойстик"}
var joy: Control = null
var joy_finger := -1
var joy_vec := Vector2.ZERO
var joy_acc := 0.0
var joy_was := false
var touch_down: Dictionary = {}
var hud_edit := false
var edit_layer: Control = null
var edit_panel: PanelContainer = null
var edit_sel := "atk"
var edit_handles: Dictionary = {}
var edit_sel_lbl: Label = null
var edit_sel_sl: HSlider = null

func _cv(sec: String, key: String, def: Variant) -> Variant:
	return main.cfg.get_value(sec, key, def)

func _ctl_mode() -> int:
	return int(_cv("ctl", "mode", 0))

func _hud_ctl(id: String) -> Control:
	match id:
		"atk": return btn_atk
		"stop": return btn_stop
		"bag": return btn_bag
		"hp": return btn_hp
		"mp": return btn_mp
		"skills": return skill_row
		"chat": return chat_panel
		"pvp": return btn_pvp
		"joy": return joy
	return null

func _hud_key(id: String, port: bool) -> String:
	return id + ("_p" if port else "_l")

## Размещение по умолчанию уже сделано в layout(); здесь поверх него применяются
## выбранные игроком положение, размер и прозрачность.
func _hud_apply(port: bool, sz: Vector2) -> void:
	var gs := float(_cv("hud", "scale", 1.0))
	var al := float(_cv("hud", "alpha", 1.0))
	for id in HUD_IDS:
		var c := _hud_ctl(id)
		if c == null:
			continue
		var base := Vector2(c.offset_right - c.offset_left, c.offset_bottom - c.offset_top)
		var tl := Vector2(c.anchor_left * sz.x + c.offset_left, c.anchor_top * sz.y + c.offset_top)
		var ctr := tl + base / 2.0
		var mul := 1.0
		var ov = main.cfg.get_value("hud", _hud_key(id, port)) if main.cfg.has_section_key("hud", _hud_key(id, port)) else null
		if ov is Vector3:
			ctr = Vector2(ov.x * sz.x, ov.y * sz.y)
			mul = ov.z
		var s := (1.0 if id == "chat" else gs) * mul
		var vis := base * s
		var nt := ctr - vis / 2.0
		nt.x = clampf(nt.x, 0.0, maxf(0.0, sz.x - vis.x))
		nt.y = clampf(nt.y, 0.0, maxf(0.0, sz.y - vis.y))
		c.anchor_left = 0.0
		c.anchor_right = 0.0
		c.anchor_top = 0.0
		c.anchor_bottom = 0.0
		c.offset_left = nt.x
		c.offset_top = nt.y
		c.offset_right = nt.x + base.x
		c.offset_bottom = nt.y + base.y
		c.pivot_offset = Vector2.ZERO
		c.scale = Vector2(s, s)
		c.modulate.a = al
	if btn_pvp != null and pvp_lbl != null:
		var pl := btn_pvp.offset_left + btn_pvp.size.x * btn_pvp.scale.x + 8.0
		_put(pvp_lbl, 0.0, 0.0, pl, btn_pvp.offset_top + 4.0, pl + 248.0, btn_pvp.offset_top + 36.0)
	if joy != null:
		joy.visible = hud_edit or _ctl_mode() != 1
		joy.queue_redraw()
	if hud_edit:
		_edit_sync.call_deferred()

func _hud_override(id: String, ctr_frac: Vector2, mul: float) -> void:
	var port := hud_root.size.y > hud_root.size.x
	main.cfg.set_value("hud", _hud_key(id, port), Vector3(ctr_frac.x, ctr_frac.y, mul))

func _hud_cur(id: String) -> Vector3:
	var port := hud_root.size.y > hud_root.size.x
	var ov = main.cfg.get_value("hud", _hud_key(id, port)) if main.cfg.has_section_key("hud", _hud_key(id, port)) else null
	if ov is Vector3:
		return ov
	var c := _hud_ctl(id)
	var rc := Rect2(c.position, c.size * c.scale)
	var ctr := rc.get_center()
	return Vector3(ctr.x / hud_root.size.x, ctr.y / hud_root.size.y, 1.0)

# --- джойстик
func _joy_draw() -> void:
	var c := Vector2(88, 88)
	var base := _htex("joy_base")
	var knob := _htex("joy_knob")
	if base == null or knob == null:
		joy.draw_circle(c, 84, Color(0.110, 0.080, 0.055, 0.42))
		joy.draw_circle(c + joy_vec * 54.0, 34, Color(0.83, 0.69, 0.35, 0.5))
		return
	var on := joy_finger != -1
	joy.draw_texture_rect(base, Rect2(c - Vector2(88, 88), Vector2(176, 176)), false, Color(1, 1, 1, 0.97 if on else 0.82))
	var k := c + joy_vec * 40.0
	joy.draw_texture_rect(knob, Rect2(k - Vector2(40, 40), Vector2(80, 80)), false, Color(1, 1, 1, 1.0 if on else 0.9))

func _joy_local(pos: Vector2) -> Vector2:
	return joy.get_global_transform_with_canvas().affine_inverse() * pos

func _joy_hit(pos: Vector2) -> bool:
	if joy == null or not joy.visible or hud_edit:
		return false
	return _joy_local(pos).distance_to(Vector2(88, 88)) <= 100.0

func _joy_set(pos: Vector2) -> void:
	joy_vec = ((_joy_local(pos) - Vector2(88, 88)) / 84.0).limit_length(1.0)
	joy.queue_redraw()

func _joy_release() -> void:
	joy_finger = -1
	joy_vec = Vector2.ZERO
	if joy != null:
		joy.queue_redraw()

func _joy_tick(delta: float) -> void:
	if joy_finger == -1 or joy_vec.length() < 0.22 or dead or not ents.has(me_id):
		if joy_was:
			joy_was = false
			net.send_frame(0x18)
		return
	joy_acc += delta
	if joy_acc >= 0.12 or not joy_was:
		joy_acc = 0.0
		joy_was = true
		var me: Dictionary = ents[me_id]
		var p := Vector2(me.x, me.y) + joy_vec.normalized() * 320.0
		p = p.clamp(Vector2.ZERO, Vector2(WORLD_W, WORLD_H))
		var w := NetS.W()
		w.put_float(p.x)
		w.put_float(p.y)
		net.send_frame(0x10, w.data_array)

## Нажатие вторым пальцем по кнопке: обычные кнопки реагируют только на первый палец,
## поэтому при зажатом джойстике остальные нажатия передаются вручную.
func _hud_tap(pos: Vector2) -> bool:
	var list: Array = [btn_atk, btn_stop, btn_bag, btn_hp, btn_mp, btn_pvp]
	if skill_row != null:
		list.append_array(skill_row.get_children())
	for b in list:
		if b is BaseButton and b.is_visible_in_tree() and not b.disabled:
			var loc: Vector2 = (b as Control).get_global_transform_with_canvas().affine_inverse() * pos
			if Rect2(Vector2.ZERO, (b as Control).size).has_point(loc):
				(b as BaseButton).pressed.emit()
				return true
	return false

func _input(ev: InputEvent) -> void:
	if hud_edit or joy == null or me_id == 0:
		return
	if ev is InputEventScreenTouch:
		if ev.pressed:
			var secondary := not touch_down.is_empty()
			touch_down[ev.index] = true
			if joy_finger == -1 and _joy_hit(ev.position):
				joy_finger = ev.index
				_joy_set(ev.position)
				get_viewport().set_input_as_handled()
			elif secondary and ev.index != joy_finger:
				if _hud_tap(ev.position):
					get_viewport().set_input_as_handled()
		else:
			touch_down.erase(ev.index)
			if ev.index == joy_finger:
				_joy_release()
				get_viewport().set_input_as_handled()
	elif ev is InputEventScreenDrag:
		if ev.index == joy_finger:
			_joy_set(ev.position)
			get_viewport().set_input_as_handled()
	elif ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.pressed:
			if joy_finger == -1 and _joy_hit(ev.position):
				joy_finger = 999
				_joy_set(ev.position)
				get_viewport().set_input_as_handled()
			elif joy_finger != -1 and _joy_hit(ev.position):
				get_viewport().set_input_as_handled()
		else:
			if joy_finger == 999:
				_joy_release()
				get_viewport().set_input_as_handled()
			elif _joy_hit(ev.position):
				get_viewport().set_input_as_handled()
	elif ev is InputEventMouseMotion:
		if joy_finger == 999:
			_joy_set(ev.position)
			get_viewport().set_input_as_handled()
		elif joy_finger != -1:
			get_viewport().set_input_as_handled()

# --- режим настройки
func start_hud_edit() -> void:
	if hud_edit or hud_root == null:
		return
	main.close_modal()
	menu_box.visible = false
	_joy_release()
	hud_edit = true
	edit_layer = Control.new()
	edit_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	edit_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_root.add_child(edit_layer)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.38)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	edit_layer.add_child(dim)
	if joy != null:
		joy.visible = true
	for id in HUD_IDS:
		var h := Control.new()
		h.mouse_filter = Control.MOUSE_FILTER_STOP
		var hid: String = id
		h.draw.connect(func() -> void:
			var sel := hid == edit_sel
			h.draw_rect(Rect2(Vector2.ZERO, h.size), Color(1, 0.85, 0.4, 0.22 if sel else 0.08))
			h.draw_rect(Rect2(Vector2.ZERO, h.size), Color(1, 0.85, 0.4) if sel else Color(1, 1, 1, 0.7), false, 3.0 if sel else 2.0)
			h.draw_string(ThemeDB.fallback_font, Vector2(6, 16), HUD_NAMES[hid], HORIZONTAL_ALIGNMENT_LEFT, h.size.x - 8, 13, Color(1, 1, 1, 0.95)))
		h.gui_input.connect(func(ev: InputEvent) -> void: _edit_drag(hid, h, ev))
		edit_layer.add_child(h)
		edit_handles[id] = h
	_edit_panel()
	layout()

func _edit_sync() -> void:
	if not hud_edit:
		return
	for id in HUD_IDS:
		var c := _hud_ctl(id)
		var h: Control = edit_handles.get(id)
		if c == null or h == null:
			continue
		var t := c.get_global_transform_with_canvas()
		h.position = t.origin
		h.size = c.size * c.scale
		h.queue_redraw()

func _edit_drag(id: String, h: Control, ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and ev.pressed:
		edit_sel = id
		_edit_refresh_sel()
		for k in edit_handles:
			(edit_handles[k] as Control).queue_redraw()
	elif ev is InputEventMouseMotion and (ev.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0 and edit_sel == id:
		var cur := _hud_cur(id)
		var sz := hud_root.size
		var ctr: Vector2 = Vector2(cur.x * sz.x, cur.y * sz.y) + ev.relative
		_hud_override(id, Vector2(ctr.x / sz.x, ctr.y / sz.y), cur.z)
		layout()

func _edit_refresh_sel() -> void:
	if edit_sel_lbl == null:
		return
	edit_sel_lbl.text = "Размер: " + HUD_NAMES[edit_sel]
	edit_sel_sl.set_value_no_signal(_hud_cur(edit_sel).z)

func _edit_row(vb: VBoxContainer, text: String, mn: float, mx: float, val: float, cb: Callable) -> Array:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 15)
	vb.add_child(l)
	var s := HSlider.new()
	s.min_value = mn
	s.max_value = mx
	s.step = 0.05
	s.value = val
	s.custom_minimum_size = Vector2(0, 26)
	s.value_changed.connect(cb)
	vb.add_child(s)
	return [l, s]

func _edit_panel() -> void:
	var port := hud_root.size.y > hud_root.size.x
	edit_panel = PanelContainer.new()
	edit_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var esb := StyleBoxFlat.new()
	esb.bg_color = Color(0.138, 0.099, 0.067, 0.96)
	esb.border_color = Color(0.83, 0.69, 0.35, 0.9)
	esb.set_border_width_all(2)
	esb.set_corner_radius_all(10)
	esb.set_content_margin_all(12)
	edit_panel.add_theme_stylebox_override("panel", esb)
	_put(edit_panel, 0.5, 0.0, -250, 150.0 if port else 8.0, 250, 150.0 + 20.0 if port else 28.0)
	edit_layer.add_child(edit_panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	edit_panel.add_child(vb)
	var t := Label.new()
	t.text = "Настройка интерфейса"
	t.add_theme_font_size_override("font_size", 20)
	t.add_theme_color_override("font_color", Color("e8c872"))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(t)
	var hint := Label.new()
	hint.text = "Перетаскивайте кнопки пальцем. Коснитесь кнопки, чтобы выбрать её и изменить размер."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", C_DIM)
	vb.add_child(hint)
	_edit_row(vb, "Размер всех кнопок", 0.7, 1.4, float(_cv("hud", "scale", 1.0)), func(v: float) -> void:
		main.cfg.set_value("hud", "scale", v)
		layout())
	var r := _edit_row(vb, "Размер: " + HUD_NAMES[edit_sel], 0.6, 2.0, _hud_cur(edit_sel).z, func(v: float) -> void:
		var cur := _hud_cur(edit_sel)
		_hud_override(edit_sel, Vector2(cur.x, cur.y), v)
		layout())
	edit_sel_lbl = r[0]
	edit_sel_sl = r[1]
	_edit_row(vb, "Прозрачность", 0.3, 1.0, float(_cv("hud", "alpha", 1.0)), func(v: float) -> void:
		main.cfg.set_value("hud", "alpha", v)
		layout())
	var mrow := HBoxContainer.new()
	mrow.add_theme_constant_override("separation", 8)
	vb.add_child(mrow)
	var ml := Label.new()
	ml.text = "Движение"
	ml.add_theme_font_size_override("font_size", 15)
	mrow.add_child(ml)
	var mo := OptionButton.new()
	for n in ["Тап и джойстик", "Только тап", "Только джойстик"]:
		mo.add_item(n)
	mo.selected = _ctl_mode()
	mo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mo.item_selected.connect(func(i: int) -> void:
		main.cfg.set_value("ctl", "mode", i)
		if joy != null:
			joy.visible = i != 1
		layout())
	mrow.add_child(mo)
	var br := HBoxContainer.new()
	br.add_theme_constant_override("separation", 8)
	vb.add_child(br)
	var rb: Button = main.mk_btn("Сбросить всё", func() -> void:
		if main.cfg.has_section("hud"):
			for k in main.cfg.get_section_keys("hud"):
				main.cfg.erase_section_key("hud", k)
		main.cfg.set_value("ctl", "mode", 0)
		_end_hud_edit(false)
		start_hud_edit(), 0, 44)
	rb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	br.add_child(rb)
	var ok: Button = main.mk_btn("Готово", func() -> void: _end_hud_edit(true), 0, 44)
	ok.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	br.add_child(ok)

func _end_hud_edit(save: bool) -> void:
	hud_edit = false
	if is_instance_valid(edit_layer):
		edit_layer.queue_free()
	edit_layer = null
	edit_handles.clear()
	if save:
		main.save_cfg()
	layout()

## --- окна «Персонаж» и «Умения», панель умений, описания баффов ---------------
const BAR_SLOTS := 7
const KIND_NAMES := {"dmg": "Атакующее умение", "buff": "Усиление", "heal": "Лечение", "gheal": "Лечение группы", "guard": "Защитное умение", "res": "Воскрешение", "bless": "Благословение", "passive": "Пассивное умение"}
var buff_info: Dictionary = {}
var char_info: Dictionary = {}

func _fmt_pct(x: float) -> String:
	return "%d%%" % int(round(x * 100.0))

func _kv(g: GridContainer, k: String, v: String, col: Color = Color("e9eef7")) -> void:
	var a := Label.new()
	a.text = k
	a.add_theme_font_size_override("font_size", 16)
	a.add_theme_color_override("font_color", C_DIM)
	a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.add_child(a)
	var b := Label.new()
	b.text = v
	b.add_theme_font_size_override("font_size", 16)
	b.add_theme_color_override("font_color", col)
	b.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	g.add_child(b)

## ряд вкладок: текущая подсвечена золотом
func _tabbar(vb: Control, names: Array, cur: int, cb: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	vb.add_child(row)
	for i in range(names.size()):
		var b := Button.new()
		b.text = str(names[i])
		b.custom_minimum_size = Vector2(0, 48)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		main.tab_style(b, i == cur, 18)
		var idx := i
		b.pressed.connect(func(): cb.call(idx))
		row.add_child(b)

## маленький вопросик рядом с пунктом: по нажатию — подсказка поверх окна
func _help_btn(parent: Control, title: String, text: String) -> void:
	var b := Button.new()
	b.text = "?"
	b.custom_minimum_size = Vector2(44, 44)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", 18)
	main.style_dark_btn(b, 20)
	b.pressed.connect(func(): _show_hint(title, text))
	parent.add_child(b)

func _show_hint(title: String, text: String) -> void:
	var old := hud.get_node_or_null("hint_layer")
	if old != null:
		old.queue_free()
	var dim := ColorRect.new()
	dim.name = "hint_layer"
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.z_index = 100
	hud.add_child(dim)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.add_child(cc)
	var p: PanelContainer = main.mk_panel(16)
	p.custom_minimum_size = Vector2(420, 0)
	cc.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	v.add_child(main.mk_label(title, 22, C_GOLD, true))
	v.add_child(main.mk_label(text, 17, C_TEXT, true))
	v.add_child(main.mk_btn("Понятно", func(): dim.queue_free(), 0, 46))

## Сообщество: вкладки слева, крупные карточки в центре, рейты и бонусы справа
var comm_tab := 0
const COMM_TABS := ["Сервис", "Общение", "Прогресс", "Настройки"]
const COMM_CARDS := [
	[["Карта мира", "Города, места охоты, телепорты", "map", 3], ["Задания дня", "Награды за каждый день", "daily", 9], ["Помощь", "Руководство игрока", "help", 11], ["Диагностика", "Связь и версия игры", "diag", 10]],
	[["Клан", "Состав, умения клана, значок", "clan", 5], ["Группа", "Играйте вместе: общий опыт", "party", 6], ["Обмен", "Передать вещи и адену", "trade", 7], ["Рейтинг", "Лучшие герои и кланы", "rank", 8]],
	[["Персонаж", "Характеристики и честь", "char", 0], ["Умения", "Активные и пассивные", "skills", 1], ["Инвентарь", "Вещи и экипировка", "bag", 2], ["Задания дня", "Награды за каждый день", "daily", 9]],
	[["Интерфейс", "Расставьте кнопки как удобно", "hud", 10], ["Настройки", "Звук, графика, управление", "settings", 11], ["К выбору героя", "Сменить персонажа", "chars", 4], ["Выйти из игры", "Выйти из аккаунта", "logout", 0]]]

func _info_box(title: String) -> VBoxContainer:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.025, 0.025, 0.93)
	sb.border_color = Color(C_GOLD, 0.5)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	pc.add_theme_stylebox_override("panel", sb)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	pc.add_child(vb)
	var tl: Label = main.flat_label(title, 17, Color("e8c872"))
	vb.add_child(tl)
	var ln := ColorRect.new()
	ln.color = Color(C_GOLD, 0.35)
	ln.custom_minimum_size = Vector2(0, 1)
	vb.add_child(ln)
	vb.set_meta("box", pc)
	return vb

func _rate_row(vb: VBoxContainer, name: String, val: String, col := Color("f3e3b0")) -> void:
	var hb := HBoxContainer.new()
	var a: Label = main.flat_label(name, 19, C_TEXT)
	a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(a)
	hb.add_child(main.flat_label(val, 19, col))
	vb.add_child(hb)

func show_community() -> void:
	open_kind = "community"
	var who := "%s  Ур. %d" % [str(info.get("name", "")), int(info.get("level", 1))]
	var body: VBoxContainer = main.big_window("Сообщество")
	main.win_head.add_child(main.head_chip(who, false))
	main.win_head.add_child(main.head_chip(_fmt_num(int(inv.get("adena", 0)))))
	var port: bool = main.portrait
	var tabs: BoxContainer = VBoxContainer.new() if not port else HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	for i in range(COMM_TABS.size()):
		var tb := Button.new()
		tb.text = COMM_TABS[i]
		tb.custom_minimum_size = Vector2(0, 56 if not port else 48)
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.alignment = HORIZONTAL_ALIGNMENT_LEFT if not port else HORIZONTAL_ALIGNMENT_CENTER
		main.tab_style(tb, i == comm_tab, 22 if not port else 16)
		var idx := i
		tb.pressed.connect(func():
			comm_tab = idx
			show_community())
		tabs.add_child(tb)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for c in COMM_CARDS[comm_tab]:
		var key: String = c[2]
		var tr := TextureRect.new()
		tr.texture = _itex("mn_%d" % int(c[3]))
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.custom_minimum_size = Vector2(110, 110) if not port else Vector2(64, 64)
		grid.add_child(main.big_card(str(c[0]), str(c[1]), tr, func(): _menu(key), 180.0 if not port else 156.0))
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 10)
	var rb := _info_box("РЕЙТЫ СЕРВЕРА")
	_rate_row(rb, "Опыт", main.server_rates.replace("x", "×"))
	_rate_row(rb, "Дроп", main.server_drop.replace("x", "×"))
	side.add_child(rb.get_meta("box"))
	var bb := _info_box("БОНУСЫ")
	if int(clan.get("has", 0)) == 1:
		_rate_row(bb, "Клан «%s»" % str(clan.get("name", "")), "опыт +%d%%" % int(clan.get("bonus", 0)), Color("8fe0a0"))
		var cp = clan.get("cpass", null)
		if typeof(cp) == TYPE_DICTIONARY:
			_rate_row(bb, str(cp.name), str(cp.desc), Color("8fe0a0"))
		_rate_row(bb, "Очки клана", str(int(clan.get("pts", 0))))
	else:
		_rate_row(bb, "Клан", "вы не состоите", C_DIM)
	_rate_row(bb, "Группа", "%d чел." % party.size() if party.size() > 1 else "нет", Color("8fe0a0") if party.size() > 1 else C_DIM)
	side.add_child(bb.get_meta("box"))
	side.add_child(main.gold_btn("Карта мира", func(): _menu("map"), 64, 24))
	if not port:
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 12)
		hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
		body.add_child(hb)
		tabs.custom_minimum_size = Vector2(230, 0)
		tabs.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		hb.add_child(tabs)
		hb.add_child(grid)
		side.custom_minimum_size = Vector2(330, 0)
		hb.add_child(side)
	else:
		body.add_child(tabs)
		var sc := ScrollContainer.new()
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		body.add_child(sc)
		var pv := VBoxContainer.new()
		pv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pv.add_theme_constant_override("separation", 10)
		sc.add_child(pv)
		pv.add_child(grid)
		pv.add_child(side)

func _sect(vb: Control, t: String) -> void:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", 17)
	l.add_theme_color_override("font_color", Color("e8c872"))
	vb.add_child(l)

func show_char() -> void:
	open_kind = "char"
	net.send_frame(0x33)
	_char_window()

func _char_window() -> void:
	var d := char_info
	var vb: VBoxContainer = main.modal("Персонаж")
	if d.is_empty():
		vb.add_child(main.mk_label("Загрузка…", 16, C_DIM))
		vb.add_child(main.mk_btn("Закрыть", _close_modal, 0, 48))
		return
	var head := "%s · %s %s" % [str(d.name), main.RACES[int(d.race)], main.CLASSES[int(d.cls)]]
	vb.add_child(main.mk_label(head, 18, Color("e9eef7")))
	var lvl_txt := "Уровень %d" % int(d.level)
	if int(d.prof) > 0 and PROF_NAMES.has(int(d.prof)):
		lvl_txt += " · " + str(PROF_NAMES[int(d.prof)])
	vb.add_child(main.mk_label(lvl_txt, 16, C_DIM))
	var span := maxf(1.0, float(d.expTo) - float(d.expFrom))
	var pr := ProgressBar.new()
	pr.min_value = 0.0
	pr.max_value = 1.0
	pr.value = clampf((float(d.exp) - float(d.expFrom)) / span, 0.0, 1.0)
	pr.show_percentage = false
	pr.custom_minimum_size = Vector2(0, 14)
	vb.add_child(pr)
	vb.add_child(main.mk_label("Опыт: %.1f%% до следующего уровня" % (pr.value * 100.0), 14, C_DIM))
	var scr := ScrollContainer.new()
	scr.custom_minimum_size = Vector2(0, 620 if main.portrait else 300)
	scr.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scr)
	var mc := MarginContainer.new()
	mc.add_theme_constant_override("margin_right", 24)
	mc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scr.add_child(mc)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 6)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mc.add_child(body)
	_sect(body, "Здоровье и мана")
	var g1 := GridContainer.new()
	g1.columns = 2
	body.add_child(g1)
	_kv(g1, "Здоровье", "%d / %d" % [int(d.hp), int(d.maxHp)], Color("ff8a8a"))
	_kv(g1, "Мана", "%d / %d" % [int(d.mp), int(d.maxMp)], Color("7fb8ff"))
	_kv(g1, "Восстановление здоровья", "+" + _fmt_pct(float(d.hpRegen)))
	_kv(g1, "Восстановление маны", "+" + _fmt_pct(float(d.mpRegen)))
	_sect(body, "Бой")
	var g2 := GridContainer.new()
	g2.columns = 2
	body.add_child(g2)
	_kv(g2, "Физическая атака", "%.1f" % float(d.patk))
	_kv(g2, "Магическая атака", "%.1f" % float(d.matk))
	_kv(g2, "Физическая защита", "%.1f" % float(d.pdef))
	_kv(g2, "Магическая защита", "%.1f" % float(d.mdef))
	_kv(g2, "Скорость атаки", str(int(d.atkSpd)))
	_kv(g2, "Скорость бега", str(int(d.speed)))
	_kv(g2, "Дальность удара", str(int(d.range)))
	_kv(g2, "Шанс критического удара", _fmt_pct(float(d.crit)))
	_kv(g2, "Шанс промаха", _fmt_pct(float(d.miss)))
	_kv(g2, "Уклонение", _fmt_pct(float(d.evade)))
	_kv(g2, "Снижение урона", _fmt_pct(float(d.dmgRed)))
	_kv(g2, "Перезарядка умений", "−" + _fmt_pct(float(d.cdr)))
	_sect(body, "PvP")
	var gp := GridContainer.new()
	gp.columns = 2
	body.add_child(gp)
	_kv(gp, "Звание", str(d.get("title", "Новобранец")), Color("ff9a8a"))
	_kv(gp, "Честь (можно потратить)", str(int(d.get("honor", 0))), Color("f5d36e"))
	_kv(gp, "Честь за всё время", str(int(d.get("total", 0))))
	if int(d.get("next", 0)) > 0:
		_kv(gp, "До следующего звания", str(int(d.next) - int(d.get("total", 0))))
	_kv(gp, "Побед / поражений", "%d / %d" % [int(d.get("kills", 0)), int(d.get("deaths", 0))])
	_kv(gp, "Серия побед (лучшая)", "%d (%d)" % [int(d.get("streak", 0)), int(d.get("best", 0))])
	_kv(gp, "Урон по игрокам", "+" + _fmt_pct(float(d.get("pvpDmg", 0))))
	_kv(gp, "Защита от игроков", "+" + _fmt_pct(float(d.get("pvpRed", 0))))
	_sect(body, "Бонусы")
	var g3 := GridContainer.new()
	g3.columns = 2
	body.add_child(g3)
	_kv(g3, "Опыт", "+" + _fmt_pct(float(d.expBonus)))
	_kv(g3, "Адена", "+" + _fmt_pct(float(d.adenaBonus)))
	_kv(g3, "Добыча", "+" + _fmt_pct(float(d.dropBonus)))
	_kv(g3, "Пассивных умений", str(int(d.passives)))
	_sect(body, "Прочее")
	var g4 := GridContainer.new()
	g4.columns = 2
	body.add_child(g4)
	_kv(g4, "Адена", str(int(d.adena)), Color("f5d36e"))
	_kv(g4, "Очки умений", str(int(d.sp)))
	_kv(g4, "Клан", str(d.clan) if str(d.clan) != "" else "нет")
	_kv(g4, "PvP", "включён" if int(d.pvp) == 1 else "выключен")
	if int(d.get("bot", 0)) == 1:
		_kv(g4, "Это", "бот сервера", Color("d8b45a"))
	var kar := int(d.karma)
	_kv(g4, "Убийств игроков (PK)", str(int(d.pk)), Color("ff8a8a") if kar > 0 else Color("e9eef7"))
	if kar > 0:
		_kv(g4, "Нужно убить монстров, чтобы очиститься", str(kar), Color("ff8a8a"))
	vb.add_child(main.mk_btn("Умения", show_skills, 0, 48))
	vb.add_child(main.mk_btn("Закрыть", _close_modal, 0, 48))

# --- умения
func _known_active() -> Dictionary:
	var k := {}
	for s in skills:
		if int(s.ok) == 1 and str(s.get("kind", "")) != "passive":
			k[int(s.id)] = s
	return k

func _bar_key() -> String:
	return str(info.get("name", "x"))

func _bar_load(known: Dictionary) -> Array:
	var key := _bar_key()
	var slots: Array = []
	var raw = main.cfg.get_value("bar", key, [])
	if raw is Array:
		slots = raw.duplicate()
	while slots.size() < BAR_SLOTS:
		slots.append(0)
	slots.resize(BAR_SLOTS)
	var rm: Array = main.cfg.get_value("bar", key + "_rm", [])
	var changed := false
	for i in range(BAR_SLOTS):
		if int(slots[i]) != 0 and not known.has(int(slots[i])):
			slots[i] = 0
			changed = true
	for sid in known:
		if slots.has(sid) or rm.has(sid):
			continue
		var j := slots.find(0)
		if j == -1:
			break
		slots[j] = sid
		changed = true
	if changed:
		main.cfg.set_value("bar", key, slots)
		main.save_cfg()
	return slots

func _bar_assign(sid: int, slot: int) -> void:
	var known := _known_active()
	var slots := _bar_load(known)
	for i in range(slots.size()):
		if int(slots[i]) == sid:
			slots[i] = 0
	slots[slot] = sid
	var key := _bar_key()
	var rm: Array = main.cfg.get_value("bar", key + "_rm", [])
	rm.erase(sid)
	main.cfg.set_value("bar", key, slots)
	main.cfg.set_value("bar", key + "_rm", rm)
	main.save_cfg()
	_rebuild_skills()

func _bar_remove(sid: int) -> void:
	var known := _known_active()
	var slots := _bar_load(known)
	for i in range(slots.size()):
		if int(slots[i]) == sid:
			slots[i] = 0
	var key := _bar_key()
	var rm: Array = main.cfg.get_value("bar", key + "_rm", [])
	if not rm.has(sid):
		rm.append(sid)
	main.cfg.set_value("bar", key, slots)
	main.cfg.set_value("bar", key + "_rm", rm)
	main.save_cfg()
	_rebuild_skills()

func _skill_by_id(sid: int) -> Dictionary:
	for s in skills:
		if int(s.id) == sid:
			return s
	return {}

func show_skills() -> void:
	open_kind = "skills"
	var vb: VBoxContainer = main.modal("Умения")
	var known := _known_active()
	var slots := _bar_load(known)
	_tabbar(vb, ["Активные", "Пассивные"], skill_tab, func(i): skill_tab = i; skill_sel = 0; show_skills())
	var want_passive := skill_tab == 1
	var scr := ScrollContainer.new()
	scr.custom_minimum_size = Vector2(0, 250 if main.portrait else 120)
	scr.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scr)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	scr.add_child(grid)
	var first := 0
	for s in skills:
		var is_p := str(s.get("kind", "")) == "passive"
		if is_p != want_passive:
			continue
		var sid := int(s.id)
		if first == 0:
			first = sid
		var ok := int(s.ok) == 1
		var b := Button.new()
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 56)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		b.icon = skill_icon(sid)
		b.expand_icon = false
		b.add_theme_constant_override("icon_max_width", 40)
		b.add_theme_font_size_override("font_size", 15)
		var sub := ("откроется с %d ур." % int(s.lvl)) if not ok else ("всегда" if want_passive else ("%d MP" % int(s.mp)))
		if not want_passive and ok and slots.find(sid) >= 0:
			sub += " · на панели"
		b.text = "%s\n%s" % [str(s.name), sub]
		b.modulate = Color(1.0, 0.9, 0.55) if sid == skill_sel else (Color.WHITE if ok else Color(0.62, 0.64, 0.7))
		b.pressed.connect(func(): skill_sel = sid; show_skills())
		grid.add_child(b)
	if skill_sel == 0 or _skill_by_id(skill_sel).is_empty() or (str(_skill_by_id(skill_sel).get("kind", "")) == "passive") != want_passive:
		skill_sel = first
	if skill_sel != 0:
		_skill_detail(vb, skill_sel)
	vb.add_child(main.mk_btn("Закрыть", _close_modal, 0, 48))

func show_skill_card(sid: int) -> void:
	var s := _skill_by_id(sid)
	if not s.is_empty():
		skill_tab = 1 if str(s.get("kind", "")) == "passive" else 0
		skill_sel = sid
	show_skills()

## карточка выбранного умения внутри окна: что делает, расход, кнопка «На панель»
func _skill_detail(vb: VBoxContainer, sid: int) -> void:
	var s := _skill_by_id(sid)
	var kind := str(s.get("kind", ""))
	var ok := int(s.ok) == 1
	var pnl := PanelContainer.new()
	var sbx := StyleBoxFlat.new()
	sbx.bg_color = Color(0.129, 0.098, 0.072, 0.95)
	sbx.set_corner_radius_all(8)
	sbx.set_border_width_all(1)
	sbx.border_color = Color("6b5a34")
	sbx.set_content_margin_all(10)
	pnl.add_theme_stylebox_override("panel", sbx)
	vb.add_child(pnl)
	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 6)
	pnl.add_child(dv)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	dv.add_child(top)
	var ic := TextureRect.new()
	ic.texture = skill_icon(sid)
	ic.custom_minimum_size = Vector2(64, 64)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	top.add_child(ic)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(col)
	col.add_child(main.mk_label(str(s.name), 20, C_GOLD))
	col.add_child(main.mk_label("%s · с %d уровня%s" % [str(KIND_NAMES.get(kind, "Умение")), int(s.lvl), "" if ok else " (пока недоступно)"], 14, C_DIM))
	if kind != "passive":
		var g := GridContainer.new()
		g.columns = 2
		dv.add_child(g)
		_kv(g, "Расход маны", "%d" % int(s.mp))
		_kv(g, "Перезарядка", "%d с" % int(round(float(s.cd) / 1000.0)))
		var rg := int(s.get("range", 0))
		_kv(g, "Дальность", "ближний бой" if rg <= 60 else str(rg))
		if int(s.get("aoe", 0)) == 1:
			_kv(g, "Область", "все враги вокруг")
		if int(s.get("dur", 0)) > 0:
			var du := int(s.dur) / 1000
			_kv(g, "Длительность", ("%d мин" % (du / 60)) if du >= 120 else ("%d с" % du))
	dv.add_child(main.mk_label(str(s.get("desc", "")), 16, Color("e9eef7"), true))
	if kind != "passive" and ok:
		var slots := _bar_load(_known_active())
		var pos := slots.find(sid)
		var brow := HBoxContainer.new()
		brow.add_theme_constant_override("separation", 8)
		dv.add_child(brow)
		var b1: Button = main.mk_btn("На панель" if pos < 0 else "Переставить (ячейка %d)" % (pos + 1), func(): show_slot_picker(sid), 0, 48)
		b1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		brow.add_child(b1)
		if pos >= 0:
			var b2: Button = main.mk_btn("Убрать", func():
				_bar_remove(sid)
				show_skills(), 0, 48)
			brow.add_child(b2)

func show_slot_picker(sid: int) -> void:
	open_kind = "slotpick"
	var s := _skill_by_id(sid)
	var vb: VBoxContainer = main.modal("На панель: " + str(s.get("name", "")))
	vb.add_child(main.mk_label("Выберите ячейку панели. Ячейка 1 самая левая. Если там уже есть умение, оно освободит место.", 15, C_DIM))
	var slots := _bar_load(_known_active())
	for i in range(BAR_SLOTS):
		var cur := int(slots[i])
		var nm := "пусто"
		if cur > 0:
			nm = str(_skill_by_id(cur).get("name", "?"))
		var idx := i
		var b: Button = main.mk_btn("Ячейка %d: %s" % [i + 1, nm], func():
			_bar_assign(sid, idx)
			show_skills(), 0, 48)
		if cur == sid:
			b.modulate = Color(1.0, 0.9, 0.55)
		vb.add_child(b)
	vb.add_child(main.mk_btn("Назад", show_skills, 0, 46))

# --- баффы: описание по нажатию
func show_buff_info(id: int) -> void:
	open_kind = "buffinfo"
	var inf: Dictionary = buff_info.get(id, {})
	var vb: VBoxContainer = main.modal(str(inf.get("n", "Бафф")))
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	vb.add_child(top)
	var ic := TextureRect.new()
	ic.texture = _buff_icon(id)
	ic.custom_minimum_size = Vector2(72, 72)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	top.add_child(ic)
	var left: float = float(buff_end.get(id, 0.0)) - Time.get_ticks_msec() / 1000.0
	var lt := "осталось %d мин %d с" % [int(left) / 60, int(left) % 60] if left >= 60.0 else "осталось %d с" % int(maxf(left, 0.0))
	var ltl: Label = main.mk_label(lt, 17, Color("e8c872"))
	ltl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ltl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(ltl)
	vb.add_child(main.mk_label(str(inf.get("d", "Описание недоступно.")), 18, Color("e9eef7")))
	vb.add_child(main.mk_label("Баффы пропадают, когда вас убивают, если нет Благословения.", 14, C_DIM))
	vb.add_child(main.mk_btn("Закрыть", _close_modal, 0, 48))

func layout() -> void:
	if hud_root == null or btn_atk == null:
		return
	var sz := hud_root.size
	var port := sz.y > sz.x
	var m := 16.0
	_put(btn_atk, 1.0, 1.0, -m - 120, -m - 120, -m, -m)
	_put(btn_hp, 1.0, 1.0, -m - 120 - 6 - 74, -m - 74, -m - 120 - 6, -m)
	_put(btn_mp, 1.0, 1.0, -m - 120 - 12 - 148, -m - 74, -m - 120 - 12 - 74, -m)
	_put(btn_stop, 1.0, 1.0, -m - 120 - 6 - 74, -m - 74 - 6 - 58, -m - 120 - 6, -m - 74 - 6)
	_put(btn_bag, 1.0, 1.0, -m - 120 - 12 - 148, -m - 74 - 6 - 58, -m - 120 - 12 - 74, -m - 74 - 6)
	# меню: в портрете один столбец, в горизонтальном два (чтобы не налезало на умения и зелья)
	for mg in menu_grids:
		(mg as GridContainer).columns = 4 if port else 5
	if port:
		_put(menu_box, 1.0, 0.0, -(sz.x - 8.0), 8, -8, minf(sz.y - 8.0, 620.0))
		_put(skill_row, 1.0, 1.0, -m - 8 * 84, -m - 120 - 18 - 76, -m, -m - 120 - 18)
	else:
		_put(menu_box, 1.0, 0.0, -560, 8, -8, sz.y - 8.0)
		_put(skill_row, 1.0, 1.0, -m - 120 - 12 - 148 - 10 - 7 * 84, -m - 92, -m - 120 - 12 - 148 - 10, -m)
	if port:
		_put(chat_panel, 0.0, 1.0, 10, -m - 120 - 10 - 76 - 10 - 185, sz.x - 10, -m - 120 - 10 - 76 - 10)
		_put(btn_pvp, 0.0, 1.0, 10, -m - 120 - 10 - 76 - 10 - 185 - 6 - 40, 124, -m - 120 - 10 - 76 - 10 - 185 - 6)
		_put(pvp_lbl, 0.0, 1.0, 132, -m - 120 - 10 - 76 - 10 - 185 - 6 - 34, 380, -m - 120 - 10 - 76 - 10 - 185 - 6 - 8)
	else:
		_put(chat_panel, 0.0, 1.0, 10, -196, 380, -10)
		_put(btn_pvp, 0.0, 1.0, 10, -196 - 6 - 40, 124, -196 - 6)
		_put(pvp_lbl, 0.0, 1.0, 132, -196 - 6 - 34, 380, -196 - 6 - 8)
	# джойстик: слева над чатом
	var jb := (-m - 120 - 10 - 76 - 10 - 185 - 6 - 40 - 10) if port else (-196.0 - 6 - 40 - 10)
	_put(joy, 0.0, 1.0, 16, jb - 176, 16 + 176, jb)
	buff_row.columns = 3 if port else 8
	buff_row.position = Vector2(326, 8)
	_hud_apply(port, sz)

const MENU_SECTIONS := [
	["ПЕРСОНАЖ", [["Персонаж", "char"], ["Умения", "skills"], ["Инвентарь", "bag"], ["Карта", "map"]]],
	["АКТИВНОСТИ", [["Задания дня", "daily"], ["Рейтинг", "rank"]]],
	["СООБЩЕСТВО", [["Сообщество", "community"], ["Клан", "clan"], ["Группа", "party"], ["Обмен", "trade"]]],
	["СИСТЕМА", [["Интерфейс", "hud"], ["Настройки", "settings"], ["Помощь", "help"], ["Диагностика", "diag"], ["К героям", "chars"], ["Выход", "logout"]]]]
const MENU_KIND := {"help": "help", "diag": "refresh", "chars": "users", "logout": "exit"}

func _toggle_menu() -> void:
	menu_box.visible = not menu_box.visible
	if menu_box.visible:
		menu_adena.text = _fmt_num(int(inv.get("adena", 0)))
		_refresh_me()
		menu_box.z_index = 40

func _fmt_num(n: int) -> String:
	var t := str(absi(n))
	var out := ""
	for k in range(t.length()):
		if k > 0 and (t.length() - k) % 3 == 0:
			out += " "
		out += t[k]
	return ("-" if n < 0 else "") + out

## Меню справа: шапка героя и крупные плитки по разделам
func _build_menu(root: Control) -> void:
	menu_box = PanelContainer.new()
	var sb: StyleBoxTexture = main.nine("panel", 0.3, 114, 114, 114, 114, Color.WHITE, true)
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 16
	sb.content_margin_bottom = 16
	menu_box.add_theme_stylebox_override("panel", sb)
	menu_box.clip_contents = true
	root.add_child(menu_box)
	var bg := TextureRect.new()
	bg.texture = load("res://art/brand/win_bg.jpg")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_box.add_child(bg)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 8)
	menu_box.add_child(outer)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	outer.add_child(head)
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 0)
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(hv)
	menu_name = main.flat_label("", 28, Color("f3e3b0"))
	menu_name.add_theme_font_size_override("font_size", 28)
	menu_name.clip_text = true
	menu_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	hv.add_child(menu_name)
	menu_head = main.flat_label("", 18, Color("e8c872"))
	hv.add_child(menu_head)
	var chip: PanelContainer = main.head_chip("0")
	menu_adena = (chip.get_child(0).get_child(1) as Label)
	head.add_child(chip)
	head.add_child(main.close_btn(func(): menu_box.visible = false))
	var ln := ColorRect.new()
	ln.color = Color(C_GOLD, 0.55)
	ln.custom_minimum_size = Vector2(0, 2)
	outer.add_child(ln)
	var msc := ScrollContainer.new()
	msc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	msc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(msc)
	var mvb := VBoxContainer.new()
	mvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mvb.add_theme_constant_override("separation", 6)
	msc.add_child(mvb)
	for sec in MENU_SECTIONS:
		var hl: Label = main.mk_label(sec[0], 17, Color("e8c872"), false)
		hl.add_theme_constant_override("outline_size", 0)
		mvb.add_child(hl)
		var g := GridContainer.new()
		g.columns = 5
		g.add_theme_constant_override("h_separation", 8)
		g.add_theme_constant_override("v_separation", 8)
		g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mvb.add_child(g)
		menu_grids.append(g)
		for it in sec[1]:
			var key: String = it[1]
			var ic: Control
			if MENU_ICON.has(key):
				var tr := TextureRect.new()
				tr.texture = _itex("mn_%d" % int(MENU_ICON[key]))
				tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				tr.custom_minimum_size = Vector2(46, 46)
				ic = tr
			else:
				ic = main.icon_ctl(str(MENU_KIND.get(key, "gear")), 40)
			var tile: Button = main.tile_btn(str(it[0]), ic, func(): _menu(key))
			g.add_child(tile)
	menu_box.visible = false

func _menu(key: String) -> void:
	menu_box.visible = false
	match key:
		"bag": show_inventory()
		"map": show_world_map()
		"community": show_community()
		"party": show_party()
		"trade": show_trade()
		"clan": show_clan()
		"settings": main.show_settings()
		"hud": start_hud_edit()
		"char": show_char()
		"skills": show_skills()
		"rank":
			rank_want = true
			net.send_frame(0x2D)
		"daily":
			daily_want = true
			net.send_frame(0x2C)
		"help": OS.shell_open(main.base + "/guide")
		"diag": main.show_diag()
		"chars": main.leave_to_chars()
		"logout": main.logout()

func _toggle_chat() -> void:
	chat_row.visible = not chat_row.visible
	if chat_row.visible:
		chat_edit.grab_focus()

func _chat_submit(text: String) -> void:
	text = text.strip_edges()
	chat_edit.text = ""
	if text == "":
		return
	var w := NetS.W()
	if text.begins_with("/"):
		var sp := text.find(" ")
		if sp > 1:
			w.put_u8(3)
			NetS.put_str(w, text.substr(sp + 1).strip_edges())
			NetS.put_str(w, text.substr(1, sp - 1))
			net.send_frame(0x13, w.data_array)
			return
	w.put_u8(chat_chan.selected)
	NetS.put_str(w, text)
	net.send_frame(0x13, w.data_array)

## крупная плашка посередине сверху (например, «Переподключение…»)
var banner: Label
func show_banner(text: String) -> void:
	if banner == null or not is_instance_valid(banner):
		banner = main.mk_label(text, 18, Color("ffd45e"), true)
		banner.position = Vector2(20, 130)
		banner.size = Vector2(main.get_viewport_rect().size.x - 40, 40)
		banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		banner.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
		banner.add_theme_constant_override("outline_size", 5)
		hud.add_child(banner)
	banner.text = text

func chat_add(ch: int, who: String, text: String, from_bot := false) -> void:
	var col := "#e9e4d4"
	var tag := ""
	match ch:
		1:
			col = "#ff8a5c"
			tag = "[Крик] "
		2:
			col = "#e0b85c"
			tag = "[Торг] "
		3:
			col = "#ff9be3"
			tag = "[Лично] "
		4:
			col = "#ff9be3"
			tag = "[Вы → %s] " % who
		5:
			col = "#8fe0a8"
			tag = "[Группа] "
		6:
			col = "#7fc8ff"
			tag = "[Клан] "
		9:
			col = "#7fd6c8"
	var t := text.replace("[", "[lb]")
	if ch == 4 or ch == 9 or who == "":
		chat_log.append_text("[color=%s]%s%s[/color]\n" % [col, tag, t])
	else:
		var bt := " [color=#b9a36a](бот)[/color][color=%s]" % col if from_bot else ""
		chat_log.append_text("[color=%s]%s%s%s: %s[/color]\n" % [col, tag, who.replace("[", "[lb]"), bt, t])

# ---------------------------------------------------------------- пакеты
func on_packet(op: int, r: StreamPeerBuffer) -> void:
	match op:
		0x06: _user_info(r)
		0x10: _spawn(r)
		0x11:
			var id := r.get_32()
			ents.erase(id)
			if id == target_id:
				_set_target(0)
		0x12:
			var id := r.get_32()
			if ents.has(id):
				var e: Dictionary = ents[id]
				e.x = r.get_float(); e.y = r.get_float()
				e.tx = r.get_float(); e.ty = r.get_float()
				e.speed = r.get_float(); e.moving = true
		0x1C:
			var id := r.get_32()
			if ents.has(id):
				var e: Dictionary = ents[id]
				e.x = r.get_float(); e.y = r.get_float(); e.moving = false
		0x13:
			var id := r.get_32()
			if ents.has(id):
				var e: Dictionary = ents[id]
				var old_hp := int(e.get("hp", 0))
				e.hp = r.get_32(); e.maxhp = r.get_32()
				if int(e.hp) - old_hp > maxi(12, int(float(e.maxhp) * 0.05)) and old_hp > 0 and not e.dead and Time.get_ticks_msec() - int(e.get("heal_t", 0)) > 900:
					e["heal_t"] = Time.get_ticks_msec()
					fx.heal(Vector2(e.x, e.y - 20))
					fx.sheet(Vector2(e.x, e.y + 6), "holy", 130.0, 0.7, -30.0)
					_float("+%d" % (int(e.hp) - old_hp), Vector2(e.x, e.y - 44), Color("6cf09a"), 1.1)
				if id == me_id:
					info.hp = e.hp; info.maxhp = e.maxhp
					info.mp = r.get_32(); info.maxmp = r.get_32()
					_refresh_me()
		0x14: _attack(r)
		0x15:
			var id := r.get_32()
			if ents.has(id):
				ents[id].dead = true
				ents[id].hp = 0
				ents[id].moving = false
				fxs.append({"k": "puff", "a": Vector2(ents[id].x, ents[id].y - 10), "b": Vector2.ZERO, "t": 0.0, "d": 0.7, "c": Color("c9c2b0")})
				var big_d: bool = int(ents[id].type) == 1 and int(ents[id].tpl) >= 23
				fx.death(Vector2(ents[id].x, ents[id].y - 14), big_d, Color("ff9a7a") if int(ents[id].type) == 1 else Color("9fb4ff"))
				if big_d:
					shake = maxf(shake, 9.0)
				elif id == me_id:
					shake = maxf(shake, 6.0)
				if id == me_id:
					main.sfx.play("me_die")
				else:
					_snd("mob_die", Vector2(ents[id].x, ents[id].y))
			if id == me_id:
				dead = true
				dead_box.visible = true
			if id == target_id:
				_set_target(0)
		0x16:
			var ch := r.get_u8()
			r.get_32()
			var who := NetS.read_str(r)
			var ctext := NetS.read_str(r)
			var from_bot: bool = r.get_position() < r.get_size() and r.get_u8() == 1
			chat_add(ch, who, ctext, from_bot)
		0x17:
			var tag := r.get_32()
			r.get_64()
			online = r.get_32()
			online_bots = r.get_32() if r.get_position() + 4 <= r.get_size() else 0
			if tag == ping_sent_at:
				ping_ms = Time.get_ticks_msec() - ping_sent_at
		0x18:
			var old_lv := int(info.get("level", 0))
			info.level = r.get_32()
			if old_lv > 0 and int(info.level) > old_lv:
				main.sfx.play("levelup")
				if ents.has(me_id):
					fx.levelup(Vector2(ents[me_id].x, ents[me_id].y))
					fx.sheet(Vector2(ents[me_id].x, ents[me_id].y + 10), "holy", 220.0, 1.0, -50.0)
					shake = maxf(shake, 5.0)
					_float("УРОВЕНЬ %d!" % int(info.level), Vector2(ents[me_id].x, ents[me_id].y - 80), Color("ffe27a"), 1.7)
			info.exp = r.get_64(); info.exp_l = r.get_64(); info.exp_n = r.get_64()
			info.sp = r.get_32()
			var got := r.get_32()
			if got > 0 and ents.has(me_id):
				_float("+%d опыта" % got, Vector2(ents[me_id].x, ents[me_id].y - 52), Color("e0b85c"))
			if ents.has(me_id):
				ents[me_id].level = info.level
			_refresh_me()
			_refresh_hint()
		0x19:
			var sm := NetS.read_str(r)
			chat_add(9, "", sm)
			_sys_sound(sm)
		0x1A: _set_target(r.get_32())
		0x20:
			var d = JSON.parse_string(NetS.read_str(r))
			if typeof(d) == TYPE_DICTIONARY:
				inv = d
				_after_inv()
		0x21:
			var d = JSON.parse_string(NetS.read_str(r))
			if typeof(d) == TYPE_DICTIONARY:
				defs = d.get("defs", {})
				slot_names = d.get("slots", [])
				ench = d.get("ench", {})
		0x22:
			var d = JSON.parse_string(NetS.read_str(r))
			if typeof(d) == TYPE_DICTIONARY:
				quests = d.get("list", [])
				_refresh_quest_lbl()
		0x23:
			var d = JSON.parse_string(NetS.read_str(r))
			if typeof(d) == TYPE_DICTIONARY:
				npc_data = d
				var k := str(d.get("kind", ""))
				if k == "shop":
					show_shop()
				elif k == "tp":
					show_tp()
				elif k == "master":
					show_master()
				elif k == "buff":
					show_buffer()
				elif k == "gate":
					show_gate()
				else:
					show_quest()
		0x26:
			var d = JSON.parse_string(NetS.read_str(r))
			if typeof(d) == TYPE_DICTIONARY:
				party = d.get("members", [])
				_refresh_party_lbl()
				if open_kind == "party":
					show_party()
		0x27:
			_party_invite(NetS.read_str(r))
		0x28:
			var d = JSON.parse_string(NetS.read_str(r))
			if typeof(d) == TYPE_DICTIONARY:
				var was_open := not trade.is_empty() and int(trade.get("open", 0)) == 1
				trade = d
				if int(d.get("open", 0)) == 1:
					if open_kind != "tradepick":
						show_trade()
				elif was_open and (open_kind == "trade" or open_kind == "tradepick"):
					_close_modal()
		0x29:
			_trade_invite(NetS.read_str(r))
		0x2A:
			var d = JSON.parse_string(NetS.read_str(r))
			if typeof(d) == TYPE_DICTIONARY:
				clan = d
				if open_kind == "clan":
					show_clan()
		0x30:
			var bd = JSON.parse_string(NetS.read_str(r))
			if typeof(bd) == TYPE_DICTIONARY:
				buff_end.clear()
				var nowb := Time.get_ticks_msec() / 1000.0
				for bb in bd.get("list", []):
					buff_end[int(bb.id)] = nowb + float(bb.left)
					buff_info[int(bb.id)] = {"n": str(bb.get("n", "")), "d": str(bb.get("d", ""))}
				buff_max = int(bd.get("max", 12))
				_refresh_buffs()
		0x34:
			var dd = JSON.parse_string(NetS.read_str(r))
			if typeof(dd) == TYPE_DICTIONARY:
				_duel_packet(dd)
		0x33:
			var cd = JSON.parse_string(NetS.read_str(r))
			if typeof(cd) == TYPE_DICTIONARY:
				char_info = cd
				if open_kind == "char":
					_char_window()
				elif open_kind == "shop" and str(npc_data.get("cur", "")) == "honor":
					show_shop()
		0x31:
			var ecid := r.get_32()
			_emb_store(ecid, NetS.read_str(r))
		0x32:
			var tid := r.get_32()
			var tcl := r.get_32()
			if ents.has(tid):
				ents[tid]["clan"] = tcl
				_want_emblem(tcl)
		0x2F:
			var pid := r.get_32()
			var pfl := r.get_u8()
			var pk := r.get_32()
			if ents.has(pid):
				ents[pid]["pf"] = pfl
			if pid == me_id:
				pvp_on = (pfl & 1) != 0
				karma = pk
				_refresh_pvp()
		0x2E:
			var rk = JSON.parse_string(NetS.read_str(r))
			if typeof(rk) == TYPE_DICTIONARY:
				rank = rk
				if rank_want or open_kind == "rank":
					rank_want = false
					show_rank()
		0x2D:
			var dd = JSON.parse_string(NetS.read_str(r))
			if typeof(dd) == TYPE_DICTIONARY:
				daily = dd
				if daily_want or open_kind == "daily":
					daily_want = false
					show_daily()
		0x2C:
			var sd = JSON.parse_string(NetS.read_str(r))
			if typeof(sd) == TYPE_DICTIONARY:
				siege = sd.get("castles", [])
				_siege_hud()
				if open_kind == "map":
					show_world_map()
		0x2B:
			var cn := NetS.read_str(r)
			_clan_invite(cn, NetS.read_str(r))
		0x24:
			var sid := r.get_32()
			var scd := r.get_32()
			if sid == -1:
				pot_cd["hp"] = Time.get_ticks_msec() + scd
				main.sfx.play("potion")
			elif sid == -2:
				pot_cd["mp"] = Time.get_ticks_msec() + scd
				main.sfx.play("potion")
			else:
				cds[sid] = Time.get_ticks_msec() + scd
				var scol := _skill_col(sid)
				last_cast = {"t": Time.get_ticks_msec(), "col": scol, "sid": sid}
				if ents.has(me_id):
					var mpc := Vector2(ents[me_id].x, ents[me_id].y)
					var sfn: String = fx.skill_sheet(sid)
					if sfn == "aura" or sfn == "holy":
						fx.sheet(mpc + Vector2(0, 8), sfn, 170.0, 0.7, -10.0)
					if _skill_aoe(sid):
						fx.aoe(mpc, 150.0, scol)
						shake = maxf(shake, 3.0)
					elif sid in [2, 24, 33, 21, 32, 40]:
						fx.buff(mpc, scol)
					else:
						fx.cast(mpc, scol)
				main.sfx.play("whirl" if (sid == 4 or sid == 7) else "skill", -3.0)
				if (sid == 4 or sid == 7) and ents.has(me_id):
					var mp0 := Vector2(ents[me_id].x, ents[me_id].y)
					fxs.append({"k": "whirl", "a": mp0, "b": mp0, "t": 0.0, "d": 0.5, "c": Color(1.0, 0.85, 0.5), "r": 150.0 if sid == 4 else 170.0})
		0x25:
			var d = JSON.parse_string(NetS.read_str(r))
			if typeof(d) == TYPE_DICTIONARY:
				skills = d.get("list", [])
				_rebuild_skills()
		0x1B:
			var id := r.get_32()
			if ents.has(id):
				if Vector2(ents[id].x, ents[id].y).distance_to(me_pos_or(id)) < 5000.0 or id == me_id:
					fx.teleport(Vector2(ents[id].x, ents[id].y))
				ents[id].x = r.get_float(); ents[id].y = r.get_float(); ents[id].moving = false
				fx.teleport(Vector2(ents[id].x, ents[id].y), Color(0.8, 0.9, 1.0))
				if id == me_id:
					cam.position = Vector2(ents[id].x, ents[id].y)
					cam.reset_smoothing()

func _user_info(r: StreamPeerBuffer) -> void:
	me_id = r.get_32()
	info = {}
	info.name = NetS.read_str(r)
	info.race = r.get_u8(); info.cls = r.get_u8(); info.sex = r.get_u8()
	info.level = r.get_32()
	info.exp = r.get_64(); info.exp_l = r.get_64(); info.exp_n = r.get_64()
	info.sp = r.get_32()
	info.hp = r.get_32(); info.maxhp = r.get_32()
	info.mp = r.get_32(); info.maxmp = r.get_32()
	info.patk = r.get_float(); info.pdef = r.get_float(); info.matk = r.get_float(); info.mdef = r.get_float()
	info.atkspd = r.get_32()
	info.speed = r.get_float()
	var x := r.get_float()
	var y := r.get_float()
	info.prof = r.get_u8() if r.get_available_bytes() > 0 else 0
	dead = false
	dead_box.visible = false
	if ents.has(me_id) and ents[me_id].get("maxhp", 0) > 0:
		var old: Dictionary = ents[me_id]
		old.level = info.level
		old.hp = info.hp
		old.maxhp = info.maxhp
		old.dead = false
		old.moving = false
		old.x = x
		old.y = y
		old.tx = x
		old.ty = y
		_refresh_me()
		return
	ents[me_id] = {"id": me_id, "type": 0, "tpl": int(info.race) * 10 + int(info.cls), "name": info.name, "x": x, "y": y, "tx": x, "ty": y,
		"level": info.level, "hp": info.hp, "maxhp": info.maxhp, "speed": info.speed, "moving": false, "dead": false}
	cam.position = Vector2(x, y)
	cam.reset_smoothing()
	_refresh_me()

func _spawn(r: StreamPeerBuffer) -> void:
	var id := r.get_32()
	var e := {"id": id}
	e.type = r.get_u8()
	e.tpl = r.get_32()
	e.name = NetS.read_str(r)
	e.x = r.get_float(); e.y = r.get_float()
	r.get_float()
	e.level = r.get_32()
	e.hp = r.get_32(); e.maxhp = r.get_32()
	e.speed = r.get_float()
	e.moving = r.get_u8() != 0
	e.tx = r.get_float(); e.ty = r.get_float()
	e.dead = r.get_u8() != 0
	e["pf"] = r.get_u8() if r.get_position() < r.get_size() else 0
	e["clan"] = r.get_32() if r.get_position() + 4 <= r.get_size() else 0
	if int(e.clan) > 0:
		_want_emblem(int(e.clan))
	e["born"] = Time.get_ticks_msec() / 1000.0 if id != me_id else -10.0
	ents[id] = e
	if id == me_id:
		dead = e.dead
		e["pf"] = (1 if pvp_on else 0) | (2 if karma > 0 else 0)

## звук события в точке мира: тише с расстоянием, далеко не слышно
func _snd(name: String, pos: Vector2, db := 0.0) -> void:
	if not ents.has(me_id):
		return
	var dist := pos.distance_to(Vector2(ents[me_id].x, ents[me_id].y))
	if dist > 560.0:
		return
	main.sfx.play(name, db - 14.0 * dist / 560.0)

var step_t := 0.0
var zone_chk := 0.0

## звуки по системным сообщениям сервера (усиление, торговля, задания)
func _sys_sound(m: String) -> void:
	if m.begins_with("Не получилось."):
		main.sfx.play("enchant_fail")
	elif m.contains(" усилено до +"):
		main.sfx.play("enchant_ok")
	elif m.begins_with("Куплено:") or m.begins_with("Продано:"):
		main.sfx.play("coin")
	elif m.begins_with("Задание принято") or (m.begins_with("Задание «") and (m.contains("сдано") or m.contains("» выполнено"))):
		main.sfx.play("quest")

func _audio_tick(delta: float) -> void:
	if not ents.has(me_id):
		return
	var me: Dictionary = ents[me_id]
	if me.moving and not dead:
		step_t -= delta
		if step_t <= 0.0:
			step_t = 0.34
			var zi := _zone_at(Vector2(me.x, me.y))
			var nm := "step_soft"
			if _near_town(Vector2(me.x, me.y), 260.0) or zi == 3:
				nm = "step_hard"
			elif zi == 2:
				nm = "step_snow"
			main.sfx.play(nm, -2.0, 0.12)
	zone_chk -= delta
	if zone_chk <= 0.0:
		zone_chk = 0.6
		if map_pin.x >= 0.0 and Vector2(me.x, me.y).distance_to(map_pin) < 220.0:
			map_pin = Vector2(-1, -1)
			chat_add(9, "", "Вы пришли на место, метка убрана.")
		main.sfx.set_music("zone%d" % clampi(_zone_at(Vector2(me.x, me.y)), 0, 3))

func _exit_tree() -> void:
	if main != null and main.sfx != null:
		main.sfx.set_music("")

func _attack(r: StreamPeerBuffer) -> void:
	var who := r.get_32()
	var whom := r.get_32()
	var dmg := r.get_32()
	var flag := r.get_u8()
	if ents.has(whom):
		var p := Vector2(ents[whom].x, ents[whom].y - 34)
		var col := Color("ffffff")
		var txt := str(dmg)
		if flag == 1:
			txt = "Промах"
			col = C_DIM
		elif flag == 2:
			txt = "%d!" % dmg
			col = Color("ffcf4a")
		elif whom == me_id:
			col = Color("ff6b6b")
		var fsz := 1.0
		if flag == 2:
			fsz = 1.55
		elif flag != 1 and dmg >= 100:
			fsz = 1.2
		_float(txt, p, col, fsz)
	if ents.has(who):
		var mage_att: bool = int(ents[who].type) == 0 and int(ents[who].tpl) % 10 == 1
		_snd("magic" if mage_att else "swing", Vector2(ents[who].x, ents[who].y), -4.0)
		if ents.has(whom):
			var wp := Vector2(ents[whom].x, ents[whom].y)
			if flag == 1:
				_snd("miss", wp)
			elif flag == 2:
				_snd("crit", wp)
			else:
				_snd("hit", wp)
			if whom == me_id and flag != 1:
				main.sfx.play("hurt", -3.0)
		ents[who].swing = 0.25
		if ents.has(whom) and who != whom:
			var dv := Vector2(ents[whom].x - ents[who].x, ents[whom].y - ents[who].y)
			if dv.length() > 1.0:
				ents[who]["swdir"] = dv.normalized()
				if absf(dv.x) > 6.0:
					ents[who]["face"] = 1.0 if dv.x > 0.0 else -1.0
	if ents.has(whom) and flag != 1:
		ents[whom]["hurt"] = 0.18
	if ents.has(who) and ents.has(whom) and flag != 1:
		var a := Vector2(ents[who].x, ents[who].y - 22)
		var b := Vector2(ents[whom].x, ents[whom].y - 22)
		var caster_mage: bool = int(ents[who].type) == 0 and int(ents[who].tpl) % 10 == 1
		if caster_mage:
			fxs.append({"k": "bolt", "a": a, "b": b, "t": 0.0, "d": 0.22, "c": Color("8fd0ff") if flag != 2 else Color("ffd24a")})
			for k in range(6):
				fx.add({"pos": a.lerp(b, float(k) / 6.0), "vel": Vector2.ZERO, "life": 0.3, "s0": 22.0, "s1": 4.0, "col": Color(0.55, 0.8, 1.0, 0.7), "tex": "glow", "rot": 0.0, "delay": 0.22 * float(k) / 6.0})
		elif int(ents[who].type) == 0:
			fxs.append({"k": "slash", "a": a, "b": b, "t": 0.0, "d": 0.26, "c": Color("f4f6fa") if flag != 2 else Color("ffd24a")})
		else:
			fxs.append({"k": "claw", "a": a, "b": b, "t": 0.0, "d": 0.28, "c": Color("ff8a7a")})
		if flag == 2:
			fxs.append({"k": "burst", "a": b, "b": b, "t": -0.05, "d": 0.4, "c": Color("ffd24a")})
		var hcol := Color("ffe9b0")
		if who == me_id and Time.get_ticks_msec() - int(last_cast.t) < 600:
			hcol = last_cast.col
		elif caster_mage:
			hcol = Color("8fd0ff")
		elif int(ents[who].type) == 1:
			hcol = Color("ff8a7a")
		fx.hit(b, hcol, flag == 2, (b - a).normalized())
		if who == me_id and Time.get_ticks_msec() - int(last_cast.t) < 700:
			var hsn: String = fx.skill_sheet(int(last_cast.sid))
			if hsn != "" and hsn != "aura" and hsn != "holy":
				fx.sheet(b + Vector2(0, 6), hsn, 150.0 if hsn != "slash" else 120.0, 0.5, -26.0)
		elif flag == 2:
			fx.sheet(b, "slash", 96.0, 0.35, -10.0)
		if whom == me_id:
			shake = maxf(shake, 2.5 if flag != 2 else 5.0)
		elif who == me_id and flag == 2:
			shake = maxf(shake, 3.0)

func _dust_col(pp: Vector2) -> Color:
	var z := _zone_at(pp)
	return [Color(0.62, 0.55, 0.42), Color(0.62, 0.62, 0.66), Color(0.92, 0.95, 1.0), Color(0.45, 0.36, 0.34)][clampi(z, 0, 3)]

func _float(t: String, p: Vector2, c: Color, sz := 1.0) -> void:
	floats.append({"t": t, "p": p + Vector2(randf_range(-12.0, 12.0), 0.0), "c": c, "a": 0.0, "sz": sz, "vx": randf_range(-14.0, 14.0)})

func me_pos_or(id: int) -> Vector2:
	if ents.has(me_id):
		return Vector2(ents[me_id].x, ents[me_id].y)
	return Vector2(ents[id].x, ents[id].y)

## цвет эффекта по номеру умения: огонь, лёд, молния, свет, ветер, сталь
func _skill_col(sid: int) -> Color:
	if sid in [13, 9, 20, 27, 34]:
		return Color("ff7a3a")
	if sid in [12, 16, 18]:
		return Color("7fd4ff")
	if sid in [15, 17, 28]:
		return Color("e8e060")
	if sid in [31, 23, 35, 14, 29, 36, 30, 41, 40]:
		return Color("fff0a0")
	if sid == 11:
		return Color("a8f0c0")
	if sid in [2, 24, 33, 21, 32]:
		return Color("ffd45e")
	return Color("ffe9b0")

func _skill_aoe(sid: int) -> bool:
	return sid in [4, 7, 16, 19, 34]

func _refresh_me() -> void:
	if info.is_empty():
		return
	lbl_me.text = str(info.name)
	lbl_lv.text = "Lv.%d" % int(info.level)
	if menu_head != null:
		menu_name.text = str(info.name)
		menu_head.text = "Ур. %d · %s" % [int(info.level), str(main.CLASSES[clampi(int(info.get("cls", 0)), 0, main.CLASSES.size() - 1)])]
	lbl_hpv.text = "%d / %d" % [int(info.hp), int(info.maxhp)]
	lbl_mpv.text = "%d / %d" % [int(info.mp), int(info.maxmp)]
	_set_fill(bar_hp, float(info.hp), float(info.maxhp))
	_set_fill(bar_mp, float(info.mp), float(info.maxmp))
	if ents.has(me_id):
		_set_face(int(ents[me_id].tpl))
	var span := float(info.exp_n - info.exp_l)
	bar_exp.max_value = max(1.0, span)
	bar_exp.value = float(info.exp - info.exp_l)

func _set_target(id: int) -> void:
	target_id = id if ents.has(id) else 0
	_refresh_target()

func _refresh_target() -> void:
	tgt_panel.visible = target_id != 0 and ents.has(target_id)
	if tgt_panel.visible:
		var e: Dictionary = ents[target_id]
		lbl_tgt.text = "%s  ур. %d" % [e.name, e.level]
		bar_tgt.max_value = max(1, e.maxhp)
		bar_tgt.value = e.hp
		btn_duel.visible = int(e.type) == 0 and int(e.id) != me_id and int(info.get("level", 1)) >= 15 and duel_id == 0

# ---------------------------------------------------------------- ввод
func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		if dead or me_id == 0:
			return
		menu_box.visible = false
		var p := get_global_mouse_position()
		var best := 0
		var bd := 50.0
		for id in ents:
			if id == me_id:
				continue
			var e: Dictionary = ents[id]
			# жители: тело и подпись над ним нажимаются одинаково, палец на телефоне неточный
			var d := Vector2(e.x, e.y - (34.0 if e.type == 2 else 8.0)).distance_to(p)
			if e.type == 2:
				d = minf(d, Vector2(e.x, e.y).distance_to(p)) * 0.8
				if str(WD.NPC_KIND.get(int(e.tpl), "")) == "sign":
					d = maxf(0.0, _sign_center(Vector2(e.x, e.y)).distance_to(p) - 30.0) * 0.8
			if d < bd:
				bd = d
				best = id
		if best != 0 and ents[best].type == 2:
			_npc_click(best)
		elif best != 0:
			_set_target(best)
			net.send_i32(0x11, best)
			if (ents[best].type == 1 or _pvp_target(ents[best])) and not ents[best].dead:
				net.send_i32(0x12, best)
		else:
			if _ctl_mode() == 2:
				return
			p = p.clamp(Vector2.ZERO, Vector2(WORLD_W, WORLD_H))
			marker = p
			marker_t = 1.0
			var w := NetS.W()
			w.put_float(p.x)
			w.put_float(p.y)
			net.send_frame(0x10, w.data_array)

func do_attack() -> void:
	if dead or not ents.has(me_id):
		return
	var tid := target_id
	if tid == 0 or not ents.has(tid) or ents[tid].dead or (ents[tid].type != 1 and not _pvp_target(ents[tid])):
		var me: Dictionary = ents[me_id]
		var bd := 450.0
		tid = 0
		for id in ents:
			var e: Dictionary = ents[id]
			if e.type == 1 and not e.dead:
				var d := Vector2(e.x - me.x, e.y - me.y).length()
				if d < bd:
					bd = d
					tid = id
		if tid == 0:
			chat_add(9, "", "Рядом нет целей для атаки")
			return
		_set_target(tid)
		net.send_i32(0x11, tid)
	net.send_i32(0x12, tid)

# ---------------------------------------------------------------- кадр
func _process(delta: float) -> void:
	_joy_tick(delta)
	if shake > 0.05:
		cam.offset = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * shake
		shake = maxf(0.0, shake - delta * 22.0)
	elif cam.offset != Vector2.ZERO:
		cam.offset = Vector2.ZERO
	aura_t += delta
	if aura_t > 0.14 and ents.has(me_id):
		aura_t = 0.0
		var mpa := Vector2(ents[me_id].x, ents[me_id].y)
		for ea in ents.values():
			if int(ea.type) == 1 and int(ea.tpl) >= 23 and not ea.dead and Vector2(ea.x, ea.y).distance_to(mpa) < 900.0:
				fx.boss_aura(Vector2(ea.x, ea.y), Color(1.0, 0.45, 0.25, 0.8))
	buff_acc += delta
	if buff_acc >= 1.0:
		buff_acc = 0.0
		if not buff_end.is_empty():
			_refresh_buffs()
	_audio_tick(delta)
	for id in ents:
		var e: Dictionary = ents[id]
		if e.get("swing", 0.0) > 0.0:
			e.swing -= delta
		if e.get("hurt", 0.0) > 0.0:
			e.hurt -= delta
		if e.moving and not e.dead:
			var wph: float = e.get("walk", 0.0)
			var nph := wph + delta * 11.0
			if fmod(nph, PI) < fmod(wph, PI) and fxs.size() < 70:
				fxs.append({"k": "dust", "a": Vector2(e.x, e.y + 8.0), "b": Vector2(e.x, e.y), "t": 0.0, "d": 0.4, "c": _dust_col(Vector2(e.x, e.y))})
			e["walk"] = fmod(nph, TAU * 4.0)
		if e.moving and not e.dead:
			var to := Vector2(e.tx - e.x, e.ty - e.y)
			var step: float = e.speed * delta
			if to.length() <= step:
				e.x = e.tx
				e.y = e.ty
				e.moving = false
			else:
				var n := to.normalized() * step
				e.x += n.x
				e.y += n.y
	if ents.has(me_id):
		cam.position = Vector2(ents[me_id].x, ents[me_id].y)
		if pending_npc != 0:
			if not ents.has(pending_npc):
				pending_npc = 0
			elif Vector2(ents[me_id].x - ents[pending_npc].x, ents[me_id].y - ents[pending_npc].y).length() < 170.0:
				net.send_i32(0x23, pending_npc)
				pending_npc = 0
	if mini != null:
		mini.queue_redraw()
	_tick_skills()
	_tick_potions()
	var i := floats.size() - 1
	while i >= 0:
		floats[i].a += delta
		floats[i].p.y -= (60.0 if floats[i].a < 0.25 else 30.0) * delta
		floats[i].p.x += float(floats[i].get("vx", 0.0)) * delta
		if floats[i].a > 1.1 + 0.3 * (float(floats[i].get("sz", 1.0)) - 1.0):
			floats.remove_at(i)
		i -= 1
	var fi := fxs.size() - 1
	while fi >= 0:
		var fx: Dictionary = fxs[fi]
		fx.t += delta
		if fx.t >= fx.d:
			if fx.k == "bolt":
				fxs.append({"k": "burst", "a": fx.b, "b": fx.b, "t": 0.0, "d": 0.3, "c": fx.c})
			fxs.remove_at(fi)
		fi -= 1
	if marker_t > 0.0:
		marker_t -= delta * 1.6
	ping_timer -= delta
	if ping_timer <= 0.0:
		ping_timer = 10.0
		ping_sent_at = Time.get_ticks_msec()
		net.send_i32(0x14, ping_sent_at)
	lbl_net.text = "%d мс · онлайн %d" % [ping_ms, online] + (" (+%d бот.)" % online_bots if online_bots > 0 else "") + (" · %d FPS" % Engine.get_frames_per_second() if main.cfg.get_value("ui", "fps", false) else "")
	if target_id != 0:
		if ents.has(target_id):
			_refresh_target()
		else:
			_set_target(0)
	queue_redraw()

# ---------------------------------------------------------------- рисование
func _draw() -> void:
	var q: int = main.cfg.get_value("gfx", "quality", 1)
	var font := ThemeDB.fallback_font
	var c := cam.get_screen_center_position() if cam != null else VILLAGE
	var half := Vector2(760, 440)
	var lo := c - half
	var hi := c + half
	# земля
	draw_rect(Rect2(-400, -400, WORLD_W + 800, WORLD_H + 800), Color("141c18"))
	_draw_ground(lo, hi)
	_draw_roads(lo, hi)
	_draw_dungeon(lo, hi)
	draw_rect(Rect2(0, 0, WORLD_W, WORLD_H), Color("3b4f43"), false, 6.0)
	# площади селений (под существами)
	for t in TOWNS:
		var tp: Vector2 = t.p
		if tp.x < lo.x - 700 or tp.x > hi.x + 700 or tp.y < lo.y - 700 or tp.y > hi.y + 700:
			continue
		_draw_plaza(t, lo, hi)
	# метка движения
	if marker_t > 0.0:
		draw_arc(marker, 10.0 + (1.0 - marker_t) * 14.0, 0, TAU, 24, Color(0.45, 0.9, 0.8, marker_t), 2.0)
	_draw_castle_zones(font)
	_draw_war_zone(font)
	# существа и украшения, по глубине
	var list: Array = []
	for e in ents.values():
		list.append({"y": float(e.y), "e": e})
	if q >= 1:
		_collect_decor(list, lo, hi)
	list.sort_custom(func(a, b): return a.y < b.y)
	var my_lvl: int = info.get("level", 1)
	var tnow := Time.get_ticks_msec() / 1000.0
	var sha_a: float = 0.85 - 0.5 * (atmos.night if atmos != null else 0.0)
	if q >= 1 and atmos != null and atmos.shadow_tex != null:
		for it in list:
			if it.has("t"):
				var st2: Texture2D = it.t
				var sp: Vector2 = it.p
				var sw: float = st2.get_width() * float(it.s)
				var wide := sw * (0.62 if bool(it.get("w", false)) else 0.8)
				draw_texture_rect(atmos.shadow_tex, Rect2(sp + Vector2(wide * 0.12 - wide * 0.5, -wide * 0.11), Vector2(wide, wide * 0.3)), false, Color(0, 0, 0, sha_a))
	var fdt := clampf(tnow - fade_last, 0.0, 0.1)
	fade_last = tnow
	var mex := -99999.0
	var mey := -99999.0
	if me_id != 0 and ents.has(me_id):
		mex = float(ents[me_id].x)
		mey = float(ents[me_id].y)
	for it in list:
		if it.has("e"):
			var e: Dictionary = it.e
			var p := Vector2(e.x, e.y)
			if p.x < lo.x - 60 or p.x > hi.x + 60 or p.y < lo.y - 60 or p.y > hi.y + 60:
				continue
			_draw_ent(e, p, font, q, my_lvl)
		else:
			var dt: Texture2D = it.t
			var dp: Vector2 = it.p
			var sc: float = it.s
			var sz := dt.get_size() * sc
			if it.has("fire"):
				_draw_campfire(dt, dp, sz, float(it.f), tnow)
				continue
			if it.has("neff"):
				draw_texture_rect(dt, Rect2(dp - Vector2(sz.x * 0.5, sz.y), sz), false)
				_draw_neff_glow(dp, sz, float(it.seed), font)
				continue
			if it.has("hs"):
				# дом, за которым стоит герой, становится полупрозрачным, чтобы персонажа не терять из виду
				var hk := Vector2i(int(dp.x), int(dp.y))
				var cur: float = house_fade.get(hk, 1.0)
				var tgt := 1.0
				if absf(mex - dp.x) < sz.x * 0.46 and dp.y - mey > -12.0 and dp.y - mey < sz.y * 0.92:
					tgt = 0.32
				if absf(cur - tgt) > 0.004:
					cur = lerpf(cur, tgt, minf(1.0, fdt * 9.0))
					house_fade[hk] = cur
				draw_texture_rect(dt, Rect2(dp - Vector2(sz.x * 0.5, sz.y * it.f), sz), false, Color(1, 1, 1, cur))
				continue
			if q >= 1 and bool(it.get("w", false)):
				var sk := sin(tnow * 1.25 + dp.x * 0.013 + dp.y * 0.007) * 0.035
				draw_set_transform_matrix(Transform2D(Vector2(1, 0), Vector2(sk, 1), Vector2(-sk * dp.y, 0)))
				draw_texture_rect(dt, Rect2(dp - Vector2(sz.x * 0.5, sz.y * it.f), sz), false)
				draw_set_transform_matrix(Transform2D.IDENTITY)
			else:
				draw_texture_rect(dt, Rect2(dp - Vector2(sz.x * 0.5, sz.y * it.f), sz), false)
	# эффекты ударов
	for fx in fxs:
		_draw_fx(fx)

var fade_last := 0.0
var house_fade: Dictionary = {}

## костёр: нарисованы только брёвна, а пламя живое — три языка разной высоты качаются и мерцают
func _draw_campfire(tex: Texture2D, dp: Vector2, sz: Vector2, f: float, tnow: float) -> void:
	var top := dp.y - sz.y * f
	var cut := 0.58
	var log_rect := Rect2(Vector2(dp.x - sz.x * 0.5, top + sz.y * cut), Vector2(sz.x, sz.y * (1.0 - cut)))
	draw_texture_rect_region(tex, log_rect, Rect2(0.0, tex.get_height() * cut, tex.get_width(), tex.get_height() * (1.0 - cut)))
	var base := Vector2(dp.x, top + sz.y * (cut + 0.1))
	var k := sz.y / 54.0
	var ph := dp.x * 0.37 + dp.y * 0.11
	_flame(base, 30.0 * k, 44.0 * k, ph, tnow, Color(1.0, 0.38, 0.06, 0.96))
	_flame(base + Vector2(-5.0 * k, 0), 18.0 * k, 32.0 * k, ph + 2.1, tnow, Color(1.0, 0.55, 0.1, 0.9))
	_flame(base + Vector2(5.0 * k, 0), 18.0 * k, 28.0 * k, ph + 4.3, tnow, Color(1.0, 0.55, 0.1, 0.9))
	_flame(base, 21.0 * k, 33.0 * k, ph + 1.0, tnow, Color(1.0, 0.76, 0.18, 0.96))
	_flame(base + Vector2(0, -1.0 * k), 11.0 * k, 20.0 * k, ph + 3.0, tnow, Color(1.0, 0.96, 0.7, 0.97))

func _flame(base: Vector2, w: float, h: float, ph: float, tnow: float, col: Color) -> void:
	var hh := h * (0.86 + 0.14 * sin(tnow * 9.0 + ph * 3.0) * sin(tnow * 5.3 + ph))
	var sway := sin(tnow * 6.5 + ph) * w * 0.22 + sin(tnow * 11.0 + ph * 2.0) * w * 0.08
	var n := 9
	var left: PackedVector2Array = PackedVector2Array()
	var right: PackedVector2Array = PackedVector2Array()
	for i in range(n + 1):
		var u := float(i) / float(n)
		var half := w * 0.5 * pow(sin(PI * pow(u, 0.62)), 0.9) * (1.0 - 0.1 * u)
		var cx := sway * u * u
		left.append(base + Vector2(cx - half, -hh * u))
		right.append(base + Vector2(cx + half, -hh * u))
	right.reverse()
	left.append_array(right)
	draw_colored_polygon(left, col)

## Подписи, полоски здоровья и числа урона рисуются поверх ночного затемнения, чтобы читались всегда
func _draw_labels(ci: CanvasItem) -> void:
	if not visible or cam == null:
		return
	var q: int = main.cfg.get_value("gfx", "quality", 1)
	var font := ThemeDB.fallback_font
	var c := cam.get_screen_center_position()
	var lo := c - Vector2(760, 440)
	var hi := c + Vector2(760, 440)
	var my_lvl: int = info.get("level", 1)
	for e in ents.values():
		var p := Vector2(e.x, e.y)
		if p.x < lo.x - 60 or p.x > hi.x + 60 or p.y < lo.y - 60 or p.y > hi.y + 60:
			continue
		if e.type == 2:
			if str(WD.NPC_KIND.get(int(e.tpl), "")) == "sign":
				continue
			var is_shop: bool = e.tpl == 1 or e.tpl == 4 or e.tpl == 9 or e.tpl == 13
			var is_tp: bool = e.tpl == 3 or e.tpl == 6 or e.tpl == 11 or e.tpl == 15
			var is_master: bool = e.tpl == 7 or e.tpl == 8 or e.tpl == 12 or e.tpl == 16
			var is_buff: bool = e.tpl >= 17 and e.tpl <= 20
			var is_gate: bool = str(WD.NPC_KIND.get(int(e.tpl), "")) == "gate"
			var mark := "$" if is_shop else ("»" if (is_tp or is_gate) else ("+" if is_master else ("*" if is_buff else "!")))
			var bob := sin(Time.get_ticks_msec() / 250.0) * 3.0
			ci.draw_string(font, p + Vector2(-20, -34 + bob), mark, HORIZONTAL_ALIGNMENT_CENTER, 40, 24, Color("ffd24a"))
			ci.draw_string(font, p + Vector2(-80, -48), e.name, HORIZONTAL_ALIGNMENT_CENTER, 160, 14, Color(0, 0, 0, 0.8))
			ci.draw_string(font, p + Vector2(-80.5, -48.5), e.name, HORIZONTAL_ALIGNMENT_CENTER, 160, 14, Color("ffd24a"))
			continue
		var is_me: bool = e.id == me_id
		var mob: bool = e.type == 1
		var r := 13.0
		if mob:
			r = 11.0 + minf(float(e.tpl), 22.0) * 1.6 + (26.0 if int(e.tpl) >= 23 else 0.0)
		var nm_col := Color.WHITE
		if mob:
			var d := int(e.level) - my_lvl
			nm_col = Color("ff7b6b") if d >= 4 else (Color("ffd24a") if d >= 1 else (Color.WHITE if d >= -3 else Color("a69888")))
			if int(e.tpl) >= 23:
				nm_col = Color("d98bff")
		elif is_me:
			nm_col = Color("7fe0d0")
		if not mob and e.type == 0:
			var pf := int(e.get("pf", 0))
			if (pf & 2) != 0:
				nm_col = Color("ff3b30")
			elif (pf & 1) != 0:
				nm_col = Color("ffa24a")
		var label: String = "%s" % e.name if not mob else "%s (%d)" % [e.name, e.level]
		if mob and int(e.tpl) >= 23:
			label = "[РБ] " + label
		if q >= 1 or e.id == target_id or is_me:
			ci.draw_string(font, p + Vector2(-80, -r - 16), label, HORIZONTAL_ALIGNMENT_CENTER, 160, 14, Color(0, 0, 0, 0.8))
			ci.draw_string(font, p + Vector2(-80.5, -r - 16.5), label, HORIZONTAL_ALIGNMENT_CENTER, 160, 14, nm_col)
			if not mob and e.type == 0 and (int(e.get("pf", 0)) & 4) != 0:
				var bw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
				var br := Rect2(p.x + bw / 2.0 + 4.0, p.y - r - 28.0, 26.0, 13.0)
				ci.draw_rect(br, Color(0.16, 0.11, 0.05, 0.92))
				ci.draw_rect(br, Color(0.85, 0.68, 0.3, 0.95), false, 1.0)
				ci.draw_string(font, Vector2(br.position.x, br.position.y + 10.5), "БОТ", HORIZONTAL_ALIGNMENT_CENTER, 26, 9, Color(0.98, 0.86, 0.5))
			var ecid := int(e.get("clan", 0))
			if is_me and ecid == 0:
				ecid = int(clan.get("id", 0))
				_want_emblem(ecid)
			if e.type == 0 and ecid > 0:
				var etex = emblems.get(ecid, null)
				if etex != null:
					var tw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
					var ex := p.x - tw / 2.0 - 21.0
					var ey := p.y - r - 27.0
					ci.draw_rect(Rect2(ex - 1.0, ey - 1.0, 18.0, 14.0), Color(0, 0, 0, 0.75))
					ci.draw_texture_rect(etex, Rect2(ex, ey, 16.0, 12.0), false)
		if not e.dead and e.maxhp > 0 and (e.hp < e.maxhp or e.id == target_id):
			var w := 36.0 if not (mob and int(e.tpl) >= 23) else 84.0
			var k := clampf(float(e.hp) / float(e.maxhp), 0.0, 1.0)
			ci.draw_rect(Rect2(p.x - w / 2.0, p.y - r - 9.0, w, 4.0), Color(0, 0, 0, 0.7))
			ci.draw_rect(Rect2(p.x - w / 2.0, p.y - r - 9.0, w * k, 4.0), Color("d9534f") if mob else Color("5cb85c"))
	for t in TOWNS:
		var tn: Vector2 = t.p + Vector2(-130, -float(t.r) - 90.0)
		if tn.x < lo.x - 300 or tn.x > hi.x + 300 or tn.y < lo.y - 100 or tn.y > hi.y + 100:
			continue
		ci.draw_string(font, tn + Vector2(1, 1), str(t.name), HORIZONTAL_ALIGNMENT_CENTER, 260, 22, Color(0, 0, 0, 0.85))
		ci.draw_string(font, tn, str(t.name), HORIZONTAL_ALIGNMENT_CENTER, 260, 22, Color(0.98, 0.88, 0.55, 0.95))
	for f in floats:
		var life := 1.1 + 0.3 * (float(f.sz) - 1.0)
		var al := clampf(1.0 - f.a / life, 0.0, 1.0)
		al = minf(1.0, al * 2.2)
		var pop := 1.0 + 0.6 * maxf(0.0, 1.0 - f.a / 0.14)
		var fs := int(round(20.0 * float(f.sz) * pop))
		var wdt := 220.0
		ci.draw_string_outline(font, f.p + Vector2(-wdt * 0.5, 0), f.t, HORIZONTAL_ALIGNMENT_CENTER, wdt, fs, 5, Color(0, 0, 0, al * 0.9))
		ci.draw_string(font, f.p + Vector2(-wdt * 0.5, 0), f.t, HORIZONTAL_ALIGNMENT_CENTER, wdt, fs, Color(f.c.r, f.c.g, f.c.b, al))
	if hint_tpl != -1 and ents.has(me_id):
		var mp := Vector2(ents[me_id].x, ents[me_id].y)
		var best_d := 1e9
		var bp := Vector2.ZERO
		for e2 in ents.values():
			if int(e2.type) != 2:
				continue
			var nm: String = str(e2.name)
			var okn: bool = (int(e2.tpl) == hint_tpl or int(WD.NPC_QG.get(int(e2.tpl), -1)) == hint_tpl) if hint_tpl >= 0 else (nm.begins_with("Староста") or nm.begins_with("Старейшина") or nm.begins_with("Ярл") or nm.begins_with("Вождь") or nm.begins_with("Хранитель"))
			if okn:
				var dd := Vector2(e2.x, e2.y).distance_to(mp)
				if dd < best_d:
					best_d = dd
					bp = Vector2(e2.x, e2.y)
		if best_d < 1e8 and best_d < 1400.0:
			var bob := sin(Time.get_ticks_msec() / 220.0) * 5.0
			var tip := bp + Vector2(0, -86 + bob)
			var gold := Color("ffd45e")
			ci.draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-11, -17), tip + Vector2(11, -17)]), gold)
			ci.draw_rect(Rect2(tip + Vector2(-4, -32), Vector2(8, 15)), gold)
			ci.draw_polyline(PackedVector2Array([tip, tip + Vector2(-11, -17), tip + Vector2(-4, -17), tip + Vector2(-4, -32), tip + Vector2(4, -32), tip + Vector2(4, -17), tip + Vector2(11, -17), tip]), Color(0.2, 0.12, 0.0, 0.9), 1.5)


func _draw_fx(fx: Dictionary) -> void:
	if fx.t < 0.0:
		return
	var u: float = clampf(fx.t / fx.d, 0.0, 1.0)
	var c: Color = fx.c
	var a: Vector2 = fx.a
	var b: Vector2 = fx.b
	match str(fx.k):
		"bolt":
			var pos := a.lerp(b, u)
			var dir := (b - a).normalized()
			for k in range(6):
				var q := pos - dir * float(k) * 7.0
				draw_circle(q, 6.0 - float(k) * 0.8, Color(c.r, c.g, c.b, 0.55 - float(k) * 0.08))
			draw_circle(pos, 11.0, Color(c.r, c.g, c.b, 0.25))
			draw_circle(pos, 5.0, Color(1, 1, 1, 0.95))
		"slash":
			var ang := (b - a).angle()
			var cen := b - Vector2.from_angle(ang) * 12.0
			var sweep := 2.0 * u
			draw_arc(cen, 30.0, ang - 1.0, ang - 1.0 + sweep, 14, Color(c.r, c.g, c.b, 1.0 - u), 5.0 * (1.0 - u * 0.6))
			draw_arc(cen, 24.0, ang - 0.9, ang - 0.9 + sweep * 0.9, 12, Color(c.r, c.g, c.b, 0.5 * (1.0 - u)), 2.0)
		"claw":
			var ang2 := (b - a).angle() + PI * 0.5
			var off := Vector2.from_angle(ang2) * 7.0
			var d := Vector2.from_angle(ang2 + 0.9) * 22.0 * minf(1.0, u * 2.5)
			for k in range(-1, 2):
				var s := b + off * float(k) - d * 0.5
				draw_line(s, s + d, Color(c.r, c.g, c.b, 1.0 - u), 3.0)
		"burst":
			var r := 8.0 + 30.0 * u
			draw_arc(b, r, 0, TAU, 28, Color(c.r, c.g, c.b, 1.0 - u), 3.0)
			for k in range(8):
				var dv := Vector2.from_angle(float(k) * TAU / 8.0 + 0.2)
				draw_line(b + dv * (r * 0.5), b + dv * (r * 0.5 + 10.0), Color(1, 1, 1, 1.0 - u), 2.0)
		"whirl":
			var rr: float = fx.get("r", 150.0)
			var spin := u * TAU * 1.6
			for k in range(3):
				var a0 := spin + float(k) * TAU / 3.0
				draw_arc(a, rr * (0.45 + 0.55 * u), a0, a0 + 1.5, 18, Color(c.r, c.g, c.b, 1.0 - u), 7.0 * (1.0 - u * 0.6))
				draw_arc(a, rr * (0.35 + 0.55 * u), a0 + 0.2, a0 + 1.1, 14, Color(1, 1, 1, 0.7 * (1.0 - u)), 2.0)
			draw_arc(a, rr * u, 0, TAU, 48, Color(c.r, c.g, c.b, 0.4 * (1.0 - u)), 3.0)
		"dust":
			for k in range(3):
				var dx := (float(k) - 1.0) * 6.0 * (0.5 + u)
				draw_circle(a + Vector2(dx, -3.0 * u - 1.0), 2.5 + 3.5 * u, Color(c.r, c.g, c.b, 0.5 * (1.0 - u)))
		"puff":
			for k in range(5):
				var dv2 := Vector2.from_angle(float(k) * TAU / 5.0 + 0.5)
				var q2 := a + dv2 * (6.0 + 22.0 * u) + Vector2(0, -26.0 * u)
				draw_circle(q2, 6.0 + 10.0 * u, Color(c.r, c.g, c.b, 0.5 * (1.0 - u)))

## можно ли пытаться бить этого игрока: включён PvP, он красный или идёт осада (решает сервер)
func _pvp_target(e: Dictionary) -> bool:
	if e.type != 0 or e.id == me_id:
		return false
	if duel_id != 0 and int(e.id) == duel_id and Time.get_ticks_msec() / 1000.0 >= duel_start:
		return true
	return pvp_on or (int(e.get("pf", 0)) & 2) != 0 or _siege_zone(e) or _in_war(e)

## значки действующих баффов под панелью героя: иконка и сколько минут осталось
func _refresh_buffs() -> void:
	if buff_row == null:
		return
	for c in buff_row.get_children():
		c.queue_free()
	var nowb := Time.get_ticks_msec() / 1000.0
	var ids := buff_end.keys()
	ids.sort()
	for id in ids:
		var left: float = buff_end[id] - nowb
		if left <= 0.0:
			continue
		var b := Button.new()
		b.custom_minimum_size = Vector2(44, 56)
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.icon = _itex("b_%d" % id)
		if b.icon == null:
			b.icon = _itex(str(BUFF_ICON.get(id, "s_40" if id == 100 else "s_1")))
		b.expand_icon = false
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.add_theme_constant_override("icon_max_width", 38)
		b.add_theme_constant_override("h_separation", 0)
		b.add_theme_font_size_override("font_size", 12)
		b.add_theme_color_override("font_color", Color("ff9a8a") if left < 60.0 else C_TEXT)
		b.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		b.add_theme_constant_override("outline_size", 4)
		b.text = ("%dм" % int(ceil(left / 60.0))) if left >= 60.0 else ("%dс" % int(left))
		var bid: int = id
		b.pressed.connect(func(): show_buff_info(bid))
		buff_row.add_child(b)

func _pvp_press() -> void:
	var w := NetS.W()
	w.put_u8(0 if pvp_on else 1)
	net.send_frame(0x2E, w.data_array)

func _refresh_pvp() -> void:
	if btn_pvp == null:
		return
	btn_pvp.text = "PvP: ВКЛ" if pvp_on else "PvP: выкл"
	btn_pvp.modulate = Color(1.0, 0.5, 0.42) if pvp_on else Color(1, 1, 1)
	pvp_lbl.text = ("Убийца! Очиститься: %d мон." % karma) if karma > 0 else ""

func _siege_zone(e: Dictionary) -> bool:
	if not ents.has(me_id):
		return false
	var me: Dictionary = ents[me_id]
	for c in siege:
		if int(c.on) == 1:
			var cp := Vector2(float(c.x), float(c.y))
			var rr := float(c.r) + 40.0
			if Vector2(e.x, e.y).distance_to(cp) <= rr and Vector2(me.x, me.y).distance_to(cp) <= rr:
				return true
	return false

func _siege_hud() -> void:
	if siege_lbl == null:
		return
	var txt := ""
	for c in siege:
		if int(c.on) == 1:
			var left := int(c.left)
			txt = "Осада: %s, осталось %d мин" % [str(c.name), (left + 59) / 60]
			var top: Array = c.get("top", [])
			if top.size() > 0:
				txt += "\nВпереди: клан «%s» (%d с)" % [str(top[0].n), int(top[0].p)]
			var hold := str(c.get("hold", ""))
			txt += "\nКрепость держит: %s" % (("«" + hold + "»") if hold != "" else "никто или спор")
	siege_lbl.text = txt
	siege_lbl.visible = txt != ""

func _draw_castle_zones(font: Font) -> void:
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 400.0)
	for c in siege:
		var cp := Vector2(float(c.x), float(c.y))
		var r := float(c.r)
		var on := int(c.on) == 1
		var col := Color(0.95, 0.35, 0.25) if on else Color(0.85, 0.75, 0.4)
		draw_circle(cp, r, Color(col.r, col.g, col.b, (0.08 + 0.06 * pulse) if on else 0.05))
		draw_arc(cp, r, 0, TAU, 96, Color(col.r, col.g, col.b, 0.8 if on else 0.4), 3.0 if on else 2.0)
		var owner := str(c.owner)
		var label := "%s\n%s" % [str(c.name), ("клан «" + owner + "»") if owner != "" else "без владельца"]
		draw_multiline_string(font, cp + Vector2(-140, -r - 40), label, HORIZONTAL_ALIGNMENT_CENTER, 280, 18, 2, Color(0, 0, 0, 0.85))
		draw_multiline_string(font, cp + Vector2(-141, -r - 41), label, HORIZONTAL_ALIGNMENT_CENTER, 280, 18, 2, Color("ffb89a") if on else Color("f0dc9a"))

const BLEND := 520.0

func _wtex(nm: String) -> Texture2D:
	var key := "w/" + nm
	if tex_cache.has(key):
		return tex_cache[key]
	var t: Texture2D = null
	var path := "res://art/world/%s.png" % nm
	if ResourceLoader.exists(path):
		t = load(path)
	tex_cache[key] = t
	return t
## ландшафт: центры типов земли (WD.REGIONS); границы чуть волнистые. Возвращает (тип рядом, тип по ту сторону границы, на сколько дальше граница)
func _zone_info(p: Vector2) -> Vector3:
	var q := p + Vector2(sin(p.y * 0.00045) * 900.0 + sin(p.y * 0.0017) * 250.0, sin(p.x * 0.0004) * 900.0 + sin(p.x * 0.0019) * 250.0)
	var d1 := 1.0e12
	var z1 := 0
	for r in WD.REGIONS:
		var d := q.distance_squared_to(Vector2(r.x, r.y))
		if d < d1:
			d1 = d
			z1 = int(r.z)
	var d2 := 1.0e12
	var z2 := z1
	for r in WD.REGIONS:
		if int(r.z) == z1:
			continue
		var d := q.distance_squared_to(Vector2(r.x, r.y))
		if d < d2:
			d2 = d
			z2 = int(r.z)
	return Vector3(z1, z2, sqrt(d2) - sqrt(d1))

func _zone_at(p: Vector2) -> int:
	return int(_zone_info(p).x)

func _ground_tex(z: int) -> Texture2D:
	return _wtex(["g_grass", "g_rock", "g_snow", "g_ash"][clampi(z, 0, 3)])


## подземелье «Забытая Обитель»: каменный пол и кирпичные стены вокруг закрытой комнаты
## в каком подземелье точка (1..7), или 0 — вне подземелий
func _dun_idx(p: Vector2) -> int:
	for di in range(WD.DUNGEONS.size()):
		if WD.DUNGEONS[di].grow(56.0).has_point(p):
			return di + 1
	return 0

func _draw_dungeon(lo: Vector2, hi: Vector2) -> void:
	for di in range(WD.DUNGEONS.size()):
		_draw_one_dungeon(WD.DUNGEONS[di], lo, hi, di + 1)

func _draw_one_dungeon(DUN: Rect2, lo: Vector2, hi: Vector2, did: int = 0) -> void:
	var wall := DUN.grow(56.0)
	if wall.position.x > hi.x or wall.end.x < lo.x or wall.position.y > hi.y or wall.end.y < lo.y:
		return
	var tw: Texture2D = _wtex("dg_w%d" % did)
	var tf: Texture2D = _wtex("dg_f%d" % did)
	if tw == null:
		tw = _wtex("g_wall")
	if tf == null:
		tf = _wtex("g_dun")
	if tw == null or tf == null:
		return
	draw_texture_rect(tw, wall, true)
	draw_texture_rect(tf, DUN, true)
	draw_rect(Rect2(DUN.position, Vector2(DUN.size.x, 14.0)), Color(0, 0, 0, 0.35))
	draw_rect(Rect2(DUN.position + Vector2(0, DUN.size.y - 14.0), Vector2(DUN.size.x, 14.0)), Color(0, 0, 0, 0.35))
	draw_rect(Rect2(DUN.position, Vector2(14.0, DUN.size.y)), Color(0, 0, 0, 0.35))
	draw_rect(Rect2(DUN.position + Vector2(DUN.size.x - 14.0, 0), Vector2(14.0, DUN.size.y)), Color(0, 0, 0, 0.35))
	var tt: Texture2D = _wtex("d_torch2")
	if tt != null:
		var k := _dk("d_torch2")
		var sz := tt.get_size() * k
		var x := DUN.position.x + 140.0
		while x < DUN.end.x:
			draw_texture_rect(tt, Rect2(Vector2(x - sz.x * 0.5, DUN.position.y - sz.y * 0.35), sz), false)
			x += 280.0
	_draw_dungeon_props(DUN, did, lo.x - 100.0, hi.x + 100.0)

const DUN_PROPS := {1: [0, 3, 8, 0], 2: [1, 4, 3, 7], 3: [10, 1, 7, 10], 4: [4, 6, 1, 3], 5: [9, 8, 2, 7], 6: [0, 2, 5, 4], 7: [11, 5, 6, 2]}

## украшения подземелья: расставлены по краям комнат, всегда одинаково (без случайности)
func _draw_dungeon_props(DUN: Rect2, did: int, cam_x0: float, cam_x1: float) -> void:
	var lst: Array = DUN_PROPS.get(did, [])
	if lst.is_empty():
		return
	var n := 0
	var x := DUN.position.x + 190.0
	while x < DUN.end.x - 120.0:
		if x > cam_x0 and x < cam_x1:
			var pid := int(lst[(n * 3 + did) % lst.size()])
			var pt: Texture2D = _wtex("dp_%d" % pid)
			if pt != null:
				var top := (n % 2 == 0)
				var sz := Vector2(78.0, 78.0)
				if pid == 5:
					sz = Vector2(70.0, 70.0)
				var pos := Vector2(x, DUN.position.y + 8.0) if (top or pid == 5) else Vector2(x, DUN.end.y - 4.0 - sz.y)
				if pid == 5:
					pos = Vector2(x, DUN.position.y + 4.0)
				draw_texture_rect(pt, Rect2(pos - Vector2(sz.x * 0.5, 0.0) + Vector2(0, 0), sz), false)
				if pid == 2 or pid == 6:
					var fl := 0.55 + 0.25 * sin(Time.get_ticks_msec() / 130.0 + x)
					draw_circle(pos + Vector2(0, sz.y * 0.3), 46.0, Color(1.0, 0.55, 0.15, 0.10 * fl))
					draw_circle(pos + Vector2(0, sz.y * 0.3), 24.0, Color(1.0, 0.7, 0.25, 0.12 * fl))
		n += 1
		x += 230.0

func _draw_ground(lo: Vector2, hi: Vector2) -> void:
	var T := 256.0
	var tx0 := int(floorf(maxf(lo.x, 0.0) / T))
	var tx1 := int(floorf(minf(hi.x, WORLD_W - 1.0) / T))
	var ty0 := int(floorf(maxf(lo.y, 0.0) / T))
	var ty1 := int(floorf(minf(hi.y, WORLD_H - 1.0) / T))
	for ty in range(ty0, ty1 + 1):
		for tx in range(tx0, tx1 + 1):
			var x := tx * T
			var y := ty * T
			var zi := _zone_info(Vector2(x + T * 0.5, y + T * 0.5))
			var tex := _ground_tex(int(zi.x))
			if tex == null:
				draw_rect(Rect2(x, y, T, T), Color("1c2a22"))
				continue
			if zi.z > T * 0.75 + BLEND:
				draw_texture_rect(tex, Rect2(x, y, T, T), false)
				continue
			var st := 64.0
			var sy := 0.0
			while sy < T:
				var sx := 0.0
				while sx < T:
					var c := _zone_info(Vector2(x + sx + st * 0.5, y + sy + st * 0.5))
					draw_texture_rect_region(_ground_tex(int(c.x)), Rect2(x + sx, y + sy, st, st), Rect2(sx, sy, st, st))
					var t := 0.5 * (1.0 - c.z / BLEND)
					if t > 0.02 and int(c.y) != int(c.x):
						draw_texture_rect_region(_ground_tex(int(c.y)), Rect2(x + sx, y + sy, st, st), Rect2(sx, sy, st, st), Color(1, 1, 1, minf(t, 0.5)))
					sx += st
				sy += st

## дороги между городами: тёмная кайма и светлая тропа посередине
var _road_cache: Array = []

## Готовим дороги один раз: края, полотно, колеи и цвет по местности (трава, болото, снег, пепел).
func _road_build() -> void:
	_road_cache = []
	for pts in WD.ROADS:
		var n: int = pts.size()
		var mn := Vector2(1.0e9, 1.0e9)
		var mx := Vector2(-1.0e9, -1.0e9)
		var ra := PackedVector2Array()
		var rb := PackedVector2Array()
		var cols := PackedColorArray()
		var body := PackedColorArray()
		var ped := PackedVector2Array()
		for i in n:
			var q: Vector2 = pts[i]
			mn = mn.min(q)
			mx = mx.max(q)
			var d: Vector2 = (pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]).normalized()
			var nr := Vector2(-d.y, d.x)
			ra.append(q + nr * 15.0)
			rb.append(q - nr * 15.0)
			var z := _zone_at(q)
			var base := Color(0.46, 0.36, 0.23)
			var edge := Color(0.18, 0.13, 0.08)
			if z == 1:
				base = Color(0.36, 0.31, 0.2)
				edge = Color(0.12, 0.11, 0.07)
			elif z == 2:
				base = Color(0.52, 0.5, 0.5)
				edge = Color(0.28, 0.29, 0.33)
			elif z == 3:
				base = Color(0.3, 0.24, 0.2)
				edge = Color(0.1, 0.08, 0.07)
			var wob := 0.9 + 0.1 * sin(float(i) * 0.7)
			cols.append(Color(edge.r, edge.g, edge.b, 0.4))
			body.append(Color(base.r * wob, base.g * wob, base.b * wob, 0.92))
			if i % 3 == 1:
				var h := hash(Vector2i(int(q.x / 7.0), int(q.y / 7.0)))
				if (h & 7) < 3:
					ped.append(q + nr * (float((h >> 4) & 63) - 31.0))
		_road_cache.append({"p": PackedVector2Array(pts), "a": ra, "b": rb, "edge": cols, "body": body, "ped": ped, "mn": mn, "mx": mx})

func _draw_roads(lo: Vector2, hi: Vector2) -> void:
	if _road_cache.is_empty():
		_road_build()
	for r in _road_cache:
		var mn: Vector2 = r["mn"]
		var mx: Vector2 = r["mx"]
		if mx.x < lo.x - 120.0 or mn.x > hi.x + 120.0 or mx.y < lo.y - 120.0 or mn.y > hi.y + 120.0:
			continue
		var pts: PackedVector2Array = r["p"]
		draw_polyline_colors(pts, r["edge"], 112.0, true)
		draw_polyline_colors(pts, r["edge"], 90.0, true)
		draw_polyline_colors(pts, r["body"], 72.0, true)
		draw_polyline(pts, Color(0.75, 0.65, 0.47, 0.2), 30.0, true)
		draw_polyline(r["a"], Color(0.14, 0.1, 0.06, 0.38), 6.0, true)
		draw_polyline(r["b"], Color(0.14, 0.1, 0.06, 0.38), 6.0, true)
		for q in r["ped"]:
			if q.x > lo.x and q.x < hi.x and q.y > lo.y and q.y < hi.y:
				draw_circle(q, 4.0, Color(0.35, 0.3, 0.24, 0.8))

## Новые картинки сделаны вдвое крупнее прежних (чётче на экранах телефонов), поэтому их рисуем с поправкой
func _dk(nm: String) -> float:
	for pre in ["d_house", "d_oak", "d_bush", "d_rock", "d_fountain", "d_torch", "d_castle", "d_dead", "d_pine", "d_spine", "d_srock", "d_crystal", "d_ashtree", "d_erock", "d_fire"]:
		if nm.begins_with(pre):
			return 0.5
	return 1.0

func _collect_decor(list: Array, lo: Vector2, hi: Vector2) -> void:
	var cs := 150.0
	var cx0 := int(floorf(lo.x / cs))
	var cx1 := int(floorf(hi.x / cs))
	var cy0 := int(floorf(lo.y / cs)) - 1
	var cy1 := int(floorf(hi.y / cs)) + 1
	for cx in range(cx0 - 1, cx1 + 2):
		for cy in range(cy0, cy1 + 1):
			var h := hash(Vector2i(cx, cy))
			if (h & 0xFF) > 46:
				continue
			var p := Vector2(cx * cs + float((h >> 8) & 0x7F) / 127.0 * cs, cy * cs + float((h >> 16) & 0x7F) / 127.0 * cs)
			if p.x < 0 or p.y < 0 or p.x > WORLD_W or p.y > WORLD_H or _near_town(p, VILLAGE_R + 90.0) or _dun_idx(p) > 0:
				continue
			var z := _zone_at(p)
			var pick := (h >> 24) & 7
			var nm := ""
			match z:
				0:
					nm = ["d_oak0", "d_oak1", "d_oak2", "d_bush0", "d_rock0", "d_oak3", "d_bush1", "d_rock1", "d_bush2", "d_oak1"][pick % 10]
				1:
					nm = ["d_dead0", "d_dead1", "d_rock2", "d_rock3", "d_pine0", "d_dead0", "d_rock0", "d_pine1"][pick]
				2:
					nm = ["d_spine0", "d_spine1", "d_srock0", "d_crystal0", "d_spine2", "d_crystal1", "d_srock0", "d_crystal2"][pick]
				_:
					nm = ["d_ashtree0", "d_ashtree1", "d_erock0", "d_erock1", "d_ashtree2", "d_erock2", "d_ashtree1", "d_erock1"][pick]
			var t := _wtex(nm)
			if t == null:
				continue
			var sc := (0.85 + float((h >> 12) & 0xF) / 15.0 * 0.35) * _dk(nm)
			list.append({"y": p.y, "t": t, "p": p, "s": sc, "f": 0.92, "w": not nm.begins_with("d_rock") and not nm.begins_with("d_srock") and not nm.begins_with("d_erock") and not nm.begins_with("d_crystal")})
	for c in siege:
		var cpos := Vector2(float(c.x), float(c.y))
		if cpos.x < lo.x - 300 or cpos.x > hi.x + 300 or cpos.y < lo.y - 300 or cpos.y > hi.y + 300:
			continue
		var ctex := _wtex("d_castle")
		if ctex != null:
			list.append({"y": cpos.y + 20.0, "t": ctex, "p": cpos + Vector2(0, 40), "s": 1.35 * _dk("d_castle"), "f": 0.92})
	# города: дома двумя кольцами, фонтан, костры, факелы по площади и по краю
	for t in TOWNS:
		var tp: Vector2 = t.p
		if tp.x < lo.x - 700 or tp.x > hi.x + 700 or tp.y < lo.y - 700 or tp.y > hi.y + 700:
			continue
		var tid: int = int(t.id)
		var style: int = int(t.style)
		var has_statue: bool = WD.NPC_KIND.has(500 + tid)   # в стартовых городах на месте одного дома стоит статуя Neff
		var statue_tex := _wtex("d_neff_statue") if has_statue else null
		for ring_i in 2:
			var ring: Array = t.outer if ring_i == 0 else t.inner
			for hi_ in ring.size():
				var h = ring[hi_]
				var hp := Vector2(h.x, h.y)
				if hp.x < lo.x - 260 or hp.x > hi.x + 260 or hp.y < lo.y - 120 or hp.y > hi.y + 340:
					continue
				if statue_tex != null and ring_i == 1 and hi_ == 0:
					list.append({"y": hp.y + 40.0, "t": statue_tex, "p": hp + Vector2(0, 40), "s": 0.62, "f": 1.0, "neff": true, "seed": float(tid)})
					continue
				var ht := _house_tex(tid, style, int(h.z))
				if ht != null:
					list.append({"y": hp.y, "t": ht, "p": hp, "s": 0.95 * _dk("d_house"), "f": 0.92, "hs": true})
		var ft := _wtex("d_fountain%d" % (tid + 10))
		if ft == null:
			ft = _wtex("d_fountain")
		if ft != null:
			list.append({"y": tp.y - 8.0, "t": ft, "p": tp + Vector2(0, -12), "s": 0.8 * _dk("d_fountain"), "f": 0.82})
		var fi := _wtex("d_fire")
		if fi != null:
			for fp in t.fires:
				list.append({"y": fp.y, "t": fi, "p": fp, "s": 0.85 * _dk("d_fire"), "f": 0.85, "fire": true})
		var to := _wtex("d_torch" if style <= 1 else "d_torch2")
		if to != null:
			for q in t.torches:
				if q.x < lo.x - 100 or q.x > hi.x + 100 or q.y < lo.y - 100 or q.y > hi.y + 200:
					continue
				list.append({"y": q.y, "t": to, "p": q, "s": 1.0 * _dk("d_torch"), "f": 0.93})

## Мостовая города: перекрывающиеся мягкие пятна брусчатки своего цвета у каждого города
func _draw_plaza(t: Dictionary, lo: Vector2, hi: Vector2) -> void:
	var tp: Vector2 = t.p
	var r: float = t.r
	var pl := _wtex("plaza%d" % int(t.id))
	if pl == null:
		pl = _wtex("plaza")
	if pl != null:
		var step := 190.0
		var n := int(ceilf(r / step))
		for ix in range(-n, n + 1):
			for iy in range(-n, n + 1):
				var o := Vector2(ix, iy) * step
				if o.length() > r - 190.0:
					continue
				var c := tp + o
				if c.x < lo.x - 260 or c.x > hi.x + 260 or c.y < lo.y - 260 or c.y > hi.y + 260:
					continue
				draw_texture_rect(pl, Rect2(c - Vector2(240, 240), Vector2(480, 480)), false)
	else:
		draw_circle(tp, r, Color(0.86, 0.72, 0.36, 0.10))
	draw_arc(tp, r, 0, TAU, 128, Color(0.88, 0.72, 0.36, 0.35), 2.0)

func _house_tex(tid: int, style: int, v: int) -> Texture2D:
	var t := _wtex("d_house%d_%d" % [tid + 10, v % 4])   # своя застройка города (рисунки рас), если есть
	if t != null:
		return t
	return _wtex("d_house%d_%d" % [style, v % (4 if style == 0 else 3)])

func _near_town(p: Vector2, r: float) -> bool:
	for t in TOWNS:
		if p.distance_to(t.p) < r:
			return true
	return false

var tex_cache: Dictionary = {}

func _tex(nm: String) -> Texture2D:
	if tex_cache.has(nm):
		return tex_cache[nm]
	var t: Texture2D = null
	var path := "res://art/units/%s.png" % nm
	if ResourceLoader.exists(path):
		t = load(path)
	tex_cache[nm] = t
	return t

func _sprite(t: Texture2D, p: Vector2, size: float, face: float, tint: Color = Color.WHITE) -> void:
	draw_set_transform(p, 0.0, Vector2(face, 1.0))
	draw_texture_rect(t, Rect2(Vector2(-size * 0.5, -size * 0.8), Vector2(size, size)), false, tint)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

## Спрайт с «живой» анимацией: дыхание, ходьба с наклоном, выпад при ударе, вспышка при попадании, появление
func _sprite_anim(t: Texture2D, p: Vector2, size: float, face: float, e: Dictionary) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var id := float(e.id)
	var sx := 1.0
	var sy := 1.0
	var rot := 0.0
	var off := Vector2.ZERO
	var tint := Color.WHITE
	# готовые кадры движения (ходьба и удар); если их нет — прежнее «качание» картинки
	var at: Texture2D = _atex(str(e.get("_an", "")))
	var fr := -1
	var sw0: float = float(e.get("swing", 0.0))
	if at != null:
		if sw0 > 0.0:
			fr = 6 + clampi(int((1.0 - sw0 / 0.25) * 5.0), 0, 4)
		elif e.moving:
			fr = int(fmod(float(e.get("walk", 0.0)), TAU) / TAU * 6.0) % 6
	if fr >= 0:
		var sdir: Vector2 = e.get("swdir", Vector2(face, 0.0))
		if sw0 > 0.0:
			off += sdir * 4.0 * sin((1.0 - sw0 / 0.25) * PI)
	elif e.moving:
		var ph: float = e.get("walk", 0.0)
		off.y = -absf(sin(ph)) * 4.5
		rot = sin(ph) * 0.07 * face
		sx = 1.0 + 0.035 * cos(ph * 2.0)
		sy = 1.0 - 0.035 * cos(ph * 2.0)
	else:
		var br := sin(now * 2.3 + id * 1.7)
		sy = 1.0 + 0.018 * br
		sx = 1.0 - 0.01 * br
	var sw: float = float(e.get("swing", 0.0))
	if sw > 0.0 and fr < 0:
		var u := 1.0 - sw / 0.25
		var k := sin(u * PI)
		var dir: Vector2 = e.get("swdir", Vector2(face, 0.0))
		off += dir * 15.0 * k
		sx *= 1.0 + 0.10 * k
		sy *= 1.0 - 0.08 * k
		rot += 0.22 * k * face
	var hurt: float = float(e.get("hurt", 0.0))
	if hurt > 0.0:
		var hk := clampf(hurt / 0.18, 0.0, 1.0)
		tint = Color(1.0, 1.0 - 0.55 * hk, 1.0 - 0.55 * hk)
		off.x += sin(now * 70.0) * 2.0 * hk
	var age := now - float(e.get("born", -10.0))
	if age < 0.35:
		var ak := clampf(age / 0.35, 0.0, 1.0)
		sx *= 0.6 + 0.4 * ak
		sy *= 0.6 + 0.4 * ak
		tint.a = ak
	draw_set_transform(p + off, rot, Vector2(face * sx, sy))
	if fr >= 0:
		var fw := float(at.get_width()) / 4.0
		var fh := float(at.get_height()) / 3.0
		draw_texture_rect_region(at, Rect2(Vector2(-size * 0.5, -size * 0.8), Vector2(size, size)), Rect2(float(fr % 4) * fw, float(fr / 4) * fh, fw, fh), tint)
	else:
		draw_texture_rect(t, Rect2(Vector2(-size * 0.5, -size * 0.8), Vector2(size, size)), false, tint)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _atex(nm: String) -> Texture2D:
	if nm == "":
		return null
	var key := "a_" + nm
	if tex_cache.has(key):
		return tex_cache[key]
	var t: Texture2D = null
	var path := "res://art/anim/a_%s.png" % nm
	if ResourceLoader.exists(path):
		t = load(path)
	tex_cache[key] = t
	return t

## куда нажимать на статую Neff (p: позиция жителя у основания)
func _sign_center(p: Vector2) -> Vector2:
	return p + Vector2(0.0, -150.0)

## светящиеся руны статуи Neff: мягкая пульсация на груди и на постаменте, ночью ярче
func _draw_neff_glow(dp: Vector2, sz: Vector2, seed: float, font: Font) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	var pulse := 0.78 + 0.22 * sin(t * 2.4 + seed)
	var flick := 0.6 if fmod(t * 1.7 + seed, 9.0) > 8.85 else 1.0
	var night := 0.0
	if atmos != null:
		night = atmos.night
	var a := (0.20 + 0.16 * night) * pulse * flick
	var chest := dp + Vector2((0.42 - 0.5) * sz.x, -sz.y * 0.69)
	for k in range(5):
		draw_circle(chest, 46.0 - 8.0 * float(k), Color(0.40, 0.55, 1.0, a * (0.30 + 0.16 * float(k))))
	var plinth := dp + Vector2(0.18 * sz.x, -sz.y * 0.145)
	for k in range(3):
		draw_circle(plinth, 26.0 - 7.0 * float(k), Color(0.40, 0.55, 1.0, a * 0.5 * (0.4 + 0.3 * float(k))))
	# подпись над головой, чтобы статую находили издалека
	var tag := "Neff"
	var tw := font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	var tp := dp + Vector2(-tw * 0.5, -sz.y - 6.0 + 2.0 * sin(t * 1.6 + seed))
	draw_string(font, tp + Vector2(1, 1), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0, 0, 0, 0.7))
	draw_string(font, tp, tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.78, 0.88, 1.0, 0.55 + 0.4 * pulse * flick))

func _draw_npc(e: Dictionary, p: Vector2, font: Font) -> void:
	var nkind: String = str(WD.NPC_KIND.get(int(e.tpl), "elder"))
	if nkind == "sign":
		return   # сама статуя рисуется вместе с застройкой города
	var is_shop: bool = nkind == "merchant"
	var is_tp: bool = nkind == "guide"
	var is_master: bool = nkind == "master"
	var col := Color("c9a05a") if is_shop else (Color("4fb3c9") if is_tp else (Color("d65f5f") if is_master else Color("9b6fd6")))
	if atmos != null and atmos.shadow_tex != null:
		draw_texture_rect(atmos.shadow_tex, Rect2(p + Vector2(-26, 2), Vector2(52, 16)), false, Color(0, 0, 0, 0.95 - 0.4 * atmos.night))
	else:
		draw_set_transform(p + Vector2(0, 10), 0.0, Vector2(1.0, 0.4))
		draw_circle(Vector2.ZERO, 16.0, Color(0, 0, 0, 0.35))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var kind := nkind
	var nt := _tex("n_%d" % int(e.tpl))
	var fallback := nt == null
	if nt == null:
		# жители стартовых городов рас: рисунок общий по роду занятий, цвет одежды у каждой расы свой
		var base := {"merchant": 1, "elder": 2, "guide": 3, "master": 7, "buff": 17}
		nt = _tex("n_%d" % int(base.get(kind, 2)))
		if nt == null:
			nt = _tex("n_" + kind)
	if nt != null:
		var nb := sin(Time.get_ticks_msec() / 1000.0 * 1.9 + float(e.id) * 2.3)
		draw_set_transform(p + Vector2(0, 12), 0.0, Vector2(1.0 - 0.012 * nb, 1.0 + 0.02 * nb))
		var ntint := Color.WHITE
		if fallback and int(e.tpl) >= 30:
			ntint = [Color(0.85, 1.0, 0.85), Color(0.8, 0.72, 1.0), Color(1.0, 0.92, 0.78), Color(0.78, 1.0, 0.7)][clampi((int(e.tpl) - 30) / 10, 0, 3)]
		if nkind == "gate":
			draw_texture_rect(nt, Rect2(Vector2(-56.0, -96.0), Vector2(112.0, 112.0)), false, ntint)
		else:
			draw_texture_rect(nt, Rect2(Vector2(-36.0, -57.6), Vector2(72.0, 72.0)), false, ntint)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		draw_circle(p, 15.0, col)
		draw_circle(p + Vector2(0, -9), 8.0, col.lightened(0.3))

func _draw_ent(e: Dictionary, p: Vector2, font: Font, q: int, my_lvl: int) -> void:
	if e.type == 2:
		_draw_npc(e, p, font)
		return
	var is_me: bool = e.id == me_id
	var mob: bool = e.type == 1
	var r := 13.0
	var body := Color("c9a05a")
	if mob:
		r = 11.0 + minf(float(e.tpl), 22.0) * 1.6 + (26.0 if int(e.tpl) >= 23 else 0.0)
		body = MOB_COLORS[(int(e.tpl) - 1) % MOB_COLORS.size()]
	elif int(e.tpl) % 10 == 1:
		body = Color("5f8fe0")
	else:
		body = Color("c98a4a")
	var aname := ("m_%d" % int(e.tpl)) if mob else ("c_%d_%d" % [int(e.tpl) / 10, int(e.tpl) % 10])
	if mob and int(e.tpl) >= 23:
		var di := _dun_idx(Vector2(e.x, e.y))
		if di > 0:
			aname = "m_d%d" % di
	var st: Texture2D = _tex(aname)
	e["_an"] = aname
	if e.moving and absf(float(e.tx) - float(e.x)) > 1.0:
		e["face"] = 1.0 if float(e.tx) > float(e.x) else -1.0
	var face: float = e.get("face", 1.0)
	if e.dead:
		body = body.darkened(0.6)
	if q >= 1:
		if atmos != null and atmos.shadow_tex != null:
			draw_texture_rect(atmos.shadow_tex, Rect2(p + Vector2(-r * 1.5 + 2.0, r * 0.7 - r * 0.45), Vector2(r * 3.0, r * 0.9)), false, Color(0, 0, 0, 0.95 - 0.4 * atmos.night))
		else:
			draw_set_transform(p + Vector2(0, r * 0.7), 0.0, Vector2(1.0, 0.4))
			draw_circle(Vector2.ZERO, r * 1.1, Color(0, 0, 0, 0.35))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# кольца выбора и «это вы» лежат на земле под ногами, а не поверх фигурки
	if e.id == target_id or is_me:
		draw_set_transform(p + Vector2(0, r * 0.7), 0.0, Vector2(1.0, 0.4))
		var rc := Color("ffd24a") if e.id == target_id else Color(0.45, 0.9, 0.8, 0.75)
		draw_arc(Vector2.ZERO, r * 1.7, 0, TAU, 36, rc, 3.0)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var ssize := ((74.0 if e.type == 0 else 64.0) if not mob else 80.0 * (0.7 + 0.025 * float(minf(float(e.tpl), 22.0))) * (1.45 if int(e.tpl) >= 23 else 1.0))
	if e.dead:
		if st != null:
			if not e.has("dead_at"):
				e["dead_at"] = Time.get_ticks_msec()
			var dk := clampf(float(Time.get_ticks_msec() - int(e.dead_at)) / 380.0, 0.0, 1.0)
			dk = 1.0 - (1.0 - dk) * (1.0 - dk)
			draw_set_transform(p + Vector2(0, r * 0.6), 0.25 * face * dk, Vector2(face * (1.0 + 0.1 * dk), 1.0 - 0.6 * dk))
			var gc := 1.0 - 0.55 * dk
			draw_texture_rect(st, Rect2(Vector2(-ssize * 0.5, -ssize * 0.8), Vector2(ssize, ssize)), false, Color(gc, gc, gc, 1.0 - 0.2 * dk))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			draw_set_transform(p, 0.0, Vector2(1.0, 0.45))
			draw_circle(Vector2.ZERO, r, body)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		var off := Vector2(0, -absf(sin(Time.get_ticks_msec() / 110.0)) * 3.0) if e.moving else Vector2(0, sin(Time.get_ticks_msec() / 500.0 + float(e.id)) * 0.8)
		if e.has("dead_at"):
			e.erase("dead_at")
		if st != null:
			_sprite_anim(st, p + Vector2(0, r * 0.7), ssize, face, e)
		else:
			draw_circle(p + off, r, body)
			draw_circle(p + off + Vector2(0, -r * 0.55), r * 0.55, body.lightened(0.25))
			if not mob:
				if int(e.tpl) % 10 == 1:
					draw_line(p + off + Vector2(r + 3, -r), p + off + Vector2(r + 3, r), Color("9be3ff"), 3.0)
					draw_circle(p + off + Vector2(r + 3, -r - 3), 4.0, Color("ffd24a"))
				else:
					draw_line(p + off + Vector2(r, 0), p + off + Vector2(r + 14, -8), Color("e6e6e6"), 3.0)

# ---------------------------------------------------------------- предметы, умения, задания
func _npc_click(id: int) -> void:
	var me: Dictionary = ents[me_id]
	var n: Dictionary = ents[id]
	if Vector2(me.x - n.x, me.y - n.y).length() < 170.0:
		net.send_i32(0x23, id)
		return
	pending_npc = id
	var w := NetS.W()
	w.put_float(n.x + 30.0)
	w.put_float(n.y + 50.0)
	net.send_frame(0x10, w.data_array)

func _buff_icon(id: int) -> Texture2D:
	var t := _itex("b_%d" % id)
	if t == null:
		t = _itex(str(BUFF_ICON.get(id, "s_1")))
	return t

func _itex(nm: String) -> Texture2D:
	var key := "i/" + nm
	if tex_cache.has(key):
		return tex_cache[key]
	var t: Texture2D = null
	var path := "res://art/icons/%s.png" % nm
	if ResourceLoader.exists(path):
		t = load(path)
	tex_cache[key] = t
	return t

func item_icon(t: int) -> Texture2D:
	var d: Dictionary = defs.get(str(t), {})
	if d.has("jw"):
		return _itex("i_j%d" % t)
	if t >= 200:
		return _itex("i_t%d" % t)
	if d.has("use"):
		var u: Dictionary = d.use
		var sz := 1 if t in [100, 102] else (3 if t in [105, 106, 107, 108] else (2 if t in [103, 104] else 1))
		if t == 101:
			sz = 2
		return _itex(("i_hp%d" if u.has("hp") else "i_mp%d") % sz)
	if d.has("jw"):
		return _itex("i_j%d" % t)
	var g := clampi(int(d.get("grade", 0)), 0, 4)
	match int(d.get("slot", 0)):
		1:
			return _itex("i_armor%d" % g)
		2:
			return _itex("i_helm%d" % g)
		3:
			return _itex("i_boots%d" % g)
	if d.has("matk") and int(d.matk) > int(d.get("patk", 0)):
		return _itex("i_staff%d" % g)
	return _itex("i_sword%d" % g)

func skill_icon(sid: int) -> Texture2D:
	return _itex("s_%d" % sid)

func item_name(t: int) -> String:
	var d: Dictionary = defs.get(str(t), {})
	var s: String = str(d.get("name", "Предмет"))
	if d.has("grade"):
		s += " [%s]" % ["", "D", "C", "B", "A"][clampi(int(d.grade), 0, 4)]
	return s

func _count_item(t: int) -> int:
	for it in inv.items:
		if int(it.t) == t:
			return int(it.n)
	return 0

const FX_NAMES := {"patk": "физ. атака", "matk": "маг. атака", "pdef": "физ. защита", "mdef": "маг. защита", "maxHp": "здоровье", "maxMp": "мана",
	"pvpDmg": "урон по игрокам", "pvpRed": "защита от игроков", "atkSpd": "скорость атаки", "speed": "скорость бега", "crit": "шанс крита", "dmgRed": "меньше урона", "cdr": "быстрее умения", "hpRegen": "восст. здоровья",
	"mpRegen": "восст. маны", "evade": "уклонение", "exp": "опыт", "adena": "адена", "drop": "добыча"}

func item_desc(t: int, plus: int = 0) -> String:
	var d: Dictionary = defs.get(str(t), {})
	var p: Array = []
	var k := 1.0
	if plus > 0:
		k += float(plus) * (float(ench.get("wMul", 0.04)) if int(d.get("slot", -1)) == 0 else float(ench.get("aMul", 0.03)))
	if d.has("patk"):
		p.append("физ. атака +%d" % int(round(float(d.patk) * k)))
	if d.has("matk"):
		p.append("маг. атака +%d" % int(round(float(d.matk) * k)))
	if d.has("pdef"):
		p.append("физ. защита +%d" % int(round(float(d.pdef) * k)))
	if d.has("mdef"):
		p.append("маг. защита +%d" % int(round(float(d.mdef) * k)))
	if d.has("res"):
		p.append("воскрешает павшего героя рядом (выберите его), здоровье %d%%" % int(round(float(d.res) * 100.0)))
	if d.has("fx"):
		for fk in d.fx:
			p.append("%s +%d%%" % [str(FX_NAMES.get(fk, fk)), int(round(float(d.fx[fk]) * 100.0))])
	if d.has("scroll"):
		p.append("усиливает %s, до +%d" % ["оружие" if str(d.scroll) == "w" else "броню", int(ench.get("max", 10))])
	if d.has("use"):
		var u: Dictionary = d.use
		if u.has("hp"):
			p.append("здоровье +%d" % int(u.hp))
		if u.has("mp"):
			p.append("мана +%d" % int(u.mp))
	if d.has("slot") and slot_names.size() > int(d.slot):
		p.append(str(slot_names[int(d.slot)]).to_lower())
	if d.has("lvl") and int(d.lvl) > 1:
		p.append("с ур. %d" % int(d.lvl))
	return ", ".join(p)

func sell_price(t: int, k: float) -> int:
	var d: Dictionary = defs.get(str(t), {})
	return maxi(1, int(floor(float(d.get("price", 1)) * k)))

func _after_inv() -> void:
	if open_kind == "inv":
		show_inventory()
	elif open_kind == "shop":
		show_shop()

## круглая кнопка в золотом кольце: значок внутри, подпись снизу
func _ring_btn(icon: Texture2D, cap_text: String, w: float, h: float, ring: float) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(w, h)
	b.focus_mode = Control.FOCUS_NONE
	var emp := StyleBoxEmpty.new()
	for st in ["normal", "hover", "focus", "disabled", "pressed"]:
		b.add_theme_stylebox_override(st, emp)
	var d := ring * 0.74
	var x0 := (w - ring) / 2.0
	var disc := ColorRect.new()
	disc.color = Color(0.166, 0.129, 0.100)
	disc.position = Vector2((w - d) / 2.0, (ring - d) / 2.0)
	disc.size = Vector2(d, d)
	disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(disc)
	var ic := TextureRect.new()
	ic.texture = icon
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var di := d * 0.96
	ic.position = Vector2((w - di) / 2.0, (ring - di) / 2.0)
	ic.size = Vector2(di, di)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(ic)
	var rg := TextureRect.new()
	rg.texture = _htex("skill_ring")
	rg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rg.stretch_mode = TextureRect.STRETCH_SCALE
	rg.position = Vector2(x0, 0)
	rg.size = Vector2(ring, ring)
	rg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(rg)
	var cap := _hud_text(Vector2(0, ring - 4), Vector2(w, h - ring + 4), 11, HORIZONTAL_ALIGNMENT_CENTER)
	cap.text = cap_text
	b.add_child(cap)
	b.set_meta("ic", ic)
	b.set_meta("cap", cap)
	return b

func _pot_button(kind: String) -> Button:
	var b := _ring_btn(null, "", 74, 74, 58)
	b.pressed.connect(func(): use_potion(kind))
	return b

## зелье нужного вида: самое маленькое, которое закрывает не меньше 60% недостающего, иначе самое большое
func _pick_potion(kind: String) -> Dictionary:
	var missing := (int(info.get("maxhp", 0)) - int(info.get("hp", 0))) if kind == "hp" else (int(info.get("maxmp", 0)) - int(info.get("mp", 0)))
	var list: Array = []
	for it in inv.get("items", []):
		var d: Dictionary = defs.get(str(int(it.t)), {})
		if d.has("use") and d.use.has(kind):
			list.append({"it": it, "v": int(d.use[kind])})
	if list.is_empty():
		return {}
	list.sort_custom(func(a, b): return int(a.v) < int(b.v))
	for x in list:
		if int(x.v) >= int(missing * 0.6):
			return x.it
	return list[list.size() - 1].it

func _pot_total(kind: String) -> int:
	var n := 0
	for it in inv.get("items", []):
		var d: Dictionary = defs.get(str(int(it.t)), {})
		if d.has("use") and d.use.has(kind):
			n += int(it.n)
	return n

func use_potion(kind := "hp") -> void:
	if int(pot_cd.get(kind, 0)) > Time.get_ticks_msec():
		return
	var it: Dictionary = _pick_potion(kind)
	if it.is_empty():
		chat_add(9, "", "Нет зелий здоровья" if kind == "hp" else "Нет зелий маны")
		return
	net.send_i32(0x20, int(it.u))

func _tick_potions() -> void:
	var now := Time.get_ticks_msec()
	for kind in ["hp", "mp"]:
		var b: Button = btn_hp if kind == "hp" else btn_mp
		if b == null:
			continue
		var it: Dictionary = _pick_potion(kind)
		var total := _pot_total(kind)
		var rem := int(pot_cd.get(kind, 0)) - now
		var ico: Texture2D = item_icon(int(it.t)) if not it.is_empty() else _itex("i_hp1" if kind == "hp" else "i_mp1")
		(b.get_meta("ic") as TextureRect).texture = ico
		var cap: Label = b.get_meta("cap")
		if total == 0:
			cap.text = "нет"
			b.modulate = Color(0.5, 0.5, 0.55)
		elif rem > 0:
			cap.text = "%d с" % int(ceil(rem / 1000.0))
			b.modulate = Color(0.630, 0.583, 0.528)
		else:
			cap.text = "×%d" % total
			b.modulate = Color.WHITE

func _scroll_of(node: Node) -> ScrollContainer:
	if node is ScrollContainer:
		return node
	for c in node.get_children():
		var f := _scroll_of(c)
		if f != null:
			return f
	return null

func _keep_scroll() -> int:
	var sc := _scroll_of(main.overlay)
	return sc.scroll_vertical if sc != null else 0

func _restore_scroll(v: int) -> void:
	var sc := _scroll_of(main.overlay)
	if sc != null:
		sc.set_deferred("scroll_vertical", v)

func _close_modal() -> void:
	open_kind = ""
	_emb_dom_off()
	main.close_modal()

func _list_box(vb: VBoxContainer, h: int) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(0, h)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(sc)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	sc.add_child(list)
	return list

var _next_icon: Texture2D = null
var _next_btn2: Array = []
var ench: Dictionary = {}
var daily: Dictionary = {}
var daily_want := false
var rank: Dictionary = {}
var rank_want := false
var rank_tab := 0

func _row(list: VBoxContainer, title: String, sub: String, btn_text: String, cb: Callable, col := C_TEXT, icon: Texture2D = null) -> void:
	if icon == null and _next_icon != null:
		icon = _next_icon
	_next_icon = null
	var extra: Array = _next_btn2
	_next_btn2 = []
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.285, 0.206, 0.142, 0.9)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(8)
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	hb.mouse_filter = Control.MOUSE_FILTER_PASS
	p.add_child(hb)
	if icon != null:
		var ic := TextureRect.new()
		ic.texture = icon
		ic.custom_minimum_size = Vector2(44, 44)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hb.add_child(ic)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(vb)
	var l1: Label = main.mk_label(title, 17, col)
	vb.add_child(l1)
	if sub != "":
		vb.add_child(main.mk_label(sub, 13, C_DIM))
	if btn_text != "":
		var drag := {"d": 0.0}
		var b: Button = main.mk_btn(btn_text, func():
			if float(drag.d) > 12.0:
				return
			cb.call(), 120, 48)
		# палец на кнопке тоже листает список, а нажатием это не считается
		b.gui_input.connect(func(ev: InputEvent):
			if ev is InputEventScreenTouch and ev.pressed:
				drag.d = 0.0
			elif ev is InputEventScreenDrag:
				drag.d = float(drag.d) + absf(ev.relative.y)
				var n: Node = b.get_parent()
				while n != null and not (n is ScrollContainer):
					n = n.get_parent()
				if n != null and float(drag.d) > 12.0:
					(n as ScrollContainer).scroll_vertical -= int(ev.relative.y))
		hb.add_child(b)
	if extra.size() == 2:
		var cb2: Callable = extra[1]
		var drag2 := {"d": 0.0}
		var b2: Button = main.mk_btn(str(extra[0]), func():
			if float(drag2.d) > 12.0:
				return
			cb2.call(), 100, 48)
		b2.gui_input.connect(func(ev: InputEvent):
			if ev is InputEventScreenTouch and ev.pressed:
				drag2.d = 0.0
			elif ev is InputEventScreenDrag:
				drag2.d = float(drag2.d) + absf(ev.relative.y)
				var n2: Node = b2.get_parent()
				while n2 != null and not (n2 is ScrollContainer):
					n2 = n2.get_parent()
				if n2 != null and float(drag2.d) > 12.0:
					(n2 as ScrollContainer).scroll_vertical -= int(ev.relative.y))
		hb.add_child(b2)
	list.add_child(p)

func show_rank() -> void:
	var keep := _keep_scroll() if open_kind == "rank" else 0
	open_kind = "rank"
	var vb: VBoxContainer = main.modal("Рейтинг")
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	var b1: Button = main.mk_btn("Герои", func():
		rank_tab = 0
		show_rank(), 0, 44)
	var b2: Button = main.mk_btn("Кланы", func():
		rank_tab = 1
		show_rank(), 0, 44)
	var b3: Button = main.mk_btn("PvP", func():
		rank_tab = 2
		show_rank(), 0, 44)
	b1.text = ("[ Герои ]" if rank_tab == 0 else "Герои")
	b2.text = ("[ Кланы ]" if rank_tab == 1 else "Кланы")
	b3.text = ("[ PvP ]" if rank_tab == 2 else "PvP")
	b1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b3.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.add_child(b1)
	tabs.add_child(b2)
	tabs.add_child(b3)
	vb.add_child(tabs)
	var me := int(rank.get("me", 0))
	var mc := int(rank.get("myClan", 0))
	var info_txt := "Ваше место: %d из %d" % [me, int(rank.get("total", 0))] if rank_tab == 0 else ("Ваше место в PvP: %d" % int(rank.get("myPvp", 0)) if int(rank.get("myPvp", 0)) > 0 else "Вы ещё не набрали чести: победите игрока на Поле Раздора") if rank_tab == 2 else ("Ваш клан: %d место" % mc if mc > 0 else "Вы не состоите в клане")
	vb.add_child(main.mk_label(info_txt, 15, C_GOLD, true))
	var list := _list_box(vb, 360 if main.portrait else 280)
	if rank_tab == 2:
		if rank.get("pvp", []).is_empty():
			list.add_child(main.mk_label("Бойцов с честью пока нет", 16, C_DIM, true))
		for h in rank.get("pvp", []):
			var mine2 := str(h.n) == str(info.get("name", ""))
			var sub2 := "%s · честь %d · побед %d / поражений %d%s%s" % [str(h.t), int(h.h), int(h.k), int(h.d), ((" · клан " + str(h.cl)) if str(h.cl) != "" else ""), ("  · в игре" if int(h.on) == 1 else "")]
			_row(list, "%d. %s  ур. %d" % [int(h.i), str(h.n), int(h.l)], sub2, "", func(): pass, C_TEAL if mine2 else C_TEXT)
	elif rank_tab == 0:
		for h in rank.get("heroes", []):
			var mine := int(h.id) == int(rank.get("myId", 0))
			var who: String = "%s %s" % [main.RACES[clampi(int(h.r), 0, 4)], str(PROF_NAMES.get(int(h.p), "Воин" if int(h.c) == 0 else "Маг"))]
			var sub_t := who + ((" · клан " + str(h.cl)) if str(h.cl) != "" else "") + ("  · в игре" if int(h.on) == 1 else "")
			_row(list, "%d. %s  ур. %d" % [int(h.i), str(h.n), int(h.l)], sub_t, "", func(): pass, C_TEAL if mine else C_TEXT)
	else:
		if rank.get("clans", []).is_empty():
			list.add_child(main.mk_label("Кланов пока нет", 16, C_DIM, true))
		for c in rank.get("clans", []):
			var sub_t := "Игроков: %d, сумма уровней: %d" % [int(c.m), int(c.s)] + ((" · " + str(c.castle)) if str(c.castle) != "" else "")
			_row(list, "%d. %s" % [int(c.i), str(c.n)], sub_t, "", func(): pass, C_GOLD if str(c.castle) != "" else C_TEXT)
	vb.add_child(main.mk_btn("Закрыть", _close_modal, 0, 52))
	_restore_scroll(keep)

func show_daily() -> void:
	var keep := _keep_scroll() if open_kind == "daily" else 0
	open_kind = "daily"
	var vb: VBoxContainer = main.modal("Задания дня")
	var left := int(daily.get("reset", 0))
	vb.add_child(main.mk_label("Обновление через %d ч %d мин" % [left / 3600, (left % 3600) / 60], 15, C_DIM, true))
	var list := _list_box(vb, 330 if main.portrait else 270)
	for t in daily.get("list", []):
		var done := int(t.done) == 1
		var title: String = "%s  %d/%d" % [str(t.name), int(t.got), int(t.need)] + ("  [выполнено]" if done else "")
		_row(list, title, "%s\nНаграда: %d адены, %d опыта" % [str(t.desc), int(t.adena), int(t.exp)], "", func(): pass, C_TEAL if done else C_TEXT)
	var bonus := "Бонус за все три: %s" % str(daily.get("bonusText", ""))
	if int(daily.get("bonus", 0)) == 1:
		bonus += "  (получен)"
	vb.add_child(main.mk_label(bonus, 15, C_GOLD, true))
	vb.add_child(main.mk_btn("Закрыть", _close_modal, 0, 52))
	_restore_scroll(keep)

const GRADE_COL := [Color("7a6e60"), Color("6fbf73"), Color("5aa0ff"), Color("b57aff"), Color("ffb347")]
var bag_sel := 0

func _cell_btn(cb: Callable) -> Button:
	## кнопка-ячейка: тянется пальцем вместе со списком, нажатие срабатывает только если палец не двигался
	var st := {"d": 0.0}
	var b := Button.new()
	b.pressed.connect(func():
		if float(st.d) > 12.0:
			return
		cb.call())
	b.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventScreenTouch and ev.pressed:
			st.d = 0.0
		elif ev is InputEventScreenDrag:
			st.d = float(st.d) + absf(ev.relative.y)
			var n: Node = b.get_parent()
			while n != null and not (n is ScrollContainer):
				n = n.get_parent()
			if n != null and float(st.d) > 12.0:
				(n as ScrollContainer).scroll_vertical -= int(ev.relative.y))
	return b

func _slot_box(col: Color, filled: bool, selected: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.085, 0.07, 0.065, 0.96) if filled else Color(0.03, 0.025, 0.025, 0.85)
	sb.set_border_width_all(3 if selected else 2)
	sb.border_color = Color("ffe08a") if selected else col
	sb.set_corner_radius_all(6)
	return sb

func _item_col(t: int) -> Color:
	var d: Dictionary = defs.get(str(t), {})
	if d.has("rare"):
		return Color("c77dff")
	if d.has("slot"):
		return GRADE_COL[clampi(int(d.get("grade", 0)), 0, 4)]
	if d.has("res"):
		return Color("ffe08a")
	if d.has("use"):
		return Color("e0675f") if d.use.has("hp") else Color("5a9bf0")
	if d.has("scroll"):
		return Color("e0b85c")
	return GRADE_COL[0]

func _item_cell(it, size: float, cb: Callable, empty_name := "") -> Button:
	## ячейка вещи: рамка по редкости, значок, +N сверху, количество снизу; it == null — пустой слот снаряжения
	var b := _cell_btn(cb)
	b.custom_minimum_size = Vector2(size, size)
	b.focus_mode = Control.FOCUS_NONE
	var filled: bool = it != null
	var t := int(it.t) if filled else 0
	var selected: bool = filled and int(it.u) == bag_sel
	var col := _item_col(t) if filled else Color("554233")
	for sn in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(sn, _slot_box(col, filled, selected))
	if filled:
		var ic := item_icon(t)
		if ic != null:
			b.icon = ic
			b.expand_icon = true
			b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			b.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
			b.add_theme_constant_override("icon_max_width", int(size * 0.66))
		else:
			b.text = item_name(t).substr(0, 6)
		var plus := int(it.get("p", 0))
		if plus > 0:
			b.add_child(_corner_label("+%d" % plus, Color("ffe08a"), false))
		if int(it.n) > 1:
			b.add_child(_corner_label(str(int(it.n)), Color.WHITE, true))
	else:
		b.text = empty_name
		b.add_theme_font_size_override("font_size", 12)
		b.add_theme_color_override("font_color", Color("7a6a56"))
	return b

func _corner_label(txt: String, col: Color, right: bool) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", 14)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
	l.add_theme_constant_override("outline_size", 5)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if right:
		l.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		l.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		l.grow_vertical = Control.GROW_DIRECTION_BEGIN
		l.offset_right = -5
		l.offset_bottom = -2
	else:
		l.position = Vector2(5, 1)
	return l

func _bag_find(uid: int) -> Dictionary:
	for it in inv.items:
		if int(it.u) == uid:
			return it
	return {}

func _bag_detail(vb: VBoxContainer) -> void:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(0, 124)
	p.add_theme_stylebox_override("panel", _slot_box(Color("553f2e"), false, false))
	vb.add_child(p)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	p.add_child(hb)
	var it: Dictionary = _bag_find(bag_sel)
	if it.is_empty():
		var hint: Label = main.mk_label("Нажмите на вещь, чтобы увидеть описание и действия", 15, C_DIM, true)
		hint.custom_minimum_size = Vector2(0, 74)
		hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(hint)
		return
	var t := int(it.t)
	var d: Dictionary = defs.get(str(t), {})
	var uid := int(it.u)
	var plus := int(it.get("p", 0))
	var eq := int(it.e) == 1
	var ic := TextureRect.new()
	ic.texture = item_icon(t)
	ic.custom_minimum_size = Vector2(56, 56)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	hb.add_child(ic)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 4)
	hb.add_child(col)
	var nm: Label = main.mk_label(item_name(t) + (" +%d" % plus if plus > 0 else "") + (" ×%d" % int(it.n) if int(it.n) > 1 else ""), 18, _item_col(t), false)
	col.add_child(nm)
	var desc := item_desc(t, plus)
	if desc == "":
		desc = "Трофей: продаётся торговцу."
	var dl: Label = main.mk_label(desc, 14, C_TEXT, false)
	dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(dl)
	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 8)
	col.add_child(btns)
	var act := ""
	if d.has("slot"):
		act = "Снять" if eq else "Надеть"
	elif d.has("use"):
		act = "Использовать"
	if act != "":
		var b1: Button = main.gold_btn(act, func(): net.send_i32(0x20, uid), 50, 20)
		b1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btns.add_child(b1)
	if d.has("slot") and int(d.slot) < 4 and plus < int(ench.get("max", 10)):
		var sc := 230 if int(d.slot) == 0 else 231
		var need := 1 + int(int(d.get("lvl", 1)) / 20)
		var have := _count_item(sc)
		var ch := 100 if plus + 1 <= int(ench.get("safe", 3)) else int(round(float(ench.get("chance", {}).get(str(plus + 1), 0.0)) * 100.0))
		var b2: Button = main.dark_btn("Усилить +%d  (%d%%)" % [plus + 1, ch], func(): net.send_i32(0x2B, uid), 50, 19)
		b2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btns.add_child(b2)
		var ev: Label = main.mk_label("Нужно свитков: %d, у вас %d" % [need, have], 13, C_TEAL if have >= need else Color("ff7b6b"), false)
		col.add_child(ev)

func show_inventory() -> void:
	var keep := _keep_scroll() if open_kind == "inv" else 0
	open_kind = "inv"
	if bag_sel != 0 and _bag_find(bag_sel).is_empty():
		bag_sel = 0
	var port: bool = main.portrait
	var body: VBoxContainer = main.big_window("Инвентарь")
	main.win_head.add_child(main.head_chip("%s  Ур. %d" % [str(info.get("name", "")), int(info.get("level", 1))], false))
	main.win_head.add_child(main.head_chip(_fmt_num(int(inv.get("adena", 0)))))
	var worn := {}
	for it in inv.items:
		if int(it.e) == 1:
			var wsl := int(defs.get(str(int(it.t)), {}).get("slot", -1))
			if not worn.has(wsl):
				worn[wsl] = []
			worn[wsl].append(it)
	var cs := 58.0 if port else 70.0
	# ---- кукла героя
	var doll := VBoxContainer.new()
	doll.add_theme_constant_override("separation", 8)
	var mid := HBoxContainer.new()
	mid.alignment = BoxContainer.ALIGNMENT_CENTER
	mid.add_theme_constant_override("separation", 8)
	doll.add_child(mid)
	var colL := VBoxContainer.new()
	colL.add_theme_constant_override("separation", 6)
	var colR := VBoxContainer.new()
	colR.add_theme_constant_override("separation", 6)
	var names := ["Оружие", "Броня", "Шлем", "Сапоги", "", "", "Ожерелье"]
	for sl in [2, 1, 3]:
		colL.add_child(_doll_slot(worn, sl, names[sl], 0, cs))
	for sl in [0, 6]:
		colR.add_child(_doll_slot(worn, sl, names[sl], 0, cs))
	mid.add_child(colL)
	var pp := PanelContainer.new()
	pp.custom_minimum_size = Vector2(150, 3 * cs + 12) if port else Vector2(190, 3 * cs + 12)
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color(0.02, 0.016, 0.02, 0.55)
	psb.set_corner_radius_all(10)
	psb.set_border_width_all(1)
	psb.border_color = Color(C_GOLD, 0.35)
	pp.add_theme_stylebox_override("panel", psb)
	var hero := TextureRect.new()
	var tpl := int(ents[me_id].tpl) if ents.has(me_id) else 0
	hero.texture = _tex("c_%d_%d" % [tpl / 10, tpl % 10])
	hero.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	hero.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pp.add_child(hero)
	mid.add_child(pp)
	mid.add_child(colR)
	var jrow := HBoxContainer.new()
	jrow.alignment = BoxContainer.ALIGNMENT_CENTER
	jrow.add_theme_constant_override("separation", 6)
	doll.add_child(jrow)
	for js in [[4, 0, "Кольцо"], [4, 1, "Кольцо"], [5, 0, "Серьга"], [5, 1, "Серьга"]]:
		jrow.add_child(_doll_slot(worn, int(js[0]), str(js[2]), int(js[1]), cs))
	var stb := PanelContainer.new()
	var ssb := StyleBoxFlat.new()
	ssb.bg_color = Color(0.03, 0.025, 0.025, 0.9)
	ssb.border_color = Color(C_GOLD, 0.35)
	ssb.set_border_width_all(1)
	ssb.set_corner_radius_all(8)
	ssb.content_margin_left = 10
	ssb.content_margin_right = 10
	ssb.content_margin_top = 6
	ssb.content_margin_bottom = 6
	stb.add_theme_stylebox_override("panel", ssb)
	var sg := GridContainer.new()
	sg.columns = 2
	sg.add_theme_constant_override("h_separation", 18)
	sg.add_theme_constant_override("v_separation", 2)
	stb.add_child(sg)
	for kv in [["Физ. атк", "patk"], ["Маг. атк", "matk"], ["Физ. защ", "pdef"], ["Маг. защ", "mdef"]]:
		var rl: Label = main.mk_label("%s  %d" % [kv[0], int(info.get(kv[1], 0))], 17, C_TEXT, false)
		rl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sg.add_child(rl)
	doll.add_child(stb)
	# ---- вещи
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	_tabbar(right, ["Всё", "Экипировка", "Расходники", "Прочее"], bag_tab, func(i): bag_tab = i; show_inventory())
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(0, 150)
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(sc)
	var grid := GridContainer.new()
	grid.columns = 5 if port else 8
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(grid)
	var items: Array = []
	for it in inv.items:
		if int(it.e) != 0:
			continue
		var dfx: Dictionary = defs.get(str(int(it.t)), {})
		var cat := 0 if dfx.has("slot") else (1 if (dfx.has("use") or dfx.has("scroll")) else 2)
		if bag_tab == 0 or bag_tab == cat + 1:
			items.append(it)
	items.sort_custom(func(a, b):
		var da: Dictionary = defs.get(str(int(a.t)), {})
		var db: Dictionary = defs.get(str(int(b.t)), {})
		var ka := 0 if da.has("slot") else (1 if da.has("use") else (2 if da.has("scroll") else 3))
		var kb := 0 if db.has("slot") else (1 if db.has("use") else (2 if db.has("scroll") else 3))
		if ka != kb:
			return ka < kb
		return int(a.t) > int(b.t))
	var cell := 86.0 if port else 78.0
	for it in items:
		var uid := int(it.u)
		grid.add_child(_item_cell(it, cell, func():
			bag_sel = uid
			show_inventory()))
	if items.is_empty():
		grid.columns = 1
		grid.add_child(main.mk_label("Здесь пока пусто.", 17, C_DIM, true))
	_bag_detail(right)
	# нижняя полоса: адена, заполнение сумки, подсказка
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	right.add_child(bar)
	var cap := maxi(1, int(inv.get("cap", 60)))
	var cnt: int = inv.items.size()
	var pct := clampi(int(round(100.0 * cnt / cap)), 0, 100)
	var pb := ProgressBar.new()
	pb.min_value = 0
	pb.max_value = cap
	pb.value = cnt
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(0, 22)
	pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var pbg := StyleBoxFlat.new()
	pbg.bg_color = Color(0.03, 0.025, 0.025, 0.95)
	pbg.border_color = Color(C_GOLD, 0.5)
	pbg.set_border_width_all(1)
	pbg.set_corner_radius_all(4)
	var pfl := StyleBoxFlat.new()
	pfl.bg_color = Color("e2b43c") if pct < 90 else Color("d9483b")
	pfl.set_corner_radius_all(4)
	pb.add_theme_stylebox_override("background", pbg)
	pb.add_theme_stylebox_override("fill", pfl)
	bar.add_child(pb)
	bar.add_child(main.flat_label("%d%%" % pct, 17, C_TEXT))
	bar.add_child(main.flat_label("%d / %d" % [cnt, cap], 19, C_TEXT))
	_help_btn(bar, "Инвентарь", "Нажмите на вещь: внизу появятся описание и действия. Экипированные вещи показаны слева на герое, нажмите на них, чтобы снять. Сумка вмещает %d вещей." % cap)
	if port:
		body.add_child(doll)
		body.add_child(right)
	else:
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 14)
		hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
		body.add_child(hb)
		doll.custom_minimum_size = Vector2(3 * cs + 190 + 28, 0)
		hb.add_child(doll)
		hb.add_child(right)
	_restore_scroll(keep)

func _doll_slot(worn: Dictionary, sl: int, nm: String, idx := 0, size := 66.0) -> Button:
	var arr: Array = worn.get(sl, [])
	var it = arr[idx] if idx < arr.size() else null
	return _item_cell(it, size, func():
		if it != null:
			bag_sel = int(it.u)
			show_inventory(), nm)

var shop_qty := 1

func show_shop() -> void:
	var keep := _keep_scroll() if open_kind == "shop" else 0
	open_kind = "shop"
	var vb: VBoxContainer = main.modal(str(npc_data.get("name", "Торговец")))
	var honor_shop := str(npc_data.get("cur", "")) == "honor"
	if honor_shop:
		shop_tab = 0
		vb.add_child(main.mk_label("Ваша честь: %d  ·  звание «%s»" % [int(char_info.get("honor", npc_data.get("have", 0))), str(char_info.get("title", npc_data.get("title", "")))], 17, C_GOLD, true))
	else:
		vb.add_child(main.mk_label("Ваша адена: %d" % int(inv.adena), 17, C_GOLD, true))
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	tabs.visible = not honor_shop
	vb.add_child(tabs)
	var b1: Button = main.mk_btn("Купить", func():
		shop_tab = 0
		show_shop(), 0, 46)
	b1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.add_child(b1)
	var b2: Button = main.mk_btn("Продать", func():
		shop_tab = 1
		show_shop(), 0, 46)
	b2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.add_child(b2)
	(b1 if shop_tab == 0 else b2).add_theme_color_override("font_color", C_GOLD)
	if shop_tab == 0 and not honor_shop:
		var qrow := HBoxContainer.new()
		qrow.add_theme_constant_override("separation", 6)
		vb.add_child(main.mk_label("Сколько покупать за раз (зелья, свитки, стрелы):", 15, C_DIM, false))
		vb.add_child(qrow)
		for q in [1, 10, 25, 50, 99]:
			var qb := Button.new()
			qb.text = "×%d" % q
			qb.custom_minimum_size = Vector2(0, 44)
			qb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			main.tab_style(qb, q == shop_qty, 18)
			var qv: int = q
			qb.pressed.connect(func():
				shop_qty = qv
				show_shop())
			qrow.add_child(qb)
	var list := _list_box(vb, 300 if main.portrait else 240)
	var nid := int(npc_data.get("id", 0))
	if shop_tab == 0:
		for s in npc_data.get("stock", []):
			var t := int(s.t)
			var price := int(s.price)
			var cnt := 1 if (honor_shop or defs.get(str(t), {}).has("slot")) else shop_qty
			_next_icon = item_icon(t)
			var btxt := ("Купить\n%d чести" % price) if honor_shop else ("Купить%s\n%d" % [(" ×%d" % cnt) if cnt > 1 else "", price * cnt])
			_row(list, item_name(t), item_desc(t), btxt, func():
				var w := NetS.W()
				w.put_32(nid)
				w.put_32(t)
				w.put_32(cnt)
				net.send_frame(0x21, w.data_array))
	else:
		var k := float(npc_data.get("sellk", 0.3))
		var any := false
		for it in inv.items:
			if int(it.e) == 1:
				continue
			any = true
			var t := int(it.t)
			var uid := int(it.u)
			var n := int(it.n)
			_next_icon = item_icon(t)
			_row(list, item_name(t) + (" ×%d" % n if n > 1 else ""), "Цена за штуку: %d" % sell_price(t, k), "Продать\n%d" % (sell_price(t, k) * n), func():
				var w := NetS.W()
				w.put_32(uid)
				w.put_32(n)
				net.send_frame(0x22, w.data_array))
		if not any:
			list.add_child(main.mk_label("Продавать нечего", 17, C_DIM, true))
	vb.add_child(main.mk_btn("Закрыть", _close_modal, 0, 52))
	_restore_scroll(keep)

func show_master() -> void:
	open_kind = "master"
	var vb: VBoxContainer = main.modal(str(npc_data.get("name", "Наставник")))
	var nid := int(npc_data.get("id", 0))
	var price := int(npc_data.get("price", 0))
	if int(npc_data.get("cur", 0)) > 0:
		vb.add_child(main.mk_label("Ваша профессия: %s. Вторая профессия выбирается один раз." % str(npc_data.get("curName", "")), 17, C_TEXT, true))
	elif int(npc_data.get("can", 0)) == 0:
		vb.add_child(main.mk_label("Вторая профессия доступна с %d уровня и стоит %d адены. Посмотри, что тебя ждёт:" % [int(npc_data.get("lvl", 20)), price], 16, C_DIM, true))
	else:
		vb.add_child(main.mk_label("Выбери путь. Это можно сделать один раз, цена %d адены." % price, 16, C_DIM, true))
	var list := _list_box(vb, 320 if main.portrait else 260)
	for o in npc_data.get("opts", []):
		var pid := int(o.id)
		var can := int(npc_data.get("can", 0)) == 1
		_row(list, str(o.name), str(o.desc), "Выбрать" if can else "", func():
			if not can:
				return
			var w := NetS.W()
			w.put_32(nid)
			w.put_u8(pid)
			net.send_frame(0x27, w.data_array)
			_close_modal(), C_GOLD if can else C_DIM)
	vb.add_child(main.mk_btn("Закрыть", _close_modal, 0, 52))

func _buff_send(act: int, bid: int) -> void:
	var w := NetS.W()
	w.put_32(int(npc_data.get("id", 0)))
	w.put_u8(act)
	w.put_32(bid)
	net.send_frame(0x2F, w.data_array)

func _gate_send(act: int) -> void:
	var w := NetS.W()
	w.put_32(int(npc_data.get("id", 0)))
	w.put_u8(act)
	net.send_frame(0x30, w.data_array)
	_close_modal()

func show_gate() -> void:
	open_kind = "gate"
	var vb: VBoxContainer = main.modal(str(npc_data.get("name", "Врата")))
	var dn := str(npc_data.get("dname", "Подземелье"))
	if int(npc_data.get("dun", 0)) == 1:
		vb.add_child(main.mk_label("Вы в подземелье «%s». Хранитель сидит в дальнем конце зала. Отсюда можно вернуться в Ледяную Гавань." % dn, 16, C_DIM, true))
		vb.add_child(main.mk_btn("Выйти из подземелья", func(): _gate_send(2), 0, 56))
	else:
		vb.add_child(main.mk_label("За этими вратами лежит «%s»: закрытое подземелье со стражами и Хранителем. Вход с %d уровня. Лучше идти группой." % [dn, int(npc_data.get("lvl", 40))], 16, C_DIM, true))
		vb.add_child(main.mk_btn("Войти в «%s»" % dn, func(): _gate_send(1), 0, 56))
	vb.add_child(main.mk_btn("Закрыть", _close_modal, 0, 48))

func show_buffer() -> void:
	open_kind = "buff"
	var vb: VBoxContainer = main.modal(str(npc_data.get("name", "Баффер")))
	var free := int(npc_data.get("free", 0)) == 1
	var info := "Баффы действуют %d мин., одновременно до %d. " % [int(npc_data.get("dur", 20)), int(npc_data.get("slots", 12))]
	info += "Для новичков бесплатно." if free else "Цена зависит от вашего уровня."
	vb.add_child(main.mk_label(info, 15, C_DIM, true))
	var list := _list_box(vb, 330 if main.portrait else 250)
	var nowb := Time.get_ticks_msec() / 1000.0
	list.add_child(main.mk_label("Наборы (дешевле, чем по отдельности)", 16, C_GOLD))
	for st in npc_data.get("presets", []):
		var sid := int(st.id)
		var pr := int(st.price)
		_next_icon = _itex(str(SET_ICON.get(sid, "s_1")))
		_row(list, "Набор: %s" % str(st.name), str(st.desc), "Взять" if pr == 0 else "%d" % pr, func():
			_buff_send(2, sid), C_GOLD)
	list.add_child(main.mk_label("Отдельные баффы", 16, C_GOLD))
	for b in npc_data.get("buffs", []):
		var bid := int(b.id)
		var bp := int(b.price)
		var sub := str(b.desc)
		if buff_end.has(bid) and buff_end[bid] > nowb:
			sub += "  •  действует"
		_next_icon = _buff_icon(bid)
		_row(list, str(b.name), sub, "Взять" if bp == 0 else "%d" % bp, func():
			_buff_send(1, bid), C_TEXT)
	vb.add_child(main.mk_btn("Снять все баффы", func(): _buff_send(3, 0), 0, 46))
	vb.add_child(main.mk_btn("Закрыть", _close_modal, 0, 52))

func show_tp() -> void:
	open_kind = "tp"
	var vb: VBoxContainer = main.modal(str(npc_data.get("name", "Телепорт")))
	var list := _list_box(vb, 300 if main.portrait else 260)
	var nid := int(npc_data.get("id", 0))
	var price := int(npc_data.get("price", 0))
	for d in npc_data.get("dests", []):
		var tid := int(d.id)
		var title := "%s — %s" % [str(d.name), "бесплатно" if int(d.get("price", price)) == 0 else "%d адены" % int(d.get("price", price))]
		var sub := ("Место охоты, ур. %s. Нужен уровень %d" % [str(d.get("lv", "")), int(d.lvl)]) if int(d.get("spot", 0)) == 1 else "Селение, ур. %s. Нужен уровень %d" % [str(d.get("lv", "")), int(d.lvl)]
		_row(list, title, sub, "Телепорт", func():
			var w := NetS.W()
			w.put_32(nid)
			w.put_32(tid)
			net.send_frame(0x25, w.data_array)
			_close_modal(), C_TEXT)
	vb.add_child(main.mk_btn("Закрыть", _close_modal, 0, 52))

func show_quest() -> void:
	open_kind = "quest"
	var vb: VBoxContainer = main.modal(str(npc_data.get("name", "Староста")))
	var list := _list_box(vb, 380 if main.portrait else 330)
	var nid := int(npc_data.get("id", 0))
	var qs: Array = npc_data.get("quests", [])
	if qs.is_empty():
		list.add_child(main.mk_label("Пока заданий нет. Загляни позже.", 17, C_DIM, true))
	for q in qs:
		var qid := int(q.id)
		var st := int(q.state)
		var sub := "%s\nНаграда: %s" % [str(q.text), str(q.reward)]
		var btn := ""
		var title := str(q.name)
		if st == 0:
			btn = "Взять"
		elif st == 1:
			title += "  (%d/%d)" % [int(q.n), int(q.need)]
		elif st == 2:
			title += "  (выполнено)"
			btn = "Сдать"
		else:
			title += "  (нужен ур. %d)" % int(q.lvl)
			sub = "Награда: %s" % str(q.reward)
		var act := 0 if st == 0 else 1
		_row(list, title, sub, btn, func():
			var w := NetS.W()
			w.put_32(nid)
			w.put_32(qid)
			w.put_u8(act)
			net.send_frame(0x24, w.data_array), C_GOLD if st == 2 else C_TEXT)
	vb.add_child(main.mk_btn("Закрыть", _close_modal, 0, 52))

const ZONE_COL := [Color(0.19, 0.31, 0.17), Color(0.33, 0.30, 0.25), Color(0.66, 0.72, 0.78), Color(0.29, 0.19, 0.18)]

func _map_draw(c: Control, big: bool) -> void:
	var sz := c.size
	if sz.x < 10.0:
		return
	var f := minf(sz.x / WORLD_W, sz.y / WORLD_H)
	var off := Vector2((sz.x - WORLD_W * f) * 0.5, (sz.y - WORLD_H * f) * 0.5)
	if not big and ents.has(me_id):
		# малая карта: окно вокруг героя, 12 000 шагов в ширину
		f = sz.x / 12000.0
		off = sz * 0.5 - Vector2(ents[me_id].x, ents[me_id].y) * f
	c.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.092, 0.070, 0.052, 0.9))
	var cell := 1200.0 if big else 600.0
	var cx0 := 0
	var cx1 := int(WORLD_W / cell)
	var cy0 := 0
	var cy1 := int(WORLD_H / cell)
	if not big:
		cx0 = maxi(0, int(floorf(-off.x / f / cell)))
		cx1 = mini(cx1, int(ceilf((sz.x - off.x) / f / cell)))
		cy0 = maxi(0, int(floorf(-off.y / f / cell)))
		cy1 = mini(cy1, int(ceilf((sz.y - off.y) / f / cell)))
	for gy in range(cy0, cy1 + 1):
		for gx in range(cx0, cx1 + 1):
			var wp := Vector2(gx * cell, gy * cell)
			if wp.x >= WORLD_W or wp.y >= WORLD_H:
				continue
			var zc: Color = ZONE_COL[_zone_at(wp + Vector2(cell, cell) * 0.5)]
			c.draw_rect(Rect2(off + wp * f, Vector2(minf(cell, WORLD_W - wp.x), minf(cell, WORLD_H - wp.y)) * f + Vector2(0.6, 0.6)), Color(zc, 0.95))
	c.draw_rect(Rect2(off, Vector2(WORLD_W, WORLD_H) * f), Color(0.55, 0.45, 0.25, 0.7), false, 1.0)
	for pts in WD.ROADS:
		var pl := PackedVector2Array()
		for q in pts:
			pl.append(off + (q as Vector2) * f)
		c.draw_polyline(pl, Color(0.85, 0.75, 0.5, 0.75), 1.5 if big else 2.0)
	for sp in WD.SPOTS:
		var spp: Vector2 = off + (sp.p as Vector2) * f
		c.draw_circle(spp, 4.0 if big else 3.0, Color(0.95, 0.45, 0.35))
		if big:
			c.draw_string(ThemeDB.fallback_font, spp + Vector2(-60, 14), str(sp.name), HORIZONTAL_ALIGNMENT_CENTER, 120, 10, Color(1, 0.7, 0.6))
	var font := ThemeDB.fallback_font
	for t in TOWNS:
		var p: Vector2 = off + (t.p as Vector2) * f
		c.draw_circle(p, ZONE_R * f, Color(0.88, 0.72, 0.36, 0.10))
		c.draw_arc(p, ZONE_R * f, 0, TAU, 48, Color(0.88, 0.72, 0.36, 0.35), 1.0)
		c.draw_circle(p, 5.0 if big else 3.0, Color("e0b85c"))
		if big:
			c.draw_string(font, p + Vector2(-75, -ZONE_R * f - 6), str(t.name), HORIZONTAL_ALIGNMENT_CENTER, 150, 12, Color(0.95, 0.85, 0.55))
	if big:
		var my_l := int(info.get("level", 1))
		for a in MOB_AREAS:
			var dc := _diff_col(int(a[2]) - my_l)
			var cp: Vector2 = off + Vector2(float(a[3]), float(a[4])) * f
			var pts := PackedVector2Array()
			for k in 20:
				var an := TAU * k / 20.0
				pts.append(cp + Vector2(cos(an) * float(a[5]), sin(an) * float(a[6])) * f)
			c.draw_colored_polygon(pts, Color(dc.r, dc.g, dc.b, 0.16))
			pts.append(pts[0])
			c.draw_polyline(pts, Color(dc.r, dc.g, dc.b, 0.55), 1.0)
		for a in MOB_AREAS:
			var cp2: Vector2 = off + Vector2(float(a[3]), float(a[4])) * f
			var tx := str(int(a[2]))
			c.draw_string_outline(font, cp2 + Vector2(-12, 4), tx, HORIZONTAL_ALIGNMENT_CENTER, 24, 11, 3, Color(0, 0, 0, 0.85))
			c.draw_string(font, cp2 + Vector2(-12, 4), tx, HORIZONTAL_ALIGNMENT_CENTER, 24, 11, Color(1, 1, 1, 0.95))
	var wz: Vector3 = WD.WAR
	var wp: Vector2 = off + Vector2(wz.x, wz.y) * f
	c.draw_circle(wp, wz.z * f, Color(0.85, 0.12, 0.1, 0.18))
	c.draw_arc(wp, wz.z * f, 0, TAU, 48, Color(0.95, 0.25, 0.2, 0.85), 1.5)
	if big:
		c.draw_string_outline(font, wp + Vector2(-70, 4), WD.WAR_NAME, HORIZONTAL_ALIGNMENT_CENTER, 140, 12, 3, Color(0, 0, 0, 0.9))
		c.draw_string(font, wp + Vector2(-70, 4), WD.WAR_NAME, HORIZONTAL_ALIGNMENT_CENTER, 140, 12, Color(1, 0.6, 0.5))
	for cs in siege:
		var cq: Vector2 = off + Vector2(float(cs.x), float(cs.y)) * f
		var cc := Color(0.95, 0.35, 0.25) if int(cs.on) == 1 else Color(0.85, 0.75, 0.4)
		c.draw_rect(Rect2(cq - Vector2(4, 4), Vector2(8, 8)), cc)
		if big:
			c.draw_string(font, cq + Vector2(-60, 18), str(cs.name), HORIZONTAL_ALIGNMENT_CENTER, 120, 11, cc)
	for id in ents:
		var e: Dictionary = ents[id]
		if id == me_id or e.get("dead", false):
			continue
		var col := Color(0.85, 0.3, 0.3) if e.type == 1 else (Color(0.4, 0.8, 1.0) if e.type == 0 else Color(0.9, 0.8, 0.4))
		if e.type == 2:
			continue
		c.draw_circle(off + Vector2(e.x, e.y) * f, 2.5 if big else 1.5, col)
	if map_pin.x >= 0.0:
		var pp: Vector2 = off + map_pin * f
		var pl := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 200.0)
		if big and ents.has(me_id):
			var me_p: Vector2 = off + Vector2(ents[me_id].x, ents[me_id].y) * f
			c.draw_dashed_line(me_p, pp, Color(1, 0.9, 0.4, 0.7), 1.5, 6.0)
		c.draw_arc(pp, (8.0 if big else 5.0) + pl * 3.0, 0, TAU, 20, Color("ffd45e"), 2.0)
		c.draw_circle(pp, 3.0, Color("ffd45e"))
	if ents.has(me_id):
		var mp: Vector2 = off + Vector2(ents[me_id].x, ents[me_id].y) * f
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 250.0)
		c.draw_circle(mp, (7.0 if big else 5.0) + pulse * 2.0, Color(1, 1, 1, 0.25))
		c.draw_circle(mp, 4.0 if big else 3.0, Color(1, 1, 1))

## цвет и слово по разнице уровней: подсказывает, куда идти охотиться
func _diff_col(d: int) -> Color:
	if d <= -6:
		return Color("9c8e7f")
	if d <= 1:
		return Color("6fd36f")
	if d <= 3:
		return Color("ffd45e")
	return Color("ff6b5e")

func _diff_word(d: int) -> String:
	if d <= -6:
		return "слабоваты, мало опыта"
	if d <= 1:
		return "в самый раз"
	if d <= 3:
		return "сложнее, но по силам"
	return "опасно, вы бьёте слабее"

func _area_town(cx: Vector2) -> String:
	var best := ""
	var bd := 1e9
	for t in TOWNS:
		var dd := (t.p as Vector2).distance_to(cx)
		if dd < bd:
			bd = dd
			best = str(t.name)
	return best

func show_world_map() -> void:
	var keep := _keep_scroll() if open_kind == "map" else 0
	open_kind = "map"
	var vb: VBoxContainer = main.modal("Карта мира")
	var xb: Button = main.mk_btn("Закрыть карту", _close_modal, 0, 46)
	vb.add_child(xb)
	var mc := Control.new()
	mc.custom_minimum_size = Vector2(0, 330 if main.portrait else 260)
	mc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mc.draw.connect(func(): _map_draw(mc, true))
	vb.add_child(mc)
	var upd := Timer.new()
	upd.wait_time = 0.1
	upd.autostart = true
	upd.timeout.connect(mc.queue_redraw)
	mc.add_child(upd)
	vb.add_child(main.mk_label("Селения безопасны: там можно торговать, брать задания и телепортироваться.", 13, C_DIM, true))
	vb.add_child(main.mk_label("Белая точка — вы. Цвет зон: зелёная — в самый раз, жёлтая — трудно, красная — опасно, серая — слишком слабые монстры. Цифра — уровень.", 13, C_DIM, true))
	var my_l := int(info.get("level", 1))
	var list := _list_box(vb, 250 if main.portrait else 190)
	var fair: Array = []
	var other: Array = []
	var mep := Vector2(float(ents[me_id].x), float(ents[me_id].y)) if ents.has(me_id) else Vector2.ZERO
	var areas: Array = MOB_AREAS.duplicate()
	areas.sort_custom(func(p: Array, q: Array) -> bool:
		return mep.distance_squared_to(Vector2(float(p[3]), float(p[4]))) < mep.distance_squared_to(Vector2(float(q[3]), float(q[4]))))
	for a in areas:
		var d := int(a[2]) - my_l
		if d >= -5 and d <= 3:
			if fair.size() < 14:
				fair.append(a)
		elif other.size() < 8:
			other.append(a)
	if map_pin.x >= 0.0:
		_row(list, "Метка: " + map_pin_name, "Идите по пунктирной линии. Метка пропадёт, когда дойдёте.", "Убрать", func():
			map_pin = Vector2(-1, -1)
			show_world_map(), C_GOLD)
	if not fair.is_empty():
		list.add_child(main.mk_label("Подходят вам сейчас (ближайшие)", 15, C_GOLD, false))
	for grp in [fair, other]:
		if grp == other and not other.is_empty():
			list.add_child(main.mk_label("Остальные рядом", 15, C_DIM, false))
		for a in grp:
			var d2 := int(a[2]) - my_l
			var nm := str(a[1])
			var pos := Vector2(float(a[3]), float(a[4]))
			_row(list, "%s  ур. %d" % [nm, int(a[2])], "%s · %s" % [_area_town(pos), _diff_word(d2)], "Показать", func():
				map_pin = pos
				map_pin_name = nm
				show_world_map(), _diff_col(d2))
	for t in TOWNS:
		list.add_child(main.mk_label("%s — монстры %s уровней" % [str(t.name), str(t.lv)], 14, C_TEXT, false))
	for c in siege:
		var st := "идёт осада!" if int(c.on) == 1 else "осада ежедневно в %d:00 по времени сервера" % int(c.hour)
		list.add_child(main.mk_label("%s (клан от %d ур.) — %s. Владелец: %s" % [str(c.name), int(c.lvl), st, str(c.owner) if str(c.owner) != "" else "никто"], 13, C_DIM, false))
	vb.add_child(main.mk_btn("Закрыть", _close_modal, 0, 52))
	_restore_scroll(keep)

func _clan_send(act: int, body: String = "") -> void:
	var w := NetS.W()
	w.put_u8(act)
	NetS.put_str(w, body)
	net.send_frame(0x29, w.data_array)

func _clan_invite(cname: String, from: String) -> void:
	var vb: VBoxContainer = main.modal("Приглашение в клан")
	vb.add_child(main.mk_label("%s приглашает вас в клан «%s». Члены клана получают бонус к опыту." % [from, cname], 18, C_TEXT, true))
	vb.add_child(main.mk_btn("Вступить", func(): _clan_send(2); _close_modal(), 0, 56))
	vb.add_child(main.mk_btn("Отказаться", func(): _clan_send(3); _close_modal(), 0, 52))

func _name_input(vb: VBoxContainer, hint: String) -> LineEdit:
	var le := LineEdit.new()
	le.placeholder_text = hint
	le.custom_minimum_size = Vector2(0, 50)
	le.add_theme_font_size_override("font_size", 20)
	vb.add_child(le)
	return le

## --- значок клана ---------------------------------------------------------
func _want_emblem(cid: int) -> void:
	if cid <= 0 or emblems.has(cid) or emb_asked.has(cid):
		return
	emb_asked[cid] = true
	var w := NetS.W()
	w.put_32(cid)
	net.send_frame(0x31, w.data_array)

func _emb_store(cid: int, b64: String) -> void:
	emb_asked[cid] = true
	if b64 == "":
		emblems[cid] = null
		return
	var raw := Marshalls.base64_to_raw(b64)
	if raw.size() != 16 * 12 * 4:
		emblems[cid] = null
		return
	emblems[cid] = ImageTexture.create_from_image(Image.create_from_data(16, 12, false, Image.FORMAT_RGBA8, raw))
	if open_kind == "clan":
		show_clan()

const EMB_PAL := ["000000", "ffffff", "8a8f98", "d32f2f", "f57c00", "fbc02d", "388e3c", "9ccc65", "26c6da", "1976d2", "283593", "7b1fa2", "ec407a", "6d4c41", "d4a017", "5d4037"]
## готовые шаблоны: символ — номер цвета палитры (0..9, a..f), точка — пусто
const EMB_TPL := {
	"Щит": ["................", "..222222222222..", ".23333333333332.", ".23333355333332.", ".23333555533332.", ".23333355333332.", ".23333333333332.", "..233333333332..", "...2333333332...", "....23333332....", ".....233332.....", "......2222......"],
	"Меч": ["..............2.", ".............22.", "............222.", "...........222..", "..........222...", ".2.......222....", ".22.....222.....", "..22...222......", "...22.222.......", "....5522........", "...55.5.........", "..5............."],
	"Корона": ["................", "..5....5....5...", "..55..555..55...", "..555.555.555...", "..5555555555....", "..5535555355....", "..5555555555....", "..5555555555....", "..eeeeeeeeee....", "................", "................", "................"],
	"Череп": ["................", "....11111111....", "...1111111111...", "..111111111111..", "..110011110011..", "..110011110011..", "..111111111111..", "...11111111111..", "....1100110.....", "....1111111.....", ".....1.1.1......", "................"],
	"Сердце": ["................", "..333....333....", ".33333..33333...", ".333333333333...", ".333333333333...", "..3333333333....", "...33333333.....", "....333333......", ".....3333.......", "......33........", "................", "................"],
	"Молния": ["................", ".......555......", "......555.......", ".....555........", "....55555555....", "......5555......", ".....555........", "....55..........", "....5...........", "................", "................", "................"],
}

func _emb_clear() -> void:
	emb_px = PackedColorArray()
	emb_px.resize(16 * 12)
	emb_px.fill(Color(0, 0, 0, 0))

func _emb_apply_tpl(rows: Array) -> void:
	_emb_clear()
	for y in range(12):
		var row: String = rows[y] if y < rows.size() else ""
		for x in range(16):
			var ch := row.substr(x, 1) if x < row.length() else "."
			if ch == ".":
				continue
			var idx := "0123456789abcdef".find(ch)
			if idx >= 0 and idx < EMB_PAL.size():
				emb_px[y * 16 + x] = Color(EMB_PAL[idx])

func _emb_b64() -> String:
	var bytes := PackedByteArray()
	for c in emb_px:
		bytes.append(int(round(c.r * 255.0)))
		bytes.append(int(round(c.g * 255.0)))
		bytes.append(int(round(c.b * 255.0)))
		bytes.append(255 if c.a >= 0.5 else 0)
	return Marshalls.raw_to_base64(bytes)

func show_emblem_editor() -> void:
	open_kind = "emblem"
	var cid := int(clan.get("id", 0))
	_emb_clear()
	var cur = emblems.get(cid, null)
	if cur != null:
		var im: Image = cur.get_image()
		for y in range(12):
			for x in range(16):
				emb_px[y * 16 + x] = im.get_pixel(x, y)
	var vb: VBoxContainer = main.modal("Значок клана")
	vb.add_child(main.mk_label("Нарисуйте значок 16 на 12 клеток: выберите цвет и касайтесь клеток. Он появится у всех рядом с ником игроков клана.", 16, C_DIM, true))
	var scr := ScrollContainer.new()
	scr.custom_minimum_size = Vector2(0, 690 if main.portrait else 330)
	scr.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scr)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scr.add_child(body)
	var cell := 30
	var gw := 16 * cell
	var grid := Control.new()
	grid.custom_minimum_size = Vector2(gw, 12 * cell + 52)
	grid.mouse_filter = Control.MOUSE_FILTER_STOP
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	emb_grid = grid
	var paint := func(pos: Vector2) -> void:
		var cx := int(pos.x / cell)
		var cy := int(pos.y / cell)
		if pos.x >= 0 and pos.y >= 0 and cx < 16 and cy < 12:
			emb_px[cy * 16 + cx] = emb_col
			grid.queue_redraw()
	grid.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			paint.call(ev.position)
		elif ev is InputEventMouseMotion and (ev.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			paint.call(ev.position))
	grid.draw.connect(func() -> void:
		var font := ThemeDB.fallback_font
		for y in range(12):
			for x in range(16):
				var rc := Rect2(x * cell, y * cell, cell, cell)
				grid.draw_rect(rc, Color(0.294, 0.239, 0.194) if (x + y) % 2 == 0 else Color(0.248, 0.198, 0.157))
				var pc: Color = emb_px[y * 16 + x]
				if pc.a > 0.5:
					grid.draw_rect(rc, pc)
		for i in range(17):
			grid.draw_line(Vector2(i * cell, 0), Vector2(i * cell, 12 * cell), Color(0, 0, 0, 0.35))
		for j in range(13):
			grid.draw_line(Vector2(0, j * cell), Vector2(gw, j * cell), Color(0, 0, 0, 0.35))
		var py := 12 * cell + 10
		grid.draw_string(font, Vector2(0, py + 22), "Так увидят:", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, C_DIM)
		for k in range(2):
			var sc := 1 + k
			var ox := 120.0 + k * 60.0
			for y in range(12):
				for x in range(16):
					var pc2: Color = emb_px[y * 16 + x]
					if pc2.a > 0.5:
						grid.draw_rect(Rect2(ox + x * sc, py + 2 + y * sc, sc, sc), pc2))
	body.add_child(grid)
	var pal := HFlowContainer.new()
	pal.add_theme_constant_override("h_separation", 6)
	pal.add_theme_constant_override("v_separation", 6)
	body.add_child(pal)
	for hx in EMB_PAL:
		var cb := Button.new()
		cb.custom_minimum_size = Vector2(46, 46)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(hx)
		sb.set_corner_radius_all(6)
		sb.set_border_width_all(2)
		sb.border_color = Color(1, 1, 1, 0.55)
		cb.add_theme_stylebox_override("normal", sb)
		cb.add_theme_stylebox_override("hover", sb)
		cb.add_theme_stylebox_override("pressed", sb)
		cb.pressed.connect(func(): emb_col = Color(hx))
		pal.add_child(cb)
	pal.add_child(main.mk_btn("Ластик", func(): emb_col = Color(0, 0, 0, 0), 96, 46))
	body.add_child(main.mk_label("Готовые шаблоны (потом можно дорисовать):", 15, C_DIM))
	var tpl_row := HFlowContainer.new()
	tpl_row.add_theme_constant_override("h_separation", 6)
	tpl_row.add_theme_constant_override("v_separation", 6)
	body.add_child(tpl_row)
	for tn in EMB_TPL.keys():
		var nm: String = tn
		tpl_row.add_child(main.mk_btn(nm, func():
			_emb_apply_tpl(EMB_TPL[nm])
			grid.queue_redraw(), 0, 44))
	body.add_child(main.mk_btn("Очистить", func():
		_emb_clear()
		grid.queue_redraw(), 0, 46))
	if OS.has_feature("web"):
		emb_up = main.mk_btn("Загрузить картинку с устройства", func(): pass, 0, 50)
		vb.add_child(emb_up)
		_emb_dom_start()
	vb.add_child(main.mk_btn("Сохранить значок", func():
		var w := NetS.W()
		NetS.put_str(w, _emb_b64())
		net.send_frame(0x32, w.data_array)
		_close_modal(), 0, 56))
	vb.add_child(main.mk_btn("Назад", func(): show_clan(), 0, 48))

## Выбор файла в браузере: поверх кнопки кладётся невидимое настоящее поле выбора файла,
## чтобы нажатие пользователя попало прямо в него (иначе браузеры блокируют окно выбора).
const EMB_JS := "(function(){ var c = document.querySelector('canvas'); if (!c) { return; } var r = c.getBoundingClientRect(); var sx = r.width / %f, sy = r.height / %f; var i = window.__embIn; if (!i) { i = document.createElement('input'); i.type = 'file'; i.accept = 'image/*'; window.__embIn = i; document.body.appendChild(i); i.onclick = function(){ i.value = ''; }; i.onchange = function(){ var f = i.files && i.files[0]; if (!f) { return; } var u = URL.createObjectURL(f); var im = new Image(); im.onload = function(){ var cv = document.createElement('canvas'); cv.width = 16; cv.height = 12; var x = cv.getContext('2d'); x.imageSmoothingEnabled = true; x.imageSmoothingQuality = 'high'; var s = Math.min(16 / im.width, 12 / im.height), w = im.width * s, h = im.height * s; x.drawImage(im, (16 - w) / 2, (12 - h) / 2, w, h); var d = x.getImageData(0, 0, 16, 12).data, a = []; for (var k = 0; k < d.length; k++) { a.push(d[k]); } window.__embRes = a.join(','); URL.revokeObjectURL(u); }; im.onerror = function(){ window.__embRes = 'err'; }; im.src = u; }; } window.__embRes = window.__embRes || ''; i.style.cssText = 'position:fixed;opacity:0;z-index:99999;cursor:pointer;left:' + (r.left + %f * sx) + 'px;top:' + (r.top + %f * sy) + 'px;width:' + (%f * sx) + 'px;height:' + (%f * sy) + 'px;'; })();"
const EMB_JS_OFF := "(function(){ if (window.__embIn) { window.__embIn.remove(); window.__embIn = null; } })();"

func _emb_dom_place() -> void:
	if not OS.has_feature("web") or open_kind != "emblem" or not is_instance_valid(emb_up):
		return
	var rc := emb_up.get_global_rect()
	var vs := get_viewport().get_visible_rect().size
	JavaScriptBridge.eval(EMB_JS % [vs.x, vs.y, rc.position.x, rc.position.y, rc.size.x, rc.size.y], true)

func _emb_dom_off() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval(EMB_JS_OFF, true)

func _emb_dom_start() -> void:
	get_tree().create_timer(0.2).timeout.connect(_emb_dom_place)
	get_tree().create_timer(0.5).timeout.connect(_emb_poll)
	if not get_viewport().size_changed.is_connected(_emb_dom_start_resize):
		get_viewport().size_changed.connect(_emb_dom_start_resize)

func _emb_dom_start_resize() -> void:
	if open_kind == "emblem":
		get_tree().create_timer(0.2).timeout.connect(_emb_dom_place)

func _emb_poll() -> void:
	if open_kind != "emblem" or not OS.has_feature("web"):
		_emb_dom_off()
		return
	var txt := str(JavaScriptBridge.eval("window.__embRes || ''", true))
	if txt == "":
		get_tree().create_timer(0.5).timeout.connect(_emb_poll)
		return
	JavaScriptBridge.eval("window.__embRes = ''", true)
	if txt == "err":
		chat_add(9, "", "Не удалось открыть картинку.")
		return
	var parts := txt.split(",")
	if parts.size() != 16 * 12 * 4:
		return
	for i in range(16 * 12):
		var a := int(parts[i * 4 + 3])
		emb_px[i] = Color(0, 0, 0, 0) if a < 128 else Color(int(parts[i * 4]) / 255.0, int(parts[i * 4 + 1]) / 255.0, int(parts[i * 4 + 2]) / 255.0, 1.0)
	if is_instance_valid(emb_grid):
		emb_grid.queue_redraw()

func show_clan() -> void:
	open_kind = "clan"
	_emb_dom_off()
	if int(clan.get("has", 0)) != 1:
		var vb0: VBoxContainer = main.modal("Клан")
		vb0.add_child(main.mk_label("Вы не в клане. Свой клан можно основать с 8 уровня за 5000 адены. Чем больше людей в клане, тем выше бонус к опыту. Или попросите предводителя пригласить вас.", 16, C_DIM, true))
		var ne := _name_input(vb0, "Название клана")
		vb0.add_child(main.mk_btn("Основать клан", func():
			if ne.text.strip_edges() != "":
				_clan_send(0, ne.text.strip_edges())
				_close_modal(), 0, 52))
		vb0.add_child(main.mk_btn("Закрыть", _close_modal, 0, 52))
		return
	var lead := int(clan.get("leader", 0)) == 1
	var vb: VBoxContainer = main.modal("Клан «%s»" % str(clan.get("name", "")))
	var mems: Array = clan.get("members", [])
	var my_cid := int(clan.get("id", 0))
	_want_emblem(my_cid)
	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 8)
	vb.add_child(hrow)
	var my_tex = emblems.get(my_cid, null)
	if my_tex != null:
		var tr := TextureRect.new()
		tr.texture = my_tex
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.custom_minimum_size = Vector2(48, 36)
		hrow.add_child(tr)
	var hl: Label = main.mk_label("Ур. %d · %d из %d · опыт +%d%% · очки %d" % [int(clan.get("lvl", 1)), mems.size(), int(clan.get("cap", 20)), int(clan.get("bonus", 0)), int(clan.get("pts", 0))], 16, C_GOLD)
	hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hrow.add_child(hl)
	_help_btn(hrow, "О клане", "Уровень клана растёт с числом игроков: каждые 5 членов дают новый уровень (до 4-го). Чем выше уровень, тем больше бонус к опыту и выше потолок клановых умений.\n\nОчки клана приносят убийства монстров всеми членами клана. На очки предводитель учит клановые умения, их бонусы получают все члены клана.")
	_tabbar(vb, ["Состав", "Умения", "Управление"], clan_tab, func(i): clan_tab = i; show_clan())
	if clan_tab == 0:
		var list := _list_box(vb, 330 if main.portrait else 190)
		for m in mems:
			var nm := str(m.name)
			var sub := "ур. %d · %s" % [int(m.lvl), "в игре" if int(m.on) == 1 else "не в сети"]
			var title := nm + ("  (предводитель)" if int(m.lead) == 1 else "")
			if lead and int(m.lead) == 0:
				_row(list, title, sub, "Исключить", func(): _clan_send(5, nm), C_TEXT)
			else:
				_row(list, title, sub, "", func(): pass, C_GOLD if int(m.lead) == 1 else C_TEXT)
	elif clan_tab == 1:
		var cp = clan.get("cpass", null)
		if typeof(cp) == TYPE_DICTIONARY:
			_next_icon = _itex("cp_2" if str(cp.name).begins_with("Ярость") else "cp_1")
			_row(vb, "Замок: " + str(cp.name), str(cp.desc), "", func(): pass, Color("8fe0a0"))
		var list2 := _list_box(vb, 330 if main.portrait else 190)
		for k in clan.get("skills", []):
			var sid := int(k.id)
			var lv := int(k.lv)
			var mx := int(k.max)
			var sub2 := "ур. %d из %d · %s" % [lv, mx, str(k.desc)]
			_next_icon = _itex("cs_%d" % sid)
			if lead and int(k.cost) > 0:
				_row(list2, str(k.name), sub2, "Выучить: %d" % int(k.cost), func(): _clan_send(9, str(sid)), C_TEXT)
			else:
				_row(list2, str(k.name), sub2, "", func(): pass, C_TEXT)
		if not lead:
			vb.add_child(main.mk_label("Учит умения предводитель клана.", 14, C_DIM, true))
	else:
		var ck = clan.get("castle", null)
		if typeof(ck) == TYPE_DICTIONARY:
			vb.add_child(main.mk_label("Замок «%s». Налог в казне: %d адены." % [str(ck.name), int(ck.tax)], 15, C_TEXT, true))
			if lead and int(ck.tax) > 0:
				var cid := int(ck.id)
				vb.add_child(main.mk_btn("Забрать налог замка", func():
					var cw := NetS.W()
					cw.put_u8(1)
					cw.put_32(cid)
					net.send_frame(0x2A, cw.data_array), 0, 46))
		if lead:
			var ie := _name_input(vb, "Имя игрока для приглашения")
			vb.add_child(main.mk_btn("Пригласить в клан", func():
				if ie.text.strip_edges() != "":
					_clan_send(1, ie.text.strip_edges())
					ie.text = "", 0, 46))
		var ce := _name_input(vb, "Сообщение клану")
		vb.add_child(main.mk_btn("Написать клану", func():
			if ce.text.strip_edges() != "":
				_clan_send(6, ce.text.strip_edges())
				ce.text = "", 0, 46))
		if lead:
			vb.add_child(main.mk_btn("Значок клана", show_emblem_editor, 0, 46))
			vb.add_child(main.mk_btn("Распустить клан", func(): _clan_send(8); _close_modal(), 0, 46))
		vb.add_child(main.mk_btn("Выйти из клана", func(): _clan_send(4); _close_modal(), 0, 46))
	vb.add_child(main.mk_btn("Закрыть", _close_modal, 0, 48))

func _trade_send(act: int, body: String = "") -> void:
	var w := NetS.W()
	w.put_u8(act)
	NetS.put_str(w, body)
	net.send_frame(0x28, w.data_array)

func _trade_invite(from: String) -> void:
	var vb: VBoxContainer = main.modal("Предложение обмена")
	vb.add_child(main.mk_label("%s предлагает обменяться вещами." % from, 18, C_TEXT, true))
	vb.add_child(main.mk_btn("Принять", func(): _trade_send(1); _close_modal(), 0, 56))
	vb.add_child(main.mk_btn("Отказаться", func(): _trade_send(2); _close_modal(), 0, 52))

func _item_name(t: int, plus: int = 0) -> String:
	return str(defs.get(str(t), {}).get("name", "Предмет")) + (" +%d" % plus if plus > 0 else "")

func _trade_offer(items: Array, adena: int) -> void:
	_trade_send(3, JSON.stringify({"items": items, "adena": adena}))

func show_trade() -> void:
	if int(trade.get("open", 0)) != 1:
		open_kind = "trade"
		var vb0: VBoxContainer = main.modal("Обмен")
		vb0.add_child(main.mk_label("Подойдите к игроку и введите его имя. Обмен происходит, когда подтвердят оба.", 16, C_DIM, true))
		var le0 := LineEdit.new()
		le0.placeholder_text = "Имя игрока"
		le0.custom_minimum_size = Vector2(0, 52)
		le0.add_theme_font_size_override("font_size", 20)
		vb0.add_child(le0)
		vb0.add_child(main.mk_btn("Предложить обмен", func():
			if le0.text.strip_edges() != "":
				_trade_send(0, le0.text.strip_edges())
				_close_modal(), 0, 52))
		vb0.add_child(main.mk_btn("Закрыть", _close_modal, 0, 52))
		return
	open_kind = "trade"
	var vb: VBoxContainer = main.modal("Обмен с " + str(trade.get("with", "")))
	var mine: Dictionary = trade.get("mine", {"items": [], "adena": 0})
	var theirs: Dictionary = trade.get("theirs", {"items": [], "adena": 0})
	var list := _list_box(vb, 360 if main.portrait else 300)
	list.add_child(main.mk_label("Вы отдаёте (нажмите, чтобы убрать):", 16, C_GOLD, false))
	var cur_items: Array = mine.get("items", [])
	for i in range(cur_items.size()):
		var l: Dictionary = cur_items[i]
		var idx := i
		_next_icon = item_icon(int(l.t))
		_row(list, "%s ×%d" % [_item_name(int(l.t), int(l.get("p", 0))), int(l.n)], "", "Убрать", func():
			var arr: Array = []
			for j in range(cur_items.size()):
				if j != idx:
					arr.append({"u": int(cur_items[j].u), "n": int(cur_items[j].n)})
			_trade_offer(arr, int(mine.get("adena", 0))))
	list.add_child(main.mk_label("Адена: %d" % int(mine.get("adena", 0)), 16, C_TEXT, false))
	list.add_child(main.mk_label("Вы получаете:", 16, C_GOLD, false))
	for l in theirs.get("items", []):
		list.add_child(main.mk_label("%s ×%d" % [_item_name(int(l.t), int(l.get("p", 0))), int(l.n)], 16, C_TEXT, false))
	list.add_child(main.mk_label("Адена: %d" % int(theirs.get("adena", 0)), 16, C_TEXT, false))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	vb.add_child(hb)
	var ae := LineEdit.new()
	ae.placeholder_text = "Адена"
	ae.text = str(int(mine.get("adena", 0)))
	ae.custom_minimum_size = Vector2(0, 48)
	ae.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ae.add_theme_font_size_override("font_size", 18)
	hb.add_child(ae)
	hb.add_child(main.mk_btn("Задать", func():
		var arr: Array = []
		for l in cur_items:
			arr.append({"u": int(l.u), "n": int(l.n)})
		_trade_offer(arr, maxi(0, int(ae.text))), 110, 48))
	vb.add_child(main.mk_btn("Добавить предмет", func(): _trade_pick(cur_items, int(mine.get("adena", 0))), 0, 48))
	var st := "Ждём подтверждения." if int(trade.get("myOk", 0)) == 1 else ("Партнёр подтвердил, проверьте и подтвердите." if int(trade.get("theirOk", 0)) == 1 else "Проверьте предложение и подтвердите.")
	vb.add_child(main.mk_label(st, 14, C_DIM, true))
	vb.add_child(main.mk_btn("Подтвердить обмен", func(): _trade_send(4), 0, 52))
	vb.add_child(main.mk_btn("Отменить", func(): _trade_send(2); _close_modal(), 0, 48))

func _trade_pick(cur_items: Array, adena: int) -> void:
	open_kind = "tradepick"
	var vb: VBoxContainer = main.modal("Что отдать?")
	var list := _list_box(vb, 400 if main.portrait else 320)
	var taken := {}
	for l in cur_items:
		taken[int(l.u)] = true
	var any := false
	for it in inv.get("items", []):
		if int(it.e) == 1 or taken.has(int(it.u)):
			continue
		any = true
		var u := int(it.u)
		var n := int(it.n)
		_next_icon = item_icon(int(it.t))
		_row(list, "%s ×%d" % [_item_name(int(it.t), int(it.get("p", 0))), n], "", "Добавить", func():
			var arr: Array = []
			for l in cur_items:
				arr.append({"u": int(l.u), "n": int(l.n)})
			arr.append({"u": u, "n": n})
			open_kind = "trade"
			_trade_offer(arr, adena)
			show_trade())
	if not any:
		list.add_child(main.mk_label("Нечего добавить: надетые вещи не обмениваются.", 16, C_DIM, true))
	vb.add_child(main.mk_btn("Назад", func(): open_kind = "trade"; show_trade(), 0, 52))

func _refresh_party_lbl() -> void:
	if party.size() < 2:
		party_lbl.text = ""
		return
	var lines := PackedStringArray(["Группа:"])
	for m in party:
		var pct := int(100.0 * float(m.hp) / maxf(1.0, float(m.mhp)))
		lines.append("%s%s  ур.%d  %d%%" % ["(в) " if int(m.lead) == 1 else "· ", str(m.name), int(m.lvl), pct])
	party_lbl.text = "\n".join(lines)

func _party_send(act: int, name: String = "") -> void:
	var w := NetS.W()
	w.put_u8(act)
	NetS.put_str(w, name)
	net.send_frame(0x26, w.data_array)

func _in_war(e: Dictionary) -> bool:
	if int(info.get("level", 1)) < 15 or not ents.has(me_id):
		return false
	var me: Dictionary = ents[me_id]
	var w: Vector3 = WD.WAR
	return Vector2(me.x, me.y).distance_to(Vector2(w.x, w.y)) <= w.z and Vector2(e.x, e.y).distance_to(Vector2(w.x, w.y)) <= w.z and int(e.level) >= 15

func _duel_ask() -> void:
	if target_id == 0 or not ents.has(target_id):
		return
	var w := NetS.W()
	w.put_u8(2)
	w.put_32(target_id)
	net.send_frame(0x2E, w.data_array)

func _duel_send(a: int) -> void:
	var w := NetS.W()
	w.put_u8(a)
	net.send_frame(0x2E, w.data_array)

func _duel_packet(d: Dictionary) -> void:
	var st := str(d.get("st", ""))
	if st == "req":
		var vb: VBoxContainer = main.modal("Вызов на дуэль")
		vb.add_child(main.mk_label("%s вызывает вас на дуэль. Бой до первого поражения: здоровье не упадёт ниже 1, чести и штрафов нет." % str(d.name), 18, C_TEXT, true))
		vb.add_child(main.mk_btn("Принять", func(): _duel_send(3); _close_modal(), 0, 56))
		vb.add_child(main.mk_btn("Отказаться", func(): _duel_send(4); _close_modal(), 0, 52))
	elif st == "start":
		duel_id = int(d.id)
		duel_name = str(d.name)
		duel_start = Time.get_ticks_msec() / 1000.0 + float(d.get("wait", 3000)) / 1000.0
		target_id = duel_id
		_refresh_target()
		_close_modal()
	elif st == "end":
		duel_id = 0
		duel_name = ""
		_refresh_target()

func _draw_war_zone(font: Font) -> void:
	var w: Vector3 = WD.WAR
	var c := Vector2(w.x, w.y)
	var cam_c := cam.get_screen_center_position() if cam != null else c
	if cam_c.distance_to(c) > w.z + 900.0:
		return
	var t := Time.get_ticks_msec() / 1000.0
	draw_circle(c, w.z, Color(0.75, 0.1, 0.08, 0.07))
	var pulse := 0.5 + 0.5 * sin(t * 2.0)
	for k in 3:
		draw_arc(c, w.z - k * 14.0, 0, TAU, 160, Color(0.9, 0.2, 0.15, (0.55 - k * 0.15) * (0.6 + 0.4 * pulse)), 5.0 - k)
	for i in 24:
		var a := TAU * i / 24.0 + t * 0.05
		var p := c + Vector2(cos(a), sin(a)) * (w.z - 40.0)
		draw_colored_polygon(PackedVector2Array([p + Vector2(0, -34), p + Vector2(10, 0), p + Vector2(-10, 0)]), Color(0.85, 0.15, 0.1, 0.5 + 0.2 * pulse))
	var tx := WD.WAR_NAME
	draw_string_outline(font, c + Vector2(-200, -w.z + 70), tx, HORIZONTAL_ALIGNMENT_CENTER, 400, 44, 6, Color(0, 0, 0, 0.9))
	draw_string(font, c + Vector2(-200, -w.z + 70), tx, HORIZONTAL_ALIGNMENT_CENTER, 400, 44, Color(1, 0.55, 0.45, 0.95))

func _party_invite(from: String) -> void:
	var vb: VBoxContainer = main.modal("Приглашение в группу")
	vb.add_child(main.mk_label("%s приглашает вас в группу. Опыт и задания будут общими." % from, 18, C_TEXT, true))
	vb.add_child(main.mk_btn("Принять", func(): _party_send(1); _close_modal(), 0, 56))
	vb.add_child(main.mk_btn("Отказаться", func(): _party_send(2); _close_modal(), 0, 52))

func show_party() -> void:
	open_kind = "party"
	var vb: VBoxContainer = main.modal("Группа")
	if party.size() < 2:
		vb.add_child(main.mk_label("Вы не в группе. Введите имя игрока, чтобы пригласить его (до 5 человек). Опыт делится между всеми, кто рядом, плюс бонус за каждого.", 16, C_DIM, true))
	else:
		for m in party:
			vb.add_child(main.mk_label("%s%s — ур. %d" % ["(в) " if int(m.lead) == 1 else "· ", str(m.name), int(m.lvl)], 18, C_TEXT, false))
	var le := LineEdit.new()
	le.placeholder_text = "Имя игрока"
	le.custom_minimum_size = Vector2(0, 52)
	le.add_theme_font_size_override("font_size", 20)
	vb.add_child(le)
	vb.add_child(main.mk_btn("Пригласить", func():
		if le.text.strip_edges() != "":
			_party_send(0, le.text.strip_edges())
			_close_modal(), 0, 52))
	if party.size() >= 2:
		vb.add_child(main.mk_btn("Покинуть группу", func(): _party_send(3); _close_modal(), 0, 52))
	vb.add_child(main.mk_btn("Закрыть", _close_modal, 0, 52))

func _refresh_quest_lbl() -> void:
	var txt := ""
	for q in quests:
		if int(q.s) == 1:
			txt = "%s: выполнено, вернитесь к старосте" % str(q.name)
		else:
			txt = "%s: %d/%d" % [str(q.name), int(q.n), int(q.need)]
		break
	quest_lbl.text = txt
	_refresh_hint()

## Короткие советы новичку и стрелка над нужным жителем. Пропадают с 8 уровня.
func _refresh_hint() -> void:
	var txt := ""
	hint_tpl = -1
	if hint_lbl != null and int(info.get("level", 1)) < 8:
		if quests.is_empty():
			txt = "Совет: подойдите к старосте или старейшине (над ним стрелка), нажмите на него и возьмите задание."
			hint_tpl = -2
		else:
			var q: Dictionary = quests[0]
			if int(q.s) == 1:
				txt = "Совет: задание выполнено. Вернитесь к тому, кто его дал, нажмите на него и получите награду."
				hint_tpl = int(q.get("giver", -2))
			elif int(q.n) == 0:
				var qh := str(q.get("hint", ""))
				if qh != "":
					txt = "Совет: %s. Задание: «%s»." % [qh, str(q.name)]
				else:
					txt = "Совет: выйдите за деревню, нажмите на монстра, затем на «Атаку». Зелья рядом с ней, умения слева."
	if hint_lbl != null:
		hint_lbl.text = txt

func _rebuild_skills() -> void:
	for c in skill_row.get_children():
		c.queue_free()
	skill_btns = {}
	var known := _known_active()
	var order: Array = []
	for sl in _bar_load(known):
		if int(sl) > 0 and known.has(int(sl)):
			order.append(known[int(sl)])
	for s in order:
		var sid := int(s.id)
		var b := Button.new()
		b.custom_minimum_size = Vector2(78, 92)
		var emp := StyleBoxEmpty.new()
		for st in ["normal", "hover", "focus", "disabled"]:
			b.add_theme_stylebox_override(st, emp)
		var pst := StyleBoxFlat.new()
		pst.bg_color = Color(1, 1, 1, 0.14)
		pst.set_corner_radius_all(30)
		pst.content_margin_left = 0
		b.add_theme_stylebox_override("pressed", pst)
		var disc := ColorRect.new()
		disc.color = Color(0.166, 0.129, 0.100)
		disc.position = Vector2(16, 8)
		disc.size = Vector2(46, 46)
		disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(disc)
		var sic := skill_icon(sid)
		if sic != null:
			var ic := TextureRect.new()
			ic.texture = sic
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ic.position = Vector2(17, 9)
			ic.size = Vector2(44, 44)
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_child(ic)
		var rg := TextureRect.new()
		rg.texture = _htex("skill_ring")
		rg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rg.stretch_mode = TextureRect.STRETCH_SCALE
		rg.position = Vector2(8, 0)
		rg.size = Vector2(62, 62)
		rg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(rg)
		var cap := _hud_text(Vector2(0, 62), Vector2(78, 30), 10, HORIZONTAL_ALIGNMENT_CENTER)
		cap.autowrap_mode = TextServer.AUTOWRAP_OFF
		cap.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		cap.clip_text = true
		cap.add_theme_constant_override("outline_size", 3)
		b.add_child(cap)
		b.set_meta("cap", cap)
		b.pressed.connect(func(): net.send_i32(0x15, sid))
		skill_row.add_child(b)
		skill_btns[sid] = b

func _tick_skills() -> void:
	var now := Time.get_ticks_msec()
	for s in skills:
		var sid := int(s.id)
		if not skill_btns.has(sid) or not is_instance_valid(skill_btns[sid]):
			continue
		var rem: int = int(cds.get(sid, 0)) - now
		var b: Button = skill_btns[sid]
		var cap: Label = b.get_meta("cap") if b.has_meta("cap") else null
		if rem > 0:
			if cap != null:
				cap.text = "%.0f с" % ceil(rem / 1000.0)
			b.modulate = Color(0.630, 0.583, 0.528)
		else:
			if cap != null:
				cap.text = "%s\n%d мп" % [str(s.name), int(s.mp)]
			b.modulate = Color.WHITE
