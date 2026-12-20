extends CanvasLayer

# 时间为秒，距离为米，blur 是屏幕纹理的 mip 层级。
@export var pause := 0.68
@export var approach := 1.55
@export var return_time := 1.24
@export var hold := 0.58
@export var drain_base := 1.24
@export var per_unit := 0.21
@export var distance := 0.38
@export var push := 0.016
@export var drift := 0.00052
@export var shake := 0.00028
@export var blur := 3.2
@export var close_fov := 39.0

var camera: Camera3D
var backdrop: CanvasLayer
var home: Transform3D
var fov: float
var displays: Array
var meter
var hud: Control
var focus := ColorRect.new()
var fx := ShaderMaterial.new()
var pump := AudioStreamPlayer.new()
var timeline: Tween
var current
var active := false
var cinematic := false
var settled := false
var tension := 0.0
var pressure := 0.0
var clock := 0.0
var reveal: Control
var declared := [false, false]
var stamp := Label.new()
var strike: Tween
var vital := Label.new()
var impact := AudioStreamPlayer.new()
var finale := preload("res://demo/finale.gd").new()


func mount(desk, background: CanvasLayer) -> void:
	layer = 2
	backdrop = background
	camera = desk.camera
	home = camera.transform
	fov = camera.fov
	meter = desk.meter
	displays = meter.displays
	fx.shader = preload("res://demo/focus.gdshader")
	focus.material = fx
	focus.mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus.hide()
	add_child(focus)
	focus.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pump.bus = &"SFX"
	pump.volume_db = -6
	add_child(pump)
	impact.bus = &"SFX"
	impact.volume_db = -5
	impact.stream = preload("res://demo/pump.gd").thud()
	add_child(impact)
	add_child(finale)
	finale.mount(displays)
	for caption in [stamp, vital]:
		caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		caption.size = Vector2(300,110)
		caption.pivot_offset = caption.size/2
		caption.add_theme_font_size_override("font_size", 28)
		caption.add_theme_color_override("font_outline_color", Color("180e0b"))
		caption.add_theme_constant_override("outline_size", 7)
		caption.hide()
		add_child(caption)
	stamp.modulate = Color("ffd494")
	vital.position = Vector2(490,550)


func announce(seat: int, double: bool) -> void:
	if strike:
		strike.kill()
	stamp.theme = get_parent().theme
	stamp.text = "%s   ·   %s\n押注  100cc" % ["我方" if seat == 0 else "对手", "双立直" if double else "立直"]
	stamp.position = Vector2(312,336 if seat == 0 else 214)
	stamp.modulate.a = 1
	stamp.scale = Vector2.ONE * 1.35
	stamp.show()
	strike = create_tween()
	strike.tween_property(stamp,"scale",Vector2.ONE,0.15).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	strike.tween_interval(0.78)
	strike.tween_property(stamp,"modulate:a",0.0,0.28)
	strike.tween_callback(stamp.hide)


func _process(delta: float) -> void:
	if settled or cinematic:
		return
	pressure = move_toward(pressure, tension, delta * 0.32)
	clock += delta * (0.72 + 0.49 * pressure)
	var breath := sin(clock)
	var sway := Vector3(sin(clock * 0.61), breath * 0.48, breath - pressure)
	camera.position = home.origin + sway * drift * (1.0 + pressure)
	if get_parent().reduced_effects:
		camera.position = home.origin


func sync(game, v: Dictionary, controls: Control) -> void:
	hud = controls
	if current != game:
		if timeline:
			timeline.kill()
		current = game
		declared.fill(false)
		settled = false
		clock = 0.0
		pressure = 0.0
		restore()
	if settled:
		hud.visible = not active
		return
	tension = clampf((2000 - v.life.min()) / 3000.0 + (36 - v.remaining) / 108.0
		+ (0.25 if true in v.riichi else 0.0), 0.0, 1.0)
	var s: Dictionary = v.settlement
	if s.is_empty():
		finale.watch(v.life)
		for i in displays.size():
			if v.riichi[i] and not declared[i]:
				announce(i, v.double_riichi[i])
				declared[i] = true
			displays[i].sync(v.life[i], v.can_select)
		return
	clear_stamp()
	finale.reset()
	settled = true
	var seats := []
	for i in displays.size():
		if s.before[i] > s.after[i]:
			seats.append(i)
			displays[i].sync(s.before[i], true)
		else:
			displays[i].sync(s.after[i])
	if seats.is_empty() and v.result.is_empty():
		restore()
		return
	active = true
	hud.hide()
	timeline = create_tween()
	if v.result.is_empty():
		timeline.tween_interval(pause)
	else:
		reveal = preload("res://demo/win_reveal.gd").new()
		add_child(reveal)
		reveal.begin(self, v, timeline)
		timeline.tween_callback(clear_reveal)
	for seat in seats:
		var start := camera.transform if seat == seats.front() else home
		queue_shot(displays[seat],s.before[seat],s.after[seat],start,s if seat == seats.back() else {})
	timeline.tween_callback(restore)


