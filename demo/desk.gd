extends Node3D

const Tile = preload("res://assets/models/mahjong/tile28.gd")
const Stick = preload("res://demo/stick.gd")
const PITCH := 0.0215
const HALF := 0.00825
const TABLE := 0.830
const MAT := 0.650
# 场风盘是有厚度的盘体，厚度取牌厚的一半；立直注落在盘面上。
const PLATE_Y := 0.0005
const PLATE_THICK := HALF
const POOL_Y := PLATE_Y + PLATE_THICK
var compass := preload("res://demo/compass.gd").new()
var meter := preload("res://demo/meter.gd").new()
var sockets := []
var opponent_sockets := []
var pool := Node3D.new()
var sticks := []
const IVORY := Color("d8cba8")
const BRASS := Color("bc8950")
var camera := Camera3D.new()
var materials := {}
var cube := BoxMesh.new()
var tiles := Node3D.new()
var bindings := {}
var hand := {}
## 玩家点棒后先抛出、尚未提交立直的那根棒；提交后直接转为正式立直注。
var pending_stick = null
## 候选牌的轮廓光材质，所有候选实例共享，不改牌面本身的贴图与材质。
var glow_material: ShaderMaterial
var glow_boost := false
var glow_clock := 0.0
var pendant := SpotLight3D.new()
var lamp_target := 1.0
var lamp_level := 1.0


# 透视下相邻包围框有交叠，取射线最先碰到的牌，包括不可出的牌。
func pick(point: Vector2) -> Control:
	var direction := camera.project_ray_normal(point)
	var nearest := INF
	var hit: Control
	for node in hand:
		var body: Node3D = hand[node]
		var local := body.global_transform.affine_inverse()
		var start := local * camera.global_position
		var contact = AABB(Vector3(-0.0105,-0.014,-HALF),Vector3(0.021,0.028,2*HALF)).intersects_ray(start,local.basis*direction)
		if contact != null and start.distance_squared_to(contact) < nearest:
			nearest = start.distance_squared_to(contact)
			hit = node
	return hit


func box(parent: Node3D, at: Vector3, dimensions: Vector3, tint: Color) -> MeshInstance3D:
	if not materials.has(tint):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = tint
		mat.roughness = 0.42 if tint == IVORY else 0.84
		materials[tint] = mat
	var part := MeshInstance3D.new()
	part.mesh = cube
	part.material_override = materials[tint]
	part.position = at
	part.scale = dimensions
	parent.add_child(part)
	return part


