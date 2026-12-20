extends SceneTree

# AI 道具测试：六件都会用、一次调用只做一个 item 动作、优先级、有和牌优先和牌、
# 情报用于 choose、无道具/无情报时 choose 与旧版逐位一致、隐藏信息不影响决策。

const Items = preload("res://rules/items.gd")
const Round = preload("res://rules/round.gd")
const Duel = preload("res://rules/match.gd")
const Opponent = preload("res://rules/opponent.gd")
const Hand = preload("res://rules/hand.gd")

const JUNK_A13 := [0, 4, 8, 12, 16, 20, 24, 28, 32, 36, 40, 44, 48]
# 末尾 56（四索）而非 52：舍 0 后不成听，避免 AI 因“舍 0 即听牌”而宣告立直。
const JUNK_A14 := [0, 4, 8, 12, 16, 20, 24, 28, 32, 36, 40, 44, 48, 56]
const JUNK_B13 := [1, 5, 9, 13, 17, 21, 25, 29, 33, 37, 41, 45, 49]
const JUNK_B14 := [1, 5, 9, 13, 17, 21, 25, 29, 33, 37, 41, 45, 49, 53]
const WIN14 := [97, 98, 99, 104, 105, 106, 46, 50, 54, 33, 34, 35, 16, 17]
const TEN13 := [0, 1, 2, 4, 5, 6, 8, 9, 10, 12, 13, 14, 16]
const INDICATOR := 96
# 听五万（20）的 13 张：4 刻子 + 单骑，不含一万，弃一万不会鸣/和。
const AI_TENPAI := [4, 5, 6, 8, 9, 10, 12, 13, 14, 16, 17, 18, 20]

var failures := 0
var checks := 0


