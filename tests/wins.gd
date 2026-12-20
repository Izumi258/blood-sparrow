extends SceneTree

const Round = preload("res://rules/round.gd")
const Opponent = preload("res://rules/opponent.gd")
const WHITE = [8, 12, 16, 20, 24, 28, 48, 52, 56, 68, 72, 76, 96]
const BOTH = [12, 16, 44, 48, 52, 56, 60, 64, 68, 72, 76, 88, 89]
var failures := 0


func check(ok: bool, title: String) -> void:
	if not ok:
		failures += 1
		push_error(title)


func response(hand: Array, id: int) -> Round:
	var g := Round.new(2)
	g.actor = 0
	g.phase = Round.Phase.RESPONSE
	g.hands[0] = hand.duplicate()
	g.rivers[1] = [id]
	g.last_discard = id
	g.wall.dead[4] = 21
	g.wall.dead[5] = 22
	return g


func draw(hand: Array, id: int) -> Round:
	var g := response(hand, id)
	g.phase = Round.Phase.DISCARD
	g.hands[0].append(id)
	g.rivers[1].clear()
	g.drawn = id
	return g


func robbery() -> Round:
	var g := response(BOTH, 40)
	g.phase = Round.Phase.DISCARD
	g.actor = 1
	g.melds[1] = [{"action": &"pon", "tiles": [9, 10, 11], "claimed": 9}]
	g.hands[1] = [0, 4, 25, 29, 33, 37, 41, 80, 84, 20, 8]
	g.drawn = 8
	g.wall.dead[0] = 99
	check(g.act(1, &"kakan", 0), "宣告加杠")
	return g


func shapes() -> void:
	var g := response(WHITE, 97)
	check(g.view(0).offer.reason == "无役" and not g.act(0, &"ron"), "单骑白有赤五和宝牌仍无役")
	g.last_normal = true
	check(g.act(0, &"ron") and g.result.yaku.has("河底捞鱼"), "末巡河底")
	check(g.result.red == 1 and g.result.dora == 1 and g.result.ura == 0, "赤五和宝牌分开")
	g = draw(WHITE, 97)
	g.last_normal = true
	check(g.act(0, &"tsumo") and g.result.yaku.has("海底摸月"), "海底自摸")
	check(g.result.yaku.has("门前清自摸和") and not g.act(0, &"tsumo"), "门清自摸且不可重复")
	g = draw(WHITE, 97)
	g.rinshan = true
	g.wall.live.clear()
	check(g.act(0, &"tsumo") and g.result.yaku.has("岭上开花") and not g.result.yaku.has("海底摸月"), "岭上不叠海底")
	g = response(BOTH, 8)
	check(g.view(1).offer.is_empty() and g.act(0, &"ron") and g.result.yaku.has("平和"), "两面平和与视图隔离")
	g = response([8, 12] + BOTH.slice(2), 16)
	check(not g.act(0, &"ron"), "边张非平和")
	g = response([8, 16] + BOTH.slice(2), 12)
	check(not g.act(0, &"ron"), "嵌张非平和")
	g = response([8, 9, 12, 13, 16, 17, 20, 21, 24, 25, 28, 29, 32], 33)
	check(g.act(0, &"ron") and g.result.yaku.has("清一色")
		and (g.result.yaku.has("二杯口") or g.result.yaku.has("七对子")), "七对与一般形择优")
	g = response([8, 9, 12, 13, 16, 17, 44, 48, 52, 56, 60, 64, 96], 97)
	check(g.act(0, &"ron") and g.result.yaku.has("一杯口"), "一杯口")
	g = response([0, 1, 4, 5, 8, 9, 44, 45, 80, 81, 96, 97, 104], 105)
	check(g.act(0, &"ron") and g.result.base == 4 and g.result.fu == 25
		and g.result.yaku.has("七对子") and g.result.yaku.has("混老头"), "七对子与混老头")
	g = response([0, 4, 8, 40, 44, 76, 80, 84, 88, 92, 96, 100, 104], 105)
	check(g.act(0, &"ron") and g.result.yakuman and g.result.damage == g.result.points / 10, "庄家国士")
	g = response([8, 9, 10, 12, 13, 14, 96, 97, 98, 32], 33)
	g.melds[0] = [{"action": &"pon", "tiles": [80, 81, 82]}]
	check(g.act(0, &"ron") and g.result.base == 9, "连风东两番、白、对对和、三暗刻与副露混一色")
	g = response([12, 16, 20, 24, 28, 32, 21, 25, 29, 36], 37)
	g.melds[0] = [{"action": &"chi", "tiles": [13, 17, 22]}]
	check(g.act(0, &"ron") and g.result.base == 6, "食断与副露清一色降番")
	g = draw([8, 12, 16, 20, 24, 28, 48, 52, 56, 96], 97)
	g.melds[0] = [{"action": &"ankan", "tiles": [88, 89, 90, 91]}]
	check(g.act(0, &"tsumo") and g.result.yaku.has("门前清自摸和"), "暗杠仍门清")


