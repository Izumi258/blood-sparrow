extends RefCounted

var marked := []
var locked := false


func toggle(hand: Array, id: int) -> bool:
	if locked or not hand.has(id):
		return false
	if marked.has(id):
		marked.erase(id)
	elif marked.size() < 4:
		marked.append(id)
	else:
		return false
	return true


func ready() -> bool:
	return not locked and marked.size() == 4


func confirm(hand: Array, sealed: Array) -> bool:
	if not ready():
		return false
	for id in marked:
		hand.erase(id)
		sealed.append(id)
	marked.clear()
	locked = true
	return true
