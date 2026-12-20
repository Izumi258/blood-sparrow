extends SceneTree

const Desk = preload("res://demo/desk.gd")
const Stick = preload("res://demo/stick.gd")
const Playtest = preload("res://rules/playtest.gd")
var failures := 0


func check(ok: bool, description: String) -> void:
	if not ok:
		failures += 1
		if failures <= 10:
			push_error(description)


func _init() -> void:
	seed(20261217)
	call_deferred("run")


func settle(seat: int) -> Dictionary:
	var stick = Stick.new()
	root.add_child(stick)
	var slot := Vector3(0, Desk.POOL_Y + Stick.THICK * 0.5, 0)
	var origin: Vector3 = Desk.stick_throw(seat)
	stick.launch(slot, origin)
	check(stick.visible and not stick.settled, "点棒从出手起可见")
	check(absf(stick.position.z - origin.z) < 1e-6, "点棒从宣告者一侧的桌沿出手")
	var clock := 0.0
	var peak := 0.0
	var apex := 0.0
	var landed := false
	var landed_at := -1.0
	while clock < 2.0 and not stick.settled:
		stick.advance(1.0 / 120.0)
		clock += 1.0 / 120.0
		apex = maxf(apex, stick.position.y - slot.y)
		if stick.position.y <= slot.y + 1e-6:
			if not landed:
				landed_at = clock
			landed = true
		elif landed:
			peak = maxf(peak, stick.position.y - slot.y)
	var plan := {"settled": stick.settled, "clock": clock, "peak": peak, "apex": apex, "landed_at": landed_at,
		"origin": origin, "drift": Vector2(stick.position.x, stick.position.z - slot.z).length(),
		"y": stick.position.y, "slot": slot.y}
	stick.queue_free()
	return plan


