extends SceneTree

# 跨局继承 / 重试复现 / 护身符跨局 / 带道具对局的库存、护身符、生命、奖池守恒。
# 另验证 opening_tenpai、first_riichi 两个 Playtest 字段在真实对局中与规则一致。

const Items = preload("res://rules/items.gd")
const Round = preload("res://rules/round.gd")
const Duel = preload("res://rules/match.gd")
const Opponent = preload("res://rules/opponent.gd")
const Hand = preload("res://rules/hand.gd")
const Score = preload("res://rules/score.gd")

const KEY_COUNT := 6
const CONSERVATION_MATCHES := 64
const JUNK_A13 := [0, 4, 8, 12, 16, 20, 24, 28, 32, 36, 40, 44, 48]
const JUNK_B13 := [1, 5, 9, 13, 17, 21, 25, 29, 33, 37, 41, 45, 49]
const RON_WAIT := [8, 9, 10, 32, 33, 34, 36, 37, 38, 40, 41, 42, 53]
const RON_JUNK := [0, 4, 8, 12, 16, 20, 24, 28, 32, 36, 40, 44, 48, 52]

var failures := 0
var checks := 0
var _prev_amulet := [false, false]
var _prev_after := [2000, 2000]
var _prev_pool := 0
var _prev_dealer := 0


