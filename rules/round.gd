extends RefCounted

const Wall = preload("res://rules/wall.gd")
const Selection = preload("res://rules/selection.gd")
const Hand = preload("res://rules/hand.gd")
const Calls = preload("res://rules/calls.gd")
const Yaku = preload("res://rules/yaku.gd")
const Score = preload("res://rules/score.gd")
const Items = preload("res://rules/items.gd")
const Guide = preload("res://rules/guide.gd")
enum Phase { SELECT, DISCARD, RESPONSE, KAN_RESPONSE, END }

# 道具随机序列与牌墙、整场种子相互独立：同 seed 重试与磁铁结果可复现。
const ITEMS_SEED := 0x51ED270B

var wall := Wall.new()
var hands: Array
var picks := [Selection.new(), Selection.new()]
var sealed := [[], []]
var rivers := [[], []]
# 牌河中需要横放的牌：立直宣言牌；若宣言牌被鸣，则再加入本人下一次舍牌。
var sideways := [[], []]
# 立直宣言牌 id 与“宣言牌已被鸣走、等待本人下一张舍牌横放”的标记；不进入 view。
var riichi_tile := [-1, -1]
var riichi_called := [false, false]
var melds := [[], []]
var blocked := []
var pending := {}
var rinshan := false
var phase := Phase.SELECT
var drawn := -1
var actor := -1
var last_discard := -1
var tenpai := []
var result := {}
var discards := [[], []]
var missed := [false, false]
var riichi := [false, false]
var double_riichi := [false, false]
var ippatsu := [false, false]
var declaring := -1
var life := [Score.MAX_LIFE, Score.MAX_LIFE]
var pool := 0
var settlement := {}
var last_normal := false
# 全知回放数据仅供本地调试，不发给界面或 AI。
var history := []
var items_enabled := false
var items := [[0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0]]
var amulet := [false, false]
var item_used := false
var opening_tenpai := [false, false]
var first_riichi := [-1, -1]
var glimpse := {}
# 铜镜/收音机情报按座位分别保存：双方先后使用互不覆盖，各自保留到小局结束。
var peek: Array = [[], []]
var radio: Array = [{}, {}]
var item_rng := RandomNumberGenerator.new()


func _init(game_seed: int, opening := {}) -> void:
	hands = wall.deal(game_seed)
	item_rng.seed = game_seed ^ ITEMS_SEED
	items_enabled = opening.get("with_items", false) == true
	if opening.has("dealer"):
		wall.dealer = opening.dealer
	if opening.has("life"):
		life = opening.life.duplicate()
	if opening.has("pool"):
		pool = opening.pool
	if items_enabled:
		if opening.has("items"):
			items = [_inventory(opening.items[0]), _inventory(opening.items[1])]
		if opening.has("amulet"):
			amulet = [opening.amulet[0] == true, opening.amulet[1] == true]
		if opening.get("grant_items", true) == true:
			_grant_items()
	history.append([&"deal", game_seed, wall.dealer, life.duplicate(), pool])


# 把测试或上局带入的库存整理成对齐 KEYS 的 6 个非负整数。
static func _inventory(source) -> Array:
	var result := []
	for k in Items.KEYS.size():
		var value: int = maxi(0, int(source[k])) if source is Array and k < source.size() else 0
		result.append(value)
	return result


# 每小局各补 DEAL_COUNT 件：每种不超过 MAX_COPIES，每方不超过 MAX_ITEMS。
# 使用道具专用的 item_rng（seed = game_seed ^ 0x51ED270B），不消耗牌墙随机序列。
func _grant_items() -> void:
	for seat in 2:
		for n in Items.DEAL_COUNT:
			if _item_total(seat) >= Items.MAX_ITEMS:
				break
			var choices := []
			for k in Items.KEYS.size():
				if items[seat][k] < Items.MAX_COPIES:
					choices.append(k)
			if choices.is_empty():
				break
			items[seat][choices[item_rng.randi_range(0, choices.size() - 1)]] += 1


func _item_total(seat: int) -> int:
	var total := 0
	for count in items[seat]:
		total += count
	return total


