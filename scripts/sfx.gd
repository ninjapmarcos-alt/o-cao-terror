extends RefCounted
# Sons gerados por código (sem arquivos de áudio) - leve e funciona no celular.

const RATE := 16000

static func _wav(s: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var b := PackedByteArray()
	b.resize(s.size() * 2)
	for i in s.size():
		b.encode_s16(i * 2, int(clampf(s[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = b
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = s.size()
	return w

static func _noise() -> float:
	return randf() * 2.0 - 1.0

static func drone() -> AudioStreamWAV:
	var n := RATE * 2
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		s[i] = 0.22 * sin(TAU * 55.0 * t) + 0.18 * sin(TAU * 55.5 * t) + 0.08 * sin(TAU * 82.5 * t) + 0.02 * _noise()
	return _wav(s, true)

static func heartbeat() -> AudioStreamWAV:
	var n := int(RATE * 0.7)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		var v := sin(TAU * 48.0 * t) * exp(-t * 28.0)
		var t2 := t - 0.22
		if t2 > 0.0:
			v += 0.8 * sin(TAU * 42.0 * t2) * exp(-t2 * 26.0)
		s[i] = v * 0.9
	return _wav(s)

static func growl() -> AudioStreamWAV:
	var dur := 1.2
	var n := int(RATE * dur)
	var s := PackedFloat32Array()
	s.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := 62.0 + 12.0 * sin(TAU * 7.0 * t)
		ph += TAU * f / RATE
		var saw := fmod(ph, TAU) / PI - 1.0
		var env := sin(PI * t / dur)
		s[i] = (0.6 * saw + 0.4 * _noise()) * env * 0.8
	return _wav(s)

static func scream() -> AudioStreamWAV:
	var dur := 1.4
	var n := int(RATE * dur)
	var s := PackedFloat32Array()
	s.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := 500.0 + 900.0 * t / dur + 120.0 * sin(TAU * 18.0 * t)
		ph += TAU * f / RATE
		var env := clampf(1.0 - maxf(0.0, t - 1.0) / 0.4, 0.0, 1.0) * minf(1.0, t * 20.0)
		s[i] = (clampf(sin(ph) * 3.0, -1.0, 1.0) * 0.5 + _noise() * 0.4) * env * 0.9
	return _wav(s)

static func step() -> AudioStreamWAV:
	var n := int(RATE * 0.25)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		s[i] = sin(TAU * 70.0 * t) * exp(-t * 22.0) + 0.3 * _noise() * exp(-t * 60.0)
	return _wav(s)

static func chime() -> AudioStreamWAV:
	var n := int(RATE * 0.5)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		s[i] = sin(TAU * 880.0 * t) * exp(-t * 7.0) * 0.5 + sin(TAU * 1320.0 * t) * exp(-t * 9.0) * 0.3
	return _wav(s)

static func creak() -> AudioStreamWAV:
	var dur := 0.6
	var n := int(RATE * dur)
	var s := PackedFloat32Array()
	s.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		ph += TAU * (200.0 + 300.0 * sin(PI * t / dur)) / RATE
		var env := sin(PI * t / dur)
		s[i] = ((fmod(ph, TAU) / PI - 1.0) * 0.25 + _noise() * 0.1) * env
	return _wav(s)
