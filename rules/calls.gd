extends RefCounted

const Tiles = preload("res://rules/tiles.gd")


# 相同普通牌只列一种方案，赤五和普通五分别列出。
static func responses(hand: Array, discard: int, can_kan: bool) -> Array:
	var options := []
	var kind := discard >> 2
	var same := hand.filter(func(id): return id >> 2 == kind)
	if can_kan and same.size() == 3:
		options.append({"action": &"kan", "use": same, "blocked": []})
	var seen := {}
	for i in hand.size():
		for j in range(i + 1, hand.size()):
			var use := [hand[i], hand[j]]
			use.sort()
			var a: int = use[0] >> 2
			var b: int = use[1] >> 2
			var blocked := [kind]
			var action := &"pon"
			if a != kind or b != kind:
				if kind < 2 or kind > 19:
					continue
				var start := 2 if kind <= 10 else 11
				var low := mini(a, kind)
				var high := maxi(b, kind)
				if low < start or high > start + 8 or high - low != 2:
					continue
				if a == b or a == kind or b == kind:
					continue
				action = &"chi"
				# 吃后禁止打出同牌或另一端可替换的牌（食替）。
				if kind == low and high < start + 8:
					blocked.append(high + 1)
				if kind == high and low > start:
					blocked.append(low - 1)
			var key := [a, b, Tiles.red(use[0]), Tiles.red(use[1])]
			if seen.has(key):
				continue
			seen[key] = true
			if hand.any(func(id): return id not in use and (id >> 2) not in blocked):
				var option := {"action": action, "use": use, "blocked": blocked}
				if action == &"pon":
					options.push_front(option)
				else:
					options.append(option)
	return options


static func own_kans(hand: Array, melds: Array) -> Array:
	var options := []
	var groups := {}
	for id in hand:
		var kind: int = id >> 2
		if not groups.has(kind):
			groups[kind] = []
		groups[kind].append(id)
		if groups[kind].size() == 4:
			options.append({"action": &"ankan", "use": groups[kind], "blocked": []})
	for index in melds.size():
		var meld: Dictionary = melds[index]
		var kind: int = meld.tiles[0] >> 2
		if meld.action == &"pon" and groups.has(kind):
			options.append({"action": &"kakan", "use": groups[kind], "index": index, "blocked": []})
	return options
