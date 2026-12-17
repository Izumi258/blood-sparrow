extends "res://table.gd"

var desk := preload("res://demo/desk.gd").new()
var latest := -1


func _ready() -> void:
	desk.name = "Desk"
	add_child(desk)
	super()


func draw_surface() -> void:
	desk.clear_tiles()
	latest = game.view(0).last_discard
	panel(Rect2(0,0,1280,75), INK, 0)
	panel(Rect2(0,607,1280,113), INK, 0)


func use_river_frame() -> bool:
	return false


func refresh() -> void:
	super()
	for key in pieces:
		if key is String and key.begins_with("back"):
			var back: Control = pieces[key]
			back.hide()
			desk.bind_tile(back, true)


# 字面、提示、点击与手部动画沿用二维控件，牌体由相机投影定位。
func tile(id: int, x: int, y: int, small := true, callback := Callable(), marked := false, narrow := false, size_override := Vector2.ZERO, rotation := 0.0) -> void:
	super(id, x, y, small, callback, marked, narrow, size_override, rotation)
	var node: Button = pieces[id]
	for state in ["normal","disabled","hover","pressed"]:
		var tint := Color(1,0.68,0.16,0.42) if state in ["hover","pressed"] else Color.TRANSPARENT
		node.add_theme_stylebox_override(state, style(tint, 3))
	desk.bind_tile(node, false, marked, size_override != Vector2.ZERO and id == latest)
