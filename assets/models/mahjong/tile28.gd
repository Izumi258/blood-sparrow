extends MeshInstance3D
## One shared mesh. A hidden tile always uses a blank face, even when flipped.
const MODEL = "res://assets/models/mahjong/tile28.glb"
const TINT := Color("d9bc8d")
static var shared: Mesh
static var faces := {}
static var front := -1

func _init(id: int = -1) -> void:
	if shared == null:
		var scene: Node
		if ResourceLoader.exists(MODEL):
			scene = load(MODEL).instantiate()
		else:
			# 便携启动没有编辑器的导入缓存，直接解析原始 GLB 与相邻图集。
			var reader := GLTFDocument.new()
			var state := GLTFState.new()
			var error := reader.append_from_file(MODEL, state)
			assert(error == OK, error_string(error))
			scene = reader.generate_scene(state)
		var model = scene if scene is MeshInstance3D else scene.find_children("*", "MeshInstance3D")[0]
		shared = model.mesh
		scene.free()
		for s in shared.get_surface_count():
			var material := shared.surface_get_material(s) as StandardMaterial3D
			# 牌面和倒角共用象牙底色；朝向产生的明暗交给桌灯。
			material.albedo_color = TINT
			material.roughness = 0.88
			material.metallic_specular = 0.10
			material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			if material.resource_name == "Face":
				front = s
		assert(front >= 0)
	mesh = shared
	set_tile(id)

static func slot(id: int) -> int:
	if id < 0 or id >= 108:
		return 24
	return 27 if id == 24 else (28 if id == 60 else id >> 2)

func set_tile(id: int) -> void:
	var index := slot(id)
	if not faces.has(index):
		var mat := shared.surface_get_material(front).duplicate() as StandardMaterial3D
		mat.uv1_offset = Vector3((index % 8) / 8.0, (index >> 3) / 4.0, 0)
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		faces[index] = mat
	set_surface_override_material(front, faces[index])
