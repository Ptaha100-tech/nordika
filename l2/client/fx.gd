extends Node2D
## Слой частиц: свечение, искры, кольца, дым. Рисуется поверх мира со сложением света.
## Текстуры рождаются в коде, отдельных картинок не нужно.

var glow: Texture2D
var spark: Texture2D
var ring: Texture2D
var smoke: Texture2D
var parts: Array = []
const MAX_PARTS := 420

func _ready() -> void:
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = mat
	z_index = 60
	glow = _make(64, 0)
	spark = _make(64, 1)
	ring = _make(64, 2)
	smoke = _make(64, 3)

func _make(n: int, kind: int) -> Texture2D:
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var c := (n - 1) * 0.5
	for y in range(n):
		for x in range(n):
			var dx := (float(x) - c) / c
			var dy := (float(y) - c) / c
			var d := sqrt(dx * dx + dy * dy)
			var a := 0.0
			match kind:
				0:
					a = pow(clampf(1.0 - d, 0.0, 1.0), 2.2)
				1:
					var cross := exp(-absf(dx) * 14.0) * clampf(1.0 - absf(dy), 0.0, 1.0) + exp(-absf(dy) * 14.0) * clampf(1.0 - absf(dx), 0.0, 1.0)
					a = clampf(cross + pow(clampf(1.0 - d * 1.6, 0.0, 1.0), 2.0), 0.0, 1.0)
				2:
					a = exp(-pow((d - 0.82) * 9.0, 2.0)) * clampf(1.0 - maxf(0.0, d - 0.95) * 20.0, 0.0, 1.0)
				3:
					a = pow(clampf(1.0 - d, 0.0, 1.0), 1.1) * (0.75 + 0.25 * sin(dx * 9.0 + dy * 7.0))
			img.set_pixel(x, y, Color(1, 1, 1, clampf(a, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)

var sheets: Dictionary = {}

## лист с кадрами готового эффекта (4 кадра в ряд, фон чёрный: со сложением света он невидим)
func _sheet_tex(nm: String) -> Texture2D:
	if sheets.has(nm):
		return sheets[nm]
	var t: Texture2D = null
	var path := "res://art/fx/fx_%s.png" % nm
	if ResourceLoader.exists(path):
		t = load(path)
	sheets[nm] = t
	return t

## нарисованный эффект: имя листа, ширина кадра, сколько длится, сдвиг по высоте
func sheet(pos: Vector2, nm: String, width: float, life := 0.5, oy := 0.0, col := Color.WHITE, delay := 0.0) -> void:
	if _sheet_tex(nm) == null:
		return
	add({"pos": pos, "vel": Vector2.ZERO, "life": life, "s0": width, "s1": width, "col": col, "tex": "glow", "rot": 0.0, "sheet": nm, "oy": oy, "delay": delay})

## какой нарисованный эффект у умения (по номеру умения)
func skill_sheet(sid: int) -> String:
	if sid in [13, 9, 20, 27, 34]:
		return "fire"
	if sid in [12, 16, 18]:
		return "ice"
	if sid in [15, 17, 28]:
		return "bolt"
	if sid in [31, 23, 35, 14, 29, 36, 30, 41, 40]:
		return "holy"
	if sid in [19, 26]:
		return "curse"
	if sid == 11:
		return "wind"
	if sid in [2, 24, 33, 21, 32]:
		return "aura"
	if sid in [1, 3, 5, 6, 8, 22, 25, 4, 7]:
		return "slash"
	return ""

## общий способ добавить частицу
func add(p: Dictionary) -> void:
	if parts.size() >= MAX_PARTS:
		return
	p["t"] = float(p.get("delay", 0.0)) * -1.0
	parts.append(p)

func _process(delta: float) -> void:
	var i := parts.size() - 1
	while i >= 0:
		var p: Dictionary = parts[i]
		p.t += delta
		if p.t > 0.0:
			p.pos += p.vel * delta
			p.vel = p.vel * maxf(0.0, 1.0 - float(p.get("drag", 0.0)) * delta) + Vector2(0, float(p.get("grav", 0.0))) * delta
			if p.has("rot_v"):
				p.rot += p.rot_v * delta
		if p.t >= p.life:
			parts.remove_at(i)
		i -= 1
	if parts.size() > 0 or true:
		queue_redraw()

func _draw() -> void:
	for p in parts:
		if p.t < 0.0:
			continue
		var u: float = clampf(p.t / p.life, 0.0, 1.0)
		var tex: Texture2D = glow
		match str(p.get("tex", "glow")):
			"spark": tex = spark
			"ring": tex = ring
			"smoke": tex = smoke
		var s0: float = p.s0
		var s1: float = p.s1
		var sz := lerpf(s0, s1, u if str(p.get("ease", "lin")) == "lin" else 1.0 - (1.0 - u) * (1.0 - u))
		var col: Color = p.col
		var fade := (1.0 - u)
		if p.has("sheet"):
			var st := _sheet_tex(str(p.sheet))
			if st != null:
				var fi := clampi(int(u * 4.0), 0, 3)
				var w: float = p.s0
				var hh := w * 0.5
				col.a *= minf(1.0, (1.0 - u) * 3.0) * minf(1.0, u * 12.0 + 0.3)
				draw_set_transform(p.pos, float(p.get("rot", 0.0)), Vector2.ONE)
				draw_texture_rect_region(st, Rect2(Vector2(-w, -hh) * 0.5 + Vector2(0, float(p.get("oy", 0.0))), Vector2(w, hh)), Rect2(float(fi) * 256.0, 0.0, 256.0, 128.0), col)
			continue
		if p.has("pop"):
			fade = minf(1.0, u / 0.15) * (1.0 - u)
		col.a *= fade
		draw_set_transform(p.pos, float(p.get("rot", 0.0)), Vector2.ONE)
		draw_texture_rect(tex, Rect2(Vector2(-sz, -sz) * 0.5, Vector2(sz, sz)), false, col)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

# ------------------------------------------------------------ готовые эффекты
func _p(pos: Vector2, vel: Vector2, life: float, s0: float, s1: float, col: Color, tex := "glow", extra := {}) -> void:
	var d := {"pos": pos, "vel": vel, "life": life, "s0": s0, "s1": s1, "col": col, "tex": tex, "rot": 0.0}
	d.merge(extra, true)
	add(d)

func hit(pos: Vector2, col: Color, crit: bool, dir := Vector2.RIGHT) -> void:
	_p(pos, Vector2.ZERO, 0.16, 46.0 if not crit else 90.0, 10.0, Color(col.r, col.g, col.b, 0.9), "glow")
	_p(pos, Vector2.ZERO, 0.22, 20.0, 70.0 if not crit else 130.0, Color(col.r, col.g, col.b, 0.8), "ring")
	var n := 7 if not crit else 16
	for k in range(n):
		var ang := dir.angle() + randf_range(-1.1, 1.1) + (PI if randf() < 0.35 else 0.0)
		var sp := randf_range(90.0, 260.0) * (1.5 if crit else 1.0)
		_p(pos, Vector2(cos(ang), sin(ang)) * sp, randf_range(0.2, 0.42), randf_range(10.0, 18.0), 2.0, col.lightened(0.3), "spark", {"drag": 3.0, "rot": randf() * TAU, "rot_v": randf_range(-6.0, 6.0)})
	if crit:
		_p(pos, Vector2.ZERO, 0.28, 30.0, 150.0, Color(1.0, 0.95, 0.7, 0.9), "spark", {"rot": 0.0, "rot_v": 3.0})

func death(pos: Vector2, big: bool, col := Color(0.9, 0.9, 1.0)) -> void:
	var n := 18 if big else 9
	for k in range(n):
		var ang := randf() * TAU
		var sp := randf_range(30.0, 120.0) * (1.6 if big else 1.0)
		_p(pos + Vector2(randf_range(-14, 14), randf_range(-10, 10)), Vector2(cos(ang) * sp * 0.5, -absf(sin(ang)) * sp - 30.0), randf_range(0.7, 1.4), randf_range(14.0, 26.0), 3.0, Color(col.r, col.g, col.b, 0.85), "glow", {"drag": 1.2, "grav": -20.0})
	for k in range(6 if big else 3):
		_p(pos + Vector2(randf_range(-10, 10), 0), Vector2(randf_range(-20, 20), randf_range(-40, -10)), 0.9, 30.0, 90.0 if big else 60.0, Color(0.25, 0.22, 0.26, 0.5), "smoke", {"ease": "out"})
	_p(pos, Vector2.ZERO, 0.4, 20.0, 160.0 if big else 90.0, Color(col.r, col.g, col.b, 0.7), "ring")

func heal(pos: Vector2) -> void:
	for k in range(7):
		_p(pos + Vector2(randf_range(-26, 26), randf_range(-6, 18)), Vector2(randf_range(-6, 6), randf_range(-70, -40)), randf_range(0.8, 1.3), randf_range(12.0, 20.0), 4.0, Color(0.45, 1.0, 0.6, 0.95), "spark", {"delay": randf() * 0.4, "pop": 1, "rot_v": 1.5})
	_p(pos + Vector2(0, 20), Vector2.ZERO, 0.6, 20.0, 110.0, Color(0.4, 1.0, 0.6, 0.6), "ring")

func mana(pos: Vector2) -> void:
	for k in range(6):
		_p(pos + Vector2(randf_range(-24, 24), randf_range(0, 20)), Vector2(0, randf_range(-60, -35)), randf_range(0.8, 1.2), randf_range(10.0, 16.0), 3.0, Color(0.45, 0.65, 1.0, 0.95), "spark", {"delay": randf() * 0.4, "pop": 1})

func buff(pos: Vector2, col := Color(1.0, 0.85, 0.4)) -> void:
	_p(pos + Vector2(0, 22), Vector2.ZERO, 0.8, 30.0, 150.0, Color(col.r, col.g, col.b, 0.75), "ring")
	_p(pos + Vector2(0, 22), Vector2.ZERO, 0.8, 20.0, 110.0, Color(col.r, col.g, col.b, 0.55), "ring", {"delay": 0.15})
	for k in range(10):
		var a := TAU * float(k) / 10.0
		_p(pos + Vector2(cos(a) * 36.0, 18.0 + sin(a) * 12.0), Vector2(0, randf_range(-90, -50)), randf_range(0.7, 1.1), 14.0, 3.0, col.lightened(0.25), "spark", {"delay": randf() * 0.25, "pop": 1})

func cast(pos: Vector2, col: Color) -> void:
	_p(pos + Vector2(0, 24), Vector2.ZERO, 0.45, 30.0, 190.0, Color(col.r, col.g, col.b, 0.8), "ring")
	_p(pos + Vector2(0, 24), Vector2.ZERO, 0.45, 60.0, 80.0, Color(col.r, col.g, col.b, 0.35), "glow")
	for k in range(6):
		_p(pos + Vector2(randf_range(-30, 30), randf_range(10, 30)), Vector2(0, randf_range(-100, -50)), 0.6, 12.0, 2.0, col.lightened(0.3), "spark", {"pop": 1, "rot_v": 3.0})

func levelup(pos: Vector2) -> void:
	var gold := Color(1.0, 0.85, 0.4)
	_p(pos + Vector2(0, -20), Vector2.ZERO, 1.1, 60.0, 90.0, Color(1.0, 0.9, 0.5, 0.7), "glow")
	for k in range(3):
		_p(pos + Vector2(0, 26), Vector2.ZERO, 0.9, 30.0, 260.0, Color(gold.r, gold.g, gold.b, 0.85), "ring", {"delay": float(k) * 0.18})
	for k in range(26):
		var a := randf() * TAU
		var r := randf_range(10.0, 50.0)
		_p(pos + Vector2(cos(a) * r, 24.0 + sin(a) * r * 0.35), Vector2(randf_range(-20, 20), randf_range(-190, -90)), randf_range(0.9, 1.5), randf_range(14.0, 24.0), 3.0, gold.lightened(randf() * 0.4), "spark", {"drag": 0.8, "delay": randf() * 0.5, "pop": 1, "rot_v": randf_range(-4.0, 4.0)})
	# столб света
	for k in range(7):
		_p(pos + Vector2(0, 20 - float(k) * 34.0), Vector2.ZERO, 0.9, 70.0, 20.0, Color(1.0, 0.9, 0.55, 0.5), "glow", {"delay": float(k) * 0.03, "pop": 1})

func teleport(pos: Vector2, col := Color(0.6, 0.8, 1.0)) -> void:
	_p(pos, Vector2.ZERO, 0.5, 40.0, 200.0, Color(col.r, col.g, col.b, 0.8), "glow")
	_p(pos + Vector2(0, 20), Vector2.ZERO, 0.6, 30.0, 220.0, Color(col.r, col.g, col.b, 0.8), "ring")
	for k in range(16):
		var a := randf() * TAU
		_p(pos + Vector2(0, 10), Vector2(cos(a), sin(a)) * randf_range(60.0, 200.0), randf_range(0.4, 0.8), 14.0, 2.0, col.lightened(0.4), "spark", {"drag": 2.0, "rot_v": 4.0})

func boss_aura(pos: Vector2, col: Color) -> void:
	_p(pos + Vector2(randf_range(-34, 34), randf_range(10, 40)), Vector2(randf_range(-8, 8), randf_range(-70, -35)), randf_range(0.9, 1.5), randf_range(10.0, 18.0), 2.0, col, "glow", {"pop": 1})

func trail(pos: Vector2, col: Color) -> void:
	_p(pos, Vector2(randf_range(-10, 10), randf_range(-10, 10)), 0.3, 18.0, 4.0, Color(col.r, col.g, col.b, 0.7), "glow")

func aoe(pos: Vector2, rad: float, col: Color) -> void:
	_p(pos + Vector2(0, 20), Vector2.ZERO, 0.5, rad * 0.3, rad * 2.0, Color(col.r, col.g, col.b, 0.85), "ring")
	_p(pos + Vector2(0, 20), Vector2.ZERO, 0.5, rad * 0.2, rad * 1.5, Color(col.r, col.g, col.b, 0.5), "ring", {"delay": 0.08})
	for k in range(14):
		var a := TAU * float(k) / 14.0
		_p(pos + Vector2(cos(a), sin(a) * 0.5) * rad * 0.3, Vector2(cos(a), sin(a) * 0.5) * rad * 1.4, 0.45, 14.0, 2.0, col.lightened(0.3), "spark", {"drag": 2.5, "rot_v": 5.0})
