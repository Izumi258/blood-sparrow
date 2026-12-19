extends "res://table.gd"

var desk := preload("res://demo/desk.gd").new()
var tray := preload("res://demo/item_tray.gd").new()
var latest := -1
var seen_riichi := [false, false]
# 画布背景模式下根画布会被画在三维之后，界面必须放进独立画布层才能压在牌桌上方。
var ui := CanvasLayer.new()
var ceremony_active := false
var blocker: Control
var current_ceremony: Node3D
var shots := preload("res://demo/shots.gd").new()
var space := preload("res://demo/voice_space.gd").new()
# 对手表演：布景角色按当前局势切换凝视/思考/立直/受创/倒毙。
var room: Control
var shown_life := 12


class HandButton extends Button:
	var desk: Node3D

	func _has_point(point: Vector2) -> bool:
		return Rect2(Vector2.ZERO,size).has_point(point) and desk.pick(position+point) == self


# 顶栏图标自绘：环形箭头=同局重试、方框=重新开始、齿轮=设置，只用线条，避免文字按钮挤在牌桌上。
class IconButton extends Button:
	var kind: StringName

	func _draw() -> void:
		var c := size*0.5
		var r := minf(size.x,size.y)*0.5-6.0
		var tint := Color("ebc68a")
		match kind:
			&"retry":
				var a := deg_to_rad(-50)
				var head := c + Vector2(cos(a),sin(a))*r
				var along := Vector2(-sin(a),cos(a))
				var out := Vector2(cos(a),sin(a))
				draw_arc(c, r, a, deg_to_rad(246), 32, tint, 2.0, true)
				draw_colored_polygon(PackedVector2Array([
					head-along*8.0, head+along*2.0+out*5.5, head+along*2.0-out*5.5]), tint)
			&"restart":
				var half := r*0.74
				draw_rect(Rect2(c-Vector2(half,half), Vector2(half,half)*2.0), tint, false, 2.0, true)
			&"settings":
				# 齿轮：一圈粗环加八颗短齿，避免看成星芒。
				draw_arc(c, r*0.52, 0.0, TAU, 28, tint, 4.0, true)
				for i in 8:
					var at := TAU*i/8.0
					var dir := Vector2(cos(at),sin(at))
					draw_line(c+dir*r*0.56, c+dir*r*0.94, tint, 3.5, true)


func ui_root() -> Node:
	return ui


# 三维试玩不再绘制二维牌面与手套动画。开局先码整圈牌墙、掷骰（仅表现既定庄家），再分批起牌；
# 后续移动按双方可见信息匹配实体牌。
# 开局音效不再立即播放，由起牌批次在动作时刻发声。
func opening_audio() -> void:
	pass


# 起牌 Tween 挂在实体牌上；此时切换语音会整桌刷新并销毁这些牌体。
func cycle_call_voice() -> void:
	if ceremony_active:
		return
	super()


func opponent_thinks(gesture: StringName, seconds: float) -> void:
	room.react(gesture,seconds)


