extends Node
## The game's sounds, made here as in the browser game (audio.js: no sound files,
## everything synthesised): each gun its own shot in layers (crack, bang, rumble,
## thump, echo, brass), bullet hits, the dry click, explosions, fuses and beeps,
## swings and blows, glass, hens and cows, the electric saw's motor, a scream at
## dusk. The browser game builds them live with Web Audio; here each is rendered once
## into a few slightly different takes (a background thread at start) and played back.
## The dead's voices are the owner's recordings (assets/zvoice).
##
## sound.play(name, at = INF, vol = 1.0): at a place in the world (positional) or
## right with you (your own gun, clicks).

const SR := 22050
const TAKES := 3
const GUNS := {
	"pistol": {"crack": 0.9, "body": 1900.0, "len": 0.16, "vol": 0.7, "thump": 150.0, "tvol": 0.55, "tail": 0.4, "brass": "tink"},
	"rifle": {"crack": 1.0, "body": 1500.0, "len": 0.2, "vol": 0.8, "thump": 120.0, "tvol": 0.65, "tail": 0.55, "brass": "tink"},
	"shotgun": {"crack": 0.8, "body": 950.0, "len": 0.34, "vol": 0.95, "thump": 85.0, "tvol": 0.9, "tail": 0.75, "brass": "pump"},
	"big": {"crack": 1.1, "body": 750.0, "len": 0.5, "vol": 1.0, "thump": 60.0, "tvol": 1.0, "tail": 1.0, "brass": "bolt"},
	"rocket": {"crack": 0.3, "body": 520.0, "len": 0.7, "vol": 0.9, "thump": 55.0, "tvol": 0.9, "tail": 0.8, "brass": ""},
}

var bank := {}  # name -> [AudioStreamWAV]
var thread: Thread
var is_ready := false
var saw: AudioStreamPlayer
var saw_target := 0.0
var voices := {"fast": [], "slow": [], "raw": []}
var playing_voices := 0
var wind_player: AudioStreamPlayer
var wind_clock: Node
var wind_listener: Node
var wind_phase := 0.0
var wind_gain := 0.0


func _ready() -> void:
	add_to_group("sound")
	# The owner's recordings, cut into single growls (tools/export/run_voices.mjs):
	# zv_fast_NN / zv_slow_NN (forwards and backwards), zv_raw_N (whole, as recorded).
	var dir := DirAccess.open("res://assets/zvoice")
	if dir:
		for fn in dir.get_files():
			var f := fn.trim_suffix(".import")
			if not f.ends_with(".wav") or not f.begins_with("zv_"):
				continue
			var kind := f.get_slice("_", 1)
			var p := "res://assets/zvoice/" + f
			if voices.has(kind) and ResourceLoader.exists(p) and not voices[kind].has(p):
				voices[kind].append(p)
		for k in voices:
			voices[k].sort()
			var st: Array = []
			for p in voices[k]:
				st.append(load(p))
			voices[k] = st
	thread = Thread.new()
	thread.start(_make_all)
	if "--sound" in OS.get_cmdline_user_args():
		get_tree().create_timer(6.0).timeout.connect(func():
			print("SOUND is_ready ", is_ready, "  sounds ", bank.size(), "  voices ", voices.fast.size(), "+", voices.slow.size())
			for k in ["gun_pistol", "gun_shotgun_in", "boom", "glass", "moo", "hit_wall"]:
				var w: AudioStreamWAV = bank[k][0]
				var pk := 0
				for i in range(0, w.data.size() - 1, 2):
					pk = maxi(pk, absi(w.data.decode_s16(i)))
				print("SOUND ", k, " ", snappedf(w.get_length(), 0.01), " s  peak ", pk)
			play("gun_rifle")
			var z := get_tree().get_first_node_in_group("zombies")
			if z and not z.list.is_empty():
				print("SOUND growl ", growl(z.list[0], false, 0.9, false)))


func _exit_tree() -> void:
	if thread and thread.is_started():
		thread.wait_to_finish()


