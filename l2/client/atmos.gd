extends Node
## Атмосфера мира: смена дня и ночи, цвет зон, свет от огней, частицы, виньетка.
## Всё построено дёшево, чтобы не тормозить на телефоне: один цветовой слой умножением,
## мягкие светящиеся пятна и несколько десятков частиц.

const CYCLE := 1800.0          # полный круг дня и ночи, секунд (30 минут)
const DAY_KEYS := [            # положение в круге, цвет освещения
	[0.00, Color(0.82, 0.82, 0.96)],   # перед рассветом
	[0.08, Color(1.00, 0.90, 0.82)],   # утро
	[0.22, Color(1.00, 1.00, 1.00)],   # день
	[0.52, Color(1.00, 0.99, 0.95)],   # день
	[0.62, Color(1.00, 0.78, 0.60)],   # закат
	[0.71, Color(0.52, 0.56, 0.84)],   # сумерки
	[0.80, Color(0.40, 0.46, 0.78)],   # ночь
	[0.94, Color(0.42, 0.48, 0.80)],   # ночь
	[1.00, Color(0.82, 0.82, 0.96)],
]
const ZONE_TINT := [Color(1.0, 1.0, 1.0), Color(0.93, 0.95, 1.0), Color(0.86, 0.93, 1.0), Color(1.0, 0.80, 0.72)]
const GRADE_SHADER := """
shader_type canvas_item;
render_mode blend_mul, unshaded;
uniform vec3 tint = vec3(1.0);
uniform float vig = 0.4;
void fragment() {
	vec2 d = (UV - vec2(0.5)) * vec2(1.0, 0.85);
	float v = smoothstep(0.28, 0.80, length(d));
	COLOR = vec4(tint * (1.0 - v * vig), 1.0);
}
"""

var world
var grade_layer: CanvasLayer
var grade_mat: ShaderMaterial
var top_layer: CanvasLayer
var glow: Node2D
var labels: Node2D
var glow_tex: Texture2D
var shadow_tex: Texture2D
var t := 0.0
var night := 0.0
var tint := Color.WHITE
var enabled := true
var daynight := true
var qcheck := 0.0
var ptype := -1
var parts: Array = []
var sparks: Array = []
var rng := RandomNumberGenerator.new()

func setup(w: Node2D) -> void:
	world = w
	rng.randomize()
	glow_tex = _radial([0.0, 0.28, 0.62, 1.0], [1.0, 0.55, 0.16, 0.0])
	shadow_tex = _radial([0.0, 0.5, 1.0], [0.55, 0.32, 0.0])
	grade_layer = CanvasLayer.new()
	grade_layer.layer = 1
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = GRADE_SHADER
	grade_mat = ShaderMaterial.new()
	grade_mat.shader = sh
	rect.material = grade_mat
	grade_layer.add_child(rect)
	w.add_child(grade_layer)
	top_layer = CanvasLayer.new()
	top_layer.layer = 2
	top_layer.follow_viewport_enabled = true
	glow = Node2D.new()
	var cm := CanvasItemMaterial.new()
	cm.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	glow.material = cm
	glow.draw.connect(_draw_glow)
	labels = Node2D.new()
	labels.draw.connect(func(): world._draw_labels(labels))
	top_layer.add_child(glow)
	top_layer.add_child(labels)
	w.add_child(top_layer)
	w.visibility_changed.connect(_sync_visible)
	_sync_visible()

func _radial(offs: Array, alphas: Array) -> Texture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(offs)
	var cols := PackedColorArray()
	for a in alphas:
		cols.append(Color(1, 1, 1, float(a)))
	g.colors = cols
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 128
	gt.height = 128
	return gt

func _sync_visible() -> void:
	var v: bool = world.visible and world.is_inside_tree()
	grade_layer.visible = v and enabled
	top_layer.visible = v

func _day_tint(ph: float) -> Color:
	for i in range(DAY_KEYS.size() - 1):
		var a: Array = DAY_KEYS[i]
		var b: Array = DAY_KEYS[i + 1]
		if ph >= float(a[0]) and ph <= float(b[0]):
			var k: float = (ph - float(a[0])) / maxf(0.0001, float(b[0]) - float(a[0]))
			k = k * k * (3.0 - 2.0 * k)
			return (a[1] as Color).lerp(b[1] as Color, k)
	return Color.WHITE

