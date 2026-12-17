extends Node3D

## 可复用的手模：腕关节对齐、手型切换、抓握点与实体牌绑定。
const HAND_L := preload("res://assets/models/characters/hands/Hand_Nails_low_L.gltf")
const HAND_R := preload("res://assets/models/characters/hands/Hand_Nails_low_R.gltf")
const POSE_KEYS := ["relax", "open", "grip", "pinch", "pinch_large", "hold"]
const WRIST_OFFSET := 0.027176
# 捏合手型下拇指尖与食指尖的中点，相对腕关节；已包含掌朝下旋转。
const GRIP_LOCAL := Vector3(0.024, 0.016, -0.055)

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


func setup(is_right: bool, tint: Color, sleeve: Color, scale := 1.0) -> void:
	right = is_right
	size = scale
	model = (HAND_R if right else HAND_L).instantiate()
	model.name = "Hand"
	model.scale = Vector3.ONE*size
	model.position = Vector3(0,WRIST_OFFSET*size,0)
	model.rotation.z = -PI/2
	add_child(model)
	skeleton = model.find_child("Skeleton3D",true,false)
	var mesh: MeshInstance3D = model.find_child("mesh_*",true,false)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = 0.78
	mesh.set_surface_override_material(0,mat)
	# 手模不含前臂，这里补一段随腕转动的袖子，正式版替换成角色手臂。
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.030*size
	cyl.bottom_radius = 0.038*size
	cyl.height = 0.16*size
	var arm := MeshInstance3D.new()
	arm.mesh = cyl
	arm.material_override = _material(sleeve)
	arm.position = Vector3(0,0,0.10*size)
	arm.rotation.x = PI/2
	add_child(arm)
	var cuff := MeshInstance3D.new()
	var cuff_mesh := BoxMesh.new()
	cuff_mesh.size = Vector3(0.070,0.045,0.022)*size
	cuff.mesh = cuff_mesh
	cuff.material_override = _material(Color("514337"))
	cuff.position = Vector3(0,0,0.035*size)
	add_child(cuff)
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
	grip.position = GRIP_LOCAL*size
	add_child(grip)


func _material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.86
	return mat


func set_pose(name: String, blend := 0.0) -> void:
	if name == pose:
		return
	pose = name
	player.play(name,blend)


## 把腕关节放到让抓握点落在 point 的位置。pitch 为绕 X 的腕部俯仰，yaw 为绕 Y 的转向。
func aim(point: Vector3, pitch: float, yaw := 0.0) -> void:
	rotation = Vector3(pitch,yaw,0)
	position = point-basis*(GRIP_LOCAL*size)


func grip_position() -> Vector3:
	return to_global(GRIP_LOCAL*size)


## 抓住实体牌：牌的位置跟随抓握点，姿态由调用方指定，便于翻面和落到固定牌位。
## offset 为世界坐标下的额外偏移，例如让牌挂在指尖下方而不是埋进手掌。
func carry(tile: Node3D, point: Vector3, tile_basis: Basis, pitch: float, yaw := 0.0, offset := Vector3.ZERO) -> void:
	aim(point,pitch,yaw)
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
