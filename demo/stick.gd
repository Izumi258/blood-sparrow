extends Node3D

# 立直棒：72×12×5.5 毫米，象牙底、顶面一排 8 个红点，约两克重。
# 轻的东西在空中会被带着翻，落在呢面只弹起几毫米，滑一小段就停住。
# 物理量按“羽毛感”取值：重力与摩擦被放大、弹性被压小，读起来比牌轻得多。
const LENGTH := 0.072
const WIDTH := 0.012
const THICK := 0.0055
const DOTS := 8
const IVORY := Color("e6dcc0")
const INK := Color("b4282c")
const GRAVITY := 6.4
const BOUNCE := 0.14
const FRICTION := 5.0
const DRAG := 0.5
const SPIN_DRAG := 1.8
const LIMIT := 0.056

var settled := false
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
	var mesh := BoxMesh.new()
	mesh.size = Vector3(LENGTH, THICK, WIDTH)
	body.mesh = mesh
	var paper := StandardMaterial3D.new()
	paper.albedo_color = IVORY
	paper.roughness = 0.46
	body.material_override = paper
	add_child(body)
	var ink := StandardMaterial3D.new()
	ink.albedo_color = INK
	ink.roughness = 0.55
	var print := CylinderMesh.new()
	print.top_radius = 0.0013
	print.bottom_radius = 0.0013
	print.height = 0.0003
	print.radial_segments = 12
	for i in DOTS:
		var dot := MeshInstance3D.new()
		dot.mesh = print
		dot.material_override = ink
		dot.position = Vector3(-LENGTH * 0.5 + LENGTH * (i + 0.5) / DOTS, THICK * 0.5 + 0.00016, 0)
		add_child(dot)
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
