class_name Sfx
extends Node
## Synthesised sound effects, same recipes as the Web Audio version of the demo.
## Each sound is rendered once into an AudioStreamWAV and cached.

enum Wave { SINE, TRIANGLE, SQUARE }
const SR := 22050

var muted := false
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _cache := {}
var _buf := PackedFloat32Array()


func _ready() -> void:
	for k in 8:
		var p := AudioStreamPlayer.new()
		p.bus = &"SFX"
		add_child(p)
		_players.append(p)


func plop() -> void:
	_play("plop", func() -> void:
		_tone(Wave.SINE, 320, 980, 0.09, 0.28)
		_tone(Wave.SINE, 900, 1500, 0.05, 0.08, 0.035))


## Rises two semitones per chain wave.
func boop(wave: int) -> void:
	var w := mini(wave, 25)
	var f := 300.0 * pow(2.0, (w - 1) * 2.0 / 12.0)
	_play("boop%d" % w, func() -> void:
		_tone(Wave.TRIANGLE, f, f * 1.45, 0.12, 0.2)
		_tone(Wave.SINE, f * 2.0, f * 2.6, 0.06, 0.07, 0.02))


func flip() -> void:
	_play("flip", func() -> void: _tone(Wave.SINE, 700, 1200, 0.05, 0.06))


func deny() -> void:
	_play("deny", func() -> void: _tone(Wave.SQUARE, 190, 140, 0.1, 0.04))


func win() -> void:
	_play("win", func() -> void:
		var notes := [523.0, 659.0, 784.0, 1047.0, 1319.0]
		for k in notes.size():
			_tone(Wave.TRIANGLE, notes[k], notes[k] * 1.01, 0.22, 0.18, k * 0.09))


func _play(key: String, build: Callable) -> void:
	if muted:
		return
	if not _cache.has(key):
		_buf = PackedFloat32Array()
		build.call()
		_cache[key] = _to_stream(_buf)
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = _cache[key]
	p.play()


## Mixes an exponential pitch sweep with a fast attack / exponential decay into _buf.
func _tone(kind: int, f0: float, f1: float, dur: float, vol: float, delay := 0.0) -> void:
	var start := int(delay * SR)
	var length := int((dur + 0.03) * SR)
	if _buf.size() < start + length:
		var old := _buf.size()
		_buf.resize(start + length)
		for k in range(old, _buf.size()):
			_buf[k] = 0.0
	var phase := 0.0
	var attack := 0.008
	for k in length:
		var t := float(k) / SR
		var env := 0.0
		if t < attack:
			env = vol * t / attack
		elif t < dur:
			env = vol * pow(0.0001 / vol, (t - attack) / (dur - attack))
		var f := f0 * pow(f1 / f0, minf(t / dur, 1.0))
		phase += TAU * f / SR
		var s: float
		match kind:
			Wave.TRIANGLE:
				var x := phase / TAU
				s = 4.0 * absf(x - floorf(x + 0.5)) - 1.0
			Wave.SQUARE:
				s = 1.0 if sin(phase) >= 0.0 else -1.0
			_:
				s = sin(phase)
		_buf[start + k] += s * env


func _to_stream(buf: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(buf.size() * 2)
	for k in buf.size():
		bytes.encode_s16(k * 2, int(clampf(buf[k], -1.0, 1.0) * 32767.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = SR
	s.stereo = false
	s.data = bytes
	return s
