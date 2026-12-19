extends SceneTree

const Playtest = preload("res://rules/playtest.gd")
const Items = preload("res://rules/items.gd")
var failures := 0


func check(ok: bool, title: String) -> void:
	if not ok:
		failures += 1
		push_error(title)


func _init() -> void:
	run.call_deferred()


func has_hint(table) -> bool:
	for node in table.layer.get_children():
		if node is Label and node.text.begins_with("轮到你了"):
			return true
		if node is Panel and node.position.y == 624:
			return true
	return false


func run() -> void:
	var table = load("res://demo/table.tscn").instantiate()
	table.playtest = Playtest.new("")
	table.settings_path = ""
	root.add_child(table)
	Engine.time_scale = 6
	await create_timer(5.6).timeout
	table.start(2,true)
	await create_timer(5.6).timeout
	Engine.time_scale = 1
	for id in table.game.view(0).hand.slice(0,4):
		table.submit(&"toggle",id)
	table.submit(&"confirm",-1)
	var game = table.game
	game.life[0] = 9
	game.items[0] = [1,1,1,1,1,1]
	table.refresh()
	await process_frame
	var view: Dictionary = game.view(0)
	check(view.item_window, "正常摸牌后可用道具")
	var meter = table.desk.meter
	check(meter.position.z + meter.HALF_WIDTH < table.desk.sockets[3].z-0.021, "计数器与道具槽不相交")
	check(not has_hint(table), "默认隐藏底部提示及背景")
	table.bottom_hints = true
	table.refresh()
	check(has_hint(table), "开启后显示底部提示")
	table.bottom_hints = false
	table.refresh()
	var previous := Rect2()
	for i in 6:
		var key := Items.KEYS[i]
		var model: Node3D = table.tray.models[i]
		check(model.visible and model.name==key, "库存与模型对应")
		var button: Button = table.layer.get_node("Item_"+str(key))
		check(button.tooltip_text.contains(Items.display(key)), "保留说明")
		check(button.disabled==(key not in view.item_options), "遵守道具窗口")
		check(not previous.intersects(button.get_rect()), "按钮互不覆盖")
		previous = button.get_rect()
		check(previous.has_point(table.desk.project(model)), "投影落在按钮内")
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://items_3d.png")
	var at: Vector2 = table.desk.project(table.tray.models[5])
	for pressed in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = at
		event.pressed = pressed
		root.push_input(event,true)
	check(game.life[0]==10 and not table.tray.models[5].visible, "点击绷带治疗后移除")
	check(table.layer.get_node("Item_radio").disabled, "本巡已使用")
	game.items[0] = [0,0,2,0,0,0]
	game.amulet[0] = true
	table.refresh()
	check(table.tray.models[4].visible and table.layer.get_node("Item_amulet").disabled, "生效护符占位")
	check(table.layer.get_node("Item_radio").text.contains("2"), "双件计数")
	check(not table.tray.models[0].visible, "空槽无模型")
	game.items[0][4] = 1
	table.refresh()
	check(table.layer.get_node("Item_amulet").text=="护×1", "生效时显示剩余护符")
	table.tray.sync(game.view(0),false)
	check(not table.tray.visible, "结算隐藏")
	table.queue_free()
	await process_frame
	print("Item tray failures: ",failures)
	if failures:
		quit(1)
	else:
		root.close_requested.emit()
