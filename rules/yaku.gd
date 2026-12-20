extends RefCounted

const Hand = preload("res://rules/hand.gd")
const Tiles = preload("res://rules/tiles.gd")
const Score = preload("res://rules/score.gd")


static func closed(melds: Array) -> bool:
	return melds.all(func(m): return m.action == &"ankan")


static func _two_sided(start: int, win: int) -> bool:
	var rank := (start - 2) % 9 + 1
	return (win == start and rank != 7) or (win == start + 2 and rank != 1)


# 面子型役种。日麻副露按组传入，和牌张只影响平和与符数。
static func _shape(form: Dictionary, melds: Array, win: int, dealer: bool, tsumo: bool) -> Dictionary:
	var y := {}
	if form.get("special", "") == "七对子":
		y["七对子"] = 2
		return y
	if form.get("special", "") != "":
		return y
	var seat := 20 if dealer else 21
	var menzen := closed(melds)
	var sets: Array = form.sets.duplicate()
	var runs: Array = form.runs.duplicate()
	for m in melds:
		if m.action == &"chi":
			runs.append(m.tiles[0] >> 2)
		else:
			sets.append(m.tiles[0] >> 2)
	for kind in sets:
		if kind == 20:
			y["场风东"] = 1
		if kind == seat:
			y["自风" + Tiles.FACES[kind]] = 1
		if kind >= 24:
			y["役牌" + Tiles.FACES[kind]] = 1
	if sets.size() == 4:
		y["对对和"] = 2
	# 三暗刻：荣和补成的刻子不算暗刻，四暗刻由役满处理。
	# 和牌张同时能并入顺子时，按保留暗刻的拆法计。
	var in_run: bool = form.runs.any(func(start): return win >= start and win <= start + 2)
	var dark := 0
	for kind in form.sets:
		if kind != win or tsumo or in_run:
			dark += 1
	for m in melds:
		if m.action == &"ankan":
			dark += 1
	if dark == 3:
		y["三暗刻"] = 2
	if menzen and runs.size() == 4 and form.pair < 24 and form.pair != 20 and form.pair != seat:
		if runs.any(func(start): return _two_sided(start, win)):
			y["平和"] = 1
	if menzen:
		var seen := {}
		var pairs := 0
		for start in runs:
			seen[start] = seen.get(start, 0) + 1
		for start in seen:
			if seen[start] >= 2:
				pairs += 1
		if pairs >= 2:
			y["二杯口"] = 3
		elif pairs == 1:
			y["一杯口"] = 1
	for start in range(0, 7):
		if runs.has(start) and runs.has(start + 9) and runs.has(start + 18):
			y["三色同顺"] = 2 if menzen else 1
			break
	for start in [0, 9, 18]:
		if runs.has(start) and runs.has(start + 3) and runs.has(start + 6):
			y["一气通贯"] = 2 if menzen else 1
			break
	for kind in range(0, 7):
		if sets.has(kind) and sets.has(kind + 9) and sets.has(kind + 18):
			y["三色同刻"] = 2
			break
	var dragons := 0
	for kind in [24, 25, 26]:
		if sets.has(kind):
			dragons += 1
	if dragons == 2 and form.pair >= 24:
		y["小三元"] = 2
	if melds.filter(func(m): return m.tiles.size() == 4).size() == 3:
		y["三杠子"] = 2
	# 全带幺九：每个面子和雀头都含幺九。只有刻子和雀头的全幺九是混老头，不叠全带。
	var chanta: bool = not runs.is_empty()
	for start in runs:
		var rank: int = (start - 2) % 9
		if rank != 0 and rank != 6:
			chanta = false
			break
	if chanta:
		for kind in sets:
			if kind not in Hand.ORPHANS:
				chanta = false
				break
	if chanta and form.pair not in Hand.ORPHANS:
		chanta = false
	if chanta:
		var honors: bool = form.pair >= 20
		for kind in sets:
			honors = honors or kind >= 20
		if honors:
			y["混全带幺九"] = 2 if menzen else 1
		else:
			y["纯全带幺九"] = 3 if menzen else 2
	return y