func _make_all() -> void:
	var made := {}
	for k in GUNS:
		made["gun_" + k] = []
		made["gun_" + k + "_in"] = []
		for i in range(TAKES):
			made["gun_" + k].append(_wav(_gunshot(k, false)))
			made["gun_" + k + "_in"].append(_wav(_gunshot(k, true)))
	var once := {
		"hit_wall": _hit_wall, "hit_metal": _hit_metal, "click": _click, "boom": _boom, "fuse": _fuse, "beep": _beep,
		"cluck": _cluck, "moo": _moo, "glass": _glass, "bottle": _bottle, "whoosh": _whoosh, "thud": _thud, "chop": _chop,
		"flesh": _flesh.bind(false), "flesh_kill": _flesh.bind(true), "scream": _scream, "cough": _cough, "sawbite": _sawbite,
		"door_open": _door.bind(true), "door_close": _door.bind(false), "door_bang": _door_bang, "step": _step, "reload": _reload_snd,
	}
	for k in once:
		made[k] = []
		for i in range(TAKES):
			made[k].append(_wav((once[k] as Callable).call()))
	var motor := _wav(_motor())
	motor.loop_mode = AudioStreamWAV.LOOP_FORWARD
	motor.loop_end = int(SR * 1.0)
	made["motor"] = [motor]
	# One mono wind loop, rendered on the same worker as the other effects.
	var wind := _wav(_wind_loop())
	wind.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wind.loop_end = SR * 3
	made["wind"] = [wind]
	call_deferred("_done", made)


func _done(made: Dictionary) -> void:
	bank = made
	is_ready = true
	saw = AudioStreamPlayer.new()
	saw.stream = bank.motor[0]
	saw.volume_db = -80.0
	add_child(saw)
	wind_clock = get_tree().get_first_node_in_group("clock")
	wind_listener = get_tree().get_first_node_in_group("player")
	wind_player = AudioStreamPlayer.new()
	wind_player.stream = bank.wind[0]
	wind_player.volume_db = -80.0
	add_child(wind_player)
	if thread.is_started():
		thread.wait_to_finish()


## Play a sound. `at` = a place in the world (it fades with distance and sits left or
## right of you), or INF for your own sounds. `vol` 0..1 (and more, for loud ones).
func play(name: String, at := Vector3.INF, vol := 1.0, pitch := 1.0) -> void:
	if not is_ready or not bank.has(name) or vol <= 0.01:
		return
	var takes: Array = bank[name]
	var s: AudioStream = takes[randi() % takes.size()]
	if at == Vector3.INF:
		var p := AudioStreamPlayer.new()
		p.stream = s
		p.volume_db = linear_to_db(vol)
		p.pitch_scale = pitch
		add_child(p)
		p.finished.connect(p.queue_free)
		p.play()
	else:
		var p := AudioStreamPlayer3D.new()
		p.stream = s
		p.volume_db = linear_to_db(vol)
		p.pitch_scale = pitch
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.unit_size = 6.0 if name.begins_with("gun") or name == "boom" else 3.0
		p.max_distance = 200.0 if name.begins_with("gun") or name == "boom" else 50.0
		p.panning_strength = 0.85
		add_child(p)
		p.global_position = at
		p.finished.connect(p.queue_free)
		p.play()


## One growl from one of the dead (audio.js zombieVoice): each has its own voice for
## its whole (after)life: a pitch and three growls of its own, or (about half of them)
## one of the raw recordings, played as recorded. Muffled through a wall or a floor.
func growl(z: Node3D, fast: bool, pitch: float, muffled: bool) -> bool:
	if playing_voices >= 6:
		return false
	if not z.has_meta("growls"):
		z.set_meta("raw", randi() % maxi(1, voices.raw.size()) if randf() < 0.5 and not voices.raw.is_empty() else -1)
		z.set_meta("growls", [randf(), randf(), randf()])
	var st: AudioStream = null
	var p_scale := pitch * randf_range(0.98, 1.02)
	if int(z.get_meta("raw")) >= 0:
		st = voices.raw[int(z.get_meta("raw")) % voices.raw.size()]
		p_scale = 1.0
	else:
		var pool: Array = voices["fast" if fast else "slow"]
		if pool.is_empty():
			pool = voices.fast + voices.slow
		if pool.is_empty():
			return false
		var picks: Array = z.get_meta("growls")
		st = pool[int(float(picks[randi() % picks.size()]) * pool.size()) % pool.size()]
	var p := AudioStreamPlayer3D.new()
	p.stream = st
	p.pitch_scale = p_scale
	p.unit_size = 4.5
	p.max_distance = 32.0
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_SQUARE_DISTANCE
	p.volume_db = -10.0 if muffled else 0.0
	if muffled:
		p.attenuation_filter_cutoff_hz = 700.0
		p.attenuation_filter_db = -40.0
	p.position = Vector3(0, 1.5, 0)
	z.add_child(p)
	p.play()
	playing_voices += 1
	p.finished.connect(func():
		playing_voices -= 1
		p.queue_free())
	p.tree_exiting.connect(func(): if p.playing: playing_voices -= 1)
	return true


