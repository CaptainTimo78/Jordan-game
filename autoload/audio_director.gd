extends Node
## Placeholder audio, synthesized at startup so the slice has sound with zero
## asset files: voice blips per speaker, CRT switch, airport chime, car horn,
## ringtone, ambience beds (filtered noise). Replace streams in `_sfx` /
## `_beds` with real recordings later — the API stays the same.

const RATE := 22050

var _sfx: Dictionary = {}
var _beds: Dictionary = {}
var _sfx_players: Array[AudioStreamPlayer] = []
var _bed_player: AudioStreamPlayer
var _ring_player: AudioStreamPlayer
var _voice_player: AudioStreamPlayer
var _voice_token := 0
var _bed_name := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 6:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_sfx_players.append(p)
	_bed_player = AudioStreamPlayer.new()
	_bed_player.volume_db = -14.0
	add_child(_bed_player)
	_ring_player = AudioStreamPlayer.new()
	add_child(_ring_player)
	_voice_player = AudioStreamPlayer.new()
	_voice_player.volume_db = -8.0
	add_child(_voice_player)
	_build_library()


# --- public API ------------------------------------------------------------------------

func play_sfx(sfx_name: String, volume_db := 0.0, pitch := 1.0) -> void:
	var stream: AudioStream = _sfx.get(sfx_name)
	if stream == null:
		return
	for p in _sfx_players:
		if not p.playing:
			p.stream = stream
			p.volume_db = volume_db
			p.pitch_scale = pitch
			p.play()
			return


## Positional one-shot (traffic horns etc.).
func play_at(sfx_name: String, parent: Node3D, volume_db := 0.0, pitch := 1.0) -> void:
	var stream: AudioStream = _sfx.get(sfx_name)
	if stream == null or parent == null or not parent.is_inside_tree():
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = stream
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.unit_size = 12.0
	parent.add_child(p)
	p.play()
	p.finished.connect(p.queue_free)


func set_ambience(bed_name: String, volume_db := -14.0) -> void:
	if bed_name == _bed_name:
		return
	_bed_name = bed_name
	if bed_name == "" or not _beds.has(bed_name):
		_bed_player.stop()
		return
	_bed_player.stream = _beds[bed_name]
	_bed_player.volume_db = volume_db
	_bed_player.play()


func start_ringtone() -> void:
	_ring_player.stream = _sfx["ringtone"]
	_ring_player.play()


func stop_ringtone() -> void:
	_ring_player.stop()


## Placeholder voice: syllable blips at the speaker's pitch, or OS text-to-speech
## when the "voice" setting is "tts" and a voice exists.
func speak(speaker: String, text: String, base_pitch := 1.0) -> void:
	_voice_token += 1
	var token := _voice_token
	if GameState.settings.get("voice", "blips") == "tts" and DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH):
		var voices := DisplayServer.tts_get_voices_for_language("en")
		if not voices.is_empty():
			DisplayServer.tts_stop()
			DisplayServer.tts_speak(text, voices[0], 70, base_pitch, 1.05)
			return
	if GameState.settings.get("voice", "blips") == "silent":
		return
	var syllables := clampi(text.length() / 4, 2, 22)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(speaker + text)
	for i in syllables:
		if token != _voice_token or not is_inside_tree():
			return
		_voice_player.stream = _sfx["blip"]
		_voice_player.pitch_scale = base_pitch * rng.randf_range(0.85, 1.2)
		_voice_player.play()
		await get_tree().create_timer(rng.randf_range(0.07, 0.12)).timeout


func stop_voice() -> void:
	_voice_token += 1
	if DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH):
		DisplayServer.tts_stop()


# --- synthesis ------------------------------------------------------------------------

func _build_library() -> void:
	_sfx["blip"] = _tone([[520.0, 0.055]], 0.25, "square_soft")
	_sfx["crt_off"] = _sweep(1800.0, 60.0, 0.38, 0.5)
	_sfx["crt_on"] = _sweep(90.0, 2400.0, 0.3, 0.35)
	_sfx["chime"] = _tone([[659.25, 0.55], [523.25, 0.9]], 0.4, "bell")
	_sfx["horn"] = _horn(0.45)
	_sfx["horn_short"] = _horn(0.15)
	_sfx["notify"] = _tone([[880.0, 0.08], [1174.7, 0.14]], 0.3, "sine")
	_sfx["door"] = _noise_burst(0.25, 0.6, 0.92)
	_sfx["eat"] = _noise_burst(0.12, 0.4, 0.5)
	_sfx["stamp"] = _noise_burst(0.08, 0.9, 0.3)
	_sfx["ui"] = _tone([[1200.0, 0.03]], 0.2, "sine")
	_sfx["knock"] = _noise_burst(0.05, 0.85, 0.15)
	_sfx["baa"] = _baa(0.75)
	_sfx["coin"] = _tone([[2350.0, 0.05], [3150.0, 0.16]], 0.22, "bell")
	var ring := _tone([[880.0, 0.12], [660.0, 0.12], [880.0, 0.12], [660.0, 0.12], [0.0, 0.8]], 0.35, "sine")
	ring.loop_mode = AudioStreamWAV.LOOP_FORWARD
	ring.loop_end = ring.data.size() / 2
	_sfx["ringtone"] = ring
	_beds["airport"] = _bed(4.0, 0.985, 0.25, 0.0)
	_beds["city"] = _bed(4.0, 0.995, 0.35, 0.0)
	_beds["car"] = _bed(3.0, 0.997, 0.3, 55.0)
	_beds["apartment"] = _bed(4.0, 0.998, 0.12, 0.0)
	_beds["night"] = _bed(4.0, 0.999, 0.1, 0.0)