func play_hands(_old: Dictionary, _now: Dictionary, a: Dictionary, b: Dictionary, _tap := -1) -> float:
	if not a.is_empty():
		if ceremony_active or not a.has("rivers") or not b.settlement.is_empty():
			return 0.0
		if b.rivers[0].size() > a.rivers[0].size():
			room.watch_discard((b.rivers[0].size()-1)%6)
		return preload("res://demo/tile_motion.gd").new().play(desk, layer, _old, _now, a, b, sfx)
	# 仪式期间用整圈牌墙替代对局墙，并拦截输入，避免刷新打断动画。
	if is_instance_valid(current_ceremony):
		current_ceremony.queue_free()
	if is_instance_valid(blocker):
		blocker.queue_free()
	ceremony_active = true
	room.react(&"",0.0)
	trace_round("deal.begin")
	blocker = Control.new()
	blocker.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.add_child(blocker)
	refresh()
	var now: Dictionary = pieces
	var ceremony := preload("res://demo/ceremony.gd").new()
	current_ceremony = ceremony
	desk.add_child(ceremony)
	var base: float = ceremony.play(desk, b.dealer, sfx)
	var duration := base
	# 起牌节奏：轮流拿完 → 码齐后统一往近端桌框一靠（带回弹）→ 扶起并理牌到封牌姿态。
	const LEAN_REST := 0.28 # 封牌时手牌后仰角，与 draw_hand_tile 一致。
	const LEAN_LEAN := 0.55 # 靠桌框时更躺。
	const LEAN_IN := 0.30
	const LEAN_HOLD := 0.10
	const TIDY := 0.40
	var settle := base + 9*0.22 + 0.34 + 0.2
	# 理牌沿用摸牌音效，与起牌阶段的拿牌声保持一致。
	ceremony.deal_sound(settle, "tile_draw")
	# 只随机“摸到的是哪张牌”（order[i] = 第 i 个槽位上的手牌索引），落位槽位严格按顺序：
	# 每批四张落在连续槽位上、彼此并排；牌序保持摸牌顺序，到回位那一刻才整理。
	var order := range(b.hand.size())
	for i in range(order.size()-1, 0, -1):
		var j := randi_range(0, i)
		var tmp = order[i]
		order[i] = order[j]
		order[j] = tmp
	var targets: Array = []
	for id in b.hand:
		targets.append(desk.bindings[now[id]].position)
	# 对方先拿 4 张，我方再拿 4 张，轮流进行；每批从牌首按实际张数拿墩，牌山随之减少。
	var wall_cursor := 0
	for batch in 10:
		var seat: int = 1 if batch%2 == 0 else 0
		var start: int = (batch/2)*4
		var total: int = b.other_count if seat == 1 else b.hand.size()
		var count: int = mini(4, total-start)
		var delay: float = base + batch*0.22
		var stacks_taken := int(ceil(count/2.0))
		ceremony.deal_sound(delay)
		ceremony.take_at(delay, count)
		wall_cursor += stacks_taken
		for t in count:
			var i: int = start+t
			var key = "back%d" % i if seat == 1 else b.hand[order[i]]
			if not now.has(key) or not desk.bindings.has(now[key]):
				continue
			var body: Node3D = desk.bindings[now[key]]
			var target: Vector3 = body.position
			# 牌拿起前藏在牌首对应墩内（背面平放），轮到该批才飞出翻正，不出现浮牌。
			body.position = ceremony.stack_top(wall_cursor + t/2, t%2)
			body.rotation = Vector3(PI/2,0,0)
			var tween := body.create_tween().set_parallel(true)
			if seat == 0:
				# 垂直立在第 i 个槽位，与本批其余三张并排；不加随机偏移。
				var slot := Vector3(targets[i].x, 0.014, 0.240)
				tween.tween_property(body,"position",slot,0.34).set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
				tween.tween_property(body,"rotation",Vector3.ZERO,0.34).set_delay(delay)
				# 全部起完后统一往近端桌框一靠：后仰加深、略向桌框移，BACK 缓动带过冲回弹。
				var lean := body.create_tween().set_parallel(true)
				var rest := Vector3(slot.x, 0.014*cos(LEAN_LEAN)+desk.HALF*sin(LEAN_LEAN), slot.z+0.012)
				lean.tween_property(body,"position",rest,LEAN_IN).set_delay(settle).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				lean.tween_property(body,"rotation",Vector3(-LEAN_LEAN,0,0),LEAN_IN).set_delay(settle).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				# 停一拍后扶起并理牌：回到该牌的规则槽位与封牌后仰角，之后刷新不再跳位。
				var at: float = settle + LEAN_IN + LEAN_HOLD + order[i]*0.010
				var tidy := body.create_tween().set_parallel(true)
				tidy.tween_property(body,"position",targets[order[i]],TIDY).set_delay(at).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
				tidy.tween_property(body,"rotation",Vector3(-LEAN_REST,0,0),TIDY).set_delay(at).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
				duration = maxf(duration, at+TIDY)
			else:
				tween.tween_property(body,"position",target,0.34).set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
				tween.tween_property(body,"rotation",Vector3(0,PI,0),0.34).set_delay(delay)
				duration = maxf(duration, delay+0.34)
	# 计时器随本次仪式释放，重试不会留下跨局回调。
	var timer := Timer.new()
	timer.one_shot = true
	ceremony.add_child(timer)
	timer.timeout.connect(_end_ceremony.bind(ceremony))
	timer.start(duration+0.4)
	return duration


func _end_ceremony(owner_node: Node3D) -> void:
	if owner_node != current_ceremony:
		return
	current_ceremony.queue_free()
	current_ceremony = null
	ceremony_active = false
	if blocker != null:
		blocker.queue_free()
		blocker = null
	refresh()
	trace_round("deal.ready")
	if "--verify-table" in OS.get_cmdline_user_args():
		get_tree().root.close_requested.emit.call_deferred()


