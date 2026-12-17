extends SceneTree

const Table = preload("res://table.gd")
const Round = preload("res://rules/round.gd")
const Hands = preload("res://table_hands.gd")
const Playtest = preload("res://rules/playtest.gd")
var errors := 0


func _init() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		errors += 1
		push_error(message)


func run() -> void:
	var table := Table.new()
	table.playtest = Playtest.new("")
	root.add_child(table)
	for action in [&"chi", &"pon", &"kan"]:
		table.start(2, false)
		var game := table.game
		game.phase = Round.Phase.RESPONSE
		game.actor = 0
		game.last_discard = 20
		game.rivers[1] = [20]
		game.hands[0] = [8, 12, 16, 21, 22, 23, 24, 25, 28, 32, 40, 84, 88]
		game.wall.dead[4] = 93
		game.wall.dead[6] = 94
		table.refresh()
		var origin: Vector2 = table.pieces[20].get_rect().get_center()
		var options: Array = game.view(0).options
		table.submit(action, options.find_custom(func(o): return o.action == action))
		var motion: Hands = table.layer.get_child(-1)
		var first: Dictionary = motion.moves[0]
		check(first.origin == origin and first.ids == [20], "先从对手牌河取牌")
		check(first.end.x > 1000 and first.end.y > 400, "副露落点在右下角")
		check(motion.moves.size() == (6 if action == &"kan" else 3), "取牌、摆牌与杠后翻牌补摸")
		if action == &"pon":
			check(first.exit == motion.moves[1].entry, "连续摆牌时手腕位置衔接")
			await create_timer(0.28).timeout
			if DisplayServer.get_name() != "headless":
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("res://.godot/pon.png")
			await create_timer(0.95).timeout
			check(table.pieces[20].modulate.a == 1 and not is_instance_valid(motion), "落牌并释放输入")
			if DisplayServer.get_name() != "headless":
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("res://.godot/pon_done.png")
	table.start(2, false)
	var g := table.game
	g.hands[0] = [8, 12, 16, 20, 24, 28, 48, 52, 56, 68, 72, 76, 96, 97]
	g.actor = 0
	g.drawn = 97
	g.phase = Round.Phase.DISCARD
	g.riichi[0] = true
	g.wall.dead[4] = 21
	g.wall.dead[5] = 23
	table.refresh()
	table.submit(&"tsumo")
	var win: Hands = table.layer.get_child(-1)
	var row: Dictionary = win.moves[1]
	check(row.row and row.ids.size() == 13 and row.end.x > 550, "双手整排亮牌")
	if DisplayServer.get_name() != "headless":
		await create_timer(0.96).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.godot/reveal.png")
	check(win.moves.back().flip and win.moves.back().ids == [23], "立直和牌后最后翻里指示")
	table.start(2, false)
	var before := table.game.view(0)
	before.indicators = []
	var after := table.game.view(0)
	after.riichi[1] = true
	after.actor = 1
	after.remaining -= 1
	table.game.riichi[1] = true
	table.refresh()
	var h := Hands.new()
	h.plan({}, table.pieces, before, after, -1)
	check(h.moves.front().ids == ["stick1"] and h.moves.back().ids == ["back12"], "对手放棒后只展示摸牌牌背")
	h.free()
	table.queue_free()
	await process_frame
	print("Hand motion failures: ", errors)
	quit(errors)
