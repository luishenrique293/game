class_name AudioDirector
extends Node
## Áudio 100% sintetizado em GDScript (sem arquivos externos).

var _streams: Dictionary = {}
var _wind: AudioStreamPlayer
var _drone: AudioStreamPlayer
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	_rng.seed = 7319
	_build_streams()

	_wind = AudioStreamPlayer.new()
	_wind.name = "Vento"
	_wind.stream = _streams.get("wind")
	_wind.volume_db = -19.0
	add_child(_wind)
	_wind.play()

	_drone = AudioStreamPlayer.new()
	_drone.name = "Drone"
	_drone.stream = _streams.get("drone")
	_drone.volume_db = -25.0
	add_child(_drone)
	_drone.play()

func play_3d(sound: String, world_pos: Vector3, volume_db: float = -5.0, pitch: float = 1.0, max_distance: float = 48.0) -> void:
	if not _streams.has(sound):
		return
	var stream: AudioStream = _streams[sound]
	var p := AudioStreamPlayer3D.new()
	p.stream = stream
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.max_distance = max_distance
	p.unit_size = 9.0
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	p.finished.connect(p.queue_free)
	add_child(p)
	p.global_position = world_pos
	p.play()

func play_ui(sound: String, volume_db: float = -7.0, pitch: float = 1.0) -> void:
	if not _streams.has(sound):
		return
	var p := AudioStreamPlayer.new()
	p.stream = _streams[sound]
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.finished.connect(p.queue_free)
	add_child(p)
	p.play()

func _build_streams() -> void:
	_streams["step"] = _synth_step(false)
	_streams["step_run"] = _synth_step(true)
	_streams["bottle_break"] = _synth_bottle_break()
	_streams["brick_hit"] = _synth_brick_hit()
	_streams["whoosh"] = _synth_whoosh()
	_streams["takedown"] = _synth_takedown()
	_streams["hurt"] = _synth_hurt()
	_streams["alert"] = _synth_alert()
	_streams["groan"] = _synth_groan()
	_streams["pickup"] = _synth_pickup()
	_streams["land"] = _synth_land()
	_streams["swing"] = _synth_swing()
	_streams["victory"] = _synth_victory()
	_streams["wind"] = _synth_wind()
	_streams["drone"] = _synth_drone()

func _make_wav(samples: PackedFloat32Array, loop: bool = false, rate: int = 22050) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		var v := int(clampf(samples[i], -1.0, 1.0) * 32000.0)
		data.encode_s16(i * 2, v)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = samples.size()
	return wav

func _synth_step(running: bool) -> AudioStreamWAV:
	var rate := 22050
	var count := int(rate * (0.17 if running else 0.14))
	var out := PackedFloat32Array()
	out.resize(count)
	var low := 0.0
	for i in count:
		var t := float(i) / float(rate)
		var env := exp(-t * (34.0 if running else 43.0))
		low = lerpf(low, _rng.randf_range(-1.0, 1.0), 0.16)
		var thump := sin(TAU * (72.0 - t * 90.0) * t) * exp(-t * 38.0) * 0.65
		out[i] = (low * 0.45 + thump) * env * (0.62 if running else 0.42)
	return _make_wav(out)

func _synth_bottle_break() -> AudioStreamWAV:
	var rate := 22050
	var count := int(rate * 0.62)
	var out := PackedFloat32Array()
	out.resize(count)
	var hp := 0.0
	var prev := 0.0
	for i in count:
		var t := float(i) / float(rate)
		var n := _rng.randf_range(-1.0, 1.0)
		hp = n - prev + 0.72 * hp
		prev = n
		var env := exp(-t * 5.0)
		var crack := 0.0
		for k in 5:
			var at := 0.015 + float(k) * 0.055 + _rng.randf_range(0.0, 0.025)
			if t > at:
				crack += exp(-(t - at) * 100.0) * (0.5 - 0.07 * float(k))
		out[i] = (hp * 0.36 + _rng.randf_range(-1.0, 1.0) * 0.16) * env + crack * 0.55
	return _make_wav(out)

