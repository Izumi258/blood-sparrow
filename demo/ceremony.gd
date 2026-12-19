extends Node3D
## 开局仪式：108 张牌先码成完整一圈 → 掷骰 → 起牌。
## 骰子点数只表现规则既定的庄家（奇数和=我方先摸，偶数和=对手），不参与规则、不改固定种子。

const HALF := 0.00825
const PITCH := 0.0215
const DICE_TIME := 0.9
const DEAL_AT := 1.4

var desk
var sound
var ring: Node3D
var track: Tween
var stacks: Array = []
var cursor := 0
var rng := RandomNumberGenerator.new()


## 返回可以开始起牌的时刻（秒）。圈墙保留为起牌来源，由 take 逐墩消耗。
func play(host, dealer: int, audio) -> float:
	desk = host
	sound = audio
	rng.randomize()
	track = create_tween().set_parallel(true)
	_build_ring()
	_roll_dice(dealer)
	return DEAL_AT


## 牌首在右手边墙的近端，牌尾（岭上）在近边。手牌拿起前藏在墩内，避免浮牌。
func stack_top(index: int, layer: int) -> Vector3:
	index = clampi(index, 0, stacks.size()-1)
	return stacks[index].pos+Vector3.UP*(0.00825+layer*0.0165)


func take_at(at: float, count: int) -> void:
	track.tween_callback(take.bind(count)).set_delay(at)


## 从牌首按顺序逐张拿走，先顶层后底层，牌山随之减少。
func take(count: int) -> void:
	for i in count:
		if cursor >= stacks.size():
			return
		var nodes: Array = stacks[cursor].nodes
		var node = nodes.pop_back()
		node.queue_free()
		if nodes.is_empty():
			cursor += 1


## 起牌音效挂在本节点的并行时间轴上，到该批动作时刻才响；节点销毁时未播的自动取消。
func deal_sound(at: float, key := "tile_draw") -> void:
	track.tween_callback(_play_key.bind(key)).set_delay(at)


func _play_key(key: String) -> void:
	if sound != null:
		sound.play(key)


## 起牌全部结束后的收尾时刻由调用方给出。
func finish(total: float) -> void:
	get_tree().create_timer(total).timeout.connect(queue_free)


## 整圈与对局牌山共用 desk.ring_stack 序列，形态一致。
func _build_ring() -> void:
	ring = Node3D.new()
	add_child(ring)
	for index in 42:
		var stack: Dictionary = desk.ring_stack(index)
		var at: Vector3 = stack.pos
		var nodes: Array = []
		for layer in 2:
			var tile: Node3D = desk.flat(-1,at.x,at.z,stack.yaw,layer*0.0165)
			tile.reparent(ring)
			nodes.append(tile)
		stacks.append({"nodes": nodes, "pos": at})


func _roll_dice(dealer: int) -> void:
	var first := rng.randi_range(1,6)
	# 点数和的奇偶映射既定庄家：我方庄家取奇数，对手取偶数。
	var want_odd := dealer == 0
	var second_odd := (first%2 == 1) != want_odd
	var second: int = [1,3,5][rng.randi_range(0,2)] if second_odd else [2,4,6][rng.randi_range(0,2)]
	for k in 2:
		var die := _die(first if k == 0 else second)
		add_child(die)
		# 落在场风盘面上，盘高约 9 毫米，骰子边长 8 毫米。
		var target := Vector3(-0.014+k*0.028, 0.013, 0.02)
		die.position = target+Vector3(0,0.09,-0.05)
		die.rotation = Vector3(rng.randf()*TAU,rng.randf()*TAU,rng.randf()*TAU)
		var tween := die.create_tween().set_parallel(true)
		tween.tween_property(die,"position",target,DICE_TIME).set_delay(0.45).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		tween.tween_property(die,"rotation",Vector3.ZERO,DICE_TIME).set_delay(0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _die(value: int) -> Node3D:
	var die := Node3D.new()
	var cube := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE*0.008
	cube.mesh = mesh
	var white := StandardMaterial3D.new()
	white.albedo_color = Color("eedebe")
	white.roughness = 0.75
	cube.material_override = white
	die.add_child(cube)
	var black := StandardMaterial3D.new()
	black.albedo_color = Color("971c17") if value == 1 else Color("211919")
	for spot in _pips(value):
		var pip := MeshInstance3D.new()
		var ball := SphereMesh.new()
		ball.radial_segments = 8
		ball.rings = 3
		ball.radius = 0.0007
		ball.height = 0.0014
		pip.mesh = ball
		pip.material_override = black
		pip.position = Vector3(spot.x,0.0041,spot.y)
		die.add_child(pip)
	return die


func _pips(value: int) -> Array:
	var a := Vector2(-1,-1)
	var b := Vector2(1,1)
	var c := Vector2(1,-1)
	var d := Vector2(-1,1)
	var center := Vector2.ZERO
	var spots: Array = []
	match value:
		1:
			spots = [center]
		2:
			spots = [a,b]
		3:
			spots = [a,center,b]
		4:
			spots = [a,b,c,d]
		5:
			spots = [a,b,c,d,center]
		6:
			spots = [a,c,d,b,Vector2(-1,0),Vector2(1,0)]
	return spots.map(func(p): return p*0.0022)
