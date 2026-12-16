extends RefCounted

const Tiles = preload("res://rules/tiles.gd")
const ORPHANS = [0, 1, 2, 10, 11, 19, 20, 21, 22, 23, 24, 25, 26]


# 流局只看牌形，每种牌试一张手中没有的实体，不要求牌墙仍有余张。
static func tenpai(ids: Array, melds := []) -> bool:
	if ids.size() != 13 - 3 * melds.size():
		return false
	var held := ids.duplicate()
	for meld in melds:
		held.append_array(meld.tiles)
	for kind in Tiles.FACES.size():
		for copy in 4:
			var id: int = kind * 4 + copy
			if not held.has(id):
				if complete(ids + [id], melds.size()):
					return true
				break
	return false


# 只判断牌形。已组成的面子（含杠）按组传入，实体牌由回合层保管。
static func complete(ids: Array, melds := 0) -> bool:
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
			return true
		if ORPHANS.all(func(kind): return counts[kind] > 0):
			return true
	for kind in counts.size():
		if counts[kind] >= 2:
			counts[kind] -= 2
			if _groups(counts):
				return true
			counts[kind] += 2
	return false


static func _groups(counts: PackedInt32Array) -> bool:
	for i in counts.size():
		if counts[i] == 0:
			continue
		# 最小的剩余牌只可能是刻子或顺子的起点。
		if counts[i] >= 3:
			counts[i] -= 3
			if _groups(counts):
				return true
			counts[i] += 3
		if (i >= 2 and i <= 8) or (i >= 11 and i <= 17):
			if counts[i + 1] > 0 and counts[i + 2] > 0:
				for j in range(i, i + 3):
					counts[j] -= 1
				if _groups(counts):
					return true
				for j in range(i, i + 3):
					counts[j] += 1
		return false
	return true
