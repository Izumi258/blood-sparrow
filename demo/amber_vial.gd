extends MeshInstance3D

# 以瓶底为零，剖面坐标为毫米。白标直接占用瓶身的一圈，避免远景闪面。
const PROFILE := [
	Vector2(0,0), Vector2(6,0), Vector2(7,1), Vector2(7,2.3),
	Vector2(6.7,2.6), Vector2(7,3), Vector2(7,4.6), Vector2(7,17.6),
	Vector2(7,21), Vector2(6.4,25), Vector2(4,33), Vector2(3.45,35),
	Vector2(3.45,37.6), Vector2(3.9,38), Vector2(3.55,40),
	Vector2(4,40.3), Vector2(4,41.6), Vector2(3.55,42), Vector2(0,42)
]
const SIDES := 12
static var shared_mesh: ArrayMesh


func _init() -> void:
	if shared_mesh == null:
		shared_mesh = make_mesh()
	mesh = shared_mesh
	# 瓶轴斜放，拉环朝上，瓶身平面贴毡。
	basis = Basis(Vector3.UP,-1.39) * Basis(Vector3.RIGHT,-PI/2)
	scale = Vector3.ONE * 0.86
	position = Vector3.UP * (0.007*cos(PI/SIDES)*scale.x + 0.00015) - basis.y * 0.021


static func finish() -> StandardMaterial3D:
	var image := Image.create(96,96,false,Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1948
	for y in 96:
		for x in 96:
			var tint := Color("692e12")
			if y < 10:
				tint = Color("1f1416") if y not in [3,7] else Color("583126")
			elif y >= 91:
				tint = Color("bbb9b3") if x%4 or y >= 94 else Color("777171")
			elif y >= 79:
				tint = Color("381911") if y != 86 else Color("945333")
			elif y >= 66:
				if x%3 == 0 and y%3 == 0:
					tint = Color("b37242")
				elif x%3 == 1 and y%3 == 1:
					tint = Color("401a10")
			elif y >= 49:
				var edge := absi(x%8-4)
				if y%8 == edge:
					tint = Color("92532c")
				elif y%8 == edge+1:
					tint = Color("502210")
			# 两条断续的窗光与零星磨痕，白纸不染色。
			if x%48 in [8,9,10,36] and y%19 < 16:
				tint = tint.lightened(0.21 if x%48 == 9 else 0.08)
			if rng.randf() < 0.055:
				tint = tint.darkened(0.23)
			if y >= 10 and y < 40 or y == 95:
				tint = Color.WHITE
			image.set_pixel(x,y,tint)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(image)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.roughness = 0.32
	mat.metallic_specular = 0.32
	return mat


static func make_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(finish())
	st.set_smooth_group(-1)
	for row in PROFILE.size()-1:
		for side in SIDES:
			var corners := [0,1,2,0,2,3]
			if row == 0:
				corners = [0,1,2]
			elif row == PROFILE.size()-2:
				corners = [0,2,3]
			for corner in corners:
				var p: Vector2 = PROFILE[row + int(corner in [1,2])]
				var u := float(side + int(corner >= 2))/SIDES
				var angle := TAU*u - PI/SIDES
				var v := clampf(roundf(p.y*96/42)/96,0.005,0.98)
				st.set_uv(Vector2(u,v))
				st.add_vertex(Vector3(sin(angle)*p.x,p.y,cos(angle)*p.x)*0.001)
	# 盖沿下折的小舌片把拉环接到银盖上。
	for corner in [0,1,2,0,2,3]:
		var top: bool = corner in [1,2]
		st.set_uv(Vector2(0.5,0.995))
		st.add_vertex(Vector3(1.65 if corner >= 2 else -1.65,40.6 if top else 39.3,3.8 if top else 4.05)*0.001)
	# 白色开口拉环，随瓶肩向外悬出。
	for side in 10:
		for corner in [0,1,2,0,2,3]:
			var a := TAU*(side+int(corner >= 2))/10
			var radius := 2.95 if corner in [1,2] else 2.23
			var h := cos(a)*radius
			st.set_uv(Vector2(0.5,0.995))
			st.add_vertex(Vector3(sin(a)*radius,37+h,4.55-h*0.23)*0.001)
	st.generate_normals()
	return st.commit()