func _process(delta: float) -> void:
	if world == null or not world.visible:
		return
	t += delta
	qcheck -= delta
	if qcheck <= 0.0:
		qcheck = 1.0
		var q: int = world.main.cfg.get_value("gfx", "quality", 1)
		daynight = bool(world.main.cfg.get_value("gfx", "daynight", true))
		enabled = q >= 1
		_sync_visible()
	var c: Vector2 = world.cam.get_screen_center_position() if world.cam != null else Vector2.ZERO
	var zi: Vector3 = world._zone_info(c)
	var z0 := clampi(int(zi.x), 0, 3)
	var z1 := clampi(int(zi.y), 0, 3)
	var zw := Vector2(z0, clampf(0.5 * (1.0 - zi.z / 520.0), 0.0, 0.5))
	var ph := fmod(Time.get_unix_time_from_system(), CYCLE) / CYCLE
	var dt := _day_tint(ph) if daynight else Color(1, 1, 1)
	night = clampf(1.0 - (dt.r + dt.g + dt.b) / 3.0 * 1.25, 0.0, 1.0) if daynight else 0.0
	var zt: Color = (ZONE_TINT[z0] as Color).lerp(ZONE_TINT[z1] as Color, zw.y)
	tint = Color(dt.r * zt.r, dt.g * zt.g, dt.b * zt.b)
	grade_mat.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	grade_mat.set_shader_parameter("vig", 0.42 if daynight else 0.3)
	labels.queue_redraw()
	if not enabled:
		return
	var zone := z0
	if zone != ptype:
		ptype = zone
		_reset_particles(c)
	_update_particles(delta, c)
	glow.queue_redraw()

func light_k() -> float:
	## сила свечения огней: днём слабая, ночью полная
	return 0.28 + 0.72 * night

func _reset_particles(c: Vector2) -> void:
	parts.clear()
	var n: int = [16, 24, 70, 46][clampi(ptype, 0, 3)]
	for i in range(n):
		parts.append(_new_part(c, true))

func _new_part(c: Vector2, anywhere: bool) -> Dictionary:
	var half := 640.0
	var p := c + Vector2(rng.randf_range(-half, half), rng.randf_range(-half, half))
	if not anywhere:
		match ptype:
			2:
				p = Vector2(c.x + rng.randf_range(-half, half), c.y - half)
			3:
				p = Vector2(c.x + rng.randf_range(-half, half), c.y + half)
			_:
				p = c + Vector2(rng.randf_range(-half, half), rng.randf_range(-half, half)).normalized() * half
	var v := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(6.0, 16.0)
	match ptype:
		2:
			v = Vector2(rng.randf_range(-10, 10), rng.randf_range(34, 70))
		3:
			v = Vector2(rng.randf_range(-8, 8), -rng.randf_range(22, 52))
	return {"p": p, "v": v, "ph": rng.randf() * TAU, "sz": rng.randf_range(0.7, 1.3)}

func _update_particles(delta: float, c: Vector2) -> void:
	var half := 660.0
	for pt in parts:
		var v: Vector2 = pt.v
		match ptype:
			0:
				v = v.rotated(sin(t * 0.7 + float(pt.ph)) * delta * 2.2)
				pt.v = v
			2:
				v.x = sin(t * 0.9 + float(pt.ph)) * 16.0
			3:
				v.x = sin(t * 1.3 + float(pt.ph)) * 12.0
		pt.p += v * delta
		var p: Vector2 = pt.p
		if absf(p.x - c.x) > half or absf(p.y - c.y) > half:
			var np := _new_part(c, false)
			pt.p = np.p
			pt.v = np.v
			pt.ph = np.ph
	# искры от огней
	var i := sparks.size() - 1
	while i >= 0:
		var s: Dictionary = sparks[i]
		s.age += delta
		s.p += s.v * delta
		s.v.x += sin(t * 5.0 + float(s.ph)) * 20.0 * delta
		if s.age >= s.life:
			sparks.remove_at(i)
		i -= 1
	if sparks.size() < 70:
		for src in _fire_sources(c):
			if rng.randf() < 0.22:
				sparks.append({"p": Vector2(src.x, src.y) + Vector2(rng.randf_range(-6, 6), rng.randf_range(-4, 4)), "v": Vector2(rng.randf_range(-12, 12), -rng.randf_range(40, 90)), "age": 0.0, "life": rng.randf_range(0.7, 1.5), "ph": rng.randf() * TAU})

