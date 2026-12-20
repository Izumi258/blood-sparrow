extends MeshInstance3D

# 以瓶底为零，剖面坐标为毫米。瓶身、瓶盖、拉环分别挂节点，供后续动作直接取用。
const PROFILE := [
	Vector2(0,0), Vector2(7,0), Vector2(7,2),
	Vector2(7,21), Vector2(4,34), Vector2(3.55,40)
]
const SIDES := 6
static var shared_body: ArrayMesh
static var shared_cap: ArrayMesh
static var shared_ring: ArrayMesh
static var shared_mouth: ArrayMesh
static var shared_finish: StandardMaterial3D
static var shared_mouth_finish: StandardMaterial3D
var bottle: MeshInstance3D
var cap: MeshInstance3D
var ring: MeshInstance3D
var mouth: MeshInstance3D


func _init() -> void:
	if shared_finish == null:
		shared_finish = finish()
		shared_body = lathe(PROFILE,SIDES,true,false,0.0)
		shared_cap = lathe([Vector2(4,0),Vector2(4,1.3)],SIDES,false,true,40.3)
		shared_ring = make_ring()
		shared_mouth = make_mouth()
		shared_mouth_finish = mouth_finish()
	bottle = make_part("Bottle",shared_body)
	cap = make_part("Cap",shared_cap)
	cap.position.y = 0.0403
	ring = make_part("Ring",shared_ring,cap)
	ring.position.y = -0.0403
	mouth = make_part("Mouth",shared_mouth,bottle)
	mouth.material_override = shared_mouth_finish
	# 瓶轴斜放，拉环朝上，瓶身平面贴毡。
	basis = Basis(Vector3.UP,-1.39) * Basis(Vector3.RIGHT,-PI/2)
	scale = Vector3.ONE * 0.86
	position = Vector3.UP * (0.007*cos(PI/SIDES)*scale.x + 0.00015) - basis.y * 0.021


func make_part(title: String, shape: ArrayMesh, parent: Node3D = null) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = title
	part.mesh = shape
	part.material_override = shared_finish
	(parent if parent != null else self).add_child(part)
	return part


