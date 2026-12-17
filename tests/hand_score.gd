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
	var expected := [0, 1, 2, 3, 4, 5, 6, 6, 8, 8, 8, 10, 10, 12, 12]
	for han in expected.size():
		check(Score.damage(han, 0, false) == expected[han], "伤害 %d 番" % han)
	check(Score.damage(0, 13, true) == 0, "仅宝牌不可和")
	check(Score.damage(1, 7, true) == 9, "先合计再加庄家伤害")
	check(Score.damage(0, 0, true, true) == 13, "庄家役满")
	print("Hand and damage failures: ", failures)
	quit(int(failures > 0))