func check(ok: bool, title: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 40:
			push_error(title)


func total(inv: Array) -> int:
	var n := 0
	for value in inv:
		n += value
	return n


func empty_counts() -> Array:
	return [0, 0, 0, 0, 0, 0]


func new_event() -> Dictionary:
	return {"used": [empty_counts(), empty_counts()],
		"gained": [empty_counts(), empty_counts()],
		"heals": [0, 0]}


# 跑完当前局并记录期间的道具事件。一次 Opponent.play 至多产生一个道具动作。
func play_round_tracked(g: Round, ev: Dictionary, max_steps := 900) -> bool:
	var steps := 0
	while g.phase != Round.Phase.END:
		steps += 1
		if steps > max_steps:
			return false
		var before := g.history.size()
		var before_items := [g.items[0].duplicate(), g.items[1].duplicate()]
		var pre_life := g.life.duplicate()
		if g.phase == Round.Phase.SELECT:
			if not g.picks[0].locked:
				Opponent.play(g, 0)
			if g.phase == Round.Phase.SELECT and not g.picks[1].locked:
				Opponent.play(g, 1)
		else:
			if g.actor < 0:
				return false
			Opponent.play(g, g.actor)
		if g.phase != Round.Phase.END and g.history.size() <= before:
			return false
		for idx in range(before, g.history.size()):
			var e: Array = g.history[idx]
			if e[0] != &"item":
				continue
			var seat: int = e[1]
			var key: StringName = e[2]
			var k: int = Items.index_of(key)
			if k < 0:
				return false
			ev.used[seat][k] += 1
			if key == Items.BANDAGE:
				ev.heals[seat] += maxi(0, g.life[seat] - pre_life[seat])
			if key == Items.MAGNET:
				# 被夺 key 由对手库存的减少唯一确定（磁铁本身也可能被夺）。
				for j in KEY_COUNT:
					if g.items[1 - seat][j] < before_items[1 - seat][j]:
						ev.gained[seat][j] += 1
	return true


func play_round(g: Round, max_steps := 900) -> bool:
	return play_round_tracked(g, new_event(), max_steps)


func snapshot(duel: Duel) -> Dictionary:
	var g := duel.current
	return {"number": duel.number, "round_seed": duel.round_seed,
		"history": g.history.duplicate(true), "items": g.items.duplicate(true),
		"amulet": g.amulet.duplicate(), "life": g.life.duplicate(), "pool": g.pool,
		"dealer": g.wall.dealer, "hands": g.hands.duplicate(true),
		"wall_live": g.wall.live.duplicate(), "wall_dead": g.wall.dead.duplicate(),
		"result": g.result.duplicate(true), "settlement": g.settlement.duplicate(true),
		"tenpai": g.tenpai.duplicate(), "opening_tenpai": g.opening_tenpai.duplicate(),
		"first_riichi": g.first_riichi.duplicate()}


func reconstruct_opening(g: Round) -> Dictionary:
	return {"dealer": g.wall.dealer, "life": g.life.duplicate(), "pool": g.pool,
		"with_items": g.items_enabled, "items": g.items.duplicate(true),
		"amulet": g.amulet.duplicate(), "grant_items": false}


# ——— 1. 无道具 Duel 与默认 Round ———
func duel_no_items() -> void:
	var duel := Duel.new(3, false)
	check(not duel.items_enabled, "Duel.new(3,false).items_enabled=false")
	check(duel._opening == {"with_items": false}, "无道具 opening")
	var g := duel.current
	check(not g.items_enabled and g.items == [[0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0]], "无道具初始库存")
	check(g.amulet == [false, false], "无道具初始护身符")
	for seat in 2:
		var v := g.view(seat)
		check(v.items == [0, 0, 0, 0, 0, 0] and v.other_items == [0, 0, 0, 0, 0, 0], "无道具 view 库存 %d" % seat)
		check(v.item_options == [] and not v.item_window and not v.item_used, "无道具 view 窗口 %d" % seat)
		check(v.amulet == [false, false] and v.glimpse == {} and v.peek == [] and v.radio == {}, "无道具 view 情报 %d" % seat)
	var rounds := 0
	while true:
		rounds += 1
		check(play_round(duel.current), "无道具对局推进 seed3 round%d" % rounds)
		var cur := duel.current
		check(not cur.items_enabled, "无道具局 items_enabled=false")
		check(cur.items == [[0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0]] and cur.amulet == [false, false], "无道具局无库存/护身符")
		check(cur.item_used == false and cur.glimpse == {} and cur.peek == [[], []] and cur.radio == [{}, {}], "无道具局无道具状态")
		for e in cur.history.slice(1):
			check(e[0] != &"item", "无道具局 history 无 item")
		if not duel.advance():
			break
		check(not duel.items_enabled, "advance 继承 with_items=false")
		check(duel.current.items == [[0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0]], "下一局仍无道具")
		check(not duel.current.view(0).item_window, "下一局仍无窗口")
	check(rounds >= 2, "无道具对局至少 2 局")
	# 默认 Round.new(seed) 无道具。
	var plain := Round.new(9)
	check(not plain.items_enabled and plain.items == [[0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0]], "Round.new(seed) 默认无道具")
	check(plain.view(0).items == [0, 0, 0, 0, 0, 0] and plain.view(0).item_options == [], "默认 Round view")
	check(not plain.view(0).item_window and plain.view(0).other_items == [0, 0, 0, 0, 0, 0], "默认 Round 无窗口/无对手库存")


# ——— 2. 首局发放、上限、可复现 ———
func grant_and_limits() -> void:
	var seen := {}
	for seed in 30:
		var duel := Duel.new(seed)
		check(duel.items_enabled, "Duel.new(%d) 默认带道具" % seed)
		check(duel._opening.get("with_items") == true, "Duel opening with_items")
		var g := duel.current
		check(g.items_enabled, "Round items_enabled")
		for seat in 2:
			check(total(g.items[seat]) == Items.DEAL_COUNT, "首局各 2 件 seed=%d seat=%d got=%d" % [seed, seat, total(g.items[seat])])
			for k in KEY_COUNT:
				check(g.items[seat][k] >= 0 and g.items[seat][k] <= Items.MAX_COPIES, "首局每种 ≤2 seed=%d" % seed)
		seen[str(g.items)] = true
		# 同 seed 新局：库存、手牌、牌墙完全相同。
		var again := Duel.new(seed)
		check(again.current.items == g.items, "同 seed 库存可复现 seed=%d" % seed)
		check(again.current.hands == g.hands and again.current.wall.live == g.wall.live and again.current.wall.dead == g.wall.dead, "同 seed 发牌可复现 seed=%d" % seed)
		var plain := Round.new(seed, {"with_items": true})
		check(plain.items == g.items, "Round.new(seed,{with_items}) 与 Duel 首局同库存 seed=%d" % seed)
		# retry 首局：同 seed 下得到同样的新发道具。
		var duel2 := Duel.new(seed)
		Opponent.play(duel2.current, 0)
		duel2.retry()
		check(duel2.current.items == g.items and duel2.current.hands == g.hands, "retry 首局同库存/手牌 seed=%d" % seed)
	check(seen.size() >= 4, "30 个 seed 首局道具至少有 4 种不同结果，实际 %d" % seen.size())

	# 带入库存 + 补发：每种 ≤2、总数 ≤6、容量不足只补到 6。
	for seed in 20:
		var g := Round.new(seed, {"with_items": true, "items": [[2, 2, 2, 0, 0, 0], [0, 0, 0, 0, 0, 0]]})
		check(total(g.items[0]) == Items.MAX_ITEMS and total(g.items[1]) == Items.DEAL_COUNT, "满 6 方不再补 seed=%d got %d/%d" % [seed, total(g.items[0]), total(g.items[1])])
		check(g.items[0] == [2, 2, 2, 0, 0, 0], "满 6 方库存不变 seed=%d" % seed)
		for k in KEY_COUNT:
			check(g.items[1][k] <= Items.MAX_COPIES, "新补每种 ≤2 seed=%d" % seed)
		# 满 5 只补到 6。
		var h := Round.new(seed, {"with_items": true, "items": [[0, 0, 0, 0, 0, 0], [2, 2, 1, 0, 0, 0]]})
		check(total(h.items[1]) == Items.MAX_ITEMS, "5 件方补到 6 seed=%d got %d" % [seed, total(h.items[1])])
		check(h.items[1][0] == 2 and h.items[1][1] == 2 and h.items[1][2] <= 2, "每种 ≤2 seed=%d" % seed)
		# 每种已达 2 时只从其他种类补。
		var j := Round.new(seed, {"with_items": true, "items": [[0, 0, 0, 0, 0, 0], [2, 2, 2, 0, 0, 0]]})
		check(j.items[1] == [2, 2, 2, 0, 0, 0], "三种各 2 时不再补满 6 方的该三种 seed=%d" % seed)
		var k := Round.new(seed, {"with_items": true, "items": [[0, 0, 0, 0, 0, 0], [2, 2, 2, 2, 2, 2]]})
		check(total(k.items[1]) == 12 and k.items[1] == [2, 2, 2, 2, 2, 2], "已超 6 不再补 seed=%d" % seed)

	# grant_items=false 时不补发，但带道具模式仍开启（保留显式库存）。
	var fixed := Round.new(5, {"with_items": true, "grant_items": false,
		"items": [[1, 0, 0, 0, 0, 0], [0, 0, 0, 1, 0, 0]], "amulet": [true, false]})
	check(fixed.items == [[1, 0, 0, 0, 0, 0], [0, 0, 0, 1, 0, 0]], "grant_items=false 精确库存")
	check(fixed.amulet == [true, false], "opening 护身符")
	check(fixed.items_enabled, "grant_items=false 仍带道具模式")
	# 无道具模式忽略 items/amulet 入参。
	var muted := Round.new(5, {"with_items": false, "items": [[2, 2, 2, 2, 2, 2], [0, 0, 0, 0, 0, 0]], "amulet": [true, true]})
	check(muted.items == [[0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0]] and muted.amulet == [false, false], "无道具模式忽略库存/护身符")


# ——— 3. 重试复现：整局历史、库存、结算、opening_tenpai、first_riichi 全等 ———
func retry_replay() -> void:
	for seed in [3, 7, 11, 20]:
		var duel := Duel.new(seed)
		# 第 1 局重试。
		check(play_round(duel.current), "重试前第 1 局完成 seed=%d" % seed)
		var saved := snapshot(duel)
		duel.retry()
		check(snapshot(duel)["history"].size() == 1, "retry 后回到开局")
		check(play_round(duel.current), "重试后第 1 局完成 seed=%d" % seed)
		check(snapshot(duel) == saved, "第 1 局重试完全复现 seed=%d" % seed)
		var first_items: Array = saved.items
		# 进入第 2 局，再重试第 2 局。
		check(duel.advance(), "advance 到第 2 局 seed=%d" % seed)
		check(duel.number == 2 and duel.current.wall.dealer == saved.settlement.next_dealer, "第 2 局局号/庄家 seed=%d" % seed)
		check(duel.current.life == saved.settlement.after and duel.current.pool == saved.settlement.pool, "第 2 局生命/奖池 seed=%d" % seed)
		check(duel.current.amulet == saved.amulet, "第 2 局护身符继承 seed=%d" % seed)
		var round2_start := [duel.current.items[0].duplicate(), duel.current.items[1].duplicate()]
		for seat in 2:
			check(total(duel.current.items[seat]) == mini(Items.MAX_ITEMS, total(first_items[seat]) + Items.DEAL_COUNT),
				"第 2 局总数 = min(6, 上局+2) seed=%d seat=%d" % [seed, seat])
			for k in KEY_COUNT:
				check(duel.current.items[seat][k] >= first_items[seat][k] and duel.current.items[seat][k] <= Items.MAX_COPIES, "第 2 局按种继承+补发 seed=%d" % seed)
		# 用 reconstruct 的 opening 新建 Round 应与 Duel 的下一局完全一致（同 round_seed、同 opening）。
		var replay := Round.new(duel.round_seed, reconstruct_opening(duel.current))
		check(replay.items == duel.current.items and replay.hands == duel.current.hands and replay.amulet == duel.current.amulet, "第 2 局 opening 可重建 seed=%d" % seed)
		check(play_round(duel.current), "第 2 局完成 seed=%d" % seed)
		var saved2 := snapshot(duel)
		duel.retry()
		check(duel.number == 2 and duel.round_seed == saved2.round_seed, "第 2 局 retry 保持局号与 round_seed seed=%d" % seed)
		check(duel.current.items == round2_start, "第 2 局 retry 库存回到局初 seed=%d" % seed)
		check(play_round(duel.current), "第 2 局重放完成 seed=%d" % seed)
		check(snapshot(duel) == saved2, "第 2 局重试完全复现 seed=%d" % seed)


# ——— 4. 护身符跨局：有效伤害为 0 仍算和牌结束；消耗后不继承 ———
# 夹具：seat0 听三索（53 单骑 + 52 和牌），seat1 打 52，seat0 荣和（对对和 2 番）。
func ron_setup(duel: Duel, dealer: int, life: Array, pool: int, amulet: Array) -> Round:
	var g := duel.current
	g.wall.dealer = dealer
	g.life = life.duplicate()
	g.pool = pool
	g.amulet = amulet.duplicate()
	g.wall.dead[4] = 96
	g.wall.live = range(120, 160)
	g.hands[0] = RON_WAIT.duplicate()
	g.hands[1] = RON_JUNK.duplicate()
	g.melds = [[], []]
	g.discards = [[], [13]]
	g.rivers = [[], [52]]
	g.riichi = [false, false]
	g.double_riichi = [false, false]
	g.ippatsu = [false, false]
	g.missed = [false, false]
	g.blocked = []
	g.pending = {}
	g.tenpai = []
	g.drawn = -1
	g.rinshan = false
	g.item_used = false
	g.last_discard = 52
	g.last_normal = false
	g.actor = 0
	g.phase = Round.Phase.RESPONSE
	return g


func guard_cross_round() -> void:
	# 4.1 四暗刻役满 3200cc，被护身符与“倍满以上留 100cc”封顶：输家 600cc 只扣到 100cc。
	var duel := Duel.new(3)
	var g := ron_setup(duel, 1, [1100, 600], 5, [false, true])
	var offer: Dictionary = g.view(0).offer
	check(offer.get("action") == &"ron", "护身符夹具 offer 为 ron")
	check(offer.get("raw_damage") == 3200 and offer.get("damage") == 500 and offer.get("guard") == 300, "offer 预计伤害为封顶后 500，原始 3200")
	check(g.view(0).item_options == [] and not g.view(0).item_window, "响应时无道具窗口")
	check(g.view(1).offer == {}, "非 actor 无 offer")
	var items_at_end := [g.items[0].duplicate(), g.items[1].duplicate()]
	check(g.act(0, &"ron"), "seat0 荣和")
	var s := g.settlement
	check(g.phase == Round.Phase.END and g.result.winner == 0 and g.result.action == &"ron", "和牌结束本局")
	check(g.result.damage == 3200, "result.damage 保持原始 3200")
	check(s.raw_damage == 3200 and s.damage == 500 and s.guard == 300 and s.guard_used == true, "settlement 原始 3200/有效 500/guard 300")
	check(g.life == [1600, 100], "役满封顶后输家留 100cc %s" % str(g.life))
	check(s.after == [1600, 100] and s.recovered == 500 and s.paid == 500 and s.pool == 0, "赢家回收 500cc，输家扣到 100cc")
	check(s.outcome == &"continue", "留 100cc 仍判 continue")
	check(g.amulet == [false, false], "护身符消耗")
	check(g.view(0).settlement.get("guard_used") == true and g.view(0).settlement.get("damage") == 500 and g.view(0).settlement.get("raw_damage") == 3200, "view.settlement 字段")
	check(g.view(0).result.damage == 3200, "view.result.damage 为原始伤害")
	check(g.view(0).amulet == [false, false], "view.amulet 公开且已消耗")
	check(g.glimpse == {} and g.peek == [[], []] and g.radio == [{}, {}], "_finish 清空情报")
	# 跨局：有效伤害为 0 仍算和牌结束（guard_used 记录），护身符不继承、生命/奖池/庄家按 settlement 继承。
	check(duel.advance(), "有效 0 仍可 advance 到下一局")
	check(duel.number == 2, "进入第 2 局")
	check(duel.current.wall.dealer == s.next_dealer and duel.current.wall.dealer == 0, "下一局庄家 = 和牌者 seat0")
	check(duel.current.life == [1600, 100] and duel.current.pool == 0, "下一局生命/奖池继承")
	check(duel.current.amulet == [false, false], "已消耗护身符不跨局")
	for seat in 2:
		check(total(duel.current.items[seat]) == mini(Items.MAX_ITEMS, total(items_at_end[seat]) + Items.DEAL_COUNT), "下一局补发 2 件")
		check(duel.current.items[seat] != items_at_end[seat] or total(items_at_end[seat]) == Items.MAX_ITEMS, "下一局补发变化")

	# 4.2 无护身符：役满 3200cc 仍受保底限制，输家 200cc 只扣到 100cc，不会出局。
	duel = Duel.new(3)
	g = ron_setup(duel, 1, [1100, 200], 5, [false, false])
	check(g.view(0).offer.get("damage") == 100 and g.view(0).offer.get("raw_damage") == 3200 and g.view(0).offer.get("guard") == 0, "无护身符役满留 100cc")
	check(g.act(0, &"ron"), "无护身符荣和")
	s = g.settlement
	check(g.life == [1600, 100] and s.damage == 100 and s.raw_damage == 3200 and s.guard == 0 and not s.guard_used, "役满保底后输家留 100cc")
	check(s.outcome == &"continue" and g.result.damage == 3200, "留 100cc 不出局")
	check(duel.advance() and duel.current.life == [1600, 100], "幸存后进入下一局")
	check(g.amulet == [false, false], "无护身符保持 false")

	# 4.3 已到 100cc：护身符与保底叠加后有效伤害 0，不扣血。
	duel = Duel.new(3)
	g = ron_setup(duel, 1, [1100, 100], 1, [false, true])
	check(g.view(0).offer.get("damage") == 0 and g.view(0).offer.get("raw_damage") == 3200, "100cc + 护身符预计 0 伤")
	check(g.act(0, &"ron"), "100cc 荣和")
	s = g.settlement
	check(g.life == [1200, 100] and s.damage == 0 and s.guard_used and s.outcome == &"continue", "护身符与保底叠加，100cc 幸存")
	check(g.result.damage == 3200 and s.raw_damage == 3200 and s.recovered == 100 and s.paid == 100 and s.pool == 0, "原始伤害保留，奖池回收 100cc")
	check(duel.advance() and duel.current.life == [1200, 100] and duel.current.amulet == [false, false], "幸存后进入下一局")

	# 4.4 庄家四暗刻 4800cc，护身符抵消后仍按保底只扣到 100cc。
	duel = Duel.new(3)
	g = ron_setup(duel, 0, [1100, 200], 1, [false, true])
	check(g.view(0).offer.get("raw_damage") == 4800 and g.view(0).offer.get("damage") == 100 and g.view(0).offer.get("guard") == 300, "庄家役满 → 预计 100cc")
	check(g.act(0, &"ron"), "庄家荣和")
	s = g.settlement
	check(s.raw_damage == 4800 and s.damage == 100 and s.guard == 300 and s.guard_used, "役满保底后有效 100cc")
	check(g.life == [1200, 100] and g.result.damage == 4800 and s.recovered == 100 and s.paid == 100, "输家留 100cc，赢家回收 100cc")
	check(s.outcome == &"continue", "留 100cc 未击倒")
	check(duel.advance() and duel.current.life == [1200, 100], "下一局生命 100cc")
	check(duel.current.amulet == [false, false], "护身符已消耗")

	# 4.5 流局不消耗护身符，跨局保留。
	duel = Duel.new(9)
	g = duel.current
	# 走完选牌后强制流局：牌墙摸空路径由真实对局覆盖；此处直接调用 _finish 验证不消耗。
	g.amulet = [true, true]
	g.life = [100, 100]
	g.tenpai = [false, false]
	g.phase = Round.Phase.DISCARD
	g.actor = 0
	g.drawn = -1
	g._finish()
	check(g.settlement.guard == 0 and not g.settlement.guard_used and g.settlement.damage == 0 and g.settlement.raw_damage == 0, "流局无 guard")
	check(g.amulet == [true, true], "流局不消耗护身符")
	check(g.settlement.after == [0, 0] and g.settlement.outcome == &"tie", "流局同听惩罚后 -1 → tie")
	check(g.settlement.next_dealer == 1 - g.wall.dealer, "流局庄家规则")
	check(not duel.advance(), "tie 不可 advance")
	# 与真实匹配：用 Duel 构造流局保留护身符 → advance 继承。构造非平局流局：
	g = duel.current
	g.settlement = {}
	g.phase = Round.Phase.DISCARD
	g.actor = 0
	g.amulet = [false, true]
	g.life = [900, 800]
	g.tenpai = [true, false]
	g._finish()
	check(g.settlement.after == [900, 600] and g.settlement.outcome == &"continue", "流局非听方 -200cc")
	check(g.amulet == [false, true], "非平局流局护身符保留")
	check(duel.advance() and duel.current.amulet == [false, true], "流局后护身符跨局保留")
	check(duel.current.life == [900, 600], "流局后生命继承")
	for seat in 2:
		check(total(duel.current.items[seat]) == mini(Items.MAX_ITEMS, total(g.items[seat]) + Items.DEAL_COUNT), "流局后库存继承+补发 seat=%d" % seat)


# ——— 5. 真实对局守恒 + 跨局继承 + opening_tenpai/first_riichi ———
func scan_first_riichi(g: Round, seat: int) -> int:
	var count := 0
	for i in range(1, g.history.size()):
		var e: Array = g.history[i]
		if e[0] != &"discard" and e[0] != &"riichi":
			continue
		if e[1] != seat:
			continue
		count += 1
		if e[0] == &"riichi":
			var nxt: Array = g.history[i + 1] if i + 1 < g.history.size() else []
			if not nxt.is_empty() and nxt[0] in [&"ron", &"chankan"]:
				return -1
			return count
	return -1


# 校验 opening_tenpai 等于选牌锁定后（首次摸牌前）双方 13 张手牌的听牌状态。
func verify_opening_tenpai(seed: int, opening: Dictionary, with_items: bool) -> void:
	var r := Round.new(seed, opening)
	var expected := []
	for seat in 2:
		var before: Array = r.hands[seat].duplicate()
		for i in 4:
			r.act(seat, &"toggle", Opponent.choose(r.view(seat)))
		var marked: Array = r.view(seat).marked.duplicate()
		var rest := []
		for id in before:
			if id not in marked:
				rest.append(id)
		rest.sort()
		expected.append(Hand.tenpai(rest, []))
		check(r.act(seat, &"confirm"), "选牌确认 seat=%d" % seat)
	check(r.opening_tenpai == expected, "opening_tenpai == 选牌后 13 张听牌 seed=%d items=%s got=%s exp=%s" % [seed, str(with_items), str(r.opening_tenpai), str(expected)])
	check(r.phase == Round.Phase.DISCARD and r.drawn >= 0, "opening_tenpai 在首次摸牌后仍有值")
	check(r.first_riichi == [-1, -1], "开局 first_riichi=-1")


func conservation() -> void:
	var agg := {"matches": 0, "rounds": 0, "used": empty_counts(), "heals": 0, "magnet": 0,
		"guard_events": 0, "guard_damage": 0, "guard_zero": 0, "guard_saved": 0,
		"first_riichi_declared": 0, "first_riichi_sum": 0, "opening_ready": 0,
		"item_rounds": 0, "rounds_with_item": 0, "max_hold": 0, "won_rounds": 0, "draws": 0,
		"dealer_wins": 0, "no_item_guard_ok": 0}
	for value in CONSERVATION_MATCHES:
		var duel := Duel.new(value)
		var match_rounds := 0
		var round_prev_items := [[0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0]]
		var first_round := true
		while true:
			match_rounds += 1
			# 2000cc 下小牌与护身符会拉长对局，保留上限防止死循环。
			if match_rounds > 200:
				check(false, "对局超过 200 局 seed=%d" % value)
				break
			var g := duel.current
			# 跨局继承：第 2 局起 opening = 上局末库存 + 补发、护身符/生命/奖池/庄家继承。
			if not first_round:
				for seat in 2:
					check(total(g.items[seat]) == mini(Items.MAX_ITEMS, total(round_prev_items[seat]) + Items.DEAL_COUNT),
						"第 %d 局库存 = min(6, 上局 %d + 2) seat=%d" % [duel.number, total(round_prev_items[seat]), seat])
					for k in KEY_COUNT:
						check(g.items[seat][k] >= round_prev_items[seat][k] and g.items[seat][k] <= Items.MAX_COPIES,
							"第 %d 局按种继承+补发 seat=%d k=%d" % [duel.number, seat, k])
				check(duel.current.amulet == _prev_amulet, "第 %d 局护身符继承" % duel.number)
				check(duel.current.life == _prev_after and duel.current.pool == _prev_pool and g.wall.dealer == _prev_dealer, "第 %d 局生命/奖池/庄家继承" % duel.number)
			else:
				for seat in 2:
					check(total(g.items[seat]) == Items.DEAL_COUNT, "首局各 2 件 seed=%d" % value)
					check(g.amulet == [false, false], "首局无护身符")
			first_round = false

			var i0 := [g.items[0].duplicate(), g.items[1].duplicate()]
			var a0 := g.amulet.duplicate()
			var l0 := g.life.duplicate()
			var p0 := g.pool
			var ev := new_event()
			if not play_round_tracked(g, ev):
				check(false, "对局中断 seed=%d round=%d" % [value, duel.number])
				break
			check(g.phase == Round.Phase.END and not g.settlement.is_empty(), "对局正常结束 seed=%d round=%d" % [value, duel.number])
			verify_round(g, ev, i0, a0, l0, p0, agg, duel.number, value)
			agg.matches = value + 1
			# 记录下局继承来源。
			round_prev_items = [g.items[0].duplicate(), g.items[1].duplicate()]
			_prev_amulet = g.amulet.duplicate()
			_prev_after = g.life.duplicate()
			_prev_pool = g.pool
			_prev_dealer = g.settlement.next_dealer
			if not duel.advance():
				break
		check(duel.current.phase == Round.Phase.END, "对局终态为 END seed=%d" % value)
	check(agg.matches == CONSERVATION_MATCHES, "保存场次 %d" % agg.matches)
	for k in KEY_COUNT:
		check(agg.used[k] > 0, "AI 在真实对局中用过道具 %s（%d 次）" % [Items.display(Items.KEYS[k]), agg.used[k]])
	check(agg.heals > 0, "绷带治疗共 %d cc" % agg.heals)
	check(agg.guard_events > 0, "护身符触发 %d 次" % agg.guard_events)
	check(agg.magnet > 0, "磁铁使用 %d 次" % agg.magnet)
	print("conservation matches=", agg.matches, " rounds=", agg.rounds,
		" used=[", agg.used[0], ",", agg.used[1], ",", agg.used[2], ",", agg.used[3], ",", agg.used[4], ",", agg.used[5], "]",
		" heals=", agg.heals, " guard_events=", agg.guard_events, " guard_damage=", agg.guard_damage,
		" guard_zero=", agg.guard_zero, " magnet=", agg.magnet,
		" first_riichi=", agg.first_riichi_sum, "/", agg.first_riichi_declared,
		" opening_ready=", agg.opening_ready, "/", agg.rounds * 2)


func verify_round(g: Round, ev: Dictionary, i0: Array, a0: Array, l0: Array, p0: int, agg: Dictionary, number: int, value: int) -> void:
	var i1 := [g.items[0].duplicate(), g.items[1].duplicate()]
	var a1 := g.amulet.duplicate()
	var l1 := g.life.duplicate()
	var s := g.settlement
	var tag := "seed=%d round=%d" % [value, number]
	var winner: int = g.result.winner if not g.result.is_empty() else -1
	var loser: int = 1 - winner if winner >= 0 else -1
	var amulet_index := Items.index_of(Items.AMULET)
	var bandage_index := Items.index_of(Items.BANDAGE)
	var magnet_index := Items.index_of(Items.MAGNET)
	# 立直成立（_resolve_response 设 riichi）时生命 -1、奖池 +1；宣告牌被荣和则未成立。
	var riichi_count := [0, 0]
	for i in range(1, g.history.size()):
		var e: Array = g.history[i]
		if e[0] == &"riichi":
			var nxt: Array = g.history[i + 1] if i + 1 < g.history.size() else []
			if nxt.is_empty() or nxt[0] not in [&"ron", &"chankan"]:
				riichi_count[e[1]] += 1
	var riichi_sum: int = riichi_count[0] + riichi_count[1]

	# 库存守恒（按种、按方、全局；磁铁转移计入：己方失去 = 对方所得）。
	for seat in 2:
		for k in KEY_COUNT:
			check(i0[seat][k] + ev.gained[seat][k] == i1[seat][k] + ev.used[seat][k] + ev.gained[1 - seat][k],
				"库存守恒 %s seat=%d k=%d: 期初 %d + 得 %d != 期末 %d + 用 %d + 被夺 %d" % [tag, seat, k, i0[seat][k], ev.gained[seat][k], i1[seat][k], ev.used[seat][k], ev.gained[1 - seat][k]])
		check(total(i1[seat]) == total(i0[seat]) + _sum(ev.gained[seat]) - _sum(ev.gained[1 - seat]) - _sum(ev.used[seat]), "库存总数守恒 %s seat=%d" % [tag, seat])
		check(total(i1[seat]) <= Items.MAX_ITEMS, "库存 ≤6 %s seat=%d" % [tag, seat])
		for k in KEY_COUNT:
			check(i1[seat][k] >= 0 and i1[seat][k] <= Items.MAX_COPIES, "每种 0..2 %s seat=%d k=%d" % [tag, seat, k])
	for k in KEY_COUNT:
		var before: int = i0[0][k] + i0[1][k]
		var after: int = i1[0][k] + i1[1][k]
		var used: int = ev.used[0][k] + ev.used[1][k]
		check(before - used == after, "全局按种库存守恒 %s k=%d: %d - %d != %d" % [tag, k, before, used, after])
	# 磁铁：被夺总数 = 磁铁使用次数（每次成功使用必夺 1 件）。
	check(ev.gained[0][0] + ev.gained[0][1] + ev.gained[0][2] + ev.gained[0][3] + ev.gained[0][4] + ev.gained[0][5]
		+ ev.gained[1][0] + ev.gained[1][1] + ev.gained[1][2] + ev.gained[1][3] + ev.gained[1][4] + ev.gained[1][5]
		== ev.used[0][magnet_index] + ev.used[1][magnet_index], "磁铁守恒 %s" % tag)

	# 护身符守恒：期初 + 本局激活 - 本局触发 = 期末；触发必在生效状态。
	var guard_used: bool = s.get("guard_used", false) == true
	var guard: int = s.get("guard", 0)
	for seat in 2:
		var activated: int = ev.used[seat][amulet_index]
		check(activated <= 1, "本局护身符最多激活 1 次 %s seat=%d" % [tag, seat])
		check(not (a0[seat] and activated > 0), "已激活不可再激活 %s seat=%d" % [tag, seat])
		var triggered: int = 1 if guard_used and seat == loser else 0
		check((1 if a0[seat] else 0) + activated - triggered == (1 if a1[seat] else 0),
			"护身符守恒 %s seat=%d 期初 %s + 激活 %d - 触发 %d != 期末 %s" % [tag, seat, str(a0[seat]), activated, triggered, str(a1[seat])])
	if not g.result.is_empty():
		check(guard_used == (a0[loser] or ev.used[loser][amulet_index] > 0), "护身符触发条件 %s loser=%d" % [tag, loser])
		check(guard == (Items.GUARD if guard_used else 0), "settlement.guard 值 %s" % tag)
		check(not a1[loser], "触发后输家护身符消失 %s" % tag)

	# 生命守恒（含回血；绷带每次实际 +200cc，因仅 life<2000 时合法）。
	var heals := [ev.heals[0], ev.heals[1]]
	var cost := [riichi_count[0] * Score.STICK, riichi_count[1] * Score.STICK]
	for seat in 2:
		check(heals[seat] <= ev.used[seat][bandage_index] * Items.HEAL, "绷带治疗量不超过次数×200 %s seat=%d" % [tag, seat])
		check(l0[seat] >= 1 and l0[seat] <= Items.MAX_LIFE, "期初生命 1..2000 %s seat=%d got %d" % [tag, seat, l0[seat]])
		check(l1[seat] >= 0 and l1[seat] <= Items.MAX_LIFE, "期末生命 0..2000 %s seat=%d got %d" % [tag, seat, l1[seat]])
	var expected := [0, 0]
	if g.result.is_empty():
		var penalty := Score.PENALTY if g.tenpai[0] == g.tenpai[1] else Score.PENALTY_OPEN
		for seat in 2:
			var dmg := 0 if g.tenpai[seat] else penalty
			expected[seat] = maxi(0, s.before[seat] - dmg)
			check(l1[seat] == expected[seat], "流局生命守恒 %s seat=%d: %d-%d != %d" % [tag, seat, s.before[seat], dmg, l1[seat]])
		check(s.raw_damage == 0 and s.damage == 0 and guard == 0 and not guard_used, "流局无伤害/不消耗护身符 %s" % tag)
		check(g.pool == p0 + riichi_sum and s.paid == 0 and s.recovered == 0 and s.pool == p0 + riichi_sum, "流局 pool 只增立直注 %s" % tag)
		check(s.next_dealer == (g.wall.dealer if g.tenpai[g.wall.dealer] else 1 - g.wall.dealer), "流局庄家规则 %s" % tag)
		agg.draws += 1
	else:
		var raw: int = g.result.damage
		var effective: int = s.damage
		var pool_at_win: int = (p0 + riichi_sum) * Score.STICK
		var loser_before: int = s.before[loser]
		check(s.raw_damage == raw, "settlement.raw_damage == result.damage %s" % tag)
		var expect_effective := maxi(0, raw - guard)
		if g.result.get("limit", &"") in [&"baiman", &"sanbaiman", &"yakuman"]:
			expect_effective = mini(expect_effective, maxi(0, loser_before - Score.KEEP))
		check(effective == expect_effective, "有效伤害 = 抵消并按倍满保底 %s" % tag)
		check(g.phase == Round.Phase.END, "和牌结束本局 %s" % tag)
		var recovered: int = s.recovered
		var win_before: int = s.before[winner]
		check(recovered == mini(pool_at_win, Items.MAX_LIFE - win_before), "赢家回复 = min(pool, 2000-赢家生命) %s: pool=%d win_before=%d got=%d" % [tag, pool_at_win, win_before, recovered])
		check(s.paid == pool_at_win and s.pool == 0, "和牌支付全部奖池 %s" % tag)
		expected[winner] = win_before + recovered
		expected[loser] = maxi(0, loser_before - effective)
		check(l1[winner] == expected[winner], "赢家生命 = 结算前+回复 %s: %d+%d != %d" % [tag, win_before, recovered, l1[winner]])
		check(l1[loser] == expected[loser], "输家生命 = 结算前-有效伤害 %s: %d-%d != %d" % [tag, loser_before, effective, l1[loser]])
		var want_outcome := &"continue"
		if l1[0] == 0 and l1[1] == 0:
			want_outcome = &"tie"
		elif l1[0] == 0:
			want_outcome = &"loss"
		elif l1[1] == 0:
			want_outcome = &"win"
		check(s.outcome == want_outcome, "outcome 由 after 判定 %s got %s want %s" % [tag, str(s.outcome), str(want_outcome)])
		check(s.next_dealer == winner, "和牌后 next_dealer = 和牌者 %s" % tag)
		agg.won_rounds += 1
		if winner == g.wall.dealer:
			agg.dealer_wins += 1
		if guard_used:
			agg.guard_events += 1
			agg.guard_damage += guard
			if effective == 0:
				agg.guard_zero += 1
			if loser_before <= raw:
				agg.guard_saved += 1

	# 情报清空与统计。
	check(g.glimpse == {} and g.peek == [[], []] and g.radio == [{}, {}], "结束后情报清空 %s" % tag)
	agg.rounds += 1
	agg.heals += heals[0] + heals[1]
	for k in KEY_COUNT:
		agg.used[k] += ev.used[0][k] + ev.used[1][k]
	agg.magnet += ev.used[0][magnet_index] + ev.used[1][magnet_index]
	var used_any := _sum(ev.used[0]) + _sum(ev.used[1])
	if used_any > 0:
		agg.rounds_with_item += 1

	# first_riichi 与 history 一致（含立直宣言被荣和的情形；双立直 = 1）。
	for seat in 2:
		check(g.first_riichi[seat] == scan_first_riichi(g, seat), "first_riichi 与 history 一致 %s seat=%d got %d want %d" % [tag, seat, g.first_riichi[seat], scan_first_riichi(g, seat)])
	var first := -1
	for seat in 2:
		if g.first_riichi[seat] >= 0 and (first < 0 or g.first_riichi[seat] < first):
			first = g.first_riichi[seat]
	if first > 0:
		agg.first_riichi_declared += 1
		agg.first_riichi_sum += first
	# opening_tenpai 为两个 bool。
	check(typeof(g.opening_tenpai) == TYPE_ARRAY and g.opening_tenpai.size() == 2, "opening_tenpai 结构 %s" % tag)
	check(typeof(g.opening_tenpai[0]) == TYPE_BOOL and typeof(g.opening_tenpai[1]) == TYPE_BOOL, "opening_tenpai 元素为 bool %s got %s" % [tag, str(g.opening_tenpai)])
	for seat in 2:
		if g.opening_tenpai[seat]:
			agg.opening_ready += 1
	# 旧 tenpai 仅流局用：和牌局应保持默认 []。
	if not g.result.is_empty():
		check(g.tenpai == [], "和牌局旧 tenpai 保持默认 %s" % tag)


func _sum(arr: Array) -> int:
	var n := 0
	for v in arr:
		n += v
	return n


func opening_and_first_riichi() -> void:
	# 真实开局：opening_tenpai 与选牌后 13 张手牌听牌一致（带道具/无道具各若干 seed）。
	for seed in [0, 2, 5, 13, 21, 42]:
		verify_opening_tenpai(seed, {"with_items": true}, true)
		verify_opening_tenpai(seed, {"with_items": false}, false)
	# 第 2 局（带继承库存/护身符/庄家/生命）同样成立。
	var duel := Duel.new(4)
	check(play_round(duel.current), "准备第 2 局")
	check(duel.advance(), "进入第 2 局")
	var cur := duel.current
	var opening := reconstruct_opening(cur)
	check(opening.items == cur.items and opening.dealer == cur.wall.dealer, "第 2 局 opening 重建字段")
	check(play_round(cur), "第 2 局完成")
	check(duel.advance(), "进入第 3 局")
	var r := Round.new(duel.round_seed, reconstruct_opening(duel.current))
	check(r.items == duel.current.items and r.hands == duel.current.hands, "继承局 opening 可重建")
	# 重试第 3 局后再玩一次，opening_tenpai 与 first_riichi 相同。
	check(play_round(duel.current), "第 3 局完成")
	var saved := snapshot(duel)
	duel.retry()
	check(play_round(duel.current), "第 3 局重放")
	check(snapshot(duel) == saved, "第 3 局重试完全复现")
	check(snapshot(duel)["opening_tenpai"] == saved.opening_tenpai and snapshot(duel)["first_riichi"] == saved.first_riichi, "opening_tenpai/first_riichi 重试一致")


func _init() -> void:
	duel_no_items()
	grant_and_limits()
	retry_replay()
	guard_cross_round()
	opening_and_first_riichi()
	conservation()
	print("items_match checks=", checks, " failures=", failures)
	quit(int(failures > 0))
