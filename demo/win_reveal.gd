extends Control

const FLIP := 1.72
var placed := 0
const DEPTH := 0.00825
var moved := 0
const FIRST := 2.12
const SIDE := 1.06
const LAND := SIDE + 0.42
const HALF_HEIGHT := 0.014
const Tiles = preload("res://rules/tiles.gd")
const Yaku = preload("res://rules/yaku.gd")
const HALF := PI / 2
var shots
var result: Dictionary
var settlement: Dictionary
var indicators: Array
var row := []
var pairs := []
var flat_end: Transform3D
var side_end: Transform3D
var from_river: Transform3D
var elapsed := 0.0
var count_at := 0.0
var flipped := 0
var sounded := false
var landed := false
var title := Label.new()
var detail := Label.new()
var score := Label.new()
var summary := ""
var award := ""
var increments := []


func begin(host, view: Dictionary, timeline: Tween) -> void:
	shots = host
	result = view.result
	settlement = view.settlement
	indicators = view.indicators
	var tiles: Array = result.hand.duplicate()
	if result.action != &"tsumo":
		tiles.append(result.tile)
	for meld in view.melds[result.winner]:
		tiles.append_array(meld.tiles)
	var total := 0
	for id in result.ura_indicators:
		var add := 0 if result.yakuman else Yaku._bonus(tiles,[id])
		total += add
		increments.append("%s → %s    +%d 番     /     累计 +%d 番" % [Tiles.face(id),Tiles.dora(id),add,total])
	theme = host.get_parent().theme
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var seat := "我方" if result.winner == 0 else "对手"
	title.text = seat + "  /  " + str(host.get_parent().WINS[result.action]) + "   " + host.get_parent().faces([result.tile])
	var names := PackedStringArray()
	for key in result.yaku:
		names.append(str(key) if result.yakuman else "%s %d" % [key,result.yaku[key]])
	summary = "   ".join(names)
	if not result.yakuman:
		summary += "     宝牌 %d   赤五 %d" % [result.dora,result.red]
		if not result.ura_indicators.is_empty():
			summary += "   里宝牌 %d" % result.ura
	var loser: int = 1-result.winner
	award = "役满" if result.yakuman else "%d 番%s" % [result.han,rank_name(result.han)]
	award += "    %s −%d" % ["对手" if loser else "我方", settlement.before[loser]-settlement.after[loser]]
	if settlement.guard:
		award += "   护符抵消 %d" % mini(settlement.raw_damage,settlement.guard)
	if settlement.paid:
		award += "   回收立直注 %d" % settlement.paid
	var band := ColorRect.new()
	band.color = Color("0c1314ed")
	band.size = Vector2(1280,112)
	add_child(band)
	var line := ColorRect.new()
	line.color = Color("be9158")
	line.position = Vector2(44,110)
	line.size = Vector2(1192,2)
	add_child(line)
	caption(title,Rect2(48,10,430,52),32,"f3cf8e")
	caption(detail,Rect2(48,59,1190,42),19,"e6e1cd")
	caption(score,Rect2(480,10,750,52),27,"ffae82")
	score.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	count_at = FIRST + FLIP*ceili(result.ura_indicators.size()/2.0)
	var length := count_at + 2.2
	timeline.tween_method(sample,0.0,length,length)


func rank_name(han: int) -> String:
	for threshold in [13,11,8,6,5]:
		if han >= threshold:
			return "  " + str({13:"累计役满",11:"三倍满",8:"倍满",6:"跳满",5:"满贯"}[threshold])
	return ""


func caption(label: Label, rect: Rect2, px: int, tint: String) -> void:
	label.position = rect.position
	label.size = rect.size
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size",px)
	label.add_theme_color_override("font_color", Color(tint))
	add_child(label)


