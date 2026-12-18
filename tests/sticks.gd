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
	stick.launch(slot, seat)
	check(stick.visible and not stick.settled, "点棒从出手起可见")
	var clock := 0.0
	var peak := 0.0
	var landed := false
	while clock < 2.0 and not stick.settled:
		stick.advance(1.0 / 120.0)
		clock += 1.0 / 120.0
		if stick.position.y <= slot.y + 1e-6:
			landed = true
		elif landed:
			peak = maxf(peak, stick.position.y - slot.y)
	var plan := {"settled": stick.settled, "clock": clock, "peak": peak,
		"drift": Vector2(stick.position.x, stick.position.z - slot.z).length(),
		"y": stick.position.y, "slot": slot.y}
	stick.queue_free()
	return plan


func run() -> void:
	var desk = Desk.new()
	root.add_child(desk)
	await process_frame
	desk.sync_pool(2)
	check(desk.sticks.size() == 2, "两根立直注同在场风盘")
	var first: Vector3 = desk.sticks[0].position
	var second: Vector3 = desk.sticks[1].position
	check(absf(first.y - Desk.POOL_Y - Stick.THICK * 0.5) < 1e-6, "贴盘高度 %.4f" % first.y)
	check(absf(first.x) <= Desk.POOL_SPREAD.x + 1e-6 and absf(first.z) <= Desk.POOL_SPREAD.y + 1e-6, "落点在盘心附近随机")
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
	check(place.clock < 0.9 and toss.clock < 1.2, "落定时间 推放 %.2f / 抛掷 %.2f" % [place.clock, toss.clock])
	check(place.peak < 0.003 and toss.peak < 0.006, "回弹 推放 %.4f / 抛掷 %.4f" % [place.peak, toss.peak])
	check(place.drift < 0.02 and toss.drift < 0.03, "落点滑移 推放 %.3f / 抛掷 %.3f" % [place.drift, toss.drift])
	check(absf(place.y - place.slot) < 1e-6 and absf(toss.y - toss.slot) < 1e-6, "停稳后贴合盘面")
	var table = load("res://demo/table.tscn").instantiate()
	table.playtest = Playtest.new("")
	root.add_child(table)
	await process_frame
	table.start(2)
	table.game.pool = 1
	table.game.riichi[0] = true
	table.refresh()
	check(table.desk.sticks.size() == 1 and table.pieces.has("stick0"), "立直后盘心出现点棒并接入手套交接")
	var stick = table.desk.sticks[0]
	var clock := 0.0
	while clock < 1.2 and not stick.settled:
		stick.advance(1.0 / 120.0)
		clock += 1.0 / 120.0
	check(stick.settled, "实桌点棒落定")
	check(absf(stick.position.y - Desk.POOL_Y - Stick.THICK * 0.5) < 1e-6, "实桌贴盘高度")
	table.refresh()
	check(table.desk.sticks.size() == 1, "重复绘制不叠出多余的点棒")
	table.queue_free()
	await process_frame
	print("Stick failures: ", failures)
	quit(int(failures > 0))