func clear_reveal() -> void:
	if reveal != null:
		reveal.hide()
		reveal.queue_free()
		reveal = null


func clear_stamp() -> void:
	if strike:
		strike.kill()
	stamp.hide()


func restore() -> void:
	finale.reset()
	clear_stamp()
	clear_reveal()
	camera.transform = home
	backdrop.offset = Vector2.ZERO
	camera.fov = fov
	focus.hide()
	pump.stop()
	impact.stop()
	vital.hide()
	for display in displays:
		display.flow(0.0)
	active = false
	hud.show()


func queue_shot(display, before: int, after: int, start: Transform3D, last: Dictionary) -> void:
	var risk := 0.65 * (1.0 - after / 2000.0) + 0.35 * minf((before - after) / 1000.0, 1.0)
	var duration := drain_base + per_unit * (before - after) / 100.0
	var period := lerpf(0.84, 0.48, risk)
	var audio := preload("res://demo/pump.gd").sound(duration, period)
	timeline.tween_method(frame.bind(start, 0.0, risk), 0.0, 1.0, approach - 0.28 * risk)
	timeline.tween_callback(func():
		vital.theme = get_parent().theme
		vital.show()
		pump.stream = audio
		pump.play()
	)
	timeline.tween_method(draw_blood.bind(display, before, after, duration, period, risk), 0.0, 1.0, duration)
	timeline.tween_callback(display.sync.bind(after, true))
	timeline.tween_interval(hold + 0.40 * risk)
	timeline.tween_callback(vital.hide)
	if not last.is_empty() and last.outcome != &"continue":
		finale.enqueue(timeline,last,get_parent().duel.number,get_parent().theme)
	timeline.tween_method(frame.bind(home, 1.0, risk), 1.0, 0.0, return_time)


func draw_blood(t: float, display, before: int, after: int, duration: float, period: float, risk: float) -> void:
	var beat := fmod(t * duration, period)
	var pulse := preload("res://demo/pump.gd").heartbeat(beat)
	var ramp := smoothstep(0.0, 0.11, t) * smoothstep(0.0, 0.09, 1.0 - t)
	var level := lerpf(2000 - before, 2000 - after, smoothstep(0.06, 1.0, t))
	display.fill(level)
	display.flow(ramp * (0.76 + pulse * 0.55), t)
	var life := maxi(after,2000-floori(level))
	vital.text = "%s   +%d cc\n剩余生命   %04d   /   2000" % [display.name,before-after,life]
	vital.modulate = Color("ff674f") if life <= 300 else Color("ffdbab")
	vital.modulate.a = smoothstep(0,0.09,t)
	vital.scale = Vector2.ONE * (1.0 + 0.045*pulse*ramp)
	frame(1.0, home, smoothstep(0.0, 1.0, t), risk, pulse * ramp)


func frame(t: float, start: Transform3D, progress: float, risk: float, pulse := 0.0) -> void:
	var u := smoothstep(0.0, 1.0, t)
	var aim: Vector3 = meter.face.global_position
	var offset: Vector3 = meter.face.global_basis.z * (distance - push * (progress + risk)) + Vector3.UP * 0.036 * meter.SIZE
	var close := Transform3D(Basis.IDENTITY, aim + offset).looking_at(aim)
	camera.transform = start.interpolate_with(close, u)
	if not get_parent().reduced_effects:
		camera.position.y += shake * (0.4 + risk) * pulse
	else:
		pulse = 0.0
	camera.fov = lerpf(fov, close_fov, u)
	# 房间是二维布景，水平跟随转头，避免对手始终贴在表盘上方。
	backdrop.offset.x = -signf(meter.position.x) * u * 216
	focus.visible = t > 0
	var viewport := camera.get_viewport().get_visible_rect().size
	var center := camera.unproject_position(aim)
	var height := camera.unproject_position(aim - Vector3.UP * 0.084 * meter.SIZE).y - center.y
	fx.set_shader_parameter("center", center / viewport)
	fx.set_shader_parameter("radius", Vector2(2.6, 1.4) * height / viewport)
	fx.set_shader_parameter("amount", u)
	fx.set_shader_parameter("danger", u*risk*(0.22+0.36*pulse))
	fx.set_shader_parameter("blur", blur * (0.84 + 0.16 * progress + 0.08 * pulse))
