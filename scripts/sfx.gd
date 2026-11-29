class_name Sfx
extends Node
## The game's sounds, synthesised at start (soft sine blips; nothing to download).

const RATE := 22050
var _streams := {}
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var enabled := true


func _ready() -> void:
	for i in 6:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_streams["tap"] = _tone([[880.0, 0.0, 0.05]], 0.25)
	_streams["note"] = _tone([[1320.0, 0.0, 0.04]], 0.2)
	_streams["erase"] = _tone([[440.0, 0.0, 0.07]], 0.22)
	_streams["wrong"] = _tone([[196.0, 0.0, 0.16], [185.0, 0.02, 0.16]], 0.4)
	_streams["unit"] = _tone([[784.0, 0.0, 0.14], [1046.5, 0.08, 0.2]], 0.3)
	_streams["hint"] = _tone([[659.3, 0.0, 0.1], [987.8, 0.07, 0.16]], 0.25)
	_streams["win"] = _tone([[523.3, 0.0, 0.2], [659.3, 0.1, 0.2], [784.0, 0.2, 0.2], [1046.5, 0.3, 0.5]], 0.32)
	for d in range(1, 10):   # placing: a pentatonic step per digit
		var semis: int = [0, 2, 4, 7, 9, 12, 14, 16, 19][d - 1]
		_streams["place%d" % d] = _tone([[523.25 * pow(2.0, semis / 12.0), 0.0, 0.11]], 0.3)


## notes: [frequency, start, length] in seconds.
func _tone(notes: Array, volume: float) -> AudioStreamWAV:
	var total := 0.0
	for n: Array in notes:
		total = maxf(total, n[1] + n[2])
	var count := int(total * RATE) + 1
	var mix := PackedFloat32Array()
	mix.resize(count)
	for n: Array in notes:
		var start := int(n[1] * RATE)
		var length := int(n[2] * RATE)
		for k in length:
			var t := float(k) / RATE
			var env := minf(1.0, t / 0.004) * pow(1.0 - float(k) / length, 2.0)
			mix[start + k] += (sin(TAU * n[0] * t) + 0.25 * sin(TAU * 2.0 * n[0] * t)) * env
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	for k in count:
		bytes.encode_s16(k * 2, int(clampf(mix[k] * volume, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	return w


func play(sound: String) -> void:
	if not enabled or not _streams.has(sound):
		return
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = _streams[sound]
	p.play()