func trace_round(stage: String) -> void:
	print("[round] ms=%d n=%d seed=%d stage=%s life=%s" % [
		Time.get_ticks_msec(), duel.number, duel.round_seed, stage, game.life])


func advance() -> void:
	trace_round("next.click")
	super()


func _ready() -> void:
	var background := CanvasLayer.new()
	background.layer = -2
	add_child(background)
	room = preload("res://demo/room.gd").new()
	room.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.add_child(room)
	ui.layer = 1
	add_child(ui)
	desk.name = "Desk"
	add_child(desk)
	space.mount(desk)
	desk.add_child(space)
	tray.mount(desk)
	add_child(shots)
	shots.mount(desk, background)
	super()


func draw_board(v: Dictionary) -> void:
	_sync_opponent(v)
	if not v.settlement.is_empty() and (shots.current != game or not shots.settled):
		trace_round("settlement." + str(v.settlement.outcome))
	shots.sync(game, v, layer)
	desk.clear_tiles()
	latest = v.last_discard
	desk.compass.show_remaining(v.remaining)
	desk.compass.set_dealer(v.dealer)
	# 顶栏只留右上角三个图标；局数、立直注等信息挪到左下角，牌桌上不再堆文字。
	if bottom_hints or v.phase == Round.Phase.END:
		panel(Rect2(0,624,1280,96), Color(0.07,0.075,0.066,0.88), 0)
	if v.phase != Round.Phase.END:
		icon(&"retry", Vector2(1146,10), "同局重试", retry)
		icon(&"restart", Vector2(1188,10), "重新开始整场", confirm_restart)
	icon(&"settings", Vector2(1230,10), "设置（Esc）", settings_dialog)
	if v.phase != Round.Phase.END:
		# 结算面板自己会报场次与立直注，这里让位给结算文字。
		var round_info := label("东场   第 %d 局   ·   立直注 %d" % [duel.number, v.pool],
			18, 664, 300, 13, MUTED)
		round_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var known: Array = v.glimpse.get("hand", []) if v.glimpse.get("seat") == 1 else []
	if v.result.is_empty() or v.result.winner == 0:
		var robbed: bool = v.result.get("action") == &"chankan"
		for i in v.other_count - int(robbed):
			var key = "back%d" % i if known.is_empty() else known[i]
			var id: int = -1 if known.is_empty() else known[i]
			bind_piece(key, desk.upright(id, (i-(v.other_count-1)*0.5)*desk.PITCH, -0.280))
	for i in v.sealed.size():
		var id: int = v.sealed[i]
		bind_piece(id, desk.flat(id, -0.305, 0.025+i*0.031))
	label("我的封存", 60,330,120,12,MUTED)
	for seat in 2:
		draw_row(v.rivers[seat], v.sideways[seat], seat)
		draw_groups(v.melds[seat], seat)
	# 立直注落在场风盘上：近座由点棒按钮触发抛出、对座从对岸抛来，落定后平躺在盘心。
	# 玩家已点棒抛出的那根不再重复生成：提交后它直接转为正式立直注。
	var declared := -1
	for seat in 2:
		if v.riichi[seat] and not seen_riichi[seat]:
			declared = seat
		seen_riichi[seat] = v.riichi[seat]
	if declared == 0 and desk.has_pending_stick():
		desk.commit_pending_stick()
		declared = -1
	desk.sync_pool(maxi(v.pool, int(v.riichi[0]) + int(v.riichi[1])), declared)
	if declared >= 0 and not desk.sticks.is_empty():
		bind_piece("stick%d" % declared, desk.sticks.back())
	elif v.riichi[0] and not desk.sticks.is_empty():
		bind_piece("stick0", desk.sticks.back())
	# 开局仪式期间由整圈牌墙承担牌山，真实墙与王牌在仪式结束后才画。
	if not ceremony_active:
		draw_walls(v)
	if v.can_select:
		# 已选数量放在底部操作条内、确认按钮左侧，不占用牌桌中央。
		label("已选 %d / 4" % v.marked.size(), 740,634,200,15,GOLD)