func _synth_brick_hit() -> AudioStreamWAV:
	var rate := 22050
	var count := int(rate * 0.34)
	var out := PackedFloat32Array()
	out.resize(count)
	var low := 0.0
	for i in count:
		var t := float(i) / float(rate)
		low = lerpf(low, _rng.randf_range(-1.0, 1.0), 0.08)
		var thud := sin(TAU * (105.0 - t * 70.0) * t) * exp(-t * 22.0)
		var grit := _rng.randf_range(-1.0, 1.0) * exp(-t * 30.0) * 0.22
		out[i] = thud * 0.7 + low * 0.3 + grit
	return _make_wav(out)

func _synth_whoosh() -> AudioStreamWAV:
	var rate := 22050
	var count := int(rate * 0.35)
	var out := PackedFloat32Array()
	out.resize(count)
	var filtered := 0.0
	for i in count:
		var t := float(i) / float(rate)
		var env := sin(PI * clampf(t / 0.35, 0.0, 1.0))
		filtered = lerpf(filtered, _rng.randf_range(-1.0, 1.0), 0.18)
		out[i] = filtered * env * 0.32
	return _make_wav(out)

func _synth_takedown() -> AudioStreamWAV:
	var rate := 22050
	var count := int(rate * 0.58)
	var out := PackedFloat32Array()
	out.resize(count)
	var filtered := 0.0
	for i in count:
		var t := float(i) / float(rate)
		filtered = lerpf(filtered, _rng.randf_range(-1.0, 1.0), 0.12)
		var impact := sin(TAU * (64.0 - t * 25.0) * t) * exp(-t * 18.0)
		var snap := 0.0
		if t > 0.07:
			snap = exp(-(t - 0.07) * 75.0) * _rng.randf_range(-1.0, 1.0)
		out[i] = impact * 0.78 + filtered * 0.18 + snap * 0.38
	return _make_wav(out)

func _synth_hurt() -> AudioStreamWAV:
	var rate := 22050
	var count := int(rate * 0.32)
	var out := PackedFloat32Array()
	out.resize(count)
	var f := 180.0
	for i in count:
		var t := float(i) / float(rate)
		f = lerpf(f, 92.0, 0.012)
		var env := exp(-t * 9.0)
		out[i] = sin(TAU * f * t) * env * 0.42 + _rng.randf_range(-1.0, 1.0) * env * 0.12
	return _make_wav(out)

func _synth_alert() -> AudioStreamWAV:
	var rate := 22050
	var count := int(rate * 0.9)
	var out := PackedFloat32Array()
	out.resize(count)
	var phase := 0.0
	var filtered := 0.0
	for i in count:
		var t := float(i) / float(rate)
		var f := 128.0 + sin(TAU * 3.4 * t) * 24.0 + sin(TAU * 0.7 * t) * 30.0
		phase += TAU * f / float(rate)
		var buzz := signf(sin(phase)) * 0.34 + sin(phase) * 0.22
		filtered = lerpf(filtered, _rng.randf_range(-1.0, 1.0), 0.11)
		var env := smoothstep(0.0, 0.08, t) * smoothstep(0.9, 0.45, t)
		out[i] = (buzz + filtered * 0.5) * env * 0.53
	return _make_wav(out)

func _synth_groan() -> AudioStreamWAV:
	var rate := 22050
	var count := int(rate * 1.8)
	var out := PackedFloat32Array()
	out.resize(count)
	var phase := 0.0
	var filter_in := 0.0
	for i in count:
		var t := float(i) / float(rate)
		var f := 84.0 + sin(TAU * 0.55 * t) * 17.0 + sin(TAU * 2.1 * t) * 6.0
		phase += TAU * f / float(rate)
		var tone := sin(phase) * 0.45 + sin(phase * 2.01) * 0.16 + sin(phase * 3.03) * 0.08
		var env := smoothstep(0.0, 0.36, t) * smoothstep(1.8, 0.65, t)
		filter_in = lerpf(filter_in, _rng.randf_range(-1.0, 1.0), 0.05)
		out[i] = (tone + filter_in * 0.2) * env * 0.42
	return _make_wav(out)