func _finish() -> void:
	assert(phase != Phase.END and settlement.is_empty())
	phase = Phase.END
	actor = -1
	var guard := 0
	var guard_used := false
	if not result.is_empty():
		var loser: int = 1 - result.winner
		if amulet[loser]:
			guard = Items.GUARD
			amulet[loser] = false
			guard_used = true
	settlement = Score.settle(life, pool, wall.dealer, result, tenpai, guard)
	settlement["guard_used"] = guard_used
	life = settlement.after.duplicate()
	pool = settlement.pool
	glimpse = {}
	peek = [[], []]
	radio = [{}, {}]


func act(seat: int, action: StringName, id = -1) -> bool:
	if seat != 0 and seat != 1:
		return false
	var hand: Array = hands[seat]
	match action:
		&"toggle":
			if phase != Phase.SELECT or not picks[seat].toggle(hand, id):
				return false
		&"sort":
			if phase != Phase.SELECT or picks[seat].locked:
				return false
			hand.sort()
		&"confirm":
			if phase != Phase.SELECT or not picks[seat].confirm(hand, sealed[seat]):
				return false
		&"tsumo", &"ron", &"chankan":
			var offer := _offer(seat)
			if id != -1 or offer.get("action") != action:
				return false
			result = _evaluate(seat, true)
			result.merge({"winner": seat, "action": action, "hand": hands[seat].duplicate()})
			history.append([action, seat, result.tile])
			declaring = -1
			pending = {}
			_finish()
			return true
		&"discard", &"riichi":
			if phase != Phase.DISCARD or seat != actor or not hand.has(id) or (id >> 2) in blocked:
				return false
			if riichi[seat] and id != drawn:
				return false
			if action == &"riichi":
				if not can_declare(seat, id):
					return false
				declaring = seat
			ippatsu[seat] = false
			discards[seat].append(id >> 2)
			blocked.clear()
			rinshan = false
			hand.erase(id)
			hand.sort()
			rivers[seat].append(id)
			if action == &"riichi":
				riichi_tile[seat] = id
				sideways[seat].append(id)
			elif riichi_called[seat]:
				sideways[seat].append(id)
				riichi_called[seat] = false
			last_discard = id
			drawn = -1
			actor = 1 - seat
			phase = Phase.RESPONSE
		&"chi", &"pon", &"kan", &"ankan", &"kakan":
			var options := _options(seat)
			if id < 0 or id >= options.size() or options[id].action != action:
				return false
			if phase == Phase.RESPONSE:
				_resolve_response()
			ippatsu = [false, false]
			history.append([action, seat, id, options[id].use.duplicate()])
			glimpse = {}
			_call(options[id])
			return true
		&"pass":
			if phase not in [Phase.RESPONSE, Phase.KAN_RESPONSE] or seat != actor or id != -1:
				return false
			_resolve_response()
		&"item":
			if typeof(id) not in [TYPE_STRING_NAME, TYPE_STRING]:
				return false
			var key: StringName = id if typeof(id) == TYPE_STRING_NAME else StringName(String(id))
			if key not in _item_options(seat):
				return false
			_use_item(seat, key)
			history.append([&"item", seat, key])
			return true
		_:
			return false
	history.append([action, seat, id])
	# 非道具动作结束后，老花镜情报失效；铜镜/收音机由后续摸牌或 _finish 更新。
	glimpse = {}
	if phase == Phase.SELECT and picks[0].locked and picks[1].locked:
		opening_tenpai = [Hand.tenpai(hands[0], melds[0]), Hand.tenpai(hands[1], melds[1])]
		actor = wall.dealer
		_draw()
	elif action == &"pass" and phase == Phase.KAN_RESPONSE:
		actor = 1 - actor
		var meld: Dictionary = melds[actor][pending.index]
		hands[actor].erase(pending.use[0])
		meld.tiles.append(pending.use[0])
		meld.action = &"kakan"
		pending = {}
		_draw(true)
	elif action == &"pass":
		# 最后一摸仍需舍牌并等待对家响应。
		if wall.live.is_empty():
			tenpai = [Hand.tenpai(hands[0], melds[0]), Hand.tenpai(hands[1], melds[1])]
			_finish()
			history.append([&"exhaustive_draw", tenpai[0], tenpai[1]])
		else:
			_draw()
	return true


