extends Node3D

# 立直棒：65×7×3 毫米，象牙底、顶面一排 8 个红点，不到两克重。
# 轻的东西在空中会被带着翻，落在呢面只弹起几毫米，滑一小段就停住。
# 物理量按“羽毛感”取值：重力与摩擦被放大、弹性被压小，读起来比牌轻得多。
const LENGTH := 0.065
const WIDTH := 0.007
const THICK := 0.003
const ARC_SEG := 3
const CAP_SEG := 7
const IVORY := Color("f0e2d2")
const INKS := {"red": Color("c0273a"), "green": Color("1f6b45"), "black": Color("2a2724")}
# 面值按实物照片：四根同长同截面，靠点数认面值——百点 8 个黑点，千点 1 个红点，
# 五千点 5 个红点，万点 10 个红点并在两端各压一个黑点。
# 点坐标为沿棒长、沿棒宽的比例；半径按面值给，万点最密所以最小。
const KINDS := {
	100: {"length": 0.065, "radius": 0.0013, "dots": [
		[-0.127, -0.286, "black"], [-0.127, 0.286, "black"], [-0.042, -0.286, "black"], [-0.042, 0.286, "black"],
		[0.042, -0.286, "black"], [0.042, 0.286, "black"], [0.127, -0.286, "black"], [0.127, 0.286, "black"]]},
	1000: {"length": 0.065, "radius": 0.0016, "dots": [[0.0, 0.0, "red"]]},
	5000: {"length": 0.065, "radius": 0.0013, "dots": [
		[-0.09, -0.286, "red"], [-0.09, 0.286, "red"], [0.0, 0.0, "red"],
		[0.09, -0.286, "red"], [0.09, 0.286, "red"]]},
	10000: {"length": 0.065, "radius": 0.0012, "dots": [
		[-0.20, -0.286, "red"], [-0.20, 0.286, "red"], [-0.10, -0.286, "red"], [-0.10, 0.286, "red"],
		[0.0, -0.286, "red"], [0.0, 0.286, "red"], [0.10, -0.286, "red"], [0.10, 0.286, "red"],
		[0.20, -0.286, "red"], [0.20, 0.286, "red"],
		[-0.30, 0.0, "black"], [0.30, 0.0, "black"]]},
}
const GRAVITY := 6.4
const BOUNCE := 0.14
const FRICTION := 5.0
const DRAG := 0.5
const SPIN_DRAG := 1.8
const LIMIT := 0.056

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
	var spec: Dictionary = KINDS[kind]
	var length: float = spec.length
	var body := MeshInstance3D.new()
	body.mesh = _rounded_body(length)
	var paper := StandardMaterial3D.new()
	paper.albedo_color = IVORY
	paper.roughness = 0.46
	paper.cull_mode = BaseMaterial3D.CULL_DISABLED
	body.material_override = paper
	add_child(body)
	var print := CylinderMesh.new()
	print.top_radius = spec.radius
	print.bottom_radius = spec.radius
	print.height = 0.0003
	print.radial_segments = 16
	for dot in spec.dots:
		var face := MeshInstance3D.new()
		face.mesh = print
		var ink := StandardMaterial3D.new()
		ink.albedo_color = INKS[dot[2]]
		ink.roughness = 0.55
		face.material_override = ink
		face.position = Vector3(float(dot[0]) * length, THICK * 0.5 + 0.00016, float(dot[1]) * WIDTH)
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


# 圆角矩形截面：四条边 + 四段 0.8 毫米倒角，沿长轴挤出。
func _section() -> Array:
	var w := WIDTH * 0.5
	var h := THICK * 0.5
	var rc := minf(0.0012, minf(w, h) * 0.85)
	var corners := [[Vector2(w - rc, -h + rc), -PI * 0.5], [Vector2(w - rc, h - rc), 0.0],
		[Vector2(-w + rc, h - rc), PI * 0.5], [Vector2(-w + rc, -h + rc), PI]]
	var pts := []
	for corner in corners:
		for i in ARC_SEG + 1:
			var angle: float = corner[1] + PI * 0.5 * i / ARC_SEG
			pts.append(corner[0] + Vector2(cos(angle), sin(angle)) * rc)
	var dense := []
	for i in pts.size():
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[(i + 1) % pts.size()]
		dense.append(a)
		if a.distance_to(b) > rc * 1.2:
			dense.append((a + b) * 0.5)
	return dense


# 两端各收一个 1.2 毫米的弧形帽，所以近看是打磨过的圆头，不是直角。
func _rounded_body(length: float) -> ArrayMesh:
	var sec := _section()
	var count: int = sec.size()
	var cap := minf(0.0012, length * 0.25)
	var half := length * 0.5
	var verts := [Vector3(-half, 0, 0)]
	var normals := [Vector3(-1, 0, 0)]
	for k in range(CAP_SEG - 1, 0, -1):
		_ring(verts, normals, sec, -half + cap - cap * sin(PI * 0.5 * k / CAP_SEG), -1.0, cos(PI * 0.5 * k / CAP_SEG))
	_ring(verts, normals, sec, -half + cap, 0.0, 1.0)
	_ring(verts, normals, sec, half - cap, 0.0, 1.0)
	for k in range(1, CAP_SEG):
		_ring(verts, normals, sec, half - cap + cap * sin(PI * 0.5 * k / CAP_SEG), 1.0, cos(PI * 0.5 * k / CAP_SEG))
	verts.append(Vector3(half, 0, 0))
	normals.append(Vector3(1, 0, 0))
	var index := []
	for i in count:
		index.append_array([0, 1 + i, 1 + (i + 1) % count])
	var rings: int = (verts.size() - 2) / count
	for r in rings - 1:
		var a := 1 + r * count
		var b := a + count
		for i in count:
			var j := (i + 1) % count
			index.append_array([a + i, b + i, b + j])
			index.append_array([a + i, b + j, a + j])
	var last := 1 + (rings - 1) * count
	var pole: int = verts.size() - 1
	for i in count:
		index.append_array([last + i, pole, last + (i + 1) % count])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array(verts)
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array(normals)
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array(index)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _ring(verts: Array, normals: Array, sec: Array, x: float, axis: float, spread: float) -> void:
	for p in sec:
		verts.append(Vector3(x, p.y * spread, p.x * spread))
		var n := Vector3(axis * (1.0 - spread), p.y * spread, p.x * spread)
		if n.length() < 0.00001:
			n = Vector3(axis, 0, 0)
		normals.append(n.normalized())


func _process(delta: float) -> void:
	advance(delta)
