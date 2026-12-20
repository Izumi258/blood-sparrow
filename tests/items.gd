extends SceneTree

# 道具规则测试：获取/上限/随机、窗口边界、六件效果、护身符减伤、隐藏信息、
# 跨局继承与重试、opening_tenpai 与 first_riichi 时机。全部直接驱动 rules 层。

const Items = preload("res://rules/items.gd")
const Round = preload("res://rules/round.gd")
const Duel = preload("res://rules/match.gd")
const Score = preload("res://rules/score.gd")
const Hand = preload("res://rules/hand.gd")
const Guide = preload("res://rules/guide.gd")
const Opponent = preload("res://rules/opponent.gd")

# 起手 13 张听三筒（对子 16 + 单骑 17 等）：四刻子 + 三筒。
const TEN13 := [0, 1, 2, 4, 5, 6, 8, 9, 10, 12, 13, 14, 16]
# 白、中各一番，另有一副顺子，避免触发四暗刻。
const WIN14 := [97, 98, 99, 104, 105, 106, 46, 50, 54, 33, 34, 35, 16, 17]
# 14 张门前自摸和牌：断幺九 1 + 门前清自摸和 1 = 2 番（嵌张 3 筒和牌，无平和；无赤、无宝牌）。
# 排序后的 13 张 + 摸到的 3 筒（16）作为 drawn。
const SIMPLE13 := [12, 20, 25, 28, 32, 48, 49, 52, 56, 61, 64, 68, 72]
const SIMPLE14 := [12, 20, 25, 28, 32, 48, 49, 52, 56, 61, 64, 68, 72, 16]
# 互不重叠的杂牌：13 张、14 张，均不成和。
const JUNK_A13 := [0, 4, 8, 12, 16, 20, 24, 28, 32, 36, 40, 44, 48]
const JUNK_A14 := [0, 4, 8, 12, 16, 20, 24, 28, 32, 36, 40, 44, 48, 52]
const JUNK_B13 := [1, 5, 9, 13, 17, 21, 25, 29, 33, 37, 41, 45, 49]
# 指示牌选白（96）→ 宝牌发，与常见测试手牌无关，避免随机宝牌干扰伤害断言。
const INDICATOR := 96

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


func twin(counts: Array) -> Array:
	return [counts.duplicate(), counts.duplicate()]


func make_round(seed: int, inventories: Array, amulet := [false, false], grant := false) -> Round:
	return Round.new(seed, {"with_items": true, "grant_items": grant,
		"items": inventories, "amulet": amulet})


# 构造“轮到 seat 正常摸牌后的出牌阶段”，手牌含 drawn，牌墙用固定牌避免随机干扰。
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


