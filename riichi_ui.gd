extends Control
## 立直交互层：底部居中的横置立直棒 + 候选牌黄光。
## 常驻最上层，不随 refresh() 重建；升起→悬停→蓄势→抛出→落定是一条连续状态链。
## 二维由本层自己画同一根棒完成飞行；三维在提交那一拍把屏幕位置交接给 demo/desk.gd 的真实点棒。

const CENTER := Vector2(640, 656)
const BODY := Vector2(140, 56)
const STICK_LEN := 118.0
const Stick = preload("res://demo/stick.gd")
## 2D 落点收进我方立直注展示区（场记牌右侧的立直注位）。
const FLY_TO := Vector2(581, 419)
const FLY_CONTROL := Vector2(640, 470)
const GOLD := Color("ffc966")

var table
var phase := "off"
var use_3d := false
var clock := 0.0
var stick: Button
var rise: Tween
var pose: Tween
var fly_t := -1.0
var fly_tween: Tween
var fly_from := Vector2.ZERO
var fly_angle0 := 0.0
var landed := false


class StickButton extends Button:
	func _init() -> void:
		name = "RiichiStick"
		tooltip_text = "立直：点击立直棒，再点发黄光的牌；右键或 Esc 取消"
		focus_mode = Control.FOCUS_NONE
		flat = true
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		for state in ["normal", "hover", "pressed", "disabled", "focus"]:
			add_theme_stylebox_override(state, StyleBoxEmpty.new())

	var preview := SubViewport.new()

	func _ready() -> void:
		# 同一份千点棒模型只渲染一次，升起和蓄势沿用按钮动画。
		preview.own_world_3d = true
		preview.transparent_bg = true
		preview.size = Vector2i(BODY * 3)
		preview.render_target_update_mode = SubViewport.UPDATE_ONCE
		add_child(preview)
		preview.add_child(Stick.new())
		var camera := Camera3D.new()
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.keep_aspect = Camera3D.KEEP_WIDTH
		camera.size = Stick.LENGTH * BODY.x / STICK_LEN
		var environment := Environment.new()
		environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		environment.ambient_light_color = Color("fff4df")
		environment.ambient_light_energy = 0.78
		camera.environment = environment
		preview.add_child(camera)
		camera.look_at_from_position(Vector3(0,0.2,0.085),Vector3.ZERO)
		var light := DirectionalLight3D.new()
		light.rotation_degrees = Vector3(-63,-25,0)
		preview.add_child(light)

	func _draw() -> void:
		var center := size * 0.5
		# 细阴影，让横置棒有轻微厚度，不套矩形底板。
		draw_set_transform(center + Vector2(0, 11), 0.0, Vector2(1.0, 0.28))
		draw_circle(Vector2.ZERO, 60.0, Color(0, 0, 0, 0.30))
		draw_set_transform(Vector2.ZERO)
		draw_texture_rect(preview.get_texture(),Rect2(Vector2.ZERO,size),false)


func bind(host) -> void:
	table = host
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if stick == null:
		stick = StickButton.new()
		stick.size = BODY
		stick.pivot_offset = BODY * 0.5
		stick.position = CENTER - BODY * 0.5
		stick.pressed.connect(_on_stick)
		stick.mouse_entered.connect(_hover.bind(true))
		stick.mouse_exited.connect(_hover.bind(false))
		add_child(stick)
	stick.visible = false
	set_meta("riichi_offer_phase", phase)


func _on_stick() -> void:
	if table != null:
		table.arm_riichi()


func _hover(on: bool) -> void:
	if phase != "offer":
		return
	_set_lift(4.0 if on else 0.0, 0.0)


func _set_lift(up: float, tilt: float) -> void:
	if pose != null:
		pose.kill()
	pose = create_tween().set_parallel(true)
	pose.tween_property(stick, "position", CENTER - BODY * 0.5 + Vector2(0, -up), 0.16).set_trans(Tween.TRANS_SINE)
	pose.tween_property(stick, "rotation", tilt, 0.16).set_trans(Tween.TRANS_SINE)


## refresh() 每帧同步资格。飞行或已落定的棒不因资格消失被清掉。
func sync(can_arm: bool, _armed: bool) -> void:
	if not can_arm:
		if phase in ["offer", "armed"]:
			retract_down()
		stick.visible = phase in ["offer", "armed", "retracting"]
		set_meta("riichi_offer_phase", phase)
		return
	if phase in ["off", "retracting"]:
		_rise()
	stick.visible = phase in ["offer", "armed"]
	set_meta("riichi_offer_phase", phase)


