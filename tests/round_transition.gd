extends SceneTree

var failures := 0


func _init() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func run() -> void:
	var table = load("res://demo/table.tscn").instantiate()
	table.playtest = preload("res://rules/playtest.gd").new("")
	table.settings_path = ""
	Engine.time_scale = 4
	root.add_child(table)
	await create_timer(2.0).timeout
	var stale = weakref(table.blocker)
	table.retry()
	await create_timer(3.5).timeout
	check(table.ceremony_active, "previous timer interrupted new deal")
	check(stale.get_ref() == null, "previous input blocker leaked")
	for n in 6:
		if not await ready_for_play(table):
			return
		# 上一局结算时淡出的背景音乐应在下一局开局重新响起，并回到常规曲目。
		if n > 0:
			check(table.sfx.music != null and table.sfx.music.playing and not table.sfx.music_settled,
				"下一局继续播放背景音乐")
			check(table.sfx.music_path == table.sfx.BGM_PATH, "下一局回到常规曲目")
		var g = table.game
		if n == 1:
			var opening_life = g.life.duplicate()
			var seed_before = table.duel.round_seed
			var discarded: WeakRef = weakref(g)
			g.tenpai = [true,false]
			g._finish()
			table.refresh()
			await create_timer(0.7).timeout
			check(table.shots.active, "重试前应处于结算动画中")
			table.retry()
			g = table.game
			if not await ready_for_play(table):
				return
			check(discarded.get_ref() == null, "重试后旧牌局未释放")
			check(table.duel.number == 2 and table.duel.round_seed == seed_before, "重试改变局号或种子")
			check(g.life == opening_life and g.view(0).can_select, "重试未恢复局初生命和选牌状态")
		g.tenpai = [[false,true],[true,false],[true,true]][n % 3]
		g._finish()
		table.refresh()
		check(table.sfx.music_settled, "结算时背景音乐开始淡出")
		if not await ready_for_play(table):
			return
		var next: Button
		for child in table.layer.get_children():
			if child is Button and child.text == "下一局":
				next = child
		if next == null:
			push_error("missing next button")
			quit(1)
			return
		var point := next.get_global_rect().get_center()
		for pressed in [true,false]:
			var event := InputEventMouseButton.new()
			event.position = point
			event.button_index = MOUSE_BUTTON_LEFT
			event.pressed = pressed
			root.push_input(event,true)
		await process_frame
		check(table.game != g and table.duel.number == n+2, "next button failed")
		check(table.game.life == g.life, "lost life state")
		print("Transition ", n+1, " life ", table.game.life)
	if not await ready_for_play(table):
		return
	await check_menu_return(table)
	print("Transition failures: ", failures)
	if failures:
		quit(failures)
		return
	var reopened = load("res://demo/table.tscn").instantiate()
	reopened.playtest = preload("res://rules/playtest.gd").new("")
	reopened.settings_path = ""
	unload_current_scene()
	root.add_child(reopened)
	current_scene = reopened
	if not await ready_for_play(reopened):
		return
	paused = true
	root.close_requested.emit()
	root.close_requested.emit()
	create_timer(1.0, true, false, true).timeout.connect(func():
		push_error("暂停时关闭窗口超时")
		quit(1)
	)


func check_menu_return(table) -> void:
	current_scene = table
	var previous: WeakRef = weakref(table.game)
	var old_table: WeakRef = weakref(table)
	table.game.tenpai = [false,true]
	table.game._finish()
	table.refresh()
	await create_timer(0.7).timeout
	table.settings_dialog()
	for leave in [false,true]:
		table.confirm_leave_to_menu()
		await process_frame
		var dialog: ConfirmationDialog
		for child in table.find_children("*", "ConfirmationDialog", true, false):
			if child.title == "返回开始菜单":
				dialog = child
		if dialog == null or not dialog.visible:
			check(false, "未显示离开确认窗")
			return
		if leave:
			dialog.get_ok_button().pressed.emit()
		else:
			dialog.get_cancel_button().pressed.emit()
			await process_frame
			check(paused and table.pause_dialog.visible and table.shots.active, "取消离开应保持结算暂停")
	await process_frame
	await process_frame
	check(not paused and current_scene != null and current_scene.scene_file_path == "res://ui/menu.tscn", "确认离开未恢复菜单")
	check(old_table.get_ref() == null and previous.get_ref() == null, "返回菜单后牌桌或牌局未释放")


func ready_for_play(table) -> bool:
	var deadline := Time.get_ticks_msec() + 20000
	while table.ceremony_active or table.shots.active:
		if Time.get_ticks_msec() > deadline:
			push_error("animation timeout")
			quit(1)
			return false
		await process_frame
	await process_frame
	return true
