extends SceneTree

const Round = preload("res://rules/round.gd")
const Calls = preload("res://rules/calls.gd")
const Opponent = preload("res://rules/opponent.gd")
const Hand = preload("res://rules/hand.gd")
var failures := 0
var totals := {}


func check(ok: bool, description: String) -> void:
	if not ok:
		failures += 1
		if failures <= 10:
			push_error(description)


func fixture(hand: Array, discard: int) -> Round:
	var game := Round.new(0)
	game.phase = Round.Phase.RESPONSE
	game.actor = 0
	game.hands[0] = hand
	game.rivers[1] = [discard]
	game.last_discard = discard
	return game


func fixed() -> void:
	var choices := Calls.responses([12, 16, 24, 25, 28, 80], 20, true)
	check(choices.size() == 5, "三种吃法含赤五分支")
	check(Calls.responses([36, 40, 80], 44, true).is_empty(), "不跨花色")
	check(Calls.responses([80, 84, 8], 88, true).is_empty(), "字牌不能吃")
	check(Calls.responses([12, 16, 20, 9], 8, true).is_empty(), "禁食替后无牌可打")
	var game := fixture([12, 16, 20, 9, 80], 8)
	check(game.view(1).options.is_empty(), "响应方案保密")
	check(not game.act(1, &"chi", 0) and not game.act(0, &"chi", 1), "错误座位与选项")
	check(game.act(0, &"chi", 0) and game.drawn == -1 and game.wall.live.size() == 36, "吃后不摸")
	check(game.rivers[1].is_empty() and game.melds[0][0].tiles == [8, 12, 16], "移出牌河")
	check(not game.act(0, &"discard", 20) and not game.act(0, &"discard", 9), "两端食替")
	check(game.act(0, &"discard", 80), "允许正常舍牌")
	game = fixture([24, 25, 26, 80], 27)
	check(game.view(0).options.size() == 3, "赤五碰、普通碰及明杠")
	var dead := game.wall.dead.duplicate()
	var tail: int = game.wall.live.back()
	var actions: Array = game.view(0).options.map(func(choice): return choice.action)
	check(not game.act(0, &"kan", actions.find(&"pon")), "动作与组合必须匹配")
	check(game.act(0, &"kan", actions.find(&"kan")), "明杠")
	check(game.drawn == dead[0] and game.wall.dead[0] == tail and game.wall.live.size() == 35, "岭上与墙尾")
	check(game.view(0).indicators == [dead[4], dead[6]] and game.view(1).drawn == -1, "杠宝牌与暗摸")
	game = fixture([80, 81, 82, 96], 83)
	var pon: int = game.view(0).options.find_custom(func(choice): return choice.action == &"pon")
	check(game.act(0, &"pon", pon) and game.view(0).options.is_empty(), "碰后不能立即加杠")
	check(not game.act(0, &"discard", 82) and game.act(0, &"discard", 96), "碰后禁同牌")
	game.act(1, &"pass")
	game.act(1, &"discard", game.drawn)
	game.act(0, &"pass")
	check(game.act(0, &"kakan", 0), "加杠申请")
	check(game.actor == 1 and game.view(1).pending_tile == 82 and game.wall.kans == 0, "对手响应前不补牌")
	check(not game.act(0, &"pass") and game.act(1, &"pass"), "仅对手能过")
	check(game.actor == 0 and game.wall.kans == 1 and game.melds[0].size() == 1, "加杠升级原碰")
	check(game.melds[0][0].tiles.size() == 4 and game.rinshan, "加杠补摸")
	game = fixture([80, 81, 82, 96], 83)
	game.wall.live.clear()
	check(game.view(0).options.is_empty() and not game.act(0, &"kan", 0), "末巡禁止响应鸣牌")
	game.phase = Round.Phase.DISCARD
	game.hands[0] = range(14)
	game.drawn = 13
	check(not game.act(0, &"ankan", 0), "无补牌禁暗杠")
	game.wall.live = [70, 71, 72, 73, 74]
	game.wall.dead = [14, 15, 16, 17] + range(20, 30)
	for i in 4:
		check(game.act(0, &"ankan", 0), "连续暗杠")
	game.hands[1] = range(40, 54)
	game.actor = 1
	check(game.wall.indicators().size() == 5 and not game.act(1, &"ankan", 0), "全桌四杠上限")
	var groups := [{"tiles": [0, 1, 2]}, {"tiles": [8, 9, 10]}, {"tiles": [12, 13, 14]}, {"tiles": [16, 17, 18]}]
	check(Hand.tenpai([80], groups) and not Hand.tenpai([3], groups), "副露单骑与不存在的第五张")


func simulate(value: int) -> void:
	var game := Round.new(value)
	Opponent.play(game, 0)
	Opponent.play(game, 1)
	for step in 110:
		var ids := game.wall.live + game.wall.dead + game.wall.unused
		var kans := 0
		for seat in 2:
			ids += game.hands[seat] + game.sealed[seat] + game.rivers[seat]
			var count: int = game.hands[seat].size() + 3 * game.melds[seat].size()
			var extra := (game.phase == Round.Phase.DISCARD and seat == game.actor) or (
				game.phase == Round.Phase.KAN_RESPONSE and seat != game.actor)
			if not game.result.is_empty():
				extra = (game.result.action == &"tsumo" and game.result.winner == seat) or (
					game.result.action == &"chankan" and game.result.winner != seat)
			check(count == 13 + int(extra), "手牌与面子数量 %d" % value)
			for meld in game.melds[seat]:
				ids += meld.tiles
				kans += int(meld.tiles.size() == 4)
		ids.sort()
		check(ids == range(108) and game.wall.dead.size() == 14, "实体守恒 %d" % value)
		check(game.wall.kans == kans and kans <= 4, "杠数一致")
		if game.phase == Round.Phase.END:
			if game.result.is_empty():
				check(game.wall.live.is_empty() and game.tenpai.size() == 2, "流局")
			else:
				check(game.result.base > 0 and game.result.damage > 0, "有役才可和牌")
			var endings := [&"exhaustive_draw", &"ron", &"tsumo", &"chankan"]
			check(game.history.filter(func(e): return e[0] in endings).size() == 1, "只结算一次")
			check(not game.act(0, &"ron") and not game.act(1, &"tsumo"), "终局不可再和")
			return
		var before := game.history.size()
		Opponent.play(game, game.actor)
		if before == game.history.size():
			check(false, "非法动作 %d" % value)
			return
		var action: StringName = game.history[before][0]
		totals[action] = totals.get(action, 0) + 1
	check(false, "未能结束 %d" % value)


func _init() -> void:
	fixed()
	for value in 1000:
		simulate(value)
	for action in [&"chi", &"pon", &"kan", &"ankan", &"kakan"]:
		check(totals.has(action), "覆盖 %s" % action)
	print("1000 rounds, actions ", totals, ", failures: ", failures)
	quit(int(failures > 0))