static func finish() -> StandardMaterial3D:
	var image := Image.create(96,96,false,Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1948
	for y in 96:
		for x in 96:
			var tint := Color("4b3023")
			if y < 10:
				tint = Color("211919") if y not in [3,7] else Color("513622")
			elif y >= 91:
				tint = Color("90aba1") if x%4 or y >= 94 else Color("536a64")
			elif y >= 79:
				tint = Color("2c1c18") if y != 86 else Color("6f4b32")
			elif y >= 66:
				if x%3 == 0 and y%3 == 0:
					tint = Color("8a6243")
				elif x%3 == 1 and y%3 == 1:
					tint = Color("332019")
			elif y >= 49:
				var edge := absi(x%8-4)
				if y%8 == edge:
					tint = Color("765137")
				elif y%8 == edge+1:
					tint = Color("3b261c")
			# 两条断续的窗光与零星磨痕，标签另用旧纸色。
			if x%48 in [8,9,10,36] and y%19 < 16:
				tint = tint.lightened(0.12 if x%48 == 9 else 0.05)
			if rng.randf() < 0.055:
				tint = tint.darkened(0.23)
			if y >= 10 and y < 40:
				# 灰象牙纸底，边缘先磨暗，露出不均匀的旧纸纤维。
				tint = Color("c9b995")
				var edge_wear := mini(y-10,39-y)
				if edge_wear < 2 and (x*7+y*3)%5 != 0:
					tint = Color("8e6c4b")
				elif (x*17+y*23+x*y)%47 < 3:
					# 茶色水渍，控制在少量像素，保留标签辨识度。
					tint = Color("a18761")
				if (x*5+y*11)%101 < 4:
					tint = tint.darkened(0.20)
				# 断续细划痕：部分擦白、部分擦暗，不使用平滑笔刷。
				if (x*3+y*5)%41 < 2 and y > 12 and y < 37:
					tint = Color("e0d1ae")
				if (x*11+y*7)%83 < 2 and y > 13 and y < 38:
					tint = Color("796047")
			elif y == 95:
				tint = Color.WHITE
			image.set_pixel(x,y,tint)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(image)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.roughness = 0.48
	mat.metallic_specular = 0.22
	return mat


static func lathe(profile: Array, sides: int, bottom: bool, top: bool, uv_offset: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for row in profile.size()-1:
		for side in sides:
			for corner in [0,1,2,0,2,3]:
				var p: Vector2 = profile[row + int(corner in [1,2])]
				var u := float(side + int(corner >= 2))/sides
				var angle := TAU*u - PI/sides
				var v := clampf(roundf((p.y+uv_offset)*96/42)/96,0.005,0.98)
				st.set_uv(Vector2(u,v))
				st.add_vertex(Vector3(sin(angle)*p.x,p.y,cos(angle)*p.x)*0.001)
	for is_top in [false,true]:
		if (is_top and not top) or (not is_top and not bottom):
			continue
		var p: Vector2 = profile.back() if is_top else profile.front()
		var center := Vector3(0,p.y,0)*0.001
		for side in sides:
			var a := TAU*side/sides - PI/sides
			var b := TAU*(side+1)/sides - PI/sides
			st.set_uv(Vector2(0.5,0.98 if is_top else 0.005))
			st.add_vertex(center)
			st.add_vertex(Vector3(sin(b if is_top else a)*p.x,p.y,cos(b if is_top else a)*p.x)*0.001)
			st.add_vertex(Vector3(sin(a if is_top else b)*p.x,p.y,cos(a if is_top else b)*p.x)*0.001)
	st.generate_normals()
	return st.commit()


static func mouth_finish() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.roughness = 0.58
	return mat


static func mouth_vertex(st: SurfaceTool, point: Vector3, color: Color) -> void:
	st.set_color(color)
	st.set_uv(Vector2.ZERO)
	st.add_vertex(point)


static func make_mouth() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var rim := Color("b07b4d")
	var inside := Color("17110f")
	for side in SIDES:
		var a := TAU*side/SIDES - PI/SIDES
		var b := TAU*(side+1)/SIDES - PI/SIDES
		var outer_a := Vector3(sin(a)*3.65,40,cos(a)*3.65)*0.001
		var outer_b := Vector3(sin(b)*3.65,40,cos(b)*3.65)*0.001
		var inner_a := Vector3(sin(a)*2.55,40,cos(a)*2.55)*0.001
		var inner_b := Vector3(sin(b)*2.55,40,cos(b)*2.55)*0.001
		# 六边形瓶口沿，明确区分外轮廓和喝入口。
		for point in [outer_a,inner_b,outer_b,outer_a,inner_a,inner_b]:
			mouth_vertex(st,point,rim)
		# 内腔略微下沉，避免瓶口被看成实心黑色截面。
		var floor_a := Vector3(sin(a)*2.55,38.5,cos(a)*2.55)*0.001
		var floor_b := Vector3(sin(b)*2.55,38.5,cos(b)*2.55)*0.001
		mouth_vertex(st,Vector3(0,38.5,0)*0.001,inside)
		mouth_vertex(st,floor_b,inside)
		mouth_vertex(st,floor_a,inside)
	st.generate_normals()
	return st.commit()


static func make_ring() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in 4:
		for corner in [0,1,2,0,2,3]:
			var a := TAU*(side+int(corner >= 2))/4
			var radius := 2.95 if corner in [1,2] else 2.23
			var h := cos(a)*radius
			st.set_uv(Vector2(0.5,0.995))
			st.add_vertex(Vector3(sin(a)*radius,37+h,4.55-h*0.23)*0.001)
	st.generate_normals()
	return st.commit()