## The electric saw's motor while you hold the button: louder and lower when the chain bites.
func saw_run(on: bool, cut := false) -> void:
	if saw == null:
		return
	if on and not saw.playing:
		saw.play()
	saw_target = (0.15 if cut else 0.09) if on else 0.0
	saw.pitch_scale = lerpf(saw.pitch_scale, 0.62 if cut else 1.0, 0.3)


func _process(dt: float) -> void:
	if saw == null:
		return
	_tick_wind(dt)
	var cur := db_to_linear(saw.volume_db)
	cur = move_toward(cur, saw_target * 4.0, dt * 3.0)
	saw.volume_db = linear_to_db(maxf(cur, 0.0001))
	if cur <= 0.001 and saw.playing and saw_target == 0.0:
		saw.stop()


func _tick_wind(dt: float) -> void:
	var target := 0.0
	if is_instance_valid(wind_clock) and wind_clock.wx().has("wind"):
		wind_phase += dt
		var gust := 0.5 + 0.3 * sin(wind_phase * 0.81) + 0.2 * sin(wind_phase * 1.37)
		target = 0.12 + 0.18 * gust
		if is_instance_valid(wind_listener) and wind_listener.surv.under_roof:
			target *= 0.25
		wind_player.pitch_scale = 0.88 + gust * 0.22
		if not wind_player.playing:
			wind_player.play()
	elif not wind_player.playing:
		return
	wind_gain = move_toward(wind_gain, target, dt * 0.22)
	wind_player.volume_db = linear_to_db(maxf(wind_gain, 0.0001))
	if wind_gain == 0.0:
		wind_player.stop()


