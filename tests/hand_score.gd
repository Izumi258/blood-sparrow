extends SceneTree

const Hand = preload("res://rules/hand.gd")
const Score = preload("res://rules/score.gd")
var failures := 0


func check(ok: bool, description: String) -> void:
	if not ok:
		failures += 1
		push_error(description)


func _init() -> void:
	# 规划中的单骑白，最后一张是对手打出的白。
	var example := [8, 12, 16, 20, 24, 28, 48, 52, 56, 68, 72, 76, 96]
	check(not Hand.complete(example), "十三张未成和")
	check(Hand.tenpai(example), "单骑白听牌")
	check(not Hand.tenpai([0, 4, 8, 16, 24, 32, 40, 44, 52, 60, 68, 76, 80]), "散牌未听")
	var wins := []
	for id in 108:
		if Hand.complete(example + [id]):
			wins.append(id)
	check(wins == [97, 98, 99], "只等白，实际可见余量另扣封存")
	check(not Hand.complete(example + [96]), "同一实体不能出现两次")
	check(Hand.complete([0, 1, 4, 5, 8, 9, 44, 45, 80, 81, 96, 97, 104, 105]), "七对")
	check(not Hand.complete([0, 1, 2, 3, 8, 9, 44, 45, 80, 81, 96, 97, 104, 105]), "四张非两对")
	var orphans := [0, 4, 8, 40, 44, 76, 80, 84, 88, 92, 96, 100, 104, 105]
	check(Hand.complete(orphans), "国士")
	check(Hand.waits(orphans.slice(0, 13)) == Hand.ORPHANS, "国士十三面仅听幺九")
	check(not Hand.complete(orphans.slice(0, 13) + [12]), "国士必须有雀头")
	orphans[0] = 12
	check(not Hand.complete(orphans), "缺一万")
	check(Hand.complete([80, 81, 82, 96, 97], 3), "副露后刻子与雀头")
	check(not Hand.complete([36, 40, 44, 96, 97], 3), "筒索不相连")
	check(not Hand.complete([0, 4, 8, 96, 97], 3), "万子无顺子")
	check(not Hand.complete([80, 84, 88, 96, 97], 3), "字牌无顺子")
	# 符×2^(2+番) 的基本点，支付时向上取整到 100 点；每 10 点抽 1cc。
	check(Score.points(30, 1, false, false) == 1000 and Score.cc(1000) == 100, "1 番 30 符闲家荣和")
	check(Score.points(30, 2, false, false) == 2000 and Score.cc(2000) == 200, "2 番 30 符")
	check(Score.points(30, 3, false, false) == 3900 and Score.cc(3900) == 390, "3 番 30 符")
	check(Score.points(40, 3, false, true) == 2600 and Score.cc(2600) == 260, "自摸由对手付 ×2")
	check(Score.points(40, 3, true, false) == 7700, "庄家荣和 ×6")
	check(Score.points(40, 4, false, false) == 8000, "4 番 40 符满贯封顶")
	check(Score.points(20, 2, false, true) == 700, "平和自摸 20 符")
	check(Score.points(25, 2, false, false) == 1600, "七对子 25 符")
	check(Score.points(30, 0, false, false) == 0, "无役不计点")
	check(Score.points(0, 13, false, false) == 32000 and Score.cc(32000) == 3200, "闲家役满荣和")
	check(Score.points(0, 13, true, true) == 16000, "庄家役满自摸")
	check(Score.points(0, 13, false, false, 2) == 64000, "两倍役满叠加点数")
	check(Score.limit_name(30, 4) == &"" and Score.limit_name(40, 4) == &"mangan", "满贯边界")
	check(Score.limit_name(30, 5) == &"mangan" and Score.limit_name(30, 6) == &"haneman", "跳满")
	check(Score.limit_name(30, 8) == &"baiman" and Score.limit_name(30, 11) == &"sanbaiman", "倍满与三倍满")
	check(Score.limit_name(30, 13) == &"yakuman", "累计役满")
	# 倍满以上保底：已抽 1200cc 时，1800cc 的倍满只抽到剩 100cc。
	var cap := Score.settle([2000, 800], 0, 0,
		{"winner": 0, "damage": 1800, "limit": &"baiman"}, [])
	check(cap.damage == 700 and cap.after == [2000, 100], "倍满保底 100cc")
	var plain := Score.settle([2000, 800], 0, 0,
		{"winner": 0, "damage": 800, "limit": &""}, [])
	check(plain.damage == 800 and plain.after == [2000, 0], "满贯以下不保底")
	print("Hand and damage failures: ", failures)
	quit(int(failures > 0))
