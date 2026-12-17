extends RefCounted

const Round = preload("res://rules/round.gd")

var current: Round
var number := 1
var round_seed: int
var items_enabled := true
var _rng := RandomNumberGenerator.new()
var _opening := {}


func _init(value: int, with_items := true) -> void:
	items_enabled = with_items
	_rng.seed = value
	round_seed = value
	_opening = {"with_items": items_enabled}
	current = Round.new(round_seed, _opening)


func retry() -> void:
	# 只回到当前局开头，不重新随机庄家，也不消耗下一局的种子。
	current = Round.new(round_seed, _opening)


func advance() -> bool:
	if current.phase != Round.Phase.END or current.settlement.outcome != &"continue":
		return false
	var end := current.settlement
	_opening = {"dealer": end.next_dealer, "life": end.after.duplicate(), "pool": end.pool,
		"with_items": items_enabled,
		"items": [current.items[0].duplicate(), current.items[1].duplicate()],
		"amulet": current.amulet.duplicate()}
	number += 1
	round_seed = _rng.randi()
	current = Round.new(round_seed, _opening)
	return true
