extends SceneTree

# 对局界面精简：顶栏只剩右上角三个自绘图标，名字与封存数不再上屏，
# 对局信息落在左下角，对手道具与己方一样摆到桌上，役种表/试玩记录/语音收进设置。
const Playtest = preload("res://rules/playtest.gd")
const Items = preload("res://rules/items.gd")
var failures := 0
var checks := 0


func check(ok: bool, title: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(title)


func _init() -> void:
	run.call_deferred()


func find_label(table, needle: String) -> Label:
	for node in table.layer.get_children():
		if node is Label and needle in node.text:
			return node
	return null


func find_button(table, title: String) -> Button:
	for node in table.layer.get_children():
		if node is Button and node.text == title:
			return node
	return null


func find_icon(table, tip: String) -> Control:
	for node in table.layer.get_children():
		if node is Button and node.tooltip_text == tip:
			return node
	return null


func need_ceremony_end(table, limit := 25000) -> bool:
	var deadline := Time.get_ticks_msec() + limit
	while table.ceremony_active and Time.get_ticks_msec() < deadline:
		await process_frame
	return not table.ceremony_active


func run() -> void:
	DisplayServer.window_set_size(Vector2i(1280,720))
	var table = load("res://demo/table.tscn").instantiate()
	table.playtest = Playtest.new("")
	table.settings_path = ""
	root.add_child(table)
	await process_frame
	Engine.time_scale = 12.0
	table.start(2)
	check(await need_ceremony_end(table), "起牌仪式结束")
	Engine.time_scale = 1.0
	table.refresh()
	await process_frame

	# ——— 顶栏：只有右上角三个图标 ———
	var retry := find_icon(table, "同局重试")
	var restart := find_icon(table, "重新开始整场")
	var gear := find_icon(table, "设置（Esc）")
	check(retry != null and restart != null and gear != null, "右上角有三个图标")
	if retry != null and restart != null and gear != null:
		check(retry.position.x > 1100 and retry.position.y < 20, "图标收在右上角")
		check(retry.position.x < restart.position.x and restart.position.x < gear.position.x, "图标从左到右：重试/重开/设置")
		check(retry.size == Vector2(34,34) and gear.size == Vector2(34,34), "图标尺寸一致")
		check(retry.get_child_count() == 0 and gear.get_child_count() == 0, "图标用自绘线条，不挂子节点")
	# ——— 名字、标题、封存数与文字按钮退出对局界面 ———
	for text in ["死  和", "我方 REI", "对手 KURO", "封存 4", "役种表", "试玩记录", "语音 "]:
		check(find_label(table, text) == null, "不再显示「" + text + "」")
	check(find_button(table, "同局重试") == null and find_button(table, "重新开场") == null, "重试/重开不再用文字按钮")
	check(find_button(table, "设置") == null, "设置不再用文字按钮")
	check(table.layer.get_node_or_null("OpponentItems") == null, "左上角对手道具文字条已移除")
	# ——— 对局信息落在左下角 ———
	var info := find_label(table, "东场")
	check(info != null and "立直注" in info.text, "左下角显示场次与立直注")
	if info != null:
		check(info.position.x < 40 and info.position.y > 600, "对局信息在左下角")
		check(info.horizontal_alignment == HORIZONTAL_ALIGNMENT_LEFT, "对局信息左对齐")
	# ——— 对手道具与己方一样摆在桌上 ———
	var tray = table.tray
	check(tray.opponent_models.size() == tray.models.size(), "对手道具与己方数量一致")
	check(table.desk.sockets[0].z > 0.0 and table.desk.opponent_sockets[0].z < 0.0, "对手道具槽在远端、己方在近端")
	# 道具槽在牌山与桌框之间的侧带：比手牌更靠外、比牌山更靠近桌框。
	check(absf(table.desk.sockets[0].x) > 0.21, "道具槽在手牌外侧")
	check(table.desk.sockets[2].z > 0.10 and table.desk.sockets[2].z < 0.20, "己方道具槽落在近端侧带")
	check(table.desk.opponent_sockets[2].z < -0.10 and table.desk.opponent_sockets[2].z > -0.20,
		"对手道具槽留在远端两侧")
	check(absf(tray.opponent_models[0].position.z - table.desk.opponent_sockets[0].z + 0.004) < 0.0001,
		"对手道具摆在自己的槽位（镜像偏移）")
	table.game.items[1] = [1,0,2,0,0,0]
	table.game.amulet = [false,true]
	table.refresh()
	await process_frame
	check(tray.opponent_models[0].get_meta("key", &"") == Items.GLASSES and tray.opponent_models[0].visible,
		"对手持有道具摆上桌")
	check(tray.opponent_models[1].get_meta("key", &"") == Items.RADIO
		and tray.opponent_models[2].get_meta("key", &"") == Items.RADIO, "对手重复铜镜分占两格")
	check(tray.opponent_models[3].get_meta("key", &"") == Items.AMULET and tray.opponent_models[3].visible,
		"对手护身符生效中仍占一格")
	check(tray.opponent_models[4].get_meta("key", &"") == &"" and not tray.opponent_models[4].visible,
		"对手空槽不摆模型")
	# ——— 设置的三个入口：齿轮图标打开设置 ———
	gear = find_icon(table, "设置（Esc）")
	check(gear != null, "刷新后设置图标仍在")
	if gear == null:
		quit(1)
		return
	gear.pressed.emit()
	await process_frame
	var dialog: AcceptDialog = table.pause_dialog
	check(dialog != null and paused, "设置打开并暂停牌局")
	if dialog == null:
		quit(1)
		return
	var entries := {}
	for node in dialog.find_children("*", "Button", true, false):
		if node.text in ["役种表", "试玩记录"]:
			entries[node.text] = node
	check(entries.size() == 2, "设置里有役种表与试玩记录")
	var voice: Button = dialog.find_child("VoiceButton", true, false) as Button
	check(voice != null and voice.text.begins_with("语音 ") and voice.text.ends_with(table.sfx.call_voice),
		"设置里有语音切换并显示当前配音者")
	if entries.has("役种表"):
		entries["役种表"].pressed.emit()
		await process_frame
		var rules: AcceptDialog = null
		for node in dialog.get_children():
			if node is AcceptDialog and node.title == "规则与役种":
				rules = node
		check(rules != null and rules.visible and rules.can_process(), "暂停中也能读役种表")
		if rules != null:
			rules.hide()
			await process_frame
	dialog.hide()
	await process_frame
	check(not paused and table.pause_dialog == null, "关闭设置恢复对局")
	table.queue_free()
	await process_frame
	print("HUD checks: %d, failures: %d" % [checks, failures])
	quit(1 if failures else 0)
