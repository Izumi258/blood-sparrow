extends RefCounted

const Tiles = preload("res://rules/tiles.gd")
const Round = preload("res://rules/round.gd")
const Hand = preload("res://rules/hand.gd")
const Items = preload("res://rules/items.gd")

# 道具使用优先级：先保证生存，再抢道具，最后取情报。
const ITEM_ORDER := [&"bandage", &"amulet", &"magnet", &"glasses", &"radio", &"bronze"]


static func play(game: Round, seat := 1) -> void:
	var own := game.view(seat)
	if own.can_select:
		for i in 4:
			game.act(seat, &"toggle", choose(game.view(seat)))
		game.act(seat, &"confirm")
	elif own.offer.has("action"):
		game.act(seat, own.offer.action)
	elif not own.item_options.is_empty():
		# 一次调用只做一个道具动作并立即返回，让牌桌能展示使用后的中间状态。
		game.act(seat, &"item", item_choice(own.item_options))
	elif not own.options.is_empty():
		var index := 0
		for i in own.options.size():
			if own.options[i].action in [&"kan", &"ankan", &"kakan"]:
				index = i
				break
		game.act(seat, own.options[index].action, index)
	elif own.can_pass:
		game.act(seat, &"pass")
	elif own.can_discard:
		var id: int = own.drawn if own.riichi[seat] else choose(own)
		if id < 0:
			# 兜底：choose 必须返回合法手牌；即便评分异常也不得空转（H-1）。
			for tile in own.hand:
				if not (tile in own.marked) and not ((tile >> 2) in own.blocked):
					id = tile
					break
		var declare: bool = own.may_declare and game.can_declare(seat, id)
		game.act(seat, &"riichi" if declare else &"discard", id)


static func item_choice(options: Array) -> StringName:
	for key in ITEM_ORDER:
		if key in options:
			return key
	return options[0]


# 只读取本人视图中的情报：老花镜揭示对手手牌、收音机报告对手听牌、铜镜看到牌墙顶。
# 没有这些新字段或字段为空时返回空字典，保证无道具时选择结果与旧版完全一致。
static func _intel(view: Dictionary) -> Dictionary:
	var danger := {}
	var safe := {}
	var upcoming := {}
	var me: int = view.get("actor", -1)
	if me < 0 or me > 1:
		return {"danger": danger, "safe": safe, "upcoming": upcoming}
	var glimpse: Dictionary = view.get("glimpse", {})
	if not glimpse.is_empty() and int(glimpse.get("seat", -1)) == 1 - me:
		# 已知对手手牌时，避免打出会立即成全对手和牌的牌。
		var known: Array = glimpse.get("hand", [])
		var groups: Array = view.get("melds", [[], []])
		var meld_count: int = groups[1 - me].size() if groups.size() == 2 else 0
		for id in view.hand:
			if id in view.marked or (id >> 2) in view.blocked:
				continue
			if Hand.complete(known + [id], meld_count):
				danger[id >> 2] = 100
	var radio: Dictionary = view.get("radio", {})
	if not radio.is_empty() and int(radio.get("shanten", -1)) == 0:
		# 收音机报告对手已听牌：优先打对手舍过的安全牌（振听）。
		var rivers: Array = view.get("rivers", [[], []])
		if rivers.size() == 2:
			for tile in rivers[1 - me]:
				safe[tile >> 2] = true
	var peek: Array = view.get("peek", [])
	for tile in peek:
		upcoming[tile >> 2] = upcoming.get(tile >> 2, 0) + 1
	return {"danger": danger, "safe": safe, "upcoming": upcoming}


# 原型先舍孤张，保留赤牌、对子和相邻数牌。只使用本人视图。
static func choose(view: Dictionary) -> int:
	var intel := _intel(view)
	var danger: Dictionary = intel.danger
	var safe: Dictionary = intel.safe
	var upcoming: Dictionary = intel.upcoming
	var choice := -1
	# 初值必须大于任何可能得分：危险牌加 100 后仍可能 >= 100（H-1：全危险牌时曾返回 -1）。
	var lowest := 1 << 30
	var safe_choice := -1
	var safe_lowest := 1 << 30
	for id in view.hand:
		if id in view.marked or (id >> 2) in view.blocked:
			continue
		var kind: int = id >> 2
		var score := 4 if Tiles.red(id) else 0
		for other in view.hand:
			if other == id or other in view.marked:
				continue
			var k: int = other >> 2
			if k == kind:
				score += 5
			elif kind >= 2 and kind < 20 and k >= 2 and k < 20 and (k - 2) / 9 == (kind - 2) / 9:
				score += maxi(0, 3 - absi(k - kind))
		score += danger.get(kind, 0)
		if upcoming.has(kind):
			score += 2 * upcoming[kind]
		if safe.has(kind) and score < safe_lowest:
			safe_lowest = score
			safe_choice = id
		if score < lowest:
			lowest = score
			choice = id
	if safe_choice >= 0:
		return safe_choice
	return choice
