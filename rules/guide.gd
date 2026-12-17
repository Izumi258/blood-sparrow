extends RefCounted

const Hand = preload("res://rules/hand.gd")
const Tiles = preload("res://rules/tiles.gd")


# x 为凑齐目标还缺的张数，y 的每一位代表一种缺牌。并列最优时合并有效牌。
static func best(a: Vector2i, b: Vector2i) -> Vector2i:
	if a.x == b.x:
		return Vector2i(a.x, a.y | b.y)
	return a if a.x < b.x else b


static func shape(ids: Array, melds := []) -> Vector2i:
	var held := PackedInt32Array()
	held.resize(Tiles.FACES.size())
	var cap := held.duplicate()
	cap.fill(4)
	for id in ids:
		held[id >> 2] += 1
	for meld in melds:
		for id in meld.tiles:
			cap[id >> 2] -= 1

	# 逐种构造合法和牌形。状态依次记录已开面子数、有无雀头、
	# 先前顺子在当前与下一种牌上尚需的张数（各占三位）。
	var groups := 4 - melds.size()
	var states := {0: Vector2i.ZERO}
	for k in held.size():
		var following := {}
		var suited := (k >= 2 and k <= 8) or (k >= 11 and k <= 17)
		for key: int in states:
			var value: Vector2i = states[key]
			var sets := key >> 7
			var pair := (key >> 6) & 1
			var due := (key >> 3) & 7
			var next := key & 7
			for runs in (groups - sets + 1 if suited else 1):
				for triple in (2 if sets + runs < groups else 1):
					for eye in 2 - pair:
						var count := due + runs + triple * 3 + eye * 2
						if count > cap[k]:
							continue
						var dest := ((sets + runs + triple) << 7) | ((pair + eye) << 6) | ((next + runs) << 3) | runs
						var score := value
						if count > held[k]:
							score.x += count - held[k]
							score.y |= 1 << k
						following[dest] = best(following[dest], score) if following.has(dest) else score
		states = following
	var result: Vector2i = states[(groups << 7) | 64]
	if groups == 4:
		var orphan := Vector2i.ZERO
		var doubled := false
		for k in Hand.ORPHANS:
			if held[k] == 0:
				orphan.x += 1
				orphan.y |= 1 << k
			if held[k] >= 2:
				doubled = true
		if not doubled:
			orphan.x += 1
			for k in Hand.ORPHANS:
				orphan.y |= 1 << k
		var pairs := Vector2i(14, 0)
		var singles := 0
		for k in held.size():
			if held[k] >= 2:
				pairs.x -= 2
			elif held[k] == 1:
				singles |= 1 << k
		var needed := pairs.x >> 1
		if needed > 0:
			pairs.y = singles
			for k in held.size():
				if held[k] == 1 and needed > 0:
					needed -= 1
					pairs.x -= 1
			if needed > 0:
				for k in held.size():
					if held[k] == 0:
						pairs.y |= 1 << k
		result = best(result, best(orphan, pairs))
	result.x -= 1
	return result


# 只用玩家视图。打算封存或舍出的牌仍然是已知牌。
static func unseen(v: Dictionary) -> PackedInt32Array:
	var left := PackedInt32Array()
	left.resize(Tiles.FACES.size())
	left.fill(4)
	var known: Array = v.hand + v.sealed + v.indicators + v.rivers[0] + v.rivers[1]
	for groups in v.melds:
		for meld in groups:
			known.append_array(meld.tiles)
	if v.pending_tile >= 0 and v.pending_tile not in known:
		known.append(v.pending_tile)
	for id in known:
		left[id >> 2] -= 1
	return left


static func evaluate(ids: Array, melds: Array, left: PackedInt32Array) -> Dictionary:
	var info := shape(ids, melds)
	var names := []
	var count := 0
	for k in left.size():
		if (info.y & (1 << k)) and left[k] > 0:
			names.append(Tiles.FACES[k])
			count += left[k]
	return {"distance": info.x, "names": names, "count": count}
