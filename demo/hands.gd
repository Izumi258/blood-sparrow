extends Node3D

const U := Vector3.UP
const X := Vector3.RIGHT
const Z := Vector3.BACK
const HALF := PI / 2
const HAND_L := preload("res://assets/models/characters/hands/Hand_Nails_low_L.gltf")
const HAND_R := preload("res://assets/models/characters/hands/Hand_Nails_low_R.gltf")
const POSE_KEYS := ["relax", "open", "grip", "pinch", "pinch_large", "hold"]
# 手模原尺寸约 0.21 米长，演示场景的牌体放大了，按同一视觉比例缩放。
const POSE_SCALE := 7.0
var row := []
var hands := []
var moving: Node3D
var winning: Node3D
var camera: Camera3D
var clock := 0.0
var paused := false
var mats := {}
var sound := AudioStreamPlayer.new()

func clicks():
	# Short ceramic impacts. Several slightly detuned contacts for the falling row.
	var samples := PackedByteArray()
	samples.resize(9000)
	var rng := RandomNumberGenerator.new()
	rng.seed = 52
	for i in 4500:
		var t := i / 44100.0
		var tone := sin(TAU * 1270 * t) + 0.5 * sin(TAU * 3240 * t)
		var snap := rng.randf_range(-1,1) * exp(-900*t)
		samples.encode_s16(i*2, int(10000*(snap + tone*exp(-154*t) + 0.55*sin(TAU*295*t)*exp(-80*t))))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 44100
	wav.data = samples
	sound.stream = wav
	sound.max_polyphony = 6
	add_child(sound)

func part(parent, shape, pos, dims, color):
	var obj := MeshInstance3D.new()
	parent.add_child(obj)
	obj.mesh = shape
	obj.position = pos
	obj.scale = dims
	if not mats.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(color)
		mat.roughness = 0.82
		mats[color] = mat
	obj.material_override = mats[color]
	return obj

func box(parent, p, dims, color):
	return part(parent, BoxMesh.new(), p, dims, color)

func oval(parent, p, dims, color):
	var m := SphereMesh.new()
	m.radial_segments = 14
	m.rings = 8
	return part(parent, m, p, dims, color)

func group():
	var n := Node3D.new()
	add_child(n)
	return n

func tile(p, number=0, angle=0.0):
	var n = group()
	n.position = p
	n.rotation.x = angle
	box(n, Z*0.04, Vector3(0.606,0.828,0.35),"eee2bf")
	box(n,-Z*0.17,Vector3(0.604,0.824,0.115),"98501d")
	box(n,-Z*0.231,Vector3(0.54,0.758,0.014),"bf7029")
	if number == 0:
		return n
	var patterns = [[],[4],[1,7],[0,4,8],[0,2,6,8],[0,2,4,6,8],[0,2,3,5,6,8],[0,4,8,6,2,3,5],[0,2,3,5,6,8,1,7],[0,1,2,3,4,5,6,7,8]]
	if number == 10:
		for j in [-1,1]:
			box(n, Vector3(j*0.145,0.07,0.22),Vector3(0.043,0.275,0.012),"ad2019")
			box(n, Vector3(0,0.07+j*0.128,0.22),Vector3(0.31,0.045,0.012),"ad2019")
		box(n,Z*0.22,Vector3(0.047,0.57,0.014),"ad2019")
	else:
		for k in patterns[number]:
			var center := Vector3((k%3-1)*0.176,(1-floorf(k/3.0))*0.215,0.22)
			var r := 0.37 if number==1 else 0.154
			var ink := "ad2019" if k==4 or number==2 else ("125346" if number%2 else "183358")
			oval(n,center,Vector3(r,r,0.018),ink)
			oval(n,center+Z*0.01,Vector3(r*0.51,r*0.51,0.012),"e9d9ad")
			oval(n,center+Z*0.016,Vector3(r*0.26,r*0.26,0.01),ink)
	return n

