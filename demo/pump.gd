extends RefCounted


# 濒死双心音。终局只保留最后一拍，随后按胜负奏出不同余音。
static func last_note(outcome: StringName) -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	samples.resize(8000 if outcome == &"" else 44800)
	var hz := 220.0 if outcome == &"win" else (82.4 if outcome == &"loss" else 146.8)
	for i in samples.size():
		var t := i/16000.0
		var body := sin(TAU*68*t) + 0.35*sin(TAU*136*t)
		var value := body * (heartbeat(t) if outcome == &"" else exp(-t*12))
		if t > 0.58:
			var u := t-0.58
			var bell := sin(TAU*hz*u) + 0.48*sin(TAU*hz*2.01*u)
			value += bell * smoothstep(0,0.012,u)*exp(-1.8*u)*smoothstep(0,0.22,2.8-t)
		samples[i] = value
	return preload("res://audio/synth.gd").wav(samples,16000)


static func heartbeat(beat: float) -> float:
	var second := maxf(beat-0.15,0.0)
	return exp(-beat*17) + 0.58*smoothstep(0,0.005,second)*exp(-second*23)


# 推牌落桌的低频共鸣，给牌面碰撞声留出高频。
static func thud() -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	samples.resize(8000)
	for i in samples.size():
		var t := i / 16000.0
		var body := sin(TAU*(52*t + 1.8*(1.0-exp(-32*t))))
		samples[i] = smoothstep(0,0.004,t)*exp(-11*t)*(body + 0.38*sin(TAU*122*t))
	return preload("res://audio/synth.gd").wav(samples,16000)


# 电机、液流与双心音共用采样时钟，节拍与镜头使用同一个周期。
static func sound(duration: float, period: float) -> AudioStreamWAV:
	const RATE := 16000
	var rng := RandomNumberGenerator.new()
	rng.seed = 53
	var buffer := PackedFloat32Array()
	buffer.resize(int(duration * RATE))
	var water := 0.0
	for i in buffer.size():
		var t := i / float(RATE)
		var beat := fmod(t, period)
		var heart := sin(TAU*64*beat)*heartbeat(beat)
		var motor := sin(TAU*112*t + 0.6*sin(31*t)) + 0.3*sin(TAU*336*t)
		water = 0.88*water + rng.randf_range(-0.22,0.22)
		var flow := water*(0.55 + 0.18*sin(47*t) + 0.23*sin(22*t))
		var gate := smoothstep(0,0.012,t)*smoothstep(0,0.1,duration-t)
		var stop := maxf(0,t-duration+0.115)
		var valve := exp(-stop*46)*(sin(TAU*410*stop)+0.45*sin(TAU*971*stop))
		buffer[i] = gate*(heart + 0.14*motor + flow + 0.48*valve)
	return preload("res://audio/synth.gd").wav(buffer, RATE)
