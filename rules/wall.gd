extends RefCounted

const Tiles = preload("res://rules/tiles.gd")

var dealer: int
var live: Array
var dead: Array
var unused: Array


func deal(game_seed: int) -> Array:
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
