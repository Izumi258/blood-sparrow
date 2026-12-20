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
	game.life[0] = int(Items.MAX_LIFE) / 2
	game.items[0] = [1,1,1,1,1,1]
	table.refresh()
	await process_frame
	var view: Dictionary = game.view(0)
	check(view.item_window, "正常摸牌后可用道具")
	var meter = table.desk.meter
	check(table.desk.sockets[3].distance_to(meter.position) > 0.05, "计数器与道具槽不相交")
	check(not has_hint(table), "默认隐藏底部提示及背景")
	table.bottom_hints = true
	table.refresh()
	check(has_hint(table), "开启后显示底部提示")
	table.bottom_hints = false
	table.refresh()
	var previous := Rect2()
	for i in 6:
		var key: StringName = Items.KEYS[i]
		check(table.tray.key_at(i)==key and table.tray.models[i].visible, "库存按件占格")
		var button: Button = table.layer.get_node("Item_%d" % i)
		check(button.tooltip_text.contains(Items.display(key)), "保留说明")
		check(button.disabled==(key not in view.item_options), "遵守道具窗口")
		check(not previous.intersects(button.get_rect()), "按钮互不覆盖")
		previous = button.get_rect()
		check(previous.has_point(table.desk.project(table.tray.models[i])), "投影落在按钮内")
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://items_3d.png")
	var at: Vector2 = table.desk.project(table.tray.models[5])
	var healed: int = mini(int(Items.MAX_LIFE), int(game.life[0]) + int(Items.HEAL))
	for pressed in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = at
		event.pressed = pressed
		root.push_input(event,true)
	check(game.life[0]==healed and not table.tray.models[5].visible and table.tray.key_at(5)==&"", "点击绷带治疗后移除")
	check(table.layer.get_node("Item_2").disabled, "本巡已使用")
	game.items[0] = [0,0,2,0,0,0]
	game.amulet[0] = true
	table.refresh()
	check(table.tray.key_at(0)==Items.RADIO and table.tray.key_at(1)==Items.RADIO, "重复铜镜分占两格")
	check(table.layer.get_node("Item_0").text=="" and table.layer.get_node("Item_1").text=="", "格位上不再显示数量")
	check(table.tray.key_at(2)==Items.AMULET and table.tray.models[2].visible, "生效护符占一格")
	check(table.layer.get_node("Item_2").text=="护", "生效护符只留护字")
	check(table.tray.key_at(3)==&"" and not table.tray.models[3].visible, "空槽无模型")
	game.items[0][4] = 1
	table.refresh()
	check(table.tray.key_at(2)==Items.AMULET and table.tray.key_at(3)==Items.AMULET, "库存护符另占一格")
	check(table.layer.get_node("Item_2").text=="" and table.layer.get_node("Item_3").text=="护", "只有生效那格带护字")
	table.tray.sync(game.view(0),false)
	check(not table.tray.visible, "结算隐藏")
	table.queue_free()
	await process_frame
	print("Item tray failures: ",failures)
	if failures:
		quit(1)
	else:
		root.close_requested.emit()