func _wav(samples: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = samples.size()
	return w


## notes: [[freq, seconds], ...]  freq 0 = silence
func _tone(notes: Array, amp: float, shape: String) -> AudioStreamWAV:
	var s := PackedFloat32Array()
	for n in notes:
		var f: float = n[0]
		var count := int(float(n[1]) * RATE)
		for i in count:
			var t := float(i) / RATE
			var env := minf(1.0, t * 200.0) * (1.0 - float(i) / count)
			if shape == "bell":
				env = minf(1.0, t * 300.0) * exp(-t * 3.0)
			var v := 0.0
			if f > 0.0:
				var ph := TAU * f * t
				match shape:
					"square_soft":
						v = tanh(sin(ph) * 3.0) * 0.6 + sin(ph * 2.0) * 0.2
					"bell":
						v = sin(ph) + 0.4 * sin(ph * 2.76) + 0.2 * sin(ph * 5.4)
					_:
						v = sin(ph)
			s.append(v * env * amp)
	return _wav(s)


## A sheep: a nasal, wobbling "baa-a-a" (buzzy tone with fast vibrato and
## a formant-ish second harmonic), falling slightly in pitch.
func _baa(dur: float) -> AudioStreamWAV:
	var s := PackedFloat32Array()
	var count := int(dur * RATE)
	var ph := 0.0
	for i in count:
		var t := float(i) / RATE
		var k := float(i) / count
		var f := lerpf(430.0, 360.0, k) * (1.0 + 0.06 * sin(TAU * 11.0 * t))
		ph += TAU * f / RATE
		var env := minf(1.0, t * 30.0) * pow(1.0 - k, 0.7) * (0.75 + 0.25 * sin(TAU * 11.0 * t))
		var v := tanh(sin(ph) * 2.5) * 0.5 + sin(ph * 2.0) * 0.3 + sin(ph * 3.0) * 0.15
		s.append(v * env * 0.35)
	return _wav(s)


func _sweep(f0: float, f1: float, dur: float, amp: float) -> AudioStreamWAV:
	var s := PackedFloat32Array()
	var count := int(dur * RATE)
	var ph := 0.0
	var rng := RandomNumberGenerator.new()
	for i in count:
		var k := float(i) / count
		var f := lerpf(f0, f1, k * k)
		ph += TAU * f / RATE
		var env := (1.0 - k) * minf(1.0, k * 50.0)
		s.append((sin(ph) * 0.6 + rng.randf_range(-0.4, 0.4) * (1.0 - k)) * env * amp)
	return _wav(s)


func _horn(dur: float) -> AudioStreamWAV:
	var s := PackedFloat32Array()
	var count := int(dur * RATE)
	for i in count:
		var t := float(i) / RATE
		var env := minf(1.0, t * 80.0) * minf(1.0, (dur - t) * 40.0)
		var v := signf(sin(TAU * 415.0 * t)) * 0.5 + signf(sin(TAU * 523.0 * t)) * 0.5
		s.append(v * env * 0.22)
	return _wav(s)


func _noise_burst(dur: float, amp: float, smooth: float) -> AudioStreamWAV:
	var s := PackedFloat32Array()
	var rng := RandomNumberGenerator.new()
	var count := int(dur * RATE)
	var y := 0.0
	for i in count:
		y = y * smooth + rng.randf_range(-1.0, 1.0) * (1.0 - smooth)
		s.append(y * amp * 4.0 * (1.0 - float(i) / count))
	return _wav(s)


## Looping filtered noise bed; `hum` adds a low engine/AC tone.
func _bed(dur: float, smooth: float, amp: float, hum: float) -> AudioStreamWAV:
	var s := PackedFloat32Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(smooth * 100000.0)
	var count := int(dur * RATE)
	var y := 0.0
	for i in count:
		y = y * smooth + rng.randf_range(-1.0, 1.0) * (1.0 - smooth)
		var v := y * (1.0 / sqrt(1.0 - smooth)) * 0.5
		if hum > 0.0:
			var t := float(i) / RATE
			v += sin(TAU * hum * t) * 0.25 + sin(TAU * hum * 2.0 * t) * 0.1
		s.append(v * amp)
	# Crossfade the tail into the head so the loop is seamless.
	var fade := int(0.3 * RATE)
	for i in fade:
		var k := float(i) / fade
		s[count - fade + i] = lerpf(s[count - fade + i], s[i], k)
	return _wav(s, true)