func _ready() -> void:
	get_viewport().msaa_3d = Viewport.MSAA_4X
	add_child(camera)
	camera.position = Vector3(0, 0.35, 0.62)
	camera.rotation_degrees.x = -27
	camera.near = 0.015
	camera.fov = 42
	camera.current = true
	var env := Environment.new()
	env.background_mode = Environment.BG_CANVAS
	env.background_canvas_max_layer = -1
	env.background_color = Color("080e10")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("aacbd0")
	env.ambient_light_energy = 0.42
	# 只有 WorldEnvironment 会让画布背景真的落在三维之后，挂在相机上会盖住整张桌子。
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-62, -29, 0)
	light.light_color = Color("ffebcb")
	light.light_energy = 0.36
	light.shadow_enabled = true
	light.directional_shadow_max_distance = 2
	add_child(light)
	# 吊灯只补桌心，不再额外投射第二组硬阴影。
	pendant.position = Vector3(0,0.56,0.065)
	pendant.rotation.x = -PI/2
	pendant.spot_range = 1.15
	pendant.spot_angle = 49
	pendant.spot_angle_attenuation = 1.4
	pendant.light_color = Color("ffdfb0")
	pendant.light_energy = 0.48
	pendant.light_specular = 0.12
	add_child(pendant)
	box(self, Vector3(0,-0.026,0), Vector3(TABLE,0.046,TABLE), Color("321e19"))
	var felt := box(self, Vector3(0,-0.0015,0), Vector3(MAT,0.003,MAT), Color("14443f"))
	var cloth := ShaderMaterial.new()
	cloth.shader = preload("res://demo/felt.gdshader")
	felt.material_override = cloth
	var trim := (TABLE-MAT)/2
	var walnut := ShaderMaterial.new()
	walnut.shader = preload("res://demo/walnut.gdshader")
	for i in 4:
		var edge := Node3D.new()
		add_child(edge)
		edge.rotation.y = PI*i/2
		var rail := box(edge, Vector3(0,0.0045,(TABLE+MAT)/4), Vector3(TABLE if i%2==0 else MAT,0.015,trim), Color("392a22"))
		rail.material_override = walnut
		if i%2 == 0:
			for side in [-1,1]:
				var corner := Vector3(side*0.37,0.0125,0.37)
				box(edge,corner,Vector3(0.086,0.001,0.086),Color("513622"))
				for x in [-1,1]:
					for z in [-1,1]:
						box(edge,corner+Vector3(x*0.033,0.0008,z*0.033),Vector3(0.005,0.001,0.005),BRASS)
		box(edge, Vector3(0,0.012,MAT/2+0.004), Vector3(MAT,0.001,0.0015), BRASS)
		box(edge, Vector3(0,0,0.210), Vector3(0.415,0.0004,0.001), Color("100d09"))
	compass.position.y = PLATE_Y
	add_child(compass)
	meter.mount(self)
	# 我方道具摆在牌山与左右桌框之间的侧带：牌山外缘约 0.214、左侧封存牌占 x≈0.291 以外，
	# 格子中心 0.2525、宽 74 毫米；每侧纵向三格，z=0.06/0.11/0.16，间距 50 毫米，
	# 既避开右侧计数器底座（z≤0.012），也不压近端手牌与右下角操作按钮。
	for side in [-1,1]:
		for i in 3:
			var at3 := Vector3(side*0.2525,0,0.06+i*0.05)
			# 托盘顶面高出划格线，避免与桌面共面闪烁；空槽也能辨出库存位置。
			box(self,at3+Vector3(0,0.00025,0),Vector3(0.066,0.0003,0.040),Color("07100e"))
			for edge in [-1,1]:
				box(self,at3+Vector3(edge*0.037,0,0),Vector3(0.0012,0.0005,0.049),Color("2f4f45"))
				box(self,at3+Vector3(0,0,edge*0.024),Vector3(0.075,0.0005,0.0012),Color("2f4f45"))
			sockets.append(at3)
	# 对手道具留在远端两侧原三格：右侧带中远端被计数器底座占住，镜像过去会穿模。
	for side in [-1,1]:
		var center := Vector3(side*0.207,0,-0.149)
		for edge in [-1,1]:
			box(self,center+Vector3(0,0,edge*0.024),Vector3(0.157,0.0004,0.001),Color("100d09"))
		for i in 4:
			box(self,center+Vector3((i-1.5)*0.052,0,0),Vector3(0.001,0.0004,0.048),Color("100d09"))
		for i in 3:
			opponent_sockets.append(center+Vector3((i-1)*0.052,0,0))
	add_child(pool)
	add_child(tiles)


# 立直注落在盘心附近，位置与朝向都随机，但整根棒必须留在盘面内、且不压到已有的棒。
# 盘面 140 毫米见方、棒长 69 毫米：中心横向 ±28、纵向 ±30 毫米，任意角度下棒尖都不出盘。
const POOL_SPREAD := Vector2(0.028, 0.030)
const STICK_GAP := 0.010


# 返回 [落点, 朝向]；朝向取 0–2π，落点用拒绝采样避开已有的棒。
func stick_slot() -> Array:
	var rest := POOL_Y + Stick.THICK * 0.5
	for attempt in 48:
		var spot := Vector3(randf_range(-POOL_SPREAD.x, POOL_SPREAD.x), rest,
			randf_range(-POOL_SPREAD.y, POOL_SPREAD.y))
		var angle := randf_range(0.0, TAU)
		var clear := true
		for other in sticks:
			var at: Vector3 = other.get_meta("spot", other.position)
			if _gap(spot, angle, at, other.get_meta("yaw", other.yaw)) < STICK_GAP:
				clear = false
				break
		if clear:
			return [spot, angle]
	# 盘上挤不下时退回盘心、随机朝向，至少不会完全重合。
	return [Vector3(0, rest, 0), randf_range(0.0, TAU)]


# 两根棒在盘面上的最短距离：把棒当成线段取线段间距，相交记 0。
func _gap(one: Vector3, one_angle: float, other: Vector3, other_angle: float) -> float:
	var half := Stick.LENGTH * 0.5
	var a := Vector2(cos(one_angle), -sin(one_angle)) * half
	var b := Vector2(cos(other_angle), -sin(other_angle)) * half
	return _segments(Vector2(one.x, one.z) - a, Vector2(one.x, one.z) + a,
		Vector2(other.x, other.z) - b, Vector2(other.x, other.z) + b)


