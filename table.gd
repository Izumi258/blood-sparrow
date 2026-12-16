extends Control

const Round = preload("res://rules/round.gd")
const Tiles = preload("res://rules/tiles.gd")
const Opponent = preload("res://rules/opponent.gd")
const GOLD = Color("ebc68a")
const TEXT = Color("e8ebdd")
const MUTED = Color("9fbeb5")
const INK = Color("112728")
const JADE = Color("204944")
const RED = Color("a83b32")
const NAMES = {&"chi": "吃", &"pon": "碰", &"kan": "明杠", &"ankan": "暗杠", &"kakan": "加杠"}

var game: Round
var game_seed: int
var layer: Control


func _ready() -> void:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "SimHei"])
	theme = Theme.new()
	theme.default_font = font
	start(randi())


func start(value: int) -> void:
	game_seed = value
	game = Round.new(value)
	Opponent.play(game)
	game.act(0, &"sort")
	refresh()


func submit(action: StringName, id := -1) -> void:
	if not game.act(0, action, id):
		return
	refresh()
	var current := game
	var own := current.view(0)
	while own.actor == 1:
		await get_tree().create_timer(0.35 if own.phase == Round.Phase.RESPONSE else 0.65).timeout
		if current != game:
			return
		Opponent.play(current)
		refresh()
		own = current.view(0)