# Rebind after any UI redraw without restarting the shot or replaying audio.
func attach(table, ids: Array) -> void:
	row.clear()
	pairs.clear()
	for id in ids:
		var body: Node3D = table.desk.bindings[table.pieces[id]]
		row.append([body,body.transform])
	# 和牌张的最终姿态是横置；推倒阶段先退回排内普通牌位，落定后再转到横置槽位。
	side_end = row.back()[1]
	flat_end = side_end
	if row.size() > 1:
		var prev: Transform3D = row[row.size()-2][1]
		var step := 0.0215 if result.winner == 0 else -0.0215
		flat_end = Transform3D(prev.basis,Vector3(prev.origin.x+step,side_end.origin.y,side_end.origin.z))
	from_river = table.pieces.get("ron_origin",row.back()[1])
	for i in result.ura_indicators.size():
		var id: int = result.ura_indicators[i]
		if not table.pieces.has(id) or not table.pieces.has(indicators[i]):
			continue
		var top: Node3D = table.desk.bindings[table.pieces[indicators[i]]]
		var under: Node3D = table.desk.bindings[table.pieces[id]]
		var origin: Vector3 = table.desk.ring_stack(39-i).pos
		pairs.append([top,under,top.transform,under.transform,origin+Vector3.UP*DEPTH])
	sample(elapsed)


func tap(pitch: float) -> void:
	var sound = shots.get_parent().sfx
	if sound:
		sound.play("tile_discard",-3.0,pitch)


func place_winner(node: Node3D, t: float, side: float) -> void:
	# 先提离相邻牌，再向外带腕横转，落桌前收回到槽位。
	var u := clampf((t-SIDE)/(LAND-SIDE),0.0,1.0)
	var turn := smoothstep(0.18,0.85,u)
	var arc := 4*u*(1-u)
	node.transform = flat_end.interpolate_with(side_end,turn)
	node.position += Vector3(side*0.009*turn,0.043,side*0.012)*arc
	node.basis = node.basis*Basis(Vector3.RIGHT,-0.24*arc)
	if t >= LAND:
		var bounce := clampf((t-LAND)/0.085,0.0,1.0)
		node.transform = side_end
		node.position.y += 0.0016*4*bounce*(1-bounce)


func move_stack(pair: Array, phase: float) -> void:
	var top: Node3D = pair[0]
	var under: Node3D = pair[1]
	var beside: Transform3D = pair[2]
	var finish: Transform3D = pair[3]
	var start: Vector3 = pair[4]
	var yaw := Basis(Vector3.UP,atan2(-finish.basis.x.z,finish.basis.x.x))
	# 先垂直拔出，再越过邻墩。整墩共用位移，表牌始终贴住里牌。
	var carry := smoothstep(0.09,0.35,phase)
	var lift := clampf(phase/0.40,0,1)
	var base := finish.origin-yaw.z*0.002
	under.position = start.lerp(base,carry)
	under.position.y += 0.060*4*lift*(1-lift)
	var facing := Basis.IDENTITY.slerp(yaw,carry)
	under.basis = facing*Basis(Vector3.RIGHT,HALF)
	top.position = under.position+Vector3.UP*2*DEPTH
	top.basis = facing*Basis(Vector3.RIGHT,-HALF)
	if phase < 0.45:
		return
	# 表牌先提离，再沿浅弧放下；同批两张略微错拍。
	var beat := phase - 0.014*(0.5+0.5*yaw.z.x/0.036)
	var pick := clampf((beat-0.45)/0.205,0,1)
	var arc := 4*pick*(1-pick)
	var slide := smoothstep(0.08,0.94,pick)
	top.position = top.position.lerp(beside.origin,slide)+Vector3(0.002,0.018,-0.002)*arc
	top.basis = Basis(Vector3.RIGHT,0.13*arc)*top.basis.slerp(beside.basis,slide)
	if beat < 0.70:
		return
	# 掀起下端，越过直立后加速扣下，牌心走一段短弧，避开表牌和桌框。
	var u := clampf((beat-0.70)/0.235,0,1)
	var bounce := clampf((beat-0.935)/0.045,0,1)
	var angle := PI*u*(0.48+0.52*u)-0.055*4*bounce*(1-bounce)
	under.basis = yaw*Basis(Vector3.RIGHT,HALF-angle)
	var turn := smoothstep(0.0,1.0,angle/PI)
	under.position = base.lerp(finish.origin,turn)
	under.position += Vector3(0,HALF_HEIGHT+0.005,-0.002)*sin(angle)


