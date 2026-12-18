extends SceneTree

const Table = preload("res://table.gd")
const Playtest = preload("res://rules/playtest.gd")
var table: Table
var failures := 0
var checks := 0
const PATH := "user://test_settings.json"


func _init() -> void:
	run.call_deferred()


func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(description)


func find_button(title: String) -> Button:
	for node in table.layer.get_children():
		if node is Button and node.text == title:
			return node
	return null


func settings_dialog() -> AcceptDialog:
	for node in table.get_children():
		if node is AcceptDialog and node.title == "设置":
			return node
	return null


func run() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	table = load("res://table.tscn").instantiate()
	table.playtest = Playtest.new("")
	table.settings_path = PATH
	root.add_child(table)
	await process_frame
	check(is_equal_approx(table.volume, 0.8), "默认音量 80%")
	check(find_button("设置") != null, "顶栏有设置入口")
	find_button("设置").pressed.emit()
	await process_frame
	var dialog := settings_dialog()
	check(dialog != null, "设置面板打开")
	var slider: HSlider
	var boxes: Array = []
	for node in dialog.find_children("*", "HSlider", true, false):
		slider = node
	for node in dialog.find_children("*", "CheckBox", true, false):
		boxes.append(node)
	check(slider != null and boxes.size() == 3, "音量滑条与三个开关放在一起")
	if slider == null or boxes.size() != 3:
		quit(1)
		return
	slider.value = 35
	check(is_equal_approx(table.volume, 0.35), "滑条写入音量")
	check(is_equal_approx(AudioServer.get_bus_volume_db(0), linear_to_db(0.35)), "Master 音量实时生效")
	var saved = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	check(saved is Dictionary and is_equal_approx(float(saved.volume), 0.35), "音量写入设置文件")
	boxes[0].button_pressed = false
	check(table.sound_on == false, "面板关闭声音")
	check(AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")), "声音总线静音")
	boxes[1].button_pressed = false
	check(table.guide_enabled == false, "面板关闭提示")
	check(not table.bottom_hints and not boxes[2].button_pressed, "底部操作提示默认关闭")
	check(find_button("确认封存") != null, "提示隐藏时仍可操作")
	boxes[2].button_pressed = true
	check(table.bottom_hints and not table.guide_enabled, "底部提示独立开关")
	var fresh := Table.new()
	fresh.settings_path = PATH
	fresh.load_settings()
	check(is_equal_approx(fresh.volume, 0.35) and not fresh.sound_on and not fresh.guide_enabled, "重开后恢复音量、声音、提示")
	check(fresh.bottom_hints, "底部提示偏好持久化")
	fresh.free()
	dialog.hide()
	await process_frame
	await process_frame
	check(settings_dialog() == null, "关闭后面板释放")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	print("Settings checks: %d, failures: %d" % [checks, failures])
	quit(0 if failures == 0 else 1)
