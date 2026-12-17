extends Control

const Round = preload("res://rules/round.gd")
const Duel = preload("res://rules/match.gd")
const Tiles = preload("res://rules/tiles.gd")
const Hands = preload("res://table_hands.gd")
var pieces := {}
const Opponent = preload("res://rules/opponent.gd")
const GOLD = Color("ebc68a")
const TEXT = Color("e8ebdd")
const MUTED = Color("9fbeb5")
const INK = Color("112728")
const JADE = Color("204944")
const RED = Color("a83b32")
const NAMES = {&"chi": "吃", &"pon": "碰", &"kan": "明杠", &"ankan": "暗杠", &"kakan": "加杠"}

var game: Round
var duel: Duel
var layer: Control
const WINS = {&"tsumo": "自摸", &"ron": "荣和", &"chankan": "抢杠"}
var choosing := false
var declaration := -1
var guide_enabled := true


func toggle_guide() -> void:
	guide_enabled = not guide_enabled
	refresh()


func _ready() -> void:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "SimHei"])
	theme = Theme.new()
	theme.default_font = font
	start(randi())


func start(value: int) -> void:
	duel = Duel.new(value)
	open_round()


func retry() -> void:
	duel.retry()
	open_round()


func advance() -> void:
	if duel.advance():
		open_round()


func confirm_restart() -> void:
	var dialog := ConfirmationDialog.new()
	dialog.title = "重新开场"
	dialog.dialog_text = "结束当前对战？双方生命将恢复到 12，立直注清零，重新定庄。"
	dialog.ok_button_text = "重新开场"
	dialog.cancel_button_text = "继续对战"
	dialog.confirmed.connect(func(): start(randi()))
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered()


func open_round() -> void:
	choosing = false
	declaration = -1
	game = duel.current
	Opponent.play(game)
	game.act(0, &"sort")
	refresh()
	Hands.play(layer, {}, pieces, {}, game.view(0))


func submit(action: StringName, id := -1) -> void:
	var before := game.view(0)
	var old := pieces
	if not game.act(0, action, id):
		return
	choosing = false
	declaration = -1
	refresh()
	var current := game
	var own := current.view(0)
	var delay := Hands.play(layer, old, pieces, before, own, id if action == &"toggle" else -1)
	while own.actor == 1:
		await get_tree().create_timer(maxf(delay, 0.35 if own.phase == Round.Phase.RESPONSE else 0.65)).timeout
		if current != game:
			return
		old = pieces
		before = own
		Opponent.play(current)
		refresh()
		own = current.view(0)
		delay = Hands.play(layer, old, pieces, before, own)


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
	pieces[id] = node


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
		var pos: int = x - i * 152
		panel(Rect2(pos, y, 149, 34), INK)
		label(NAMES[meld.action], pos, y + 3, 34, 13, GOLD)
		for j in meld.tiles.size():
			var id: int = meld.tiles[j]
			var bg := GOLD if id == meld.get("claimed", -1) else Color("f5edda")
			pieces[id] = button(Tiles.face(id), Rect2(pos + 35 + j * 28, y + 2, 26, 29),
				Callable(), bg, RED if Tiles.red(id) else INK, 12)


func show_options(options: Array) -> void:
	for i in options.size():
		var choice: Dictionary = options[i]
		var title: String = NAMES[choice.action] + "  " + faces(choice.use)
		var rect := Rect2(292 + (i % 4) * 183, 636, 176, 52)
		if options.size() > 4:
			rect.position.y = 611 + (i / 4) * 50
			rect.size.y = 46
		button(title, rect, submit.bind(choice.action, i), JADE, GOLD, 15)


func choose_riichi(enabled: bool, id := -1) -> void:
	choosing = enabled
	declaration = id
	refresh()