# 所有拆法共用的役种：立直、自摸、断幺九、染手、混老头。
static func _common(tiles: Array, menzen: bool, context: Dictionary) -> Dictionary:
	var y := {}
	if menzen and context.tsumo:
		y["门前清自摸和"] = 1
	if menzen and context.riichi:
		if context.double_riichi:
			y["双立直"] = 2
		else:
			y["立直"] = 1
		if context.ippatsu:
			y["一发"] = 1
	if context.rob:
		y["抢杠"] = 1
	elif context.rinshan:
		y["岭上开花"] = 1
	elif context.last:
		y["海底摸月" if context.tsumo else "河底捞鱼"] = 1
	var suits := {}
	var honors := false
	var simple := true
	for id in tiles:
		var kind: int = id >> 2
		if kind in Hand.ORPHANS:
			simple = false
		if kind >= 20:
			honors = true
		else:
			suits[0 if kind < 2 else (1 if kind <= 10 else 2)] = true
	if simple:
		y["断幺九"] = 1
	if suits.size() == 1:
		if honors:
			y["混一色"] = 3 if menzen else 2
		else:
			y["清一色"] = 6 if menzen else 5
	if tiles.all(func(id): return (id >> 2) in Hand.ORPHANS) and honors:
		y["混老头"] = 2
	return y


static func _yakuman(tiles: Array, forms: Array, melds: Array, win: int, tsumo: bool) -> Dictionary:
	if forms[0].get("special") == "国士无双":
		return {"国士无双": 13}
	var y := {}
	var counts := PackedInt32Array()
	counts.resize(Tiles.FACES.size())
	for id in tiles:
		counts[id >> 2] += 1
	if tiles.all(func(id): return (id >> 2) >= 20):
		y["字一色"] = 13
	if tiles.all(func(id): return (id >> 2) in [0, 1, 2, 10, 11, 19]):
		y["清老头"] = 13
	if tiles.all(func(id): return (id >> 2) in [12, 13, 14, 16, 18, 25]):
		y["绿一色"] = 13
	# 字牌不能组成顺子，三张或四张必为刻子或杠。
	if counts[24] >= 3 and counts[25] >= 3 and counts[26] >= 3:
		y["大三元"] = 13
	var winds := 0
	var wind_pair := false
	for kind in range(20, 24):
		winds += int(counts[kind] >= 3)
		wind_pair = wind_pair or counts[kind] == 2
	if winds == 4:
		y["大四喜"] = 13
	elif winds == 3 and wind_pair:
		y["小四喜"] = 13
	if melds.size() == 4 and melds.all(func(m): return m.tiles.size() == 4):
		y["四杠子"] = 13
	if closed(melds):
		for form in forms:
			# 荣和补成的刻子不算暗刻；单骑荣和不影响已有的四暗刻。
			if form.has("sets") and form.sets.size()+melds.size() == 4 and (tsumo or form.pair == win):
				y["四暗刻"] = 13
				break
	if melds.is_empty() and win >= 2 and win < 20:
		var first := 2 if win <= 10 else 11
		if counts[first] >= 3 and counts[first+8] >= 3 and not counts.slice(first+1, first+8).has(0):
			if tiles.all(func(id): return first <= (id >> 2) and (id >> 2) <= first+8):
				y["九莲宝灯"] = 13
	return y