static func _segments(a0: Vector2, a1: Vector2, b0: Vector2, b1: Vector2) -> float:
	var da := a1 - a0
	var db := b1 - b0
	if da.cross(b0 - a0) * da.cross(b1 - a0) < 0.0 and db.cross(a0 - b0) * db.cross(a1 - b0) < 0.0:
		return 0.0
	return minf(minf(_edge(a0, b0, b1), _edge(a1, b0, b1)),
		minf(_edge(b0, a0, a1), _edge(b1, a0, a1)))


static func _edge(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-9), 0.0, 1.0)
	return p.distance_to(a + ab * t)


# declared 为刚宣告立直的座位：只有它那根从宣告者一侧抛向盘心，其余直接摆好；count 变小则收回。
# 近座从屏幕下方的桌沿出手，对座从自己那侧（对岸）的桌沿越过牌河抛来。
const THROW_Z := 0.400
const THROW_SPREAD := 0.012


static func stick_throw(seat: int) -> Vector3:
	var side := 1.0 if seat == 0 else -1.0
	return Vector3(0.055 * side + randf_range(-THROW_SPREAD, THROW_SPREAD),
		0.035 if seat == 0 else 0.045, THROW_Z * side)


func has_pending_stick() -> bool:
	return pending_stick != null and is_instance_valid(pending_stick)


## 三维候选牌黄光：给候选牌体套一层略大的轮廓壳，只画背面的边缘光。
## 壳作为牌体子节点，跟随倾斜与位置，牌体销毁时一起消失，不影响非候选牌。
func add_riichi_glow(body: Node3D, boost: bool) -> void:
	if glow_material == null:
		glow_material = ShaderMaterial.new()
		glow_material.shader = preload("res://demo/riichi_glow.gdshader")
	glow_boost = boost
	if body.has_node("RiichiGlow"):
		return
	var model: MeshInstance3D = null
	for child in body.get_children():
		if child is MeshInstance3D:
			model = child
			break
	if model == null or model.mesh == null:
		return
	var shell := MeshInstance3D.new()
	shell.name = "RiichiGlow"
	shell.mesh = model.mesh
	shell.material_override = glow_material
	shell.position = model.position
	body.add_child(shell)


## 立直提交那一拍：从底部横置立直棒的屏幕位置起飞，交接给真实点棒的抛物线。
## 交接帧的三维位置、水平姿态与投影长度都对齐二维悬停棒，不出现第二根棒或瞬移。
func throw_from_screen(screen_pos: Vector2) -> void:
	if has_pending_stick():
		return
	var origin: Vector3 = camera.project_ray_origin(screen_pos)
	var dir: Vector3 = camera.project_ray_normal(screen_pos)
	var start: Vector3 = origin + dir * ((0.055 - origin.y) / dir.y)
	var slot := stick_slot()
	var spot: Vector3 = slot[0]
	# 长轴沿世界 x，屏幕上水平，与底部横置棒一致。
	var angle := 0.0
	var stick = Stick.new()
	stick.name = "stick%d" % sticks.size()
	stick.set_meta("spot", spot)
	stick.set_meta("yaw", angle)
	pool.add_child(stick)
	stick.position = start
	var a: Vector2 = camera.unproject_position(start - Vector3(0.0345, 0, 0))
	var b: Vector2 = camera.unproject_position(start + Vector3(0.0345, 0, 0))
	var pixels: float = a.distance_to(b)
	if pixels > 1.0:
		stick.scale = Vector3.ONE * (118.0 / pixels)
	stick.launch(spot, start, angle, 0.0)
	# 落定前渐变回正常立直注尺寸，避免交接缩放留在盘上。
	create_tween().tween_property(stick, "scale", Vector3.ONE, 0.4)
	sticks.append(stick)
	pending_stick = stick


## 规则已提交立直：待定棒留在盘上作为正式立直注。
func commit_pending_stick() -> void:
	pending_stick = null


## 取消宣言：收走待定棒，不改变池计数。
func drop_pending_stick() -> void:
	if not has_pending_stick():
		return
	var index := sticks.find(pending_stick)
	if index >= 0:
		sticks.remove_at(index)
	if pending_stick.get_parent() == pool:
		pool.remove_child(pending_stick)
	pending_stick.queue_free()
	pending_stick = null


