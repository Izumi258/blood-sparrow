extends Node3D

const Display = preload("res://demo/readout.gd")
const BRASS := Color("b88650")
const IRON := Color("353632")
const SEAL := Color("171615")
const SIZE := 0.46
const HALF_WIDTH := 0.161*SIZE
# 桌子边框宽 90 毫米（外框 830、绒面 650）。底座缩放后必须正好铺满边框，
# 所以底座深度按 1/SIZE 反推，并把整台机器抬到右侧木框上，底座压进木面约 4 毫米。
const RAIL := 0.090
const BASE_DEPTH := RAIL/SIZE
const BASE_FRONT := 0.050
const RAIL_CENTER := 0.370
var displays := []
var face := Node3D.new()
var enamel := ShaderMaterial.new()
var materials := {}
var desk: Node3D


## PS1 风格零件：沿用桌子的单位方块，材质改成硬边分段、去高光、粗糙，颜色保持少量色阶。
func part(parent: Node3D, at: Vector3, dimensions: Vector3, tint: Color) -> MeshInstance3D:
	if not materials.has(tint):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = tint
		mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		mat.roughness = 0.93
		materials[tint] = mat
	var node := MeshInstance3D.new()
	node.mesh = desk.cube
	node.material_override = materials[tint]
	node.position = at
	node.scale = dimensions
	parent.add_child(node)
	return node


func mount(host) -> void:
	desk = host
	name = "BloodMeter"
	desk.add_child(self)
	# 局部 +Z 是表盘正面，转向桌面左侧；局部 +X 指向玩家。
	# 整台机器落在右侧木框上：底座中心对准边框中心线，前沿仍是局部 +Z 的 0.050。
	position = Vector3(RAIL_CENTER+(BASE_FRONT-BASE_DEPTH/2)*SIZE,0.014,-0.038)
	scale = Vector3.ONE*SIZE
	rotation.y = -PI/2
	enamel.shader = preload("res://demo/enamel.gdshader")
	part(self,Vector3(0,-0.0049,BASE_FRONT-BASE_DEPTH/2),Vector3(0.322,0.0163,BASE_DEPTH),SEAL)
	# 两道黄铜压条沿底座长边压住木框，让计数器看起来是嵌进边框而不是摆上去。
	for side in [-1,1]:
		part(self,Vector3(0,0.0038,BASE_FRONT-BASE_DEPTH/2+side*(BASE_DEPTH/2-0.002)),Vector3(0.318,0.0014,0.0034),BRASS)
	part(self,Vector3(0,0.011,-0.033),Vector3(0.312,0.018,0.155),IRON)
	part(self,Vector3(0,0.063,-0.025),Vector3(0.302,0.096,0.048),IRON)
	add_child(face)
	face.position = Vector3(0,0.080,0.025)
	face.rotation.x = deg_to_rad(-27)
	part(face,Vector3(0,0,-0.014),Vector3(0.312,0.136,0.036),IRON).material_override = enamel
	for side in [-1,1]:
		part(face,Vector3(0,side*0.064,0.005),Vector3(0.311,0.003,0.003),BRASS)
		for y in [-0.056,0.056]:
			var bolt := drum(face,Vector3(side*0.147,y,0.005),0.004,0.004,BRASS)
			bolt.rotation.x = PI/2
			part(face,Vector3(side*0.147,y,0.0071),Vector3(0.006,0.001,0.0005),SEAL).rotation.z = side*0.55
	for seat in 2:
		build_side(desk,seat)


