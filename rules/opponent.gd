extends RefCounted

const Tiles = preload("res://rules/tiles.gd")
const Round = preload("res://rules/round.gd")


static func play(game: Round) -> void:
	var own := game.view(1)
	if own.can_select:
		for i in 4:
			game.act(1, &"toggle", choose(game.view(1)))
		game.act(1, &"confirm")
	elif own.can_pass:
		game.act(1, &"pass")
	elif own.can_discard:
		game.act(1, &"discard", choose(own))


# 原型先舍孤张，保留赤牌、对子和相邻数牌。只使用本人视图。
static func choose(view: Dictionary) -> int:
	var choice := -1
	var lowest := 100
	for id in view.hand:
		if id in view.marked:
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
