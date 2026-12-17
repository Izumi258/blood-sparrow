extends RefCounted

const Tiles = preload("res://rules/tiles.gd")
const ORPHANS = [0, 1, 2, 10, 11, 19, 20, 21, 22, 23, 24, 25, 26]


# 流局只看牌形，每种牌试一张手中没有的实体，不要求牌墙仍有余张。
static func tenpai(ids: Array, melds := []) -> bool:
	return not waits(ids, melds, true).is_empty()


static func waits(ids: Array, melds := [], first_only := false) -> Array:
	var result := []
	if ids.size() != 13 - 3 * melds.size():
		return result
	var held := ids.duplicate()
	for meld in melds:
		held.append_array(meld.tiles)
	for kind in Tiles.FACES.size():
		for copy in 4:
			var id: int = kind * 4 + copy
			if not held.has(id):
				if complete(ids + [id], melds.size()):
					result.append(kind)
					if first_only:
						return result
				break
	return result


static func riichi_kan(hand: Array, melds: Array, drawn: int, option: Dictionary) -> bool:
	if option.action != &"ankan" or drawn not in option.use:
		return false
	var rest := hand.duplicate()
	rest.erase(drawn)
	var before := waits(rest, melds)
	for kind in before:
		var forms := []
		for copy in 4:
			var id: int = kind * 4 + copy
			if not rest.has(id):
				complete(rest + [id], melds.size(), forms)
				break
		for form in forms:
			if (drawn >> 2) not in form.get("sets", []):
				return false
	for id in option.use:
		rest.erase(id)
	return not before.is_empty() and before == waits(rest, melds + [{"tiles": option.use}])


# 只判断牌形。已组成的面子（含杠）按组传入，实体牌由回合层保管。
static func complete(ids: Array, melds := 0, forms = null) -> bool:
	if melds < 0 or melds > 4 or ids.size() != 14 - melds * 3:
		return false
	var counts := PackedInt32Array()
	counts.resize(Tiles.FACES.size())
	var used := {}
	for id in ids:
		if typeof(id) != TYPE_INT or id < 0 or id >= Tiles.COUNT or used.has(id):
			return false
		used[id] = true
		counts[id >> 2] += 1
	if melds == 0:
		if counts.count(2) == 7:
			if forms == null:
				return true
			forms.append({"special": "七对子"})
		if ORPHANS.all(func(kind): return counts[kind] > 0) and counts.has(2):
			if forms != null:
				forms.append({"special": "国士无双"})
			return true
	for kind in counts.size():
		if counts[kind] >= 2:
			counts[kind] -= 2
			if _groups(counts, forms, kind, [], []):
				return true
			counts[kind] += 2
	return forms != null and not forms.is_empty()


static func _groups(counts: PackedInt32Array, forms, pair: int, runs: Array, sets: Array) -> bool:
	for i in counts.size():
		if counts[i] == 0:
			continue
		# 最小的剩余牌只可能是刻子或顺子的起点。
		if counts[i] >= 3:
			counts[i] -= 3
			if _groups(counts, forms, pair, runs, sets + [i]):
				return true
			counts[i] += 3
		if (i >= 2 and i <= 8) or (i >= 11 and i <= 17):
			if counts[i + 1] > 0 and counts[i + 2] > 0:
				for j in range(i, i + 3):
					counts[j] -= 1
				if _groups(counts, forms, pair, runs + [i], sets):
					return true
				for j in range(i, i + 3):
					counts[j] += 1
		return false
	if forms == null:
		return true
	# 计番需要遍历所有拆法，记录后返回上层继续搜索。
	forms.append({"pair": pair, "runs": runs, "sets": sets})
	return false