func build_side(desk, seat: int) -> void:
	var side := 1 if seat == 0 else -1
	var x := side*0.070
	part(face,Vector3(x,0.005,0.005),Vector3(0.136,0.097,0.006),Color("755337"))
	part(face,Vector3(x,0.005,0.008),Vector3(0.132,0.093,0.004),SEAL)
	var glass: MeshInstance3D = part(face,Vector3(x,0.005,0.010),Vector3(0.125,0.086,0.002),Color("1a0c05"))
	glass.material_override = glass.material_override.duplicate()
	glass.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var display := Display.new()
	face.add_child(display)
	display.position = Vector3(x,0.005,0.0115)
	display.setup(seat)
	displays.append(display)
	for i in 12:
		part(face,Vector3(x-0.037+i*0.007,-0.052,0.005),Vector3(0.003,0.010,0.002),SEAL)
	part(face,Vector3(x-0.054,-0.052,0.005),Vector3(0.017,0.011,0.003),Color("452418"))
	display.lamp = part(face,Vector3(x-0.054,-0.052,0.007),Vector3(0.014,0.008,0.002),BRASS)
	display.lamp.material_override = display.light
	display.lamp.hide()
	var pump := Node3D.new()
	pump.name = "Compressor%d" % seat
	add_child(pump)
	display.compressor = pump
	pump.position = Vector3(x,0,-0.076)
	drum(pump,Vector3(0,0.084,0),0.029,0.134,IRON)
	for i in 8:
		drum(pump,Vector3(0,0.065+0.011*i,0),0.035,0.004,Color("645344"))
	for y in [0.041,0.149]:
		drum(pump,Vector3(0,y,0),0.034,0.012,BRASS)
	drum(pump,Vector3(0,0.161,0),0.030,0.014,IRON)
	drum(pump,Vector3(0,0.170,0),0.012,0.008,BRASS)
	for i in 4:
		var angle := i*PI/2 + PI/4
		drum(pump,Vector3(cos(angle)*0.025,0.169,sin(angle)*0.025),0.003,0.005,BRASS)
	for port in 2:
		var y := 0.045+port*0.034
		var z := -0.014-port*0.014
		for k in 3:
			var nut := drum(self,Vector3(side*(0.154+0.009*k),y,z),
				0.012-k*0.0015,0.010,BRASS if k!=1 else IRON)
			nut.rotation.z = PI/2
		var path := [Vector3(side*0.175,y,z), Vector3(side*0.195,y,z),
			Vector3(side*0.223,0.029+port*0.011,-0.045-port*0.021)]
		# 两条软管分开走桌沿，绕开道具，从各自座位的桌边垂下。
		var edge := (0.415 + side*0.038)/SIZE
		path.append_array([Vector3(side*(edge-0.148),0.010,-0.100-port*0.028),
			Vector3(side*(edge-0.065),0.008,-0.035-port*0.037),
			Vector3(side*(edge-0.025-port*0.031),0.008,0.125),
			Vector3(side*(edge+0.002),0.004,0.225+port*0.036),
			Vector3(side*(edge+0.026),-0.070,0.260+port*0.036)])
		display.hoses.append(tube(path,port))


func drum(parent: Node3D, at: Vector3, radius: float, height: float, tint: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	# 六棱柱代替圆柱，轮廓和明暗面都变成硬折线。
	mesh.radial_segments = 6
	mesh.rings = 1
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	node.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mat.roughness = 0.93
	node.material_override = mat
	parent.add_child(node)
	node.position = at
	return node


func tube(path: Array, port: int) -> MeshInstance3D:
	# 软管截面由十边改成六边，配合硬折光形成低多边形管路。
	var sides := 6
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var points := PackedVector3Array()
	for i in range(path.size()-1):
		for j in 10:
			points.append(path[i].cubic_interpolate(path[i+1],path[maxi(i-1,0)],path[mini(i+2,path.size()-1)],j/10.0))
	points.append(path.back())
	var up := Vector3.UP
	var length := 0.0
	for i in points.size():
		var tangent := (points[mini(i+1,points.size()-1)]-points[maxi(0,i-1)]).normalized()
		up = up.slide(tangent).normalized()
		if i:
			length += points[i].distance_to(points[i-1])
		for j in sides:
			var normal := up.rotated(tangent,j*TAU/sides)
			mesh.set_normal(normal)
			mesh.set_uv(Vector2(length,port))
			mesh.add_vertex(points[i]+normal*0.0065)
			if i:
				var k := i*sides+j
				var next := i*sides+(j+1)%sides
				for id in [k-sides,k,next,next,next-sides,k-sides]:
					mesh.add_index(id)
	var node := MeshInstance3D.new()
	node.mesh = mesh.commit()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://demo/hose.gdshader")
	node.material_override = mat
	add_child(node)
	return node
