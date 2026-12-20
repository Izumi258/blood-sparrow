extends SceneTree

# 牌河横置规则独立测试（.work/river_contract.md 第 1 节）。
# 覆盖：未鸣宣言牌横置、下一张不横；被吃/碰/明杠后宣言牌移出牌河与 sideways、
# 本人下一张横置一次、再下一张不横；横置的下一张被鸣不产生第三张；宣言牌被荣和时
# 立直不成立且 END 安全；双立直；两家独立；view.sideways 公开一致且不泄漏内部字段；
# 重试/下一局复位与同 seed 复现；无立直时旧行为不变；AI 实局用独立参照模型对拍。

const Round = preload("res://rules/round.gd")
const Duel = preload("res://rules/match.gd")
const Opponent = preload("res://rules/opponent.gd")
const Hand = preload("res://rules/hand.gd")
const Score = preload("res://rules/score.gd")

# 13 张听牌手：四刻子 + 单骑。
const TEN13A := [0, 1, 2, 4, 5, 6, 8, 9, 10, 12, 13, 14, 16]        # 一万~四万刻 + 五万单骑，听五万(kind4)
const TEN13B := [36, 37, 38, 40, 41, 42, 44, 45, 46, 48, 49, 50, 68]  # 一筒~四筒刻 + 九筒单骑，听九筒(kind17)
const TEN13C := [0, 1, 2, 36, 37, 38, 40, 41, 42, 44, 45, 46, 16]    # 万/筒刻子 + 五万单骑，听五万(kind4)
const JUNK13 := [0, 4, 8, 12, 20, 24, 28, 32, 36, 40, 60, 64, 68]     # 13 张孤张，不成听
const RON13 := [0, 1, 2, 4, 5, 6, 8, 9, 10, 12, 13, 14, 53]           # 四刻 + 五筒单骑，荣和 52 成对对和

# 契约“其余 view 字段不变”：旧 43 键 + 新 sideways = 44 键（排序后）。
const VIEW_KEYS := ["actor", "amulet", "blocked", "can_confirm", "can_discard", "can_pass", "can_select",
	"dealer", "declaring", "double_riichi", "drawn", "first_uninterrupted", "glimpse", "hand",
	"indicator", "indicators", "item_options", "item_used", "item_window", "items", "last_discard",
	"life", "marked", "may_declare", "melds", "offer", "options", "other_count", "other_items",
	"other_sealed", "peek", "pending_tile", "phase", "pool", "radio", "remaining", "result", "riichi",
	"rinshan", "rivers", "sealed", "settlement", "sideways", "tenpai"]

const OLD_ACTIONS := [&"deal", &"toggle", &"confirm", &"sort", &"draw", &"rinshan", &"discard", &"pass",
	&"chi", &"pon", &"kan", &"ankan", &"kakan", &"tsumo", &"ron", &"chankan", &"exhaustive_draw", &"item"]


# 独立参照模型：只根据 Round.history 事件流推导牌河横置状态（不读 Lead 实现分支）。
class RiverModel:
	var rivers := [[], []]
	var sideways := [[], []]
	var riichi_tile := [-1, -1]
	var riichi_called := [false, false]
	var riichi := [false, false]
	var double_riichi := [false, false]
	var first_riichi := [-1, -1]
	var discards_n := [0, 0]
	var any_meld := [false, false]
	var pending := -1
	var ron_decl := -1
	var ended := false
	var stats := {"decl": 0, "called_x": 0, "called_y": 0, "ron_decl": 0, "double": 0, "both": 0}

	func reset() -> void:
		rivers = [[], []]
		sideways = [[], []]
		riichi_tile = [-1, -1]
		riichi_called = [false, false]
		riichi = [false, false]
		double_riichi = [false, false]
		first_riichi = [-1, -1]
		discards_n = [0, 0]
		any_meld = [false, false]
		pending = -1
		ron_decl = -1
		ended = false

	# 立直成立：pass 或对家鸣牌（鸣牌前）触发。
	func establish() -> void:
		if pending < 0:
			return
		var seat: int = pending
		pending = -1
		if riichi[seat]:
			return
		riichi[seat] = true
		if discards_n[seat] == 1 and not any_meld[0] and not any_meld[1]:
			double_riichi[seat] = true
			stats["double"] += 1
		if first_riichi[seat] < 0:
			first_riichi[seat] = discards_n[seat]

	func apply(ev: Array) -> void:
		var action: StringName = ev[0]
		match action:
			&"deal":
				reset()
			&"riichi":
				var seat: int = ev[1]
				var id: int = ev[2]
				rivers[seat].append(id)
				discards_n[seat] += 1
				sideways[seat].append(id)
				riichi_tile[seat] = id
				pending = seat
				stats["decl"] += 1
			&"discard":
				var seat: int = ev[1]
				var id: int = ev[2]
				rivers[seat].append(id)
				discards_n[seat] += 1
				if riichi_called[seat]:
					sideways[seat].append(id)
					riichi_called[seat] = false
			&"chi", &"pon", &"kan":
				var seat: int = ev[1]
				# 宣言牌被鸣：先立直成立（可能双立直），再执行鸣牌。
				if pending >= 0:
					establish()
				var owner: int = 1 - seat
				var claimed: int = rivers[owner].pop_back()
				if claimed == riichi_tile[owner]:
					stats["called_x"] += 1
				elif sideways[owner].has(claimed):
					stats["called_y"] += 1
				if sideways[owner].has(claimed):
					sideways[owner].erase(claimed)
				if riichi_tile[owner] == claimed:
					riichi_called[owner] = true
				any_meld[seat] = true
			&"ankan", &"kakan":
				any_meld[ev[1]] = true
			&"pass":
				if pending >= 0:
					establish()
			&"ron":
				if pending >= 0:
					ron_decl = pending
					stats["ron_decl"] += 1
					pending = -1
				ended = true
			&"tsumo", &"chankan":
				if pending >= 0:
					pending = -1
				ended = true
			&"exhaustive_draw":
				ended = true
			_:
				pass
		if not sideways[0].is_empty() and not sideways[1].is_empty():
			stats["both"] += 1


var failures := 0
var checks := 0


