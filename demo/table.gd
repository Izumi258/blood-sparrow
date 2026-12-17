extends "res://table.gd"

var desk := preload("res://demo/desk.gd").new()
var latest := -1


func _ready() -> void:
	desk.name = "Desk"
	add_child(desk)
	super()


func draw_board(v: Dictionary) -> void:
	desk.clear_tiles()
	latest = v.last_discard
	var room := preload("res://demo/room.gd").new()
	room.life = v.life
	room.remaining = v.remaining if not v.can_select and v.result.is_empty() else -1
	room.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(room)
	panel(Rect2(0,607,1280,113), Color("121311"), 0)
	label("死  和", 16, 9, 116, 29, GOLD)
	label("东场   第 %d 局   ·   立直注 %d" % [duel.number, v.pool], 140, 16, 210, 16, TEXT)
	button("役种表", Rect2(30,62,88,34), rules_dialog, WOOD, GOLD, 15)
	button("试玩记录", Rect2(128,62,100,34), report_dialog, WOOD, TEXT, 15)
	if v.phase != Round.Phase.END:
		button("提示开" if guide_enabled else "提示关", Rect2(238,62,90,34), toggle_guide, WOOD, TEXT, 15)
		button("同局重试", Rect2(1002,17,112,35), retry, WOOD, TEXT, 15)
		button("重新开场", Rect2(1126,17,120,35), confirm_restart, WOOD, GOLD, 15)
	for seat in 2:
		var state := "宣告中" if v.declaring == seat else ("立直" if v.riichi[seat] else "")
		if v.double_riichi[seat]:
			state = "双立直"
		var title := ("我方" if seat == 0 else "对手") + (" · 东 " if v.dealer == seat else " · 南 ") + state
		label(title, 20 if seat == 0 else 1100, 400 if seat == 0 else 103, 160, 16, GOLD)
		preload("res://blood_jar.gd").mount(layer, seat, v.life[seat])
		var jar := layer.get_node("BloodJar%d" % seat) as Control
		jar.position = Vector2(56,249) if seat == 0 else Vector2(1180,136)
		jar.scale = Vector2(1.35,1.27)
	label("封存 %d" % v.other_sealed, 966, 105, 100, 14, MUTED)
	var known: Array = v.glimpse.get("hand", []) if v.glimpse.get("seat") == 1 else []
	if not known.is_empty():
		for i in known.size():
			tile(known[i], 641 - known.size()*18 + i*36, 138, true, Callable(), false, true)
	elif v.result.is_empty() or v.result.winner == 0:
		for i in v.other_count:
			panel(Rect2(640 - v.other_count*19 + i*38,150,35,43), WOOD)
			pieces["back%d" % i] = layer.get_child(-1)
	for i in v.melds[1].size():
		show_melds([v.melds[1][i]], 22 + (i%2)*153, 125 + (i/2)*36)
	show_melds(v.melds[0], 1050, 400)
	label("我的封存", 123,219,108,15,GOLD)
	for i in 4:
		var x := 132 + (i%2)*48
		var y := 252 + (i/2)*71
		if i < v.sealed.size():
			tile(v.sealed[i], x, y)
		else:
			panel(Rect2(x-3,y-3,46,69), Color("17120e"), 3)
	if v.can_select:
		label("保留预览   /   %d 张       已选 %d / 4" % [17-v.marked.size(), v.marked.size()], 310,215,660,18,GOLD)
		var x: int = 641 - (17-v.marked.size())*22
		for id in v.hand:
			if id not in v.marked:
				tile(id, x, 263)
				x += 44
		return
	if v.result.is_empty():
		for seat in 2:
			draw_row(v.rivers[seat], v.sideways[seat], seat)
		mechanism(v)
	else:
		for i in v.indicators.size():
			tile(v.indicators[i], 921 + 43*i, 149)


const WOOD := Color("392a22")


func mechanism(v: Dictionary) -> void:
	label("余 牌", 608,309,64,11,GOLD,15)
	label("指示", 283,284,52,14,GOLD)
	for i in v.indicators.size():
		tile(v.indicators[i], 337 + 39*i, 274, true, Callable(), false, false, Vector2(34,49))
	for seat in 2:
		var y := 302 if seat == 0 else 271
		label(("我方" if seat == 0 else "对手") + "牌河  %d" % v.rivers[seat].size(), 752,y,142,14,GOLD)
		if v.riichi[seat]:
			panel(Rect2(902,y+8,66,9), TEXT)
			pieces["stick%d" % seat] = layer.get_child(-1)
			panel(Rect2(932,y+9,7,7), RED)
			layer.get_child(-1).reparent(pieces["stick%d" % seat])


func draw_row(cards: Array, sideways: Array, seat: int) -> void:
	var step := mini(42, 760 / maxi(1,cards.size()))
	var x := 640 - (cards.size()*step + sideways.size()*16)/2
	var y := 337 if seat == 0 else 211
	for id in cards:
		var side: bool = id in sideways
		var dims := Vector2(step-5,step+11)
		tile(id, x+2+(8 if side else 0), y, true, Callable(), false, false, dims, 90.0 if side else 0.0)
		x += step + (16 if side else 0)


func refresh() -> void:
	super()
	var slot := 0
	for node in layer.get_children():
		if node.has_meta("item_key"):
			node.position = Vector2(1060+(slot%2)*92, 282+(slot/2)*39)
			node.size = Vector2(87,32)
			node.visible = game.phase != Round.Phase.END
			node.add_theme_stylebox_override("disabled", style(Color("271e17"), 3, 2))
			node.add_theme_stylebox_override("normal", style(Color("774225"), 3, 2))
			node.add_theme_font_size_override("font_size", 14)
			slot += 1
	if slot:
		if game.phase != Round.Phase.END:
			label("我的道具", 1060,248,95,15,GOLD)
		layer.get_node("OpponentItems").position = Vector2(995,68)
	if layer.has_node("Guide") and game.phase == Round.Phase.SELECT:
		layer.get_node("Guide").position.x = 220
	for key in pieces:
		if key is String and key.begins_with("back"):
			var back: Control = pieces[key]
			back.hide()
			desk.bind_tile(back, true)


# 字面在三维层，透明按钮保留提示、点击与手部动画。
func tile(id: int, x: int, y: int, small := true, callback := Callable(), marked := false, narrow := false, size_override := Vector2.ZERO, rotation := 0.0) -> void:
	super(id, x, y, small, callback, marked, narrow, size_override, rotation)
	var node: Button = pieces[id]
	for state in ["font_color","font_disabled_color","font_hover_color","font_pressed_color"]:
		node.add_theme_color_override(state, Color.TRANSPARENT)
	for state in ["normal","disabled","hover","pressed"]:
		var tint := Color(1,0.68,0.16,0.42) if state in ["hover","pressed"] else Color.TRANSPARENT
		node.add_theme_stylebox_override(state, style(tint, 3))
	desk.bind_tile(node, false, marked, size_override != Vector2.ZERO and id == latest, id)