## 首次可立直：从屏幕下沿升入底部居中，只播一次。
func _rise() -> void:
	phase = "offer"
	landed = false
	if rise != null:
		rise.kill()
	stick.visible = true
	stick.rotation = 0.0
	stick.position = Vector2(CENTER.x - BODY.x * 0.5, 726.0)
	stick.modulate.a = 0.0
	rise = create_tween().set_parallel(true)
	rise.tween_property(stick, "position", CENTER - BODY * 0.5, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	rise.tween_property(stick, "modulate:a", 1.0, 0.22)


## 点击立直棒：只蓄势，不抛出、不改规则。
func set_armed(on: bool) -> void:
	if on:
		if phase != "offer":
			return
		phase = "armed"
		_set_lift(10.0, -0.10)
	else:
		if phase != "armed":
			return
		phase = "offer"
		_set_lift(0.0, 0.0)
	set_meta("riichi_offer_phase", phase)
	queue_redraw()


## 点黄光牌提交立直：同一根棒从当前姿态起飞。
func begin_throw() -> void:
	if phase not in ["offer", "armed"]:
		return
	fly_from = stick.position + BODY * 0.5
	fly_angle0 = stick.rotation
	phase = "flying"
	landed = false
	set_meta("riichi_offer_phase", phase)
	if use_3d:
		# 三维由真实点棒接管；本层只保留阶段，不再画二维飞行棒。
		stick.visible = false
		if fly_tween != null:
			fly_tween.kill()
		fly_tween = create_tween()
		fly_tween.tween_interval(0.55)
		fly_tween.tween_callback(func():
			phase = "landed"
			set_meta("riichi_offer_phase", phase))
		return
	stick.visible = false
	fly_t = 0.0
	if fly_tween != null:
		fly_tween.kill()
	fly_tween = create_tween()
	fly_tween.tween_method(func(t: float):
		fly_t = t
		queue_redraw(), 0.0, 1.0, 0.45).set_trans(Tween.TRANS_SINE)
	fly_tween.tween_callback(func():
		landed = true
		phase = "landed"
		set_meta("riichi_offer_phase", phase)
		queue_redraw())


## 点了非黄光牌：不抛棒，立直棒缩回屏幕下方。
func retract_down() -> void:
	if phase in ["off", "flying", "landed"]:
		return
	phase = "retracting"
	set_meta("riichi_offer_phase", phase)
	if pose != null:
		pose.kill()
	pose = create_tween().set_parallel(true)
	pose.tween_property(stick, "position", Vector2(CENTER.x - BODY.x * 0.5, 742.0), 0.22).set_trans(Tween.TRANS_SINE)
	pose.tween_property(stick, "modulate:a", 0.0, 0.20)
	pose.chain().tween_callback(func():
		phase = "off"
		stick.visible = false
		set_meta("riichi_offer_phase", phase))


func reset_all() -> void:
	for tween in [rise, pose, fly_tween]:
		if tween != null:
			tween.kill()
	phase = "off"
	landed = false
	fly_t = -1.0
	stick.visible = false
	stick.modulate.a = 1.0
	set_meta("riichi_offer_phase", phase)
	queue_redraw()


func _process(delta: float) -> void:
	clock += delta
	if stick != null and stick.visible:
		stick.queue_redraw()
	queue_redraw()


## 二维黄光：沿圆角牌形的暖黄描边，向牌面内侧柔和衰减；轮廓外只留 1.5px 贴边光。
func _paint_glow(rect: Rect2) -> void:
	var pulse := 0.72 + 0.28 * sin(clock * TAU / 1.5)
	var boost := 1.25 if phase == "armed" else 1.0
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0, 0, 0, 0)
	box.set_corner_radius_all(6)
	box.anti_aliasing = true
	for i in 5:
		var b := StyleBoxFlat.new()
		b.bg_color = Color(0, 0, 0, 0)
		b.set_corner_radius_all(6)
		b.anti_aliasing = true
		b.set_border_width_all(2)
		b.border_color = Color(1.0, 0.78, 0.30, (0.42 - i * 0.075) * pulse * boost)
		draw_style_box(b, rect.grow(-1.0 - i * 2.4))
	box.set_border_width_all(2)
	box.border_color = Color(1.0, 0.85, 0.42, 0.85 * pulse * boost)
	draw_style_box(box, rect.grow(1.0))


func _draw() -> void:
	if table != null and table.layer != null and phase in ["offer", "armed"] and not use_3d:
		for node in table.layer.get_children():
			if not (node is Control) or not node.get_meta("riichi_candidate", false) or not node.visible:
				continue
			_paint_glow((node as Control).get_global_rect())
	if use_3d:
		return
	if fly_t >= 0.0 or landed:
		var t := clampf(fly_t, 0.0, 1.0)
		var at := FLY_TO if landed else fly_from.lerp(FLY_CONTROL, t).lerp(FLY_CONTROL.lerp(FLY_TO, t), t)
		var angle := fly_angle0 if landed else fly_angle0 + t * TAU * 1.25
		var scale := Vector2.ONE * (0.86 if landed else 1.0)
		draw_set_transform(at, angle, scale)
		draw_rect(Rect2(Vector2(-59, -7.5), Vector2(118, 15)), Color("f6ead9"))
		draw_rect(Rect2(Vector2(-59, 2.5), Vector2(118, 5)), Color(0.62, 0.52, 0.40, 0.55))
		draw_rect(Rect2(Vector2(-59, -7.5), Vector2(118, 15)), Color(0.24, 0.18, 0.12, 0.8), false, 1.0)
		draw_circle(Vector2.ZERO, 4.6, Color("c0273a"))
		draw_set_transform(Vector2.ZERO)
