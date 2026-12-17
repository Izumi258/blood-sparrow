extends Node3D

# 立直棒直接用用户提供的 3mf 打印模型（art/source/tenbou），转换脚本把顶面的圆形
# 浅坑按“平、朝上、落在 2.0 毫米那一层”挑出来，分别给红墨与黑墨材质；棒身 69×7×3 毫米。
# 轻的东西在空中会被带着翻，落在呢面只弹起几毫米，滑一小段就停住。
# 物理量按“羽毛感”取值：重力与摩擦被放大、弹性被压小，读起来比牌轻得多。
const LENGTH := 0.069
const WIDTH := 0.007
const THICK := 0.003
const IVORY := Color("f0e2d2")
const INKS := {"dot_red": Color("c0273a"), "dot_black": Color("2a2724"), "body": Color("f0e2d2")}
const FILES := {100: "100", 1000: "1k", 5000: "5k", 10000: "10k"}
# 模型顶面已经雕出点坑，这里只在坑底压一片对应颜色的圆片当墨；
# 坐标沿用实物照片的点阵（沿棒长、沿棒宽的比例），坑距与模型一致。
const MARKS := {
	100: {"radius": 0.0010, "dots": [
		[-0.0522, -0.314, "black"], [-0.0522, 0.314, "black"], [-0.0130, -0.314, "black"], [-0.0130, 0.314, "black"],
		[0.0130, -0.314, "black"], [0.0130, 0.314, "black"], [0.0522, -0.314, "black"], [0.0522, 0.314, "black"]]},
	1000: {"radius": 0.0012, "dots": [[0.0, 0.0, "red"]]},
	5000: {"radius": 0.0010, "dots": [
		[-0.0348, -0.314, "red"], [-0.0348, 0.314, "red"], [0.0, 0.0, "red"],
		[0.0348, -0.314, "red"], [0.0348, 0.314, "red"]]},
	10000: {"radius": 0.0010, "dots": [
		[-0.0710, -0.314, "red"], [-0.0710, 0.314, "red"], [-0.0355, -0.314, "red"], [-0.0355, 0.314, "red"],
		[0.0, -0.314, "red"], [0.0, 0.314, "red"], [0.0355, -0.314, "red"], [0.0355, 0.314, "red"],
		[0.0710, -0.314, "red"], [0.0710, 0.314, "red"],
		[-0.1406, 0.0, "black"], [0.1406, 0.0, "black"]]},
}
const GRAVITY := 6.4
const BOUNCE := 0.14
const FRICTION := 5.0
const DRAG := 0.5
const SPIN_DRAG := 1.8
const LIMIT := 0.06
static var _cache := {}

var settled := false
var kind := 1000
var rebound := 0.0
var rest_y := THICK * 0.5
var yaw := 0.0
var _velocity := Vector3.ZERO
var _roll := 0.0
var _spin := 0.0
var _flat := 0.0
var _delay := 0.0
var _clock := 0.0
var _bounced := false
var _running := false


func _ready() -> void:
	var body := MeshInstance3D.new()
	body.mesh = _tenbou_mesh(kind)
	add_child(body)
	var layout: Dictionary = MARKS.get(kind, MARKS[1000])
	var disc := CylinderMesh.new()
	disc.top_radius = layout.radius
	disc.bottom_radius = layout.radius
	disc.height = 0.00012
	disc.radial_segments = 16
	for dot in layout.dots:
		var face := MeshInstance3D.new()
		face.mesh = disc
		var ink := StandardMaterial3D.new()
		ink.albedo_color = INKS["dot_" + dot[2]]
		ink.roughness = 0.6
		face.material_override = ink
		face.position = Vector3(float(dot[0]) * LENGTH, 0.00056, float(dot[1]) * WIDTH)
		add_child(face)
	_paint()


# 已经躺在盘上的棒：直接摆位，用于上一局留存的立直注。
func rest_at(target: Vector3, angle := 0.0) -> void:
	position = target
	yaw = angle
	_roll = 0.0
	_velocity = Vector3.ZERO
	_running = false
	settled = true
	_paint()


# 新投入的棒：手套松手后只剩最后几厘米。近座是轻推，对座是隔着桌子抛过来。
func launch(target: Vector3, index: int, seat: int) -> void:
	yaw = 0.0 if index < 6 else 0.10
	rest_y = target.y
	if seat == 0:
		position = target + Vector3(0, 0.018, 0.018)
		_velocity = Vector3(0, -0.03, -0.12)
		_spin = 0.4
	else:
		position = target + Vector3(0, 0.085, -0.085)
		_velocity = Vector3(0, -0.05, 0.55)
		_spin = 13.0
	_velocity = _velocity.rotated(Vector3.UP, yaw)
	_delay = 0.30
	_clock = 0.0
	_bounced = false
	rebound = 0.0
	_flat = 0.0
	_running = true
	settled = false
	visible = false
	_paint()


