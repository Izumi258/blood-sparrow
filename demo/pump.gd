extends RefCounted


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
		var heart := sin(TAU*64*t)*exp(-beat*17)
		if beat > 0.15:
			heart += 0.58*sin(TAU*81*t)*exp(-(beat-0.15)*23)
		var motor := sin(TAU*112*t + 0.6*sin(31*t)) + 0.3*sin(TAU*336*t)
		water = 0.88*water + rng.randf_range(-0.22,0.22)
		var flow := water*(0.55 + 0.18*sin(47*t) + 0.23*sin(22*t))
		var gate := smoothstep(0,0.012,t)*smoothstep(0,0.1,duration-t)
		buffer[i] = gate*(heart + 0.14*motor + flow)
	return preload("res://audio/synth.gd").wav(buffer, RATE)
