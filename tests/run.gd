extends SceneTree

const Round = preload("res://rules/round.gd")
const Tiles = preload("res://rules/tiles.gd")
var failures := 0


func check(ok: bool, description: String) -> void:
	if not ok:
		failures += 1
		if failures <= 10:
			push_error(description)


func conserved(game: Round) -> bool:
	var ids := game.wall.live + game.wall.dead + game.wall.unused
	for seat in 2:
		ids += game.hands[seat] + game.sealed[seat] + game.rivers[seat]
	ids.sort()
	return ids == range(108)


func exercise(seed_value: int) -> Array:
	var game := Round.new(seed_value)
	var dealer := game.wall.dealer
	var first := seed_value % 2
	var initial := game.view(first)
	check(conserved(game) and game.wall.dead.size() == 14 and game.wall.unused.size() == 24, "分配")
	check(initial.remaining == 36 and initial.indicator == -1 and initial.other_count == 17, "初始视图")
	check(not game.act(2, &"toggle", 0), "无效座位")
	for action in [&"discard", &"riichi", &"win", &"item"]:
		check(not game.act(first, action, initial.hand[0]), "选牌阶段越权")
	for seat in [first, 1 - first]:
		var before := game.view(seat)
		check(before.hand.size() == 17 and before.can_select, "起手")
		check(not game.act(seat, &"toggle", game.hands[1 - seat][0]), "他人手牌")
		for id in before.hand.slice(0, 4):
			check(not game.act(seat, &"confirm"), "少选")
			check(game.act(seat, &"toggle", id), "勾选")
		var marked: Array = before.hand.slice(0, 4)
		check(not game.act(seat, &"toggle", before.hand[4]), "拒绝第五张")
		check(game.act(seat, &"sort") and game.view(seat).marked == marked, "理牌保留实体")
		check(game.act(seat, &"toggle", marked[0]) and not game.view(seat).can_confirm, "取消")
		check(game.act(seat, &"toggle", marked[0]) and game.view(seat).can_confirm, "恢复")
		check(game.act(seat, &"confirm") and conserved(game), "封存")
		check(not game.act(seat, &"toggle", marked[0]) and not game.act(seat, &"confirm"), "锁定")
		check(game.view(seat).sealed.size() == 4 and game.view(seat).rivers == [[], []], "封存非舍牌")
		if seat == first:
			check(game.phase == Round.Phase.SELECT and game.view(seat).indicator == -1, "单方不推进")
			var other := game.view(1 - seat)
			check(other.other_count == 13 and other.other_sealed == 4 and other.sealed.is_empty(), "封存数量")
			game.sealed[seat].reverse()
			check(other == game.view(1 - seat), "封存隔离")
			game.sealed[seat].reverse()
	var turn := game.view(dealer)
	check(turn.can_discard and turn.hand.size() == 14 and turn.other_count == 13, "庄家先摸")
	check(turn.remaining == 35 and turn.indicator == game.wall.dead[4], "翻宝牌")
	check(turn.drawn == turn.hand.back() and game.view(1 - dealer).drawn == -1, "摸牌隔离")
	check(not game.act(1 - dealer, &"discard", game.hands[1 - dealer][0]), "闲家禁出")
	check(not game.act(dealer, &"discard", turn.sealed[0]), "封存不可取回")
	check(game.act(dealer, &"discard", turn.hand[0]), "出牌")
	check(not game.act(dealer, &"discard", turn.drawn), "禁止连出")
	var end := game.view(dealer)
	check(end.hand.size() == 13 and end.other_count == 13 and end.rivers[dealer] == [turn.hand[0]], "舍后")
	end.hand.clear()
	end.rivers[dealer].clear()
	check(conserved(game) and game.phase == Round.Phase.END, "视图副本及守恒")
	return game.history


func _init() -> void:
	check(Tiles.dora(0) == "九万" and Tiles.dora(4) == "一万", "万子循环")
	check(range(108).filter(Tiles.red) == [24, 60], "赤五")
	var dealers := {}
	var pairs := 0
	for i in 128:
		var game := Round.new(i)
		dealers[game.wall.dealer] = true
		var hand := game.view(0).hand as Array
		for id in hand:
			var twin: int = id ^ 1
			if hand.has(twin):
				game.act(0, &"toggle", id)
				game.act(0, &"toggle", twin)
				game.act(0, &"toggle", id)
				check(game.view(0).marked == [twin], "同面牌独立")
				pairs += 1
				break
		check(exercise(i) == exercise(i), "固定种子 %d" % i)
	check(dealers.size() == 2 and pairs > 0, "覆盖双方庄家与重复牌")
	print("128 seeds x 2, duplicate fixtures: %d, failures: %d" % [pairs, failures])
	quit(int(failures > 0))