func advance(delta: float) -> void:
	if not _running or settled:
		return
	_clock += delta
	if _clock < _delay:
		return
	var steps := maxi(1, ceili(delta / 0.004))
	for i in steps:
		_step(delta / steps)


func _step(dt: float) -> void:
	_velocity.y -= GRAVITY * dt
	_velocity *= 1.0 - DRAG * dt
	position += _velocity * dt
	_roll += _spin * dt
	_spin *= 1.0 - SPIN_DRAG * dt
	if position.y <= rest_y:
		position.y = rest_y
		position.x = clampf(position.x, -LIMIT, LIMIT)
		position.z = clampf(position.z, -LIMIT, LIMIT)
		if _velocity.y < 0.0:
			_velocity.y = -_velocity.y * BOUNCE
			_velocity.x *= 0.38
			_velocity.z *= 0.38
			_spin *= 0.35
			_flat = round(_roll / TAU) * TAU
			_bounced = true
		_velocity.x = move_toward(_velocity.x, 0.0, FRICTION * dt)
		_velocity.z = move_toward(_velocity.z, 0.0, FRICTION * dt)
		_roll = lerpf(_roll, _flat, minf(1.0, 9.0 * dt))
	if _bounced:
		rebound = maxf(rebound, position.y - rest_y)
	if _bounced and absf(_velocity.y) < 0.08 and Vector2(_velocity.x, _velocity.z).length() < 0.04 and absf(_spin) < 1.2:
		position.y = rest_y
		_roll = _flat
		settled = true
		_running = false
		visible = true
	_paint()


func _paint() -> void:
	basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, _roll)

# 读取 art/source/tenbou 转出的 OBJ：按 g/usemtl 分组，每组一个表面，各自上色。
# 法线按面积加权求一遍，模型自带的平滑感不会丢，也不依赖引擎的 OBJ 导入器。
static func _tenbou_mesh(value: int) -> ArrayMesh:
	if _cache.has(value):
		return _cache[value]
	var file: String = FILES.get(value, "1k")
	var body := FileAccess.get_file_as_string("res://assets/models/tenbou/%s.obj" % file)
	var verts := []
	var groups := {}
	var order := []
	var current := "body"
	for line in body.replace("\r", "").split("\n"):
		var parts := line.split(" ", false)
		if parts.size() < 2:
			continue
		if parts[0] == "v":
			verts.append(Vector3(float(parts[1]), float(parts[2]), float(parts[3])))
		elif parts[0] == "g":
			current = parts[1]
			if not groups.has(current):
				groups[current] = PackedInt32Array()
				order.append(current)
		elif parts[0] == "f":
			var face := []
			for i in range(1, parts.size()):
				face.append(int(parts[i].split("/")[0]) - 1)
			for i in range(1, face.size() - 1):
				groups[current].append_array([face[0], face[i], face[i + 1]])
	var normals := []
	normals.resize(verts.size())
	for i in normals.size():
		normals[i] = Vector3.ZERO
	for name in order:
		var idx: PackedInt32Array = groups[name]
		for f in range(0, idx.size(), 3):
			var a: Vector3 = verts[idx[f]]
			var b: Vector3 = verts[idx[f + 1]]
			var c: Vector3 = verts[idx[f + 2]]
			var n := (b - a).cross(c - a)
			normals[idx[f]] += n
			normals[idx[f + 1]] += n
			normals[idx[f + 2]] += n
	for i in normals.size():
		normals[i] = normals[i].normalized()
	var mesh := ArrayMesh.new()
	for name in order:
		var idx: PackedInt32Array = groups[name]
		var remap := {}
		var local_verts := PackedVector3Array()
		var local_normals := PackedVector3Array()
		var local_index := PackedInt32Array()
		for gi in idx:
			if not remap.has(gi):
				remap[gi] = local_verts.size()
				local_verts.append(verts[gi])
				local_normals.append(normals[gi])
			local_index.append(remap[gi])
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = local_verts
		arrays[Mesh.ARRAY_NORMAL] = local_normals
		arrays[Mesh.ARRAY_INDEX] = local_index
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var ink := StandardMaterial3D.new()
		ink.albedo_color = INKS.get(name, IVORY)
		ink.roughness = 0.46 if name == "body" else 0.55
		if name != "body":
			ink.cull_mode = BaseMaterial3D.CULL_DISABLED
		mesh.surface_set_material(mesh.get_surface_count() - 1, ink)
	_cache[value] = mesh
	return mesh



func _process(delta: float) -> void:
	advance(delta)
