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
	elif own.actor == seat and own.phase != Round.Phase.END:
		var plan := decide(own)
		game.act(seat,plan.action,plan.id)


# 一次只决定一个合法动作。规则模拟和实机共用这条路径，计时与表演不消耗随机数。
static func move(action: StringName, id, seconds: float, gesture := &"") -> Dictionary:
	return {"action":action,"id":id,"seconds":seconds,"gesture":gesture}


static func decide(own: Dictionary) -> Dictionary:
	var seat: int = own.actor
	var other := 1-seat
	if own.offer.has("action"):
		return move(own.offer.action,-1,0.38)
	if not own.item_options.is_empty():
		return move(&"item",item_choice(own.item_options),0.58)
	var lead: int = own.life[seat]-own.life[other]
	var threat: bool = own.riichi[other] or own.declaring == other
	# 两组公开副露又进入尾巡时也会起疑，可能高估玩家的进度。
	threat = threat or (own.melds[other].size() >= 2 and own.remaining <= 10)
	var critical: bool = own.life[seat] <= 300
	# 已占优时不为吃碰拆掉门清或给立直方多翻一张杠指示。
	if threat and lead >= 2 and own.can_pass:
		# 不让过牌耗时泄露是否有可鸣的牌。
		if own.declaring == other:
			return move(&"pass",-1,0.72,&"weigh")
		return move(&"pass",-1,0.35)
	if not own.options.is_empty():
		var index := 0
		for i in own.options.size():
			if own.options[i].action in [&"kan", &"ankan", &"kakan"]:
				index = i
				break
		return move(own.options[index].action,index,0.48)
	if own.can_pass:
		return move(&"pass",-1,0.35)
	if own.riichi[seat]:
		return move(&"discard",own.drawn,0.42)

	var id := choose(own)
	var groups: Array = own.melds[seat]
	var ready := leaves_tenpai(own.hand,id,groups)
	var safe := {}
	for tile in own.rivers[other]:
		safe[tile >> 2] = true
	var exposed: bool = threat and not safe.has(id >> 2)
	if exposed and not safe.is_empty():
		var cover := choose(own,safe)
		if safe.has(cover >> 2):
			var still_ready := leaves_tenpai(own.hand,cover,groups)
			# 落后三点以上时保留进攻形。领先两点以上才肯拆听避铳。
			if still_ready or lead >= 200 or (not ready and lead > -300):
				id = cover
				ready = still_ready

	# 同局重试复现表演。听牌更常直视玩家，普通牌也会虚张声势。
	var roll := hash([own.hand,own.rivers,own.remaining]) % 10
	var gesture := &""
	var seconds := 0.60
	if critical and roll < 5:
		gesture = &"strain"
		seconds = 0.96
	elif exposed or (threat and roll < 3):
		gesture = &"weigh"
		seconds = 1.08
	elif roll < (7 if ready else 2):
		gesture = &"press"
		seconds = 0.82
	return move(&"riichi" if own.may_declare and ready else &"discard",id,seconds,gesture)


static func leaves_tenpai(hand: Array, id: int, groups: Array) -> bool:
	var rest := hand.duplicate()
	rest.erase(id)
	return Hand.tenpai(rest,groups)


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
static func choose(view: Dictionary, cover := {}) -> int:
	var intel := _intel(view)
	var danger: Dictionary = intel.danger
	var safe: Dictionary = intel.safe
	safe.merge(cover)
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
