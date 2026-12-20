extends SceneTree

const Round = preload("res://rules/round.gd")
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
	Engine.time_scale = 6
	while table.ceremony_active:
		await process_frame
	var film := "--film" in OS.get_cmdline_user_args()
	Engine.time_scale = 1 if film else 3
	for n in 4:
		var seat := n % 2
		var g := Round.new(19)
		table.game = g
		g.actor = seat
		g.riichi[seat] = n != 2
		g.pool = int(g.riichi[seat])
		g.life[seat] -= g.pool
		g.wall.dead = [16,17,18,19,80,44,65,92,100,71,83,85,86,87]
		g.wall.kans = 2
		g.wall.live.resize(29)
		g.hands[seat] = [48,52,56,68,72,76,96,97]
		g.hands[1-seat] = [0,1,2,3,4,5,6,7,20,21,22,23,24]
		g.melds[seat] = [{"action":&"ankan","tiles":[8,9,10,11],"claimed":-1},
			{"action":&"ankan","tiles":[12,13,14,15],"claimed":-1}]
		if seat == 0:
			g.phase = Round.Phase.DISCARD
			g.drawn = 97
		else:
			g.phase = Round.Phase.RESPONSE
			g.last_discard = g.hands[seat].pop_back()
			g.rivers[0] = [97]
		var shots = table.shots
		if film:
			var before := g.view(0)
			before.riichi = [false,false]
			before.life = [2000,2000]
			table.play_cues(before,g.view(0))
		table.refresh()
		check(shots.stamp.visible == (n != 2),"accepted riichi")
		var strike = shots.strike
		table.refresh()
		check(shots.strike == strike,"no repeated stamp")
		await create_timer(1.6 if film else 0.42).timeout
		if seat == 0:
			table.submit(&"tsumo")
		else:
			check(g.act(1,&"ron"),"ron")
			table.refresh()
		check(not shots.stamp.visible,"clear declaration on win")
		var fx = shots.reveal
		if fx == null:
			push_error("missing reveal")
			quit(1)
			return
		check(fx.pairs.size() == (0 if n==2 else 3),"riichi only")
		if n != 2:
			check(fx.increments.back().ends_with("+%d 番" % g.result.ura), "ura total")
		check(fx.row[0][0].basis.z.y < 0.01,"upright")
		if seat:
			check(fx.row.back()[0].position.z > 0,"ron from river")
		if n==3:
			table.start(10,false)
			check(shots.reveal==null and not shots.active,"cancel")
			break
		var seen := 0
		var scored := false
		var impact := false
		var fallen := false
		var lifted := false
		var tipped := false
		while shots.reveal != null:
			if fx.elapsed >= 0.82 and fx.elapsed < 1.05:
				impact = fx.sounded and shots.camera.fov < 36.0
			check(not table.layer.visible and not shots.pump.playing,"early settlement")
			for i in fx.pairs.size():
				var pair: Array = fx.pairs[i]
				var top: Node3D = pair[0]
				var under: Node3D = pair[1]
				var phase: float = (fx.elapsed-fx.FIRST)/fx.FLIP-floori(i/2.0)
				if phase < 0.44:
					check((top.position-under.position).is_equal_approx(Vector3.UP*0.0165),"carry both tiles")
				if phase >= 0.40 and phase <= 0.44:
					check(absf(under.position.z-0.307)<0.001,"stack lands by rail")
				if phase > 0.52 and phase < 0.59:
					check(top.position.y>0.027 and top.position.z<under.position.z,"提起表牌移向旁边")
				if phase <= 0.70:
					check(under.basis.z.y < -0.999,"表牌放稳前不翻里牌")
				if phase >= 0.67:
					check(top.transform.is_equal_approx(pair[2]),"翻里牌时表牌已落定")
				if phase > 0.75 and phase < 0.81:
					check(under.position.y>0.031,"弹翻中段明显离桌")
				if phase >= 0.874:
					check(under.basis.z.y>0.99,"落桌音响起时里牌已翻正")
				if phase > 0.73 and phase < 0.86:
					check(under.basis.z.z>0 and under.position.y>0.009,"里牌下端向上掀起")
					var extent := 0.014*absf(under.basis.y.z)+0.00825*absf(under.basis.z.z)
					check(under.position.z-extent>top.position.z+0.014 or under.position.y>0.033,"翻转避开表牌")
				if phase >= 0.95:
					check(under.position.z>top.position.z+0.028,"ura settles by rail")
				if phase >= 1.0:
					check(top.transform.is_equal_approx(pair[2]) and under.transform.is_equal_approx(pair[3]),"pair settled")
			if fx.flipped > seen:
				seen = mini(seen+2,fx.pairs.size())
				check(fx.flipped == seen,"order")
				if seen < fx.pairs.size():
					check(fx.pairs[seen][1].basis.z.y < -0.99,"early indicator")
				if seen == 2 and not film:
					table.refresh()
			# 推倒收尾、横转开始之前：和牌张与整排同向平放，此时还没横过来。
			if fx.elapsed > fx.SIDE-0.12 and fx.elapsed < fx.SIDE:
				var lying: Node3D = fx.row.back()[0]
				check(absf(lying.basis.x.z) < 0.01 and lying.basis.z.y > 0.99,
					"winning tile falls with the row")
				fallen = true
			if fx.elapsed > 0.57 and fx.elapsed < 0.80:
				var first: Node3D = fx.row[0][0]
				var edge := first.transform * Vector3(0,-0.014,-0.00825)
				check(absf(edge.y)<0.00001 and absf(absf(edge.z)-0.258)<0.00001,"pivot stays on felt")
				tipped = true
			if fx.elapsed > fx.SIDE+0.15 and fx.elapsed < fx.SIDE+0.27:
				var airborne: Node3D = fx.row.back()[0]
				check(airborne.position.y > 0.045 and absf(airborne.basis.x.z) > 0.1,"turn above row")
				lifted = true
			if fx.elapsed > fx.count_at + 0.25:
				scored = not fx.score.text.is_empty()
				check(fx.row[0][0].basis.z.y > 0.99, "row flat")
				# 和牌张在列尾横置 90°，与相邻牌留出完整宽度，不重叠。
				var last: Node3D = fx.row.back()[0]
				var next: Node3D = fx.row[fx.row.size()-2][0]
				check(fx.landed and last.transform.is_equal_approx(fx.side_end),"settled in slot")
				check(absf(last.basis.x.z) > 0.99, "winning tile sideways")
				check(absf(next.basis.x.z) < 0.01, "other tiles face player")
				check(absf(last.position.x-next.position.x) > 0.024, "sideways tile keeps a gap")
			await process_frame
		check(tipped and fallen and lifted, "tip, rest and lift")
		check(impact and scored and seen == g.result.ura_indicators.size(),"complete")
		var loss := false
		while shots.active:
			if shots.vital.visible:
				loss = shots.vital.text.contains("%04d   /   2000" % g.life[1-seat])
			await process_frame
		check(loss and not shots.vital.visible,"remaining life and reset")
		check(table.layer.visible and not shots.focus.visible,"return")
		print("Reveal ",n," indicators ",seen," han ",g.result.han)
		if film:
			await create_timer(1.2).timeout
			break
	print("Reveal failures: ",failures)
	quit(failures)
