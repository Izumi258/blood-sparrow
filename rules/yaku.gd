extends RefCounted

const Hand = preload("res://rules/hand.gd")
const Tiles = preload("res://rules/tiles.gd")
const Score = preload("res://rules/score.gd")


static func closed(melds: Array) -> bool:
	return melds.all(func(m): return m.action == &"ankan")


static func _two_sided(start: int, win: int) -> bool:
	var rank := (start - 2) % 9 + 1
	return (win == start and rank != 7) or (win == start + 2 and rank != 1)


static func _shape(form: Dictionary, melds: Array, win: int, dealer: bool) -> Dictionary:
	if form.has("special"):
		return {"七对子": 2}
	var y := {}
	var seat := 20 if dealer else 21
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
	if closed(melds):
		if runs.size() == 4 and form.pair < 24 and form.pair not in [20, seat]:
			if runs.any(func(start): return _two_sided(start, win)):
				y["平和"] = 1
		if runs.any(func(start): return runs.count(start) >= 2):
			y["一杯口"] = 1
	return y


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
	var best := _yakuman(tiles, forms, melds, win >> 2, context.tsumo)
	var yakuman := not best.is_empty()
	var value := 13 if yakuman else -1
	var dora := 0
	var red := 0
	var ura := 0
	if not yakuman:
		for form in forms:
			var y := _shape(form, melds, win >> 2, context.dealer)
			var han: int = y.values().reduce(func(a, b): return a + b, 0)
			if han > value:
				best = y
				value = han
		var common := _common(tiles, closed(melds), context)
		best.merge(common)
		for n in common.values():
			value += n
		dora = _bonus(tiles, context.indicators)
		red = tiles.filter(Tiles.red).size()
		if context.riichi:
			ura = _bonus(tiles, context.ura)
	var bonus := dora + red + ura
	return {"yaku": best, "base": value, "dora": dora, "red": red, "ura": ura,
		"han": value + bonus, "yakuman": yakuman, "tile": win,
		"damage": Score.damage(value, bonus, context.dealer, yakuman)}
