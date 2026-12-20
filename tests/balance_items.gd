extends SceneTree

# 256 场平衡对照：无道具 vs 带道具，各跑 17 选 13（择牌）与首 13（对照组不择牌）两种口径。
# 无道具口径与 tests/balance.gd 完全一致，用于核对基线：
#   selected: rounds=2888 ready=161/5776 dealer=802 draws=1290 first_riichi_sum=1730 declared_rounds=490
#   control : rounds=2888 ready=2/5776   dealer=654 draws=1647 first_riichi_sum=1725 declared_rounds=255
#   matches=256 first_dealer_wins=129 rounds_per_match=11.281
# 带道具口径用相同 seed 的独立对局；对照组与择牌组共用同一开局（同 round_seed / 发牌 / 道具 / 护身符 / 生命 / 奖池 / 庄家）。

const Duel = preload("res://rules/match.gd")
const Round = preload("res://rules/round.gd")
const Hand = preload("res://rules/hand.gd")
const Opponent = preload("res://rules/opponent.gd")
const Items = preload("res://rules/items.gd")
const MATCHES = 256
const MAX_STEPS = 200


class Stats:
	var label := ""
	var rounds := 0
	var ready := 0
	var dealer_wins := 0
	var seat0_wins := 0
	var draws := 0
	var first_turns := 0
	var declared := 0
	var selection_us := 0
	var used := [0, 0, 0, 0, 0, 0]
	var heals := 0
	var magnet := 0
	var guard_events := 0
	var guard_damage := 0
	var guard_zero := 0
	var rounds_with_item := 0

	func report() -> void:
		var item_total := 0
		for value in used:
			item_total += value
		print(label, " rounds=", rounds, " ready=", ready, "/", rounds * 2,
			" dealer_wins=", dealer_wins, " seat0_wins=", seat0_wins, " draws=", draws,
			" dealer_win_rate=%.3f" % (float(dealer_wins) / rounds),
			" seat0_win_rate=%.3f" % (float(seat0_wins) / rounds),
			" draw_rate=%.3f" % (float(draws) / rounds),
			" first_riichi_sum=", first_turns, " declared_rounds=", declared,
			" mean_first_riichi=%.2f" % (float(first_turns) / maxi(1, declared)),
			" mean_select_ms=%.3f" % (selection_us / (2000.0 * rounds)),
			" item_events=", item_total, " item_rounds=", rounds_with_item,
			" used=[", used[0], ",", used[1], ",", used[2], ",", used[3], ",", used[4], ",", used[5], "]",
			" heals=", heals, " guard_events=", guard_events, " guard_damage=", guard_damage,
			" guard_zero=", guard_zero, " magnet=", magnet)


# 本局首次立直宣言的舍牌序号（1 起；与 tests/balance.gd 的 g.discards[seat].size() 口径一致，
# 含宣告牌被荣和的情形）。扫描全部新增 history，兼容一次 Opponent.play 先 item 后 discard。
func first_riichi_turn(g: Round) -> int:
	var seen := [0, 0]
	for i in range(1, g.history.size()):
		var e: Array = g.history[i]
		if e[0] == &"discard" or e[0] == &"riichi":
			seen[e[1]] += 1
			if e[0] == &"riichi":
				return seen[e[1]]
	return 0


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
	# 起手听牌：opening_tenpai 必须与 balance.gd 的原始口径一致。
	var legacy := 0
	for seat in 2:
		var ids: Array = g.hands[seat].duplicate()
		if seat == g.wall.dealer:
			ids.erase(g.drawn)
		if Hand.tenpai(ids):
			legacy += 1
	var opening := 0
	for flag in g.opening_tenpai:
		if flag:
			opening += 1
	if opening != legacy:
		push_error("起手听牌口径不一致 opening=%d legacy=%d" % [opening, legacy])
		return false
	stats.ready += opening
	for step in MAX_STEPS:
		if g.phase == Round.Phase.END:
			stats.rounds += 1
			if g.result.is_empty():
				stats.draws += 1
			else:
				if g.result.winner == g.wall.dealer:
					stats.dealer_wins += 1
				if g.result.winner == 0:
					stats.seat0_wins += 1
			var turn := first_riichi_turn(g)
			if turn > 0:
				stats.declared += 1
				stats.first_turns += turn
			var used_any := 0
			for e in g.history:
				if e[0] != &"item":
					continue
				var key: StringName = e[2]
				var k := Items.index_of(key)
				if k < 0:
					push_error("未知道具 %s" % str(key))
					return false
				stats.used[k] += 1
				used_any += 1
				if key == Items.BANDAGE:
					stats.heals += 1
				if key == Items.MAGNET:
					stats.magnet += 1
			if used_any > 0:
				stats.rounds_with_item += 1
			var s := g.settlement
			if s.get("guard_used", false) == true:
				stats.guard_events += 1
				stats.guard_damage += int(s.get("guard", 0))
				if int(s.get("damage", 0)) == 0:
					stats.guard_zero += 1
			return true
		var count := g.history.size()
		Opponent.play(g, g.actor)
		if g.history.size() <= count:
			push_error("模拟停滞 %s 第 %d 步" % [stats.label, step])
			return false
	return false


