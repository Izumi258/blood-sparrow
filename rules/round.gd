extends RefCounted

const Wall = preload("res://rules/wall.gd")
const Selection = preload("res://rules/selection.gd")
const Hand = preload("res://rules/hand.gd")
enum Phase { SELECT, DISCARD, RESPONSE, END }

var wall := Wall.new()
var hands: Array
var picks := [Selection.new(), Selection.new()]
var sealed := [[], []]
var rivers := [[], []]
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
			if phase != Phase.DISCARD or seat != actor or not hand.has(id):
				return false
			hand.erase(id)
			hand.sort()
			rivers[seat].append(id)
			last_discard = id
			drawn = -1
			actor = 1 - seat
			phase = Phase.RESPONSE
		&"pass":
			if phase != Phase.RESPONSE or seat != actor or id != -1:
				return false
		_:
			return false
	history.append([action, seat, id])
	if phase == Phase.SELECT and picks[0].locked and picks[1].locked:
		actor = wall.dealer
		_draw()
	elif action == &"pass":
		# 最后一摸仍需舍牌并等待对家响应。
		if wall.live.is_empty():
			tenpai = [Hand.tenpai(hands[0]), Hand.tenpai(hands[1])]
			phase = Phase.END
			actor = -1
			history.append([&"exhaustive_draw", tenpai[0], tenpai[1]])
		else:
			_draw()
	return true


func _draw() -> void:
	drawn = wall.live.pop_front()
	hands[actor].append(drawn)
	phase = Phase.DISCARD
	history.append([&"draw", actor, drawn])


func view(seat: int) -> Dictionary:
	assert(seat == 0 or seat == 1)
	var pick = picks[seat]
	var selecting: bool = phase == Phase.SELECT and not pick.locked
	return {
		"phase": phase, "dealer": wall.dealer, "remaining": wall.live.size(),
		"indicator": -1 if phase == Phase.SELECT else wall.dead[4],
		"hand": hands[seat].duplicate(), "marked": pick.marked.duplicate(),
		"sealed": sealed[seat].duplicate(), "rivers": rivers.duplicate(true),
		"other_count": hands[1 - seat].size(), "other_sealed": sealed[1 - seat].size(),
		"actor": actor, "drawn": drawn if seat == actor else -1,
		"last_discard": last_discard, "tenpai": tenpai.duplicate(),
		"can_select": selecting, "can_confirm": selecting and pick.ready(),
		"can_discard": phase == Phase.DISCARD and seat == actor,
		"can_pass": phase == Phase.RESPONSE and seat == actor,
	}
