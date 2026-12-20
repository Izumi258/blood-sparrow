extends SceneTree

const Duel = preload("res://rules/match.gd")
const Round = preload("res://rules/round.gd")
const Score = preload("res://rules/score.gd")
const Opponent = preload("res://rules/opponent.gd")
var failures := 0
var rounds := 0
var totals := {&"win": 0, &"loss": 0, &"tie": 0}


func check(ok: bool, title: String) -> void:
	if not ok:
		failures += 1
		if failures <= 10:
			push_error(title)


func fixed() -> void:
	var win := {"winner": 0, "damage": 300}
	var s := Score.settle([500, 2000], 1, 1, win, [])
	check(s.after == [600, 1700] and s.pool == 0 and s.next_dealer == 0, "闲家和牌回收押注并换庄")
	s = Score.settle([1100, 200], 4, 0, win, [])
	check(s.after == [1500, 0] and s.paid == 400 and s.recovered == 400 and s.outcome == &"win", "溢出舍弃与致命伤")
	s = Score.settle([400, 500], 2, 0, {}, [true, true])
	check(s.after == [400, 500] and s.pool == 2 and s.next_dealer == 0, "双方听牌无损连庄")
	s = Score.settle([400, 500], 2, 0, {}, [true, false])
	check(s.after == [400, 300] and s.next_dealer == 0, "闲家独未听罚 200cc")
	s = Score.settle([100, 500], 2, 0, {}, [false, true])
	check(s.after == [0, 500] and s.next_dealer == 1 and s.outcome == &"loss", "庄家独未听出局")
	s = Score.settle([400, 500], 2, 1, {}, [false, false])
	check(s.after == [300, 400] and s.pool == 2 and s.next_dealer == 0, "双方未听各罚 100cc 换庄")
	# 旧测试显式关闭道具，保持无道具基线。
	var duel := Duel.new(7, false)
	check(not duel.items_enabled and not duel.current.items_enabled, "Duel.new(value, false) 关闭道具")
	check(not duel.advance(), "未结算禁止下一局")
	var g := duel.current
	g.life = [100, 100]
	g.pool = 2
	g.phase = Round.Phase.RESPONSE
	g.actor = 0
	g.last_discard = 10
	g.wall.live.clear()
	g.hands = [[0, 4, 8, 12, 16, 20, 24, 28, 32, 36, 40, 44, 48],
		[1, 5, 9, 13, 17, 21, 25, 29, 33, 37, 41, 45, 49]]
	check(g.act(0, &"pass") and g.settlement.outcome == &"tie" and not duel.advance(), "同时归零只能重赛")
	check(not g.act(0, &"pass") and g.life == [0, 0], "不能重复结算")
	duel = Duel.new(8, false)
	check(duel.current.life == [2000, 2000] and duel.current.pool == 0 and duel.number == 1, "重赛清零")


func simulate(value: int) -> void:
	var duel := Duel.new(value, false)
	for index in 100:
		var g := duel.current
		var opening := g.life.duplicate()
		var carried := g.pool * Score.STICK
		Opponent.play(g, 0)
		Opponent.play(g, 1)
		for step in 110:
			if g.phase == Round.Phase.END:
				break
			var size := g.history.size()
			Opponent.play(g, g.actor)
			if g.history.size() == size:
				check(false, "动作未推进 %d" % value)
				return
		if g.phase != Round.Phase.END:
			check(false, "小局超时 %d" % value)
			return
		rounds += 1
		var end := g.settlement
		var remaining: int = g.life[0] + g.life[1] + g.pool * Score.STICK
		var lost: int = end.paid - end.recovered
		for seat in 2:
			check(g.life[seat] >= 0 and g.life[seat] <= Score.MAX_LIFE, "生命边界")
			lost += maxi(0, end.before[seat] - g.life[seat])
		check(remaining + lost == opening[0] + opening[1] + carried, "生命与押注守恒")
		var view := g.view(0)
		view.settlement.after.clear()
		check(end.after == g.life and not g.act(0, &"pass"), "结算快照独立")
		if end.outcome != &"continue":
			check(not duel.advance() and 0 in g.life, "整场结束")
			totals[end.outcome] += 1
			return
		check(duel.advance() and not duel.advance(), "只推进一次")
		var next := duel.current
		check(next.life == g.life and next.pool == g.pool and next.wall.dealer == end.next_dealer, "跨局继承")
		check(next.riichi == [false, false] and next.rivers == [[], []] and next.wall.live.size() == 36, "小局重置")
		var before := next.view(0)
		Opponent.play(next, 1)
		duel.retry()
		check(duel.current.view(0) == before and duel.number == index + 2, "同局重试复现")
	check(false, "整场超时 %d" % value)


func _init() -> void:
	fixed()
	var games := 0
	while rounds < 1000 and failures == 0:
		simulate(games)
		games += 1
	print("Matches: ", games, ", rounds: ", rounds, ", outcomes: ", totals, ", failures: ", failures)
	quit(int(failures > 0))