func rules_dialog() -> void:
	var dialog := AcceptDialog.new()
	dialog.title = "本版支持的役种"
	dialog.dialog_text = "1 番　立直、一发、门前清自摸和、断幺九、役牌、平和、一杯口\n　　　海底摸月、河底捞鱼、岭上开花、抢杠\n2 番　七对子、对对和\n混一色 3 番、清一色 6 番，副露各减 1 番。国士无双为役满。\n\n宝牌、赤五和里宝牌不能单独成役。振听时仍可自摸。\n立直押 1 点生命，立直后只能摸切、和牌或进行符合限制的暗杠。"
	dialog.dialog_text += "\n双立直 2 番：本人首次舍牌宣告，之前双方均未吃、碰、杠。\n不叠加普通立直，同样押 1 点生命。"
	dialog.dialog_text += "\n\n和牌者收回全部立直注，生命上限 12。庄家和牌多造成 1 点伤害。\n流局时独自未听扣 2，双方未听各扣 1，立直注留到下一局。\n生命归零即出局，双方同时归零则重赛。"
	dialog.ok_button_text = "知道了"
	add_child(dialog)
	dialog.visibility_changed.connect(func():
		if not dialog.visible:
			dialog.queue_free())
	dialog.popup_centered()


func show_win(r: Dictionary) -> void:
	var winner := "我方" if r.winner == 0 else "对手"
	var total := "役满" if r.yakuman else "%d 番" % r.han
	var names := PackedStringArray()
	for name in r.yaku:
		names.append(name if r.yakuman else "%s %d" % [name, r.yaku[name]])
	label("%s  ·  %s    %s     /     %s" % [winner, WINS[r.action], faces([r.tile]), total],
		286, 197, 900, 25, GOLD)
	label("    ".join(names), 286, 240, 900, 18)
	var ids: Array = r.hand.duplicate()
	ids.erase(r.tile)
	ids.sort()
	var left: int = 625 - 22 * (ids.size() + 1)
	for i in ids.size():
		tile(ids[i], left + i * 44, 282)
	tile(r.tile, left + ids.size() * 44 + 12, 282)
	var bonus := "宝牌 %d    赤五 %d    里宝牌 %d" % [r.dora, r.red, r.ura]
	if not r.ura_indicators.is_empty():
		for i in r.ura_indicators.size():
			tile(r.ura_indicators[i], 983 + 44 * i, 282)
		label("里指示", 983, 354, 200, 15, GOLD)
	label(bonus, 286, 354, 670, 16, MUTED)


func life_bar(value: int, x: int, y: int) -> void:
	var color := Color("ee8267") if value <= 3 else GOLD
	for i in 12:
		panel(Rect2(x + 14 * i, y, 11, 6), color if i < value else INK, 2)


func show_settlement(v: Dictionary) -> void:
	var s: Dictionary = v.settlement
	var more: bool = s.outcome == &"continue"
	var title := "荒牌流局" if v.result.is_empty() else ("我方和牌" if v.result.winner == 0 else "对手和牌")
	var note := "连庄" if s.next_dealer == v.dealer else "接庄"
	note = ("我方" if s.next_dealer == 0 else "对手") + note
	if not more:
		title = {&"win": "本场胜利", &"loss": "本场落败", &"tie": "双方平局"}[s.outcome]
		note = "双方生命归零" if s.outcome == &"tie" else "共 %d 局" % duel.number
	label(title, 25, 619, 234, 26, Color("ff9976") if s.outcome == &"loss" else GOLD)
	label(note, 25, 661, 234, 16, MUTED)
	for seat in 2:
		var name_text := "我方" if seat == 0 else "对手"
		var delta := "%d → %d" % [s.before[seat], s.after[seat]]
		var detail := ""
		if v.result.is_empty():
			detail = "听牌" if v.tenpai[seat] else "未听"
		elif seat == v.result.winner:
			detail = "回收立直注 %d" % s.paid
			if s.paid > s.recovered:
				detail += "（溢出 %d）" % (s.paid - s.recovered)
		else:
			detail = "受到 %d 点伤害" % v.result.damage
		var x: int = 253 + seat * 270
		label(name_text + "   " + delta, x, 620, 270, 22, TEXT)
		label(detail, x, 661, 270, 16, MUTED)
	label("立直注", 792, 620, 160, 17, MUTED)
	var pot := "留存 %d" % v.pool if more else "重开清零"
	label(pot if v.result.is_empty() else "已清空", 792, 657, 160, 17, GOLD)
	if more:
		button("下一局", Rect2(972, 624, 226, 60), advance, GOLD, INK, 20)
	else:
		button("平局重赛" if s.outcome == &"tie" else "再来一场",
			Rect2(972, 624, 226, 60), func(): start(randi()), GOLD, INK, 20)


