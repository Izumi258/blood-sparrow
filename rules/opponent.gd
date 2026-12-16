extends RefCounted

const Tiles = preload("res://rules/tiles.gd")
const Round = preload("res://rules/round.gd")


static func play(game: Round, seat := 1) -> void:
	var own := game.view(seat)
	if own.can_select:
		for i in 4:
			game.act(seat, &"toggle", choose(game.view(seat)))
		game.act(seat, &"confirm")
	elif own.offer.has("action"):
		game.act(seat, own.offer.action)
	elif not own.options.is_empty():
		var index := 0
		for i in own.options.size():
			if own.options[i].action in [&"kan", &"ankan", &"kakan"]:
				index = i
				break
		game.act(seat, own.options[index].action, index)
	elif own.can_pass:
		game.act(seat, &"pass")
	elif own.can_discard:
		var id: int = own.drawn if own.riichi[seat] else choose(own)
		var declare: bool = own.may_declare and game.can_declare(seat, id)
		game.act(seat, &"riichi" if declare else &"discard", id)


# 原型先舍孤张，保留赤牌、对子和相邻数牌。只使用本人视图。
static func choose(view: Dictionary) -> int:
	var choice := -1
	var lowest := 100
	for id in view.hand:
		if id in view.marked or (id >> 2) in view.blocked:
			continue
		var kind: int = id >> 2
		var score := 4 if Tiles.red(id) else 0
		for other in view.hand:
			if other == id or other in view.marked:
				continue
			var k: int = other >> 2
			if k == kind:
				score += 5
			elif kind >= 2 and kind < 20 and k >= 2 and k < 20 and (k - 2) / 9 == (kind - 2) / 9:
				score += maxi(0, 3 - absi(k - kind))
		if score < lowest:
			lowest = score
			choice = id
	return choice
