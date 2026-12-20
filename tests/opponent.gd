extends SceneTree

# 对手表演：姿态目标、受创衰减、倒毙不可逆，以及三维修改中由局势驱动的切换。
var failures := 0
var checks := 0


func _init() -> void:
	run.call_deferred()


func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(description)


func run() -> void:
	if "--film" in OS.get_cmdline_user_args():
		await film()
		return
	await poses()
	await drive()
	print("Opponent checks: %d, failures: %d" % [checks, failures])
	if failures:
		quit(1)
	else:
		root.close_requested.emit()


# 独立表演样片。固定牌例展示视线和照明，后半段直接驱动姿态，不记录试玩统计。
func film() -> void:
	var table = load("res://demo/table.tscn").instantiate()
	table.playtest = preload("res://rules/playtest.gd").new("")
	table.settings_path = ""
	root.add_child(table)
	current_scene = table
	table.start(56)
	Engine.time_scale = 5
	while table.ceremony_active:
		await process_frame
	Engine.time_scale = 1
	var g = table.game
	g.actor = 0
	g.phase = preload("res://rules/round.gd").Phase.DISCARD
	g.hands[0] = [8,12,16,21,22,23,24,25,28,32,40,84,88,72]
	g.hands[1] = [0,1,4,5,6,7,9,10,11,13,14,15,17]
	g.drawn = 72
	table.refresh()
	await create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.work/room-play.png")
	var old: Dictionary = table.pieces
	var before: Dictionary = g.view(0)
	g.act(0,&"discard",72)
	table.refresh()
	table.play_cues(before,g.view(0))
	table.play_hands(old,table.pieces,before,g.view(0))
	await create_timer(1.6).timeout
	g.riichi[1] = true
	table.refresh()
	await create_timer(.30).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.work/room-pressure.png")
	await create_timer(1.35).timeout
	g.riichi[1] = false
	g.life[1] = 4
	table.refresh()
	await create_timer(1.8).timeout
	g.life[1] = 0
	table.refresh()
	await create_timer(2.1).timeout
	root.close_requested.emit()


func poses() -> void:
	var room = preload("res://demo/room.gd").new()
	room.size = Vector2(1280,720)
	root.add_child(room)
	check(room.mood == &"idle", "默认待机")
	room.set_pose(&"stare")
	check(room.aim_tension > 0.6 and room.aim_lean > 0.3, "凝视：张力与前倾")
	room.set_pose(&"think")
	check(room.aim_gaze < 0,"思考时视线移向牌桌")
	room.watch_discard(0)
	check(room.glance_side == -1.0 and room.glance_time > 0,"追左侧舍牌")
	room.watch_discard(5)
	check(room.glance_side == 1.0,"追右侧舍牌")
	var angle: float = room.fan_angle
	room._process(0.1)
	check(room.fan_angle > angle,"排风扇运转")
	check(room.aim_tension < 0.4 and room.aim_lean < 0.25, "思考：张力低于凝视")
	room.set_pose(&"riichi")
	check(room.lens_sweep == 1.0, "立直时镜片扫光")
	room._process(.12)
	var sweep: float = room.lens_sweep
	room.set_pose(&"riichi")
	check(room.lens_sweep == sweep and sweep < 1.0,"刷新不重复扫光")
	check(room.aim_tension >= 0.99 and room.aim_lean > 0.8, "立直：最大前压")
	room.set_pose(&"dead")
	check(room.glance_time == 0 and room.lens_sweep == 0,"倒下时停止追牌和扫光")
	check(is_equal_approx(room.aim_slump,1.0), "倒毙：塌落目标")
	room.set_pose(&"idle")
	check(is_equal_approx(room.aim_slump,0.0), "复归：塌落清零")
	# 平滑逼近：连续步进两秒后应接近目标。
	room.set_pose(&"riichi")
	for i in 120:
		room._process(1.0/60.0)
	check(room.tension > 0.85 and room.lean > 0.7, "姿态随时间逼近")
	# 受创冲击立即抬升并按时间衰减。
	room.set_pose(&"idle")
	room.hit(0.8)
	check(room.hurt > 0.7, "受创冲击生效")
	for i in 60:
		room._process(1.0/60.0)
	check(room.hurt < 0.1, "受创在约一秒内衰减")
	# 倒毙先慢后快，且不随重绘回弹。
	room.set_pose(&"dead")
	var half := 0.0
	for i in 120:
		room._process(1.0/60.0)
		if half == 0.0 and room.slump >= 0.5:
			half = i
	for i in 240:
		room._process(1.0/60.0)
	check(room.slump >= 0.99, "倒毙最终塌落到底")
	angle = room.fan_angle
	room._process(0.1)
	check(room.fan_angle == angle,"倒下后停转")
	check(half > 0.0, "塌落有过程而非瞬移")
	# 伤势随生命下降，并留下可见痕迹。
	room.set_wound(0.6)
	for i in 120:
		room._process(1.0/60.0)
	check(room.wound > 0.5, "伤势随时间加深")
	room.reset()
	room.reduced_effects = true
	room.watch_discard(2)
	room.set_pose(&"riichi")
	check(room.glance_time == 0 and room.lens_sweep == 0,"减弱特效关闭追牌和扫光")
	room.reset()
	check(room.mood == &"idle" and room.slump == 0.0 and room.hurt == 0.0 and room.wound == 0.0, "reset 清空表演")
	room.queue_free()