func same_deal(g: Round, other: Round) -> bool:
	return g.hands == other.hands and g.wall.live == other.wall.live and g.wall.dead == other.wall.dead


func _init() -> void:
	var no_sel := Stats.new()
	no_sel.label = "no-items 17-to-13"
	var no_ctrl := Stats.new()
	no_ctrl.label = "no-items first-13  "
	var it_sel := Stats.new()
	it_sel.label = "items    17-to-13"
	var it_ctrl := Stats.new()
	it_ctrl.label = "items    first-13  "
	var no_first_dealer_wins := 0
	var it_first_dealer_wins := 0
	for value in MATCHES:
		# ——— 无道具基线（与 tests/balance.gd 相同） ———
		var base := Duel.new(value, false)
		var base_first := base.current.wall.dealer
		while true:
			var g := base.current
			var other := Round.new(base.round_seed,
				{"life": g.life, "pool": g.pool, "dealer": g.wall.dealer, "with_items": false})
			if not same_deal(g, other):
				push_error("无道具对照发牌不一致，种子 %d" % value)
				quit(1)
				return
			if not play(g, no_sel, true) or not play(other, no_ctrl, false):
				push_error("无道具模拟中断，种子 %d" % value)
				quit(1)
				return
			if not base.advance():
				if g.life[base_first] > 0:
					no_first_dealer_wins += 1
				break
		# ——— 带道具：同 seed 独立对局，对照组共用每局 opening ———
		var duel := Duel.new(value, true)
		var first := duel.current.wall.dealer
		while true:
			var g := duel.current
			var other := Round.new(duel.round_seed,
				{"life": g.life.duplicate(), "pool": g.pool, "dealer": g.wall.dealer, "with_items": true,
				"items": g.items.duplicate(true), "amulet": g.amulet.duplicate(), "grant_items": false})
			if not same_deal(g, other) or g.items != other.items or g.amulet != other.amulet:
				push_error("道具对照开局不一致，种子 %d 局 %d" % [value, duel.number])
				quit(1)
				return
			if g.items_enabled and g.items[0] == [0, 0, 0, 0, 0, 0] and g.items[1] == [0, 0, 0, 0, 0, 0]:
				push_error("道具局开局双方均无道具，种子 %d 局 %d" % [value, duel.number])
				quit(1)
				return
			if not play(g, it_sel, true) or not play(other, it_ctrl, false):
				push_error("道具模拟中断，种子 %d" % value)
				quit(1)
				return
			if not duel.advance():
				if g.life[first] > 0:
					it_first_dealer_wins += 1
				break
	no_sel.report()
	no_ctrl.report()
	it_sel.report()
	it_ctrl.report()
	print("no-items matches=", MATCHES, " first_dealer_wins=", no_first_dealer_wins,
		" rounds_per_match=%.3f" % (float(no_sel.rounds) / MATCHES))
	print("items    matches=", MATCHES, " first_dealer_wins=", it_first_dealer_wins,
		" rounds_per_match=%.3f" % (float(it_sel.rounds) / MATCHES))
	quit()
