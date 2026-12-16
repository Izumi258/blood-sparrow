extends SceneTree

const Table = preload("res://table.gd")
const Round = preload("res://rules/round.gd")
var table: Table
var failures := 0


func _init() -> void:
	run.call_deferred()


func check(ok: bool, description: String) -> void:
	if not ok:
		failures += 1
		push_error(description)


func find_button(title: String) -> Button:
	for node in table.layer.get_children():
		if node is Button and node.text == title:
			return node
	return null


func playable() -> Array:
	return table.layer.get_children().filter(func(node):
		return node is Button and not node.disabled and node.position.y >= 440 and node.position.y < 500
	)


func select_four() -> void:
	check(find_button("确认封存").disabled and playable().size() == 17, "初始可选牌")
	for i in 4:
		playable()[i].pressed.emit()
	check(playable().size() == 4, "只允许取消选择")
	playable()[0].pressed.emit()
	check(find_button("确认封存").disabled, "不足四张禁止确认")
	playable()[0].pressed.emit()
	check(not find_button("确认封存").disabled, "允许确认")


func run() -> void:
	table = load("res://table.tscn").instantiate()
	root.add_child(table)
	var seeds := {}
	for i in 128:
		seeds[Round.new(i).view(0).dealer] = i
		if seeds.size() == 2:
			break
	table.start(seeds[0])
	var initial := table.game.view(0)
	select_four()
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://selection.png")
	find_button("确认封存").pressed.emit()
	check(playable().size() == 14, "玩家庄家可舍牌")
	playable().back().pressed.emit()
	check(table.game.phase == Round.Phase.END and playable().is_empty(), "玩家首次舍牌")
	find_button("同局重试").pressed.emit()
	check(table.game.view(0) == initial, "复现开局")
	table.start(seeds[1])
	select_four()
	find_button("确认封存").pressed.emit()
	check(playable().is_empty(), "等待对手时禁止点击手牌")
	table.start(seeds[0])
	await create_timer(1.1).timeout
	check(table.game.view(0) == initial, "旧局定时器隔离")
	table.start(seeds[1])
	select_four()
	find_button("确认封存").pressed.emit()
	await create_timer(1.1).timeout
	var end := table.game.view(0)
	check(end.phase == Round.Phase.END and end.rivers[1].size() == 1, "AI 首次舍牌")
	print("Table test failures: ", failures)
	quit(int(failures > 0))
