extends Label

const Guide = preload("res://rules/guide.gd")
const Tiles = preload("res://rules/tiles.gd")
const HELP = "向听数越小，离听牌越近。有效牌能降低向听数，听牌后显示和牌形所需的牌。\n未见张数包括对手暗牌等，不能当作牌墙余量。建议只看牌形和进张，不判断役种、振听或放铳风险。"
var normal := ""
var details := {}


func describe(prefix: String, info: Dictionary) -> String:
	var state := "听牌" if info.distance == 0 else "%d 向听" % info.distance
	var groups := {"万":"", "筒":"", "索":"", "":""}
	for face: String in info.names:
		if face.length() == 1:
			groups[""] += face
		else:
			groups[face[1]] += str("一二三四五六七八九".find(face[0]) + 1)
	var compact := []
	for suit in groups:
		if groups[suit]:
			compact.append(groups[suit] + suit)
	var line := "%s%s   ·   有效 %d 种，未见 %d 张    %s" % [
		prefix, state, info.names.size(), info.count, "  ".join(compact)]
	details[line] = " ".join(info.names)
	return line


func display(message: String) -> void:
	text = message
	tooltip_text = details.get(message, message) + "\n" + HELP


func setup(v: Dictionary, buttons: Dictionary, declaration: int) -> void:
	name = "Guide"
	add_theme_font_size_override("font_size", 16)
	add_theme_color_override("font_color", Color("b6e3ce"))
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	position = Vector2(108, 436)
	size = Vector2(1064, 26)
	var left := Guide.unseen(v)
	if v.can_select:
		# 选牌教学提示缩小并移到引导条上方，不压牌桌中央。
		position = Vector2(300, 552)
		size.x = 840
		add_theme_font_size_override("font_size", 13)
		add_theme_color_override("font_color", Color("9fbeb5"))
		if not v.can_confirm:
			display("选满 4 张后可比较向听数和有效牌。向听数越小，离听牌越近。")
			return
		var kept: Array = v.hand.filter(func(id): return id not in v.marked)
		display(describe("保留后   ", Guide.evaluate(kept, [], left)))
		return
	if v.offer.has("action") and declaration < 0:
		display("可以%s   ·   预计伤害 %d 点" % [{"tsumo":"自摸", "ron":"荣和", "chankan":"抢杠"}[v.offer.action], v.offer.damage])
		return
	if not v.can_discard:
		display(describe("", Guide.evaluate(v.hand, v.melds[0], left)))
		return
	if v.drawn >= 0:
		size.x = 640 + 34 * v.hand.size() - 170
	var cache := {}
	var preferred := -1
	var rank := 99999
	for id: int in buttons:
		var kind := id >> 2
		if not cache.has(kind):
			var rest: Array = v.hand.duplicate()
			rest.erase(id)
			cache[kind] = Guide.evaluate(rest, v.melds[0], left)
		var info: Dictionary = cache[kind]
		var score: int = info.distance * 1000 - info.count * 2 + int(Tiles.red(id))
		if score < rank:
			preferred = id
			rank = score
	if declaration in buttons:
		preferred = declaration
	if preferred < 0:
		return
	var verb := "打" if declaration >= 0 or v.riichi[0] else "建议打"
	normal = describe(verb + Tiles.face(preferred) + "   ", cache[preferred >> 2])
	for id: int in buttons:
		var preview := describe("打" + Tiles.face(id) + "   ", cache[id >> 2])
		buttons[id].tooltip_text += "\n" + preview + "\n" + details[preview]
		buttons[id].mouse_entered.connect(display.bind(preview))
		buttons[id].mouse_exited.connect(display.bind(normal))
	display(normal)
