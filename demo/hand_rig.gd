extends Node3D

## 可复用的手模：腕关节对齐、手型切换、抓握点与实体牌绑定。
const HAND_L := preload("res://assets/models/characters/hands/Hand_Nails_low_L.gltf")
const HAND_R := preload("res://assets/models/characters/hands/Hand_Nails_low_R.gltf")
const POSE_KEYS := ["relax", "open", "grip", "pinch", "pinch_large", "hold"]
const WRIST_OFFSET := 0.027176
# 捏合手型下拇指尖与食指尖的中点，相对腕关节。手模掌面朝 -Y（掌朝下），
# 右手拇指/食指在 -X 侧，左手镜像到 +X。
const GRIP_R := Vector3(-0.030, -0.045, -0.097)
const GRIP_L := Vector3(0.030, -0.045, -0.097)

var right := true
var size := 1.0
var pose := "relax"
var model: Node3D
var skeleton: Skeleton3D
var player: AnimationPlayer
var grip := Node3D.new()
var bound: Node3D
var bound_local := Transform3D.IDENTITY
var bound_offset := Vector3.ZERO


func setup(is_right: bool, tint: Color, scale := 1.0) -> void:
	right = is_right
	size = scale
	model = (HAND_R if right else HAND_L).instantiate()
	model.name = "Hand"
	model.scale = Vector3.ONE*size
	model.position = Vector3(0,WRIST_OFFSET*size,0)
	# 左右手模互为镜像：右手掌面朝 -X，左手指向 +X。分别转 ±90°，两手都掌朝下、手指朝 -Z。
	model.rotation.z = PI/2 if right else -PI/2
	add_child(model)
	skeleton = model.find_child("Skeleton3D",true,false)
	var mesh: MeshInstance3D = model.find_child("mesh_*",true,false)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = 0.78
	mesh.set_surface_override_material(0,mat)
	var player_node := AnimationPlayer.new()
	model.add_child(player_node)
	player = player_node
	var library := AnimationLibrary.new()
	var suffix := "R" if right else "L"
	for key in POSE_KEYS:
		library.add_animation(key,load("res://assets/models/characters/hands/pose_%s_%s.res" % [key,suffix]))
	player.add_animation_library("",library)
	player.play("relax",0.0)
	grip.name = "Grip"
	grip.position = (GRIP_R if right else GRIP_L)*size
	add_child(grip)


func set_pose(name: String, blend := 0.0) -> void:
	if name == pose:
		return
	pose = name
	player.play(name,blend)


## 把腕关节放到让抓握点落在 point 的位置。pitch 为绕 X 的腕部俯仰，yaw 为绕 Y 的转向，
## roll 为绕 Z 的旋前/旋后，让手掌在动作里有翻转而不是整只手僵着。
func aim(point: Vector3, pitch: float, yaw := 0.0, roll := 0.0) -> void:
	rotation = Vector3(pitch,yaw,roll)
	position = point-basis*grip.position


func grip_position() -> Vector3:
	return grip.global_position


## 抓住实体牌：牌的位置跟随抓握点，姿态由调用方指定，便于翻面和落到固定牌位。
## offset 为世界坐标下的额外偏移，例如让牌挂在指尖下方而不是埋进手掌。
func carry(tile: Node3D, point: Vector3, tile_basis: Basis, pitch: float, yaw := 0.0, offset := Vector3.ZERO, roll := 0.0) -> void:
	aim(point,pitch,yaw,roll)
	bound = tile
	bound_local = Transform3D(grip.global_basis.inverse()*tile_basis,Vector3.ZERO)
	bound_offset = offset
	sync()


func release() -> void:
	bound = null


func sync() -> void:
	if is_instance_valid(bound):
		var xf := grip.global_transform*bound_local
		xf.origin += bound_offset
		bound.global_transform = xf


func idle(point: Vector3, pitch := -0.3, yaw := 0.0) -> void:
	release()
	aim(point,pitch,yaw)
	set_pose("relax")
