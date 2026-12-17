extends Node3D

## 手部动作观察实验室：分段演示起牌、封存、理牌、加杠待抢和道具操作。
## 所有动作都按时间轴重算，因此可以暂停、拖动和逐段跳转。
const HandRig = preload("res://demo/hand_rig.gd")
const Tile28 = preload("res://assets/models/mahjong/tile28.gd")
const Stick = preload("res://demo/stick.gd")

const GOLD := Color("ebc68a")
const TEXT := Color("e8ebdd")
const MUTED := Color("9fbeb5")
const RED := Color("a83b32")
const GREEN := Color("74c394")
const PITCH := 0.0225
const ROW_Y := 0.014
const ROW_Z := 0.19
const WALL_Z := -0.27
const SEAL_POS := Vector3(-0.305, 0.00825, 0.125)
const MELD_POS := Vector3(0.205, 0.014, 0.06)
const KAN_POS := Vector3(0.205 + 2*PITCH, 0.030, 0.06)
const ITEM_POS := Vector3(0.30, 0.009, 0.205)
const CLAIM_POS := Vector3(0.06, 0.00825, -0.06)
const CLAIM_MELD := Vector3(MELD_POS.x + 3*PITCH, MELD_POS.y, MELD_POS.z)
const RIVER_POS := Vector3(0.10, 0.00825, 0.06)
const DISCARD_POS := Vector3(0.0, 0.00825, 0.06)
const STICK_TRAY := Vector3(0.34, 0.004, 0.12)
const STICK_POS := Vector3(0.10, 0.004, 0.02)
const IDLE_R := Vector3(0.34, 0.10, 0.48)
const IDLE_L := Vector3(-0.34, 0.10, 0.48)

var hands := []
var row := []
var wall := []
var sealed := []
var meld := []
var drawn: Node3D
var kan_tile: Node3D
var kan_still: Node3D
var item: Node3D
var claim_tile: Node3D
var claim_base := Transform3D.IDENTITY
var stick: Node3D
var stick_base := Transform3D.IDENTITY
var tiles_root := Node3D.new()
var labels := {}
var markers := []
var tile_markers := []
var camera: Camera3D
var ui := CanvasLayer.new()
var panel: Panel
var slider: HSlider
var time_label: Label
var info_label: Label
var detail_label: Label
var play_button: Button
var grip_check: CheckBox
var segment_buttons := []
var close_cam: Camera3D
var close_target: Node3D
var close_label: Label
var inset_panel: Panel
var font: SystemFont

var segments := []
var total := 0.0
var time := 0.0
var playing := true
var speed := 1.0
var loop := true
var show_grip := true
var syncing := false


func _ready() -> void:
	DisplayServer.window_set_title("死和 · 手部动作观察")
	font = SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "SimHei"])
	_build_room()
	tiles_root.name = "Tiles"
	add_child(tiles_root)
	_build_tiles()
	_build_hands()
	_build_labels()
	_build_ui()
	var at := 0.0
	for def in [["起牌", &"deal", 5.0], ["封存", &"seal", 4.2], ["理牌", &"sort", 3.2], ["加杠待抢", &"kan", 3.8], ["道具操作", &"item", 3.0], ["鸣牌取牌", &"claim", 4.0], ["立直横摆", &"riichi", 3.6], ["立直点棒", &"stick", 3.2], ["出牌", &"discard", 3.2]]:
		segments.append({"name": def[0], "key": def[1], "dur": def[2], "start": at})
		at += def[2]
	total = at
	slider.max_value = total
	apply(0.0)


func _build_room() -> void:
	get_viewport().msaa_3d = Viewport.MSAA_4X
	camera = Camera3D.new()
	add_child(camera)
	camera.position = Vector3(0.04, 0.52, 0.72)
	camera.look_at(Vector3(0.0, 0.0, 0.03))
	camera.fov = 45
	camera.near = 0.01
	camera.current = true
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("080e10")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c5dce3")
	env.ambient_light_energy = 0.48
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-62, -29, 0)
	light.light_color = Color("fff0d6")
	light.light_energy = 0.7
	light.shadow_enabled = true
	add_child(light)
	var spot := SpotLight3D.new()
	add_child(spot)
	spot.position = Vector3(0.1, 0.7, 0.35)
	spot.look_at(Vector3(0, 0, 0.02))
	spot.light_color = Color("ffe2b8")
	spot.light_energy = 2.2
	spot.spot_angle = 50
	spot.spot_range = 2.0
	_box(Vector3(0, -0.012, 0), Vector3(0.94, 0.024, 0.94), Color("14443f"))
	_box(Vector3(0, -0.034, 0), Vector3(1.02, 0.044, 1.02), Color("392a22"))
	_box(Vector3(-0.305, 0.0015, 0.175), Vector3(0.062, 0.002, 0.145), Color("0b302c"))
	_box(Vector3(0.228, 0.0015, 0.06), Vector3(0.095, 0.002, 0.042), Color("0b302c"))
	_box(Vector3(0.30, 0.0015, 0.205), Vector3(0.070, 0.002, 0.090), Color("0b302c"))
	_box(Vector3(CLAIM_POS.x, 0.0015, CLAIM_POS.z), Vector3(0.080, 0.002, 0.050), Color("0b302c"))
	_box(Vector3(0.05, 0.0015, RIVER_POS.z), Vector3(0.180, 0.002, 0.060), Color("0b302c"))
	_box(Vector3(STICK_POS.x, 0.0015, STICK_POS.z), Vector3(0.100, 0.002, 0.022), Color("0b302c"))
	_box(Vector3(STICK_TRAY.x, 0.0015, STICK_TRAY.z), Vector3(0.080, 0.002, 0.050), Color("0b302c"))
	var edge := Color("bc8950")
	_box(Vector3(0, 0.001, 0.468), Vector3(0.94, 0.002, 0.004), edge)
	_box(Vector3(0, 0.001, -0.468), Vector3(0.94, 0.002, 0.004), edge)
	_box(Vector3(0.468, 0.001, 0), Vector3(0.004, 0.002, 0.94), edge)
	_box(Vector3(-0.468, 0.001, 0), Vector3(0.004, 0.002, 0.94), edge)


