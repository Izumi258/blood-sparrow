extends RefCounted

const Tiles = preload("res://rules/tiles.gd")

var dealer: int
var live: Array
var dead: Array
var unused: Array
var kans := 0


func can_kan() -> bool:
	return kans < 4 and not live.is_empty() and dead.size() == 14


func supplement() -> int:
	assert(can_kan())
	var id: int = dead[kans]
	dead[kans] = live.pop_back()
	kans += 1
	return id


func indicators() -> Array:
	# 前四张为岭上牌，之后表、里指示牌交错排列。
	return dead.slice(4, 5 + kans * 2, 2)


func deal(game_seed: int) -> Array:
	kans = 0
	var rng := RandomNumberGenerator.new()
	rng.seed = game_seed
	dealer = rng.randi_range(0, 1)
	var deck := range(Tiles.COUNT)
	for i in range(deck.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tile: int = deck[i]
		deck[i] = deck[j]
		deck[j] = tile
	live = deck.slice(34, 70)
	dead = deck.slice(70, 84)
	unused = deck.slice(84)
	return [deck.slice(0, 17), deck.slice(17, 34)]
