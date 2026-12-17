extends RefCounted

const Wall = preload("res://rules/wall.gd")
const Selection = preload("res://rules/selection.gd")
const Hand = preload("res://rules/hand.gd")
const Calls = preload("res://rules/calls.gd")
const Yaku = preload("res://rules/yaku.gd")
const Score = preload("res://rules/score.gd")
enum Phase { SELECT, DISCARD, RESPONSE, KAN_RESPONSE, END }

var wall := Wall.new()
var hands: Array
var picks := [Selection.new(), Selection.new()]
var sealed := [[], []]
var rivers := [[], []]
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


func _init(game_seed: int, opening := {}) -> void:
	hands = wall.deal(game_seed)
	if not opening.is_empty():
		wall.dealer = opening.dealer
		life = opening.life.duplicate()
		pool = opening.pool
	history.append([&"deal", game_seed, wall.dealer, life.duplicate(), pool])


func _finish() -> void:
	assert(phase != Phase.END and settlement.is_empty())
	phase = Phase.END
	actor = -1
	settlement = Score.settle(life, pool, wall.dealer, result, tenpai)
	life = settlement.after.duplicate()
	pool = settlement.pool


func act(seat: int, action: StringName, id := -1) -> bool:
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
			_call(options[id])
			return true
		&"pass":
			if phase not in [Phase.RESPONSE, Phase.KAN_RESPONSE] or seat != actor or id != -1:
				return false
			_resolve_response()
		_:
			return false
	history.append([action, seat, id])
	if phase == Phase.SELECT and picks[0].locked and picks[1].locked:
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
		ippatsu[declaring] = true
		life[declaring] -= 1
		pool += 1
		declaring = -1


func _uninterrupted() -> bool:
	return melds[0].is_empty() and melds[1].is_empty()


func can_declare(seat: int, id: int) -> bool:
	if phase != Phase.DISCARD or actor != seat or drawn < 0 or riichi[seat]:
		return false
	if wall.live.size() < 4 or life[seat] < 2 or not Yaku.closed(melds[seat]):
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
	score.action = &"tsumo" if phase == Phase.DISCARD else (&"chankan" if phase == Phase.KAN_RESPONSE else &"ron")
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
		claimed = rivers[1 - actor].pop_back()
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
	if not riichi[actor]:
		missed[actor] = false
	hands[actor].sort()
	drawn = wall.supplement() if replacement else wall.live.pop_front()
	last_normal = not replacement and wall.live.is_empty()
	hands[actor].append(drawn)
	phase = Phase.DISCARD
	history.append([&"rinshan" if replacement else &"draw", actor, drawn])


func view(seat: int) -> Dictionary:
	assert(seat == 0 or seat == 1)
	var pick = picks[seat]
	var selecting: bool = phase == Phase.SELECT and not pick.locked
	return {
		"phase": phase, "dealer": wall.dealer, "remaining": wall.live.size(),
		"offer": _offer(seat), "result": result.duplicate(true),
		"settlement": settlement.duplicate(true),
		"riichi": riichi.duplicate(), "declaring": declaring, "pool": pool, "life": life.duplicate(),
		"double_riichi": double_riichi.duplicate(),
		"first_uninterrupted": discards[seat].is_empty() and _uninterrupted(),
		"may_declare": seat == actor and phase == Phase.DISCARD and drawn >= 0 and not riichi[seat]
			and life[seat] >= 2 and wall.live.size() >= 4 and Yaku.closed(melds[seat]),
		"indicator": -1 if phase == Phase.SELECT else wall.dead[4],
		"indicators": [] if phase == Phase.SELECT else wall.indicators(),
		"melds": melds.duplicate(true), "options": _options(seat),
		"pending_tile": -1 if pending.is_empty() else pending.use[0],
		"rinshan": rinshan, "blocked": blocked.duplicate() if seat == actor else [],
		"hand": hands[seat].duplicate(), "marked": pick.marked.duplicate(),
		"sealed": sealed[seat].duplicate(), "rivers": rivers.duplicate(true),
		"other_count": hands[1 - seat].size(), "other_sealed": sealed[1 - seat].size(),
		"actor": actor, "drawn": drawn if seat == actor else -1,
		"last_discard": last_discard, "tenpai": tenpai.duplicate(),
		"can_select": selecting, "can_confirm": selecting and pick.ready(),
		"can_discard": phase == Phase.DISCARD and seat == actor,
		"can_pass": phase in [Phase.RESPONSE, Phase.KAN_RESPONSE] and seat == actor,
	}
