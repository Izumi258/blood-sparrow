extends Node3D

## 绷带的第一人称使用演出：拿起、拉环、取盖、饮用、放回。
const Vial = preload("res://demo/amber_vial.gd")
const Items = preload("res://rules/items.gd")
var table
var source: MeshInstance3D
var actor: MeshInstance3D
var blocker: Control
var timeline: Tween
var camera: Camera3D
var home: Transform3D
var home_fov := 42.0
var active := true
var duration := 3.75
var seat := 0


func play(table_ref, seat_ref := 0) -> float:
	table = table_ref
	seat = seat_ref
	var models: Array = table.tray.models if seat == 0 else table.tray.opponent_models
	var tray_model: Node3D = models[Items.KEYS.find(Items.BANDAGE)]
	if not is_instance_valid(tray_model) or tray_model.get_child_count() == 0:
		active = false
		queue_free()
		return 0.0
	source = tray_model.get_child(0) as MeshInstance3D
	if source == null:
		active = false
		queue_free()
		return 0.0
	# 新实例只承担演出；托盘里的实体继续服从库存同步。
	actor = Vial.new()
	add_child(actor)
	actor.global_transform = source.global_transform
	source.visible = false
	camera = table.desk.camera
	home = camera.global_transform
	home_fov = camera.fov
	table.shots.cinematic = true
	blocker = Control.new()
	blocker.name = "VialActionBlocker"
	blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	blocker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	table.ui.add_child(blocker)
	_run()
	return duration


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
	var lower: Transform3D = bottle_pose.call(Vector3(0,0.145,0.275*side),0.0)
	var original := actor.global_transform
	timeline = create_tween()
	# 拿瓶与推镜同时进行，先让白色拉环占据画面中心。
	timeline.set_parallel(true)
	timeline.tween_property(actor,"global_transform",present,0.65).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	timeline.tween_property(camera,"global_transform",close,0.85).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	timeline.tween_property(camera,"fov",34.0,0.85)
	timeline.set_parallel(false)
	timeline.tween_interval(0.12)
	# 拉环先向外翘，再带瓶盖脱离瓶口；Ring 是 Cap 的子节点，会随盖一起移动。
	timeline.tween_property(actor.ring,"rotation:x",-0.72,0.18)
	timeline.set_parallel(true)
	timeline.tween_property(actor.cap,"position",Vector3(0.008,0.051,0.004),0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	timeline.tween_property(actor.cap,"rotation:z",0.38,0.28)
	timeline.tween_property(actor.ring,"rotation:x",-1.12,0.22)
	timeline.set_parallel(false)
	# 瓶口向近端嘴边倾斜，停留一拍表现喝入，再放低瓶子。
	timeline.tween_property(actor,"global_transform",drink,0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	timeline.tween_interval(0.72)
	timeline.tween_property(actor,"global_transform",lower,0.40).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	# 镜头与瓶子一起回到牌桌，避免演出结束后视角跳变。
	timeline.set_parallel(true)
	timeline.tween_property(actor,"global_transform",original,0.58).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	timeline.tween_property(camera,"global_transform",home,0.78).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	timeline.tween_property(camera,"fov",home_fov,0.78)
	timeline.set_parallel(false)
	timeline.tween_callback(_finish)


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
	if is_instance_valid(actor):
		actor.queue_free()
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
