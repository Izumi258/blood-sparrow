extends RefCounted

# 生命以 cc 计：满血 2000cc，抽干出局。和牌点数每 1000 点抽 100cc（10 点 = 1cc）。
const MAX_LIFE = 2000
const POINTS_PER_CC = 10
const STICK = 100            # 立直注：1000 点
const MIN_DECLARE = 200      # 至少留 100cc 才可宣告立直
const KEEP = 100             # 倍满以上保底剩余
const PENALTY = 100          # 流局未听罚 100cc
const PENALTY_OPEN = 200     # 独自未听罚 200cc
const LIMITS := {&"mangan": 2000, &"haneman": 3000, &"baiman": 4000, &"sanbaiman": 6000,
	&"yakuman": 8000}

# life 已扣除通过的立直注。返回本局结算快照，不修改输入。
# guard 为护身符抵消的 cc；result.damage 保持原始伤害，damage 为抵消并封顶后的有效伤害。
static func settle(life: Array, pool: int, dealer: int, result: Dictionary, tenpai: Array, guard := 0) -> Dictionary:
	var after := life.duplicate()
	var sticks := 0
	var paid := 0
	var recovered := 0
	var next_dealer := dealer
	var raw_damage := 0
	var damage := 0
	var used := 0
	if result.is_empty():
		var penalty := PENALTY if tenpai[0] == tenpai[1] else PENALTY_OPEN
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
		# 倍满、三倍满、役满无论多大都留 KEEP cc，避免一发直接抽干。
		if result.get("limit", &"") in [&"baiman", &"sanbaiman", &"yakuman"]:
			damage = mini(damage, maxi(0, life[1 - winner] - KEEP))
		after[1 - winner] = maxi(0, life[1 - winner] - damage)
		sticks = pool
		paid = sticks * STICK
		recovered = mini(paid, MAX_LIFE - life[winner])
		after[winner] += recovered
	var outcome := &"continue"
	if after[0] == 0 and after[1] == 0:
		outcome = &"tie"
	elif after[0] == 0:
		outcome = &"loss"
	elif after[1] == 0:
		outcome = &"win"
	return {"before": life.duplicate(), "after": after, "pool": pool - sticks,
		"paid": paid, "recovered": recovered, "next_dealer": next_dealer, "outcome": outcome,
		"raw_damage": raw_damage, "damage": damage, "guard": used}


# 符与番换算成基本点，役满按本数叠加。不足满贯的牌按符数×2^(2+番)。
static func base_points(fu: int, han: int, yakuman := 0) -> int:
	if yakuman > 0:
		return LIMITS[&"yakuman"] * yakuman
	if han >= 13:
		return LIMITS[&"yakuman"]
	if han >= 11:
		return LIMITS[&"sanbaiman"]
	if han >= 8:
		return LIMITS[&"baiman"]
	if han >= 6:
		return LIMITS[&"haneman"]
	if han >= 5 or (han == 4 and fu >= 40) or (han == 3 and fu >= 70):
		return LIMITS[&"mangan"]
	return mini(LIMITS[&"mangan"], fu * (1 << (2 + han)))


static func limit_name(fu: int, han: int, yakuman := 0) -> StringName:
	if yakuman > 0 or han >= 13:
		return &"yakuman"
	if han >= 11:
		return &"sanbaiman"
	if han >= 8:
		return &"baiman"
	if han >= 6:
		return &"haneman"
	if han >= 5 or (han == 4 and fu >= 40) or (han == 3 and fu >= 70):
		return &"mangan"
	return &""


# 庄家荣和 ×6、闲家荣和 ×4；双人对局的自摸由对手承担 ×2，向上取整到 100 点。
static func points(fu: int, han: int, dealer: bool, tsumo: bool, yakuman := 0) -> int:
	if han <= 0 and yakuman <= 0:
		return 0
	var base := base_points(fu, han, yakuman)
	var value := base * 2 if tsumo else base * (6 if dealer else 4)
	return ceili(value / 100.0) * 100


static func cc(value: int) -> int:
	return ceili(value / float(POINTS_PER_CC)) if value > 0 else 0
