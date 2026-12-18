extends RefCounted
## 程序合成音效与回退库：固定随机种子离线生成，不依赖外部素材。
## 牌桌优先使用 assets/audio/tile/ 下预生成的 WAV（audio/sfx.gd 按路径读取）；
## 这里的牌面碰撞、点棒落桌、钟声与环境音是缺失/未导入素材时的回退。
## UI 点击声优先使用 assets/audio/ui 下的 CC0 素材（Kenney），缺失时回落到这里的近似音。

const RATE := 44100
const AMBIENT_RATE := 22050


static func wav(samples: PackedFloat32Array, rate := RATE) -> AudioStreamWAV:
	# 统一归一到 0.9 峰值，各音效的实际响度由 sfx.gd 的分贝表控制。
	var peak := 0.0
	for value in samples:
		peak = maxf(peak, absf(value))
	var gain := 0.9 / peak if peak > 0.0 else 1.0
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i] * gain, -1.0, 1.0) * 32000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.data = bytes
	return stream


static func _buffer(seconds: float, rate := RATE) -> PackedFloat32Array:
	var buffer := PackedFloat32Array()
	buffer.resize(maxi(1, int(seconds * rate)))
	return buffer


static func _add(buffer: PackedFloat32Array, start: int, values: PackedFloat32Array, gain := 1.0) -> void:
	for i in values.size():
		var index := start + i
		if index >= 0 and index < buffer.size():
			buffer[index] += values[i] * gain


