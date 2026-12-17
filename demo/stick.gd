extends Node3D

# 立直棒直接用用户提供的 3mf 打印模型（art/source/tenbou），转换脚本把顶面的圆形
# 浅坑按“平、朝上、落在 2.0 毫米那一层”挑出来，分别给红墨与黑墨材质；棒身 69×7×3 毫米。
# 轻的东西在空中会被带着翻，落在呢面只弹起几毫米，滑一小段就停住。
# 物理量按“羽毛感”取值：重力与摩擦被放大、弹性被压小，读起来比牌轻得多。
const LENGTH := 0.069
const WIDTH := 0.007
const THICK := 0.003
const IVORY := Color("f6f1e7")
const INKS := {"dot_red": Color("c0273a"), "dot_black": Color("2a2724"), "body": Color("f6f1e7")}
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


# 新投入的棒：每根的出手高度、方向、翻滚和落姿都随机，但轨迹用同一套积分倒推，
# 所以松手后是一条自然的抛物线，最后正好停在盘心附近的目标点上。近座轻推，对座抛来。
# angle 由场风盘给出（0–2π 随机），不传则自己随机；出手方向仍按座位从近端/远端来。
func launch(target: Vector3, seat := 0, angle := INF) -> void:
	rest_y = target.y
	yaw = randf_range(0.0, TAU) if is_inf(angle) else angle
	_roll = randf_range(0.0, TAU)
	_flat = 0.0
	var side := -1.0 if randf() < 0.5 else 1.0
	if seat == 0:
		position = Vector3(target.x, target.y + randf_range(0.012, 0.026), target.z)
		_velocity = Vector3(side * randf_range(0.02, 0.08), randf_range(-0.04, 0.015),
			-randf_range(0.20, 0.38))
		_spin = side * randf_range(0.4, 2.4)
	else:
		position = Vector3(target.x, target.y + randf_range(0.055, 0.095), target.z)
		_velocity = Vector3(side * randf_range(0.02, 0.09), randf_range(-0.08, -0.02),
			randf_range(0.30, 0.52))
		_spin = side * randf_range(5.0, 11.0)
	var offset := _predict()
	position.x = target.x - offset.x
	position.z = target.z - offset.y
	_bounced = false
	rebound = 0.0
	_running = true
	settled = false
	visible = false
	_paint()


# 用与 _step 相同的积分先跑一遍，返回出手后到停稳的水平位移，用来倒推出手点。
func _predict() -> Vector2:
	var dt := 0.004
	var height := position.y - rest_y
	var vx := _velocity.x
	var vz := _velocity.z
	var vy := _velocity.y
	var moved := Vector2.ZERO
	var bounced := false
	for i in 750:
		vy -= GRAVITY * dt
		var damp := 1.0 - DRAG * dt
		vx *= damp
		vz *= damp
		vy *= damp
		moved += Vector2(vx, vz) * dt
		height += vy * dt
		if height <= 0.0:
			height = 0.0
			if vy < 0.0:
				vy = -vy * BOUNCE
				vx *= 0.38
				vz *= 0.38
				bounced = true
			var step := FRICTION * dt
			vx = move_toward(vx, 0.0, step)
			vz = move_toward(vz, 0.0, step)
		if bounced and absf(vy) < 0.08 and Vector2(vx, vz).length() < 0.04:
			break
	return moved


func advance(delta: float) -> void:
	if not _running or settled:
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
		_roll = lerpf(_roll, _flat, minf(1.0, 12.0 * dt))
	if _bounced:
		rebound = maxf(rebound, position.y - rest_y)
	# 停稳前把剩下的半圈空地转完，避免落桌瞬间把滚转硬掰正。
	var aligned := absf(_spin) < 1.2 and absf(_roll - _flat) < 0.06
	if _bounced and absf(_velocity.y) < 0.08 and Vector2(_velocity.x, _velocity.z).length() < 0.04 and aligned:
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
		# 低机位掠射时高光会把象牙色洗成金属灰，棒身故意做得比牌面更哑。
		ink.roughness = 0.86 if name == "body" else 0.62
		ink.metallic = 0.0
		ink.metallic_specular = 0.35
		if name == "body":
			# 环境是冷色，竖侧面吃不到暖光会发灰，补一点很弱的暖自发光让棒子保持象牙白。
			ink.emission_enabled = true
			ink.emission = Color("fff1de")
			ink.emission_energy_multiplier = 0.45
		# 3mf 的表面绕着打印机的朝外方向，和 Godot 的顺时针正面相反；关掉剔除，
		# 否则顶面被当背面剔掉，低机位会看穿到棒子内壁，像一根空心槽钢。
		ink.cull_mode = BaseMaterial3D.CULL_DISABLED
		mesh.surface_set_material(mesh.get_surface_count() - 1, ink)
	_cache[value] = mesh
	return mesh



func _process(delta: float) -> void:
	advance(delta)
