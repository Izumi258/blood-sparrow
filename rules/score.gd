extends RefCounted


# 役番由后续役种模块提供。返回 0 表示无有效得分，不能据此结算。
static func damage(yaku_han: int, bonus_han: int, dealer: bool, yakuman := false) -> int:
	if bonus_han < 0 or yaku_han < 0 or (not yakuman and yaku_han == 0):
		return 0
	var han := yaku_han + bonus_han
	var base := han
	if yakuman or han >= 13:
		base = 12
	elif han >= 11:
		base = 10
	elif han >= 8:
		base = 8
	elif han >= 6:
		base = 6
	return base + int(dealer)
