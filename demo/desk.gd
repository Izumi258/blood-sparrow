extends Node3D

# 固定 1280×720 设计坐标，与窗口等比缩放无关。
const CENTER := Vector2(640, 360)
const IVORY := Color("e2d7bc")
const BRASS := Color("bc8950")
var camera := Camera3D.new()
var materials := {}
var cube := BoxMesh.new()
var tiles := Node3D.new()
var bindings := {}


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
	camera.position = Vector3(0, 7, 5)
	camera.look_at(Vector3.ZERO)
	camera.fov = 42
	camera.current = true
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("080e10")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c5dce3")
	env.ambient_light_energy = 0.47
	camera.environment = env
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-62, -29, 0)
	light.light_color = Color("fff0d6")
	light.light_energy = 0.57
	light.shadow_enabled = true
	light.directional_shadow_max_distance = 18
	add_child(light)
	box(self, Vector3(0,-0.24,-0.8), Vector3(13.8,0.45,6.6), Color("321e19"))
	var felt := box(self, Vector3(0,-0.028,-0.8), Vector3(13,0.055,6.1), Color("14443f"))
	var cloth := ShaderMaterial.new()
	cloth.shader = preload("res://demo/felt.gdshader")
	felt.material_override = cloth
	for side in [-1,1]:
		var edge := Vector3(6.65*side,0,-0.8)
		var rail := Vector3(0,0,-0.8 + side*3.17)
		box(self, edge, Vector3(0.38,0.19,6.7), Color("69382a"))
		box(self, rail, Vector3(13.1,0.19,0.32), Color("69382a"))
		box(self, edge + Vector3(-0.18*side,0.1,0), Vector3(0.025,0.015,6.7), BRASS)
		box(self, rail + Vector3(0,0.1,-0.14*side), Vector3(13,0.015,0.024), BRASS)
		for x in range(-6,7):
			box(self, rail + Vector3(x,0.1,0), Vector3(0.07,0.018,0.07), BRASS)
	add_child(tiles)


func clear_tiles() -> void:
	bindings.clear()
	remove_child(tiles)
	tiles.queue_free()
	tiles = Node3D.new()
	add_child(tiles)


# 从按钮中心投射到桌面。近端手牌朝向玩家，牌河平躺。
func bind_tile(control: Control, back := false, marked := false, latest := false) -> void:
	# 横置按钮的 get_rect() 已旋转；使用本地尺寸和中心，避免再次偏移。
	var rect := Rect2(control.position, control.size)
	var hand := rect.size.y >= 90
	var pixel := rect.get_center() - CENTER
	var focal := CENTER.y / tan(deg_to_rad(camera.fov * 0.5))
	var ray := camera.basis * Vector3(pixel.x / focal, -pixel.y / focal, -1)
	var depth := ((0.42 if hand else 0.14) - camera.position.y) / ray.y
	var unit := depth / focal
	var root := Node3D.new()
	tiles.add_child(root)
	root.position = camera.position + ray * depth
	var w := (rect.size.x - 2) * unit
	var h := (rect.size.y - 2) * unit
	if hand:
		root.basis = camera.basis
	else:
		root.rotation.x = -PI / 2
		var stretch := 1.0 / -ray.y
		if control.rotation != 0:
			w *= stretch
		else:
			h *= stretch
	root.rotate_object_local(Vector3.BACK, -control.rotation)
	var color := Color("cb7840") if back else (Color("ff9961") if marked else IVORY)
	var thick := 0.21 if hand else 0.12
	box(root, Vector3(0,0,-thick/2), Vector3(w,h,thick), Color("b89465"))
	box(root, Vector3.ZERO, Vector3(w,h,0.026), color)
	box(root, Vector3(0,0,0.016), Vector3(w-0.035,h-0.035,0.016), Color("813e26") if back else color)
	if latest:
		box(root, Vector3(0,0,-0.004), Vector3(w+0.05,h+0.05,0.025), Color("ff8727"))
	bindings[control] = root


func _process(_delta: float) -> void:
	# 二维手部轨迹抵达时才露出牌，避免动画途中重复显示。
	for control in bindings:
		bindings[control].visible = control.modulate.a > 0