func _synth_pickup() -> AudioStreamWAV:
	var rate := 22050
	var count := int(rate * 0.25)
	var out := PackedFloat32Array()
	out.resize(count)
	for i in count:
		var t := float(i) / float(rate)
		var env := exp(-t * 15.0)
		out[i] = (sin(TAU * 660.0 * t) * 0.16 + sin(TAU * 990.0 * t) * 0.1) * env
	return _make_wav(out)

func _synth_land() -> AudioStreamWAV:
	var rate := 22050
	var count := int(rate * 0.2)
	var out := PackedFloat32Array()
	out.resize(count)
	var filtered := 0.0
	for i in count:
		var t := float(i) / float(rate)
		filtered = lerpf(filtered, _rng.randf_range(-1.0, 1.0), 0.09)
		var thump := sin(TAU * 68.0 * t) * exp(-t * 28.0)
		out[i] = filtered * exp(-t * 18.0) * 0.3 + thump * 0.55
	return _make_wav(out)

func _synth_swing() -> AudioStreamWAV:
	return _synth_whoosh()

func _synth_victory() -> AudioStreamWAV:
	var rate := 22050
	var count := int(rate * 3.2)
	var out := PackedFloat32Array()
	out.resize(count)
	var notes := [196.0, 246.94, 293.66, 392.0]
	for i in count:
		var t := float(i) / float(rate)
		var env := smoothstep(0.0, 0.6, t) * smoothstep(3.2, 2.0, t)
		var v := 0.0
		for k in notes.size():
			var start := float(k) * 0.22
			if t >= start:
				var local := t - start
				var a := exp(-local * (0.5 + 0.2 * float(k)))
				v += sin(TAU * float(notes[k]) * local) * a * 0.11
		out[i] = v * env
	return _make_wav(out)

func _synth_wind() -> AudioStreamWAV:
	var rate := 22050
	var seconds := 14.0
	var count := int(rate * seconds)
	var out := PackedFloat32Array()
	out.resize(count)
	var l1 := 0.0
	var l2 := 0.0
	var l3 := 0.0
	for i in count:
		var t := float(i) / float(rate)
		var n := _rng.randf_range(-1.0, 1.0)
		l1 = lerpf(l1, n, 0.012)
		l2 = lerpf(l2, n, 0.04)
		l3 = lerpf(l3, n, 0.002)
		var gust := 0.55 + 0.45 * sin(TAU * t / 14.0 + sin(TAU * t / 5.0) * 0.7)
		var edge := smoothstep(0.0, 1.1, t) * smoothstep(seconds, seconds - 1.1, t)
		out[i] = (l1 * 0.56 + l2 * 0.2 + l3 * 0.65) * gust * edge * 0.7
	return _make_wav(PackedFloat32Array(out), true)

func _synth_drone() -> AudioStreamWAV:
	var rate := 22050
	var seconds := 12.0
	var count := int(rate * seconds)
	var out := PackedFloat32Array()
	out.resize(count)
	for i in count:
		var t := float(i) / float(rate)
		var edge := smoothstep(0.0, 1.0, t) * smoothstep(seconds, seconds - 1.0, t)
		var v := sin(TAU * 55.0 * t) * 0.2 + sin(TAU * 82.5 * t) * 0.1 + sin(TAU * 110.0 * t + 0.4) * 0.045
		v += sin(TAU * 0.25 * t) * 0.025
		out[i] = v * edge * 0.35
	return _make_wav(out, true)