# 顶栏图标：半透明圆角底 + 自绘线条，悬停变亮，点击与文字按钮同样出声。
func icon(kind: StringName, at: Vector2, tip: String, callback: Callable) -> void:
	var node := IconButton.new()
	node.kind = kind
	node.position = at
	node.size = Vector2(34,34)
	node.focus_mode = Control.FOCUS_NONE
	node.tooltip_text = tip
	node.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	node.add_theme_stylebox_override("normal", style(Color(0.04,0.05,0.04,0.55), 8))
	node.add_theme_stylebox_override("hover", style(Color(0.10,0.12,0.10,0.74), 8))
	node.add_theme_stylebox_override("pressed", style(Color(0.16,0.18,0.14,0.82), 8))
	node.add_theme_stylebox_override("disabled", style(Color(0.04,0.05,0.04,0.30), 8))
	node.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	node.pressed.connect(func():
		if sfx != null:
			sfx.play("ui_click"))
	node.pressed.connect(callback)
	layer.add_child(node)
	node.size = Vector2(34,34)


func draw_walls(v: Dictionary) -> void:
	# 整圈牌山与开局仪式共用 desk.ring_stack 序列（42 墩 84 张）：
	# 前 17 墩为起牌（已拿走），接着 18 墩常规墙、7 墩王牌；不使用牌不摆。
	# 常规消耗从牌首逐张发生，王牌区恒为 14 张（杠补后由常规墙尾补入），牌山始终成圈。
	var kans := maxi(0,v.indicators.size()-1)
	# 杠只从常规墙尾补入王牌，不能同时跳过下一张常规摸牌。
	var used: int = 36-v.remaining-kans
	var limit := 36-kans
	var ura: Array = v.result.get("ura_indicators",[])
	for index in range(17,42):
		var ring: Dictionary = desk.ring_stack(index)
		var pos: Vector3 = ring.pos
		if index < 35:
			# 常规墙：从牌首侧逐张消耗，单张剩余的墩只画底层贴桌。
			var slot := (index-17)*2
			var left := maxi(0, mini(slot+2,limit)-maxi(slot,used))
			for level in left:
				var wall := desk.flat(-1,pos.x,pos.z,ring.yaw,level*0.0165)
				wall.set_meta("pile","live")
				if level == left-1 and index == 17+used/2:
					pieces["live_pose"] = wall.transform
				if level == left-1 and index == 17+(limit-1)/2:
					pieces["tail_pose"] = wall.transform
			if index == 17+used/2 and used < 36:
				pieces["draw_origin"] = desk.camera.unproject_position(pos+Vector3.UP*0.02)
		else:
			# 牌尾为近边最右的第 41 号墩。倒数两墩留作岭上，第三墩起向左翻。
			var from_tail := 41-index
			var di := from_tail-2
			var reveal := di>=0 and di<ura.size()
			var top_id: int = v.indicators[di] if di>=0 and di<v.indicators.size() else -1
			var bottom_id: int = ura[di] if reveal else -1
			# 结算重绘也保留右手边的表、里两排，演出从牌墙位置插值到这里。
			var x := 0.154-di*0.024 if reveal else pos.x
			var skew := sin(2.4*di+0.7) if reveal else 0.0
			var bottom := desk.flat(bottom_id,x,0.309+0.0005*skew if reveal else pos.z,0.036*skew)
			var top := desk.flat(top_id,x+0.001*skew,0.2735-0.0005*skew if reveal else pos.z,
				-0.048*skew,0.0 if reveal else 0.0165)
			for part in [top,bottom]:
				part.set_meta("pile","dead")
			if top_id>=0:
				bind_piece(top_id,top)
			if bottom_id>=0:
				bind_piece(bottom_id,bottom)
			# 岭上牌依次从 41、40 号墩上层摸出；摸出后由牌尾最后一张补回同一墩，
			# 王山恒为 14 张，下一次岭上摸出的就是刚补进去的那张。
			var rinshan: int = maxi(0,(kans-1)/2)
			if from_tail == rinshan:
				pieces["dead_pose"] = top.transform
				if kans > 0 and kans <= 4:
					pieces["refill"] = top
			if kans < 4 and from_tail == kans/2:
				pieces["replacement_origin"] = desk.camera.unproject_position(pos+Vector3.UP*0.02)


func bind_piece(key, body: Node3D, action := Callable()) -> Button:
	var node: Button = HandButton.new() if action.is_valid() else Button.new()
	if node is HandButton:
		node.desk = desk
	layer.add_child(node)
	node.flat = true
	node.focus_mode = Control.FOCUS_NONE
	node.clip_text = true
	node.disabled = not action.is_valid()
	if key is int:
		node.tooltip_text = faces([key])
	if action.is_valid():
		node.pressed.connect(action)
		node.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var rest := body.position.y
		node.mouse_entered.connect(func(): body.position.y = rest + 0.003)
		node.mouse_exited.connect(func(): body.position.y = rest)
	else:
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for state in ["normal","hover","pressed","disabled"]:
		node.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	desk.bind(node, body)
	node.set_meta("rest_pose", body.transform)
	pieces[key] = node
	return node