func _resolve_response() -> void:
	# 即使鸣牌或牌形无役，放过能组成和牌形的牌也记为见逃。
	var id: int = pending.use[0] if phase == Phase.KAN_RESPONSE else last_discard
	if Hand.complete(hands[actor] + [id], melds[actor].size()):
		missed[actor] = true
	if declaring >= 0:
		# 宣告牌已记入舍牌，响应这张牌的鸣牌尚未执行，不影响双立直。
		double_riichi[declaring] = discards[declaring].size() == 1 and _uninterrupted()
		riichi[declaring] = true
		if first_riichi[declaring] < 0:
			first_riichi[declaring] = discards[declaring].size()
		ippatsu[declaring] = true
		life[declaring] -= Score.STICK
		pool += 1
		declaring = -1


func _uninterrupted() -> bool:
	return melds[0].is_empty() and melds[1].is_empty()


func can_declare(seat: int, id: int) -> bool:
	if phase != Phase.DISCARD or actor != seat or drawn < 0 or riichi[seat]:
		return false
	if wall.live.size() < 4 or life[seat] < Score.MIN_DECLARE or not Yaku.closed(melds[seat]):
		return false
	var rest: Array = hands[seat].duplicate()
	rest.erase(id)
	return Hand.tenpai(rest, melds[seat])


func _evaluate(seat: int, reveal := false) -> Dictionary:
	var tsumo := phase == Phase.DISCARD
	var rob := phase == Phase.KAN_RESPONSE
	var id: int = drawn if tsumo else (pending.use[0] if rob else last_discard)
	var ids: Array = hands[seat] if tsumo else hands[seat] + [id]
	var context := {"tsumo": tsumo, "rob": rob, "dealer": seat == wall.dealer,
		"rinshan": tsumo and rinshan, "last": last_normal, "indicators": wall.indicators(),
		"riichi": riichi[seat], "ippatsu": ippatsu[seat],
		"double_riichi": double_riichi[seat],
		"ura": wall.dead.slice(5, 6 + wall.kans * 2, 2) if reveal and riichi[seat] else []}
	var score := Yaku.evaluate(ids, melds[seat], id, context)
	if reveal:
		score["ura_indicators"] = context.ura
	return score


func furiten(seat: int) -> Array:
	var reasons := []
	if phase in [Phase.SELECT, Phase.END]:
		return reasons
	var ids: Array = hands[seat].duplicate()
	if actor == seat and phase == Phase.DISCARD and drawn >= 0:
		ids.erase(drawn)
	if not discards[seat].is_empty():
		var waits := Hand.waits(ids, melds[seat])
		if waits.any(func(kind): return discards[seat].has(kind)):
			reasons.append("舍牌振听")
	if missed[seat]:
		reasons.append("立直后见逃振听" if riichi[seat] else "同巡振听")
	return reasons


func _offer(seat: int) -> Dictionary:
	if seat != actor or (phase == Phase.DISCARD and drawn < 0):
		return {}
	var score := _evaluate(seat)
	if score.is_empty():
		return {}
	var reasons := [] if phase == Phase.DISCARD else furiten(seat)
	if score.damage == 0:
		reasons.append("无役")
	if not reasons.is_empty():
		return {"reason": "、".join(reasons)}
	# 护身符由受伤一方（1 - seat）持有；预计伤害为抵消后的值，但无役仍按原始伤害判断。
	var raw: int = score.damage
	var guard: int = Items.GUARD if amulet[1 - seat] else 0
	var effective := maxi(0, raw - guard)
	# 与结算一致：倍满以上最多抽到对手剩 KEEP cc。
	if score.get("limit", &"") in [&"baiman", &"sanbaiman", &"yakuman"]:
		effective = mini(effective, maxi(0, life[1 - seat] - Score.KEEP))
	score.action = &"tsumo" if phase == Phase.DISCARD else (&"chankan" if phase == Phase.KAN_RESPONSE else &"ron")
	score["raw_damage"] = raw
	score["damage"] = effective
	score["guard"] = guard
	return score