func sample(t: float) -> void:
	elapsed = t
	var side := 1.0 if result.winner == 0 else -1.0
	var zoom := smoothstep(0,0.77,t)-smoothstep(count_at+1.63,count_at+2.2,t)
	var target := Vector3(0,0,0.244*side)
	var cut := 0.0
	var push := smoothstep(count_at-FLIP*0.90,count_at-FLIP*0.45,t)
	if not pairs.is_empty():
		cut = smoothstep(LAND+0.10,FIRST+0.02,t)-smoothstep(count_at+0.1,count_at+0.92,t)
		var center: Vector3 = (pairs.front()[3].origin+pairs.back()[3].origin)*0.5
		var middle: Vector3 = (pairs.back()[4]+center)*0.5
		middle.z = 0.235
		target = target.lerp(middle.lerp(center-Vector3.BACK*0.035,push),cut)
	var offset := Vector3(0,0.37,0.236).lerp(Vector3(0,0.38,0.13).lerp(Vector3(0,0.255,0.095),push),cut)
	var close := Transform3D(Basis.IDENTITY,target+offset).looking_at(target)
	shots.camera.transform = shots.home.interpolate_with(close,zoom)
	# 牌面触桌时短促前冲，再回到原构图，不叠加上一帧偏移。
	var hit := smoothstep(0.79,0.86,t)-smoothstep(0.86,1.13,t)
	if shots.get_parent().reduced_effects:
		hit = 0.0
	shots.camera.fov = lerpf(shots.fov,36.0,zoom) - 1.65*hit
	shots.camera.position.y -= 0.003*hit
	title.scale = Vector2.ONE*(1.0+0.07*hit)
	modulate.a = smoothstep(0,0.18,t)-smoothstep(count_at+1.7,count_at+2.16,t)
	for i in row.size():
		var node: Node3D = row[i][0]
		var end: Transform3D = row[i][1]
		var winning := i == row.size()-1
		var rest := flat_end if winning else end
		if winning and t >= SIDE:
			place_winner(node,t,side)
		elif winning and result.action == &"ron":
			var travel := smoothstep(0.05,0.54,t)
			node.transform = from_river.interpolate_with(rest,travel)
			node.position.y += 0.064*sin(PI*travel)
		else:
			# 绕靠桌心的底棱加速翻倒。两端先受力，中间稍迟，触桌后沿同一棱轻弹。
			var delay := mini(i,row.size()-1-i)*0.008 + (i%3)*0.003
			var dt := t-0.82-delay
			var u := clampf(1.0+dt/0.39,0.0,1.0)
			var bounce := clampf(dt/0.09,0.0,1.0)
			var angle := HALF*u*u - 0.075*4*bounce*(1-bounce)
			var depth := rest.origin.y
			node.transform = rest
			node.basis = rest.basis*Basis(Vector3.RIGHT,HALF-angle)
			node.position.y = HALF_HEIGHT*cos(angle)+depth*sin(angle)
			node.position.z += side*(HALF_HEIGHT*(1-sin(angle))+depth*cos(angle))
	if not sounded and t >= 0.82:
		shots.impact.play()
		tap(0.82)
		sounded = true
	if not landed and t >= LAND:
		tap(1.08)
		landed = true
	for i in pairs.size():
		var phase := clampf((t-FIRST-floori(i/2.0)*FLIP)/FLIP,0,1)
		move_stack(pairs[i],phase)
		if phase >= 0.40 and moved <= i:
			tap(0.86)
			moved = mini(i+2,pairs.size())
		if phase >= 0.665 and placed <= i:
			tap(1.16)
			placed = moved
		if phase >= 0.95 and flipped <= i:
			tap(1.0+i*0.055)
			flipped = moved
	var counting := t >= count_at
	detail.text = summary if counting else ""
	if not counting and not pairs.is_empty() and t>=FIRST-0.2:
		detail.text = "里指示   %d / %d" % [flipped,pairs.size()]
		if flipped:
			detail.text += "      " + str(increments[flipped-1])
	score.text = award if counting else ""
	score.modulate.a = smoothstep(count_at,count_at+0.19,t)