func draw_hand_tile(v: Dictionary, id: int, _x: int, callback: Callable, candidate: bool, picked := false, lift := 0.0) -> void:
	if v.result.get("action") == &"chankan" and v.result.tile == id:
		return
	var gap := 0.012 if v.drawn>=0 else 0.0
	var x: float = (v.hand.find(id)-(v.hand.size()-1)*0.5)*desk.PITCH
	x += gap*0.5 if v.drawn==id else -gap*0.5
	var marked: bool = id in v.marked
	# 我方手牌贴近近端桌沿，与近边牌山拉开距离，读牌时不再夹在牌山与托盘之间。
	var body := desk.upright(id,x,0.240,0.28)
	# 已封存的牌和鸣牌选中的牌都上提；只有封存才挂「封」字。
	# lift 由共用刷新逻辑以像素传入，这里按 16px 对应 0.012 米换算，避免候选牌被抬飞。
	if marked or picked:
		body.position.y += 0.012
	elif lift > 0.0:
		body.position.y += lift * 0.00075
	var node := bind_piece(id,body,callback)
	desk.hand[node] = body
	node.set_meta("hand_id",id)
	node.set_meta("riichi_candidate",candidate)
	if candidate:
		desk.add_riichi_glow(body, riichi_armed)
	var center := desk.project(body)
	var tag := "封" if marked else ""
	if tag != "":
		label(tag,int(center.x)-20,int(node.position.y)-20,40,12,GOLD,18).mouse_filter = Control.MOUSE_FILTER_IGNORE


func play_tile_sound(key: String, offset: float, pitch: float, seat := -1) -> void:
	if not ceremony_active:
		if key == "tile_discard":
			layer.create_tween().tween_callback(sfx.play.bind(key, offset, pitch, seat)).set_delay(
				preload("res://demo/tile_motion.gd").DISCARD - 0.02)
			return
		if key == "tile_draw" and game.rinshan:
			return # 补摸音由副露与翻牌动画结束时触发。
	super(key, offset, pitch, seat)


func play_life_down(seat := -1) -> void:
	if not shots.active:
		super(seat)


func spatial_audio() -> Node:
	return space


func uses_3d() -> bool:
	return true


# 对手道具是对称的一份实体，摆在远侧三格里；左上角不再画文字库存。
func shows_opponent_items() -> bool:
	return false


# 立直提交那一拍：真实点棒从底部悬停棒的屏幕位置起飞，与二维层同一根衔接。
func riichi_thrown() -> void:
	if riichi_ui != null:
		desk.throw_from_screen(riichi_ui.stick.position + riichi_ui.stick.size * 0.5)


# 取消宣言：把还没提交的点棒收回，规则状态不变。
func riichi_aborted() -> void:
	desk.drop_pending_stick()


## 对手表演：只读本人视图与公开状态，不接触牌墙或对手手牌。
## 轮到玩家时锁定凝视，对手行动时低头思考，立直后前压，失血受创，生命归零倒下。
func _sync_opponent(v: Dictionary) -> void:
	if room == null:
		return
	room.reduced_effects = reduced_effects
	var life: int = v.life[1]
	desk.lamp_target = 1.0
	if not reduced_effects:
		if life <= 0:
			desk.lamp_target = 0.30
		elif true in v.riichi:
			desk.lamp_target = 1.14
	if life < shown_life:
		# 一次失去越多，冲击越明显；后续由角色自行衰减。
		room.hit(0.5+0.1*(shown_life-life))
	elif life > shown_life and (shown_life == 0 or life == 12):
		room.reset()
	shown_life = life
	room.set_wound((12.0-life)/12.0)
	var s: Dictionary = v.settlement
	if life <= 0:
		room.set_pose(&"dead")
	elif not s.is_empty():
		room.set_pose(&"idle")
	elif v.riichi[1]:
		room.set_pose(&"riichi")
	elif v.actor == 1:
		room.set_pose(&"think")
	elif v.can_discard or v.can_select or v.can_pass or v.offer.has("action"):
		room.set_pose(&"stare")
	else:
		room.set_pose(&"idle")