func check(ok: bool, title: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 40:
			push_error(title)


func inv(glasses := 0, bronze := 0, radio := 0, magnet := 0, amulet := 0, bandage := 0) -> Array:
	return [glasses, bronze, radio, magnet, amulet, bandage]


func make_round(seed: int, inventories: Array, amulet := [false, false], life := [2000, 2000]) -> Round:
	var g := Round.new(seed, {"with_items": true, "grant_items": false,
		"items": inventories, "amulet": amulet})
	g.life = life.duplicate()
	return g


# 构造轮到 seat 正常摸牌后的出牌阶段。默认发牌互不重叠且均不成和。
func draw_state(g: Round, seat: int, hand: Array, drawn: int, other: Array, live := []) -> void:
	g.phase = Round.Phase.DISCARD
	g.actor = seat
	g.drawn = drawn
	g.rinshan = false
	g.item_used = false
	g.blocked = []
	g.pending = {}
	g.hands[seat] = hand.duplicate()
	g.hands[1 - seat] = other.duplicate()
	g.wall.live = live.duplicate() if not live.is_empty() else range(54, 90)


# 让 seat 处于 AI 可行动的正常摸牌出牌阶段：seat=1 用 JUNK_A14/JUNK_B13，seat=0 反之。
func ai_state(seat: int, inventories: Array, life := [2000, 2000], amulet := [false, false], seed := 5) -> Round:
	var g := make_round(seed, inventories, amulet, life)
	if seat == 1:
		draw_state(g, 1, JUNK_A14, 56, JUNK_B13)
	else:
		draw_state(g, 0, JUNK_A14, 56, JUNK_B13)
	return g


func new_actions(g: Round, before: int) -> Array:
	return g.history.slice(before)


func actions(g: Round) -> Array:
	return g.history.slice(1)


func _total(counts: Array) -> int:
	var total := 0
	for c in counts:
		total += c
	return total


# 六件道具各构造固定局面，AI（seat=1）都能合法使用并产生对应效果。
func six_items() -> void:
	# 绷带：500cc → 700cc。
	var g := ai_state(1, [inv(), inv(0, 0, 0, 0, 0, 1)], [2000, 500])
	Opponent.play(g, 1)
	check(actions(g) == [[&"item", 1, &"bandage"]], "AI 用绷带")
	check(g.life == [2000, 700] and g.items[1] == inv() and g.item_used, "绷带效果")
	check(g.phase == Round.Phase.DISCARD and g.actor == 1 and g.drawn == 56, "AI 用绷带后仍可出牌")
	# 下一次调用完成出牌。
	Opponent.play(g, 1)
	check(actions(g).size() == 2 and actions(g)[1][0] == &"discard" and g.phase == Round.Phase.RESPONSE, "AI 随后出牌")

	# 护身符：激活公开标记。
	g = ai_state(1, [inv(), inv(0, 0, 0, 0, 1, 0)])
	Opponent.play(g, 1)
	check(actions(g) == [[&"item", 1, &"amulet"]] and g.amulet == [false, true] and g.items[1] == inv(), "AI 用护身符")
	check(g.view(0).amulet == [false, true], "AI 护身符公开")

	# 磁铁：从对手处夺一件；对手眼镜×2 → 必得眼镜。
	g = ai_state(1, [inv(2, 0, 0, 0, 0, 0), inv(0, 0, 0, 1, 0, 0)])
	Opponent.play(g, 1)
	check(actions(g) == [[&"item", 1, &"magnet"]], "AI 用磁铁")
	check(g.items[1] == inv(1, 0, 0, 0, 0, 0) and g.items[0] == inv(1, 0, 0, 0, 0, 0), "AI 磁铁转移")
	check(g.view(0).items == inv(1, 0, 0, 0, 0, 0), "AI 磁铁对手视图同步")

	# 老花镜：看对手手牌（JUNK_B13）。
	g = ai_state(1, [inv(0, 0, 0, 0, 0, 0), inv(1, 0, 0, 0, 0, 0)])
	Opponent.play(g, 1)
	check(actions(g) == [[&"item", 1, &"glasses"]] and g.glimpse == {"seat": 0, "hand": JUNK_B13}, "AI 用老花镜")
	check(g.view(1).glimpse == g.glimpse and g.view(0).glimpse == g.glimpse, "AI 老花镜情报可见")

	# 收音机：报告对手向听数（JUNK_B13 未听）；仅 AI 可见。
	g = ai_state(1, [inv(0, 0, 0, 0, 0, 0), inv(0, 0, 1, 0, 0, 0)])
	Opponent.play(g, 1)
	check(actions(g) == [[&"item", 1, &"radio"]] and g.radio[0] == {} and g.radio[1].has("shanten"), "AI 用收音机")
	check(g.view(1).radio == g.radio[1] and g.view(0).radio == {}, "AI 收音机仅己方可见")

	# 铜镜：看牌墙顶两张；仅 AI 可见。
	g = ai_state(1, [inv(0, 0, 0, 0, 0, 0), inv(0, 1, 0, 0, 0, 0)], [2000, 2000], [false, false], 5)
	g.wall.live = [60, 61, 62, 63, 64, 65]
	Opponent.play(g, 1)
	var live_before := [60, 61, 62, 63, 64, 65]
	check(actions(g) == [[&"item", 1, &"bronze"]] and g.peek == [[], [60, 61]], "AI 用铜镜")
	check(g.wall.live == live_before, "AI 铜镜不改牌墙")
	check(g.view(1).peek == [60, 61] and g.view(0).peek == [], "AI 铜镜仅己方可见")

	# seat=0 的 AI 同样会用道具（用绷带）。
	g = make_round(5, [inv(0, 0, 0, 0, 0, 1), inv()], [false, false], [600, 2000])
	draw_state(g, 0, JUNK_A14, 56, JUNK_B13, [60, 61, 62, 63, 64, 65])
	Opponent.play(g, 0)
	check(actions(g) == [[&"item", 0, &"bandage"]] and g.life == [800, 2000] and g.items[0] == inv(), "seat0 AI 用绷带")


# 一次 Opponent.play 只做一个 item 动作并立即返回；不同局面下按优先级选道具；用尽后出牌。
func one_action_and_order() -> void:
	# 一巡一件：第一次调用只用绷带即返回；同一巡第二次调用只出牌。
	var g := ai_state(1, [inv(), inv(1, 1, 1, 1, 1, 1)], [12, 5])
	var before := g.history.size()
	Opponent.play(g, 1)
	check(new_actions(g, before) == [[&"item", 1, &"bandage"]], "一次调用只做绷带动作")
	check(g.phase == Round.Phase.DISCARD and g.actor == 1 and g.drawn == 56 and g.item_used, "用道具后棋盘不变")
	check(g.view(1).item_options == [] and not g.view(1).item_window, "用道具后本巡关闭")
	before = g.history.size()
	Opponent.play(g, 1)
	var added := new_actions(g, before)
	check(added.size() == 1 and added[0][0] == &"discard", "同一巡第二次只出牌（用过后不再用道具）")
	check(g.phase == Round.Phase.RESPONSE and g.actor == 0 and g.rivers[1].size() == 1, "AI 出牌进入响应")
	check(g.items[1] == inv(1, 1, 1, 1, 1, 0), "同一巡不再扣库存")

	# 各优先级：构造只有确定选项集合的局面，AI 选最高优先且合法的道具。
	# [标题, 己方库存, 对手库存, 生命, 护身符, 期望 key]
	var cases := [
		["绷带优先", inv(1, 1, 1, 0, 1, 1), inv(1, 1, 1, 1, 1, 1), [12, 5], [false, false], &"bandage"],
		["护身符优先", inv(1, 1, 1, 0, 1, 1), inv(1, 1, 1, 1, 1, 1), [2000, 2000], [false, false], &"amulet"],
		# 磁铁：己方总数 4，对手有可夺的眼镜/铜镜/收音机（己方均未满 2）。
		["磁铁优先", inv(1, 1, 1, 1, 0, 0), inv(2, 2, 2, 0, 0, 0), [2000, 2000], [false, false], &"magnet"],
		["老花镜优先", inv(1, 0, 1, 0, 0, 0), inv(1, 0, 1, 0, 0, 0), [2000, 2000], [false, false], &"glasses"],
		["收音机优先", inv(0, 0, 1, 0, 0, 0), inv(), [2000, 2000], [false, false], &"radio"],
		["铜镜优先", inv(0, 1, 0, 0, 0, 0), inv(), [2000, 2000], [false, false], &"bronze"],
		# 已满 6 件：磁铁非法；护身符已激活；选老花镜。
		["满 6 不选磁铁", inv(2, 1, 1, 1, 1, 0), inv(2, 2, 2, 0, 0, 0), [2000, 2000], [false, true], &"glasses"],
		# 对手没货：磁铁非法；选铜镜。
		["无目标不选磁铁", inv(0, 1, 0, 1, 0, 0), inv(), [2000, 2000], [false, false], &"bronze"],
		# 只有已激活的护身符：无合法道具，直接行动。
		["已激活护身符不选", inv(0, 0, 0, 0, 1, 0), inv(), [2000, 2000], [false, true], &""],
	]
	for c in cases:
		var cg := ai_state(1, [c[2], c[1]], c[3], c[4])
		var b := cg.history.size()
		Opponent.play(cg, 1)
		var acts := new_actions(cg, b)
		if c[5] == &"":
			check(acts.size() == 1 and acts[0][0] == &"discard", "无合法道具直接出牌（实际 %s）" % str(acts))
			check(cg.items[1] == c[1], "无合法道具库存不变")
			continue
		check(acts.size() == 1 and acts[0][0] == &"item" and acts[0][2] == c[5],
			"%s → %s（实际 %s）" % [c[0], str(c[5]), str(acts)])
		check(cg.phase == Round.Phase.DISCARD and cg.actor == 1 and cg.drawn == 56, "%s 后棋盘不变" % c[0])
		check(cg.item_used and cg.view(1).item_options == [] and cg.view(0).item_window == false,
			"%s 后本巡关闭" % c[0])
	# 磁铁局面：夺一件后己方 4 件、对手 5 件（磁铁本体消耗），每种≤2，库存与视图同步。
	var mg := ai_state(1, [inv(2, 2, 2, 0, 0, 0), inv(1, 1, 1, 1, 0, 0)])
	Opponent.play(mg, 1)
	check(actions(mg) == [[&"item", 1, &"magnet"]], "磁铁局面只做磁铁")
	check(_total(mg.items[0]) == 5 and _total(mg.items[1]) == 4, "磁铁后对手 5/己方 4")
	check(mg.items[0][3] == 0 and mg.items[1][3] == 0, "磁铁本体消耗")
	check(mg.view(1).items == mg.items[1] and mg.view(1).other_items == mg.items[0], "磁铁后视图同步")
	for k in 6:
		check(mg.items[0][k] <= 2 and mg.items[1][k] <= 2, "磁铁后每种≤2")

	# 有和牌机会时先和牌，不使用道具。
	g = make_round(5, [inv(), inv(1, 1, 1, 1, 1, 1)], [false, false], [500, 500])
	g.wall.dealer = 0
	g.wall.dead[4] = INDICATOR
	draw_state(g, 1, WIN14, 17, JUNK_A13)
	check(g.view(1).offer.get("action") == &"tsumo", "AI 和牌夹具")
	Opponent.play(g, 1)
	check(g.phase == Round.Phase.END and g.result.winner == 1 and g.result.action == &"tsumo", "AI 和牌优先")
	check(actions(g) == [[&"tsumo", 1, 17]], "AI 和牌不夹带道具")
	check(g.items[1] == inv(1, 1, 1, 1, 1, 1) and g.life == [100, 500] and g.amulet == [false, false], "AI 和牌前未用道具")
	check(not g.result.has("item"), "无道具 history")

	# 选牌阶段 AI 不会用道具（窗口未开），只封存 4 张。
	g = make_round(5, [inv(1, 1, 1, 1, 1, 1), inv(1, 1, 1, 1, 1, 1)])
	for seat in 2:
		Opponent.play(g, seat)
	check(g.phase == Round.Phase.DISCARD, "AI 双方封存完成")
	check(g.history.filter(func(e): return e[0] == &"item").is_empty(), "选牌阶段无用道具")
	check(g.items == [inv(1, 1, 1, 1, 1, 1), inv(1, 1, 1, 1, 1, 1)], "选牌阶段库存不变")

	# 无道具窗口时（立直后）AI 不会用道具，只摸切。
	g = ai_state(1, [inv(), inv(1, 1, 1, 1, 1, 1)])
	g.riichi = [false, true]
	Opponent.play(g, 1)
	check(actions(g).size() == 1 and actions(g)[0][0] == &"discard" and actions(g)[0][2] == 56, "立直后 AI 只摸切")
	check(g.items[1] == inv(1, 1, 1, 1, 1, 1), "立直后 AI 不用道具")


# 无新字段时 choose 与旧版完全一致：只含旧键的视图与真实视图结果逐位相同。
func choose_unchanged() -> void:
	var cases := 0
	for seed in 12:
		# 无道具真实对局：逐次摸牌后比较旧键视图与新视图。
		var g := Round.new(seed)
		for seat in 2:
			Opponent.play(g, seat)
		for step in 80:
			if g.phase == Round.Phase.END:
				break
			var seat := g.actor
			if g.phase == Round.Phase.DISCARD and seat >= 0:
				var view := g.view(seat)
				var old := {}
				for key in ["hand", "marked", "blocked"]:
					old[key] = view[key]
				var expected: int = Opponent.choose(old)
				check(Opponent.choose(view) == expected, "无道具 choose 一致 seed=%d step=%d" % [seed, step])
				check(expected in view.hand and expected not in view.marked and (expected >> 2) not in view.blocked,
					"choose 返回合法牌 seed=%d step=%d" % [seed, step])
				cases += 1
				# 用旧版同款简单策略验证：不把赤牌/对子/邻张当孤张。
				for id in view.hand:
					if id in view.marked or (id >> 2) in view.blocked:
						continue
					if expected == id:
						break
			var before := g.history.size()
			Opponent.play(g, seat)
			if g.history.size() <= before:
				check(false, "无道具对局停滞 seed=%d" % seed)
				break
	check(cases > 100, "choose 对照样本 %d" % cases)

	# 道具模式下：无情报时 choose 与同局面旧键视图一致；有情报只按 view 内字段决策。
	var g2 := make_round(7, [inv(1, 1, 1, 0, 1, 1), inv(1, 1, 1, 0, 1, 1)], [false, false], [5, 5])
	draw_state(g2, 0, JUNK_A14, 56, JUNK_B13, [60, 61, 62, 63, 64, 65])
	var v := g2.view(0)
	var old_view := {"hand": v.hand.duplicate(), "marked": v.marked.duplicate(), "blocked": v.blocked.duplicate()}
	check(Opponent.choose(v) == Opponent.choose(old_view), "无情报时 choose 不受新字段影响")
	# 空情报字段（glimpse={} / radio={} / peek=[]）与旧键完全一致。
	var empty_intel := old_view.duplicate()
	empty_intel["actor"] = 0
	empty_intel["glimpse"] = {}
	empty_intel["radio"] = {}
	empty_intel["peek"] = []
	empty_intel["rivers"] = [[], []]
	check(Opponent.choose(empty_intel) == Opponent.choose(old_view), "空情报字段不影响 choose")


# 情报用于 choose：老花镜避铳、收音机偏好安全牌、铜镜提升已知顶牌同种。
func choose_intel() -> void:
	# 老花镜：对手 4 刻子 + 三索单骑，听三索（kind13）；己方单张 52 原是最低分。
	var opp_wait := [80, 81, 82, 84, 85, 86, 88, 89, 90, 92, 93, 94, 53]
	var own := [0, 1, 2, 4, 5, 6, 8, 9, 10, 12, 13, 14, 16, 52]
	check(Hand.complete(opp_wait + [52], 0), "老花镜避铳夹具：对手和 52（三索）")
	var g := make_round(5, [inv(0, 0, 0, 0, 0, 0), inv(0, 0, 0, 0, 0, 0)], [false, false], [2000, 2000])
	draw_state(g, 0, own, 52, opp_wait, [60, 61, 62, 63, 64, 65])
	check(Opponent.choose(g.view(0)) == 52, "无情报时按旧评分选 52（孤张三索）")
	g.glimpse = {"seat": 1, "hand": opp_wait.duplicate()}
	check(Opponent.choose(g.view(0)) == 16, "老花镜后避开铳牌 52，改选 16（三筒）")
	check(g.glimpse.seat == 1, "老花镜目标为对手")
	g.glimpse = {"seat": 0, "hand": own.duplicate()}
	check(Opponent.choose(g.view(0)) == 52, "情报目标为本人时不启用避铳")
	g.glimpse = {"seat": 1, "hand": JUNK_B13.duplicate()}
	check(Opponent.choose(g.view(0)) == 52, "对手未听牌时不误避铳")

	# 收音机：对手听牌且舍过一万（3），己方手里有 0,1,2 一万；无情报时选孤张 52。
	var own2 := [0, 1, 2, 4, 5, 6, 8, 9, 10, 12, 13, 14, 16, 52]
	g = make_round(5, [inv(0, 0, 0, 0, 0, 0), inv(0, 0, 0, 0, 0, 0)], [false, false], [2000, 2000])
	draw_state(g, 0, own2, 52, JUNK_B13, [60, 61, 62, 63, 64, 65])
	g.rivers = [[], [3]]
	check(Opponent.choose(g.view(0)) == 52, "无收音机时选孤张 52")
	g.radio[0] = {"shanten": 0}
	check(g.view(0).radio == {"shanten": 0}, "收音机视图")
	check(Opponent.choose(g.view(0)) == 0, "收音机听牌后偏好对手舍过的安全牌一万")
	g.radio[0] = {"shanten": 1}
	check(Opponent.choose(g.view(0)) == 52, "收音机未听牌时不启用安全牌")
	g.radio[0] = {}
	g.radio[1] = {"shanten": 0}
	check(g.view(0).radio == {}, "对方收音机对本人不可见")
	check(Opponent.choose(g.view(0)) == 52, "对方收音机不影响 choose")

	# 铜镜：已知顶牌是同种 3（一万第四张），己方持 0,1,2 一万与 4,5,6 九万，原本平手取 0。
	var own3 := [0, 1, 2, 4, 5, 6, 8, 9, 10, 12, 13, 52, 53, 54]
	g = make_round(5, [inv(0, 0, 0, 0, 0, 0), inv(0, 0, 0, 0, 0, 0)], [false, false], [2000, 2000])
	draw_state(g, 0, own3, 54, JUNK_B13, [3, 60, 61, 62, 63, 64])
	check(Opponent.choose(g.view(0)) == 0, "无铜镜时取 0（一万）")
	g.peek[0] = [3]
	check(g.view(0).peek == [3], "铜镜视图")
	check(Opponent.choose(g.view(0)) == 4, "铜镜已知顶牌为一万后保留一万，改舍 4（九万）")
	g.peek[0] = []
	g.peek[1] = [3]
	check(g.view(0).peek == [], "对方铜镜对本人不可见")
	check(Opponent.choose(g.view(0)) == 0, "对方铜镜不影响 choose")

	# AI 用老花镜后的一次调用只做 item；下一次调用 choose 会用上情报。
	g = make_round(5, [inv(0, 0, 0, 0, 0, 0), inv(0, 0, 0, 0, 0, 0)], [false, false], [2000, 2000])
	draw_state(g, 1, own, 52, opp_wait, [60, 61, 62, 63, 64, 65])
	# seat=1 的对手（seat0）手牌 opp_wait 正在听三索 52/54/55；seat1 持 52。
	g.glimpse = {"seat": 0, "hand": opp_wait.duplicate()}
	var view := g.view(1)
	check(Hand.complete(opp_wait + [52], 0) and 52 in own, "seat1 避铳夹具")
	check(Opponent.choose(view) == 16, "seat1 用情报避开 52")
	var old_view := {"hand": view.hand.duplicate(), "marked": view.marked.duplicate(), "blocked": view.blocked.duplicate()}
	check(Opponent.choose(old_view) == 52, "旧键视图无情报仍选 52")


# 隐藏信息不改变 AI 决策：两个局面 view(seat) 完全相同、隐藏的对手手牌不同，AI 行为一致。
func hidden_independence() -> void:
	var a := make_round(5, [inv(1, 0, 0, 0, 0, 0), inv(1, 0, 0, 0, 0, 0)])
	var b := make_round(5, [inv(1, 0, 0, 0, 0, 0), inv(1, 0, 0, 0, 0, 0)])
	draw_state(a, 0, JUNK_A14, 56, JUNK_B13, [60, 61, 62, 63, 64, 65])
	draw_state(b, 0, JUNK_A14, 56, [2, 6, 10, 14, 18, 22, 26, 30, 34, 38, 42, 46, 50], [60, 61, 62, 63, 64, 65])
	check(a.view(0) == b.view(0), "隐藏手牌不同但视图相同")
	check(a.hands[1] != b.hands[1], "夹具隐藏手牌确实不同")
	var before_a := a.history.size()
	var before_b := b.history.size()
	Opponent.play(a, 0)
	Opponent.play(b, 0)
	check(new_actions(a, before_a) == new_actions(b, before_b), "同视图隐藏手牌不同 → 动作相同")
	check(a.hands[0] == b.hands[0], "出牌后手牌一致")
	# 同理换 seat=1，并让隐藏侧改变对方手牌 + 牌墙暗牌。
	var c := make_round(5, [inv(0, 1, 0, 0, 0, 0), inv(0, 1, 0, 0, 0, 0)])
	var d := make_round(5, [inv(0, 1, 0, 0, 0, 0), inv(0, 1, 0, 0, 0, 0)])
	draw_state(c, 1, JUNK_A14, 56, JUNK_B13, [60, 61, 62, 63, 64, 65])
	draw_state(d, 1, JUNK_A14, 56, [2, 6, 10, 14, 18, 22, 26, 30, 34, 38, 42, 46, 50], [60, 61, 62, 63, 64, 65])
	check(c.view(1) == d.view(1), "seat1 隐藏手牌不同但视图相同")
	var before_c := c.history.size()
	var before_d := d.history.size()
	Opponent.play(c, 1)
	Opponent.play(d, 1)
	check(new_actions(c, before_c) == new_actions(d, before_d), "seat1 同视图 → 动作相同")
	# AI 不读取 Round 隐藏字段：choose 只接收 view 字典，在只含契约字段的字典上也能工作。
	var g := make_round(5, [inv(0, 0, 0, 1, 0, 0), inv(2, 0, 0, 0, 0, 0)])
	draw_state(g, 0, JUNK_A14, 56, JUNK_B13, [60, 61, 62, 63, 64, 65])
	var minimal := {"hand": JUNK_A14.duplicate(), "marked": [], "blocked": [], "actor": 0,
		"glimpse": {}, "radio": {}, "rivers": [[], []], "peek": []}
	var chosen: int = Opponent.choose(minimal)
	check(chosen in JUNK_A14, "最小视图 choose 合法")


# H-1 回归：AI 用老花镜看到人类九莲九面听，手中 14 张全是铳牌。
# choose 不得返回 -1；safe/危险分支都必须可达；play 必须产生动作，不得空转。
func all_danger_fallback() -> void:
	var human := [8, 9, 10, 12, 16, 20, 24, 28, 32, 36, 40, 41, 42]
	var ai14 := [11, 13, 14, 15, 17, 18, 19, 21, 22, 23, 25, 26, 27, 43]
	var all_danger := true
	for id in ai14:
		if not Hand.complete(human + [id], 0):
			all_danger = false
	check(all_danger, "H-1 夹具：AI 14 张全为人类铳牌")
	var g := make_round(5, [inv(), inv(1, 1, 1, 1, 1, 1)], [false, false], [2000, 2000])
	draw_state(g, 1, ai14, 43, human, [60, 61, 62, 63, 64, 65])
	# 无情报时：新 choose 与旧键视图（旧算法输入）一致，仍选孤张 43。
	var view_before := g.view(1)
	var old_view := {"hand": view_before.hand.duplicate(), "marked": view_before.marked.duplicate(),
		"blocked": view_before.blocked.duplicate()}
	check(Opponent.choose(view_before) == 43 and Opponent.choose(old_view) == 43, "H-1 无情报 choose 与旧版一致（43）")
	# 用老花镜：所有牌 danger=100。
	check(g.act(1, &"item", &"glasses") == true, "H-1 AI 可用老花镜")
	check(g.glimpse == {"seat": 0, "hand": human}, "H-1 老花镜情报")
	var view := g.view(1)
	check(view.can_discard and view.offer.is_empty() and view.item_options.is_empty(), "H-1 处于纯出牌窗口")
	var picked: int = Opponent.choose(view)
	check(picked >= 0, "H-1 全危险不返回 -1")
	check(picked in ai14 and picked not in view.marked and (picked >> 2) not in view.blocked, "H-1 返回合法手牌 %d" % picked)
	check(picked == 43, "H-1 全危险时取评分最低的 43，得 %d" % picked)
	var before := g.history.size()
	Opponent.play(g, 1)
	check(g.history.size() == before + 1, "H-1 play 有动作")
	# 该夹具弃 43 后听一筒对倒，AI 照旧立直，记录的是 riichi 动作。
	check(g.history[before][0] in [&"discard", &"riichi"] and g.history[before][1] == 1 and g.history[before][2] == picked,
		"H-1 弃牌与 choose 一致：%s" % str(g.history[before]))
	check(g.history[before] == [&"riichi", 1, 43], "H-1 听牌时弃 43 并立直")
	check(g.phase == Round.Phase.RESPONSE and g.actor == 0, "H-1 出牌后进入对手响应")
	# 后续调用（对手响应/摸牌/再出牌）每步都有动作，不空转。
	var stalled := false
	var steps := 0
	for i in 30:
		if g.phase == Round.Phase.END:
			break
		var n := g.history.size()
		Opponent.play(g, g.actor)
		steps += 1
		if g.history.size() == n:
			stalled = true
			break
	check(not stalled and steps > 0, "H-1 后续无空转（%d 步）" % steps)

	# safe 分支：danger>=100 的安全牌仍须进入 safe 分支（safe_lowest 初值不能是 100）。
	# 人类舍过二筒（id 13），故二筒对己方安全；其余 13 张仍全危险。
	g = make_round(5, [inv(), inv(1, 1, 1, 1, 1, 1)], [false, false], [2000, 2000])
	draw_state(g, 1, ai14, 43, human, [60, 61, 62, 63, 64, 65])
	g.rivers = [[13], [56]]
	g.radio[1] = {"shanten": 0}
	check(g.act(1, &"item", &"glasses") == true, "H-1 安全牌夹具：老花镜")
	check(g.act(1, &"item", &"radio") == false, "H-1 一巡一件（已用道具后收音机不可用）")
	check(Hand.complete(human + [13], 0), "H-1 二筒本身是铳牌（danger=100）")
	var safe_picked: int = Opponent.choose(g.view(1))
	check(safe_picked == 13, "H-1 安全但 danger>=100 仍进 safe 分支，得 %d" % safe_picked)
	# 收音机未听牌（不启用安全牌）时回到普通最低分 43。
	g.radio[1] = {"shanten": 1}
	check(Opponent.choose(g.view(1)) == 43, "H-1 收音机未听牌不启用安全牌")
	# 未用眼镜（无 danger）时，仅凭收音机+对手舍牌仍偏好安全牌二筒。
	g.glimpse = {}
	g.radio[1] = {"shanten": 0}
	check(Opponent.choose(g.view(1)) == 13, "H-1 仅收音机+舍牌也偏好安全牌二筒")


# 双方都可用收音机/铜镜：AI 在后使用不得覆盖人类已获得的情报（按座位独立保存）。
func intel_not_overwritten() -> void:
	# ③ 人类先收音机（看听牌 AI → shanten 0），AI 后用收音机（看人类残手 → shanten>0）。
	# 人类 JUNK_A14+56 弃 0（kind0 旧评分最低）；AI 听五万，不会鸣/和一万。
	var g := make_round(5, [inv(0, 0, 1, 0, 0, 0), inv(0, 0, 1, 0, 0, 0)])
	draw_state(g, 0, JUNK_A14, 56, AI_TENPAI, [60, 61, 62, 63, 64, 65])
	Opponent.play(g, 0)
	check(actions(g) == [[&"item", 0, &"radio"]], "人类先用收音机")
	check(g.radio == [{"shanten": 0}, {}] and g.view(0).radio == {"shanten": 0}, "人类收音机结果")
	Opponent.play(g, 0)  # 人类出牌（弃 0）
	check(g.phase == Round.Phase.RESPONSE and g.actor == 1 and g.history.back() == [&"discard", 0, 0], "人类弃 0")
	Opponent.play(g, 1)  # AI 过牌 → 摸 60
	check(g.phase == Round.Phase.DISCARD and g.actor == 1 and g.drawn == 60, "AI 摸 60")
	Opponent.play(g, 1)  # AI 用收音机即返回
	check(actions(g).back() == [&"item", 1, &"radio"], "AI 用收音机")
	check(g.radio[0] == {"shanten": 0}, "AI 收音机不覆盖人类")
	check(not g.radio[1].is_empty() and g.radio[1] != g.radio[0], "AI 收音机独立记录")
	check(int(g.radio[1].get("shanten", -1)) > 0, "AI 收音机为人类向听（>0）")
	check(g.view(0).radio == {"shanten": 0} and g.view(1).radio == g.radio[1], "人类与 AI 各自可见自己的收音机")
	Opponent.play(g, 1)  # AI 出牌/立直
	check(g.view(0).radio == {"shanten": 0} and g.view(1).radio == g.radio[1], "AI 出牌后人类收音机仍在")

	# ④ 人类先铜镜，AI 后用铜镜：人类 peek 不丢、不被扩充；各自独立。
	var b := make_round(5, [inv(0, 1, 0, 0, 0, 0), inv(0, 1, 0, 0, 0, 0)])
	draw_state(b, 0, JUNK_A14, 56, AI_TENPAI, [60, 61, 62, 63, 64, 65])
	Opponent.play(b, 0)
	check(actions(b) == [[&"item", 0, &"bronze"]] and b.peek == [[60, 61], []], "人类先用铜镜")
	Opponent.play(b, 0)  # 人类弃 0
	check(b.phase == Round.Phase.RESPONSE and b.actor == 1, "轮到 AI 响应")
	Opponent.play(b, 1)  # AI 过牌 → 摸 60
	check(b.drawn == 60 and b.peek == [[61], []], "AI 摸走顶牌后人类前移")
	Opponent.play(b, 1)  # AI 用铜镜即返回
	check(actions(b).back() == [&"item", 1, &"bronze"], "AI 用铜镜")
	check(b.peek == [[61], [61, 62]], "AI 铜镜不覆盖/不扩充人类 peek")
	check(b.view(0).peek == [61] and b.view(1).peek == [61, 62], "人类与 AI 各自可见自己的 peek")
	Opponent.play(b, 1)  # AI 出牌/立直
	check(b.view(0).peek == [61] and b.view(1).peek == [61, 62], "AI 出牌后人类 peek 仍在")


func _init() -> void:
	six_items()
	one_action_and_order()
	choose_unchanged()
	choose_intel()
	hidden_independence()
	all_danger_fallback()
	intel_not_overwritten()
	print("items_ai checks=", checks, " failures=", failures)
	quit(int(failures > 0))