## 回退的牌面碰撞：短噪声撞击 + 三组衰减模态 + 低频牌身。
static func _tap(seconds: float, base: float, decay: float, noise: float, thump: float, seed: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var buffer := _buffer(seconds)
	for i in buffer.size():
		var t := i / float(RATE)
		var click := rng.randf_range(-1.0, 1.0) * exp(-t * 900.0) * noise
		var mode := sin(TAU * base * t) * exp(-decay * t)
		mode += 0.45 * sin(TAU * base * 2.31 * t) * exp(-decay * 1.6 * t)
		mode += 0.22 * sin(TAU * base * 3.62 * t) * exp(-decay * 2.3 * t)
		var body := sin(TAU * 188.0 * t) * exp(-46.0 * t) * thump
		buffer[i] = click + 0.7 * mode + body
	return buffer


static func _bell(freq: float, seconds: float, amp: float) -> PackedFloat32Array:
	var buffer := _buffer(seconds)
	for i in buffer.size():
		var t := i / float(RATE)
		var attack := clampf(t / 0.008, 0.0, 1.0)
		buffer[i] = amp * attack * (sin(TAU * freq * t) * exp(-3.4 * t)
			+ 0.35 * sin(TAU * freq * 2.0 * t) * exp(-5.0 * t))
	return buffer


## CC0 素材缺失时的界面点击回落音。
static func ui_click(freq := 1800.0, seed := 101) -> AudioStreamWAV:
	return wav(_tap(0.06, freq, 220.0, 0.6, 0.05, seed))


## 直接读取 16 位 PCM 的 wav 字节，绕开 Godot 导入缓存，
## 保证素材在未打开编辑器（没有 .import 缓存）的机器上也能发声。
static func load_wav(path: String) -> AudioStreamWAV:
	if not FileAccess.file_exists(path):
		return null
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.size() < 44:
		return null
	var pos := 12
	var format := -1
	var channels := 0
	var rate := 0
	var bits := 0
	var data := PackedByteArray()
	while pos + 8 <= bytes.size():
		var id := bytes.slice(pos, pos + 4).get_string_from_ascii()
		var size := bytes.decode_u32(pos + 4)
		var body := pos + 8
		if id == "fmt " and size >= 16:
			format = bytes.decode_u16(body)
			channels = bytes.decode_u16(body + 2)
			rate = bytes.decode_u32(body + 4)
			bits = bytes.decode_u16(body + 14)
		elif id == "data":
			data = bytes.slice(body, mini(body + size, bytes.size()))
		pos = body + size + (size & 1)
	if format != 1 or bits != 16 or data.is_empty():
		return null
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = channels == 2
	stream.data = data
	return stream


## 参考天凤的牌声质感：宽带瞬时敲击 + 少量实牌共振，不加混响，干、短、脆。
static func _click(seconds: float, base: float, decay: float, noise: float, seed: int, body := 0.0) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var buffer := _buffer(seconds)
	for i in buffer.size():
		var t := i / float(RATE)
		var attack := clampf(t / 0.001, 0.0, 1.0)
		var value := rng.randf_range(-1.0, 1.0) * exp(-t * 2400.0) * noise
		value += sin(TAU * base * t) * exp(-decay * t)
		value += 0.45 * sin(TAU * base * 1.8 * t) * exp(-decay * 1.45 * t)
		value += 0.22 * sin(TAU * base * 3.2 * t) * exp(-decay * 2.2 * t)
		value += sin(TAU * 270.0 * t) * exp(-90.0 * t) * body
		buffer[i] = value * attack
	return buffer


## 摸牌：短、轻、偏高频的一声“嗒”，尾音不到 0.1 秒，贴近天凤摸牌那种轻碰质感。
static func _draw_sound() -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var buffer := _buffer(0.1)
	for i in buffer.size():
		var t := i / float(RATE)
		var attack := clampf(t / 0.0008, 0.0, 1.0)
		var value := rng.randf_range(-1.0, 1.0) * exp(-t * 2200.0) * 0.45
		value += sin(TAU * 3600.0 * t) * exp(-t * 90.0)
		value += 0.4 * sin(TAU * 5400.0 * t) * exp(-t * 140.0)
		value += 0.13 * sin(TAU * 7600.0 * t) * exp(-t * 220.0)
		buffer[i] = value * attack
	return buffer


## 打牌：短促起音 + 低频“咚”的桌面共鸣，尾音拖到 0.4 秒，贴近天凤打牌的房间余响。
static func _discard_sound() -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 22
	var buffer := _buffer(0.42)
	for i in buffer.size():
		var t := i / float(RATE)
		var attack := clampf(t / 0.001, 0.0, 1.0)
		var value := rng.randf_range(-1.0, 1.0) * exp(-t * 950.0) * 0.5
		value += sin(TAU * 196.0 * t) * exp(-t * 13.0)
		value += 0.35 * sin(TAU * 98.0 * t) * exp(-t * 9.0)
		value += 0.4 * sin(TAU * 900.0 * t) * exp(-t * 35.0)
		buffer[i] = value * attack
	return buffer


static func _meld() -> PackedFloat32Array:
	var buffer := _buffer(0.32)
	var pitches := [1150.0, 1085.0, 1215.0]
	var gains := [1.0, 0.85, 0.95]
	for k in 3:
		_add(buffer, int(k * 0.052 * RATE), _tap(0.18, pitches[k], 112.0, 0.7, 0.35, 31 + k), gains[k] * 0.8)
	return buffer


static func _kan() -> PackedFloat32Array:
	var buffer := _buffer(0.4)
	_add(buffer, 0, _tap(0.3, 900.0, 70.0, 0.9, 0.9, 41))
	_add(buffer, int(0.06 * RATE), _tap(0.2, 1180.0, 120.0, 0.5, 0.3, 42), 0.55)
	return buffer


static func _riichi() -> PackedFloat32Array:
	var buffer := _buffer(0.2)
	_add(buffer, 0, _tap(0.14, 830.0, 140.0, 0.5, 0.5, 51))
	_add(buffer, int(0.045 * RATE), _tap(0.12, 910.0, 170.0, 0.4, 0.3, 52), 0.6)
	return buffer


static func _win() -> PackedFloat32Array:
	var buffer := _buffer(1.9)
	var partials := [
		[523.25, 1.0, 3.0], [784.0, 0.65, 3.4], [1046.5, 0.5, 3.8],
		[1568.0, 0.3, 4.6], [2093.0, 0.16, 5.4],
	]
	for i in buffer.size():
		var t := i / float(RATE)
		var attack := clampf(t / 0.012, 0.0, 1.0)
		var value := 0.0
		for partial in partials:
			value += partial[1] * sin(TAU * partial[0] * t) * exp(-partial[2] * t)
		value = value * attack + 0.22 * sin(TAU * 130.8 * t) * exp(-1.5 * t)
		buffer[i] = value * 0.55
	return buffer


static func _exhaust() -> PackedFloat32Array:
	var buffer := _buffer(1.0)
	for i in buffer.size():
		var t := i / float(RATE)
		var freq := 240.0 * exp(-1.4 * t) + 62.0
		buffer[i] = 0.5 * sin(TAU * freq * t) * exp(-2.2 * t) + 0.25 * sin(TAU * 96.0 * t) * exp(-6.0 * t)
	return buffer


static func _life_down() -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 61
	var buffer := _buffer(0.7)
	for i in buffer.size():
		var t := i / float(RATE)
		var freq := 320.0 * exp(-2.6 * t) + 55.0
		var value := 0.55 * sin(TAU * freq * t) * exp(-2.6 * t)
		value += 0.3 * sin(TAU * 70.0 * t) * exp(-7.0 * t)
		value += rng.randf_range(-1.0, 1.0) * 0.05 * exp(-20.0 * t)
		buffer[i] = value
	return buffer


static func _life_up() -> PackedFloat32Array:
	var buffer := _buffer(0.6)
	_add(buffer, 0, _bell(660.0, 0.5, 0.35))
	_add(buffer, int(0.09 * RATE), _bell(880.0, 0.45, 0.35), 0.8)
	return buffer


static func _wall() -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 71
	var buffer := _buffer(0.8)
	for k in 7:
		var at := int((0.03 + k * 0.085 + rng.randf_range(-0.02, 0.02)) * RATE)
		_add(buffer, at, _tap(0.13, 1100.0 + rng.randf_range(-120.0, 120.0), 130.0, 0.5, 0.2, 80 + k), 0.5)
	var noise := _buffer(0.5)
	for i in noise.size():
		var t := i / float(RATE)
		noise[i] = rng.randf_range(-1.0, 1.0) * sin(PI * t / 0.5) * 0.07
	_add(buffer, 0, noise)
	return buffer


## 理牌回退：八下不等间隔的轻碰，预生成的 tile_sort take 缺失时使用。
static func _sort() -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 75
	var buffer := _buffer(1.05)
	var at := 0.006
	for k in 8:
		_add(buffer, int(at * RATE), _tap(0.09, rng.randf_range(2500.0, 3100.0), 175.0, 0.55, 0.08, 90 + k), rng.randf_range(0.55, 0.85))
		at += rng.randf_range(0.075, 0.125)
	return buffer


## 8 秒可循环的地下室环境声：低沉气流 + 55 赫兹电流声，首尾交叉淡化避免爆音。
static func _ambient() -> AudioStreamWAV:
	var rate := AMBIENT_RATE
	var seconds := 8.0
	var fade := 0.5
	var total := int((seconds + fade) * rate)
	var rng := RandomNumberGenerator.new()
	rng.seed = 91
	var values := PackedFloat32Array()
	values.resize(total)
	var low := 0.0
	for i in total:
		var t := i / float(rate)
		low = lerpf(low, rng.randf_range(-1.0, 1.0), 0.012)
		var hum := 0.05 * sin(TAU * 55.0 * t) + 0.025 * sin(TAU * 110.0 * t)
		var swell := 0.65 + 0.35 * sin(TAU * 0.11 * t)
		values[i] = (low * 1.6 + hum) * swell
	var length := int(seconds * rate)
	var fade_samples := int(fade * rate)
	var out := values.slice(0, length)
	for i in fade_samples:
		var k := float(i) / fade_samples
		out[i] = lerpf(values[length + i], values[i], k)
	var stream := wav(out, rate)
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = length
	return stream


## 牌桌核心音效表。键名与 sfx.gd 的分贝设置一一对应。
static func library() -> Dictionary:
	return {
		"tile_select": wav(_click(0.06, 1600.0, 300.0, 0.2, 11)),
		"tile_discard": wav(_discard_sound()),
		"tile_draw": wav(_draw_sound()),
		"tile_sort": wav(_sort()),
		"meld": wav(_meld()),
		"kan": wav(_kan()),
		"riichi": wav(_riichi()),
		"win": wav(_win()),
		"exhaust": wav(_exhaust()),
		"life_down": wav(_life_down()),
		"life_up": wav(_life_up()),
		"wall": wav(_wall()),
		"ambient": _ambient(),
	}