func draw_row(cards: Array, sideways: Array, seat: int) -> void:
	var sign_z := 1 if seat == 0 else -1
	var cursor := 0.0
	for i in cards.size():
		if i%6 == 0:
			cursor = -0.066
		var id: int = cards[i]
		var width := 0.028 if id in sideways else 0.021
		var x := (cursor+width/2)*sign_z
		var z := (0.092+(i/6)*0.030)*sign_z
		var yaw := (PI if seat else 0.0) + (PI/2 if id in sideways else 0.0)
		if not game.result.is_empty() and game.result.action == &"ron" and id == game.result.tile:
			pieces["ron_origin"] = Transform3D(Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,-PI/2),
				Vector3(x,0.00825,z))
			continue
		var body := desk.flat(id,x,z,yaw)
		bind_piece(id,body)
		if id == latest:
			desk.box(body,Vector3(0,0,0.007),Vector3(0.022,0.029,0.001),Color("ff8822"))
			desk.box(body,Vector3(0.007,0.011,0.0085),Vector3(0.005,0.004,0.0005),Color("e53b14"))
		cursor += width+0.001


func draw_groups(groups: Array, seat: int) -> void:
	var side := 1 if seat==0 else -1
	for index in groups.size():
		var group: Dictionary = groups[index]
		var cursor := 0.305
		for i in group.tiles.size():
			var id: int = group.tiles[i]
			var across: bool = id == group.get("claimed",-1)
			var hidden: bool = group.action == &"ankan" and i in [0,3]
			var width := 0.028 if across else 0.021
			var pose := (PI if seat else 0.0) + (PI/2 if across else 0.0)
			bind_piece(id,desk.flat(-1 if hidden else id, side*(cursor-width/2), side*(0.289-index*0.0295),pose))
			cursor -= width+0.001


func refresh() -> void:
	super()
	var view := game.view(0)
	tray.sync(view, game.items_enabled and view.phase != Round.Phase.END)
	var slot := 0
	for node in layer.get_children():
		if node.has_meta("item_key"):
			node.size = Vector2(80,44)
			node.position = desk.camera.unproject_position(desk.sockets[slot])-node.size*0.5
			node.visible = game.phase != Round.Phase.END
			tray.decorate(node, slot, view)
			slot += 1
	if layer.has_node("Guide"):
		var guide := layer.get_node("Guide") as Label
		guide.position = Vector2(18,107)
		guide.size = Vector2(405,83)
		guide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		guide.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if not game.result.is_empty():
		return
	for child in layer.get_children():
		if child is Button and child.text == "确认封存":
			child.position = Vector2(1014,640)
		if child is Button and child.position.y == 399:
			child.position = Vector2(30,528)
		if child is Label and child.position.y == 405:
			child.position = Vector2(5,515)


func show_win(r: Dictionary) -> void:
	var ids: Array = r.hand.duplicate()
	ids.erase(r.tile)
	ids.sort()
	ids.append(r.tile)
	# 胜方牌列摆在本人一侧：近端平放，远端转 180° 面向玩家，避免与对方摊开的手牌重叠。
	# 和牌的那张（末张）横转 90° 占满宽度，一眼看出和的是哪一张；整列按实际宽度重新居中。
	# 横置由 win_reveal 在整排推倒之后完成，这里只给出最终朝向与槽位。
	var side := 1.0 if r.winner == 0 else -1.0
	var yaw := PI if r.winner else 0.0
	var widths := []
	var span := 0.0
	for i in ids.size():
		var width := 0.028 if i == ids.size()-1 else 0.021
		widths.append(width)
		span += width + (0.0005 if i < ids.size()-1 else 0.0)
	var cursor := -span*0.5
	for i in ids.size():
		var width: float = widths[i]
		var x := (cursor+width*0.5)*side
		var pose := yaw + (PI/2 if i == ids.size()-1 else 0.0)
		bind_piece(ids[i],desk.flat(ids[i],x,0.244*side,pose))
		cursor += width+0.0005
	if shots.reveal != null:
		shots.reveal.attach(self, ids)
	var names := []
	for key in r.yaku:
		names.append(str(key) if r.yakuman else "%s %d" % [key,r.yaku[key]])
	label("%s · %s · %s   %s" % ["我方" if r.winner==0 else "对手", WINS[r.action],faces([r.tile]),"役满" if r.yakuman else "%d 番" % r.han],18,103,410,21,GOLD)
	label("   ".join(names),18,138,410,15).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label("宝牌 %d   赤五 %d   里宝牌 %d" % [r.dora,r.red,r.ura],18,177,410,14,MUTED)
