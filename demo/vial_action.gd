extends Node3D

## 绷带的第一人称使用演出：拿起、拉环、丢盖、饮用、丢瓶与画外碎裂。
const Vial = preload("res://demo/amber_vial.gd")
const Items = preload("res://rules/items.gd")
const SOUNDS := {
	&"open": preload("res://assets/audio/items/vial_open.wav"),
	&"cap": preload("res://assets/audio/items/cap_drop.wav"),
	&"drink": preload("res://assets/audio/items/vial_drink.wav"),
	&"glass": preload("res://assets/audio/items/glass_break.wav")
}
var table
var source: MeshInstance3D
var actor: MeshInstance3D
var blocker: Control
var timeline: Tween
var cap_tween: Tween
var bottle_tween: Tween
var camera: Camera3D
var home: Transform3D
var home_fov := 42.0
var active := true
var duration := 4.6
var seat := 0
var voices := {}


func play(table_ref, seat_ref := 0) -> float:
	table = table_ref
	seat = seat_ref
	var models: Array = table.tray.models if seat == 0 else table.tray.opponent_models
	var tray_model: Node3D = models[Items.KEYS.find(Items.BANDAGE)]
	if not is_instance_valid(tray_model):
		active = false
		queue_free()
		return 0.0
	source = find_vial(tray_model)
	# 新实例只承担演出；槽位可能已因“一格一件”库存刷新而换成其他道具。
	actor = Vial.new()
	add_child(actor)
	if is_instance_valid(source):
		actor.global_transform = source.global_transform
		source.visible = false
	else:
		actor.global_transform = tray_model.global_transform * actor.transform
	# 拉环贴在盖沿而不是垂在瓶肩上，后续旋转和抛出都保持连接。
	actor.ring.position.y = -0.036
	camera = table.desk.camera
	home = camera.global_transform
	home_fov = camera.fov
	table.shots.cinematic = true
	for key in SOUNDS:
		var voice := AudioStreamPlayer.new()
		voice.stream = SOUNDS[key]
		voice.bus = &"SFX"
		add_child(voice)
		voices[key] = voice
	blocker = Control.new()
	blocker.name = "VialActionBlocker"
	blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	blocker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	table.ui.add_child(blocker)
	_run()
	return duration


func find_vial(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D and node.get_script() == Vial:
		return node as MeshInstance3D
	for child in node.get_children():
		var found := find_vial(child)
		if found != null:
			return found
	return null


func sound(key: StringName, db: float) -> void:
	if voices.has(key):
		voices[key].volume_db = db
		voices[key].play()


func _run() -> void:
	var side := 1.0 if seat == 0 else -1.0
	var scale3 := actor.global_basis.get_scale()
	var bottle_pose := func(at: Vector3, tilt: float) -> Transform3D:
		return Transform3D(Basis(Vector3.RIGHT,tilt).scaled(scale3),table.desk.to_global(at))
	var mouth: Vector3 = table.desk.to_global(Vector3(0,0.215,0.29*side))
	# 对家也只从玩家一侧拍摄，避免镜头绕到对手手牌背面泄露信息。
	var close_at: Vector3 = table.desk.to_global(Vector3(0,0.285,0.49))
	var close := Transform3D(Basis.IDENTITY,close_at).looking_at(mouth,Vector3.UP)
	var present: Transform3D = bottle_pose.call(Vector3(0,0.145,0.275*side),0.0)
	var drink: Transform3D = bottle_pose.call(Vector3(0,0.182,0.255*side),0.62*side)
	timeline = create_tween()
	# 拿瓶与推镜同时进行，先让白色拉环占据画面中心。
	timeline.set_parallel(true)
	timeline.tween_property(actor,"global_transform",present,0.65).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	timeline.tween_property(camera,"global_transform",close,0.85).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	timeline.tween_property(camera,"fov",34.0,0.85)
	timeline.set_parallel(false)
	timeline.tween_interval(0.12)
	# 拉环先向外翘，再带瓶盖脱离瓶口；Ring 始终是 Cap 的子节点。
	timeline.tween_property(actor.ring,"rotation:x",-0.72,0.18)
	timeline.tween_callback(sound.bind(&"open",-4.0))
	timeline.set_parallel(true)
	timeline.tween_property(actor.cap,"position",Vector3(0.008,0.051,0.004),0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	timeline.tween_property(actor.cap,"rotation:z",0.38,0.28)
	timeline.tween_property(actor.ring,"rotation:x",-1.12,0.22)
	timeline.set_parallel(false)
	timeline.tween_callback(_throw_cap)
	# 瓶盖开始飞出后，瓶子才送向嘴边；饮用声在停留阶段播放。
	timeline.tween_property(actor,"global_transform",drink,0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	timeline.tween_callback(sound.bind(&"drink",-5.0))
	timeline.tween_interval(0.82)
	# 饮用后不再归位：瓶子向画面侧下方抛出，镜头独立回到牌桌。
	timeline.tween_callback(_throw_bottle)
	timeline.set_parallel(true)
	timeline.tween_property(camera,"global_transform",home,0.78).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	timeline.tween_property(camera,"fov",home_fov,0.78)
	timeline.set_parallel(false)
	# 留出完整玻璃碎裂尾音，再释放演出与操作锁。
	timeline.tween_interval(1.15)
	timeline.tween_callback(_finish)


func _throw_cap() -> void:
	if not is_instance_valid(actor) or not is_instance_valid(actor.cap):
		return
	var cap: MeshInstance3D = actor.cap
	# 保持世界变换并脱离瓶身；拉环保留为瓶盖子节点，二者不会再分离。
	cap.reparent(self,true)
	var side := 1.0 if seat == 0 else -1.0
	var destination: Vector3 = table.desk.to_global(Vector3(0.16*side,-0.045,0.36))
	cap_tween = create_tween()
	cap_tween.set_parallel(true)
	cap_tween.tween_property(cap,"global_position",destination,0.48).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	cap_tween.tween_property(cap,"global_rotation",Vector3(1.4,1.1,2.2),0.48)
	cap_tween.set_parallel(false)
	cap_tween.tween_callback(sound.bind(&"cap",-3.0))
	cap_tween.tween_callback(cap.hide)


func _throw_bottle() -> void:
	if not is_instance_valid(actor):
		return
	var side := 1.0 if seat == 0 else -1.0
	var scale3 := actor.global_basis.get_scale()
	var basis := Basis(Vector3.RIGHT,1.35*side) * Basis(Vector3.FORWARD,-0.72)
	var target := Transform3D(basis.scaled(scale3),table.desk.to_global(Vector3(-0.14*side,-0.055,0.37)))
	bottle_tween = create_tween()
	bottle_tween.tween_property(actor,"global_transform",target,0.58).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	bottle_tween.tween_callback(_break_bottle)


func _break_bottle() -> void:
	if is_instance_valid(actor):
		actor.hide()
	sound(&"glass",-2.0)


func _finish() -> void:
	if not active:
		return
	active = false
	if is_instance_valid(camera):
		camera.global_transform = home
		camera.fov = home_fov
	if is_instance_valid(table) and is_instance_valid(table.shots):
		table.shots.cinematic = false
	if is_instance_valid(blocker):
		blocker.queue_free()
	queue_free()


func _exit_tree() -> void:
	# 重试、返回菜单或销毁牌桌时，不能把镜头留在特写位置。
	if is_instance_valid(camera):
		camera.global_transform = home
		camera.fov = home_fov
	if is_instance_valid(table) and is_instance_valid(table.shots):
		table.shots.cinematic = false
	if is_instance_valid(blocker):
		blocker.queue_free()