func yakuman_shapes() -> void:
	var g := response([96,97,98,100,101,102,104,105,106,8,12,16,24],25)
	g.riichi[0] = true
	check(g.act(0, &"ron") and g.result.yaku == {"大三元":13} and g.result.han == 13
		and g.result.red + g.result.dora + g.result.ura == 0, "大三元不叠立直、赤五和表里宝牌")
	var triplets := [8,9,10,16,17,18,32,33,34,48,49,80,81]
	g = response(triplets,50)
	check(g.act(0, &"ron") and not g.result.yakuman, "荣和补刻不计四暗刻")
	g = draw(triplets,50)
	check(g.act(0, &"tsumo") and g.result.yaku.has("四暗刻"), "双碰自摸四暗刻")
	g = response([8,9,10,16,17,18,32,33,34,80],81)
	g.melds[0] = [{"action":&"ankan", "tiles":[48,49,50,51]}]
	check(g.act(0, &"ron") and g.result.yaku.has("四暗刻"), "暗杠单骑荣和四暗刻")
	g = response([80,81,82,84,85,86,88,89,90,8,12,16,92],93)
	check(g.act(0, &"ron") and g.result.yaku == {"小四喜":13}, "三风刻加风雀头")
	g = response([80,81,82,84,85,86,88,89,90,92,93,94,96],97)
	check(g.act(0, &"ron") and g.result.yaku == {"大四喜":13,"四暗刻":13,"字一色":13}
		and g.result.yakuman_count == 3 and g.result.points == 144000, "复合役满按三倍役满计点")
	g = response([80,81,84,85,88,89,92,93,96,97,100,101,104],105)
	check(g.act(0, &"ron") and g.result.yaku == {"字一色":13}, "七对字一色")
	g = response([0,1,2,4,5,6,8,9,10,40,41,42,44],45)
	check(g.act(0, &"ron") and g.result.yaku.has("清老头"), "清老头")
	g = response([48,52,56,64,65,66,72,73,74,100],101)
	g.melds[0] = [{"action":&"chi", "tiles":[49,53,57]}]
	check(g.act(0, &"ron") and g.result.yaku.has("绿一色"), "副露绿一色")
	for offset in [0,36]:
		var hand := [8,9,10,12,16,20,24,28,32,36,40,41,42].map(func(id): return id+offset)
		g = response(hand,25+offset)
		check(g.act(0, &"ron") and g.result.yaku == {"九莲宝灯":13}, "筒索九莲宝灯")
	g = response([8,9,10,12,16,20,24,28,32,36,37,40,41],38)
	check(g.act(0, &"ron") and not g.result.yakuman, "缺九刻的清一色不是九莲")
	g = response([80],81)
	g.melds[0] = [{"action":&"kan", "tiles":[8,9,10,11]}, {"action":&"ankan", "tiles":[12,13,14,15]},
		{"action":&"kakan", "tiles":[16,17,18,19]}, {"action":&"kan", "tiles":[20,21,22,23]}]
	check(g.act(0, &"ron") and g.result.yaku == {"四杠子":13}, "明暗加杠合计四杠子")


func furiten() -> void:
	var g := robbery()
	var before := g.wall.live.duplicate()
	check(not g.act(0, &"ron") and g.act(0, &"chankan"), "抢杠专用动作")
	check(g.result.yaku.has("抢杠") and g.wall.kans == 0 and before == g.wall.live, "抢杠不补摸")
	check(g.melds[1][0].action == &"pon" and not g.act(0, &"pass"), "抢杠保留原碰")
	g = robbery()
	g.discards[0] = [5]
	check(g.view(0).offer.reason == "舍牌振听" and not g.act(0, &"chankan"), "打过四筒也不能抢一筒")
	g = robbery()
	check(g.act(0, &"pass") and g.wall.kans == 1 and g.drawn == 99, "放过加杠")
	check(g.act(1, &"discard", 20) and g.view(0).offer.reason == "同巡振听", "见逃到本人下次摸牌")
	check(not g.act(0, &"ron") and g.act(0, &"pass") and not g.missed[0], "摸牌解除同巡振听")
	g = draw(BOTH, 20)
	g.discards[0] = [2]
	g.missed[0] = true
	check(g.act(0, &"tsumo"), "振听可自摸")
	g = response(BOTH, 8)
	g.sealed[0] = [21, 22, 23, 92]
	check(g.act(0, &"ron"), "封存不振听")
	g = draw(BOTH, 20)
	g.hands[1] = [21, 22, 8]
	check(g.act(0, &"discard", 20) and g.act(1, &"pon", 0), "对手碰走四筒")
	check(g.rivers[0].is_empty() and g.act(1, &"discard", 8) and not g.act(0, &"ron"), "被碰走的舍牌仍振听")
	g = response(BOTH, 8)
	g.riichi[0] = true
	g.wall.live[0] = 92
	g.hands[1] = [20]
	check(g.act(0, &"pass") and g.missed[0] and not g.act(0, &"discard", 12), "立直见逃、强制摸切")
	g.act(0, &"discard", 92)
	g.act(1, &"pass")
	g.act(1, &"discard", 20)
	check(g.view(0).offer.reason == "立直后见逃振听" and not g.act(0, &"ron"), "跨巡立直振听")