func _options(seat: int) -> Array:
	if seat != actor or wall.live.is_empty():
		return []
	if phase == Phase.RESPONSE and melds[seat].size() < 4 and not riichi[seat]:
		return Calls.responses(hands[seat], last_discard, wall.can_kan())
	if phase == Phase.DISCARD and drawn >= 0 and wall.can_kan():
		var options := Calls.own_kans(hands[seat], melds[seat])
		if riichi[seat]:
			return options.filter(func(o): return Hand.riichi_kan(hands[seat], melds[seat], drawn, o))
		return options
	return []


func _call(option: Dictionary) -> void:
	if option.action == &"kakan":
		# 让对家先响应，过牌后才升级原碰、翻指示牌和补摸。
		pending = option
		phase = Phase.KAN_RESPONSE
		actor = 1 - actor
		drawn = -1
		return
	var tiles: Array = option.use.duplicate()
	for id in tiles:
		hands[actor].erase(id)
	var claimed := -1
	if phase == Phase.RESPONSE:
		var owner := 1 - actor
		claimed = rivers[owner].pop_back()
		# 被鸣走的牌若正横放在牌河（宣言牌或其后被鸣的横置牌），一并移除。
		# 只有宣言牌被鸣才让本人下一张舍牌横放；横置的下一张再被鸣不会续上。
		if sideways[owner].has(claimed):
			sideways[owner].erase(claimed)
		if riichi_tile[owner] == claimed:
			riichi_called[owner] = true
		tiles.append(claimed)
		last_discard = -1
	tiles.sort()
	melds[actor].append({"action": option.action, "tiles": tiles, "claimed": claimed})
	blocked = option.blocked
	if tiles.size() == 4:
		_draw(true)
	else:
		phase = Phase.DISCARD


func _draw(replacement := false) -> void:
	rinshan = replacement
	item_used = false
	if not riichi[actor]:
		missed[actor] = false
	hands[actor].sort()
	if replacement:
		# 杠补摸从王牌取牌，牌墙尾移入王牌；若尾牌或补摸牌在已知顶牌中则移除。
		var tail: int = wall.live.back()
		drawn = wall.supplement()
		for s in 2:
			if peek[s].has(drawn):
				peek[s].erase(drawn)
			if peek[s].has(tail):
				peek[s].erase(tail)
	else:
		drawn = wall.live.pop_front()
		for s in 2:
			if not peek[s].is_empty() and peek[s][0] == drawn:
				peek[s].pop_front()
	last_normal = not replacement and wall.live.is_empty()
	hands[actor].append(drawn)
	phase = Phase.DISCARD
	history.append([&"rinshan" if replacement else &"draw", actor, drawn])


# ——— 道具窗口与效果 ———

# 可使用窗口：有道具、正常摸牌后的出牌阶段、轮到本人、未立直、本巡未用、且没有可和牌机会。
# offer 传入 view 已算好的 _offer 结果可避免重复计番；为空时自行计算。
func _item_window(seat: int, offer = null) -> bool:
	if not items_enabled or phase != Phase.DISCARD or actor != seat or drawn < 0 or rinshan or riichi[seat] or item_used:
		return false
	var current: Dictionary = _offer(seat) if offer == null else offer
	return not current.has("action")


func _item_options(seat: int, offer = null) -> Array:
	var result: Array[StringName] = []
	if not _item_window(seat, offer):
		return result
	for key in Items.KEYS:
		if items[seat][Items.index_of(key)] > 0 and _item_legal(seat, key):
			result.append(key)
	return result


func _item_legal(seat: int, key: StringName) -> bool:
	match key:
		Items.GLASSES:
			return not hands[1 - seat].is_empty()
		Items.BRONZE:
			return not wall.live.is_empty()
		Items.RADIO:
			return true
		Items.MAGNET:
			return _item_total(seat) < Items.MAX_ITEMS and not _magnet_copies(seat).is_empty()
		Items.AMULET:
			return not amulet[seat]
		Items.BANDAGE:
			return life[seat] < Items.MAX_LIFE
	return false