## точки огней рядом с камерой: пламя костров, фонари и факелы города — ровно там, где они нарисованы (z = 1 у костров, у них свечение крупнее)
func _fire_sources(c: Vector2) -> Array:
	var out: Array = []
	for tw in world.TOWNS:
		var tp: Vector2 = tw.p
		if absf(tp.x - c.x) > 900.0 or absf(tp.y - c.y) > 700.0:
			continue
		for fp in tw.fires:
			out.append(Vector3(fp.x, fp.y - 30.0, 1.0))
		var flame_torch: bool = int(tw.style) >= 2
		for q in tw.torches:
			if absf(q.x - c.x) > 800.0 or absf(q.y - c.y) > 560.0:
				continue
			out.append(Vector3(q.x + (0.0 if flame_torch else -6.0), q.y - (47.0 if flame_torch else 38.0), 0.0))
	for cs in world.siege:
		var cp := Vector2(float(cs.x), float(cs.y))
		if absf(cp.x - c.x) > 900.0 or absf(cp.y - c.y) > 700.0:
			continue
		out.append(Vector3(cp.x - 70.0, cp.y + 70.0, 1.0))
		out.append(Vector3(cp.x + 70.0, cp.y + 70.0, 1.0))
	return out

func _draw_glow() -> void:
	if not enabled:
		return
	var c: Vector2 = world.cam.get_screen_center_position()
	var k := light_k()
	var ft := fmod(t, 1000.0)
	# огни: большое тёплое свечение с мерцанием
	var idx := 0
	for src in _fire_sources(c):
		var p := Vector2(src.x, src.y)
		var fl := 0.86 + 0.14 * sin(ft * 11.0 + float(idx) * 1.7) * sin(ft * 6.3 + float(idx))
		var big: bool = src.z > 0.5
		var r := (190.0 if big else 96.0) * (0.96 + 0.06 * sin(ft * 8.0 + float(idx)))
		glow.draw_texture_rect(glow_tex, Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(1.0, 0.56, 0.2, 0.5 * k * fl))
		var r2 := r * 0.35
		glow.draw_texture_rect(glow_tex, Rect2(p - Vector2(r2, r2), Vector2(r2, r2) * 2.0), false, Color(1.0, 0.85, 0.5, 0.5 * fl))
		idx += 1
	# фонтан и окна домов
	for tw in world.TOWNS:
		var tp: Vector2 = tw.p
		if absf(tp.x - c.x) > 900.0 or absf(tp.y - c.y) > 700.0:
			continue
		glow.draw_texture_rect(glow_tex, Rect2(tp + Vector2(-110, -135), Vector2(220, 220)), false, Color(0.45, 0.8, 1.0, 0.16 + 0.12 * night))
		if night > 0.08:
			var kk := 0
			for ring in [tw.inner, tw.outer]:
				for hh in ring:
					var hp := Vector2(hh.x, hh.y)
					if absf(hp.x - c.x) > 760.0 or absf(hp.y - c.y) > 520.0:
						continue
					for wx in [-20.0, 20.0]:
						var wp: Vector2 = hp + Vector2(wx, -46.0)
						var wf := 0.8 + 0.2 * sin(ft * 3.1 + float(kk) * 2.3 + wx)
						glow.draw_texture_rect(glow_tex, Rect2(wp - Vector2(24, 24), Vector2(48, 48)), false, Color(1.0, 0.78, 0.4, 0.7 * night * wf))
					kk += 1
	# светлячки, пыль, снег, угли
	for pt in parts:
		var p2: Vector2 = pt.p
		var ph: float = pt.ph
		var sz: float = pt.sz
		match ptype:
			0:
				var a := maxf(0.0, sin(ft * 2.0 + ph)) * (0.12 + 0.88 * night)
				if a > 0.02:
					glow.draw_texture_rect(glow_tex, Rect2(p2 - Vector2(9, 9) * sz, Vector2(18, 18) * sz), false, Color(0.8, 1.0, 0.4, a))
			1:
				glow.draw_texture_rect(glow_tex, Rect2(p2 - Vector2(5, 5) * sz, Vector2(10, 10) * sz), false, Color(0.9, 0.88, 0.8, 0.16))
			2:
				glow.draw_texture_rect(glow_tex, Rect2(p2 - Vector2(3.5, 3.5) * sz, Vector2(7, 7) * sz), false, Color(1, 1, 1, 0.75))
			3:
				var a3 := 0.55 + 0.45 * sin(ft * 5.0 + ph)
				glow.draw_texture_rect(glow_tex, Rect2(p2 - Vector2(5, 5) * sz, Vector2(10, 10) * sz), false, Color(1.0, 0.5, 0.18, a3))
	for s in sparks:
		var u: float = float(s.age) / float(s.life)
		var sp: Vector2 = s.p
		var sr := 6.0 * (1.0 - u * 0.6)
		glow.draw_texture_rect(glow_tex, Rect2(sp - Vector2(sr, sr), Vector2(sr, sr) * 2.0), false, Color(1.0, 0.7, 0.3, 1.0 - u))