func _box(at: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.position = at
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.86
	node.material_override = mat
	add_child(node)
	return node


func _tile(id: int) -> Node3D:
	var root := Node3D.new()
	var model := Tile28.new(id)
	model.position.y = -0.014
	root.add_child(model)
	tiles_root.add_child(root)
	return root


func _upright(x: float, z: float, y := ROW_Y) -> Transform3D:
	return Transform3D(Basis(), Vector3(x, y, z))


func _flat(x: float, z: float, down := false, y := 0.00825) -> Transform3D:
	return Transform3D(Basis(Vector3.RIGHT, PI/2 if down else -PI/2), Vector3(x, y, z))


func _build_tiles() -> void:
	var row_ids := [0, 4, 8, 12, 16, 20, 24, 28, 32, 36, 40, 44, 48]
	for i in 13:
		var node := _tile(row_ids[i])
		row.append({"node": node, "base": _upright((i-6)*PITCH, ROW_Z), "id": row_ids[i]})
	for i in 4:
		var node := _tile(52 + i*4)
		wall.append({"node": node, "base": _upright((i-1.5)*PITCH, WALL_Z), "id": 52 + i*4})
	for i in 4:
		var node := _tile(60 + i*4)
		sealed.append({"node": node, "base": _flat(SEAL_POS.x, SEAL_POS.z + i*0.032, true), "id": 60 + i*4})
	for i in 3:
		var node := _tile(8 + i)
		meld.append({"node": node, "base": _upright(MELD_POS.x + i*PITCH, MELD_POS.z), "id": 8 + i})
	drawn = _tile(12)
	kan_tile = _tile(11)
	kan_still = _tile(11)
	kan_still.get_child(0).set_tile(11)
	item = Node3D.new()
	tiles_root.add_child(item)
	var card := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.052, 0.007, 0.072)
	card.mesh = box
	var card_mat := StandardMaterial3D.new()
	card_mat.albedo_color = Color("d8cba8")
	card.material_override = card_mat
	item.add_child(card)
	var band := MeshInstance3D.new()
	var band_mesh := BoxMesh.new()
	band_mesh.size = Vector3(0.058, 0.008, 0.018)
	band.mesh = band_mesh
	var band_mat := StandardMaterial3D.new()
	band_mat.albedo_color = Color("a83b32")
	band.material_override = band_mat
	band.position = Vector3(0, 0.001, 0)
	item.add_child(band)
	claim_tile = _tile(36)
	claim_base = _flat(CLAIM_POS.x, CLAIM_POS.z, false, CLAIM_POS.y)
	claim_tile.visible = false
	stick = Stick.new()
	tiles_root.add_child(stick)
	stick.rest_at(STICK_TRAY, 0.0)
	stick_base = stick.transform
	stick.visible = false


func _build_hands() -> void:
	var right := HandRig.new()
	right.name = "RightHand"
	add_child(right)
	right.setup(true, Color("7b8179"), 1.0)
	hands.append(right)
	var left := HandRig.new()
	left.name = "LeftHand"
	add_child(left)
	left.setup(false, Color("7b8179"), 1.0)
	hands.append(left)
	for hand in hands:
		var marker := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.0035
		sphere.height = 0.007
		marker.mesh = sphere
		var mat := StandardMaterial3D.new()
		mat.albedo_color = GREEN
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.no_depth_test = true
		marker.material_override = mat
		marker.visible = false
		add_child(marker)
		markers.append(marker)
		var tile_marker := MeshInstance3D.new()
		var tile_sphere := SphereMesh.new()
		tile_sphere.radius = 0.005
		tile_sphere.height = 0.010
		tile_marker.mesh = tile_sphere
		var tile_mat := StandardMaterial3D.new()
		tile_mat.albedo_color = Color("e06b3c")
		tile_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		tile_mat.no_depth_test = true
		tile_marker.material_override = tile_mat
		tile_marker.visible = false
		add_child(tile_marker)
		tile_markers.append(tile_marker)