# 手模来自 Godot XR Tools 的低面数裸手（CC0），左右手各 26 根骨骼。
# 模型手掌法线朝 +X、手指朝 -Z；绕 Z 转 -90° 后手掌朝下、手指朝前。
func hand(side: int) -> void:
	var n = group()
	var right: bool = side > 0
	var skin := "7b8179" if side != 0 else "c68965"
	var sleeve := "433535" if side != 0 else "202229"
	var model: Node3D = (HAND_R if right else HAND_L).instantiate()
	model.name = "Hand"
	model.scale = Vector3.ONE*POSE_SCALE
	# 抵消腕骨相对原点的 27 毫米偏移，让 group 的原点正好落在腕关节。
	model.position = U*0.027176*POSE_SCALE
	model.rotation.z = -HALF
	n.add_child(model)
	var mesh: MeshInstance3D = model.find_child("mesh_*",true,false)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(skin)
	mat.roughness = 0.78
	mesh.set_surface_override_material(0,mat)
	var arm := CylinderMesh.new()
	arm.top_radius = 0.52
	arm.bottom_radius = 0.64
	arm.height = 13.0
	var forearm = part(n,arm,Z*6.9,Vector3.ONE,sleeve)
	forearm.rotation.x = HALF
	box(n,Z*0.30,Vector3(1.0,0.76,0.34),"514337")
	box(n,Z*0.48,Vector3(1.04,0.80,0.05),"af8650")
	var player := AnimationPlayer.new()
	model.add_child(player)
	var library := AnimationLibrary.new()
	var suffix := "R" if right else "L"
	for key in POSE_KEYS:
		library.add_animation(key,load("res://assets/models/characters/hands/pose_%s_%s.res" % [key,suffix]))
	player.add_animation_library("",library)
	player.play("relax",0.0)
	hands.append([n,player,"relax"])

func pose(index, p, grip, yaw, pitch, spread=0.0):
	var n = hands[index][0]
	n.position = p
	n.rotation = Vector3(pitch,yaw,0)
	var player: AnimationPlayer = hands[index][1]
	var target := "open" if spread > 0.3 else ("pinch" if grip > 0.3 else "relax")
	if target != hands[index][2]:
		hands[index][2] = target
		player.play(target,0.12)

func _ready():
	clicks()
	get_viewport().msaa_3d = Viewport.MSAA_2X
	camera = Camera3D.new()
	add_child(camera)
	camera.fov = 43
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("100f0d")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("ffe9da")
	env.ambient_light_energy = 0.37
	camera.environment = env
	var lamp := SpotLight3D.new()
	add_child(lamp)
	lamp.position = Vector3(-3,10,3)
	lamp.look_at(Vector3.ZERO)
	lamp.light_color = Color("ffe2b8")
	lamp.light_energy = 7.4
	lamp.spot_range = 21
	lamp.spot_angle = 44
	lamp.shadow_enabled = true
	lamp.shadow_bias = 1.3
	lamp.shadow_normal_bias = 1.5
	box(self,-U*0.17,Vector3(18,0.34,15),"194c42")
	for s in [-1,1]:
		box(self,Z*s*6.4,Vector3(17,0.42,0.81),"4d3025")
		box(self,X*s*7.65,Vector3(0.81,0.42,13),"4d3025")
		for i in 12:
			for j in 2:
				var n = tile(Vector3(s*6.2,0.24+j*0.48,i*0.62-4),0,HALF)
				n.rotation.y = HALF
	for i in 13:
		row.append(tile(Vector3((i-6)*0.62,0.42,2.35),[1,2,3,3,4,5,5,6,7,7,8,9,10][i]))
		tile(Vector3((i-6)*0.62,0.42,-4.9),0,PI)
	for i in 10:
		for j in 2:
			tile(Vector3((i-5)*0.62,0.24+j*0.48,-3.45),0,HALF)
	tile(Vector3(3.1,0.24,-3.45),0,HALF)
	moving = tile(Vector3.ZERO,2)
	winning = tile(Vector3.ZERO,10)
	for i in 4:
		tile(Vector3(-2.2+i*0.64,0.24,0.31),[8,3,1,4][i],-HALF)
		tile(Vector3(-2.2+i*0.64,0.24,-1.76),[6,5,9,8][i],-HALF)
	box(self,Vector3(-0.3,0.02,-0.72),Vector3(3.1,0.07,0.69),"252429")
	for s in [-1,1]:
		box(self,Vector3(s*1.05-0.3,0.065,-0.72),Vector3(0.37,0.028,0.09),"c78935")
	hand(1)
	hand(-1)
	hand(0)
	sample(0.0)

