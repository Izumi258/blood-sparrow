extends SceneTree

const Guide = preload("res://rules/guide.gd")
const Hand = preload("res://rules/hand.gd")
var failures := 0


func check(ok: bool, title: String) -> void:
	if not ok:
		failures += 1
		push_error(title)


func verify(ids: Array, distance: int, melds := []) -> void:
	var result := Guide.shape(ids, melds)
	check(result.x == distance, "向听数 " + str(ids) + str(result))
	var waits := Hand.waits(ids, melds)
	var held := ids.duplicate()
	for group in melds:
		held.append_array(group.tiles)
	for k in 27:
		var improves := false
		for id in range(k * 4, k * 4 + 4):
			if id not in held:
				improves = Guide.shape(ids + [id], melds).x < distance
				break
		check(improves == bool(result.y & (1 << k)), "有效牌 " + str(k))
		if distance == 0:
			check(improves == waits.has(k), "听牌一致 " + str(k))


func _init() -> void:
	var single := [8,12,16,20,24,28,48,52,56,68,72,76,96]
	verify(single, 0)
	verify([0,1,4,5,8,9,40,41,44,45,80,81,96], 0)
	verify(Hand.ORPHANS.map(func(k): return k * 4), 0)
	verify([0,4,8,40,44,76,80,84,88,92,96,100,12], 1)
	verify([0,1,4,5,8,9,40,41,44,45,80,88,96], 1)
	verify(single.slice(3), 0, [{"tiles":[8,9,10,11]}])
	verify(single.slice(3), 1, [{"tiles":[97,98,99]}])
	var v := {"hand":single, "sealed":[97], "rivers":[[0],[1]], "indicators":[2],
		"pending_tile":99, "melds":[[],[{"tiles":[80,81,82]}]]}
	var left := Guide.unseen(v)
	check(left[0] == 1 and left[20] == 1 and left[24] == 1, "公开信息")
	check(Guide.evaluate(single, [], left).count == 1, "未见白")
	v.rivers[0].append(98)
	check(Guide.evaluate(single, [], Guide.unseen(v)).count == 0, "听牌但已无未见张")
	print("guide failures=", failures)
	quit(int(failures > 0))
