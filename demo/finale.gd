extends Control

const Pump = preload("res://demo/pump.gd")
const DURATION := 3.1
const TITLES := {&"win":"胜  利", &"loss":"败  北", &"tie":"平  局"}
const INKS := {&"win":"ffda91", &"loss":"ff7059", &"tie":"bcced0"}
var jars: Array
var normal := []
var life := [12,12]
var beat := 0.0
var sound := AudioStreamPlayer.new()
var heart: AudioStreamWAV
var vignette := GradientTexture2D.new()
var outcome := &""
var elapsed := 0.0
var record := ""


func mount(reservoirs: Array) -> void:
	jars = reservoirs
	for jar in jars:
		normal.append([jar.led.modulate,jar.liquid.material_override.albedo_color])
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vignette.fill = GradientTexture2D.FILL_RADIAL
	vignette.fill_from = Vector2(0.5,0.5)
	vignette.fill_to = Vector2(1,1)
	vignette.gradient = Gradient.new()
	vignette.gradient.offsets = PackedFloat32Array([0.47,0.78,1.0])
	vignette.gradient.colors = PackedColorArray([Color("44000000"),Color("54000066"),Color("320000ef")])
	sound.bus = &"SFX"
	add_child(sound)
	heart = Pump.last_note(&"")
	reset()


func reset() -> void:
	sound.stop()
	hide()
	set_process(false)
	life = [12,12]
	outcome = &""
	beat = 0
	for i in jars.size():
		jars[i].led.modulate = normal[i][0]
		jars[i].liquid.material_override.albedo_color = normal[i][1]


func watch(values: Array) -> void:
	if life == values:
		return
	reset()
	life = values.duplicate()
	if life.min() <= 3:
		visible = life[0] <= 3
		set_process(true)
		sound.stream = heart
		beat = 1.0


func _process(delta: float) -> void:
	beat += delta
	if beat >= 0.48 + 0.12*(life[0] if visible else life[1]):
		beat = 0
		if life[0] <= 3:
			sound.volume_db = -10 - 2*life[0]
			sound.play()
	var pulse := Pump.heartbeat(beat)
	for i in jars.size():
		if life[i] <= 3:
			jars[i].led.modulate = normal[i][0].lerp(Color("fff5c4"),pulse)
			jars[i].liquid.material_override.albedo_color = normal[i][1].lerp(Color("ff3021"),pulse)
	if visible:
		modulate.a = 0.0 if get_parent().get_parent().reduced_effects else (0.54 + 0.39*pulse) * (1.12 - 0.17*life[0])


# 只在最后一个抽血镜头排入终幕，双方同时归零时不提前宣布胜负。
func enqueue(timeline: Tween, settlement: Dictionary, number: int, font_theme: Theme) -> void:
	var note := Pump.last_note(settlement.outcome)
	timeline.tween_callback(func():
		theme = font_theme
		outcome = settlement.outcome
		record = "共 %d 局    /    剩余生命    我方  %02d     对手  %02d" % [number,settlement.after[0],settlement.after[1]]
		sound.volume_db = -5
		sound.stream = note
		sound.play()
		show()
	)
	timeline.tween_method(sample,0.0,DURATION,DURATION)
	timeline.tween_callback(reset)


func sample(t: float) -> void:
	elapsed = t
	modulate.a = smoothstep(0,0.35,t) * (1.0-smoothstep(DURATION-0.48,DURATION,t))
	queue_redraw()


func _draw() -> void:
	if outcome == &"":
		draw_texture_rect(vignette,Rect2(Vector2.ZERO,size),false)
		return
	var ink := Color(INKS[outcome])
	var rise := smoothstep(0.58,1.04,elapsed)
	draw_rect(Rect2(Vector2.ZERO,size),Color(0.018,0.013,0.012,0.54+0.36*rise))
	# 最后一次心跳归于直线。平局时两条脉搏同时消失。
	var trace := PackedVector2Array([Vector2(0,0),Vector2(104,0),Vector2(114,-7),
		Vector2(125,0),Vector2(149,0),Vector2(157,13),Vector2(169,-45),
		Vector2(181,25),Vector2(192,0),Vector2(231,0),Vector2(245,-6),Vector2(258,0),Vector2(580,0)])
	var head := 580*clampf(elapsed/0.92,0,1)
	for side in ([-1,1] if outcome == &"tie" else [1]):
		var origin := Vector2(350,386+side*(6 if outcome == &"tie" else 0))
		for i in range(1,trace.size()):
			var a := trace[i-1]
			var b := trace[i]
			if a.x >= head:
				break
			b = a.lerp(b,minf(1,(head-a.x)/(b.x-a.x)))
			var factor := Vector2(1,side*(1-rise))
			draw_line(origin+a*factor,origin+b*factor,Color(ink,0.95-0.55*rise),2,true)
	var font := get_theme_default_font()
	draw_string(font,Vector2(0,340+16*(1-rise)),TITLES[outcome],HORIZONTAL_ALIGNMENT_CENTER,size.x,78,Color(ink,rise))
	draw_string(font,Vector2(0,440),record,HORIZONTAL_ALIGNMENT_CENTER,size.x,23,Color(Color("eee0c1"),rise))
