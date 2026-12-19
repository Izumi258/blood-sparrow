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
	room.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(room)
	sfx = Sfx.new()
	add_child(sfx)
	sfx.music_on()
	if FileAccess.file_exists("user://settings.json"):
		var data = JSON.parse_string(FileAccess.get_file_as_string("user://settings.json"))
		if data is Dictionary:
			AudioServer.set_bus_volume_db(0, linear_to_db(maxf(float(data.get("volume", 0.8)), 0.0001)))
			sfx.set_muted(not bool(data.get("sound_on", true)))
			Sfx.apply_mix(float(data.get("music_level",1.0)),float(data.get("effects_level",1.0)))
	_title("死  和", 96, 170)
	var sub := Label.new()
	sub.text = "双 人 麻 将 · 生 命 对 决"
	sub.add_theme_font_size_override("font_size", 22)
	sub.add_theme_color_override("font_color", Color("9fbeb5"))
	sub.position = Vector2(440, 300)
	sub.size = Vector2(400, 40)
	add_child(sub)
	_button("开始对局", Vector2(500, 400), func(): get_tree().change_scene_to_file("res://demo/table.tscn"))
	_button("退出", Vector2(500, 480), func(): get_tree().root.close_requested.emit())


func _title(text: String, font_size: int, y: int) -> void:
	var title := Label.new()
	title.text = text
	title.add_theme_font_size_override("font_size", font_size)
	title.add_theme_color_override("font_color", Color("ebc68a"))
	title.position = Vector2(0, y)
	title.size = Vector2(1280, font_size+30)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(title)


func _button(text: String, at: Vector2, action: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.position = at
	button.size = Vector2(280, 56)
	button.add_theme_font_size_override("font_size", 24)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("204944")
	style.set_corner_radius_all(8)
	button.add_theme_stylebox_override("normal", style)
	var hover := StyleBoxFlat.new()
	hover.bg_color = Color("2c5f57")
	hover.set_corner_radius_all(8)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_color_override("font_color", Color("ebc68a"))
	button.pressed.connect(action)
	add_child(button)