func style(color: Color, radius := 6, depth := 0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(radius)
	box.border_width_bottom = depth
	box.border_color = color.darkened(0.36)
	return box


func panel(rect: Rect2, color: Color, radius := 6) -> void:
	var node := Panel.new()
	node.position = rect.position
	node.size = rect.size
	node.add_theme_stylebox_override("panel", style(color, radius))
	layer.add_child(node)


func label(value: String, x: int, y: int, w: int, px := 18, color := TEXT) -> void:
	var node := Label.new()
	node.position = Vector2(x, y)
	node.size = Vector2(w, px + 12)
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	node.text = value
	node.add_theme_font_size_override("font_size", px)
	node.add_theme_color_override("font_color", color)
	layer.add_child(node)


func button(value: String, rect: Rect2, callback: Callable, bg: Color, fg: Color, px := 18) -> Button:
	var node := Button.new()
	node.position = rect.position
	node.size = rect.size
	node.text = value
	node.focus_mode = Control.FOCUS_NONE
	node.add_theme_font_size_override("font_size", px)
	node.add_theme_constant_override("line_spacing", 0)
	for state in ["normal", "hover", "pressed", "disabled"]:
		var tint := bg.lightened(0.14) if state == "hover" else bg
		node.add_theme_stylebox_override(state, style(tint, 5, 4))
		var key: String = "font_color" if state == "normal" else "font_" + state + "_color"
		node.add_theme_color_override(key, fg)
	node.disabled = not callback.is_valid()
	if not node.disabled:
		node.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		node.pressed.connect(callback)
	layer.add_child(node)
	return node


func tile(id: int, x: int, y: int, small := true, callback := Callable(), marked := false, narrow := false) -> void:
	var face := Tiles.face(id)
	var fg := Color("203858")
	if face.ends_with("索") or face == "发":
		fg = Color("116049")
	if Tiles.red(id) or face.ends_with("万") or face == "中":
		fg = RED
	var value := face if face.length() == 1 else face[0] + "\n" + face[1]
	var size_px := Vector2(40, 62) if small else Vector2(60, 94)
	if narrow:
		size_px.x = 32
	var bg := Color("f5edda")
	if marked:
		y -= 16
		bg = Color("efac83")
		label("封", x, y - 33, 60, 16, GOLD)
	var node := button(value, Rect2(Vector2(x, y), size_px), callback, bg, fg, 16 if small else 26)
	node.tooltip_text = ("赤" if Tiles.red(id) else "") + face


func river(cards: Array, x: int, title: String, latest: int) -> void:
	label("%s   /   %d" % [title, cards.size()], x, 202, 392, 17, MUTED)
	for i in cards.size():
		var tx: int = x + (i % 11) * 36
		var ty: int = 242 + (i / 11) * 68
		if cards[i] == latest:
			panel(Rect2(tx - 2, ty - 3, 36, 68), Color("ef8a46"))
		tile(cards[i], tx, ty, true, Callable(), false, true)


func faces(ids: Array) -> String:
	var names := PackedStringArray()
	for id in ids:
		names.append(("赤" if Tiles.red(id) else "") + Tiles.face(id))
	return " ".join(names)


func show_melds(groups: Array, x: int, y: int) -> void:
	for i in groups.size():
		var meld: Dictionary = groups[i]
		var pos: int = x + i * 192
		panel(Rect2(pos, y, 186, 34), INK)
		label(NAMES[meld.action] + "  " + faces(meld.tiles), pos, y + 3, 186, 14, GOLD)


func show_options(options: Array) -> void:
	for i in options.size():
		var choice: Dictionary = options[i]
		var title: String = NAMES[choice.action] + "  " + faces(choice.use)
		var rect := Rect2(292 + (i % 4) * 183, 636, 176, 52)
		if options.size() > 4:
			rect.position.y = 611 + (i / 4) * 50
			rect.size.y = 46
		button(title, rect, submit.bind(choice.action, i), JADE, GOLD, 15)


func refresh() -> void:
	if layer:
		remove_child(layer)
		layer.queue_free()
	layer = Control.new()
	layer.size = Vector2(1280, 720)
	add_child(layer)
	var v := game.view(0)
	panel(Rect2(24, 78, 1232, 528), Color("102f2e"), 20)
	panel(Rect2(32, 86, 1216, 512), Color("163c38"), 16)
	label("死  和", 34, 12, 116, 33, GOLD)
	label("东 场    /    鸣牌练习", 152, 23, 200, 17, MUTED)
	label("牌墙   %d" % v.remaining, 553, 18, 174, 23, Color("ff9976") if v.remaining <= 4 else GOLD)
	label("种子  %d" % game_seed, 755, 24, 212, 15, MUTED)
	button("同局重试", Rect2(983, 16, 116, 46), start.bind(game_seed), JADE, TEXT)
	button("重新洗牌", Rect2(1112, 16, 130, 46), func(): start(randi()), JADE, GOLD)

	label("对手  ·  " + ("东家" if v.dealer == 1 else "南家"), 64, 110, 174, 20)
	label("已封存  %d 张" % v.other_sealed, 64, 144, 174, 15, MUTED)
	for i in v.other_count:
		var x: int = 576 - v.other_count * 19 + i * 38
		panel(Rect2(x, 96, 35, 45), Color("ac7448"), 4)
		panel(Rect2(x + 3, 99, 29, 37), Color("794532"), 3)
	show_melds(v.melds[1], 202, 148)
	label("宝牌指示", 873, 104, 96, 16, GOLD)
	if v.indicator < 0:
		panel(Rect2(1134, 105, 40, 62), INK)
		label("？", 1134, 119, 40, 18, MUTED)
	else:
		for i in v.indicators.size():
			tile(v.indicators[i], 983 + 44 * i, 105)
	panel(Rect2(72, 188, 1136, 1), Color("396058"))
	panel(Rect2(72, 397, 1136, 1), Color("396058"))
	label("我的封存", 80, 226, 196, 17, GOLD)
	for i in 4:
		var x := 88 + 46 * i
		if i < v.sealed.size():
			tile(v.sealed[i], x, 268)
		else:
			panel(Rect2(x, 268, 40, 62), INK)
	if v.can_select:
		label("保留预览   /   %d 张" % (17 - v.marked.size()), 310, 226, 734, 17, MUTED)
		var x: int = 677 - (17 - v.marked.size()) * 21
		for id in v.hand:
			if id not in v.marked:
				tile(id, x, 268)
				x += 42
		label("已选", 1050, 235, 130, 17, MUTED)
		label("%d / 4" % v.marked.size(), 1050, 270, 130, 31, GOLD)
	else:
		river(v.rivers[0], 312, "我的牌河", v.last_discard)
		river(v.rivers[1], 774, "对手牌河", v.last_discard)
		show_melds(v.melds[0], 76, 401)
	label("我  ·  " + ("东家 / 庄" if v.dealer == 0 else "南家"), 88, 348, 180, 17, GOLD)
	var gap := 24 if v.drawn >= 0 else 0
	var left: int = 640 - v.hand.size() * 34 - gap / 2
	for i in v.hand.size():
		var id: int = v.hand[i]
		var callback := Callable()
		if v.can_select and (not v.can_confirm or id in v.marked):
			callback = submit.bind(&"toggle", id)
		elif v.can_discard and (id >> 2) not in v.blocked:
			callback = submit.bind(&"discard", id)
		var x: int = left + i * 68 + 4
		if id == v.drawn:
			x += gap
			label("岭上" if v.rinshan else "摸", x, 436, 60, 16, GOLD)
		tile(id, x, 465, false, callback, id in v.marked)
		if (id >> 2) in v.blocked:
			label("禁打", x, 560, 60, 15, GOLD)
	if v.can_select:
		label("从 17 张中封存 4 张", 50, 626, 316, 24, GOLD)
		label("点击标记，再点取消。确认后本局无法取回。", 354, 631, 500, 17, MUTED)
		var confirm := submit.bind(&"confirm", -1) if v.can_confirm else Callable()
		button("确认封存", Rect2(972, 624, 226, 56), confirm,
			GOLD if v.can_confirm else JADE, INK if v.can_confirm else MUTED, 20)
	elif v.phase == Round.Phase.END:
		label("荒牌流局", 60, 624, 214, 26, GOLD)
		label("我方  %s     /     对手  %s" % ["听牌" if v.tenpai[0] else "未听",
			"听牌" if v.tenpai[1] else "未听"], 280, 629, 450, 21)
		label("本局不扣生命", 725, 632, 212, 17, MUTED)
		button("再来一局", Rect2(972, 624, 226, 56), func(): start(randi()), GOLD, INK, 20)
	elif v.can_pass:
		if v.phase == Round.Phase.KAN_RESPONSE:
			label("对手准备加杠  ·  " + faces([v.pending_tile]), 48, 633, 406, 21, GOLD)
			label("过牌后对手补摸，本版暂不判抢杠和牌", 440, 636, 540, 17, MUTED)
			button("过 · 允许加杠", Rect2(1030, 630, 208, 56), submit.bind(&"pass", -1), GOLD, INK)
		else:
			label("对手打出  ·  " + faces([v.last_discard]), 24, 636, 260, 20, GOLD)
			if v.options.is_empty():
				label("末巡，过牌后流局" if v.remaining == 0 else "没有可用的鸣牌，过牌后自动摸牌",
					370, 638, 540, 17, MUTED)
			show_options(v.options)
			button("过 · 流局" if v.remaining == 0 else "过 · 摸牌",
				Rect2(1030, 630, 208, 56), submit.bind(&"pass", -1), GOLD, INK, 20)
	elif v.can_discard:
		if not v.options.is_empty():
			label("可开杠，或点击手牌舍出", 24, 640, 260, 18, GOLD)
			show_options(v.options)
		elif v.drawn < 0:
			label("吃碰后直接出牌，本巡不能换打同牌或替代牌", 100, 631, 1080, 21, GOLD)
		else:
			label("最后一摸，点击手牌舍出" if v.remaining == 0 else "轮到你了，点击一张手牌舍出",
				100, 631, 1080, 22, GOLD)
	else:
		label("等待对手响应…" if v.phase != Round.Phase.DISCARD else "对手正在选择舍牌…",
			100, 631, 1080, 22, GOLD)