func refresh() -> void:
	pieces = {}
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
	label("东场  /  第 %d 局" % duel.number, 148, 23, 165, 17, MUTED)
	button("役种表", Rect2(336, 16, 106, 46), rules_dialog, JADE, GOLD)
	label("立直注 %d" % v.pool, 450, 24, 110, 15, MUTED)
	label("牌墙   %d" % v.remaining, 553, 18, 174, 23, Color("ff9976") if v.remaining <= 4 else GOLD)
	label("种子  %d" % duel.round_seed, 822, 24, 156, 15, MUTED)
	if v.phase != Round.Phase.END:
		button("提示开" if guide_enabled else "提示关", Rect2(723, 16, 94, 46), toggle_guide, JADE, GOLD)
	if v.phase != Round.Phase.END:
		button("同局重试", Rect2(983, 16, 116, 46), retry, JADE, TEXT)
		button("重新开场", Rect2(1112, 16, 130, 46), confirm_restart, JADE, GOLD)

	var status := []
	for seat in 2:
		var state := "宣告中" if v.declaring == seat else ("立直" if v.riichi[seat] else "")
		if v.double_riichi[seat]:
			state = "双立直"
		status.append("%s  %d命  %s" % ["东" if v.dealer == seat else "南", v.life[seat], state])
	label("对手  " + status[1], 48, 108, 212, 17, GOLD)
	preload("res://blood_jar.gd").mount(layer, 1, v.life[1])
	life_bar(v.life[1], 70, 140)
	label("已封存  %d 张" % v.other_sealed, 64, 144, 174, 15, MUTED)
	var hidden_count: int = 0 if not v.result.is_empty() and v.result.winner == 1 else v.other_count
	for i in hidden_count:
		var x: int = 576 - v.other_count * 19 + i * 38
		panel(Rect2(x, 96, 35, 45), Color("ac7448"), 4)
		pieces["back%d" % i] = layer.get_child(-1)
		panel(Rect2(x + 3, 99, 29, 37), Color("794532"), 3)
		layer.get_child(-1).reparent(pieces["back%d" % i])
	show_melds(v.melds[1], 720, 148)
	for seat in 2:
		if v.riichi[seat] and v.result.is_empty():
			var y := 414 if seat == 0 else 161
			var sx := 548 if seat == 0 else 893
			panel(Rect2(sx, y, 66, 9), TEXT)
			pieces["stick%d" % seat] = layer.get_child(-1)
			panel(Rect2(sx + 30, y + 1, 7, 7), RED)
			layer.get_child(-1).reparent(pieces["stick%d" % seat])
	label("宝牌指示", 873, 104, 96, 16, GOLD)
	if v.indicator < 0:
		panel(Rect2(1134, 105, 40, 62), INK)
		label("？", 1134, 119, 40, 18, MUTED)
	else:
		for i in v.indicators.size():
			tile(v.indicators[i], 983 + 44 * i, 105)
	panel(Rect2(72, 188, 1136, 1), Color("396058"))
	panel(Rect2(72, 397, 1136, 1), Color("396058"))
	if not v.result.is_empty():
		show_melds(v.melds[0], 1076, 401)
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
		if v.result.is_empty():
			river(v.rivers[0], 312, "我的牌河", v.last_discard)
			river(v.rivers[1], 774, "对手牌河", v.last_discard)
		show_melds(v.melds[0], 1076, 401)
	label("我方  " + status[0], 64, 348, 220, 17, GOLD)
	preload("res://blood_jar.gd").mount(layer, 0, v.life[0])
	life_bar(v.life[0], 91, 381)
	var candidates := []
	if v.may_declare:
		candidates = v.hand.filter(func(id): return game.can_declare(0, id))
	var gap := 24 if v.drawn >= 0 else 0
	var discards := {}
	var left: int = 640 - v.hand.size() * 34 - gap / 2
	for i in v.hand.size():
		var id: int = v.hand[i]
		var callback := Callable()
		if v.can_select and (not v.can_confirm or id in v.marked):
			callback = submit.bind(&"toggle", id)
		elif id in candidates:
			callback = choose_riichi.bind(true, id)
			label("选中" if declaration == id else "可立直", left + i * 68 + 4 + (gap if id == v.drawn else 0), 561, 60, 15, GOLD)
		elif not choosing and v.can_discard and (id >> 2) not in v.blocked and (not v.riichi[0] or id == v.drawn):
			callback = submit.bind(&"discard", id)
		var x: int = left + i * 68 + 4
		if id == v.drawn:
			x += gap
			label("岭上" if v.rinshan else "摸", x, 436, 60, 16, GOLD)
		var revealed: bool = not v.result.is_empty() and v.result.winner == 0
		if not revealed:
			tile(id, x, 465, false, callback, id in v.marked)
		if v.can_discard and callback.is_valid():
			discards[id] = pieces[id]
		if (id >> 2) in v.blocked:
			label("禁打", x, 560, 60, 15, GOLD)
	if v.phase == Round.Phase.END:
		if not v.result.is_empty():
			show_win(v.result)
		show_settlement(v)
		return
	if guide_enabled and (v.can_select or v.can_discard or v.can_pass):
		var guide := preload("res://table_guide.gd").new()
		layer.add_child(guide)
		guide.setup(v, discards, declaration)
	if choosing:
		var kind := "双立直 2 番" if v.first_uninterrupted else "立直 1 番"
		var prompt := "点击标记为可立直的牌" if declaration < 0 else "打出 %s  ·  %s  ·  押 1 点生命" % [faces([declaration]), kind]
		label(prompt, 40, 632, 552, 21, GOLD)
		button("取消", Rect2(610, 624, 120, 56), choose_riichi.bind(false), JADE, TEXT)
		if declaration >= 0:
			button("直接打出", Rect2(746, 624, 177, 56), submit.bind(&"discard", declaration), JADE, TEXT)
		var confirm := submit.bind(&"riichi", declaration) if declaration >= 0 else Callable()
		button("确认立直", Rect2(952, 624, 226, 56), confirm, GOLD if declaration >= 0 else JADE, INK)
		return
	if v.offer.has("action"):
		button(WINS[v.offer.action] + "  ·  %d 番" % v.offer.han, Rect2(290, 399, 240, 37),
			submit.bind(v.offer.action, -1), RED, TEXT, 20)
	elif v.offer.has("reason"):
		label(v.offer.reason + "，不能和牌", 180, 405, 370, 17, GOLD)
	else:
		var reasons := game.furiten(0)
		if not reasons.is_empty():
			label("、".join(reasons) + " · 仅可自摸", 180, 405, 370, 16, GOLD)
	if not candidates.is_empty():
		button("立直", Rect2(1040, 626, 170, 56), choose_riichi.bind(true), GOLD, INK, 20)
	if v.can_select:
		label("从 17 张中封存 4 张", 50, 626, 316, 24, GOLD)
		label("点击标记，再点取消。确认后本局无法取回。", 354, 631, 500, 17, MUTED)
		var confirm := submit.bind(&"confirm", -1) if v.can_confirm else Callable()
		button("确认封存", Rect2(972, 624, 226, 56), confirm,
			GOLD if v.can_confirm else JADE, INK if v.can_confirm else MUTED, 20)
	elif v.can_pass:
		if v.phase == Round.Phase.KAN_RESPONSE:
			label("对手准备加杠  ·  " + faces([v.pending_tile]), 48, 633, 406, 21, GOLD)
			label("过牌后对手完成加杠并补摸", 440, 636, 540, 17, MUTED)
			button("过 · 允许加杠", Rect2(1030, 630, 208, 56), submit.bind(&"pass", -1), GOLD, INK)
		else:
			label("对手打出  ·  " + faces([v.last_discard]), 24, 636, 260, 20, GOLD)
			if v.options.is_empty():
				label("末巡，过牌后流局" if v.remaining == 0 else "过牌后自动摸牌",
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
			label("立直中，点击新摸的牌摸切" if v.riichi[0] else ("最后一摸，点击手牌舍出" if v.remaining == 0 else "轮到你了，点击一张手牌舍出"),
				100, 631, 1080, 22, GOLD)
	else:
		label("等待对手响应…" if v.phase != Round.Phase.DISCARD else "对手正在选择舍牌…",
			100, 631, 1080, 22, GOLD)
