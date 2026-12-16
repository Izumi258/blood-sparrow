extends RefCounted

const Wall = preload("res://rules/wall.gd")
const Selection = preload("res://rules/selection.gd")
const Hand = preload("res://rules/hand.gd")
const Calls = preload("res://rules/calls.gd")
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
# 全知回放数据仅供本地调试，不发给界面或 AI。
var history := []


func _init(game_seed: int) -> void:
	hands = wall.deal(game_seed)
	history.append([&"deal", game_seed, wall.dealer])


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
		&"discard":
			if phase != Phase.DISCARD or seat != actor or not hand.has(id) or (id >> 2) in blocked:
				return false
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
			history.append([action, seat, id, options[id].use.duplicate()])
			_call(options[id])
			return true
		&"pass":
			if phase not in [Phase.RESPONSE, Phase.KAN_RESPONSE] or seat != actor or id != -1:
				return false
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
			phase = Phase.END
			actor = -1
			history.append([&"exhaustive_draw", tenpai[0], tenpai[1]])
		else:
			_draw()
	return true


func _options(seat: int) -> Array:
	if seat != actor or wall.live.is_empty():
		return []
	if phase == Phase.RESPONSE and melds[seat].size() < 4:
		return Calls.responses(hands[seat], last_discard, wall.can_kan())
	if phase == Phase.DISCARD and drawn >= 0 and wall.can_kan():
		return Calls.own_kans(hands[seat], melds[seat])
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
	hands[actor].sort()
	drawn = wall.supplement() if replacement else wall.live.pop_front()
	hands[actor].append(drawn)
	phase = Phase.DISCARD
	history.append([&"rinshan" if replacement else &"draw", actor, drawn])


func view(seat: int) -> Dictionary:
	assert(seat == 0 or seat == 1)
	var pick = picks[seat]
	var selecting: bool = phase == Phase.SELECT and not pick.locked
	return {
		"phase": phase, "dealer": wall.dealer, "remaining": wall.live.size(),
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
