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


## 顶栏操作已改成按 tooltip 找的图标（二维与三维一致）。
func tool_button(tip: String) -> Button:
	for node in table.layer.get_children():
		if node is Button and node.tooltip_text == tip:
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
	check(tool_button("设置（Esc）") != null, "顶栏有设置入口")
	tool_button("设置（Esc）").pressed.emit()
	await process_frame
	var dialog := settings_dialog()
	check(dialog != null, "设置面板打开")
	check(paused and dialog.can_process() and not table.can_process(),"设置暂停牌局，面板仍可操作")
	var slider := dialog.find_child("volume",true,false) as HSlider
	var boxes: Array = []
	var music := dialog.find_child("music_level",true,false) as HSlider
	var effects := dialog.find_child("effects_level",true,false) as HSlider
	music.value = 27
	effects.value = 63
	for bus in ["Music","SFX","Ambient"]:
		var db := AudioServer.get_bus_volume_db(AudioServer.get_bus_index(bus))
		check(is_equal_approx(db,linear_to_db(0.27 if bus == "Music" else 0.63)),bus)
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
	check(is_equal_approx(fresh.music_level,0.27) and is_equal_approx(fresh.effects_level,0.63),"分轨音量持久化")
	fresh.free()
	var leave: Button = null
	for node in dialog.find_children("*", "Button", true, false):
		if node.text == "返回开始菜单":
			leave = node
	check(leave != null, "暂停面板有返回开始菜单入口")
	if leave != null:
		leave.pressed.emit()
		await process_frame
		var ask: ConfirmationDialog = null
		for node in dialog.get_children():
			if node is ConfirmationDialog and node.title == "返回开始菜单":
				ask = node
		check(ask != null and ask.visible and paused, "返回菜单需要二次确认")
		if ask != null:
			ask.get_cancel_button().pressed.emit()
			await process_frame
			await process_frame
			check(not is_instance_valid(ask) and dialog.visible and paused,"取消离开仍保持暂停")
	dialog.hide()
	await process_frame
	await process_frame
	check(not paused and settings_dialog() == null, "关闭后恢复对局")
	var seed_value := 1
	while preload("res://rules/round.gd").new(seed_value).wall.dealer != 1:
		seed_value += 1
	table.start(seed_value,false)
	for id in table.game.view(0).hand.slice(0,4):
		table.submit(&"toggle",id)
	table.submit(&"confirm")
	check(table.game.actor == 1,"等待对手")
	var before := table.game.view(0)
	table.settings_dialog()
	# 等待时间超过四张封存动画和庄家摸牌的总时长。
	await create_timer(1.8).timeout
	check(table.game.view(0) == before,"等待 AI 时暂停，牌局不前进")
	table.pause_dialog.hide()
	await create_timer(1.8).timeout
	check(table.game.view(0) != before,"恢复后对手继续打牌")
	var old_round: WeakRef = weakref(table.game)
	print("Leaving round ",table.game.get_instance_id())
	table.queue_free()
	await process_frame
	check(old_round.get_ref() == null,"销毁牌桌后释放等待中的牌局")
	var scene = load("res://demo/table.tscn").instantiate()
	scene.settings_path = PATH
	scene.playtest = Playtest.new("")
	root.add_child(scene)
	var esc := InputEventKey.new()
	esc.pressed = true
	esc.keycode = KEY_ESCAPE
	scene._unhandled_input(esc)
	check(paused and scene.ceremony_active,"起牌中暂停")
	var reduced = scene.pause_dialog.find_children("*","CheckBox",true,false).back()
	reduced.button_pressed = true
	Engine.time_scale = 12
	await create_timer(6.0).timeout
	check(scene.ceremony_active,"暂停不推进仪式")
	if "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.work/pause.png")
	scene.pause_dialog.push_input(esc)
	await process_frame
	check(not paused,"Esc 恢复")
	if paused:
		scene.pause_dialog.hide()
	await create_timer(7.0).timeout
	check(not scene.ceremony_active and not paused,"恢复发牌")
	scene.game.life = [2,7]
	scene.refresh()
	await process_frame
	await process_frame
	check(scene.shots.finale.modulate.a == 0 and scene.shots.camera.position == scene.shots.home.origin,"减弱特效")
	scene.game.tenpai = [false,true]
	scene.game._finish()
	scene.refresh()
	await create_timer(1.5).timeout
	scene.settings_dialog()
	var pose: Transform3D = scene.shots.camera.transform
	await create_timer(4.0).timeout
	check(pose == scene.shots.camera.transform and scene.shots.active,"暂停冻结结算镜头")
	scene.pause_dialog.hide()
	await create_timer(10.0).timeout
	check(not scene.shots.active and scene.layer.visible,"恢复后结算完成")
	var last_round: WeakRef = weakref(scene.game)
	print("Leaving finale ",scene.game.get_instance_id())
	scene.queue_free()
	await process_frame
	check(last_round.get_ref() == null,"终局退出释放牌局")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	print("Settings checks: %d, failures: %d" % [checks, failures])
	if failures:
		quit(1)
	else:
		root.close_requested.emit()
