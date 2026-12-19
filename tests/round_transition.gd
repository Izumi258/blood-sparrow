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
		var g = table.game
		g.tenpai = [[false,true],[true,false],[true,true]][n % 3]
		g._finish()
		table.refresh()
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
	print("Transition failures: ", failures)
	if failures:
		quit(failures)
		return
	current_scene = table
	paused = true
	root.close_requested.emit()
	root.close_requested.emit()
	create_timer(1.0, true, false, true).timeout.connect(func():
		push_error("暂停时关闭窗口超时")
		quit(1)
	)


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
