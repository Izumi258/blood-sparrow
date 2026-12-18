extends Control
## 立直交互层：候选牌黄光、可点击的点棒图案与 2D 抛棒动画。
## 常驻在界面最上层，不随 refresh() 重建，因此弹出、抛出和呼吸动画不会被打断或重复播放。

const STICK_AT := Vector2(1016, 618)
const STICK_SIZE := Vector2(64, 64)
const GOLD := Color("ffc966")
## 2D 抛棒从屏幕下沿飞向牌桌中央附近，落点避开手牌（y465）与上方牌河。
const FLY_FROM := Vector2(1064, 704)
const FLY_TO := Vector2(640, 402)
const FLY_CONTROL := Vector2(700, 470)

var table
var qualified := false
var armed := false
var use_3d := false
var clock := 0.0
var stick: Button
var popping: Tween
var fly_time := -1.0
var fly_tween: Tween
var landed := false
var retract_t := -1.0


class StickButton extends Button:
	var glow := 0.0

	func _init() -> void:
		name = "RiichiStick"
		tooltip_text = "立直：点击后从下方抛向场心，再点发黄光的牌"
		focus_mode = Control.FOCUS_NONE
		flat = true
		for state in ["normal", "hover", "pressed", "disabled", "focus"]:
			add_theme_stylebox_override(state, StyleBoxEmpty.new())

	func _draw() -> void:
		var center := size * 0.5
		# 柔和外发光，提示可点击；armed 后更亮。
		for i in 5:
			var pad := 5.0 + i * 4.5
			var alpha := (0.13 - i * 0.022) * (0.7 + glow * 0.5)
			draw_rect(Rect2(Vector2(-pad, -pad) + center, size + Vector2(pad, pad) * 2.0), Color(1.0, 0.78, 0.32, alpha), false, 2.0)
		# 半透明暗底，保证象牙棒在浅色桌布和三维桌面上都看得清。
		draw_circle(center, 26.0, Color(0.06, 0.04, 0.03, 0.42))
		draw_set_transform(center, -0.34, Vector2.ONE)
		# 1k 点棒：象牙棒身 + 中央一枚红点，圆角两端，带深色轮廓。
		var body := Rect2(Vector2(-30, -8), Vector2(60, 16))
		draw_rect(body, Color("f6ead9"))
		draw_rect(body, Color(0.22, 0.15, 0.10, 0.85), false, 1.5)
		draw_rect(Rect2(Vector2(-30, 4), Vector2(60, 4)), Color(0, 0, 0, 0.16))
		draw_circle(Vector2(0, 0), 4.2, Color("c0273a"))
		draw_circle(Vector2(0, 0), 4.2, Color(1, 0.85, 0.55, 0.25 + glow * 0.3), false, 2.0)
		draw_set_transform(Vector2.ZERO)


func bind(host) -> void:
	table = host
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if stick == null:
		stick = StickButton.new()
		stick.position = STICK_AT
		stick.size = STICK_SIZE
		stick.pressed.connect(_on_stick)
		add_child(stick)


func _on_stick() -> void:
	if table != null:
		table.arm_riichi()


## refresh() 每帧调用：只同步“是否具备立直资格”，不重建控件。
func sync(can_arm: bool, armed_now: bool) -> void:
	armed = armed_now
	if not can_arm:
		if qualified:
			qualified = false
			landed = false
			clear_fly()
		visible = false
		stick.visible = false
		return
	visible = true
	stick.visible = true
	stick.glow = 1.0 if armed_now else 0.0
	if not qualified:
		qualified = true
		_pop()
	queue_redraw()


## 首次获得立直资格：从下沿上滑并轻微回弹。
func _pop() -> void:
	if popping != null:
		popping.kill()
	var home := STICK_AT
	stick.position = home + Vector2(0, 34)
	stick.modulate.a = 0.0
	popping = create_tween().set_parallel(true)
	popping.tween_property(stick, "position", home, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	popping.tween_property(stick, "modulate:a", 1.0, 0.16)


func _process(delta: float) -> void:
	clock += delta
	if stick != null and stick.visible:
		var breath := 0.92 + 0.08 * sin(clock * 2.4)
		stick.modulate = Color(1, 1, 1, stick.modulate.a) * Color(breath, breath, breath, 1)
		stick.queue_redraw()
	if fly_time >= 0.0 and not use_3d and retract_t < 0.0:
		advance_fly(delta)
	queue_redraw()


## 点棒后立刻抛出：3D 由 demo/table.gd 用真实点棒；二维在这里画一根飞行中的棒。
func throw_stick() -> void:
	if use_3d:
		return
	clear_fly()
	fly_time = 0.0
	landed = false


func retract_stick() -> void:
	if use_3d:
		return
	if fly_time < 0.0:
		return
	if fly_tween != null:
		fly_tween.kill()
	retract_t = 1.0
	fly_tween = create_tween()
	fly_tween.tween_method(func(t: float):
		retract_t = t
		queue_redraw(), 1.0, 0.0, 0.22).set_ease(Tween.EASE_IN)
	fly_tween.tween_callback(clear_fly)


func clear_fly() -> void:
	if fly_tween != null:
		fly_tween.kill()
		fly_tween = null
	fly_time = -1.0
	landed = false
	retract_t = -1.0
	queue_redraw()


func advance_fly(delta: float) -> void:
	if landed:
		return
	fly_time = minf(fly_time + delta / 0.52, 1.0)
	if fly_time >= 1.0:
		landed = true


## 供测试读取：当前飞行进度；-1 表示没有 2D 抛棒。
func fly_progress() -> float:
	return fly_time


func _draw() -> void:
	# 候选牌黄光：读取 layer 中带 meta 的实体按钮，layer 重建后自然跟随。
	if table != null and table.layer != null and qualified:
		var pulse := 0.72 + 0.28 * sin(clock * 3.6)
		for node in table.layer.get_children():
			if not (node is Control) or not node.get_meta("riichi_candidate", false) or not node.visible:
				continue
			var rect: Rect2 = (node as Control).get_global_rect()
			# 极淡暖黄罩染，提升三维斜牌上的辨识度，不遮字形也不压过赤五。
			draw_rect(rect, Color(1.0, 0.80, 0.28, 0.10 + 0.05 * pulse))
			for i in 4:
				var pad := 2.5 + i * 4.0
				draw_rect(rect.grow(pad), Color(1.0, 0.74, 0.20, (0.40 - i * 0.09) * pulse), false, 2.0)
			draw_rect(rect.grow(3.0), Color(1.0, 0.83, 0.32, 0.85 + 0.15 * pulse), false, 4.0)
	if fly_time >= 0.0 and not use_3d:
		var t := clampf(fly_time, 0.0, 1.0)
		var alpha := 1.0
		var from := FLY_FROM
		var to := FLY_TO
		# 收回时沿同一条抛物线倒放并淡出。
		if retract_t >= 0.0:
			t = 1.0 - clampf(retract_t, 0.0, 1.0)
			alpha = clampf(retract_t, 0.0, 1.0)
		var at := from.lerp(FLY_CONTROL, t).lerp(FLY_CONTROL.lerp(to, t), t)
		var angle := t * TAU * 1.5
		draw_set_transform(at, angle, Vector2.ONE)
		draw_rect(Rect2(Vector2(-30, -6), Vector2(60, 12)), Color(0.94, 0.89, 0.82, alpha))
		draw_circle(Vector2.ZERO, 3.2, Color(0.75, 0.15, 0.22, alpha))
		draw_set_transform(Vector2.ZERO)
