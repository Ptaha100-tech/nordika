extends Node
## Звук: короткие эффекты и музыка по зонам. Все звуки синтезированы в tools/audio.

const NAMES := ["swing", "hit", "crit", "miss", "hurt", "magic", "whirl", "skill", "step_soft", "step_hard", "step_snow",
	"click", "levelup", "potion", "mob_die", "me_die", "coin", "enchant_ok", "enchant_fail", "quest"]
const TRACKS := ["zone0", "zone1", "zone2", "zone3"]

var streams := {}
var pool: Array[AudioStreamPlayer] = []
var last := {}
var mus: Array[AudioStreamPlayer] = []
var mus_i := 0
var cur := ""
var tw: Tween
var mus_lin := 0.6

func setup(cfg: ConfigFile) -> void:
	for b in ["Music", "SFX"]:
		if AudioServer.get_bus_index(b) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, b)
	for n in NAMES:
		var s = load("res://art/audio/%s.ogg" % n)
		if s != null:
			streams[n] = s
	for i in 10:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		pool.append(p)
	for i in 2:
		var m := AudioStreamPlayer.new()
		m.bus = "Music"
		m.volume_db = -60.0
		add_child(m)
		mus.append(m)
	set_volumes(float(cfg.get_value("snd", "music", 0.6)), float(cfg.get_value("snd", "sfx", 0.9)))

func set_volumes(music: float, sfx: float) -> void:
	mus_lin = music
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Music"), linear_to_db(maxf(music, 0.0001)))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("SFX"), linear_to_db(maxf(sfx, 0.0001)))

func play(name: String, db := 0.0, var_pitch := 0.06) -> void:
	if not streams.has(name):
		return
	var now := Time.get_ticks_msec()
	if now - int(last.get(name, -1000)) < 45:
		return
	last[name] = now
	var pl: AudioStreamPlayer = null
	for p in pool:
		if not p.playing:
			pl = p
			break
	if pl == null:
		pl = pool[0]
	pl.stream = streams[name]
	pl.volume_db = db
	pl.pitch_scale = 1.0 + randf_range(-var_pitch, var_pitch)
	pl.play()

func set_music(track: String) -> void:
	if track == cur:
		return
	cur = track
	if tw != null:
		tw.kill()
	tw = create_tween().set_parallel(true)
	var old := mus[mus_i]
	tw.tween_property(old, "volume_db", -60.0, 2.0)
	tw.chain().tween_callback(old.stop)
	if track == "":
		return
	mus_i = 1 - mus_i
	var nw := mus[mus_i]
	var s = load("res://art/audio/%s.ogg" % track)
	if s == null:
		return
	s.loop = true
	nw.stream = s
	nw.volume_db = -60.0
	nw.play(randf() * 8.0)
	tw.tween_property(nw, "volume_db", -6.0, 2.5)

func _exit_tree() -> void:
	if tw != null:
		tw.kill()
	for p in pool:
		p.stop()
		p.stream = null
	for m in mus:
		m.stop()
		m.stream = null
	streams.clear()
