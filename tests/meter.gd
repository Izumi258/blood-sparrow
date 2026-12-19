extends SceneTree

var failures := 0


func _init() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func capture(view: String) -> void:
	if "--capture" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var path := "res://.work/meter-%s.png" % view
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://.work"))
		if root.get_texture().get_image().save_png(path) != OK:
			push_error(path)


func run() -> void:
	var table = load("res://demo/table.tscn").instantiate()
	table.playtest = preload("res://rules/playtest.gd").new("")
	table.settings_path = ""
	root.add_child(table)
	Engine.time_scale = 6
	while table.ceremony_active:
		await process_frame
	Engine.time_scale = 1
	var g = table.game
	var shots = table.shots
	var player = shots.displays[0]
	var enemy = shots.displays[1]
	# 屏幕布局：名字缩小后左对齐贴左上角，名字与示数之间有一条分隔线；
	# 示数为上下两行分数，分子是已抽出的血量，分母是致死血量。
	check(player.marks.size() == player.NAMES[player.seat].length() and player.marks[0].position.x < -0.04,
		"名字左对齐到屏幕左侧")
	check(player.marks[0].scale.x < 0.011, "名字字号缩小")
	check(player.rules.size() == 2 and player.rules[0].position.y < player.NAME_Y
		and player.rules[0].position.y > player.digits[0].position.y, "名字与示数之间有分隔线")
	check(player.digits.size() == 8 and player.digits[0].position.y > player.digits[4].position.y,
		"示数为分子在上、分母在下的分数")
	check(player.LIMIT == 1200, "分母为满血 12 点的致死血量")
	check(player.scanline != null, "示数管有 CRT 扫描线")
	g.life = [9,5]
	table.refresh()
	await create_timer(0.6).timeout
	await capture("desk")
	g.tenpai = [true,false]
	g._finish()
	table.refresh()
	var seen := false
	while shots.active:
		await process_frame
		if not seen and enemy.running and enemy.amount > 735:
			seen = enemy.lamp.visible and not player.running and player.amount == 300
			await capture("close")
	var ok: bool = seen and not enemy.running and enemy.amount == (12-g.life[1])*100
	player.sync(10)
	await create_timer(0.2).timeout
	check(player.jitter > 0.0 and player.numerals.position != Vector3.ZERO, "读数变化时屏幕轻微抖动")
	await create_timer(0.6).timeout
	check(player.numerals.position == Vector3.ZERO, "抖动结束后归位")
	ok = ok and player.amount == 200
	ok = ok and failures == 0
	print("Meter check: ",ok)
	if ok:
		current_scene = table
		root.close_requested.emit()
	else:
		quit(1)