# 磁铁候选：对手持有且己方未达 MAX_COPIES 的每张牌各占一份，按对手数量加权。
func _magnet_copies(seat: int) -> Array:
	var copies := []
	for k in Items.KEYS.size():
		if items[1 - seat][k] > 0 and items[seat][k] < Items.MAX_COPIES:
			for n in items[1 - seat][k]:
				copies.append(k)
	return copies


func _magnet_pick(seat: int) -> int:
	var copies := _magnet_copies(seat)
	if copies.is_empty():
		return -1
	return copies[item_rng.randi_range(0, copies.size() - 1)]


func _use_item(seat: int, key: StringName) -> void:
	# 磁铁候选按使用前库存确定，再一次性扣库存并生效。
	var stolen := _magnet_pick(seat) if key == Items.MAGNET else -1
	items[seat][Items.index_of(key)] -= 1
	item_used = true
	match key:
		Items.GLASSES:
			glimpse = {"seat": 1 - seat, "hand": hands[1 - seat].duplicate()}
		Items.BRONZE:
			peek[seat] = wall.live.slice(0, mini(2, wall.live.size()))
		Items.RADIO:
			radio[seat] = {"shanten": maxi(0, Guide.shape(hands[1 - seat], melds[1 - seat]).x)}
		Items.MAGNET:
			if stolen >= 0:
				items[seat][stolen] += 1
				items[1 - seat][stolen] -= 1
		Items.AMULET:
			amulet[seat] = true
		Items.BANDAGE:
			life[seat] = mini(Items.MAX_LIFE, life[seat] + Items.HEAL)


func view(seat: int) -> Dictionary:
	assert(seat == 0 or seat == 1)
	var pick = picks[seat]
	var selecting: bool = phase == Phase.SELECT and not pick.locked
	var offer := _offer(seat)
	return {
		"phase": phase, "dealer": wall.dealer, "remaining": wall.live.size(),
		"offer": offer, "result": result.duplicate(true),
		"settlement": settlement.duplicate(true),
		"riichi": riichi.duplicate(), "declaring": declaring, "pool": pool, "life": life.duplicate(),
		"double_riichi": double_riichi.duplicate(),
		"first_uninterrupted": discards[seat].is_empty() and _uninterrupted(),
		"may_declare": seat == actor and phase == Phase.DISCARD and drawn >= 0 and not riichi[seat]
			and life[seat] >= Score.MIN_DECLARE and wall.live.size() >= 4 and Yaku.closed(melds[seat]),
		"indicator": -1 if phase == Phase.SELECT else wall.dead[4],
		"indicators": [] if phase == Phase.SELECT else wall.indicators(),
		"melds": melds.duplicate(true), "options": _options(seat),
		"pending_tile": -1 if pending.is_empty() else pending.use[0],
		"rinshan": rinshan, "blocked": blocked.duplicate() if seat == actor else [],
		"hand": hands[seat].duplicate(), "marked": pick.marked.duplicate(),
		"sealed": sealed[seat].duplicate(), "rivers": rivers.duplicate(true),
		"sideways": sideways.duplicate(true),
		"other_count": hands[1 - seat].size(), "other_sealed": sealed[1 - seat].size(),
		"actor": actor, "drawn": drawn if seat == actor else -1,
		"last_discard": last_discard, "tenpai": tenpai.duplicate(),
		"can_select": selecting, "can_confirm": selecting and pick.ready(),
		"can_discard": phase == Phase.DISCARD and seat == actor,
		"can_pass": phase in [Phase.RESPONSE, Phase.KAN_RESPONSE] and seat == actor,
		"items": items[seat].duplicate(),
		"other_items": items[1 - seat].duplicate(),
		"amulet": amulet.duplicate(),
		"item_options": _item_options(seat, offer),
		"item_window": _item_window(seat, offer),
		"item_used": item_used and actor == seat and phase == Phase.DISCARD and drawn >= 0,
		"glimpse": glimpse.duplicate(true),
		"peek": peek[seat].duplicate(),
		"radio": radio[seat].duplicate(),
	}