func _build_labels() -> void:
	for i in 4:
		labels["seal%d" % i] = _text_label("封", Vector3((9+i-6)*PITCH, 0.045, ROW_Z), 44, GOLD)
	labels["sort"] = _text_label("理牌", Vector3(0.16, 0.050, ROW_Z), 40, GOLD)
	labels["wait"] = _text_label("待抢", MELD_POS + Vector3(PITCH*2, 0.140, 0.120), 40, RED)
	labels["kan"] = _text_label("杠成立", MELD_POS + Vector3(PITCH, 0.150, 0.120), 40, GOLD)
	labels["item"] = _text_label("绷带", ITEM_POS + Vector3(0, 0.035, -0.02), 36, GOLD)
	labels["use"] = _text_label("恢复 1 点", Vector3(0.02, 0.130, 0.180), 32, GREEN)
	labels["zone_seal"] = _text_label("封存槽", Vector3(-0.305, 0.030, 0.285), 26, MUTED)
	labels["zone_row"] = _text_label("手牌", Vector3(-0.02, 0.030, 0.285), 26, MUTED)
	labels["zone_meld"] = _text_label("碰牌 / 道具", Vector3(0.285, 0.030, 0.285), 26, MUTED)
	labels["zone_opp"] = _text_label("对手弃牌", Vector3(CLAIM_POS.x - 0.085, 0.030, CLAIM_POS.z), 22, MUTED)
	labels["zone_river"] = _text_label("牌河", Vector3(RIVER_POS.x + 0.085, 0.030, RIVER_POS.z), 22, MUTED)
	labels["zone_stick"] = _text_label("立直棒", Vector3(STICK_POS.x - 0.085, 0.030, STICK_POS.z), 22, MUTED)
	labels["claim"] = _text_label("碰", Vector3(CLAIM_MELD.x, 0.060, CLAIM_MELD.z), 32, GOLD)
	labels["riichi"] = _text_label("立直", Vector3(RIVER_POS.x, 0.075, RIVER_POS.z + 0.030), 32, RED)
	labels["discard"] = _text_label("出牌", Vector3(DISCARD_POS.x, 0.075, DISCARD_POS.z + 0.030), 32, Color("e8dcc0"))
	labels["stick"] = _text_label("点棒", Vector3(STICK_POS.x, 0.065, STICK_POS.z), 26, GOLD)


func _text_label(text: String, at: Vector3, size: int, color: Color) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font = font
	label.font_size = size
	label.pixel_size = 0.0007
	label.modulate = color
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.layers = 2
	label.position = at
	label.visible = false
	add_child(label)
	return label


