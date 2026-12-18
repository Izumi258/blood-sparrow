extends SceneTree

# M4 性能验收：真实窗口、关垂直同步，分别在 1280×720 与 1920×1080 采样帧时间。
# 三个阶段：开局仪式、稳定牌桌、和牌演出（推倒、翻里指示、抽血特写）。
const SIZES := [Vector2i(1280,720), Vector2i(1920,1080)]
const P95_BUDGET := 16.7
const MAX_BUDGET := 40.0
const DRAW_CALL_BUDGET := 1500
var failures := 0


func _init() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


# 逐帧计时，返回毫秒。
func take(count: int) -> Array:
	var times := []
	var last := Time.get_ticks_usec()
	for i in count:
		await process_frame
		var now := Time.get_ticks_usec()
		times.append((now-last)/1000.0)
		last = now
	return times


func stats(times: Array) -> Dictionary:
	var sorted := times.duplicate()
	sorted.sort()
	var total := 0.0
	for t in sorted:
		total += t
	return {
		"count": sorted.size(),
		"avg": total/sorted.size(),
		"median": sorted[sorted.size()/2],
		"p95": sorted[int(sorted.size()*0.95)],
		"p99": sorted[int(sorted.size()*0.99)],
		"max": sorted.back(),
	}


func expect(name: String, times: Array, gate_max := true) -> void:
	var s := stats(times)
	var draws := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	print("%s  帧 %d  均 %.2f  中位 %.2f  p95 %.2f  p99 %.2f  峰 %.2f ms  绘制 %d" % [
		name, s.count, s.avg, s.median, s.p95, s.p99, s.max, draws])
	check(s.p95 <= P95_BUDGET, "%s p95 %.2f ms 超出 60 帧预算 %.2f ms" % [name, s.p95, P95_BUDGET])
	# 演出首帧要现场装填贴图与字体，单次尖峰不作为持续帧率失败；只记录在峰值里。
	if gate_max:
		check(s.max <= MAX_BUDGET, "%s 峰值 %.2f ms 超出 %.2f ms" % [name, s.max, MAX_BUDGET])
	check(draws <= DRAW_CALL_BUDGET, "%s 绘制调用 %d 超出 %d" % [name, draws, DRAW_CALL_BUDGET])


func run() -> void:
	if DisplayServer.get_name() == "headless":
		print("Perf 需要真实窗口：去掉 --headless 再运行。")
		quit(0)
		return
	var previous_vsync := DisplayServer.window_get_vsync_mode()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var table = load("res://demo/table.tscn").instantiate()
	table.playtest = preload("res://rules/playtest.gd").new("")
	table.settings_path = ""
	root.add_child(table)
	await take(20)
	expect("开局仪式 720p", await take(120))
	Engine.time_scale = 4
	while table.ceremony_active:
		await process_frame
	Engine.time_scale = 1
	DisplayServer.window_set_size(SIZES[0])
	await take(20)
	expect("稳定牌桌 720p", await take(120))
	DisplayServer.window_set_size(SIZES[1])
	await take(20)
	check(DisplayServer.window_get_size() == SIZES[1], "窗口切到 1920×1080")
	expect("稳定牌桌 1080p", await take(120))
	# 和牌演出：固定牌例自摸，触发 demo/win_reveal.gd 与 demo/shots.gd 的镜头、抽血和终幕。
	var game = table.game
	for id in game.view(0).hand.slice(0,4):
		table.submit(&"toggle", id)
	table.submit(&"confirm", -1)
	game.hands[0] = [8,12,16,20,24,28,48,52,56,68,72,76,96,97]
	game.actor = 0
	game.drawn = 97
	game.phase = preload("res://rules/round.gd").Phase.DISCARD
	game.wall.dead[4] = 21
	game.life = [9,4]
	game.pool = 2
	table.refresh()
	table.submit(&"tsumo")
	check(table.shots.active, "自摸后进入结算演出")
	var times := []
	var last := Time.get_ticks_usec()
	var deadline := Time.get_ticks_msec()+30000
	while table.shots.active and Time.get_ticks_msec() < deadline:
		await process_frame
		var now := Time.get_ticks_usec()
		times.append((now-last)/1000.0)
		last = now
	check(not table.shots.active, "结算演出在 30 秒内结束")
	expect("和牌演出 1080p", times, false)
	DisplayServer.window_set_size(SIZES[0])
	DisplayServer.window_set_vsync_mode(previous_vsync)
	print("Perf failures: ", failures)
	quit(int(failures > 0))
