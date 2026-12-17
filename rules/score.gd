extends RefCounted


const MAX_LIFE = 12


# life 已扣除通过的立直注。返回本局结算快照，不修改输入。
# guard 为护身符抵消的伤害（0 或 2）；result.damage 保持原始伤害，damage 为抵消后的有效伤害。
static func settle(life: Array, pool: int, dealer: int, result: Dictionary, tenpai: Array, guard := 0) -> Dictionary:
	var after := life.duplicate()
	var paid := 0
	var recovered := 0
	var next_dealer := dealer
	var raw_damage := 0
	var damage := 0
	var used := 0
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
		raw_damage = result.damage
		used = maxi(0, guard)
		damage = maxi(0, raw_damage - used)
		after[1 - winner] = maxi(0, life[1 - winner] - damage)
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
		"paid": paid, "recovered": recovered, "next_dealer": next_dealer, "outcome": outcome,
		"raw_damage": raw_damage, "damage": damage, "guard": used}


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
