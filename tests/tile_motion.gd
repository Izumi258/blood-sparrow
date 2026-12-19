extends SceneTree

const Round = preload("res://rules/round.gd")
var table
var failures := 0


func _init() -> void:
	run.call_deferred()


func check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		push_error(detail)


# Drive both seats through the actual rules without letting an AI timer pick the next action.
func step(action: StringName, key, source, index := -1) -> void:
	var g: Round = table.game
	var old: Dictionary = table.pieces
	var before := g.view(0)
	var origin: Transform3D = old[source] if old[source] is Transform3D else old[source].get_meta("rest_pose")
	if not g.act(g.actor, action, index):
		check(false, "illegal fixture " + str(action))
		return
	var after := g.view(0)
	table.refresh()
	table.play_cues(before, after)
	# 岭上补牌：摸出的岭上牌来自王山，补入的是牌尾最后一张，落回同一墩。
	var refill: Node3D = table.pieces.get("refill")
	var refill_end: Vector3 = refill.position if refill else Vector3.ZERO
	var refill_start: Vector3 = old.get("tail_pose", Transform3D()).origin
	var rinshan_slot: Vector3 = old.get("dead_pose", Transform3D()).origin
	var delay: float = table.play_hands(old, table.pieces, before, after)
	if action == &"discard" and before.actor == 0:
		check(table.room.glance_time > 0 and table.room.glance_side < 0,"对手追视玩家首张舍牌")
	if key is String and key == "draw":
		key = after.drawn
	var node: Control = table.pieces[key]
	var body: Node3D = table.desk.bindings[node]
	check(body.transform.is_equal_approx(origin), "source " + str(action))
	check(delay > 0 and table.layer.has_node("TileMotion"), "guard")
	var target: Transform3D = node.get_meta("rest_pose")
	if after.rinshan:
		check(refill != null, "rinshan refill exists")
		if refill:
			check(refill.position.is_equal_approx(refill_start), "refill starts at wall tail")
			check(not rinshan_slot.is_equal_approx(refill_start), "rinshan taken from dead wall")
			check(refill_end.is_equal_approx(rinshan_slot), "refill fills the drawn slot")
	await create_timer(0.15).timeout
	if not after.rinshan or action == &"kan":
		check(body.position.y > origin.origin.y, "lift " + str(action))
	if after.rinshan:
		check(table.desk.bindings[table.pieces[after.drawn]].position.z > 0.20, "supplement")
		check(table.pieces.live_pose == old.live_pose, "kan must preserve live head")
	await create_timer(delay).timeout
	check(body.transform.is_equal_approx(target), "landing")
	check(not table.layer.has_node("TileMotion"), "unlock")
	if after.rinshan and refill:
		check(refill.position.is_equal_approx(refill_end), "refill landed in dead wall")
	print("Motion ", action, " ", delay)


func run() -> void:
	table = load("res://demo/table.tscn").instantiate()
	table.playtest = preload("res://rules/playtest.gd").new("")
	table.settings_path = ""
	root.add_child(table)
	Engine.time_scale = 5
	while table.ceremony_active:
		await process_frame
	Engine.time_scale = 1
	for action in [&"pass", &"chi", &"pon", &"kan", &"ankan", &"kakan"]:
		var g := Round.new(56)
		table.game = g
		g.actor = 1
		g.phase = Round.Phase.DISCARD
		g.hands[0] = [8,12,16,21,22,23,24,25,28,32,40,84,88]
		g.hands[1] = [0,1,4,5,6,7,9,10,11,13,14,15,17,20]
		g.drawn = 20
		g.wall.dead[0] = 77
		g.wall.dead[4] = 95
		g.wall.dead[6] = 96
		g.wall.live[0] = 72
		g.wall.live[1] = 73
		if action in [&"ankan", &"kakan"]:
			g.actor = 0
			g.hands[1].pop_back()
			if action == &"kakan":
				g.melds[0] = [{"action": &"pon", "tiles":[21,22,23], "claimed":21}]
				for id in [21,22,23]:
					g.hands[0].erase(id)
			g.hands[0].append(20)
			table.refresh()
			if action == &"kakan":
				check(g.act(0, action, 0), "announce added kan")
				check(g.phase == Round.Phase.KAN_RESPONSE and not g.rinshan, "rob window")
				table.refresh()
				await step(&"pass","draw","dead_pose")
			else:
				await step(action,"draw","dead_pose",0)
			continue
		table.refresh()
		await create_timer(0.25).timeout
		await step(&"discard",20,"back13",20)
		if action == &"pass":
			await step(action,"draw","live_pose")
			await step(&"discard",72,72,72)
			await step(&"pass","back13","live_pose")
		else:
			var options: Array = g.view(0).options
			var index := options.find_custom(func(o): return o.action == action)
			await step(action,20,20,index)
	# 第二次杠：岭上牌仍从 41 号墩上层摸出，补牌补回同一墩（不能飞到 40 号墩使王山出现空洞）。
	var again := Round.new(56)
	table.game = again
	again.actor = 0
	again.phase = Round.Phase.DISCARD
	again.hands[0] = [8,12,16,21,22,23,24,25,28,32,40,84,88,20]
	again.hands[1] = [0,1,4,5,6,7,9,10,11,13,14,15,17]
	again.drawn = 20
	again.wall.kans = 1
	again.wall.dead[0] = 77
	again.wall.dead[1] = 78
	again.wall.dead[4] = 95
	again.wall.dead[6] = 96
	again.wall.live[0] = 72
	again.wall.live[1] = 73
	table.refresh()
	await create_timer(0.25).timeout
	await step(&"ankan","draw","dead_pose",0)
	check(again.wall.kans == 2, "second kan counted")
	print("Tile motion failures: ", failures)
	if failures:
		quit(1)
	else:
		current_scene = table
		root.close_requested.emit()