# 符数：底符 20，按门清荣和、自摸、雀头、待ち形、刻子/杠和特殊牌型累加。
# 平和自摸固定 20 符、平和荣和 30 符；无其他加符的荣和按 30 符（食平和）。
static func _fu(form: Dictionary, melds: Array, win: int, context: Dictionary, y: Dictionary) -> int:
	if form.get("special", "") == "七对子":
		return 25
	if form.get("special", "") != "":
		return 0
	var fu := 20
	if context.tsumo:
		fu += 2
	elif closed(melds):
		fu += 10
	var pair: int = form.pair
	if pair >= 24:
		fu += 2
	if pair == 20:
		fu += 2
	if pair == (20 if context.dealer else 21):
		fu += 2
	if win == pair:
		fu += 2
	else:
		for start in form.runs:
			if win >= start and win <= start + 2:
				var rank: int = (start - 2) % 9 + 1
				if win == start + 1 or (win == start and rank == 7) or (win == start + 2 and rank == 1):
					fu += 2
				break
	var in_run: bool = form.runs.any(func(start): return win >= start and win <= start + 2)
	for kind in form.sets:
		var value := 8 if kind in Hand.ORPHANS else 4
		# 荣和补成的刻子按明刻计符；能和入顺子时保留暗刻。
		if kind == win and not context.tsumo and not in_run:
			value /= 2
		fu += value
	for m in melds:
		if m.action == &"chi":
			continue
		var kind: int = m.tiles[0] >> 2
		var terminal: bool = kind in Hand.ORPHANS
		if m.action == &"ankan":
			fu += 32 if terminal else 16
		elif m.tiles.size() == 4:
			fu += 16 if terminal else 8
		else:
			fu += 4 if terminal else 2
	if y.has("平和"):
		fu = 20 if context.tsumo else 30
	elif fu == 20:
		fu = 30
	return ceili(fu / 10.0) * 10


static func _bonus(tiles: Array, indicators: Array) -> int:
	var count := 0
	for indicator in indicators:
		var face := Tiles.dora(indicator)
		for id in tiles:
			if Tiles.face(id) == face:
				count += 1
	return count


# ids 包含和牌张。空字典表示未成形，成形但无役时 damage 为零。
static func evaluate(ids: Array, melds: Array, win: int, context: Dictionary) -> Dictionary:
	var forms := []
	if not Hand.complete(ids, melds.size(), forms):
		return {}
	var tiles := ids.duplicate()
	for m in melds:
		tiles.append_array(m.tiles)
	var yakuman := _yakuman(tiles, forms, melds, win >> 2, context.tsumo)
	if not yakuman.is_empty():
		var limit_points := Score.points(0, 13, context.dealer, context.tsumo, yakuman.size())
		return {"yaku": yakuman, "base": 13, "dora": 0, "red": 0, "ura": 0, "han": 13,
			"fu": 0, "yakuman": true, "yakuman_count": yakuman.size(), "points": limit_points,
			"limit": &"yakuman", "damage": Score.cc(limit_points), "tile": win}
	var dora := _bonus(tiles, context.indicators)
	var red := tiles.filter(Tiles.red).size()
	var ura := 0
	if context.riichi:
		ura = _bonus(tiles, context.ura)
	var bonus := dora + red + ura
	var best := {}
	var best_fu := 30
	var best_han := 0
	var best_points := -1
	for form in forms:
		var shape := _shape(form, melds, win >> 2, context.dealer, context.tsumo)
		var fu := _fu(form, melds, win >> 2, context, shape)
		var han := 0
		for value in shape.values():
			han += value
		var points := Score.points(fu, han + bonus, context.dealer, context.tsumo)
		if points > best_points:
			best = shape
			best_fu = fu
			best_han = han
			best_points = points
	var common := _common(tiles, closed(melds), context)
	best.merge(common)
	for value in common.values():
		best_han += value
	var han := best_han + bonus
	var points := Score.points(best_fu, han, context.dealer, context.tsumo) if best_han > 0 else 0
	return {"yaku": best, "base": best_han, "dora": dora, "red": red, "ura": ura,
		"han": han, "fu": best_fu, "yakuman": false, "yakuman_count": 0,
		"points": points, "limit": Score.limit_name(best_fu, han) if best_han > 0 else &"",
		"tile": win, "damage": Score.cc(points)}
