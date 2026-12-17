extends SceneTree

const Duel = preload("res://rules/match.gd")
const Round = preload("res://rules/round.gd")
const Hand = preload("res://rules/hand.gd")
const Opponent = preload("res://rules/opponent.gd")
const MATCHES = 256


class Stats:
	var rounds := 0
	var ready := 0
	var dealer_wins := 0
	var draws := 0
	var first_turns := 0
	var declared := 0
	var selection_us := 0

	func report(title: String) -> void:
		print(title, " rounds=", rounds, " ready=", ready, "/", rounds * 2,
			" dealer=", dealer_wins, " draws=", draws, " first_riichi_sum=", first_turns,
			" declared_rounds=", declared, " mean_select_ms=%.3f" % (selection_us / (2000.0 * rounds)))


func play(g: Round, stats: Stats, choose: bool) -> bool:
	for seat in 2:
		var start := Time.get_ticks_usec()
		if choose:
			Opponent.play(g, seat)
		else:
			# 洗牌后原始顺序，未经排序。对照组不做择牌。
			for id in g.view(seat).hand.slice(13):
				g.act(seat, &"toggle", id)
			g.act(seat, &"confirm")
		stats.selection_us += Time.get_ticks_usec() - start
	if g.phase != Round.Phase.DISCARD:
		return false
	for seat in 2:
		var ids: Array = g.hands[seat].duplicate()
		if seat == g.wall.dealer:
			ids.erase(g.drawn)
		if Hand.tenpai(ids):
			stats.ready += 1
	var first := 0
	for step in 110:
		if g.phase == Round.Phase.END:
			stats.rounds += 1
			if g.result.is_empty():
				stats.draws += 1
			elif g.result.winner == g.wall.dealer:
				stats.dealer_wins += 1
			if first:
				stats.declared += 1
				stats.first_turns += first
			return true
		var count := g.history.size()
		Opponent.play(g, g.actor)
		if g.history.size() <= count:
			return false
		if first == 0 and g.history[count][0] == &"riichi":
			first = g.discards[g.history[count][1]].size()
	return false


func _init() -> void:
	var selected := Stats.new()
	var control := Stats.new()
	var first_dealer_wins := 0
	for value in MATCHES:
		# 无道具基线显式关闭道具，保证输出与 M2 记录一致。
		var duel := Duel.new(value, false)
		var first := duel.current.wall.dealer
		while true:
			var g := duel.current
			var other := Round.new(duel.round_seed,
				{"life": g.life, "pool": g.pool, "dealer": g.wall.dealer, "with_items": false})
			if g.hands != other.hands or g.wall.live != other.wall.live or g.wall.dead != other.wall.dead:
				push_error("对照发牌不一致")
				quit(1)
				return
			if duel.number > 100 or not play(g, selected, true) or not play(other, control, false):
				push_error("模拟中断，种子 %d" % value)
				quit(1)
				return
			if not duel.advance():
				if g.life[first] > 0:
					first_dealer_wins += 1
				break
	selected.report("17-to-13")
	control.report("first-13")
	print("matches=", MATCHES, " first_dealer_wins=", first_dealer_wins,
		" rounds_per_match=%.3f" % (float(selected.rounds) / MATCHES))
	quit()