func sync_pool(count: int, declared := -1) -> void:
	# 待定棒还没计入规则立直注，收敛时不能把它当多余棒删掉。
	var target := count
	if has_pending_stick():
		target = maxi(target, sticks.find(pending_stick)+1)
	while sticks.size() > target:
		var gone: Node3D = sticks.pop_back()
		pool.remove_child(gone)
		gone.queue_free()
	while sticks.size() < count:
		var index := sticks.size()
		var slot := stick_slot()
		var spot: Vector3 = slot[0]
		var angle: float = slot[1]
		var stick = Stick.new()
		stick.name = "stick%d" % index
		stick.set_meta("spot", spot)
		stick.set_meta("yaw", angle)
		pool.add_child(stick)
		if index == count - 1 and declared >= 0:
			stick.launch(spot, stick_throw(declared), angle)
		else:
			stick.rest_at(spot, angle)
		sticks.append(stick)


func clear_tiles() -> void:
	hand.clear()
	bindings.clear()
	remove_child(tiles)
	tiles.queue_free()
	tiles = Node3D.new()
	add_child(tiles)


# 全部摆位以牌体中心为基准，GLB 的原点在底边中心。
func place(id: int, center: Vector3, pose: Basis) -> Node3D:
	var root := Node3D.new()
	tiles.add_child(root)
	root.transform = Transform3D(pose, center)
	var model := Tile.new(id)
	root.add_child(model)
	model.position.y = -0.014
	return root


func flat(id: int, x: float, z: float, yaw := 0.0, height := 0.0) -> Node3D:
	return place(id, Vector3(x, HALF+height, z),
		Basis(Vector3.UP,yaw) * Basis(Vector3.RIGHT, PI/2 if id < 0 else -PI/2))


func upright(id: int, x: float, z: float, lean := 0.0) -> Node3D:
	var rest := 0.014*cos(lean) + HALF*absf(sin(lean))
	return place(id, Vector3(x,rest,z), Basis(Vector3.UP,PI) if id<0 else Basis(Vector3.RIGHT,-lean))


func project(body: Node3D) -> Vector2:
	return camera.unproject_position(body.global_position)


func bind(control: Control, body: Node3D) -> void:
	var center := project(body)
	var extent := Vector2.ZERO
	for x in [-0.0105,0.0105]:
		for y in [-0.014,0.014]:
			for z in [-HALF,HALF]:
				var screen := camera.unproject_position(body.to_global(Vector3(x,y,z)))
				extent = extent.max((screen-center).abs())
	control.size = extent*2
	control.position = center - control.size/2
	bindings[control] = body


func _process(_delta: float) -> void:
	lamp_level = lerpf(lamp_level,lamp_target,1.0-exp(-3.0*_delta))
	pendant.light_energy = 0.48*lamp_level
	# 候选牌轮廓光的柔和呼吸，约 1.5 秒一周期；待宣言时略增强。
	if glow_material != null:
		glow_clock += _delta
		var pulse := 0.72 + 0.28 * sin(glow_clock * TAU / 1.5)
		glow_material.set_shader_parameter("strength", (1.35 if glow_boost else 1.0) * pulse)
	# 二维手部轨迹抵达时才露出牌，避免动画途中重复显示。
	for control in bindings:
		bindings[control].visible = control.modulate.a > 0


## 整圈牌墙共享序列：42 墩 84 张（34 手牌+36 常规墙+14 王牌，不使用牌不摆）。
## 牌首在右手边墙近端，沿右墙→远边→左墙→近边，王牌在近边、指示牌朝玩家。
## 开局仪式与对局牌山都用同一序列，保证整理前后牌山形态一致。
const RING_WALL := 0.200
func ring_stack(index: int) -> Dictionary:
	var side: int = 0
	var n := 11
	var i := index
	if index < 11:
		side = 0
	elif index < 22:
		side = 1
		n = 11
		i = index-11
	elif index < 32:
		side = 2
		n = 10
		i = index-22
	else:
		side = 3
		n = 10
		i = index-32
	var half_len := (n-1)*PITCH*0.5
	match side:
		0:
			return {"pos": Vector3(RING_WALL,0,half_len-i*PITCH), "yaw": PI/2}
		1:
			return {"pos": Vector3(half_len-i*PITCH,0,-RING_WALL), "yaw": PI}
		2:
			return {"pos": Vector3(-RING_WALL,0,-half_len+i*PITCH), "yaw": -PI/2}
		_:
			return {"pos": Vector3(-half_len+i*PITCH,0,RING_WALL), "yaw": 0.0}
