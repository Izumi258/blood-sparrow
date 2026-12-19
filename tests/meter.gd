extends SceneTree


func _init() -> void:
	run.call_deferred()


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
	await create_timer(0.6).timeout
	ok = ok and player.amount == 200
	print("Meter check: ",ok)
	if ok:
		current_scene = table
		root.close_requested.emit()
	else:
		quit(1)