func _style(bg: Color, border: Color, width := 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(3)
	s.content_margin_left = 6
	s.content_margin_right = 6
	s.content_margin_top = 2
	s.content_margin_bottom = 2
	return s


func _button(text: String, at: Vector2, size: Vector2, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.position = at
	b.size = size
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 13)
	b.add_theme_stylebox_override("normal", _style(Color("241b15"), Color("7a5b3a")))
	b.add_theme_stylebox_override("hover", _style(Color("3a2a1d"), GOLD))
	b.add_theme_stylebox_override("pressed", _style(Color("4a3320"), GOLD))
	b.pressed.connect(action)
	panel.add_child(b)
	return b


func _label(text: String, at: Vector2, size: Vector2, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.position = at
	l.size = size
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(l)
	return l


func _build_ui() -> void:
	ui.layer = 1
	add_child(ui)
	panel = Panel.new()
	panel.position = Vector2(16, 16)
	panel.size = Vector2(380, 386)
	var theme := Theme.new()
	theme.default_font = font
	panel.theme = theme
	panel.add_theme_stylebox_override("panel", _style(Color(0.035, 0.05, 0.047, 0.90), GOLD, 2))
	ui.add_child(panel)
	_label("手部动作观察 · 分段实验室", Vector2(14, 8), Vector2(350, 24), 18, GOLD)
	play_button = _button("暂停", Vector2(14, 38), Vector2(70, 28), toggle_play)
	_button("重播", Vector2(90, 38), Vector2(70, 28), func(): seek(0.0))
	_button("循环 开", Vector2(166, 38), Vector2(90, 28), toggle_loop).name = "Loop"
	_button("速度 1×", Vector2(262, 38), Vector2(104, 28), cycle_speed).name = "Speed"
	slider = HSlider.new()
	slider.position = Vector2(14, 74)
	slider.size = Vector2(352, 18)
	slider.min_value = 0.0
	slider.step = 0.001
	slider.focus_mode = Control.FOCUS_NONE
	slider.value_changed.connect(seek)
	panel.add_child(slider)
	time_label = _label("", Vector2(14, 94), Vector2(352, 18), 13, TEXT)
	var names := ["1 起牌", "2 封存", "3 理牌", "4 加杠待抢", "5 道具", "6 鸣牌", "7 立直横摆", "8 立直点棒", "9 出牌"]
	for i in names.size():
		var b := _button(names[i], Vector2(14 + (i%3)*120, 118 + (i/3)*32), Vector2(112, 26), jump.bind(i))
		segment_buttons.append(b)
	info_label = _label("", Vector2(14, 220), Vector2(352, 58), 13, TEXT)
	info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail_label = _label("", Vector2(14, 282), Vector2(352, 42), 13, MUTED)
	detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	grip_check = CheckBox.new()
	grip_check.text = "显示抓握点"
	grip_check.position = Vector2(12, 328)
	grip_check.size = Vector2(150, 26)
	grip_check.button_pressed = true
	grip_check.focus_mode = Control.FOCUS_NONE
	grip_check.toggled.connect(func(on): show_grip = on)
	panel.add_child(grip_check)
	_label("空格 播放/暂停 · 1-9 跳段 · ←→ 微调 · Tab 隐藏 · Esc 退出", Vector2(14, 358), Vector2(352, 20), 12, MUTED)
	var inset := Panel.new()
	inset_panel = inset
	inset.position = Vector2(884, 16)
	inset.size = Vector2(380, 240)
	inset.theme = theme
	inset.add_theme_stylebox_override("panel", _style(Color(0.02, 0.03, 0.03, 0.94), GOLD, 2))
	ui.add_child(inset)
	close_label = Label.new()
	close_label.text = "手部特写 · 跟随抓握点"
	close_label.position = Vector2(12, 4)
	close_label.size = Vector2(356, 20)
	close_label.add_theme_font_size_override("font_size", 13)
	close_label.add_theme_color_override("font_color", GOLD)
	inset.add_child(close_label)
	var holder := SubViewportContainer.new()
	holder.position = Vector2(10, 26)
	holder.size = Vector2(360, 204)
	holder.stretch = true
	inset.add_child(holder)
	var view := SubViewport.new()
	view.size = Vector2i(360, 204)
	view.world_3d = get_world_3d()
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.msaa_3d = Viewport.MSAA_4X
	holder.add_child(view)
	close_cam = Camera3D.new()
	close_cam.fov = 50
	close_cam.near = 0.005
	close_cam.cull_mask = 0xFFFFD
	view.add_child(close_cam)
	close_cam.current = true
	close_target = hands[0]


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_SPACE:
			toggle_play()
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9:
			jump(event.keycode - KEY_1)
		KEY_LEFT, KEY_RIGHT:
			playing = false
			play_button.text = "播放"
			seek(clampf(time + (-0.05 if event.keycode == KEY_LEFT else 0.05), 0.0, total))
		KEY_TAB:
			panel.visible = not panel.visible
			inset_panel.visible = panel.visible
		KEY_ESCAPE:
			get_tree().quit()


func toggle_play() -> void:
	playing = not playing
	play_button.text = "暂停" if playing else "播放"


func toggle_loop() -> void:
	loop = not loop
	panel.get_node("Loop").text = "循环 开" if loop else "循环 关"


func cycle_speed() -> void:
	var speeds := [0.25, 0.5, 1.0, 2.0]
	var labels_text := ["0.25", "0.5", "1", "2"]
	var index := (speeds.find(speed) + 1) % speeds.size()
	speed = speeds[index]
	panel.get_node("Speed").text = "速度 %s×" % labels_text[index]


func jump(index: int) -> void:
	time = segments[index].start
	apply(time)
	if not playing:
		toggle_play()


func seek(value: float) -> void:
	if syncing:
		return
	time = value
	apply(time)


func _process(delta: float) -> void:
	if playing:
		time += delta*speed
		if time >= total:
			if loop:
				time = fmod(time, total)
			else:
				time = total
				playing = false
				play_button.text = "播放"
		apply(time)
	for i in hands.size():
		markers[i].visible = show_grip and hands[i].visible
		if markers[i].visible:
			markers[i].global_position = hands[i].grip_position()
		tile_markers[i].visible = show_grip and is_instance_valid(hands[i].bound)
		if tile_markers[i].visible:
			tile_markers[i].global_position = hands[i].bound.global_position
	var target: Node3D = null
	for i in hands.size():
		if hands[i].visible:
			target = hands[i]
			if is_instance_valid(hands[i].bound):
				break
	if target == null:
		close_cam.look_at_from_position(Vector3(0.10,0.17,0.09), Vector3(0,0.01,0.15), Vector3.UP)
	else:
		close_target = target
		var g: Vector3 = target.grip_position()
		var side := 1.0 if target.right else -1.0
		close_cam.look_at_from_position(g + Vector3(0.14*side, 0.022, 0.10), g + Vector3(0, -0.004, 0), Vector3.UP)


func _segment_at(t: float) -> int:
	for i in range(segments.size()-1, -1, -1):
		if t >= segments[i].start:
			return i
	return 0


func apply(t: float) -> void:
	time = t
	var index := _segment_at(t)
	var seg: Dictionary = segments[index]
	var u: float = clamp((t - seg.start)/seg.dur, 0.0, 1.0)
	_reset(seg.key)
	match seg.key:
		&"deal": _sample_deal(u)
		&"seal": _sample_seal(u)
		&"sort": _sample_sort(u)
		&"kan": _sample_kan(u)
		&"item": _sample_item(u)
		&"claim": _sample_claim(u)
		&"riichi": _sample_riichi(u)
		&"stick": _sample_stick(u)
		&"discard": _sample_discard(u)
	for hand in hands:
		hand.sync()
	_update_ui(seg, u)


func _hide(node: Node3D) -> void:
	node.visible = false


func _show(node: Node3D, xf: Transform3D) -> void:
	node.visible = true
	node.transform = xf


func _reset(key: StringName) -> void:
	for i in row.size():
		var entry: Dictionary = row[i]
		entry.node.visible = true
		entry.node.transform = entry.base
		if key == &"deal" and i >= 9:
			entry.node.visible = false
	if key == &"sort":
		row[5].node.visible = false
	for entry in wall:
		entry.node.visible = key == &"deal"
		entry.node.transform = entry.base
	for entry in sealed:
		_hide(entry.node)
	for entry in meld:
		entry.node.visible = key == &"kan" or key == &"claim"
		entry.node.transform = entry.base
	_hide(drawn)
	_hide(kan_tile)
	_hide(kan_still)
	_hide(item)
	_hide(claim_tile)
	claim_tile.transform = claim_base
	_hide(stick)
	stick.transform = stick_base
	for key_name in labels:
		labels[key_name].visible = false
	for zone in ["zone_seal", "zone_row", "zone_meld"]:
		labels[zone].visible = true
	hands[0].idle(IDLE_R, -0.25, -0.12)
	hands[1].idle(IDLE_L, -0.25, 0.12)
	hands[0].visible = false
	hands[1].visible = false


func _hand_window(u: float, start: float, span := 0.22) -> float:
	return clamp((u - start)/span, 0.0, 1.0)


## local_grip 是抓握点在牌体局部坐标中的位置：直立牌中心为 (0,0.014,0)，
## 上边缘为 (0,0.028,0)；卡片近边为 (0,0,0.030)。牌体根部始终按 p0→p1 运动，
## 手掌抓在 local_grip 上，因此翻转时手指跟着牌面走。
func _pick_and_carry(hand: Node3D, tile: Node3D, p0: Vector3, p1: Vector3, w: float, from_basis: Basis, to_basis: Basis, pitch := -0.62, yaw := 0.0, local_grip := Vector3(0,0.014,0)) -> void:
	hand.visible = true
	var idle: Vector3 = hand.grip_position()
	var g0 := p0 + from_basis*local_grip
	var g1 := p1 + to_basis*local_grip
	var reach := smoothstep(0.0, 0.30, w)
	var lift := smoothstep(0.34, 0.80, w)
	var back := smoothstep(0.84, 1.0, w)
	if w < 0.34:
		var approach := g0 + Vector3(0, 0.045, 0.05)
		var q: Vector3 = idle.lerp(approach, smoothstep(0.0, 0.45, w)).lerp(g0, reach)
		hand.aim(q, pitch, yaw)
		hand.set_pose("open")
		return
	if w >= 0.84:
		# 牌已到落点，松手并留在落点，手再空手抬起；避免复位时牌跳回起点。
		hand.release()
		tile.global_transform = Transform3D(to_basis, p1)
		hand.aim(g1 + Vector3(0, 0.045, 0.05)*back, pitch, yaw)
		hand.set_pose("open")
		return
	var p := g0.lerp(g1, lift)
	p.y += 0.035*sin(PI*lift)
	var basis := from_basis.slerp(to_basis, smoothstep(0.34, 0.78, w))
	var offset := -(basis*local_grip)
	hand.set_pose("pinch")
	hand.carry(tile, p, basis, pitch, yaw, offset)


func _sample_deal(u: float) -> void:
	for i in 9:
		row[i].node.visible = true
	for k in 4:
		var start := 0.02 + k*0.235
		if u < start:
			continue
		var w := _hand_window(u, start)
		var hand: Node3D = hands[k % 2]
		var tile: Node3D = wall[k].node
		var p0: Vector3 = wall[k].base.origin
		var p1: Vector3 = row[9+k].base.origin
		if u >= start + 0.22:
			_hide(tile)
			_show(row[9+k].node, row[9+k].base)
			continue
		_pick_and_carry(hand, tile, p0, p1, w, Basis(), Basis(), -0.62, -0.10 if k % 2 == 0 else 0.10)


func _sample_seal(u: float) -> void:
	for i in 4:
		var start := 0.05 + i*0.225
		if u < start:
			labels["seal%d" % i].visible = true
			continue
		var w := _hand_window(u, start)
		var hand: Node3D = hands[1]
		var entry: Dictionary = row[9+i]
		var tile: Node3D = entry.node
		var p0: Vector3 = entry.base.origin
		var p1: Vector3 = sealed[i].base.origin
		labels["seal%d" % i].visible = false
		if u >= start + 0.22:
			_hide(tile)
			_show(sealed[i].node, sealed[i].base)
			continue
		_pick_and_carry(hand, tile, p0, p1, w, Basis(), Basis(Vector3.RIGHT, PI/2), -0.62, 0.10, Vector3(0,0.028,0))


func _sample_sort(u: float) -> void:
	drawn.visible = true
	drawn.transform = _upright(0.16, ROW_Z)
	labels["sort"].visible = true
	var w := _hand_window(u, 0.08, 0.80)
	var hand: Node3D = hands[0]
	var p0 := Vector3(0.16, ROW_Y, ROW_Z)
	var p1: Vector3 = row[5].base.origin
	if u >= 0.88:
		_hide(drawn)
		_show(row[5].node, row[5].base)
		labels["sort"].visible = false
		return
	_pick_and_carry(hand, drawn, p0, p1, w, Basis(), Basis(), -0.62, -0.32)
	labels["sort"].position = Vector3(0.16, 0.050, ROW_Z)


func _sample_kan(u: float) -> void:
	for entry in meld:
		entry.node.visible = true
		entry.node.transform = entry.base
	row[12].node.visible = false
	kan_tile.visible = true
	kan_tile.transform = _upright(0.155, ROW_Z)
	var hand: Node3D = hands[0]
	var p0 := Vector3(0.155, ROW_Y, ROW_Z)
	var hover := Vector3(KAN_POS.x, 0.060, KAN_POS.z)
	var local_grip := Vector3(0,0.028,0)
	var g0 := p0 + local_grip
	var ghover := hover + local_grip
	var w := _hand_window(u, 0.05, 0.82)
	if u < 0.05:
		return
	hand.visible = true
	if u < 0.30:
		hand.aim(g0 + Vector3(0, 0.045, 0.05).lerp(Vector3.ZERO, smoothstep(0.0, 0.30, u)), -0.62, -0.10)
		hand.set_pose("open")
		return
	if u < 0.72:
		var raised := smoothstep(0.30, 0.48, u)
		var p := g0.lerp(ghover, raised)
		p.y += 0.025*sin(PI*raised)
		hand.set_pose("pinch")
		hand.carry(kan_tile, p, Basis(), -0.62, -0.10, -local_grip)
		labels["wait"].visible = u >= 0.48
		labels["wait"].position = hover + Vector3(0, 0.140, 0.120)
		labels["wait"].text = "待抢 %.1fs" % maxf(0.0, (0.72-u)*segments[3].dur)
		return
	if u < 0.90:
		var place := smoothstep(0.72, 0.88, u)
		var basis := Basis().slerp(_flat(0, 0, false).basis, place)
		var root := hover.lerp(KAN_POS, place)
		hand.set_pose("pinch")
		hand.carry(kan_tile, root + basis*local_grip, basis, -0.62, -0.10, -(basis*local_grip))
		labels["wait"].visible = false
		return
	_hide(kan_tile)
	kan_still.visible = true
	kan_still.transform = _flat(KAN_POS.x, KAN_POS.z, false, KAN_POS.y)
	labels["kan"].visible = true
	hand.aim(KAN_POS + Vector3(0, 0.05, 0.05), -0.62, -0.10)
	hand.set_pose("open")


func _sample_item(u: float) -> void:
	item.visible = true
	item.transform = Transform3D(Basis(), ITEM_POS)
	labels["item"].visible = u < 0.20
	var hand: Node3D = hands[0]
	var p0 := ITEM_POS
	var p1 := Vector3(0.02, 0.052, 0.12)
	var local_grip := Vector3(0,0,0.030)
	var offset := -local_grip
	var g0 := p0 + local_grip
	var g1 := p1 + local_grip
	var w := _hand_window(u, 0.05, 0.88)
	if u < 0.05:
		return
	hand.visible = true
	if u < 0.22:
		hand.aim(g0 + Vector3(0, 0.045, 0.04).lerp(Vector3.ZERO, smoothstep(0.0, 0.22, u)), -0.70, -0.18)
		hand.set_pose("open")
		return
	if u < 0.75:
		var carry := smoothstep(0.22, 0.55, u)
		var p := g0.lerp(g1, carry)
		p.y += 0.03*sin(PI*carry)
		hand.set_pose("pinch")
		hand.carry(item, p, Basis(), -0.70, -0.18, offset)
		labels["use"].visible = u >= 0.55
		return
	if u < 0.95:
		var back := smoothstep(0.75, 0.95, u)
		var p := g1.lerp(g0, back)
		p.y += 0.03*sin(PI*(1.0-back))
		hand.set_pose("pinch")
		hand.carry(item, p, Basis(), -0.70, -0.18, offset)
		labels["use"].visible = false
		return
	hand.aim(g0 + Vector3(0, 0.045, 0.04), -0.70, -0.18)
	hand.set_pose("open")


func _sample_claim(u: float) -> void:
	claim_tile.visible = true
	claim_tile.transform = claim_base
	labels["zone_opp"].visible = true
	var hand: Node3D = hands[0]
	var p0: Vector3 = claim_base.origin
	var p1: Vector3 = CLAIM_MELD
	var from: Basis = claim_base.basis
	var to := Basis(Vector3.UP, PI/2)
	var w := _hand_window(u, 0.05, 0.86)
	if u < 0.05:
		return
	if u >= 0.92:
		claim_tile.global_transform = Transform3D(to, p1)
		labels["claim"].visible = true
		hand.aim(CLAIM_MELD + Vector3(0, 0.050, 0.040), -0.62, 0.0)
		hand.set_pose("open")
		return
	_pick_and_carry(hand, claim_tile, p0, p1, w, from, to, -0.62, 0.0, Vector3(0,0.014,0))
	labels["claim"].visible = u >= 0.75


func _sample_riichi(u: float) -> void:
	var entry: Dictionary = row[6]
	var tile: Node3D = entry.node
	tile.visible = true
	tile.transform = entry.base
	labels["zone_river"].visible = true
	var hand: Node3D = hands[0]
	var p0: Vector3 = entry.base.origin
	var p1: Vector3 = RIVER_POS
	var to := Basis(Vector3.UP, PI/2) * Basis(Vector3.RIGHT, -PI/2)
	var w := _hand_window(u, 0.06, 0.86)
	if u < 0.06:
		return
	if u >= 0.92:
		tile.global_transform = Transform3D(to, p1)
		labels["riichi"].visible = true
		hand.aim(RIVER_POS + Vector3(0, 0.050, 0.030), -0.62, 0.0)
		hand.set_pose("open")
		return
	_pick_and_carry(hand, tile, p0, p1, w, Basis(), to, -0.62, 0.0, Vector3(0,0.014,0))
	labels["riichi"].visible = u >= 0.75


func _sample_discard(u: float) -> void:
	var entry: Dictionary = row[7]
	var tile: Node3D = entry.node
	tile.visible = true
	tile.transform = entry.base
	labels["zone_river"].visible = true
	var hand: Node3D = hands[0]
	var p0: Vector3 = entry.base.origin
	var p1: Vector3 = DISCARD_POS
	var local_grip := Vector3(0, 0.014, 0)
	var g0 := p0 + local_grip
	var g_lift := g0 + Vector3(0, 0.085, 0.015)
	var flat: Basis = Basis(Vector3.RIGHT, -PI/2)
	var g1: Vector3 = p1 + flat*local_grip
	var g_high: Vector3 = g1 + Vector3(0, 0.115, 0.020)
	var pick_pose := Vector3(-0.85, -0.16, -0.05)
	var local_tile := Basis.from_euler(pick_pose).inverse()
	if u < 0.06:
		return
	hand.visible = true
	if u < 0.30:
		# 空手靠近手牌上方，腕部略外翻。
		var k := smoothstep(0.06, 0.30, u)
		hand.aim(g0 + Vector3(0, 0.050, 0.055).lerp(Vector3.ZERO, k), lerpf(-0.70, -0.85, k), lerpf(-0.05, -0.16, k), lerpf(0.0, -0.05, k))
		hand.set_pose("open")
		return
	if u < 0.46:
		# 捏住牌上缘，竖直提起；牌随腕部旋前一起转。
		var k := smoothstep(0.30, 0.46, u)
		var g := g0.lerp(g_lift, k)
		var pitch := lerpf(-0.85, -1.15, k)
		var yaw := lerpf(-0.16, -0.26, k)
		var roll := lerpf(-0.05, -0.12, k)
		var tb := Basis.from_euler(Vector3(pitch,yaw,roll))*local_tile
		hand.set_pose("pinch", 0.12)
		hand.carry(tile, g, tb, pitch, yaw, -(tb*local_grip), roll)
		return
	if u < 0.68:
		# 竖直牌前送，走一段上弧，手腕开始回旋。
		var k := smoothstep(0.46, 0.68, u)
		var g := g_lift.lerp(g_high, k)
		g.y += 0.010*sin(PI*k)
		var pitch := lerpf(-1.15, -1.30, k)
		var yaw := lerpf(-0.26, -0.10, k)
		var roll := lerpf(-0.12, 0.02, k)
		var tb := Basis.from_euler(Vector3(pitch,yaw,roll))*local_tile
		hand.set_pose("pinch")
		hand.carry(tile, g, tb, pitch, yaw, -(tb*local_grip), roll)
		return
	if u < 0.79:
		# 中指纵切：手腕下压并旋后，牌在最后一瞬加速翻平。
		var k := smoothstep(0.68, 0.79, u)
		var g: Vector3 = g_high.lerp(g1, k)
		var pitch := lerpf(-1.30, -0.50, k)
		var yaw := lerpf(-0.10, 0.06, k)
		var roll := lerpf(0.02, 0.09, k)
		var held := Basis.from_euler(Vector3(pitch,yaw,roll))*local_tile
		var basis := held.slerp(flat, k*k)
		hand.set_pose("pinch", 0.10)
		hand.carry(tile, g, basis, pitch, yaw, -(basis*local_grip), roll)
		return
	tile.global_transform = Transform3D(flat, p1 + Vector3(0, 0.0015*exp(-(u-0.79)*55.0)*absf(sin((u-0.79)*85.0)), 0))
	labels["discard"].visible = true
	if u < 0.88:
		# 切下后的跟随：手仍压低在牌边，随即松开。
		var k := smoothstep(0.79, 0.88, u)
		hand.aim(g1 + Vector3(0, 0.010, 0.035), lerpf(-0.50, -0.30, k), lerpf(0.06, 0.0, k), lerpf(0.09, 0.03, k))
		hand.set_pose("open", 0.10)
		return
	var k := smoothstep(0.88, 1.0, u)
	hand.aim(g1 + Vector3(0, 0.010, 0.035) + Vector3(0, 0.060, 0.045)*k, lerpf(-0.30, -0.55, k), 0.0, lerpf(0.03, 0.0, k))
	hand.set_pose("open")


func _sample_stick(u: float) -> void:
	stick.visible = true
	stick.global_transform = stick_base
	labels["zone_stick"].visible = true
	var hand: Node3D = hands[0]
	var w := _hand_window(u, 0.05, 0.86)
	if u < 0.05:
		return
	if u >= 0.92:
		stick.global_transform = Transform3D(Basis(), STICK_POS)
		labels["stick"].visible = true
		hand.aim(STICK_POS + Vector3(0, 0.050, 0.040), -0.62, 0.0)
		hand.set_pose("open")
		return
	_pick_and_carry(hand, stick, STICK_TRAY, STICK_POS, w, Basis(), Basis(), -0.62, 0.0, Vector3.ZERO)
	labels["stick"].visible = u >= 0.75


func _update_ui(seg: Dictionary, u: float) -> void:
	syncing = true
	slider.value = time
	syncing = false
	time_label.text = "%s   %.2f / %.2f 秒   %d%%" % [seg.name, time, total, int(u*100)]
	info_label.text = "手型：右手 %s   左手 %s\n绑定：右手 %s   左手 %s\n抓握点：右 %s   左 %s" % [
		hands[0].pose, hands[1].pose,
		"有" if is_instance_valid(hands[0].bound) else "无",
		"有" if is_instance_valid(hands[1].bound) else "无",
		_fmt(hands[0].grip_position()), _fmt(hands[1].grip_position())]
	detail_label.text = _detail(seg.key, u)
	var index := _segment_at(time)
	for i in segment_buttons.size():
		segment_buttons[i].add_theme_color_override("font_color", GOLD if i == index else TEXT)
	var holding := []
	if is_instance_valid(hands[0].bound):
		holding.append("右手")
	if is_instance_valid(hands[1].bound):
		holding.append("左手")
	close_label.text = "手部特写 · 跟随抓握点   [%s]" % ("＋".join(holding) if not holding.is_empty() else "空手")


func _fmt(p: Vector3) -> String:
	return "(%.1f, %.1f, %.1f) cm" % [p.x*100, p.y*100, p.z*100]


func _detail(key: StringName, u: float) -> String:
	match key:
		&"deal":
			return "起牌：从牌山取 4 张，逐张落到手牌右端。抓牌后牌体跟随抓握点，落位才解除绑定。"
		&"seal":
			return "封存：挑出 4 张，翻成背面朝上放入左侧封存槽；其余手牌收拢。当前第 %d / 4 张。" % mini(4, int(u*4)+1)
		&"sort":
			return "理牌：把摸到的牌插进手牌空位，牌体随手指移动，落位后补齐牌列。"
		&"kan":
			if u < 0.48:
				return "加杠待抢：拿起第四张，先悬在原碰牌上方等待抢杠窗口。"
			if u < 0.72:
				return "加杠待抢：抢杠窗口未结束，牌悬停不落。"
			return "加杠成立：窗口结束，第四张落到碰牌上，翻出新指示牌。"
		&"item":
			return "道具操作：拿起绷带、移到桌前使用、再放回托盘。绿色提示为恢复 1 点生命。"
		&"claim":
			return "鸣牌取牌：右手越过牌河取回对手弃牌，横放到碰牌右端，表示这张是鸣来的。"
		&"riichi":
			return "立直横摆：从手牌抽一张，平放到牌河并把长边横过来，作为立直宣言牌。"
		&"stick":
			return "立直点棒：从右侧托盘取千点点棒，放到面前中线，棒身横放。"
		&"discard":
			return "出牌：中指纵切——捏住牌上缘竖直提起，前送后手腕下压，牌在最后一瞬加速翻平落到牌河。"
	return ""