func check(ok: bool, title: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 30:
			push_error(title)


func eq(actual, expected, title: String) -> void:
	checks += 1
	if actual != expected:
		failures += 1
		if failures <= 30:
			push_error("%s: actual=%s expected=%s" % [title, str(actual), str(expected)])


func fresh(seed: int) -> Round:
	return Round.new(seed, {"with_items": false})


func fresh_duel(seed: int) -> Duel:
	return Duel.new(seed, false)


# 把 Round 设成固定的牌桌局面（只保留契约相关字段为默认，避免旧 fixture 残留）。
func set_state(g: Round, seat: int, hand: Array, drawn: int, other: Array, live: Array) -> void:
	g.phase = Round.Phase.DISCARD
	g.actor = seat
	g.drawn = drawn
	g.rinshan = false
	g.item_used = false
	g.blocked = []
	g.pending = {}
	g.last_discard = -1
	g.last_normal = false
	g.melds = [[], []]
	g.rivers = [[], []]
	g.discards = [[], []]
	g.sideways = [[], []]
	g.riichi_tile = [-1, -1]
	g.riichi_called = [false, false]
	g.riichi = [false, false]
	g.double_riichi = [false, false]
	g.ippatsu = [false, false]
	g.missed = [false, false]
	g.declaring = -1
	g.life = [2000, 2000]
	g.pool = 0
	g.result = {}
	g.settlement = {}
	g.tenpai = []
	g.hands[seat] = hand.duplicate()
	g.hands[1 - seat] = other.duplicate()
	g.wall.live = live.duplicate()
	g.wall.kans = 0


func find_option(options: Array, action: StringName, use := []) -> int:
	for i in options.size():
		var o: Dictionary = options[i]
		if o.action == action and (use.is_empty() or o.use == use):
			return i
	return -1


func check_view(g: Round, tag: String) -> void:
	for seat in 2:
		var v := g.view(seat)
		var keys: Array = v.keys()
		keys.sort()
		eq(keys, VIEW_KEYS, "%s view(%d) 键集合不变" % [tag, seat])
		check(not v.has("riichi_tile") and not v.has("riichi_called"), "%s view(%d) 不含内部字段" % [tag, seat])
		eq(v.sideways, g.sideways, "%s view(%d).sideways 公开一致" % [tag, seat])
		eq(v.rivers, g.rivers, "%s view(%d).rivers 不变" % [tag, seat])
	eq(g.view(0).sideways, g.view(1).sideways, tag + " 两座位 sideways 相同")


func is_subsequence(ids: Array, kinds: Array) -> bool:
	var j := 0
	for id in ids:
		var k: int = id >> 2
		while j < kinds.size() and kinds[j] != k:
			j += 1
		if j >= kinds.size():
			return false
		j += 1
	return true


func river_snapshot(g: Round) -> Array:
	return [g.sideways.duplicate(true), g.riichi_tile.duplicate(), g.riichi_called.duplicate(),
		g.rivers.duplicate(true), g.discards.duplicate(true), g.riichi.duplicate(),
		g.double_riichi.duplicate(), g.first_riichi.duplicate(), g.life.duplicate(), g.pool]


# ——— 夹具自检 ———

func fixtures_sanity() -> void:
	check(Hand.tenpai(TEN13A, []), "TEN13A 听牌")
	check(Hand.tenpai(TEN13B, []), "TEN13B 听牌")
	check(Hand.tenpai(TEN13C, []), "TEN13C 听牌")
	check(not Hand.tenpai(JUNK13, []), "JUNK13 不成听")
	check(Hand.complete(RON13 + [52], 0), "RON13 + 52 成和（对对和）")
	check(Hand.complete(TEN13A + [17], 0), "TEN13A + 17 成和")
	check(Hand.complete(TEN13C + [17], 0), "TEN13C + 17 成和")
	check(not Hand.complete(TEN13A + [53], 0), "TEN13A + 53 不成和")
	check(not Hand.complete(JUNK13 + [52], 0), "JUNK13 + 52 不成和")


# ——— 1. 宣言牌未被鸣：X 一直横放，下一张不横，再下一张不横 ———

func uncalled_keeps_x() -> void:
	var g := fresh(3)
	set_state(g, 0, TEN13A + [52], 52, JUNK13, [61, 62, 63, 65, 66, 67, 69, 70, 71, 72, 73])
	check(g.act(0, &"riichi", 52), "未鸣：宣言立直")
	eq(g.rivers, [[52], []], "宣言牌入河")
	eq(g.discards, [[13], []], "宣言牌入 discards")
	eq(g.sideways, [[52], []], "待响应期间宣言牌已横置")
	eq(g.riichi_tile, [52, -1], "riichi_tile 记录宣言牌")
	eq(g.riichi_called, [false, false], "尚未被鸣")
	eq(g.declaring, 0, "declaring=宣言者")
	eq(g.riichi, [false, false], "响应前立直未成立")
	eq(g.actor, 1, "轮到对家响应")
	eq(g.phase, Round.Phase.RESPONSE, "响应阶段")
	eq(g.view(0).declaring, 0, "view.declaring 公开")
	eq(g.view(1).declaring, 0, "view.declaring 公开（对家）")
	eq(g.view(0).riichi, [false, false], "view.riichi 待响应")
	eq(g.view(0).sideways, [[52], []], "view.sideways 待响应即公开")
	eq(g.view(1).sideways, [[52], []], "view.sideways 对家一致")
	check_view(g, "uncalled/decl")
	check(g.act(1, &"pass"), "未鸣：对家过")
	eq(g.riichi, [true, false], "立直成立")
	eq(g.double_riichi, [true, false], "首张舍牌双立直")
	eq(g.first_riichi, [1, -1], "首次立直舍牌序号 1")
	eq(g.life, [1900, 2000], "立直扣 100cc")
	eq(g.pool, 1, "立直棒入池")
	eq(g.declaring, -1, "响应结束")
	eq(g.drawn, 61, "对家摸 61")
	eq(g.sideways, [[52], []], "宣言未鸣仍横置")
	eq(g.riichi_called, [false, false], "宣言未被鸣")
	eq(g.view(1).riichi, [true, false], "对家 view 可见立直")
	check(g.act(1, &"discard", 61), "对家舍 61")
	eq(g.sideways, [[52], []], "无关舍牌不横置")
	check(g.act(0, &"pass"), "立直者过 61")
	eq(g.drawn, 62, "立直者摸 62")
	# view 返回副本：修改不影响内部与对家视图。
	var v := g.view(0)
	v.sideways[0].append(999)
	v.sideways.append([777])
	eq(g.sideways, [[52], []], "view.sideways 改动不影响 Round")
	eq(g.view(1).sideways, [[52], []], "view.sideways 改动不影响对家 view")
	check(g.act(0, &"discard", 62), "立直者摸切 62")
	eq(g.rivers, [[52, 62], [61]], "牌河顺序")
	eq(g.sideways, [[52], []], "宣言后第一张舍牌不横置")
	eq(g.riichi_called, [false, false], "仍无待横置")
	eq(g.riichi_tile, [52, -1], "riichi_tile 不变")
	eq(g.discards, [[13, 15], [15]], "discards 顺序")
	eq(g.view(0).sideways, [[52], []], "view0.sideways")
	eq(g.view(1).sideways, [[52], []], "view1.sideways")
	check_view(g, "uncalled/Y")
	check(g.act(1, &"pass"), "对家过 62")
	eq(g.drawn, 63, "对家摸 63")
	check(g.act(1, &"discard", 63), "对家舍 63")
	check(g.act(0, &"pass"), "立直者过 63")
	eq(g.drawn, 65, "立直者摸 65")
	check(g.act(0, &"discard", 65), "立直者摸切 65")
	eq(g.rivers, [[52, 62, 65], [61, 63]], "牌河继续")
	eq(g.sideways, [[52], []], "再下一张仍不横置")
	eq(g.riichi_called, [false, false], "无第三张横牌")
	eq(g.riichi, [true, false], "立直保持")
	check_view(g, "uncalled/Z")


# ——— 2. 被碰：X 移出牌河/sideways，下一张 Y 横置一次，Y 被碰后不产生第三张 ———

const PON_HAND := [53, 54, 25, 26, 20, 28, 32, 36, 40, 44, 48, 60, 64]
const PON_LIVE := [24, 62, 63, 65, 66, 67, 69, 70, 71, 72]


func called_pon_chain() -> void:
	var g := fresh(5)
	set_state(g, 0, TEN13A + [52], 52, PON_HAND, PON_LIVE)
	check(g.act(0, &"riichi", 52), "碰链：宣言立直")
	var idx := find_option(g.view(1).options, &"pon")
	check(idx >= 0 and g.act(1, &"pon", idx), "碰链：碰宣言牌")
	eq(g.rivers, [[], []], "被碰后宣言牌移出牌河")
	eq(g.sideways, [[], []], "被碰后 sideways 清空")
	eq(g.riichi_called, [true, false], "被碰后待下一张横置")
	eq(g.riichi_tile, [52, -1], "riichi_tile 保留宣言牌")
	eq(g.riichi, [true, false], "被碰后立直成立")
	eq(g.double_riichi, [true, false], "首张舍牌被鸣仍是双立直")
	eq(g.first_riichi, [1, -1], "首次立直舍牌序号 1")
	eq(g.declaring, -1, "响应结束")
	eq(g.phase, Round.Phase.DISCARD, "碰后进入出牌")
	eq(g.actor, 1, "碰家出牌")
	eq(g.drawn, -1, "碰后无摸牌")
	eq(g.melds[1][0].action, &"pon", "鸣牌记录 pon")
	eq(g.melds[1][0].claimed, 52, "鸣牌记录被鸣宣言牌")
	check_view(g, "pon/after")
	check(g.act(1, &"discard", 20), "碰链：舍 20")
	eq(g.rivers, [[], [20]], "碰家舍牌入河")
	eq(g.sideways, [[], []], "宣言已移出，仍无横置")
	check(g.act(0, &"pass"), "碰链：过 20 摸 24")
	eq(g.phase, Round.Phase.DISCARD, "立直者出牌")
	eq(g.actor, 0, "立直者行动")
	eq(g.drawn, 24, "立直者摸到 24")
	eq(g.riichi_called, [true, false], "未舍牌前仍待横置")
	eq(g.sideways, [[], []], "未舍牌前不横置")
	# 非法动作不得产生横置或清标记。
	check(not g.act(0, &"discard", 16), "立直后不可弃非摸牌")
	check(not g.act(0, &"discard", 53), "立直后不可弃 53")
	check(not g.act(0, &"riichi", 24), "立直后不可再宣言")
	eq(g.rivers[0], [], "失败动作不入河")
	eq(g.sideways, [[], []], "失败动作不产生横置")
	eq(g.riichi_called, [true, false], "失败动作不清标记")
	eq(g.drawn, 24, "失败动作不改摸牌")
	check(g.act(0, &"discard", 24), "被碰后首张 24 横置")
	eq(g.rivers[0], [24], "24 入河")
	eq(g.sideways, [[24], []], "被鸣后下一张横置一次")
	eq(g.riichi_called, [false, false], "横置后立即清标记")
	eq(g.riichi_tile, [52, -1], "riichi_tile 仍是宣言牌 52")
	eq(g.discards[0], [13, 6], "discards 记录宣言牌与 24")
	check_view(g, "pon/Y")
	idx = find_option(g.view(1).options, &"pon")
	check(idx >= 0 and g.act(1, &"pon", idx), "碰链：碰横置的 24")
	eq(g.rivers[0], [], "横置的下一张被鸣后移出牌河")
	eq(g.sideways, [[], []], "横置的下一张被鸣只移除不续")
	eq(g.riichi_called, [false, false], "不重新触发横置")
	eq(g.riichi_tile, [52, -1], "riichi_tile 仍为 52")
	eq(g.riichi, [true, false], "立直保持")
	eq(g.actor, 1, "再次轮到碰家")
	check_view(g, "pon/Y-called")
	check(g.act(1, &"discard", 28), "碰链：舍 28")
	eq(g.rivers, [[], [20, 28]], "碰家舍牌")
	check(g.act(0, &"pass"), "碰链：过 28 摸 62")
	eq(g.drawn, 62, "立直者摸 62")
	eq(g.sideways, [[], []], "标记已清，不横置")
	check(g.act(0, &"discard", 62), "再下一张 62")
	eq(g.rivers[0], [62], "62 入河")
	eq(g.sideways, [[], []], "不产生第三张横牌")
	eq(g.riichi_called, [false, false], "仍无标记")
	eq(g.riichi_tile, [52, -1], "riichi_tile 仍为 52")
	eq(g.riichi, [true, false], "立直保持")
	eq(g.discards[0], [13, 6, 15], "discards 顺序")
	check_view(g, "pon/Z")


# ——— 3. 被吃：同碰；Y 被吃也不产生第三张 ———

const CHI_HAND := [48, 56, 20, 28, 32, 36, 40, 60, 64, 68, 72, 76, 80]
const CHI_LIVE := [24, 62, 63, 65, 66, 67, 69, 70]


func called_chi_chain() -> void:
	var g := fresh(7)
	set_state(g, 0, TEN13A + [52], 52, CHI_HAND, CHI_LIVE)
	check(g.act(0, &"riichi", 52), "吃链：宣言立直")
	var idx := find_option(g.view(1).options, &"chi", [48, 56])
	check(idx >= 0 and g.act(1, &"chi", idx), "吃链：吃宣言牌")
	eq(g.rivers, [[], []], "被吃后宣言牌移出牌河")
	eq(g.sideways, [[], []], "被吃后 sideways 清空")
	eq(g.riichi_called, [true, false], "被吃后待下一张横置")
	eq(g.riichi_tile, [52, -1], "riichi_tile 保留 52")
	eq(g.riichi, [true, false], "被吃后立直成立")
	eq(g.double_riichi, [true, false], "首张舍牌被吃仍是双立直")
	eq(g.melds[1][0].action, &"chi", "鸣牌记录 chi")
	eq(g.melds[1][0].claimed, 52, "鸣牌记录被吃宣言牌")
	eq(g.melds[1][0].tiles, [48, 52, 56], "吃后副露牌")
	check_view(g, "chi/after")
	check(g.act(1, &"discard", 20), "吃链：舍 20")
	check(g.act(0, &"pass"), "吃链：过 20 摸 24")
	eq(g.drawn, 24, "立直者摸 24")
	eq(g.riichi_called, [true, false], "被吃后待横置")
	check(g.act(0, &"discard", 24), "被吃后首张 24 横置")
	eq(g.rivers[0], [24], "24 入河")
	eq(g.sideways, [[24], []], "被吃后下一张横置一次")
	eq(g.riichi_called, [false, false], "横置后清标记")
	eq(g.riichi_tile, [52, -1], "riichi_tile 仍为 52")
	check_view(g, "chi/Y")
	idx = find_option(g.view(1).options, &"chi", [28, 32])
	check(idx >= 0 and g.act(1, &"chi", idx), "吃链：吃横置的 24")
	eq(g.rivers[0], [], "横置的下一张被吃后移出牌河")
	eq(g.sideways, [[], []], "横置的下一张被吃后移除且不续")
	eq(g.riichi_called, [false, false], "不重新触发横置")
	eq(g.riichi_tile, [52, -1], "riichi_tile 仍为 52")
	eq(g.melds[1].size(), 2, "两次吃")
	# 食替：吃 24 后不可立即舍 36（同端可替换牌）。
	check(not g.act(1, &"discard", 36), "食替 36 不可舍")
	eq(g.rivers[1], [20], "食替失败不入河")
	check(g.act(1, &"discard", 40), "吃链：舍 40")
	eq(g.rivers[1], [20, 40], "吃家舍牌")
	check(g.act(0, &"pass"), "吃链：过 40 摸 62")
	eq(g.drawn, 62, "立直者摸 62")
	eq(g.sideways, [[], []], "不横置")
	check(g.act(0, &"discard", 62), "再下一张 62")
	eq(g.rivers[0], [62], "62 入河")
	eq(g.sideways, [[], []], "不产生第三张横牌")
	eq(g.riichi_called, [false, false], "无标记")
	eq(g.riichi_tile, [52, -1], "riichi_tile 仍为 52")
	eq(g.riichi, [true, false], "立直保持")
	check_view(g, "chi/Z")


# ——— 4. 被明杠（daiminkan）：同碰/吃，补摸后舍牌不额外横置 ———

const KAN_HAND := [53, 54, 55, 20, 28, 32, 36, 40, 44, 48, 60, 64, 68]
const KAN_LIVE := [24, 62, 63, 65, 66, 67, 69, 70, 71, 72]


func called_kan_chain() -> void:
	var g := fresh(9)
	set_state(g, 0, TEN13A + [52], 52, KAN_HAND, KAN_LIVE)
	check(g.act(0, &"riichi", 52), "杠链：宣言立直")
	var idx := find_option(g.view(1).options, &"kan")
	check(idx >= 0 and g.act(1, &"kan", idx), "杠链：明杠宣言牌")
	eq(g.rivers, [[], []], "被杠后宣言牌移出牌河")
	eq(g.sideways, [[], []], "被杠后 sideways 清空")
	eq(g.riichi_called, [true, false], "被杠后待下一张横置")
	eq(g.riichi_tile, [52, -1], "riichi_tile 保留 52")
	eq(g.riichi, [true, false], "被杠后立直成立")
	eq(g.double_riichi, [true, false], "首张舍牌被杠仍是双立直")
	eq(g.phase, Round.Phase.DISCARD, "明杠后进入补摸出牌")
	eq(g.actor, 1, "杠家行动")
	eq(g.rinshan, true, "明杠补摸")
	eq(g.wall.kans, 1, "杠数 +1")
	eq(g.melds[1][0].action, &"kan", "鸣牌记录 kan")
	eq(g.melds[1][0].claimed, 52, "鸣牌记录被杠宣言牌")
	eq(g.melds[1][0].tiles, [52, 53, 54, 55], "明杠副露牌")
	eq(g.hands[1].size(), 11, "明杠后手牌 11 张")
	eq(g.hands[0].size(), 13, "宣言者手牌 13 张")
	check_view(g, "kan/after")
	check(g.act(1, &"discard", 20), "杠链：补摸后舍 20")
	eq(g.phase, Round.Phase.RESPONSE, "轮到宣言者响应")
	eq(g.actor, 0, "宣言者响应")
	check(g.act(0, &"pass"), "杠链：过 20 摸 24")
	eq(g.drawn, 24, "立直者摸 24")
	eq(g.phase, Round.Phase.DISCARD, "立直者出牌")
	eq(g.riichi_called, [true, false], "待横置")
	check(g.act(0, &"discard", 24), "被杠后首张 24 横置")
	eq(g.rivers[0], [24], "24 入河")
	eq(g.sideways, [[24], []], "被杠后下一张横置一次")
	eq(g.riichi_called, [false, false], "横置后清标记")
	eq(g.riichi_tile, [52, -1], "riichi_tile 仍为 52")
	check_view(g, "kan/Y")
	check(g.act(1, &"pass"), "杠链：过 24 摸 62")
	eq(g.drawn, 62, "杠家摸 62")
	eq(g.sideways, [[24], []], "立直者横置保持")
	check(g.act(1, &"discard", 62), "杠链：舍 62")
	check(g.act(0, &"pass"), "杠链：过 62 摸 63")
	eq(g.drawn, 63, "立直者摸 63")
	check(g.act(0, &"discard", 63), "再下一张 63")
	eq(g.rivers[0], [24, 63], "63 入河")
	eq(g.sideways, [[24], []], "再下一张不横置")
	eq(g.riichi_called, [false, false], "无标记")
	eq(g.riichi_tile, [52, -1], "riichi_tile 仍为 52")
	eq(g.riichi, [true, false], "立直保持")
	check_view(g, "kan/Z")


# ——— 5. 宣言牌未被鸣、下一张 Y（不横）被鸣：X 仍横放，不触发 riichi_called ———

func uncalled_then_next_called() -> void:
	var g := fresh(11)
	var hand1 := [25, 26, 20, 28, 32, 36, 40, 44, 48, 60, 64, 68, 72]
	set_state(g, 0, TEN13A + [52], 52, hand1, [61, 24, 62, 63, 65, 66, 67, 69, 70])
	check(g.act(0, &"riichi", 52), "未鸣再鸣：宣言立直")
	check(g.act(1, &"pass"), "未鸣再鸣：对家过")
	eq(g.riichi, [true, false], "立直成立")
	eq(g.drawn, 61, "对家摸 61")
	check(g.act(1, &"discard", 61), "对家舍 61")
	check(g.act(0, &"pass"), "立直者过 61 摸 24")
	eq(g.drawn, 24, "立直者摸 24")
	eq(g.sideways, [[52], []], "X 仍横置")
	check(g.act(0, &"discard", 24), "立直者舍 24（不横置）")
	eq(g.rivers[0], [52, 24], "X 与 24 均在河")
	eq(g.sideways, [[52], []], "下一张 24 不横置")
	eq(g.riichi_called, [false, false], "X 未被鸣，不设标记")
	eq(g.riichi_tile, [52, -1], "riichi_tile 为 52")
	eq(g.phase, Round.Phase.RESPONSE, "轮到对家响应 24")
	check_view(g, "uncalled-y/24")
	var idx := find_option(g.view(1).options, &"pon")
	check(idx >= 0 and g.act(1, &"pon", idx), "对家碰走 24（X 未被鸣）")
	eq(g.rivers[0], [52], "24 被鸣移出，X 仍在河")
	eq(g.sideways, [[52], []], "X 仍横置")
	eq(g.riichi_called, [false, false], "碰非宣言牌不触发待横置")
	eq(g.riichi_tile, [52, -1], "riichi_tile 仍为 52")
	eq(g.riichi, [true, false], "立直保持")
	eq(g.melds[1][0].claimed, 24, "被鸣的是 24")
	check_view(g, "uncalled-y/pon")
	check(g.act(1, &"discard", 20), "对家舍 20")
	eq(g.rivers[1], [61, 20], "对家牌河")
	check(g.act(0, &"pass"), "立直者过 20 摸 62")
	eq(g.drawn, 62, "立直者摸 62")
	check(g.act(0, &"discard", 62), "立直者再舍 62")
	eq(g.rivers[0], [52, 62], "X 与 62 在河")
	eq(g.sideways, [[52], []], "X 一直横放，不新增")
	eq(g.riichi_called, [false, false], "无标记")
	eq(g.discards[0], [13, 6, 15], "discards 记录")
	check_view(g, "uncalled-y/Z")


# ——— 6. 宣言牌被荣和：立直不成立、END 安全、不扣立直棒 ———

func declaration_ron_ended() -> void:
	var duel := fresh_duel(13)
	var g := duel.current
	set_state(g, 0, TEN13A + [52], 52, RON13, [60, 61, 62, 63, 64, 65])
	check(g.act(0, &"riichi", 52), "荣和链：宣言立直")
	eq(g.sideways, [[52], []], "待响应期间横置")
	eq(g.declaring, 0, "待响应 declaring=0")
	eq(g.riichi, [false, false], "响应前未成立")
	eq(g.riichi_tile, [52, -1], "riichi_tile=52")
	eq(g.riichi_called, [false, false], "未标被鸣")
	var off: Dictionary = g.view(1).offer
	eq(off.get("action"), &"ron", "对家可荣和宣言牌")
	check_view(g, "ron-decl/pending")
	check(g.act(1, &"ron"), "荣和宣言牌")
	eq(g.phase, Round.Phase.END, "对局结束")
	eq(g.result.get("winner"), 1, "荣和者胜")
	eq(g.result.get("action"), &"ron", "动作 ron")
	eq(g.result.get("tile"), 52, "和牌为宣言牌")
	eq(g.riichi, [false, false], "立直不成立")
	eq(g.double_riichi, [false, false], "双立直不成立")
	eq(g.first_riichi, [-1, -1], "未记首次立直")
	eq(g.ippatsu, [false, false], "无一发")
	eq(g.declaring, -1, "declaring 复位")
	eq(g.pool, 0, "未扣立直棒")
	eq(g.life[1], 2000, "放铳者不加分")
	var damage: int = g.result.get("damage", 0)
	var kept: bool = g.result.get("limit", &"") in [&"baiman", &"sanbaiman", &"yakuman"]
	eq(g.life[0], maxi(Score.KEEP, 2000 - damage) if kept else 2000 - damage, "宣言者按原始伤害扣血（役满保底）")
	var st: Dictionary = g.settlement
	eq(st.get("outcome"), &"continue", "结算 outcome")
	eq(st.get("paid"), 0, "未动立直棒")
	eq(st.get("recovered"), 0, "无立直棒回收")
	eq(st.get("raw_damage"), g.result.get("damage", -1), "raw_damage 记录")
	eq(g.rivers, [[52], []], "牌河保留宣言牌")
	eq(g.riichi_tile, [52, -1], "riichi_tile 保留")
	eq(g.riichi_called, [false, false], "riichi_called 复位")
	var sx: Array = g.sideways[0]
	check(sx == [52] or sx.is_empty(), "宣言被荣和时 sideways 可保留 X 或清空")
	eq(g.sideways[1], [], "对家无横置")
	check(g.view(0).sideways == g.sideways and g.view(1).sideways == g.sideways, "END 后 view.sideways 公开一致")
	check_view(g, "ron-decl/end")
	# END 安全：任何动作/AI/视图不得崩溃或改变状态。
	var before := g.history.size()
	Opponent.play(g, 0)
	Opponent.play(g, 1)
	eq(g.history.size(), before, "END 后 AI 不再动作")
	check(not g.act(0, &"pass"), "END 后 pass 拒绝")
	check(not g.act(0, &"discard", 16), "END 后 discard 拒绝")
	check(not g.act(0, &"riichi", 16), "END 后 riichi 拒绝")
	check(not g.act(1, &"ron"), "END 后 ron 拒绝")
	check(not g.act(0, &"tsumo"), "END 后 tsumo 拒绝")
	check(not g.act(1, &"pon", 0), "END 后 pon 拒绝")
	check(Opponent.choose(g.view(0)) in g.hands[0], "END 后 view/choose 不崩溃")
	eq(g.sideways[0], sx, "END 后 sideways 不再变化")
	eq(g.riichi_tile, [52, -1], "END 后 riichi_tile 不再变化")
	# retry 复位。
	duel.retry()
	var r := duel.current
	eq(r.sideways, [[], []], "retry 复位 sideways")
	eq(r.riichi_tile, [-1, -1], "retry 复位 riichi_tile")
	eq(r.riichi_called, [false, false], "retry 复位 riichi_called")
	eq(r.rivers, [[], []], "retry 复位 rivers")
	eq(r.riichi, [false, false], "retry 复位 riichi")
	eq(r.double_riichi, [false, false], "retry 复位 double_riichi")
	eq(r.first_riichi, [-1, -1], "retry 复位 first_riichi")
	eq(r.declaring, -1, "retry 复位 declaring")
	eq(r.phase, Round.Phase.SELECT, "retry 回到选牌")
	eq(r.actor, -1, "retry actor=-1")
	eq(r.view(0).sideways, [[], []], "retry 后 view0.sideways 空")
	eq(r.view(1).sideways, [[], []], "retry 后 view1.sideways 空")


# ——— 7. 双立直（首张舍牌）：同普通立直，下一张不横 ———

func double_riichi() -> void:
	var g := fresh(21)
	set_state(g, 0, TEN13A + [52], 52, JUNK13, [61, 62, 63, 65, 66, 67, 69, 70, 71, 72, 73])
	check(g.act(0, &"riichi", 52), "双立直：首张舍牌宣言")
	eq(g.sideways, [[52], []], "双立直宣言牌横置")
	check(g.act(1, &"pass"), "双立直：对家过")
	eq(g.double_riichi, [true, false], "双立直成立")
	eq(g.first_riichi, [1, -1], "首次立直舍牌序号 1")
	eq(g.drawn, 61, "对家摸 61")
	eq(g.sideways, [[52], []], "宣言未鸣仍横置")
	check(g.act(1, &"discard", 61), "对家舍 61")
	check(g.act(0, &"pass"), "立直者过 61")
	eq(g.drawn, 62, "立直者摸 62")
	check(g.act(0, &"discard", 62), "双立直者摸切 62")
	eq(g.rivers, [[52, 62], [61]], "双立直牌河")
	eq(g.sideways, [[52], []], "双立直下一张不横置")
	eq(g.riichi_called, [false, false], "双立直无标记")
	eq(g.riichi_tile, [52, -1], "双立直 riichi_tile=52")
	eq(g.double_riichi, [true, false], "双立直保持")
	check_view(g, "double")


# ——— 8. 两家独立：各自横置互不影响 ———

func two_seats_independent() -> void:
	var g := fresh(17)
	var live := [60, 61, 62, 63, 64, 65, 66, 67, 69, 70, 71]
	set_state(g, 0, TEN13A + [52], 52, TEN13B, live)
	check(g.act(0, &"riichi", 52), "两家：座 0 首巡立直")
	eq(g.sideways, [[52], []], "座 0 宣言横置")
	check(g.act(1, &"pass"), "座 1 过宣言")
	eq(g.riichi, [true, false], "座 0 立直成立")
	eq(g.double_riichi, [true, false], "座 0 双立直")
	eq(g.first_riichi, [1, -1], "座 0 首立直 1")
	eq(g.drawn, 60, "座 1 摸 60")
	check(g.act(1, &"discard", 60), "座 1 舍 60")
	check(g.act(0, &"pass"), "座 0 过 60")
	eq(g.drawn, 61, "座 0 摸 61")
	check(g.act(0, &"discard", 61), "座 0 舍 61")
	eq(g.sideways, [[52], []], "座 0 下一张不横")
	eq(g.rivers, [[52, 61], [60]], "牌河")
	check(g.act(1, &"pass"), "座 1 过 61")
	eq(g.drawn, 62, "座 1 摸 62")
	check(g.act(1, &"riichi", 62), "座 1 立直宣言 62")
	eq(g.sideways, [[52], [62]], "两家各自横置")
	eq(g.riichi_tile, [52, 62], "两家 riichi_tile 独立")
	eq(g.riichi_called, [false, false], "两家无被鸣标记")
	eq(g.declaring, 1, "座 1 待响应")
	eq(g.rivers, [[52, 61], [60, 62]], "牌河")
	check_view(g, "two/decl")
	check(g.act(0, &"pass"), "座 0 过座 1 宣言")
	eq(g.double_riichi, [true, false], "座 1 第二巡立直非双立直")
	eq(g.riichi, [true, true], "两家均立直")
	eq(g.first_riichi, [1, 2], "两家首次立直序号独立")
	eq(g.drawn, 63, "座 0 摸 63")
	check(g.act(0, &"discard", 63), "座 0 舍 63")
	eq(g.sideways, [[52], [62]], "座 0 下一张不横，座 1 不受影响")
	check(g.act(1, &"pass"), "座 1 过 63")
	eq(g.drawn, 64, "座 1 摸 64")
	check(g.act(1, &"discard", 64), "座 1 舍 64")
	eq(g.sideways, [[52], [62]], "座 1 下一张不横，座 0 不受影响")
	eq(g.rivers, [[52, 61, 63], [60, 62, 64]], "牌河")
	check(g.act(0, &"pass"), "座 0 过 64")
	eq(g.drawn, 65, "座 0 摸 65")
	check(g.act(0, &"discard", 65), "座 0 再舍 65")
	eq(g.sideways, [[52], [62]], "座 0 再下一张不横")
	check(g.act(1, &"pass"), "座 1 过 65")
	eq(g.drawn, 66, "座 1 摸 66")
	check(g.act(1, &"discard", 66), "座 1 再舍 66")
	eq(g.sideways, [[52], [62]], "两家各自仅一张横牌")
	eq(g.riichi_called, [false, false], "无被鸣标记")
	eq(g.riichi_tile, [52, 62], "riichi_tile 独立保持")
	eq(g.rivers, [[52, 61, 63, 65], [60, 62, 64, 66]], "两行牌河")
	eq(g.pool, 2, "两根立直棒")
	eq(g.life, [1900, 1900], "两家各扣 100cc")
	check_view(g, "two/end")


# ——— 9. 立直后荣和别家舍牌 + advance 下一局复位 ———

func riichi_ron_and_advance_reset() -> void:
	var duel := fresh_duel(19)
	var g := duel.current
	var hand1 := [4, 5, 6, 8, 9, 10, 12, 13, 14, 20, 21, 22, 68]
	set_state(g, 0, TEN13C + [52], 52, hand1, [17, 60, 61, 62, 63, 64, 65])
	check(g.act(0, &"riichi", 52), "立直荣和：宣言")
	eq(g.sideways, [[52], []], "宣言横置")
	check(g.act(1, &"pass"), "立直荣和：对家过")
	eq(g.riichi, [true, false], "立直成立")
	eq(g.double_riichi, [true, false], "双立直成立")
	eq(g.first_riichi, [1, -1], "首立直 1")
	eq(g.drawn, 17, "对家摸五万 17")
	eq(g.actor, 1, "对家行动")
	check(g.act(1, &"discard", 17), "对家舍 17")
	eq(g.phase, Round.Phase.RESPONSE, "轮到立直者响应")
	eq(g.actor, 0, "立直者响应")
	eq(g.sideways, [[52], []], "宣言未被鸣仍横置")
	eq(g.riichi_called, [false, false], "无被鸣标记")
	eq(g.riichi_tile, [52, -1], "riichi_tile=52")
	eq(g.view(0).offer.get("action"), &"ron", "立直者荣和")
	check(g.act(0, &"ron"), "宣告荣和")
	eq(g.phase, Round.Phase.END, "对局结束")
	eq(g.result.get("winner"), 0, "立直者胜")
	eq(g.result.get("action"), &"ron", "动作 ron")
	eq(g.result.get("tile"), 17, "和牌 17")
	eq(g.sideways, [[52], []], "荣和时宣言横置保留")
	eq(g.riichi_tile, [52, -1], "riichi_tile 保留")
	eq(g.riichi_called, [false, false], "无被鸣标记")
	eq(g.rivers, [[52], [17]], "牌河保留")
	eq(g.riichi, [true, false], "已成立立直保持")
	eq(g.pool, 0, "立直棒归还/支出后为 0")
	eq(g.life[0], 2000, "赢家收回立直棒后满血")
	var damage: int = g.result.get("damage", 0)
	var kept: bool = g.result.get("limit", &"") in [&"baiman", &"sanbaiman", &"yakuman"]
	eq(g.life[1], maxi(Score.KEEP, 2000 - damage) if kept else 2000 - damage, "放铳者扣伤害（役满保底）")
	var st: Dictionary = g.settlement
	eq(st.get("paid"), 100, "付出立直棒 100cc")
	eq(st.get("recovered"), 100, "回收立直棒 100cc")
	eq(st.get("outcome"), &"continue", "结算 outcome=continue")
	check_view(g, "def-ron/end")
	var old_seed := duel.round_seed
	check(duel.advance(), "next round: advance")
	eq(duel.number, 2, "advance 后局数 2")
	check(duel.round_seed != old_seed, "advance 换 seed")
	var n := duel.current
	eq(n.sideways, [[], []], "下一局复位 sideways")
	eq(n.riichi_tile, [-1, -1], "下一局复位 riichi_tile")
	eq(n.riichi_called, [false, false], "下一局复位 riichi_called")
	eq(n.rivers, [[], []], "下一局复位 rivers")
	eq(n.discards, [[], []], "下一局复位 discards")
	eq(n.riichi, [false, false], "下一局复位 riichi")
	eq(n.double_riichi, [false, false], "下一局复位 double_riichi")
	eq(n.first_riichi, [-1, -1], "下一局复位 first_riichi")
	eq(n.declaring, -1, "下一局复位 declaring")
	eq(n.phase, Round.Phase.SELECT, "下一局回到选牌")
	eq(n.view(0).sideways, [[], []], "下一局 view0.sideways 空")
	eq(n.view(1).sideways, [[], []], "下一局 view1.sideways 空")
	check_view(n, "next/round")


# ——— 10. retry 复位与同 seed 复现 ———

func run_pon_chain(g: Round) -> void:
	set_state(g, 0, TEN13A + [52], 52, PON_HAND, PON_LIVE)
	check(g.act(0, &"riichi", 52), "重放：宣言")
	var idx := find_option(g.view(1).options, &"pon")
	check(idx >= 0 and g.act(1, &"pon", idx), "重放：碰宣言牌")
	check(g.act(1, &"discard", 20), "重放：舍 20")
	check(g.act(0, &"pass"), "重放：过 20")
	check(g.act(0, &"discard", 24), "重放：舍 24（横置）")


func retry_reset_and_reproduce() -> void:
	# 同 seed 同操作可复现（两个独立 Round）。
	var r1 := fresh(31)
	run_pon_chain(r1)
	var s1 := river_snapshot(r1)
	eq(s1[0], [[24], []], "复现：链末 sideways=[24]")
	eq(s1[1], [52, -1], "复现：riichi_tile=[52,-1]")
	eq(s1[2], [false, false], "复现：riichi_called 清空")
	eq(s1[3], [[24], [20]], "复现：rivers")
	eq(s1[4], [[13, 6], [5]], "复现：discards")
	var r2 := fresh(31)
	run_pon_chain(r2)
	eq(river_snapshot(r2), s1, "同 seed 同操作可复现")
	# 从“待响应（宣言已横置）”中间态 retry。
	var duel := fresh_duel(31)
	var g := duel.current
	eq(duel.round_seed, 31, "初始 seed")
	set_state(g, 0, TEN13A + [52], 52, PON_HAND, PON_LIVE)
	check(g.act(0, &"riichi", 52), "retry 前：宣言待响应")
	eq(g.sideways, [[52], []], "retry 前已横置")
	eq(g.declaring, 0, "retry 前 declaring=0")
	duel.retry()
	var r := duel.current
	eq(duel.round_seed, 31, "retry 不换 seed")
	eq(duel.number, 1, "retry 不改局数")
	eq(r.sideways, [[], []], "待响应 retry 复位 sideways")
	eq(r.riichi_tile, [-1, -1], "待响应 retry 复位 riichi_tile")
	eq(r.riichi_called, [false, false], "待响应 retry 复位 riichi_called")
	eq(r.declaring, -1, "待响应 retry 复位 declaring")
	eq(r.rivers, [[], []], "待响应 retry 复位 rivers")
	eq(r.phase, Round.Phase.SELECT, "待响应 retry 回到选牌")
	eq(r.view(0).sideways, [[], []], "待响应 retry view0")
	eq(r.view(1).sideways, [[], []], "待响应 retry view1")
	# 从“被碰后横置 Y”中间态 retry，并重放复现。
	set_state(r, 0, TEN13A + [52], 52, PON_HAND, PON_LIVE)
	run_pon_chain(r)
	eq(r.sideways, [[24], []], "retry 前：被碰后下一张横置")
	eq(r.riichi_called, [false, false], "retry 前：标记已清")
	duel.retry()
	r = duel.current
	eq(r.sideways, [[], []], "被碰后 retry 复位 sideways")
	eq(r.riichi_tile, [-1, -1], "被碰后 retry 复位 riichi_tile")
	eq(r.riichi_called, [false, false], "被碰后 retry 复位 riichi_called")
	eq(r.rivers, [[], []], "被碰后 retry 复位 rivers")
	eq(r.discards, [[], []], "被碰后 retry 复位 discards")
	eq(r.melds, [[], []], "被碰后 retry 复位 melds")
	eq(r.life, [2000, 2000], "被碰后 retry 复位 life")
	eq(r.pool, 0, "被碰后 retry 复位 pool")
	eq(r.riichi, [false, false], "被碰后 retry 复位 riichi")
	eq(r.double_riichi, [false, false], "被碰后 retry 复位 double_riichi")
	eq(r.first_riichi, [-1, -1], "被碰后 retry 复位 first_riichi")
	run_pon_chain(r)
	eq(river_snapshot(r), s1, "retry 后同操作复现")
	# 从 END（宣言被荣和）retry。
	duel.retry()
	g = duel.current
	set_state(g, 0, TEN13A + [52], 52, RON13, [60, 61, 62, 63, 64, 65])
	check(g.act(0, &"riichi", 52), "END retry 前：宣言")
	check(g.act(1, &"ron"), "END retry 前：荣和")
	eq(g.phase, Round.Phase.END, "END retry 前：END")
	duel.retry()
	r = duel.current
	eq(r.sideways, [[], []], "END retry 复位 sideways")
	eq(r.riichi_tile, [-1, -1], "END retry 复位 riichi_tile")
	eq(r.riichi_called, [false, false], "END retry 复位 riichi_called")
	eq(r.rivers, [[], []], "END retry 复位 rivers")
	eq(r.riichi, [false, false], "END retry 复位 riichi")
	eq(r.phase, Round.Phase.SELECT, "END retry 回到选牌")
	eq(r.life, [2000, 2000], "END retry 复位 life")
	eq(r.pool, 0, "END retry 复位 pool")
	check_view(r, "end-retry")


# ——— 11. 非法/被拒动作不产生横置或副作用 ———

func rejections_no_side_effects() -> void:
	# 未听牌宣言被拒；普通舍牌不横置。
	var g := fresh(23)
	var hand := [0, 4, 8, 12, 16, 20, 24, 28, 32, 36, 40, 44, 48, 56]
	set_state(g, 0, hand, 56, JUNK13, [60, 61, 62, 63, 64, 65])
	check(not g.act(0, &"riichi", 56), "未听牌不可宣言")
	eq(g.sideways, [[], []], "被拒宣言无 sideways")
	eq(g.riichi_tile, [-1, -1], "被拒宣言无 riichi_tile")
	eq(g.riichi_called, [false, false], "被拒宣言无 riichi_called")
	eq(g.declaring, -1, "被拒宣言无 declaring")
	eq(g.rivers, [[], []], "被拒宣言不入河")
	eq(g.discards, [[], []], "被拒宣言不入 discards")
	eq(g.riichi, [false, false], "被拒宣言无 riichi")
	eq(g.phase, Round.Phase.DISCARD, "被拒后仍可出牌")
	check(g.act(0, &"discard", 56), "普通舍牌成功")
	eq(g.rivers[0], [56], "普通舍牌入河")
	eq(g.discards[0], [14], "普通舍牌入 discards")
	eq(g.sideways, [[], []], "普通舍牌不横置")
	eq(g.riichi_tile, [-1, -1], "普通舍牌无 riichi_tile")
	eq(g.riichi_called, [false, false], "普通舍牌无 riichi_called")
	eq(g.declaring, -1, "普通舍牌无 declaring")
	eq(g.view(0).sideways, [[], []], "普通舍牌 view0.sideways 空")
	eq(g.view(1).sideways, [[], []], "普通舍牌 view1.sideways 空")
	check_view(g, "normal-discard")
	# 牌墙不足 4 张不可宣言。
	g = fresh(24)
	set_state(g, 0, TEN13A + [52], 52, JUNK13, [60, 61, 62])
	check(not g.act(0, &"riichi", 52), "牌墙不足不可宣言")
	eq(g.sideways, [[], []], "牌墙不足无 sideways")
	eq(g.riichi_tile, [-1, -1], "牌墙不足无 riichi_tile")
	eq(g.declaring, -1, "牌墙不足无 declaring")
	eq(g.rivers, [[], []], "牌墙不足不入河")
	eq(g.drawn, 52, "牌墙不足不改摸牌")
	# 非行动者不可宣言。
	g = fresh(25)
	set_state(g, 0, TEN13A + [52], 52, JUNK13, [60, 61, 62, 63, 64, 65])
	check(not g.act(1, &"riichi", 52), "非行动者不可宣言")
	eq(g.sideways, [[], []], "非行动者无 sideways")
	eq(g.riichi_tile, [-1, -1], "非行动者无 riichi_tile")
	eq(g.declaring, -1, "非行动者无 declaring")
	check(not g.act(0, &"riichi", 99), "手牌外牌不可宣言")
	eq(g.sideways, [[], []], "手牌外牌无 sideways")
	eq(g.riichi_tile, [-1, -1], "手牌外牌无 riichi_tile")
	# 生命不足不可宣言。
	g = fresh(26)
	set_state(g, 0, TEN13A + [52], 52, JUNK13, [60, 61, 62, 63, 64, 65])
	g.life = [100, 2000]
	check(not g.act(0, &"riichi", 52), "生命不足不可宣言")
	eq(g.sideways, [[], []], "生命不足无 sideways")
	eq(g.riichi_tile, [-1, -1], "生命不足无 riichi_tile")
	eq(g.rivers, [[], []], "生命不足不入河")
	eq(g.drawn, 52, "生命不足不改摸牌")
	# 同一回合第二次宣言（已立直）被拒。
	g = fresh(27)
	set_state(g, 0, TEN13A + [52], 52, JUNK13, [61, 62, 63, 65, 66, 67, 69, 70, 71, 72, 73])
	check(g.act(0, &"riichi", 52), "合法宣言")
	eq(g.sideways, [[52], []], "合法宣言横置")
	check(not g.act(0, &"riichi", 52), "响应阶段不可再宣言")
	eq(g.sideways, [[52], []], "再次宣言不重复追加")
	eq(g.riichi_tile, [52, -1], "再次宣言不改 riichi_tile")


# ——— 12. 无立直时旧行为不变：字段恒空、旧动作/键集合不变、牌河与舍牌一致 ———

func play_no_riichi(g: Round, seat: int) -> void:
	var own := g.view(seat)
	if own.can_select:
		for i in 4:
			g.act(seat, &"toggle", Opponent.choose(g.view(seat)))
		check(g.act(seat, &"confirm"), "无立直策略：封存")
	elif own.offer.has("action"):
		check(g.act(seat, own.offer.action), "无立直策略：和牌")
	elif not own.options.is_empty():
		var index := 0
		for i in own.options.size():
			if own.options[i].action in [&"kan", &"ankan", &"kakan"]:
				index = i
				break
		check(g.act(seat, own.options[index].action, index), "无立直策略：鸣/杠")
	elif own.can_pass:
		check(g.act(seat, &"pass"), "无立直策略：过")
	elif own.can_discard:
		check(g.act(seat, &"discard", Opponent.choose(own)), "无立直策略：舍牌")


func check_no_riichi(g: Round, tag: String) -> void:
	eq(g.sideways, [[], []], tag + " sideways 恒空")
	eq(g.riichi_tile, [-1, -1], tag + " riichi_tile 恒空")
	eq(g.riichi_called, [false, false], tag + " riichi_called 恒空")
	for seat in 2:
		var v := g.view(seat)
		eq(v.sideways, [[], []], tag + " view%d.sideways 空" % seat)
		check(not v.has("riichi_tile") and not v.has("riichi_called"), tag + " view%d 无内部字段" % seat)


func no_riichi_round(seed: int, acc: Dictionary) -> void:
	var g := fresh(seed)
	check_view(g, "无立直 seed=%d 初始" % seed)
	for s in 2:
		play_no_riichi(g, s)
		check_no_riichi(g, "无立直 seed=%d 选牌" % seed)
	var steps := 0
	while g.phase != Round.Phase.END and steps < 1500:
		steps += 1
		check_no_riichi(g, "无立直 seed=%d step=%d" % [seed, steps])
		check(g.actor >= 0 and g.actor <= 1, "无立直 seed=%d 有行动者" % seed)
		play_no_riichi(g, g.actor)
	check(g.phase == Round.Phase.END, "无立直 seed=%d 对局结束" % seed)
	eq(g.history.filter(func(e): return e[0] == &"riichi").size(), 0, "无立直 seed=%d history 无 riichi" % seed)
	eq(g.riichi, [false, false], "无立直 seed=%d riichi 恒 false" % seed)
	eq(g.double_riichi, [false, false], "无立直 seed=%d double_riichi 恒 false" % seed)
	eq(g.first_riichi, [-1, -1], "无立直 seed=%d first_riichi 恒 -1" % seed)
	check_no_riichi(g, "无立直 seed=%d END" % seed)
	check_view(g, "无立直 seed=%d END" % seed)
	# 旧动作集合不变。
	for e in g.history:
		check(e[0] in OLD_ACTIONS, "无立直 seed=%d 旧动作集合: %s" % [seed, str(e[0])])
	# 牌河是舍牌的子序列（被鸣走的牌才少；无立直不产生横置）。
	check(is_subsequence(g.rivers[0], g.discards[0]), "无立直 seed=%d 座 0 牌河⊆舍牌" % seed)
	check(is_subsequence(g.rivers[1], g.discards[1]), "无立直 seed=%d 座 1 牌河⊆舍牌" % seed)
	for seat in 2:
		check(g.rivers[seat].size() <= g.discards[seat].size(), "无立直 seed=%d 座 %d 牌河长度" % [seed, seat])
	# 统计覆盖。
	acc["rounds"] += 1
	acc["steps"] += steps
	if g.result.is_empty():
		acc["draws"] += 1
	else:
		acc["wins"] += 1
	for e in g.history:
		if e[0] in [&"chi", &"pon", &"kan", &"ankan", &"kakan"]:
			acc["calls"] += 1


func no_riichi_unchanged() -> void:
	var acc := {"rounds": 0, "steps": 0, "wins": 0, "draws": 0, "calls": 0}
	for seed in range(24):
		no_riichi_round(seed, acc)
	eq(acc["rounds"], 24, "无立直覆盖 24 局")
	check(acc["wins"] >= 1 and acc["draws"] >= 1, "无立直覆盖和牌与流局 wins=%d draws=%d" % [acc["wins"], acc["draws"]])
	check(acc["calls"] >= 10, "无立直覆盖鸣牌 calls=%d" % acc["calls"])
	print("no-riichi rounds=%d steps=%d wins=%d draws=%d calls=%d" % [acc["rounds"], acc["steps"], acc["wins"], acc["draws"], acc["calls"]])


# ——— 13. AI 实局不变量对拍（独立参照模型） ———

func compare_state(g: Round, m: RiverModel, tag: String, with_view: bool) -> void:
	eq(g.rivers, m.rivers, tag + " rivers")
	eq(g.riichi_tile, m.riichi_tile, tag + " riichi_tile")
	eq(g.riichi_called, m.riichi_called, tag + " riichi_called")
	eq(g.declaring, m.pending, tag + " declaring")
	eq(g.riichi, m.riichi, tag + " riichi")
	eq(g.double_riichi, m.double_riichi, tag + " double_riichi")
	eq(g.first_riichi, m.first_riichi, tag + " first_riichi")
	eq(g.phase == Round.Phase.END, m.ended, tag + " ended")
	if g.phase == Round.Phase.END and m.ron_decl >= 0:
		var d: int = m.ron_decl
		var decl_side: Array = g.sideways[d]
		var model_side: Array = m.sideways[d]
		check(decl_side == model_side or decl_side.is_empty(), tag + " 宣言被荣和 sideways 允许保留或清空")
		eq(g.sideways[1 - d], m.sideways[1 - d], tag + " 另一家 sideways")
	else:
		eq(g.sideways, m.sideways, tag + " sideways")
	check(g.sideways[0].size() <= 1 and g.sideways[1].size() <= 1, tag + " 每座至多一张横牌")
	if with_view:
		var v0 := g.view(0)
		var v1 := g.view(1)
		eq(v0.sideways, g.sideways, tag + " view0.sideways 公开一致")
		eq(v1.sideways, g.sideways, tag + " view1.sideways 公开一致")
		eq(v0.rivers, g.rivers, tag + " view0.rivers")
		check(not v0.has("riichi_tile") and not v0.has("riichi_called"), tag + " view0 不泄漏内部字段")
		check(not v1.has("riichi_tile") and not v1.has("riichi_called"), tag + " view1 不泄漏内部字段")
		eq(v0.sideways, v1.sideways, tag + " 两座位 view.sideways 相同")


func apply_events(g: Round, m: RiverModel, seen: int, value: int, number: int, counter: Dictionary) -> int:
	var start := seen
	for i in range(seen, g.history.size()):
		var ev: Array = g.history[i]
		m.apply(ev)
	if g.history.size() == start:
		check(false, "sweep 无新事件 m=%d r=%d" % [value, number])
		return seen
	var last: int = g.history.size() - 1
	var action: StringName = g.history[last][0]
	# 事件流对拍在“一次 act 结束”处进行（同一次 act 可追加 pass+draw / pass+exhaustive_draw 等）。
	var with_view: bool = not (action in [&"toggle", &"sort", &"item"])
	counter["events"] += g.history.size() - start
	if with_view:
		counter["view_events"] += 1
	compare_state(g, m, "m=%d r=%d #%d %s" % [value, number, last, str(action)], with_view)
	return g.history.size()


func sweep_ai_matches() -> void:
	var matches := 48
	var total := {"decl": 0, "called_x": 0, "called_y": 0, "ron_decl": 0, "double": 0, "both": 0}
	var counter := {"events": 0, "view_events": 0}
	var rounds := 0
	for value in range(matches):
		var duel := Duel.new(value)
		var m := RiverModel.new()
		while true:
			var g: Round = duel.current
			rounds += 1
			var seen := 0
			# 选牌阶段。
			for s in 2:
				Opponent.play(g, s)
				seen = apply_events(g, m, seen, value, duel.number, counter)
			# 对局阶段：每次 Opponent.play（一次 act）后对拍。
			var guard := 0
			while g.phase != Round.Phase.END and guard < 900:
				guard += 1
				if g.actor < 0:
					check(false, "sweep actor<0 m=%d r=%d phase=%d" % [value, duel.number, g.phase])
					break
				Opponent.play(g, g.actor)
				seen = apply_events(g, m, seen, value, duel.number, counter)
			check(g.phase == Round.Phase.END, "sweep 对局结束 m=%d r=%d" % [value, duel.number])
			for key in m.stats:
				total[key] += int(m.stats[key])
			if g.phase != Round.Phase.END:
				break
			if not duel.advance():
				break
	print("rivers sweep: matches=%d rounds=%d events=%d view_events=%d decl=%d called_x=%d called_y=%d ron_decl=%d double=%d both=%d" % [
		matches, rounds, counter["events"], counter["view_events"], total["decl"], total["called_x"],
		total["called_y"], total["ron_decl"], total["double"], total["both"]])
	var events: int = counter["events"]
	check(events > 5000, "sweep 事件量覆盖 events=%d" % events)
	check(total["decl"] >= 20, "sweep 立直覆盖 decl=%d" % total["decl"])
	check(total["called_x"] >= 3, "sweep 宣言牌被鸣覆盖 called_x=%d" % total["called_x"])
	check(total["double"] >= 3, "sweep 双立直覆盖 double=%d" % total["double"])
	check(total["both"] >= 5, "sweep 两家同时横置覆盖 both=%d" % total["both"])
	check(total["ron_decl"] >= 1, "sweep 宣言被荣和覆盖 ron_decl=%d" % total["ron_decl"])
	check(total["called_y"] >= 1, "sweep 横置下一张被鸣覆盖 called_y=%d" % total["called_y"])


func _init() -> void:
	fixtures_sanity()
	uncalled_keeps_x()
	called_pon_chain()
	called_chi_chain()
	called_kan_chain()
	uncalled_then_next_called()
	declaration_ron_ended()
	double_riichi()
	two_seats_independent()
	riichi_ron_and_advance_reset()
	retry_reset_and_reproduce()
	rejections_no_side_effects()
	no_riichi_unchanged()
	sweep_ai_matches()
	print("rivers checks=", checks, " failures=", failures)
	quit(int(failures > 0))
