extends Control
## 开始菜单：开始对局 / 退出。BGM 与局内相同；音量与声音沿用 user://settings.json。

const Sfx = preload("res://audio/sfx.gd")
var sfx: Sfx


func _ready() -> void:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "SimHei"])
	theme = Theme.new()
	theme.default_font = font
	var room := preload("res://demo/room.gd").new()
	room.title_view = true
	room.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(room)
	var finish := preload("res://ui/patina.gd").new()
	finish.title_view = true
	add_child(finish)
	sfx = Sfx.new()
	add_child(sfx)
	sfx.music_on()
	if FileAccess.file_exists("user://settings.json"):
		var data = JSON.parse_string(FileAccess.get_file_as_string("user://settings.json"))
		if data is Dictionary:
			AudioServer.set_bus_volume_db(0, linear_to_db(maxf(float(data.get("volume", 0.8)), 0.0001)))
			sfx.set_muted(not bool(data.get("sound_on", true)))
			Sfx.apply_mix(float(data.get("music_level",1.0)),float(data.get("effects_level",1.0)))
	_title("血  雀", 126, 125)
	var sub := Label.new()
	sub.text = "双 人 麻 将 · 生 命 对 决"
	sub.add_theme_font_size_override("font_size", 20)
	sub.add_theme_color_override("font_color", Color("c8a372"))
	sub.position = Vector2(113, 312)
	sub.size = Vector2(400, 40)
	add_child(sub)
	_button("开始对局", Vector2(110, 408), func(): get_tree().change_scene_to_file("res://demo/table.tscn"))
	_button("退出", Vector2(110, 480), func(): get_tree().root.close_requested.emit())


func _title(text: String, font_size: int, y: int) -> void:
	var title := Label.new()
	title.text = text
	var brush := SystemFont.new()
	brush.font_names = PackedStringArray(["KaiTi","STKaiti","Noto Serif SC","SimSun"])
	title.add_theme_font_override("font",brush)
	title.add_theme_color_override("font_shadow_color", Color("681f18"))
	title.add_theme_constant_override("shadow_offset_x", 3)
	title.add_theme_constant_override("shadow_offset_y", 5)
	title.add_theme_font_size_override("font_size", font_size)
	title.add_theme_color_override("font_color", Color("ecdbb3"))
	title.position = Vector2(98, y)
	title.size = Vector2(500, font_size+30)
	add_child(title)


func _button(text: String, at: Vector2, action: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.position = at
	button.size = Vector2(280, 56)
	button.add_theme_font_size_override("font_size", 24)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("61221c") if text == "开始对局" else Color("151b19")
	style.set_border_width_all(1)
	style.border_width_left = 5
	style.border_color = Color("bb8052") if text == "开始对局" else Color("675845")
	button.add_theme_stylebox_override("normal", style)
	var hover := style.duplicate() as StyleBoxFlat
	hover.bg_color = Color("8c3425")
	hover.border_color = Color("ffdb98")
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)
	button.add_theme_stylebox_override("focus", hover)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_color_override("font_color", Color("ebc68a"))
	button.pressed.connect(action)
	add_child(button)
