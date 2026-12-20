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
	root.add_child(table)
	var shots = table.shots
	var cam: Camera3D = shots.camera
	var cases := [[false,false], [false,true], [true,false], [true,true], []]
	for n in cases.size():
		Engine.time_scale = 5
		while table.ceremony_active:
			await process_frame
		Engine.time_scale = 1
		var g = table.game
		if n == 0:
			g.life = [500,400]
		if n == 4:
			g.hands[0] = [8,12,16,20,24,28,48,52,56,68,72,76,96,97]
			g.actor = 0
			g.drawn = 97
			g.phase = preload("res://rules/round.gd").Phase.DISCARD
			g.wall.dead[4] = 21
			g.life = [900,400]
			g.pool = 2
			table.refresh()
			table.submit(&"tsumo")
			check(g.life == [1100,200], "lethal win and recovery")
		else:
			g.tenpai = cases[n]
			g._finish()
			table.refresh()
		var seen := []
		var previous := cam.position
		var deadline := Time.get_ticks_msec() + 20000
		while shots.active:
			await process_frame
			if not shots.active:
				break
			if Time.get_ticks_msec() > deadline:
				push_error("shot timeout")
				quit(1)
				return
			check(not table.layer.visible, "HUD exposed")
			check(cam.position.y > 0.10, "table clearance")
			check(previous.distance_to(cam.position) < 0.18, "camera jump")
			previous = cam.position
			for i in 2:
				var display = shots.displays[i]
				if not display.running or i in seen:
					continue
				var center := cam.unproject_position(shots.meter.face.global_position)
				check(center.distance_to(root.get_visible_rect().size/2) < 3, "off center")
				check(shots.pump.playing, "audio sync")
				seen.append(i)
				if DisplayServer.get_name() != "headless":
					await create_timer(0.55).timeout
					await RenderingServer.frame_post_draw
					root.get_texture().get_image().save_png(OS.get_environment("TEMP")+"/shot%d-%d.png" % [n,i])
					previous = cam.position
				table.refresh()
		check(seen == [[0,1],[0],[1],[],[1]][n], "wrong targets")
		check(cam.transform == shots.home and cam.fov == shots.fov and not shots.focus.visible, "restore")
		check(table.layer.visible, "controls")
		for i in 2:
			check(shots.displays[i].level == 2000-g.life[i], "wrong level")
		print("Round ", n+1, " seats ", seen, " life ", g.life)
		if n == 3:
			table.start(2, false)
		elif n < 3:
			for button in table.layer.get_children():
				if button is Button and button.text == "下一局":
					button.pressed.emit()
					break
			check(table.game != g, "advance")
	print("Shot failures: ", failures)
	quit(failures)
