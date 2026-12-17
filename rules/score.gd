extends RefCounted


const MAX_LIFE = 12


# life 已扣除通过的立直注。返回本局结算快照，不修改输入。
static func settle(life: Array, pool: int, dealer: int, result: Dictionary, tenpai: Array) -> Dictionary:
	var after := life.duplicate()
	var paid := 0
	var recovered := 0
	var next_dealer := dealer
	if result.is_empty():
		var penalty := 1 if tenpai[0] == tenpai[1] else 2
		for seat in 2:
			if not tenpai[seat]:
				after[seat] = maxi(0, life[seat] - penalty)
		if not tenpai[dealer]:
			next_dealer = 1 - dealer
	else:
		var winner: int = result.winner
		next_dealer = winner
		after[1 - winner] = maxi(0, life[1 - winner] - result.damage)
		paid = pool
		recovered = mini(pool, MAX_LIFE - life[winner])
		after[winner] += recovered
	var outcome := &"continue"
	if after[0] == 0 and after[1] == 0:
		outcome = &"tie"
	elif after[0] == 0:
		outcome = &"loss"
	elif after[1] == 0:
		outcome = &"win"
	return {"before": life.duplicate(), "after": after, "pool": pool - paid,
		"paid": paid, "recovered": recovered, "next_dealer": next_dealer, "outcome": outcome}


# 返回 0 表示无有效得分，不能据此结算。
static func damage(yaku_han: int, bonus_han: int, dealer: bool, yakuman := false) -> int:
	if bonus_han < 0 or yaku_han < 0 or (not yakuman and yaku_han == 0):
		return 0
	var han := yaku_han + bonus_han
	var base := han
	if yakuman or han >= 13:
		base = 12
	elif han >= 11:
		base = 10
	elif han >= 8:
		base = 8
	elif han >= 6:
		base = 6
	return base + int(dealer)
