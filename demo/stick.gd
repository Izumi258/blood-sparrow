extends Node3D

# 立直棒：65×7×3 毫米，象牙底、顶面一排 8 个红点，不到两克重。
# 轻的东西在空中会被带着翻，落在呢面只弹起几毫米，滑一小段就停住。
# 物理量按“羽毛感”取值：重力与摩擦被放大、弹性被压小，读起来比牌轻得多。
const LENGTH := 0.065
const WIDTH := 0.007
const THICK := 0.003
const IVORY := Color("e6dcc0")
const INKS := {"red": Color("b4282c"), "green": Color("1f6b45"), "black": Color("23201c")}
# 面值按实物照片：百点是两行黑点，千点一排红点，五千点两端绿点夹红点，万点是两行红点。
# 点坐标为沿棒长的比例与沿棒宽的比例，长度单位米。
const KINDS := {
	100: {"length": 0.045, "dots": [
		[-0.30, -0.30, "black"], [-0.10, -0.30, "black"], [0.10, -0.30, "black"], [0.30, -0.30, "black"],
		[-0.30, 0.30, "black"], [-0.10, 0.30, "black"], [0.10, 0.30, "black"], [0.30, 0.30, "black"]]},
	1000: {"length": 0.065, "dots": [
		[-0.41, 0.0, "red"], [-0.29, 0.0, "red"], [-0.17, 0.0, "red"], [-0.06, 0.0, "red"],
		[0.06, 0.0, "red"], [0.17, 0.0, "red"], [0.29, 0.0, "red"], [0.41, 0.0, "red"]]},
	5000: {"length": 0.082, "dots": [
		[-0.41, 0.0, "green"], [0.41, 0.0, "green"], [-0.20, 0.0, "red"],
		[0.0, 0.30, "red"], [0.0, -0.30, "red"], [0.20, 0.0, "red"]]},
	10000: {"length": 0.095, "dots": [
		[-0.30, -0.30, "red"], [-0.10, -0.30, "red"], [0.10, -0.30, "red"], [0.30, -0.30, "red"],
		[-0.30, 0.30, "red"], [-0.10, 0.30, "red"], [0.10, 0.30, "red"], [0.30, 0.30, "red"]]},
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
	var mesh := BoxMesh.new()
	mesh.size = Vector3(length, THICK, WIDTH)
	body.mesh = mesh
	var paper := StandardMaterial3D.new()
	paper.albedo_color = IVORY
	paper.roughness = 0.46
	body.material_override = paper
	add_child(body)
	var print := CylinderMesh.new()
	print.top_radius = 0.0011
	print.bottom_radius = 0.0011
	print.height = 0.0003
	print.radial_segments = 12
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


func _process(delta: float) -> void:
	advance(delta)