## Smooth independent noise twice and taper the join to avoid a loop click.
func _wind_loop() -> PackedFloat32Array:
	var b := _buf(3.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7139
	var fast := 0.0
	var slow := 0.0
	for i in range(b.size()):
		fast += (rng.randf_range(-1.0, 1.0) - fast) * 0.18
		slow += (fast - slow) * 0.09
		b[i] = slow * minf(1.0, mini(i, b.size() - 1 - i) / 128.0)
	return b


# ---------- the synthesiser ----------

func _buf(sec: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(sec * SR))
	return b


## Filtered noise from t0 for dur seconds. env "fall": from vol down to nothing;
## "burst": swells to vol by 30%, then dies away (audio.js noiseBurst).
func _nz(b: PackedFloat32Array, t0: float, dur: float, type: String, f0: float, f1: float, vol: float, q := 0.8, env := "fall") -> void:
	var i0 := int(t0 * SR)
	var n := int(dur * SR)
	var x1 := 0.0
	var x2 := 0.0
	var y1 := 0.0
	var y2 := 0.0
	var b0 := 0.0
	var b1 := 0.0
	var b2 := 0.0
	var a1 := 0.0
	var a2 := 0.0
	for i in range(n):
		if i0 + i >= b.size():
			break
		var k := float(i) / n
		if i % 16 == 0:
			var f := clampf(f0 * pow(f1 / f0, k), 20.0, SR * 0.45)
			var w := TAU * f / SR
			var al := sin(w) / (2.0 * q)
			var c := cos(w)
			var a0 := 1.0 + al
			match type:
				"lowpass":
					b0 = (1.0 - c) / 2.0; b1 = 1.0 - c; b2 = (1.0 - c) / 2.0
				"highpass":
					b0 = (1.0 + c) / 2.0; b1 = -(1.0 + c); b2 = (1.0 + c) / 2.0
				_:  # bandpass (constant peak)
					b0 = al; b1 = 0.0; b2 = -al
			a1 = -2.0 * c
			a2 = 1.0 - al
			b0 /= a0; b1 /= a0; b2 /= a0; a1 /= a0; a2 /= a0
		var x := randf() * 2.0 - 1.0
		var y := b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
		x2 = x1; x1 = x; y2 = y1; y1 = y
		var g: float
		if env == "burst":
			g = vol * pow(k / 0.3, 2.0) if k < 0.3 else vol * pow(0.001 / vol, (k - 0.3) / 0.7)
		else:
			g = vol * pow(0.001 / vol, k)
		b[i0 + i] += y * g


func _osc(wave: String, ph: float) -> float:
	var p := fposmod(ph, 1.0)
	match wave:
		"square":
			return 1.0 if p < 0.5 else -1.0
		"triangle":
			return 4.0 * absf(p - 0.5) - 1.0
		"sawtooth":
			return 2.0 * p - 1.0
	return sin(p * TAU)


## A tone from t0: its pitch sliding f0 -> f1 (exp or linear), falling from vol.
func _tone(b: PackedFloat32Array, t0: float, dur: float, wave: String, f0: float, f1: float, vol: float, attack := 0.0) -> void:
	var i0 := int(t0 * SR)
	var n := int(dur * SR)
	var ph := 0.0
	for i in range(n):
		if i0 + i >= b.size():
			break
		var k := float(i) / n
		var f := f0 * pow(f1 / f0, k)
		ph += f / SR
		var t := float(i) / SR
		var g := vol * pow(0.001 / vol, k)
		if attack > 0.0 and t < attack:
			g *= t / attack
		b[i0 + i] += _osc(wave, ph) * g


## The echo (audio.js room()): a small Schroeder reverb, long outdoors with a few
## hard bounces off houses far away, short and dense in a room; darkened.
func _echo(b: PackedFloat32Array, send: float, inside: bool) -> void:
	var dry := b.duplicate()
	var combs: Array = [0.0297, 0.0371, 0.0411, 0.0437] if inside else [0.0597, 0.0711, 0.0831, 0.0977]
	var fb := 0.72 if inside else 0.82
	var wet := PackedFloat32Array()
	wet.resize(b.size())
	for cd in combs:
		var d := int(cd * SR)
		var line := PackedFloat32Array()
		line.resize(d)
		var j := 0
		var lp := 0.0
		for i in range(b.size()):
			var o := line[j]
			lp = lp * 0.55 + o * 0.45
			line[j] = dry[i] + lp * fb
			j = (j + 1) % d
			wet[i] += o
	for ad in [0.005, 0.0017]:  # two allpasses smear it
		var d := int(ad * SR)
		var line := PackedFloat32Array()
		line.resize(d)
		var j := 0
		for i in range(wet.size()):
			var bv := line[j]
			var v := wet[i] + bv * 0.5
			line[j] = v
			wet[i] = bv - v * 0.5
			j = (j + 1) % d
	if not inside:  # the far bounces
		for e in [[0.11, 0.5], [0.23, 0.35], [0.41, 0.25], [0.7, 0.15]]:
			var off := int(float(e[0]) * SR)
			for i in range(b.size() - off):
				wet[i + off] += dry[i] * float(e[1]) * 0.6
	var lp2 := 0.0
	var cut := 0.45 if inside else 0.3
	for i in range(b.size()):
		lp2 += (wet[i] - lp2) * cut
		b[i] += lp2 * send * 0.25


func _wav(b: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(b.size() * 2)
	for i in range(b.size()):
		var v := tanh(b[i] * 1.2) / tanh(1.2)  # the limiter: loud without crackling
		bytes.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = SR
	w.stereo = false
	w.data = bytes
	return w


# ---------- the sounds (audio.js, one function each) ----------

func _gunshot(kind: String, inside: bool) -> PackedFloat32Array:
	var G: Dictionary = GUNS[kind]
	var p := randf_range(0.92, 1.08)
	var b := _buf((0.7 if inside else 1.9) + G.len * 1.6)
	_nz(b, 0.005, 0.025, "highpass", 3500, 2000, G.crack * 1.1)
	_nz(b, 0.005, G.len, "bandpass", G.body * p, G.body * 0.25, G.vol, 0.7)
	_nz(b, 0.005, G.len * 1.6, "lowpass", 2400 * p, 160, G.vol * 0.6)
	_tone(b, 0.005, 0.2, "sine", G.thump * p, 34, G.tvol)
	if inside:
		_nz(b, 0.017, 0.12, "bandpass", 700, 400, 0.35, 2.0)
	_echo(b, (0.55 if inside else 0.4) * G.tail * 2.2, inside)
	match G.brass:
		"tink":
			var t1 := 0.32 + randf() * 0.15
			var f := 3600.0 + randf() * 1400.0
			_tone(b, t1, 0.09, "sine", f, f * 0.97, 0.035)
			_tone(b, t1 + 0.09 + randf() * 0.05, 0.06, "sine", f * 1.05, f, 0.02)
		"pump":
			_nz(b, 0.38, 0.05, "bandpass", 1600, 900, 0.15, 3.0)
			_nz(b, 0.55, 0.06, "bandpass", 1200, 700, 0.18, 3.0)
		"bolt":
			_nz(b, 0.6, 0.05, "bandpass", 2200, 1200, 0.12, 4.0)
			_nz(b, 0.85, 0.05, "bandpass", 1800, 1000, 0.15, 4.0)
	for i in range(b.size()):
		b[i] *= 0.9
	return b


func _hit_wall() -> PackedFloat32Array:
	var b := _buf(0.32)
	_nz(b, 0.0, 0.07, "bandpass", 2600, 700, 0.45, 1.2)
	_tone(b, 0.0, 0.07, "sine", 180, 70, 0.3)
	_nz(b, 0.04, 0.25, "highpass", 3000, 1500, 0.05)
	return b


func _hit_metal() -> PackedFloat32Array:
	var b := _buf(0.22)
	var f := 1500.0 + randf() * 1200.0
	_tone(b, 0.0, 0.18, "triangle", f, f * 0.92, 0.22)
	_tone(b, 0.0, 0.12, "sine", f * 1.48, f * 1.4, 0.1)
	_nz(b, 0.0, 0.05, "highpass", 5000, 3000, 0.25)
	return b


func _click() -> PackedFloat32Array:
	var b := _buf(0.05)
	_tone(b, 0.0, 0.03, "square", 1800, 1800, 0.15)
	return b


## An explosion: the sharp crack of the blast front, a heavy body of noise that
## falls in pitch, a sub-bass punch, debris pattering down and a long rumble rolling
## away off the buildings.
func _boom() -> PackedFloat32Array:
	var b := _buf(4.0)
	_nz(b, 0.0, 0.035, "highpass", 2500, 1200, 1.0)
	_nz(b, 0.0, 0.9, "lowpass", 1400, 90, 1.0, 0.9)
	_tone(b, 0.0, 1.1, "sine", 58, 22, 1.0)
	_tone(b, 0.0, 0.25, "triangle", 110, 40, 0.5)
	_nz(b, 0.05, 3.6, "lowpass", 240, 35, 0.45, 0.8, "burst")
	for i in range(26):  # bits coming down
		var t := 0.35 + randf() * 2.2
		_nz(b, t, 0.03 + randf() * 0.05, "bandpass", 1500 + randf() * 2500, 800, 0.06 + randf() * 0.08, 3.0)
	for i in range(3):  # the boom coming back off walls
		_nz(b, 0.25 + i * 0.32 + randf() * 0.1, 0.5, "lowpass", 500, 70, 0.35 / (i + 1), 0.8)
	var peak := 0.0
	for v in b:
		peak = maxf(peak, absf(v))
	if peak > 0.98:
		for i in range(b.size()):
			b[i] = tanh(b[i] / peak * 1.4) * 0.95  # loud but rounded, not clipped
	return b


func _fuse() -> PackedFloat32Array:
	var b := _buf(0.55)
	_nz(b, 0.0, 0.5, "highpass", 5000, 2500, 0.12, 1.2, "burst")
	return b


func _beep() -> PackedFloat32Array:
	var b := _buf(0.11)
	_tone(b, 0.0, 0.09, "square", 2400, 2400, 0.12)
	return b


func _cluck() -> PackedFloat32Array:
	var b := _buf(0.5)
	for i in range(3):
		_tone(b, i * 0.13, 0.09, "triangle", 700.0 + randf() * 120.0, 420, 0.18, 0.015)
	return b


func _moo() -> PackedFloat32Array:
	var b := _buf(1.5)
	var ph := 0.0
	var lp := 0.0
	for i in range(int(1.45 * SR)):
		var t := float(i) / SR
		var f := lerpf(110, 140, t / 0.4) if t < 0.4 else lerpf(140, 95, (t - 0.4) / 0.9)
		var c := lerpf(500, 900, t / 0.5) if t < 0.5 else lerpf(900, 350, minf(1.0, (t - 0.5) / 0.8))
		ph += f / SR
		lp += (_osc("sawtooth", ph) - lp) * (1.0 - exp(-TAU * c / SR))
		var g := 0.3 * (t / 0.2 if t < 0.2 else pow(0.001 / 0.3, (t - 0.2) / 1.2))
		b[i] += lp * g
	return b


func _glass() -> PackedFloat32Array:
	var b := _buf(0.7)
	_nz(b, 0.0, 0.12, "highpass", 6000, 2500, 0.5, 1.2, "burst")
	_nz(b, 0.0, 0.5, "bandpass", 4000, 7000, 0.18, 1.2, "burst")
	for i in range(7):
		_tone(b, 0.08 + randf() * 0.45, 0.12, "sine", 2500.0 + randf() * 4000.0, 2500.0 + randf() * 4000.0, 0.05, 0.005)
	return b


func _bottle() -> PackedFloat32Array:
	var b := _buf(0.55)
	_nz(b, 0.0, 0.06, "highpass", 7000, 3500, 0.42, 1.2, "burst")
	_nz(b, 0.0, 0.18, "bandpass", 2500, 5000, 0.12, 1.2, "burst")
	_nz(b, 0.0, 0.25, "lowpass", 700, 400, 0.08, 1.2, "burst")
	for i in range(9):
		var f := 3000.0 + randf() * 5000.0
		_tone(b, 0.02 + randf() * 0.4, 0.09, "sine", f, f, 0.04, 0.004)
	return b


func _whoosh() -> PackedFloat32Array:
	var b := _buf(0.25)
	_nz(b, 0.0, 0.22, "bandpass", 500, 1800, 0.12, 1.2, "burst")
	return b


## A door: a short creak and the latch (open), or a soft knock of wood (close).
func _door(opening: bool) -> PackedFloat32Array:
	var b := _buf(0.5)
	if opening:
		_tone(b, 0.0, 0.08, "square", 1800, 1500, 0.06)
		_tone(b, 0.05, 0.35, "sawtooth", 240 + randf() * 60.0, 180, 0.1, 0.05)
	else:
		_tone(b, 0.0, 0.14, "sine", 110, 60, 0.45)
		_nz(b, 0.0, 0.06, "lowpass", 1800, 500, 0.3, 1.0, "burst")
		_tone(b, 0.1, 0.05, "square", 1600, 1400, 0.05)
	return b


## A door kicked in or torn off: splintering wood.
func _door_bang() -> PackedFloat32Array:
	var b := _buf(0.6)
	_tone(b, 0.0, 0.25, "sine", 90, 40, 0.7)
	_nz(b, 0.0, 0.4, "bandpass", 1600, 500, 0.45, 1.5, "burst")
	return b


## One footstep on hard ground.
func _step() -> PackedFloat32Array:
	var b := _buf(0.12)
	_nz(b, 0.0, 0.07, "lowpass", 900 + randf() * 400.0, 200, 0.22, 1.0, "burst")
	_tone(b, 0.0, 0.05, "sine", 80, 50, 0.15)
	return b


## Magazine out, magazine in, the slide.
func _reload_snd() -> PackedFloat32Array:
	var b := _buf(0.7)
	_tone(b, 0.0, 0.04, "square", 2200, 1800, 0.12)
	_nz(b, 0.0, 0.05, "highpass", 3000, 2000, 0.15, 1.0, "burst")
	_tone(b, 0.3, 0.04, "square", 1900, 1600, 0.14)
	_nz(b, 0.3, 0.05, "highpass", 3000, 2000, 0.18, 1.0, "burst")
	_tone(b, 0.55, 0.06, "square", 1400, 1100, 0.16)
	_nz(b, 0.55, 0.08, "bandpass", 2500, 1500, 0.2, 1.0, "burst")
	return b


## An axe biting into a trunk: a hard knock with a woody body and a little crack.
func _chop() -> PackedFloat32Array:
	var b := _buf(0.35)
	_nz(b, 0.0, 0.03, "bandpass", 3200, 1800, 0.6, 1.0, "burst")
	_tone(b, 0.0, 0.22, "sine", 210, 120, 0.55)
	_tone(b, 0.0, 0.12, "triangle", 520, 300, 0.25)
	_nz(b, 0.01, 0.18, "lowpass", 1800, 400, 0.3, 1.2, "burst")
	return b


func _thud() -> PackedFloat32Array:
	var b := _buf(0.2)
	_tone(b, 0.0, 0.16, "sine", 140, 45, 0.5)
	_nz(b, 0.0, 0.07, "lowpass", 2500, 600, 0.25, 1.2, "burst")
	return b


func _flesh(kill: bool) -> PackedFloat32Array:
	var b := _buf(0.25)
	_nz(b, 0.0, 0.2 if kill else 0.12, "lowpass", 1400, 250, 0.5 if kill else 0.38, 1.2, "burst")
	_tone(b, 0.0, 0.18, "triangle", 95.0 if kill else 120.0, 40, 0.35)
	return b


func _scream() -> PackedFloat32Array:
	var b := _buf(2.5)
	var phs := [0.0, 0.0, 0.0]
	var lp := 0.0
	for i in range(int(2.4 * SR)):
		var t := float(i) / SR
		var s := 0.0
		for k in range(3):
			var f0: float = [520.0, 535.0, 790.0][k]
			var f := lerpf(f0, f0 * 1.25, t / 0.4) if t < 0.4 else f0 * 1.25 * pow(0.44, (t - 0.4) / 1.9)
			phs[k] += f / SR
			s += _osc("sawtooth", phs[k])
		lp += (s - lp) * (1.0 - exp(-TAU * 1400.0 / SR))
		var g := 0.22 * (pow(t / 0.25, 2.0) if t < 0.25 else pow(0.001 / 0.22, (t - 0.25) / 2.15))
		b[i] += lp * g * 0.4
	_nz(b, 0.0, 2.0, "bandpass", 900, 300, 0.05, 1.2, "burst")
	return b


func _cough() -> PackedFloat32Array:
	var b := _buf(0.5)
	_nz(b, 0.0, 0.16, "bandpass", 900, 500, 0.35, 1.2, "burst")
	_nz(b, 0.26, 0.2, "bandpass", 800, 420, 0.3, 1.2, "burst")
	return b


func _sawbite() -> PackedFloat32Array:
	var b := _buf(0.18)
	_nz(b, 0.0, 0.16, "bandpass", 3200, 900, 0.14, 1.2, "burst")
	return b


## One second of the saw's motor (loops): a saw and a square through a band, the
## motor's rattle wobbling the pitch.
func _motor() -> PackedFloat32Array:
	var b := _buf(1.0)
	var p1 := 0.0
	var p2 := 0.0
	var x1 := 0.0
	var x2 := 0.0
	var y1 := 0.0
	var y2 := 0.0
	var w := TAU * 1300.0 / SR
	var al := sin(w) / (2.0 * 0.9)
	var a0 := 1.0 + al
	for i in range(b.size()):
		var t := float(i) / SR
		var f := 230.0 + sin(t * TAU * 31.0) * 22.0
		p1 += f / SR
		p2 += 115.0 / SR
		var x := _osc("sawtooth", p1) + _osc("square", p2) * 0.6
		var y := (al * x - al * x2 + 2.0 * cos(w) * y1 - (1.0 - al) * y2) / a0
		x2 = x1; x1 = x; y2 = y1; y1 = y
		b[i] = y * 0.6
	return b