func expect_grant(inventories: Array, seed: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed ^ 0x51ED270B
	var out := [inventories[0].duplicate(), inventories[1].duplicate()]
	for seat in 2:
		for n in Items.DEAL_COUNT:
			var total := 0
			for c in out[seat]:
				total += c
			if total >= Items.MAX_ITEMS:
				break
			var choices := []
			for k in Items.KEYS.size():
				if out[seat][k] < Items.MAX_COPIES:
					choices.append(k)
			if choices.is_empty():
				break
			out[seat][choices[rng.randi_range(0, choices.size() - 1)]] += 1
	return out


func item_uses(history: Array) -> Array:
	return history.filter(func(e): return e[0] == &"item")


func fixed_items() -> void:
	check(Items.KEYS == [&"glasses", &"bronze", &"radio", &"magnet", &"amulet", &"bandage"], "KEYS 顺序")
	check(Items.KEYS.size() == 6 and Items.MAX_ITEMS == 6 and Items.MAX_COPIES == 2
		and Items.DEAL_COUNT == 2 and Items.MAX_LIFE == 2000 and Items.HEAL == 200 and Items.GUARD == 300,
		"常量数值")
	var names := ["老花镜", "铜镜", "收音机", "磁铁", "护身符", "绷带"]
	var shorts := ["花镜", "铜镜", "收音", "磁铁", "护符", "绷带"]
	for k in Items.KEYS.size():
		var key: StringName = Items.KEYS[k]
		check(Items.index_of(key) == k, "index_of " + key)
		check(Items.display(key) == names[k], "display " + key)
		check(Items.short_name(key) == shorts[k], "short_name " + key)
		check(Items.hint(key) is String and not Items.hint(key).is_empty(), "hint " + key)
	check(Items.index_of(&"nope") == -1 and Items.index_of(&"copper_mirror") == -1, "index_of 未知")
	check(Items.display(&"nope") == "" or Items.display(&"nope") is String, "display 未知不崩")
	check(Items.short_name(&"nope") == "" or Items.short_name(&"nope") is String, "short_name 未知不崩")
	check(Items.hint(&"nope") == "" or Items.hint(&"nope") is String, "hint 未知不崩")


func defaults() -> void:
	var g := Round.new(5)
	check(not g.items_enabled and g.items == [[0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0]], "无道具默认")
	check(g.amulet == [false, false] and not g.item_used and g.opening_tenpai == [false, false], "默认标记")
	check(g.first_riichi == [-1, -1] and g.glimpse == {} and g.peek == [[], []], "默认情报")
	check(g.radio == [{}, {}], "默认收音机")
	var v := g.view(0)
	check(v.item_window == false and v.item_options == [] and v.item_used == false, "无道具视图窗口")
	check(v.items == [0, 0, 0, 0, 0, 0] and v.other_items == [0, 0, 0, 0, 0, 0], "无道具视图库存")
	check(v.amulet == [false, false] and v.glimpse == {} and v.peek == [] and v.radio == {}, "无道具视图情报")
	check(not v.has("opening_tenpai") and not v.has("first_riichi"), "内部字段不进视图")
	check(not g.act(0, &"item", &"bandage") and not g.act(1, &"item", &"glasses"), "无道具禁止使用")
	# 无 with_items 时 items/amulet 被忽略。
	var ignored := Round.new(5, {"items": twin(inv(1, 1, 1, 1, 1, 1)), "amulet": [true, true]})
	check(not ignored.items_enabled and ignored.items == [[0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0]], "忽略无道具库存")
	check(ignored.amulet == [false, false], "忽略无道具护身符")
	# 道具开关不影响牌墙与发牌。
	var base := Round.new(5)
	var off := Round.new(5, {"with_items": true, "grant_items": false})
	check(off.items_enabled and off.hands == base.hands and off.wall.live == base.wall.live
		and off.wall.dead == base.wall.dead and off.wall.dealer == base.wall.dealer, "道具不扰发牌")
	# 只有 with_items 的 opening（Duel 首局形态）也能构造。
	var bare := Round.new(5, {"with_items": true})
	check(bare.items_enabled and _total(bare.items[0]) == 2 and _total(bare.items[1]) == 2
		and bare.life == [2000, 2000] and bare.pool == 0, "仅 with_items 的 opening")
	check(bare.wall.dealer == base.wall.dealer, "opening 缺省沿用发牌庄家")


func _total(counts: Array) -> int:
	var total := 0
	for c in counts:
		total += c
	return total


func granting() -> void:
	for seed in [0, 1, 2, 3, 7, 42, 255, 2026, 99999]:
		var g := Round.new(seed, {"with_items": true})
		var base := Round.new(seed)
		check(g.items_enabled and g.amulet == [false, false], "开局道具开关 %d" % seed)
		check(g.items == expect_grant(twin(inv()), seed), "独立 RNG 发放 %d" % seed)
		for seat in 2:
			check(_total(g.items[seat]) == 2, "首局各 2 件 %d/%d" % [seed, seat])
			for c in g.items[seat]:
				check(c >= 0 and c <= Items.MAX_COPIES, "首局每种≤2 %d" % seed)
		check(g.hands == base.hands and g.wall.live == base.wall.live and g.wall.dead == base.wall.dead
			and g.wall.dealer == base.wall.dealer, "发放不消费牌墙 RNG %d" % seed)
		check(Round.new(seed, {"with_items": true}).items == g.items, "同 seed 发放复现 %d" % seed)
		check(Round.new(seed, {"with_items": true, "grant_items": false}).items
			== [[0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0]], "grant_items=false 不发放 %d" % seed)
	# 带入库存 + 补到上限：每种≤2、每方≤6。
	for seed in [11, 12, 13, 14, 15]:
		var carried := [inv(2, 2, 1, 0, 0, 0), inv(1, 1, 1, 1, 1, 1)]
		var g := Round.new(seed, {"with_items": true, "items": carried})
		check(g.items == expect_grant(carried, seed), "带入后发放 %d" % seed)
		check(_total(g.items[0]) == 6 and g.items[0][0] == 2 and g.items[0][1] == 2, "补到 6 件 %d" % seed)
		check(g.items[1] == carried[1], "已满 6 件不再补 %d" % seed)
		for seat in 2:
			check(_total(g.items[seat]) <= Items.MAX_ITEMS, "总数≤6 %d" % seed)
			for c in g.items[seat]:
				check(c <= Items.MAX_COPIES, "每种≤2 %d" % seed)
		# 容量 5 件只补 1 件。
		var five := [inv(2, 2, 1, 0, 0, 0), inv(0, 0, 0, 0, 0, 0)]
		var h := Round.new(seed, {"with_items": true, "items": five})
		check(h.items == expect_grant(five, seed) and _total(h.items[0]) == 6, "容量 5 补 1 %d" % seed)
	# 全满：六种各 2 件后不再补（容量路径）。
	var full := Round.new(3, {"with_items": true, "items": [inv(2, 2, 1, 1, 0, 0), inv(2, 2, 2, 2, 2, 2)]})
	check(full.items[0] == inv(2, 2, 1, 1, 0, 0), "满 6 不补")
	check(full.items[1] == inv(2, 2, 2, 2, 2, 2), "对方满 6 不补")
	# 带入库存原样采用（grant=false）。
	var adopted := make_round(5, [inv(2, 1, 0, 2, 1, 0), inv(0, 2, 2, 0, 2, 1)], [true, false])
	check(adopted.items == [inv(2, 1, 0, 2, 1, 0), inv(0, 2, 2, 0, 2, 1)], "带入库存原样")
	check(adopted.amulet == [true, false], "带入护身符原样")
	check(adopted.view(0).amulet == [true, false] and adopted.view(1).amulet == [true, false], "护身符公开")


func window() -> void:
	# 正常摸牌后、无和牌机会：窗口开启，按 KEYS 顺序给出合法道具。
	var g := make_round(5, [inv(1, 1, 1, 0, 1, 1), inv(1, 1, 1, 1, 1, 1)])
	g.life = [500, 2000]
	draw_state(g, 0, JUNK_A14, 52, JUNK_B13)
	var v0 := g.view(0)
	check(v0.item_window and v0.item_options == [&"glasses", &"bronze", &"radio", &"amulet", &"bandage"],
		"窗口与合法道具列表")
	check(v0.items == g.items[0] and v0.other_items == g.items[1], "双方库存公开")
	check(not v0.item_used, "未使用")
	var v1 := g.view(1)
	check(not v1.item_window and v1.item_options == [] and not v1.item_used, "非 actor 无窗口")
	check(not g.act(1, &"item", &"amulet") and g.items == [inv(1, 1, 1, 0, 1, 1), inv(1, 1, 1, 1, 1, 1)],
		"非 actor 使用失败")
	check(not g.act(0, &"item", &"magnet") and not g.act(0, &"item", &"nope")
		and not g.act(0, &"item", 0) and not g.act(2, &"item", &"bandage"), "未持有/未知/类型/座位非法")
	# 字符串 key 容错转换成 StringName（B 侧按钮名可能传字符串）。
	var str_key := make_round(5, [inv(1, 0, 0, 0, 0, 0), inv(0, 0, 0, 0, 0, 0)])
	draw_state(str_key, 0, JUNK_A14, 52, JUNK_B13)
	check(str_key.act(0, &"item", "glasses") and not str_key.glimpse.is_empty(), "字符串 key 容错")
	# 使用一件后：库存扣 1、item_used、本巡不能再使用；棋盘/actor/drawn 不变。
	check(g.act(0, &"item", &"bandage"), "使用绷带")
	check(g.life == [700, 2000] and g.items[0] == inv(1, 1, 1, 0, 1, 0), "绷带回血与扣库存")
	check(g.item_used and g.phase == Round.Phase.DISCARD and g.actor == 0 and g.drawn == 52, "使用不改棋盘")
	check(g.history.back() == [&"item", 0, &"bandage"], "history 记录道具")
	check(g.view(0).item_used and not g.view(0).item_window and g.view(0).item_options == [], "使用后关闭窗口")
	check(not g.view(1).item_used and g.view(1).other_items == g.items[0], "对手视图反映库存")
	check(not g.act(0, &"item", &"amulet") and g.items[0][4] == 1, "一巡一件")
	# 出牌后换手，新一巡重置 item_used；仍可再使用。
	check(g.act(0, &"discard", 52), "使用后仍可出牌")
	check(g.phase == Round.Phase.RESPONSE and g.actor == 1, "出牌进入响应")
	check(not g.act(1, &"item", &"bandage") and not g.view(1).item_window, "响应阶段无窗口")
	check(g.act(1, &"pass"), "对家过牌")
	check(g.phase == Round.Phase.DISCARD and g.actor == 1 and g.drawn == 54, "对家摸到下一张")
	check(g.act(1, &"discard", 54) and g.act(0, &"pass"), "对家舍牌后自己过牌")
	check(g.phase == Round.Phase.DISCARD and g.actor == 0 and g.drawn == 55, "自己摸到新一巡")
	check(not g.item_used and g.view(0).item_window, "新一巡重置")
	check(g.view(0).item_options == [&"glasses", &"bronze", &"radio", &"amulet"], "新一巡可用列表")
	# 无道具时 item_window 仍可为 true。
	var empty := make_round(5, twin(inv()))
	draw_state(empty, 0, JUNK_A14, 52, JUNK_B13)
	check(empty.view(0).item_window and empty.view(0).item_options == [], "无道具窗口仍开")
	check(not empty.act(0, &"item", &"bandage"), "无道具不可用")
	# 有和牌机会：和牌优先，窗口关闭。
	var win := make_round(5, [inv(1, 1, 1, 0, 1, 1), inv(0, 0, 0, 0, 0, 0)])
	win.life = [500, 2000]
	win.wall.dealer = 0
	win.wall.dead[4] = INDICATOR
	draw_state(win, 0, WIN14, 17, JUNK_B13)
	check(win.view(0).offer.get("action") == &"tsumo", "和牌机会存在")
	check(not win.view(0).item_window and win.view(0).item_options == [], "和牌优先关闭道具")
	check(not win.act(0, &"item", &"bandage") and not win.act(0, &"item", &"glasses"), "和牌机会不可用道具")
	check(win.life == [500, 2000] and win.items[0] == inv(1, 1, 1, 0, 1, 1), "失败不扣库存")
	# 立直后不可主动使用。
	var riichi := make_round(5, [inv(1, 1, 1, 0, 1, 1), inv(1, 1, 1, 1, 1, 1)])
	draw_state(riichi, 0, JUNK_A14, 52, JUNK_B13)
	riichi.riichi = [true, false]
	check(not riichi.view(0).item_window and riichi.view(0).item_options == [], "立直后无窗口")
	check(not riichi.act(0, &"item", &"bandage"), "立直后不可用道具")
	# 杠补摸：rinshan=true 关闭窗口。
	var rinshan := make_round(5, [inv(1, 1, 1, 0, 1, 1), inv(1, 1, 1, 1, 1, 1)])
	draw_state(rinshan, 0, JUNK_A14, 52, JUNK_B13)
	rinshan.rinshan = true
	check(not rinshan.view(0).item_window and rinshan.view(0).item_options == [], "杠补摸无窗口")
	check(not rinshan.act(0, &"item", &"bandage"), "杠补摸不可用道具")
	# 未摸牌（drawn<0）与响应/选牌阶段无窗口。
	var no_draw := make_round(5, [inv(1, 1, 1, 0, 1, 1), inv(1, 1, 1, 1, 1, 1)])
	draw_state(no_draw, 0, JUNK_A13, -1, JUNK_B13)
	check(not no_draw.view(0).item_window and no_draw.view(0).item_options == [], "drawn<0 无窗口")
	check(not no_draw.act(0, &"item", &"bandage"), "drawn<0 不可用道具")
	var selecting := make_round(5, [inv(1, 1, 1, 0, 1, 1), inv(1, 1, 1, 1, 1, 1)])
	check(not selecting.view(0).item_window and selecting.view(0).item_options == [], "选牌阶段无窗口")
	check(not selecting.act(0, &"item", &"bandage"), "选牌阶段不可用道具")
	var respond := make_round(5, [inv(1, 1, 1, 0, 1, 1), inv(1, 1, 1, 1, 1, 1)])
	draw_state(respond, 0, JUNK_A13, -1, JUNK_B13)
	respond.phase = Round.Phase.RESPONSE
	respond.actor = 0
	respond.last_discard = 52
	check(not respond.view(0).item_window and respond.view(0).item_options == [], "响应阶段无窗口")
	check(not respond.act(0, &"item", &"bandage"), "响应阶段不可用道具")


func usages() -> void:
	# 老花镜：公开显示对手手牌，出牌后清空，手牌本身不变。
	var g := make_round(5, [inv(1, 0, 0, 0, 0, 0), inv(0, 0, 0, 0, 0, 0)])
	draw_state(g, 0, JUNK_A14, 52, JUNK_B13)
	var other_before: Array = g.hands[1].duplicate()
	check(g.view(0).item_options == [&"glasses"], "老花镜可用")
	check(g.act(0, &"item", &"glasses"), "使用老花镜")
	check(g.glimpse == {"seat": 1, "hand": JUNK_B13}, "老花镜情报")
	check(g.view(0).glimpse == g.glimpse and g.view(1).glimpse == g.glimpse, "老花镜双方可见")
	check(g.hands[1] == other_before and g.items[0] == inv(0, 0, 0, 0, 0, 0), "老花镜不对手牌/扣库存")
	check(g.view(0).glimpse.hand == other_before, "老花镜内容一致")
	check(g.act(0, &"discard", 52), "老花镜后出牌")
	check(g.glimpse == {} and g.view(0).glimpse == {} and g.view(1).glimpse == {}, "出牌后清空老花镜")
	# 对手手牌为空时老花镜非法。
	var empty_other := make_round(5, [inv(1, 0, 0, 0, 0, 0), inv(0, 0, 0, 0, 0, 0)])
	draw_state(empty_other, 0, JUNK_A14, 52, [])
	check(empty_other.view(0).item_window and empty_other.view(0).item_options == [], "对手无手牌老花镜非法")
	check(not empty_other.act(0, &"item", &"glasses"), "老花镜非法时 act 拒绝")

	# 铜镜：查看牌墙顶两张，不改牌墙；正常摸牌后前移已知顶牌。
	var b := make_round(5, [inv(0, 1, 0, 0, 0, 0), inv(0, 0, 0, 0, 0, 0)])
	draw_state(b, 0, JUNK_A14, 52, JUNK_B13, [60, 61, 62, 63, 64, 65])
	check(b.view(0).item_options == [&"bronze"], "铜镜可用")
	check(b.act(0, &"item", &"bronze"), "使用铜镜")
	check(b.peek == [[60, 61], []], "铜镜记录顶牌")
	check(b.wall.live == [60, 61, 62, 63, 64, 65], "铜镜不改牌墙")
	check(b.view(0).peek == [60, 61] and b.view(1).peek == [], "铜镜仅使用者可见")
	check(b.act(0, &"discard", 52) and b.act(1, &"pass"), "铜镜后过牌摸牌")
	check(b.drawn == 60 and b.view(0).peek == [61] and b.view(1).peek == [], "摸到已知顶牌后前移")
	check(b.wall.live == [61, 62, 63, 64, 65], "牌墙前进")
	# 已知顶牌只剩一张且被摸走：清空并复位 owner。
	var one := make_round(5, [inv(0, 1, 0, 0, 0, 0), inv(0, 0, 0, 0, 0, 0)])
	draw_state(one, 0, JUNK_A14, 52, JUNK_B13, [55])
	check(one.act(0, &"item", &"bronze") and one.peek == [[55], []], "单张顶牌")
	check(one.act(0, &"discard", 52) and one.act(1, &"pass"), "单张顶牌后摸牌")
	check(one.drawn == 55 and one.peek == [[], []] and one.view(0).peek == [], "顶牌摸空复位")
	# 杠补摸：补摸牌若在已知顶牌中移除；牌墙尾移入王牌的牌也移除。
	# 手牌 0,1,2,3 为一万四张，可暗杠；牌墙 [70,71] 时尾牌 71 在已知顶牌中。
	var kan := make_round(5, [inv(0, 1, 0, 0, 0, 0), inv(0, 0, 0, 0, 0, 0)])
	kan.wall.dead[0] = 90
	kan.wall.dead[4] = INDICATOR
	draw_state(kan, 0, [0, 1, 2, 3, 4, 5, 6, 8, 9, 10, 12, 13, 16, 17], 17, JUNK_B13, [70, 71])
	check(kan.act(0, &"item", &"bronze"), "暗杠前观看顶牌")
	check(kan.peek == [[70, 71], []], "暗杠前顶牌")
	var options: Array = kan.view(0).options
	check(not options.is_empty() and options[0].action == &"ankan", "暗杠可选")
	check(kan.act(0, &"ankan", 0), "暗杠成功")
	check(kan.rinshan and kan.drawn == 90 and kan.wall.kans == 1, "杠补摸状态")
	check(kan.peek == [[70], []], "杠补摸移除王牌来源顶牌")
	check(not kan.view(0).item_window and kan.view(0).item_options == [], "杠补摸后无道具窗口")
	check(not kan.act(0, &"item", &"glasses"), "杠补摸后不可用道具")
	# 铜镜非法：牌墙为空；或已无铜镜。
	var no_wall := make_round(5, [inv(0, 1, 0, 0, 0, 0), inv(0, 0, 0, 0, 0, 0)])
	draw_state(no_wall, 0, JUNK_A14, 52, JUNK_B13, [55])
	no_wall.wall.live = []
	no_wall.wall.unused.append(55)
	check(not no_wall.view(0).item_window or &"bronze" not in no_wall.view(0).item_options, "牌墙空铜镜非法")
	check(not no_wall.act(0, &"item", &"bronze"), "牌墙空铜镜 act 拒绝")

	# 收音机：对手当时向听数，仅本人可见，持续到小局结束（或再次使用覆盖）。
	var r := make_round(5, [inv(0, 0, 1, 0, 0, 0), inv(0, 0, 0, 0, 0, 0)])
	draw_state(r, 0, JUNK_A14, 52, TEN13)
	check(Guide.shape(TEN13, []).x == 0 and Hand.tenpai(TEN13), "夹具对手听牌")
	check(r.act(0, &"item", &"radio"), "使用收音机")
	check(r.radio == [{"shanten": 0}, {}], "收音机结果")
	check(r.view(0).radio == {"shanten": 0} and r.view(1).radio == {}, "收音机仅本人可见")
	check(r.act(0, &"discard", 52), "收音机后出牌")
	check(r.radio == [{"shanten": 0}, {}] and r.view(0).radio == {"shanten": 0}, "收音机出牌后仍在")
	check(r.act(1, &"pass"), "收音机后过牌")
	check(r.radio == [{"shanten": 0}, {}], "收音机换手后仍在")
	check(r.act(0, &"item", &"radio") == false, "已用完")
	# 非听牌对手：向听数等于 Guide.shape 的 x；再次使用覆盖结果。
	var r2 := make_round(5, [inv(0, 0, 2, 0, 0, 0), inv(0, 0, 0, 0, 0, 0)])
	draw_state(r2, 0, JUNK_A14, 52, JUNK_B13)
	var expected: int = maxi(0, Guide.shape(JUNK_B13, []).x)
	check(expected > 0, "夹具对手未听牌")
	check(r2.act(0, &"item", &"radio") and r2.radio == [{"shanten": expected}, {}], "收音机向听数")
	check(r2.act(0, &"discard", 52) and r2.act(1, &"pass") and r2.act(1, &"discard", 54)
		and r2.act(0, &"pass"), "换巡")
	check(r2.phase == Round.Phase.DISCARD and r2.actor == 0 and r2.drawn == 55, "回到自己摸牌")
	check(not r2.item_used and r2.view(0).item_options == [&"radio"], "新一巡可再用收音机")
	check(r2.act(0, &"item", &"radio"), "再次使用收音机")
	check(r2.radio == [{"shanten": expected}, {}] and r2.items[0][2] == 0, "再次使用覆盖")
	check(r2.view(0).radio == {"shanten": expected} and r2.view(1).radio == {}, "覆盖后可见性")

	# 磁铁：加权随机、库存守恒、上限与非法。
	var m := make_round(5, [inv(0, 0, 0, 1, 0, 0), inv(2, 0, 0, 0, 0, 1)], [false, false])
	draw_state(m, 0, JUNK_A14, 52, JUNK_B13)
	check(m.view(0).item_options == [&"magnet"], "磁铁可用")
	check(m.act(0, &"item", &"magnet"), "使用磁铁")
	var own_total := _total(m.items[0])
	var opp_total := _total(m.items[1])
	check(own_total == 1 and opp_total == 2, "磁铁转移总数守恒")
	check(m.items[0][3] == 0 and m.items[1][3] == 0, "磁铁本体消耗")
	var stolen := -1
	for k in Items.KEYS.size():
		if m.items[0][k] == 1 and (k == 0 or k == 5):
			stolen = k
	check(stolen == 0 or stolen == 5, "磁铁只夺合法 key")
	check(m.items[0][stolen] == 1 and m.items[1][stolen] == (1 if stolen == 0 else 0), "磁铁库存差")
	check(m.phase == Round.Phase.DISCARD and m.actor == 0 and m.drawn == 52, "磁铁不改棋盘")
	# 200 个种子的加权分布：对手眼镜×2、绷带×1 → 眼镜应约为绷带两倍。
	var counts := {0: 0, 5: 0}
	var deterministic := true
	for seed in 200:
		var a := make_round(seed, [inv(0, 0, 0, 1, 0, 0), inv(2, 0, 0, 0, 0, 1)])
		draw_state(a, 0, JUNK_A14, 52, JUNK_B13)
		check(a.act(0, &"item", &"magnet"), "磁铁种子 %d" % seed)
		var prize := -1
		for k in Items.KEYS.size():
			var delta: int = a.items[0][k] - (1 if k == 3 else 0)
			if delta == 1:
				prize = k
		check(prize == 0 or prize == 5, "磁铁种子夺合法 %d" % seed)
		check(a.items[0][prize] == 1 and a.items[1][prize] == (1 if prize == 0 else 0), "磁铁种子守恒 %d" % seed)
		check(_total(a.items[0]) == 1 and _total(a.items[1]) == 2, "磁铁种子总数 %d" % seed)
		if prize >= 0:
			counts[prize] += 1
		# 同 seed 重来结果一致。
		var b2 := make_round(seed, [inv(0, 0, 0, 1, 0, 0), inv(2, 0, 0, 0, 0, 1)])
		draw_state(b2, 0, JUNK_A14, 52, JUNK_B13)
		b2.act(0, &"item", &"magnet")
		if a.items != b2.items:
			deterministic = false
	check(deterministic, "磁铁同 seed 复现")
	check(counts[0] >= 100 and counts[0] <= 170 and counts[5] >= 40 and counts[5] <= 100,
		"磁铁加权分布 %s" % str(counts))
	# 只夺对方有且己方未满 2 的 key：己方眼镜已 2，对方眼镜×2、收音机×2 → 只能夺收音机。
	for seed in 10:
		var c := make_round(seed, [inv(2, 0, 0, 1, 0, 0), inv(2, 0, 2, 0, 0, 0)])
		draw_state(c, 0, JUNK_A14, 52, JUNK_B13)
		check(c.act(0, &"item", &"magnet"), "磁铁跳过己方满 2 种 %d" % seed)
		check(c.items[0] == inv(2, 0, 1, 0, 0, 0) and c.items[1] == inv(2, 0, 1, 0, 0, 0),
			"只夺收音机 %d" % seed)
	# 磁铁非法：己方总数已 6。
	var capped := make_round(5, [inv(2, 2, 0, 1, 1, 0), inv(1, 1, 0, 0, 0, 0)])
	draw_state(capped, 0, JUNK_A14, 52, JUNK_B13)
	check(&"magnet" not in capped.view(0).item_options, "总数 6 磁铁非法")
	check(not capped.act(0, &"item", &"magnet") and capped.items[0] == inv(2, 2, 0, 1, 1, 0), "磁铁非法 act 拒绝")
	# 磁铁非法：对手没有己方未满 2 的 key。
	var no_target := make_round(5, [inv(2, 2, 0, 1, 0, 0), inv(1, 1, 0, 0, 0, 0)])
	draw_state(no_target, 0, JUNK_A14, 52, JUNK_B13)
	check(&"magnet" not in no_target.view(0).item_options, "无合法目标磁铁非法")
	check(not no_target.act(0, &"item", &"magnet"), "无目标磁铁 act 拒绝")
	# 磁铁非法：对手道具为空。
	var opp_empty := make_round(5, [inv(0, 0, 0, 1, 0, 0), inv(0, 0, 0, 0, 0, 0)])
	draw_state(opp_empty, 0, JUNK_A14, 52, JUNK_B13)
	check(&"magnet" not in opp_empty.view(0).item_options and not opp_empty.act(0, &"item", &"magnet"),
		"对手空磁铁非法")
	# 己方总数 5 且对手有合法目标 → 可用并补到 6。
	for seed in 10:
		var five := make_round(seed, [inv(2, 2, 0, 1, 0, 0), inv(0, 0, 2, 0, 0, 0)])
		draw_state(five, 0, JUNK_A14, 52, JUNK_B13)
		check(five.act(0, &"item", &"magnet"), "5 件磁铁可用 %d" % seed)
		check(five.items[0] == inv(2, 2, 1, 0, 0, 0) and five.items[1] == inv(0, 0, 1, 0, 0, 0),
			"磁铁以 1 换 1 保持 5 件 %d" % seed)

	# 护身符：激活标记公开、不可叠加。
	var a := make_round(5, [inv(0, 0, 0, 0, 1, 0), inv(0, 0, 0, 0, 1, 0)])
	draw_state(a, 0, JUNK_A14, 52, JUNK_B13)
	check(a.view(0).item_options == [&"amulet"], "护身符可用")
	check(a.act(0, &"item", &"amulet"), "使用护身符")
	check(a.amulet == [true, false] and a.items[0][4] == 0 and a.items[1][4] == 1, "护身符激活")
	check(a.view(0).amulet == [true, false] and a.view(1).amulet == [true, false], "护身符公开")
	check(a.items[0] == inv(0, 0, 0, 0, 0, 0), "护身符扣库存")
	var stacked := make_round(5, [inv(0, 0, 0, 0, 1, 0), inv(0, 0, 0, 0, 0, 0)], [true, false])
	draw_state(stacked, 0, JUNK_A14, 52, JUNK_B13)
	check(&"amulet" not in stacked.view(0).item_options, "已激活护身符不可叠加")
	check(not stacked.act(0, &"item", &"amulet") and stacked.items[0][4] == 1, "叠加 act 拒绝")

	# 绷带：回 200cc、不超过 2000cc、满血非法。
	var h := make_round(5, [inv(0, 0, 0, 0, 0, 1), inv(0, 0, 0, 0, 0, 1)])
	h.life = [500, 2000]
	draw_state(h, 0, JUNK_A14, 52, JUNK_B13)
	check(h.view(0).item_options == [&"bandage"], "绷带可用")
	check(h.act(0, &"item", &"bandage") and h.life == [700, 2000] and h.view(1).life == [700, 2000], "绷带回 200cc 公开")
	check(h.items[0][5] == 0, "绷带扣库存")
	check(h.act(0, &"discard", 52) and h.act(1, &"pass"), "绷带后继续")
	# 1800 → 2000 封顶；再次摸牌后满血不可用。
	var h2 := make_round(5, [inv(0, 0, 0, 0, 0, 2), inv(0, 0, 0, 0, 0, 0)])
	h2.life = [1800, 2000]
	draw_state(h2, 0, JUNK_A14, 52, JUNK_B13)
	check(h2.act(0, &"item", &"bandage") and h2.life == [2000, 2000], "绷带封顶 2000")
	check(h2.act(0, &"discard", 52) and h2.act(1, &"pass"), "封顶后继续")
	check(h2.act(1, &"discard", 54) and h2.act(0, &"pass"), "满血后换巡")
	check(h2.phase == Round.Phase.DISCARD and h2.actor == 0 and h2.drawn == 55, "回到自己摸牌")
	check(h2.view(0).item_window and h2.view(0).item_options == [], "满血绷带不在可选")
	check(not h2.act(0, &"item", &"bandage") and h2.items[0][5] == 1, "满血绷带 act 拒绝")
	var full_life := make_round(5, [inv(0, 0, 0, 0, 0, 1), inv(0, 0, 0, 0, 0, 0)])
	draw_state(full_life, 0, JUNK_A14, 52, JUNK_B13)
	check(&"bandage" not in full_life.view(0).item_options and not full_life.act(0, &"item", &"bandage"),
		"满血绷带非法")


func guard_and_settle() -> void:
	# Score.settle 直接测试：guard 抵消、原始/有效伤害、封顶与回收。
	var won := {"winner": 0, "damage": 500}
	var s := Score.settle([2000, 2000], 0, 0, won, [], 300)
	check(s.raw_damage == 500 and s.damage == 200 and s.guard == 300 and s.after == [2000, 1800],
		"settle guard 500→200")
	check(not s.has("guard_used"), "settle 不写 guard_used（Round 负责）")
	var s0 := Score.settle([500, 2000], 0, 0, {"winner": 1, "damage": 200}, [], 0)
	check(s0.raw_damage == 200 and s0.damage == 200 and s0.after == [300, 2000], "settle 无 guard")
	var s1 := Score.settle([100, 2000], 0, 0, {"winner": 1, "damage": 200}, [], 300)
	check(s1.after == [100, 2000] and s1.outcome == &"continue" and s1.damage == 0, "settle 抵消致命伤害")
	var s2 := Score.settle([100, 2000], 0, 0, {"winner": 1, "damage": 200}, [], 0)
	check(s2.after == [0, 2000] and s2.outcome == &"loss" and s2.raw_damage == 200 and s2.damage == 200, "settle 无 guard 致死")
	var s3 := Score.settle([2000, 2000], 3, 1, {"winner": 0, "damage": 400}, [], 300)
	check(s3.raw_damage == 400 and s3.damage == 100 and s3.after == [2000, 1900]
		and s3.paid == 300 and s3.recovered == 0, "settle 押注与 guard 同用")
	var sd := Score.settle([400, 500], 2, 0, {}, [true, true], 300)
	check(sd.raw_damage == 0 and sd.damage == 0 and sd.guard == 0 and sd.after == [400, 500] and sd.pool == 2,
		"settle 流局不计 guard")

	# 庄家自摸（白、中、三暗刻、门前清自摸和 = 5 番满贯 → 原始 400cc），对方护身符：有效 100cc。
	var g := make_round(5, [inv(0, 0, 0, 0, 0, 0), inv(0, 0, 0, 0, 0, 0)], [false, true])
	g.wall.dealer = 0
	g.wall.dead[4] = INDICATOR
	g.life = [2000, 2000]
	g.pool = 0
	draw_state(g, 0, WIN14, 17, JUNK_B13)
	var offer: Dictionary = g.view(0).offer
	check(offer.get("action") == &"tsumo" and offer.get("raw_damage") == 400 and offer.get("damage") == 100
		and offer.get("guard") == 300 and offer.get("tile") == 17, "offer 预计伤害含护身符抵消")
	check(g.view(1).offer == {}, "offer 不泄露给对手")
	check(g.act(0, &"tsumo"), "和牌成功")
	check(g.phase == Round.Phase.END and not g.result.is_empty() and g.result.winner == 0, "和牌结束本局")
	check(g.result.damage == 400 and g.result.action == &"tsumo" and g.result.tile == 17, "result.damage 保持原始")
	check(g.settlement.raw_damage == 400 and g.settlement.damage == 100 and g.settlement.guard == 300
		and g.settlement.guard_used == true, "settlement 有效伤害与 guard_used")
	check(g.life == [2000, 1900] and g.amulet == [false, false], "护身符抵消并消失")
	check(g.view(0).settlement.damage == 100 and g.view(0).settlement.guard_used == true, "视图结算有效伤害")
	check(g.view(0).result.damage == 400 and g.view(0).result.winner == 0, "视图 result 原始伤害")
	check(g.history.back() == [&"tsumo", 0, 17], "和牌 history")

	# 闲家自摸（断幺九 1 + 门前清自摸和 1 = 2 番 → 原始 100cc），庄家护身符：有效 0，仍算和牌结束本局，生命不变。
	var z := make_round(5, [inv(0, 0, 0, 0, 0, 0), inv(0, 0, 0, 0, 0, 0)], [true, false])
	z.wall.dealer = 0
	z.wall.dead[4] = INDICATOR
	z.life = [2000, 2000]
	draw_state(z, 1, SIMPLE14, 16, JUNK_A13)
	var offer_z: Dictionary = z.view(1).offer
	check(offer_z.get("action") == &"tsumo" and offer_z.get("raw_damage") == 100 and offer_z.get("damage") == 0
		and offer_z.get("guard") == 300 and offer_z.get("tile") == 16, "有效伤害 0 仍可和牌")
	check(z.act(1, &"tsumo"), "有效伤害 0 仍可和牌")
	check(z.phase == Round.Phase.END and z.result.winner == 1 and z.result.damage == 100, "有效 0 仍和牌结束")
	check(z.settlement.raw_damage == 100 and z.settlement.damage == 0 and z.settlement.guard_used == true
		and z.settlement.guard == 300, "有效 0 的 settlement")
	check(z.life == [2000, 2000] and z.amulet == [false, false] and z.settlement.outcome == &"continue", "有效 0 不扣血且护身符消失")
	check(Hand.complete(z.hands[1]) and z.tenpai.is_empty(), "和牌后旧 tenpai 不被覆盖")

	# 无护身符：闲家自摸满贯（原始 400）→ 有效 400。
	var plain := make_round(5, [inv(0, 0, 0, 0, 0, 0), inv(0, 0, 0, 0, 0, 0)])
	plain.wall.dealer = 0
	plain.wall.dead[4] = INDICATOR
	plain.life = [2000, 2000]
	draw_state(plain, 1, WIN14, 17, JUNK_A13)
	check(plain.view(1).offer.get("damage") == 400 and plain.view(1).offer.get("guard") == 0, "无护身符预计伤害")
	check(plain.act(1, &"tsumo"), "无护身符和牌")
	check(plain.result.damage == 400 and plain.settlement.raw_damage == 400 and plain.settlement.damage == 400
		and plain.settlement.guard == 0 and plain.settlement.guard_used == false, "无护身符结算")
	check(plain.life == [1600, 2000] and plain.amulet == [false, false], "无护身符扣血")

	# 荣和 + 护身符（固定牌局：闲家荣和 2 番 → 原始 2；庄家荣和 → 原始 3）。
	check(ron_guard(300, 0, [2000, 2000], [1500, 2000], &"continue"), "荣和 guard 800→500")
	check(ron_guard(300, 0, [800, 2000], [300, 2000], &"continue"), "荣和抵消部分伤害存活")
	check(ron_guard(0, 0, [2000, 2000], [1200, 2000], &"continue"), "荣和无护身符扣 800")
	check(ron_guard(300, 1, [2000, 2000], [1100, 2000], &"continue"), "庄家荣和 guard 1200→900")
	check(ron_guard(300, 1, [1000, 2000], [100, 2000], &"continue"), "庄家荣和护身符后剩 100")
	check(ron_guard(0, 1, [2000, 2000], [800, 2000], &"continue"), "庄家荣和无护身符扣 1200")
	check(ron_guard(0, 0, [800, 2000], [0, 2000], &"loss"), "无护身符致命")
	check(ron_guard(300, 1, [800, 2000], [0, 2000], &"loss"), "庄家荣和 guard 后仍致死")

	# 流局不消耗护身符；有护身符时押注回收仍按旧逻辑。
	var draw := make_round(5, [inv(), inv()], [true, true])
	draw.life = [2000, 2000]
	draw.actor = 0
	draw.phase = Round.Phase.RESPONSE
	draw.last_discard = 10
	draw.hands = [JUNK_A13.duplicate(), JUNK_B13.duplicate()]
	draw.wall.live.clear()
	check(not Hand.tenpai(draw.hands[0]) and not Hand.tenpai(draw.hands[1]), "流局夹具双方未听")
	check(draw.act(0, &"pass"), "流局过牌")
	check(draw.phase == Round.Phase.END and draw.result.is_empty(), "流局结束")
	check(draw.settlement.raw_damage == 0 and draw.settlement.damage == 0 and draw.settlement.guard == 0
		and draw.settlement.guard_used == false, "流局不计伤害")
	check(draw.amulet == [true, true], "流局不消耗护身符")
	# 双方同为未听：各罚 100cc。
	check(draw.life == [1900, 1900] and draw.settlement.outcome == &"continue", "双方未听各罚 100cc")

	var draw_tenpai := make_round(5, [inv(), inv()], [true, false])
	draw_tenpai.life = [1000, 2000]
	draw_tenpai.pool = 2
	draw_tenpai.wall.dealer = 0
	draw_tenpai.actor = 0
	draw_tenpai.phase = Round.Phase.RESPONSE
	draw_tenpai.last_discard = 10
	draw_tenpai.hands = [TEN13.duplicate(), JUNK_B13.duplicate()]
	draw_tenpai.wall.live.clear()
	check(draw_tenpai.act(0, &"pass"), "听牌流局")
	check(draw_tenpai.settlement.outcome == &"continue" and draw_tenpai.amulet == [true, false], "听牌流局连庄")
	check(draw_tenpai.life == [1000, 1800], "闲家未听罚 200cc（庄家听牌）")

	# 护身符 + 押注回收：庄家 1000cc、押注 2 根（200cc），和牌后回收 200；有效伤害 100cc。
	var rec := make_round(5, [inv(), inv()], [false, true])
	rec.wall.dealer = 0
	rec.wall.dead[4] = INDICATOR
	rec.life = [1000, 2000]
	rec.pool = 2
	draw_state(rec, 0, WIN14, 17, JUNK_B13)
	check(rec.act(0, &"tsumo"), "押注回收和牌")
	check(rec.settlement.raw_damage == 400 and rec.settlement.damage == 100 and rec.settlement.paid == 200
		and rec.settlement.recovered == 200 and rec.life == [1200, 1900] and rec.pool == 0, "押注回收与 guard")


# 固定牌局荣和：seat 1 用双碰（三索补刻，九筒作雀头）荣和 seat 0 打出的 52。
# 4 番 50 符满贯：闲家 8000 点、庄家 12000 点，即 800/1200cc。
# guard 传 0 或 300；dealer 传 0/1；expected 为期望 after。返回是否全部断言通过。
func ron_guard(guard: int, dealer: int, before: Array, expected_after: Array, expected_outcome: StringName) -> bool:
	var g := make_round(5, [inv(), inv()], [guard > 0, false])
	g.wall.dealer = dealer
	g.wall.dead[4] = INDICATOR
	g.life = before.duplicate()
	g.pool = 0
	draw_state(g, 0, [0, 1, 2, 3, 4, 5, 6, 12, 13, 14, 16, 17, 18, 52], 52,
		[8, 9, 10, 32, 33, 34, 36, 37, 38, 40, 41, 53, 54])
	var ok := g.act(0, &"discard", 52)
	check(ok and g.phase == Round.Phase.RESPONSE and g.actor == 1 and g.last_discard == 52, "荣和夹具出牌")
	var raw := 800 if dealer == 0 else 1200
	var effective := maxi(0, raw - guard)
	var offer: Dictionary = g.view(1).offer
	var tagged: bool = offer.get("action") == &"ron" and offer.get("raw_damage") == raw \
		and offer.get("damage") == effective and offer.get("guard") == guard
	check(tagged, "荣和 offer 伤害 raw=%d guard=%d" % [raw, guard])
	check(g.act(1, &"ron"), "荣和成功")
	check(g.result.winner == 1 and g.result.damage == raw and g.result.action == &"ron", "荣和 result 原始伤害")
	check(g.settlement.raw_damage == raw and g.settlement.damage == effective
		and g.settlement.guard == guard and g.settlement.guard_used == (guard > 0), "荣和 settlement")
	check(g.life == expected_after and g.settlement.outcome == expected_outcome, "荣和生命/结果 guard=%d dealer=%d" % [guard, dealer])
	check(g.life == g.settlement.after, "life 与结算一致")
	check(g.amulet == [false, false], "荣和后护身符清空")
	return tagged and g.result.damage == raw and g.life == expected_after and g.settlement.outcome == expected_outcome


func timing() -> void:
	# opening_tenpai：选牌锁定后、首次摸牌前计算；旧 tenpai 不被覆盖；不进 view。
	var g := make_round(5, [inv(1, 0, 0, 0, 0, 0), inv(0, 0, 0, 0, 0, 0)])
	check(g.tenpai.is_empty() and g.opening_tenpai == [false, false], "选牌前初始")
	g.hands[0] = TEN13 + [64, 65, 66, 67]
	g.hands[1] = [20, 24, 28, 32, 36, 40, 44, 48, 52, 56, 60, 68, 72, 76, 80, 84, 88]
	for id in [64, 65, 66, 67]:
		check(g.act(0, &"toggle", id), "封存听牌手牌")
	check(g.act(0, &"confirm"), "确认封存 0")
	check(g.opening_tenpai == [false, false] and g.phase == Round.Phase.SELECT, "未锁定前不计算")
	for id in [76, 80, 84, 88]:
		check(g.act(1, &"toggle", id), "封存对手手牌")
	check(g.act(1, &"confirm"), "确认封存 1")
	check(g.phase == Round.Phase.DISCARD and g.wall.dealer == g.actor, "选牌结束进入摸牌")
	check(g.hands[0] == TEN13 and g.opening_tenpai == [true, false], "opening_tenpai 听牌侧")
	check(g.opening_tenpai == [Hand.tenpai(g.hands[0], g.melds[0]), Hand.tenpai(g.hands[1], g.melds[1])],
		"opening_tenpai 与 Hand.tenpai 一致")
	check(g.opening_tenpai[1] == Hand.tenpai(g.hands[1], g.melds[1]), "对手 opening_tenpai")
	check(g.tenpai.is_empty(), "旧 tenpai 不被覆盖")
	check(not g.view(0).has("opening_tenpai") and not g.view(1).has("opening_tenpai"), "opening_tenpai 不进视图")
	check(g.opening_tenpai == [true, false], "opening_tenpai 保持")

	# first_riichi：第二巡立直记 2（含立直舍牌），双立直记 1；立直后关闭道具窗口。
	var r := make_round(5, [inv(1, 1, 1, 0, 1, 1), inv(1, 1, 1, 1, 1, 1)])
	r.wall.live = range(54, 90)
	r.wall.dealer = 0
	r.life = [2000, 2000]
	draw_state(r, 0, TEN13 + [52], 52, [20, 21, 22, 24, 25, 26, 28, 29, 30, 32, 33, 34, 36], range(54, 90))
	# 第一巡：正常舍牌（不立直），不能是 52 之外？手牌 52 为刚摸的杂牌。
	check(r.act(0, &"discard", 52), "第一巡舍牌")
	check(r.first_riichi == [-1, -1] and r.riichi == [false, false], "未立直 first_riichi 保持 -1")
	check(r.act(1, &"pass"), "第一巡对家过牌")
	check(r.phase == Round.Phase.DISCARD and r.actor == 1 and r.drawn == 54, "对家摸 54")
	check(r.act(1, &"discard", 54), "对家舍 54")
	check(r.act(0, &"pass"), "过 54")
	check(r.phase == Round.Phase.DISCARD and r.actor == 0 and r.drawn == 55, "自己摸 55")
	check(r.can_declare(0, 55), "可立直夹具")
	check(r.act(0, &"riichi", 55), "第二巡立直")
	check(r.declaring == 0 and r.riichi == [false, false] and r.first_riichi == [-1, -1], "宣告后未结算")
	check(r.act(1, &"pass"), "对家过立直牌")
	check(r.riichi == [true, false] and r.double_riichi == [false, false], "立直生效且非双立直")
	check(r.first_riichi == [2, -1], "first_riichi 记第二张舍牌")
	check(r.life == [1900, 2000] and r.pool == 1, "立直扣 100cc 与押注")
	check(r.discards[0] == [13, 13], "立直舍牌序号夹具")
	check(r.phase == Round.Phase.DISCARD and r.actor == 1 and r.drawn == 56, "立直后对家摸牌")
	check(r.act(1, &"discard", 56), "对家舍牌")
	check(r.act(0, &"pass"), "自己过牌")
	check(r.phase == Round.Phase.DISCARD and r.actor == 0 and r.drawn == 57, "立直者摸牌")
	check(not r.item_used and r.riichi[0], "立直后 item_used 状态")
	check(not r.view(0).item_window and r.view(0).item_options == [], "立直后窗口关闭")
	check(not r.act(0, &"item", &"bandage"), "立直后不可用道具")
	check(not r.act(0, &"discard", 16), "立直后只能摸切")
	check(not r.can_declare(0, 57), "不可重复立直")
	check(r.act(0, &"discard", 57), "立直摸切 57")
	check(not r.view(0).has("first_riichi"), "first_riichi 不进视图")

	# 双立直：第一张舍牌即立直 → first_riichi=1。
	var d := make_round(5, [inv(1, 0, 0, 0, 0, 1), inv(0, 0, 0, 0, 0, 0)])
	d.wall.live = range(54, 90)
	d.wall.dealer = 0
	d.life = [2000, 2000]
	draw_state(d, 0, TEN13 + [52], 52, [20, 21, 22, 24, 25, 26, 28, 29, 30, 32, 33, 34, 36], range(54, 90))
	check(d.act(0, &"riichi", 52), "第一巡立直")
	check(d.act(1, &"pass"), "对家过牌")
	check(d.first_riichi == [1, -1] and d.double_riichi == [true, false] and d.riichi == [true, false], "双立直 first_riichi=1")
	check(d.phase == Round.Phase.DISCARD and d.actor == 1 and d.drawn == 54, "双立直后对家摸牌")
	check(d.act(1, &"discard", 54) and d.act(0, &"pass"), "双立直后对家舍牌/自己过牌")
	check(d.phase == Round.Phase.DISCARD and d.actor == 0 and d.drawn == 55, "双立直者摸牌")
	check(not d.view(0).item_window and d.view(0).item_options == [], "双立直后道具窗口关闭")
	check(not d.act(0, &"item", &"bandage"), "双立直后不可用道具")
	# 护身符在立直后仍继续生效。
	var d2 := make_round(5, [inv(), inv()], [false, true])
	d2.wall.live = range(54, 90)
	d2.wall.dealer = 0
	d2.wall.dead[4] = INDICATOR
	d2.life = [2000, 2000]
	draw_state(d2, 0, WIN14, 17, JUNK_B13)
	check(d2.view(0).offer.get("damage") == 100 and d2.view(0).offer.get("raw_damage") == 400, "护身符计入预计伤害")


func visibility() -> void:
	# 隐藏信息：peek/radio 仅 owner；glimpse 公开；对手手牌与 drawn 仍隐藏。
	var g := make_round(5, [inv(0, 1, 0, 0, 0, 1), inv(0, 0, 1, 0, 0, 0)])
	g.life = [500, 2000]
	draw_state(g, 0, JUNK_A14, 52, JUNK_B13, [60, 61, 62, 63, 64, 65])
	check(g.act(0, &"item", &"bronze"), "visibility 铜镜")
	var v0 := g.view(0)
	var v1 := g.view(1)
	check(v0.peek == [60, 61] and v1.peek == [], "peek 仅 owner")
	check(v0.items == inv(0, 0, 0, 0, 0, 1) and v0.other_items == inv(0, 0, 1, 0, 0, 0), "v0 库存")
	check(v1.items == inv(0, 0, 1, 0, 0, 0) and v1.other_items == inv(0, 0, 0, 0, 0, 1), "v1 库存")
	check(not v1.item_window and v1.item_options == [] and not v1.item_used, "v1 窗口")
	check(v0.hand == JUNK_A14.duplicate() and v1.hand == JUNK_B13.duplicate(), "各见己方手牌")
	check(v0.other_count == 13 and v1.other_count == 14, "对手手牌只暴露数量")
	check(v0.drawn == 52 and v1.drawn == -1, "drawn 仅 actor")
	check(v1.offer == {} and v1.options == [] and v1.blocked == [], "对手响应/选项隐藏")
	check(not v0.has("peek_owner") and not v1.has("radio_owner") and not v0.has("items_enabled")
		and not v0.has("peek_by_seat") and not v0.has("radio_by_seat"), "单槽/开关不进视图")
	# 使用绷带后对手可见库存/生命变化。
	var band := make_round(5, [inv(0, 1, 0, 0, 0, 1), inv(0, 0, 1, 0, 0, 0)])
	band.life = [500, 2000]
	draw_state(band, 0, JUNK_A14, 52, JUNK_B13, [60, 61, 62, 63, 64, 65])
	check(band.act(0, &"item", &"bandage"), "visibility 绷带")
	var bv0 := band.view(0)
	var bv1 := band.view(1)
	check(band.life == [700, 2000] and bv0.life == [700, 2000] and bv1.life == [700, 2000], "生命公开")
	check(bv1.other_items == inv(0, 1, 0, 0, 0, 0) and bv0.items == inv(0, 1, 0, 0, 0, 0), "库存公开同步")
	# 收音机仅 owner；对手用收音机时本人不可见。
	var r := make_round(5, [inv(0, 0, 0, 0, 0, 0), inv(0, 0, 1, 0, 0, 0)])
	draw_state(r, 1, JUNK_A14, 52, JUNK_B13)
	check(r.act(1, &"item", &"radio"), "对手使用收音机")
	check(r.radio[0] == {} and r.view(0).radio == {}, "对手收音机对本人隐藏")
	check(not r.view(1).radio.is_empty() and r.view(1).radio.has("shanten"), "本人收音机可见")
	check(r.view(0).radio == {} and r.view(1).radio == r.radio[1], "收音机可见性")


# 双方都可用铜镜/收音机：情报按座位独立保存，先后使用互不覆盖（单槽缺陷回归）。
func intel_independent() -> void:
	# ① 双方都用收音机：人类先（看听牌对手 → shanten 0），AI 后（看未听人类 → shanten>0）。
	var g := make_round(5, [inv(0, 0, 1, 0, 0, 0), inv(0, 0, 1, 0, 0, 0)])
	draw_state(g, 0, JUNK_A14, 52, TEN13, [60, 61, 62, 63, 64, 65])
	check(g.act(0, &"item", &"radio"), "双方收音机：人类先用")
	check(g.radio == [{"shanten": 0}, {}], "人类收音机结果")
	check(g.view(0).radio == {"shanten": 0} and g.view(1).radio == {}, "人类收音机仅己见")
	check(g.act(0, &"discard", 52), "人类出牌")
	check(g.phase == Round.Phase.RESPONSE and g.actor == 1 and g.act(1, &"pass"), "AI 过牌")
	check(g.phase == Round.Phase.DISCARD and g.actor == 1 and g.drawn == 60, "AI 摸牌")
	check(g.act(1, &"item", &"radio"), "AI 用收音机")
	check(g.radio[0] == {"shanten": 0}, "AI 收音机不覆盖人类")
	check(not g.radio[1].is_empty() and g.radio[1] != g.radio[0], "AI 收音机独立记录")
	check(g.view(0).radio == {"shanten": 0} and g.view(1).radio == g.radio[1], "双方各自可见自己的收音机")
	check(g.act(1, &"discard", 60), "AI 出牌")
	check(g.view(0).radio == {"shanten": 0} and g.view(1).radio == g.radio[1], "换手后双方收音机仍在")

	# ② 人类先铜镜、AI 后铜镜：各自记录“当时顶牌”，后使用者不扩充/清空前者的 peek。
	var b := make_round(5, [inv(0, 1, 0, 0, 0, 0), inv(0, 1, 0, 0, 0, 0)])
	draw_state(b, 0, JUNK_A14, 52, JUNK_B13, [60, 61, 62, 63, 64, 65])
	check(b.act(0, &"item", &"bronze") and b.peek == [[60, 61], []], "人类铜镜记录")
	check(b.view(0).peek == [60, 61] and b.view(1).peek == [], "人类铜镜仅己见")
	check(b.act(0, &"discard", 52) and b.act(1, &"pass"), "人类出牌、AI 过牌")
	check(b.drawn == 60 and b.peek == [[61], []], "AI 摸走顶牌后人类前移")
	check(b.act(1, &"item", &"bronze"), "AI 用铜镜")
	check(b.peek == [[61], [61, 62]], "AI 铜镜独立记录当时顶牌")
	check(b.view(0).peek == [61] and b.view(1).peek == [61, 62], "双方各自可见自己的 peek")
	check(b.act(1, &"discard", 60) and b.act(0, &"pass"), "AI 出牌、人类过牌")
	check(b.drawn == 61 and b.peek == [[], [62]], "人类摸牌后双方各自前移")
	check(b.view(0).peek == [] and b.view(1).peek == [62], "摸牌后可见性")
	check(b.act(0, &"discard", 61) and b.act(1, &"pass"), "人类出牌、AI 过牌")
	check(b.drawn == 62 and b.peek == [[], []] and b.view(0).peek == [] and b.view(1).peek == [],
		"顶牌摸空后双方清空")

	# ③ 反向：AI 先铜镜、人类后铜镜，AI 的 peek 不被覆盖。
	var c := make_round(5, [inv(0, 1, 0, 0, 0, 0), inv(0, 1, 0, 0, 0, 0)])
	draw_state(c, 1, JUNK_A14, 52, JUNK_B13, [60, 61, 62, 63, 64, 65])
	check(c.act(1, &"item", &"bronze") and c.peek == [[], [60, 61]], "AI 铜镜记录")
	check(c.act(1, &"discard", 52) and c.act(0, &"pass"), "AI 出牌、人类过牌")
	check(c.drawn == 60 and c.peek == [[], [61]], "人类摸走顶牌后 AI 前移")
	check(c.act(0, &"item", &"bronze"), "人类用铜镜")
	check(c.peek == [[61, 62], [61]], "人类铜镜不覆盖 AI 的 peek")
	check(c.view(0).peek == [61, 62] and c.view(1).peek == [61], "反向双方各自可见")


func duel_items() -> void:
	# Duel.new(value) 默认带道具；Duel.new(value, false) 无道具。
	var on := Duel.new(11)
	check(on.items_enabled and on.current.items_enabled, "Duel 默认带道具")
	check(on.current.items == Round.new(11, {"with_items": true}).items, "首局道具同 Round")
	check(_total(on.current.items[0]) == 2 and _total(on.current.items[1]) == 2, "Duel 首局各 2 件")
	var off := Duel.new(11, false)
	check(not off.items_enabled and not off.current.items_enabled, "Duel 显式无道具")
	check(off.current.items == [[0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0]] and off.current.amulet == [false, false],
		"无道具库存为空")
	check(off.current.hands == Round.new(11).hands and off.current.wall.live == Round.new(11).wall.live
		and off.current.wall.dealer == Round.new(11).wall.dealer, "无道具与旧发牌一致")
	# 首局重试：同 seed 得到同样的新发道具与视图。
	var before := on.current.view(0)
	var before_items: Array = on.current.items.duplicate(true)
	Opponent.play(on.current, 1)
	on.retry()
	check(on.number == 1 and on.current.view(0) == before and on.current.items == before_items, "首局重试复现道具")
	check(on.current.items_enabled and on.current.amulet == [false, false], "重试保持道具开关")
	# 跨局：items/amulet/with_items 带入，再补 2 件。
	on.current.items = [inv(1, 2, 0, 1, 0, 1), inv(2, 0, 2, 0, 1, 1)]
	on.current.amulet = [true, false]
	on.current.wall.live.clear()
	on.current.phase = Round.Phase.RESPONSE
	on.current.actor = 0
	on.current.last_discard = 10
	on.current.hands = [JUNK_A13.duplicate(), JUNK_B13.duplicate()]
	check(on.current.act(0, &"pass"), "强制流局推进")
	check(on.current.phase == Round.Phase.END and on.current.settlement.outcome == &"continue", "流局可续局")
	var carried_items: Array = on.current.items.duplicate(true)
	var carried_amulet: Array = on.current.amulet.duplicate()
	check(carried_items == [inv(1, 2, 0, 1, 0, 1), inv(2, 0, 2, 0, 1, 1)] and carried_amulet == [true, false],
		"流局不消耗库存/护身符")
	check(on.advance(), "进入下一局")
	var next := on.current
	check(next.items_enabled and next.amulet == [true, false], "跨局继承开关与护身符")
	check(next.items == expect_grant(carried_items, on.round_seed), "跨局补 2 件并代入")
	check(_total(next.items[0]) == 6 and next.items[0][1] == 2 and next.items[0][0] >= 1, "带入后补发受上限约束")
	check(next.items[1] == carried_items[1], "已满 6 件的对手不补")
	check(next.view(0).items == next.items[0] and next.view(0).amulet == [true, false], "跨局视图")
	# 无道具 Duel 跨局不产生道具。
	var off2 := Duel.new(11, false)
	off2.current.wall.live.clear()
	off2.current.phase = Round.Phase.RESPONSE
	off2.current.actor = 0
	off2.current.last_discard = 10
	off2.current.hands = [JUNK_A13.duplicate(), JUNK_B13.duplicate()]
	check(off2.current.act(0, &"pass") and off2.advance(), "无道具续局")
	check(not off2.current.items_enabled and off2.current.items == [[0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0]]
		and off2.current.amulet == [false, false], "无道具跨局保持空")
	# 道具不改变整场种子序列：同 value 两种模式下第二局种子/牌墙一致。
	var a := Duel.new(23, true)
	var b := Duel.new(23, false)
	for d in [a, b]:
		d.current.wall.live.clear()
		d.current.phase = Round.Phase.RESPONSE
		d.current.actor = 0
		d.current.last_discard = 10
		d.current.hands = [JUNK_A13.duplicate(), JUNK_B13.duplicate()]
		check(d.current.act(0, &"pass") and d.advance(), "同种子推进 %s" % str(d.items_enabled))
	check(a.round_seed == b.round_seed and a.current.hands == b.current.hands
		and a.current.wall.live == b.current.wall.live and a.current.wall.dealer == b.current.wall.dealer,
		"道具不消耗整场/牌墙 RNG")
	check(a.current.items_enabled and not b.current.items_enabled, "两模式隔离")


func _init() -> void:
	fixed_items()
	defaults()
	granting()
	window()
	usages()
	guard_and_settle()
	timing()
	visibility()
	intel_independent()
	duel_items()
	print("items checks=", checks, " failures=", failures)
	quit(int(failures > 0))
