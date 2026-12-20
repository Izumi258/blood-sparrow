extends Control

var level := 0.0


static func mount(layer: Control, seat: int, life: int) -> void:
	var jar := new()
	jar.name = "BloodJar%d" % seat
	jar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	jar.position = Vector2(36, 310 if seat == 0 else 96)
	jar.size = Vector2(30, 84)
	layer.add_child(jar)
	var table := layer.get_parent()
	var key := "blood_level_%d" % seat
	var target := clampi(life, 0, 2000)
	jar.level = float(table.get_meta(key, target))
	table.set_meta(key, target)
	if jar.level != target:
		jar.create_tween().tween_method(jar.set_level, jar.level, float(target), 0.45)


func set_level(value: float) -> void:
	level = value
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(1, 4, 28, 76), Color("061819aa"))
	draw_rect(Rect2(2, 5, 26, 74), Color("a9dedc"), false, 1)
	var h := level / 2000.0 * 72.0
	if h > 0:
		var top := 78.0 - h
		draw_rect(Rect2(3, top, 24, h), Color("9f1026"))
		draw_rect(Rect2(8, top, 14, h), Color("cb1b34"))
		draw_rect(Rect2(3, top, 24, minf(h, 2)), Color("ff927c"))
	for i in range(1, 20):
		var y := 78 - i * 3.6
		draw_rect(Rect2(17 if i % 5 == 0 else 22, y, 10 if i % 5 == 0 else 5, 1), Color("fff2cc"))
	draw_rect(Rect2(5, 7, 3, 68), Color("ffffff66"))
	draw_rect(Rect2(10, 8, 1, 18), Color("ffffff99"))
	for y in [0, 78]:
		draw_rect(Rect2(0, y, 30, 6), Color("816445"))
		draw_rect(Rect2(1, y + 1, 28, 2), Color("e1c28b"))
