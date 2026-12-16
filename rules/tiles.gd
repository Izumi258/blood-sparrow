extends RefCounted

# 每四个连续编号对应一种牌，首张五筒、五索为赤牌。
const FACES = [
	"一万", "九万",
	"一筒", "二筒", "三筒", "四筒", "五筒", "六筒", "七筒", "八筒", "九筒",
	"一索", "二索", "三索", "四索", "五索", "六索", "七索", "八索", "九索",
	"东", "南", "西", "北", "白", "发", "中"
]
const COUNT = 108


static func face(id: int) -> String:
	return FACES[id >> 2]


static func red(id: int) -> bool:
	return id == 24 or id == 60


static func dora(id: int) -> String:
	var kind := id >> 2
	return FACES[{1: 0, 10: 2, 19: 11, 23: 20, 26: 24}.get(kind, kind + 1)]
