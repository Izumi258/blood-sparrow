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
	var fx = shots.finale
	var film := "--film" in OS.get_cmdline_user_args()
	for n in 4:
		Engine.time_scale = 6
		while table.ceremony_active:
			await process_frame
		Engine.time_scale = 1 if film else 4
		var g = table.game
		check(not fx.visible and not fx.is_processing(),"clean deal")
		if not film and n == 0:
			g.life = [300,400]
			table.refresh()
			check(fx.visible,"three life threshold")
			g.life = [400,400]
			table.refresh()
			check(not fx.visible and not fx.is_processing(),"recovery")
		g.life = [[200,700],[700,100],[100,100],[100,500]][n]
		table.refresh()
		# 双心音之间有静默，不能只在计时结束的单帧判断播放状态。
		var heard := false
		var window := create_timer(2.4 if film else 0.24)
		while window.time_left > 0:
			await process_frame
			heard = heard or fx.sound.playing
		check(fx.visible == (n != 1) and fx.is_processing(),"critical warning")
		check(heard == (n != 1),"own pulse only")
		g.tenpai = [[false,true],[true,false],[false,false],[false,true]][n]
		g._finish()
		table.refresh()
		var expected = [&"loss",&"win",&"tie",&"loss"][n]
		var shown := false
		while shots.active:
			await process_frame
			if fx.outcome == &"" or shown:
				continue
			shown = true
			check(fx.outcome == expected and not table.layer.visible,"verdict")
			for seat in 2:
				check(shots.displays[seat].level == 2000-g.life[seat],"all drains complete")
			table.refresh()
			check(fx.outcome == expected,"redraw")
			if n == 3:
				table.start(41,false)
				break
		check(shown and not fx.visible and not fx.sound.playing,"ending cleanup")
		print("Finale ",expected," ",g.life)
		if film:
			await create_timer(0.85).timeout
			if n == 2:
				break
		if n < 3:
			for button in table.layer.get_children():
				if button is Button and button.text in ["再来一场","平局重赛"]:
					button.pressed.emit()
					break
			check(table.game != g and table.game.life == [2000,2000],"restart")
	print("Finale failures: ",failures)
	quit(failures)
