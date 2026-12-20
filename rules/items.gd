extends RefCounted

# 六件消耗道具的静态定义。库存一律按 KEYS 的顺序计数：
# [glasses, bronze, radio, magnet, amulet, bandage]，双方各一份。
const GLASSES := &"glasses"   # 老花镜：查看对手手牌，持续到本次出牌结束
const BRONZE := &"bronze"     # 铜镜：查看牌墙顶接下来两张常规牌
const RADIO := &"radio"       # 收音机：得知对手当前向听数
const MAGNET := &"magnet"     # 磁铁：从对手道具栏随机夺取一件
const AMULET := &"amulet"     # 护身符：下一次和牌伤害抵消 300cc 并消失
const BANDAGE := &"bandage"   # 绷带：回复 200cc 生命，不超过上限 2000cc
const KEYS: Array[StringName] = [GLASSES, BRONZE, RADIO, MAGNET, AMULET, BANDAGE]
const MAX_ITEMS := 6          # 每方最多持有 6 件
const MAX_COPIES := 2         # 每种最多持有 2 件
const DEAL_COUNT := 2         # 每小局每方补 2 件
const MAX_LIFE := 2000        # 生命上限（cc）
const HEAL := 200             # 绷带回血
const GUARD := 300            # 护身符抵消伤害


static func index_of(key: StringName) -> int:
	return KEYS.find(key)


static func display(key: StringName) -> String:
	match key:
		GLASSES:
			return "老花镜"
		BRONZE:
			return "铜镜"
		RADIO:
			return "收音机"
		MAGNET:
			return "磁铁"
		AMULET:
			return "护身符"
		BANDAGE:
			return "绷带"
	return ""


static func short_name(key: StringName) -> String:
	match key:
		GLASSES:
			return "花镜"
		BRONZE:
			return "铜镜"
		RADIO:
			return "收音"
		MAGNET:
			return "磁铁"
		AMULET:
			return "护符"
		BANDAGE:
			return "绷带"
	return ""


static func hint(key: StringName) -> String:
	match key:
		GLASSES:
			return "查看对手手牌，持续到本次出牌结束"
		BRONZE:
			return "查看牌墙顶接下来两张常规牌"
		RADIO:
			return "得知对手当前向听数"
		MAGNET:
			return "从对手道具栏随机夺取一件（己方每种最多 2 件、最多 6 件）"
		AMULET:
			return "下一次受到的和牌伤害抵消 300cc 并消失"
		BANDAGE:
			return "回复 200cc 生命，不超过上限 2000cc"
	return ""