func drive() -> void:
	var table = load("res://demo/table.tscn").instantiate()
	table.playtest = preload("res://rules/playtest.gd").new("")
	table.settings_path = ""
	root.add_child(table)
	Engine.time_scale = 5
	var deadline := Time.get_ticks_msec()+30000
	while table.ceremony_active and Time.get_ticks_msec() < deadline:
		await process_frame
	Engine.time_scale = 1
	var room = table.get("room")
	if room == null:
		check(false,"三维牌桌缺少对手表演驱动")
		table.queue_free()
		return
	var game = table.game
	# 玩家回合且未立直：对手锁定凝视。
	game.actor = 0
	game.riichi[1] = false
	table.refresh()
	check(room.mood == &"stare", "玩家回合：对手凝视")
	# 对手行动：转入思考。
	game.actor = 1
	table.refresh()
	check(room.mood == &"think", "对手回合：低头思考")
	# 对手立直：前压。
	game.riichi[1] = true
	table.refresh()
	check(room.mood == &"riichi", "对手立直：前压")
	check(table.desk.lamp_target > 1.0,"立直吊灯加强")
	table.reduced_effects = true
	table.refresh()
	check(table.desk.lamp_target == 1.0,"减弱特效保持恒定照明")
	table.reduced_effects = false
	game.riichi[1] = false
	# 对手失血：受创冲击。
	game.life = [2000,800]
	table.refresh()
	check(room.hurt > 0.5, "对手失血：受创反应")
	check(absf(room.aim_wound-(2000.0-800.0)/2000.0) < 0.01, "伤势随生命变化")
	# 生命归零：倒毙。
	game.life = [2000,0]
	table.refresh()
	check(room.mood == &"dead", "对手生命归零：倒毙")
	check(table.desk.lamp_target < 0.5,"终幕压低桌心照明")
	# headless 帧间隔可能远小于 16ms，按帧数等待直到塌落完成。
	for i in 300:
		await process_frame
		if room.slump > 0.3:
			break
	check(room.slump > 0.3, "倒毙持续塌落")
	# 重新开场后恢复站姿。
	game.life = [2000,2000]
	table.refresh()
	check(room.mood != &"dead", "重新开场：对手复活站姿")
	check(table.desk.lamp_target == 1.0,"重新开场恢复照明")
	table.queue_free()