func _input(e):
	if e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_SPACE: paused = not paused
			KEY_R: clock = 0
			KEY_ESCAPE: get_tree().quit()

func _process(delta):
	if not paused:
		var last := clock
		clock = fmod(clock+delta,8.0)
		for cue in [[1.13,-13,1.4],[3.57,-5,1.0],[5.09,-7,0.92],[6.51,-7,1.2],[6.54,-4,0.83],[6.58,-9,1.08]]:
			if last < cue[0] and clock >= cue[0]:
				sound.volume_db = cue[1]
				sound.pitch_scale = cue[2]
				sound.play()
		sample(clock)

func sample(t):
	var take := smoothstep(0.32,1.05,t)
	var draw := smoothstep(1.17,2.18,t)
	var out := smoothstep(2.83,3.58,t)
	var release := smoothstep(3.63,4.2,t)
	var reveal := smoothstep(5.46,6.12,t)
	var turn := smoothstep(6.19,6.55,t)
	var leave := smoothstep(6.65,7.32,t)
	var start := Vector3(3.1,0.72,-3.45)
	var inspect := Vector3(3.4,1.74,2.94)
	var dest := Vector3(0.36,0.24,0.31)
	var p := start.lerp(inspect,draw).lerp(dest,out)
	p.y += 0.91*sin(PI*draw)+0.62*sin(PI*out)
	p.x += 0.31*sin(PI*draw)
	moving.position = p
	moving.rotation = Vector3(HALF*(1-draw-out)-0.39*(draw-out),-0.38*(draw-out),0)
	var idle := Vector3(4.3,0.55,6.7)
	var yaw := -0.38*(draw-out)+0.3*sin(PI*out)
	var pitch := 0.39*(draw-out)
	var contact := p+Basis(U,yaw)*Basis(X,pitch)*Vector3(0.355,0.55,0.92)
	var wrist := idle.lerp(contact,take).lerp(idle,release)
	wrist.y += 1.25*(sin(PI*take)+sin(PI*release))
	var pinch := smoothstep(0.95,1.16,t)-smoothstep(3.56,3.77,t)
	if t<4.4:
		pose(0,wrist,pinch,yaw,pitch)
		pose(1,Vector3(-4,1,7),0,0,0)
	else:
		for i in 2:
			var s := 1-2*i
			var top := 0.84*cos(HALF*turn)+0.46*sin(HALF*turn)
			var target := Vector3(3.33*s,top+0.48,3.42-0.61*turn)
			var palm := Vector3(3*s,1,6.8).lerp(target,reveal-leave)
			palm.y += 0.55*(sin(PI*reveal)+sin(PI*leave))
			pose(i,palm,0,0.11*s,0.04,turn)
	for n in row:
		n.rotation.x = -HALF*turn
		n.position.y = 0.418*cos(HALF*turn)+0.24*sin(HALF*turn)
		n.position.z = 2.35-0.46*sin(HALF*turn)-0.22*turn
	var play := smoothstep(4.46,5.1,t)
	var reach := smoothstep(3.94,4.43,t)-smoothstep(5.14,5.62,t)
	var q := Vector3(3.28,0.42,-4.9).lerp(Vector3(0.36,0.24,-1.76),play)
	q.y += 1.21*sin(PI*play)
	winning.position = q
	winning.rotation.x = PI+HALF*play
	pose(2,Vector3(3,1,-13).lerp(q-Vector3(0.355,-0.55,0.92),reach),reach,PI,0)
	var zoom := reveal-smoothstep(7.33,8.0,t)
	camera.position = Vector3(0.28*draw-0.28*out,7.85-1.0*zoom,8.7-1.4*zoom)
	camera.look_at(Vector3(0,0,0.05+1.21*zoom))