func declarations() -> void:
	var g := draw(WHITE, 80)
	g.life[0] = 100
	check(not g.act(0, &"riichi", 80), "生命不足")
	g.life[0] = 200
	g.wall.live = [84, 85, 86]
	check(not g.act(0, &"riichi", 80), "不足四张")
	g.wall.live.append(87)
	g.hands[1] = [97]
	check(g.act(0, &"riichi", 80) and g.pool == 0, "宣告等待响应")
	check(g.act(1, &"pass") and g.pool == 1 and g.life[0] == 100, "通过后扣注")
	g.act(1, &"discard", 97)
	check(g.view(0).offer.ura == 0 and g.act(0, &"ron"), "和牌前隐藏里宝")
	check(g.result.base == 3 and g.result.ura == 1 and g.result.yaku.has("一发"), "双立直一发里宝")
	check(g.result.yaku.get("双立直") == 2 and not g.result.yaku.has("立直"), "首舍双立直不叠普通立直")
	g = draw(WHITE, 21)
	g.hands[1] = BOTH.duplicate()
	check(g.act(0, &"riichi", 21) and g.act(1, &"ron") and g.pool == 0, "宣告被荣和不扣注")
	g = draw(WHITE, 80)
	g.hands[1] = [81, 82, 84]
	g.act(0, &"riichi", 80)
	check(g.act(1, &"pon", 0) and g.riichi[0] and not g.ippatsu[0], "鸣牌打断一发")
	check(g.double_riichi[0], "宣告牌被碰不取消双立直")
	g = draw(WHITE, 80)
	g.discards[1] = [21]
	check(g.act(0, &"riichi", 80) and g.act(1, &"pass") and g.double_riichi[0], "对手已舍牌仍可首舍双立直")
	g = draw(WHITE, 80)
	g.discards[0] = [21]
	g.hands[1] = [97]
	g.act(0, &"riichi", 80)
	g.act(1, &"pass")
	g.act(1, &"discard", 97)
	check(g.act(0, &"ron") and g.result.yaku.get("立直") == 1 and not g.double_riichi[0], "后续巡只计普通立直")
	for action in [&"chi", &"pon", &"ankan", &"kan", &"kakan"]:
		g = draw(WHITE, 80)
		g.melds[1] = [{"action": action, "tiles": [84, 85, 86]}]
		check(g.act(0, &"riichi", 80) and g.act(1, &"pass") and not g.double_riichi[0], "鸣牌后不能双立直")
	g = draw([8, 12, 16, 20, 24, 28, 48, 52, 56, 96], 80)
	g.melds[0] = [{"action": &"ankan", "tiles": [88, 89, 90, 91]}]
	check(g.act(0, &"riichi", 80) and g.act(1, &"pass") and not g.double_riichi[0], "本人暗杠后只计普通立直")
	g = draw([80, 81, 82, 8, 12, 16, 20, 24, 28, 48, 52, 56, 96], 83)
	g.riichi[0] = true
	check(g.act(0, &"ankan", 0), "立直后不改形的暗杠")
	g = draw([8, 9, 10, 12, 13, 14, 16, 17, 18, 44, 48, 52, 96], 11)
	g.riichi[0] = true
	check(not g.act(0, &"ankan", 0), "立直暗杠不能破坏另一拆法")
	g = response(BOTH, 8)
	g.actor = 1
	g.hands[1] = BOTH.duplicate()
	Opponent.play(g)
	check(g.result.action == &"ron", "AI 优先和牌")


func _init() -> void:
	shapes()
	yakuman_shapes()
	furiten()
	declarations()
	print("Win tests failures: ", failures)
	quit(int(failures > 0))