func run() -> void:
	var desk = Desk.new()
	root.add_child(desk)
	await process_frame
	desk.sync_pool(2)
	check(desk.sticks.size() == 2, "两根立直注同在场风盘")
	check(desk.sticks[0].settled and desk.sticks[1].settled, "带入的立直注直接摆在盘上，不重新抛")
	var first: Vector3 = desk.sticks[0].position
	var second: Vector3 = desk.sticks[1].position
	check(absf(first.y - Desk.POOL_Y - Stick.THICK * 0.5) < 1e-6, "贴盘高度 %.4f" % first.y)
	check(absf(first.x) <= Desk.POOL_SPREAD.x + 1e-6 and absf(first.z - Desk.POOL_FRONT) <= Desk.POOL_SPREAD.y + 1e-6,
		"落点在盘心偏前处随机（避开计数器表盘）")
	var gap: float = desk._gap(first, desk.sticks[0].get_meta("yaw"), second, desk.sticks[1].get_meta("yaw"))
	check(gap >= Desk.STICK_GAP - 1e-6, "两根立直注互不重叠（间距 %.3f）" % gap)
	var yaw: float = desk.sticks[1].yaw
	check(yaw >= 0.0 and yaw < TAU, "平放朝向落在 0–2π")
	# 再抽几次站位，朝向应当明显分散，而不是都近乎平行。
	var angles := [yaw]
	for i in 5:
		angles.append(desk.stick_slot()[1])
	var spread := 0.0
	for i in angles.size():
		for j in range(i + 1, angles.size()):
			var delta := absf(angles[i] - angles[j])
			spread = maxf(spread, minf(delta, TAU - delta))
	check(spread > 0.5, "朝向随机分散，最大夹角差 %.2f" % spread)
	# 随机朝向后整根棒仍要留在 140 毫米盘面里。
	for stick in desk.sticks:
		var reach := Vector2(absf(cos(stick.yaw)), absf(sin(stick.yaw)))
		var x: float = absf(stick.position.x) + (reach.x * Stick.LENGTH + reach.y * Stick.WIDTH) * 0.5
		var z: float = absf(stick.position.z) + (reach.y * Stick.LENGTH + reach.x * Stick.WIDTH) * 0.5
		check(x <= 0.070 + 1e-6 and z <= 0.070 + 1e-6, "整根棒留在盘内 %.3f / %.3f" % [x, z])
	desk.sync_pool(1)
	check(desk.sticks.size() == 1, "立直注减少时收回")
	desk.sync_pool(0)
	check(desk.sticks.is_empty(), "重开时清空")
	desk.queue_free()
	var place := settle(0)
	var toss := settle(1)
	check(place.settled and toss.settled, "两种投放都能落定")
	check(place.origin.z > 0.35 and toss.origin.z < -0.35, "近座从屏幕下方、对座从对岸桌沿出手")
	check(place.apex > 0.03 and toss.apex > 0.03, "点棒沿抛物线飞向盘心 弧高 %.3f / %.3f" % [place.apex, toss.apex])
	check(place.landed_at >= 0.3 and place.landed_at <= 0.8, "近座飞行 0.3–0.8 秒（%.2f）" % place.landed_at)
	check(toss.landed_at >= 0.3 and toss.landed_at <= 0.8, "对座飞行 0.3–0.8 秒（%.2f）" % toss.landed_at)
	check(place.clock < 0.9 and toss.clock < 1.2, "落定时间 近座 %.2f / 对座 %.2f" % [place.clock, toss.clock])
	check(place.peak < 0.003 and toss.peak < 0.006, "回弹 近座 %.4f / 对座 %.4f" % [place.peak, toss.peak])
	check(place.drift < 0.05 and toss.drift < 0.06, "落点滑移 近座 %.3f / 对座 %.3f" % [place.drift, toss.drift])
	check(absf(place.y - place.slot) < 1e-6 and absf(toss.y - toss.slot) < 1e-6, "停稳后贴合盘面")
	var table = load("res://demo/table.tscn").instantiate()
	table.playtest = Playtest.new("")
	root.add_child(table)
	await process_frame
	table.start(2)
	table.game.pool = 1
	table.game.riichi[0] = true
	table.refresh()
	check(table.desk.sticks.size() == 1 and table.pieces.has("stick0"), "立直后盘心出现点棒")
	var stick = table.desk.sticks[0]
	check(not stick.settled and stick.position.z > 0.35, "玩家立直点棒从屏幕下方抛向盘心")
	var clock := 0.0
	while clock < 1.2 and not stick.settled:
		stick.advance(1.0 / 120.0)
		clock += 1.0 / 120.0
	check(stick.settled, "实桌点棒落定")
	check(absf(stick.position.y - Desk.POOL_Y - Stick.THICK * 0.5) < 1e-6, "实桌贴盘高度")
	table.refresh()
	check(table.desk.sticks.size() == 1, "重复绘制不叠出多余的点棒")
	# 双方先后立直：第二根也从对手一侧抛出，先落的棒留在原处不动。
	table.game.riichi[1] = true
	table.game.pool = 2
	table.refresh()
	check(table.desk.sticks.size() == 2, "两人先后立直各抛各的")
	var first_at: Vector3 = table.desk.sticks[0].position
	var tossed = table.desk.sticks[1]
	check(not tossed.settled and tossed.position.z < -0.35, "对手立直点棒从对面桌沿出手")
	var span := 0.0
	while span < 1.2 and not tossed.settled:
		tossed.advance(1.0 / 120.0)
		span += 1.0 / 120.0
	check(tossed.settled and table.desk.sticks[0].position.is_equal_approx(first_at), "后抛的棒落定，先落的棒不动")
	table.queue_free()
	await process_frame
	# ——— 立直棒衔接：点棒不抛，点黄光牌才从底部悬停位置起飞 ———
	var table2 = load("res://demo/table.tscn").instantiate()
	table2.playtest = Playtest.new("")
	table2.settings_path = ""
	root.add_child(table2)
	await process_frame
	table2.start(2, false)
	var g2 = table2.game
	g2.hands[0] = [8, 12, 16, 20, 24, 28, 48, 52, 56, 72, 76, 80, 96, 68]
	g2.actor = 0
	g2.drawn = 68
	g2.phase = preload("res://rules/round.gd").Phase.DISCARD
	table2.refresh()
	var glows := 0
	for body in table2.desk.tiles.get_children():
		if body.has_node("RiichiGlow"):
			glows += 1
	check(glows > 0, "候选牌带三维轮廓光")
	table2.arm_riichi()
	check(table2.riichi_armed, "点棒进入待宣言")
	check(table2.desk.sticks.is_empty() and not table2.desk.has_pending_stick(), "待宣言时不生成点棒")
	check(g2.pool == 0 and not g2.riichi[0], "待宣言不扣注不改规则")
	check(table2.riichi_ui.phase == "armed", "待宣言阶段为 armed")
	table2.submit(&"riichi", 80)
	check(table2.desk.sticks.size() == 1, "提交立直只生成一根点棒")
	var thrown = table2.desk.sticks[0]
	var button = table2.riichi_ui.stick
	check(button.preview.get_child(0).get_child(0).mesh == thrown.get_child(0).mesh, "底部点棒与抛出点棒共用模型")
	check(not button.visible and not thrown.settled, "提交后隐藏底部点棒并开始飞行")
	# 交接帧：三维棒的屏幕投影必须与底部悬停棒同一位置。
	var hand_pos: Vector2 = table2.desk.camera.unproject_position(thrown.position)
	var expected: Vector2 = table2.riichi_ui.stick.position + table2.riichi_ui.stick.size * 0.5
	check(hand_pos.distance_to(expected) < 10.0, "交接帧点棒投影与底部悬停棒一致 %.1f" % hand_pos.distance_to(expected))
	check(thrown.yaw == 0.0, "交接时点棒保持水平姿态")
	check(g2.declaring == 0, "立直宣言已提交")
	# 宣言要等对手响应后才成立；驱动帧循环让 AI 响应，避免把待响应当成立。
	var wait := 0
	while not g2.riichi[0] and wait < 900:
		await process_frame
		wait += 1
	check(g2.riichi[0] and g2.pool == 1, "立直成立并扣注")
	check(not table2.desk.has_pending_stick(), "立直成立后待定棒转为正式立直注")
	var clock2 := 0.0
	while clock2 < 1.5 and not thrown.settled:
		thrown.advance(1.0 / 120.0)
		clock2 += 1.0 / 120.0
	check(thrown.settled, "交接的点棒正常落定")
	check(absf(thrown.position.y - Desk.POOL_Y - Stick.THICK * 0.5) < 1e-6, "落定贴盘")
	table2.refresh()
	check(table2.desk.sticks.size() == 1, "提交后刷新不重复出棒")
	# 取消路径：只取消不生成点棒。
	table2.start(2, false)
	g2 = table2.game
	g2.hands[0] = [8, 12, 16, 20, 24, 28, 48, 52, 56, 72, 76, 80, 96, 68]
	g2.actor = 0
	g2.drawn = 68
	g2.phase = preload("res://rules/round.gd").Phase.DISCARD
	table2.refresh()
	table2.arm_riichi()
	table2.cancel_riichi()
	check(table2.desk.sticks.is_empty() and g2.pool == 0, "取消宣言不抛棒不扣注")
	table2.queue_free()
	await process_frame
	print("Stick failures: ", failures)
	quit(int(failures > 0))
