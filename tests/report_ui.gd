extends SceneTree

# 试玩记录接入测试：顶栏“试玩记录”替代种子标签、报告对话框（0 样本 / 实际记录 / 弃场小局 / 已完成场次）、关闭与重新开场确认框。
# 全程使用内存 Playtest（Playtest.new("")），并在首尾断言不触碰真实 user://playtest.jsonl；截图仅非 headless 时保存。
const Table = preload("res://table.gd")
const Round = preload("res://rules/round.gd")
const Playtest = preload("res://rules/playtest.gd")

const LOG_PATH := "user://playtest.jsonl"
# 清一色 111p 222p 333p 456p 99p，摸 9p：清一色 6 + 三暗刻 2 + 自摸 1 + 宝牌 1 = 10 番倍满，800cc。
const TSUMO_BAIMAN := [8, 9, 10, 13, 14, 15, 17, 18, 19, 25, 28, 32, 41, 42]
# 混一色 123p 456p 789p 111p 中中，摸中：混一色 3 + 一气通贯 2 + 自摸 1 = 6 番跳满，600cc。
const TSUMO_HANEMAN := [8, 9, 10, 12, 16, 20, 24, 28, 32, 33, 36, 40, 104, 105]
# 对手固定一手不会和牌/鸣牌的闲牌，避免随机和牌干扰记录。
const STD_AI := [0, 4, 8, 12, 16, 20, 24, 28, 32, 36, 40, 44, 48]

const ITEM_USAGE_LINE := "道具使用：老花镜 0，铜镜 0，收音机 0，磁铁 0，护身符 0，绷带 0（合计 0）"
const DATA_LINE := "数据文件：未写入文件（内存记录）"
const UNMATCHED_ONE := "尚未计入已完成场次的小局：1 局（进行中场次或重新开场弃场；仍计入局数指标）"
const UNMATCHED_TWO := "尚未计入已完成场次的小局：2 局（进行中场次或重新开场弃场；仍计入局数指标）"

var table: Table
var checks := 0
var failures := 0


func _init() -> void:
	run.call_deferred()


func run() -> void:
	# 真实 user://playtest.jsonl 可能被并行运行的其他进程/对局写入，不能只比较文件指纹；
	# 结尾按“本测试内存记录里的 match_id 是否出现在真实日志中”核对本测试未落盘。
	var sig_before := log_signature()
	table = Table.new()
	# 必须在 add_child 之前替换：_ready() 只在 playtest == null 时新建默认真实日志记录器。
	table.playtest = Playtest.new("")
	root.add_child(table)
	await process_frame
	Engine.time_scale = 4.0
	await scenario_topbar_and_empty_report()
	await scenario_records_and_reports()
	await scenario_fallback()
	check(table.playtest != null and table.playtest.log_path == "", "测试全程使用内存 Playtest（log_path 为空）")
	var mem_ids := memory_match_ids()
	var sig_after := log_signature()
	if sig_after != sig_before:
		print("  （注：运行期间真实日志被其他进程改动：%s → %s；按 match_id 核对非本测试写入）" % [sig_before, sig_after])
	check(mem_ids.size() > 0, "内存 Playtest 记录了本测试场次的 match_id（%d 个）" % mem_ids.size())
	check(not real_log_has(mem_ids), "真实 user://playtest.jsonl 未写入本测试记录（内存 match_id 未出现在日志中）")
	Engine.time_scale = 1.0
	print("Report UI checks: %d, failures: %d" % [checks, failures])
	quit(1 if failures > 0 else 0)


func check(ok: bool, text: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("  FAIL: " + text)


func same(actual, expected, text: String) -> void:
	check(actual == expected, "%s（实际 %s，期望 %s）" % [text, str(actual), str(expected)])


func shot(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image == null:
		return
	var dir := ProjectSettings.globalize_path("res://.work/shots")
	DirAccess.make_dir_recursive_absolute(dir)
	image.save_png(dir.path_join("ui_" + name + ".png"))
	image.save_png("user://ui_" + name + ".png")


func log_signature() -> String:
	if not FileAccess.file_exists(LOG_PATH):
		return "missing"
	var f := FileAccess.open(LOG_PATH, FileAccess.READ)
	var size := 0
	if f != null:
		size = f.get_length()
		f.close()
	return "exists:%d:%d" % [size, FileAccess.get_modified_time(LOG_PATH)]


func memory_match_ids() -> Array:
	var ids: Array = []
	if table.playtest == null:
		return ids
	for rec in table.playtest.records():
		var id := String(rec.get("match_id", ""))
		if id != "" and not ids.has(id):
			ids.append(id)
	return ids


func real_log_has(ids: Array) -> bool:
	if not FileAccess.file_exists(LOG_PATH):
		return false
	var text := FileAccess.get_file_as_string(LOG_PATH)
	for id in ids:
		if text.contains(String(id)):
			return true
	return false


func find_button(value: String) -> Button:
	for node in table.layer.get_children():
		if node is Button and (node as Button).text == value:
			return node
	return null


## 顶栏操作已改成按 tooltip 找的图标（二维与三维一致）。
func tool_button(tip: String) -> Button:
	for node in table.layer.get_children():
		if node is Button and (node as Button).tooltip_text == tip:
			return node
	return null


func find_button_prefix(prefix: String) -> Button:
	for node in table.layer.get_children():
		if node is Button and (node as Button).text.begins_with(prefix):
			return node
	return null


func playable() -> Array:
	var out: Array = []
	for node in table.layer.get_children():
		if node is Button and not (node as Button).disabled:
			var y: float = (node as Button).position.y
			if y >= 440.0 and y < 500.0:
				out.append(node)
	return out


func seed_labels() -> int:
	var n := 0
	for child in table.layer.get_children():
		if child is Label and (child as Label).text.contains("种子"):
			n += 1
	return n


func wait_until(pred: Callable, timeout := 12.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(timeout * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if pred.call():
			return true
		await process_frame
	return pred.call()


func accept_dialogs() -> Array:
	var out: Array = []
	for child in table.get_children():
		if child is AcceptDialog:
			out.append(child)
	return out


func open_report() -> AcceptDialog:
	# 试玩记录收进设置面板后不再有顶栏按钮，直接调入口方法验证对话框。
	table.report_dialog()
	await process_frame
	await process_frame
	for child in accept_dialogs():
		if (child as AcceptDialog).title == "试玩记录":
			return child as AcceptDialog
	return null


func close_report(d: AcceptDialog) -> void:
	if d == null:
		return
	d.get_ok_button().pressed.emit()
	await process_frame
	await process_frame


func expect_lines(d: AcceptDialog, lines: Array, tag: String) -> void:
	for line in lines:
		check(d.dialog_text.contains(line), "%s 报告包含“%s”" % [tag, line])


func override_hands(player: Array, drawn: int, ai: Array, dead4 := 21) -> void:
	var g: Round = table.game
	g.hands[0] = player.duplicate()
	g.drawn = drawn
	g.hands[1] = ai.duplicate()
	g.wall.dead[4] = dead4
	table.refresh()
	await process_frame


# 用固定 seed 2（玩家庄）打一小局：选满 4 张封存 → 确认 → 覆写自摸牌 → 点自摸 → END。
func play_tsumo_round(hand: Array, drawn: int) -> void:
	for node in playable():
		(node as Button).pressed.emit()
	var confirm := find_button("确认封存")
	check(confirm != null and not confirm.disabled, "选满 4 张后可确认封存")
	if confirm != null:
		confirm.pressed.emit()
	await process_frame
	await override_hands(hand, drawn, STD_AI, 21)
	var g: Round = table.game
	check(g.view(0).offer.get("action", &"") == &"tsumo", "构造自摸和牌机会")
	if g.view(0).offer.get("action", &"") != &"tsumo":
		print("    DBG offer=", g.view(0).offer, " phase=", g.phase, " actor=", g.actor, " drawn=", g.drawn,
			" hand=", g.hands[0], " ai=", g.hands[1], " dead4=", g.wall.dead[4],
			" round=", table.duel.number, " items_enabled=", g.items_enabled,
			" item_window=", g.view(0).get("item_window", false), " item_used=", g.item_used,
			" riichi=", g.riichi, " rinshan=", g.rinshan, " same=", g == table.game)
	var win := find_button_prefix("自摸")
	check(win != null, "自摸按钮存在")
	if win != null:
		win.pressed.emit()
	check(await wait_until(func(): return g.phase == Round.Phase.END), "自摸后进入结算")
	await process_frame
	await process_frame


func advance_next_round() -> void:
	var next := find_button("下一局")
	check(next != null, "结算出现“下一局”按钮")
	if next != null:
		next.pressed.emit()
	await process_frame
	await process_frame


# ——— 场景 A：顶栏布局、0 样本报告、关闭对话框、重新开场确认框（含道具重置文案） ———
func scenario_topbar_and_empty_report() -> void:
	print("[1] 顶栏：试玩记录替代种子标签、按钮几何；0 样本报告；关闭；重新开场确认框")
	table.start(2, false)
	await process_frame
	check(table.duel.round_seed == 2, "本次种子为 2")
	check(table.playtest != null and table.playtest.log_path == "", "使用内存 Playtest（不写真实日志）")
	# 顶栏已简化为右上角三个图标：重试、重开、设置；试玩记录收进设置面板。
	for spec in [["同局重试", Vector2(1146, 10)], ["重新开始整场", Vector2(1188, 10)], ["设置（Esc）", Vector2(1230, 10)]]:
		var btn := tool_button(String(spec[0]))
		check(btn != null, "顶栏图标存在：" + String(spec[0]))
		if btn != null:
			same(btn.position, spec[1], "顶栏图标位置：" + String(spec[0]))
	for gone in ["试玩记录", "设置", "同局重试", "重新开场", "役种表"]:
		check(find_button(gone) == null, "顶栏不再有文字按钮：" + gone)
	same(seed_labels(), 0, "顶栏不再显示“种子”标签")
	# 打开报告：标题“试玩记录”，首行种子/局数由 table 拼接，正文保留 playtest.report_text() 统计段。
	var d := await open_report()
	check(d != null, "点击“试玩记录”弹出报告对话框")
	if d == null:
		return
	same(d.title, "试玩记录", "报告对话框标题")
	check(d.visible, "报告对话框可见")
	check(d.dialog_text.begins_with("本次种子：2（当前第 1 局）"), "报告首行“本次种子：2（当前第 1 局）”")
	check(not d.dialog_text.contains("试玩记录"), "报告正文不重复显示标题行“试玩记录”")
	expect_lines(d, [
		"样本：0 局 / 0 场（场次为已完成对局）",
		"选牌耗时：—（0 次）",
		"起手听牌率：我方 —（0/0），对手 —（0/0）",
		"首次立直巡数：—（0 局；双立直=1）",
		"先手（庄家）胜率：—（0/0）",
		"流局率：—（0/0）",
		"每场局数：—（0 场）",
		ITEM_USAGE_LINE,
		"护身符抵消：0 次",
		DATA_LINE,
	], "0 样本")
	check(not d.dialog_text.contains("尚未计入已完成场次"), "0 样本报告无“尚未计入场次”行")
	same(d.ok_button_text, "关闭", "报告确认按钮文案“关闭”")
	check(d.dialog_autowrap == true, "报告自动换行")
	same(d.min_size.x, 660, "报告最小宽度 660")
	await shot("report_empty")
	await close_report(d)
	check(not is_instance_valid(d), "点“关闭”后报告对话框销毁")
	check(accept_dialogs().is_empty(), "关闭后无残留对话框")
	# 再次打开并确认可重复打开（每次新对话框）。
	var d2 := await open_report()
	check(d2 != null and is_instance_valid(d2), "报告可重复打开")
	if d2 != null:
		await close_report(d2)
		check(not is_instance_valid(d2), "第二次报告也可关闭")
	# 重新开场确认框：文案含道具重置并重新定庄；取消不改动牌局。
	var restart := tool_button("重新开始整场")
	check(restart != null, "非结算阶段显示重新开始图标")
	if restart != null:
		restart.pressed.emit()
	await process_frame
	await process_frame
	var cd: ConfirmationDialog = null
	for child in accept_dialogs():
		if child is ConfirmationDialog:
			cd = child as ConfirmationDialog
	check(cd != null, "点击“重新开场”弹出确认框")
	if cd != null:
		same(cd.title, "重新开场", "确认框标题")
		check(cd.dialog_text.contains("生命恢复 2000cc"), "确认框文案含“生命恢复 2000cc”")
		check(cd.dialog_text.contains("立直注清零"), "确认框文案含“立直注清零”")
		check(cd.dialog_text.contains("道具重置") and cd.dialog_text.contains("重新定庄"), "确认框文案含“道具重置并重新定庄”")
		same(cd.ok_button_text, "重新开场", "确认框确认按钮文案")
		same(cd.cancel_button_text, "继续对战", "确认框取消按钮文案")
		var cb := cd.get_cancel_button()
		check(cb != null, "确认框取消按钮存在")
		if cb != null:
			cb.pressed.emit()
		else:
			cd.canceled.emit()
		await process_frame
		await process_frame
		check(not is_instance_valid(cd), "取消后确认框销毁")
	same(table.duel.number, 1, "取消重新开场不改变局数")
	same(table.duel.round_seed, 2, "取消重新开场不改变种子")
	check(table.game.phase == Round.Phase.SELECT, "取消重新开场仍在封存阶段")
	check(playable().size() == 17, "取消重新开场后手牌仍可点")


# ——— 场景 B：实际记录（3 局终场 + 弃场小局）、报告逐步更新、下一局/再来一场、关闭 ———
func scenario_records_and_reports() -> void:
	print("[2] 实际记录：第 1/2 局未完成场次、第 3 局终场、再来一场后弃场小局；报告逐步更新与关闭")
	table.start(2, false)
	await process_frame
	same(seed_labels(), 0, "对局中也不显示“种子”标签")

	# —— 第 1 局：倍满自摸，2000→1200，对局继续；1 局 / 0 场，1 局未计入场次 ——
	await play_tsumo_round(TSUMO_BAIMAN, 42)
	var g: Round = table.game
	check(g.phase == Round.Phase.END, "第 1 局结束进入结算")
	same(g.life, [2000, 1200], "第 1 局后生命 [2000,1200]")
	check(find_button("下一局") != null, "第 1 局后显示“下一局”")
	same(seed_labels(), 0, "结算阶段同样不显示“种子”标签")
	var d := await open_report()
	check(d != null, "第 1 局后可打开报告")
	if d == null:
		return
	check(d.dialog_text.begins_with("本次种子：2（当前第 1 局）"), "第 1 局报告首行“本次种子：2（当前第 1 局）”")
	expect_lines(d, [
		"样本：1 局 / 0 场（场次为已完成对局）",
		UNMATCHED_ONE,
		"先手（庄家）胜率：100.0%（1/1）",
		"流局率：0.0%（0/1）",
		"首次立直巡数：—（0 局；双立直=1）",
		"每场局数：—（0 场）",
		"（1 次）",
		ITEM_USAGE_LINE,
		"护身符抵消：0 次",
		DATA_LINE,
	], "第 1 局")
	check(d.dialog_text.contains("选牌耗时：平均 ") and d.dialog_text.contains(" ms，中位 ") and d.dialog_text.contains(" ms（1 次）"), "第 1 局选牌耗时记录为 1 次样本")
	check(d.dialog_text.contains("起手听牌率：我方 0.0%（0/1）") or d.dialog_text.contains("起手听牌率：我方 100.0%（1/1）"), "第 1 局起手听牌率含我方 1 局分母")
	check(d.dialog_text.contains("对手 0.0%（0/1）") or d.dialog_text.contains("对手 100.0%（1/1）"), "第 1 局起手听牌率含对手 1 局分母")
	await shot("report_round1")
	await close_report(d)
	check(not is_instance_valid(d), "第 1 局报告关闭后销毁")

	# —— 第 2 局：倍满自摸，1200→400，对局继续；2 局 / 0 场，2 局未计入场次 ——
	await advance_next_round()
	check(table.duel.number == 2, "进入第 2 局")
	await play_tsumo_round(TSUMO_BAIMAN, 42)
	g = table.game
	check(g.phase == Round.Phase.END, "第 2 局结束进入结算")
	same(g.life, [2000, 400], "第 2 局后生命 [2000,400]")
	check(find_button("下一局") != null, "第 2 局后仍显示“下一局”")
	d = await open_report()
	check(d != null, "第 2 局后可打开报告")
	if d == null:
		return
	# 每局有独立种子：进入下一局后 duel.round_seed 已重新抽取（同局重试复现当前种子），报告首行显示当前小局种子与局数。
	var seed2: int = table.duel.round_seed
	check(d.dialog_text.begins_with("本次种子：%d（当前第 2 局）" % seed2), "第 2 局报告首行“本次种子：%d（当前第 2 局）”" % seed2)
	expect_lines(d, [
		"样本：2 局 / 0 场（场次为已完成对局）",
		UNMATCHED_TWO,
		"先手（庄家）胜率：100.0%（2/2）",
		"流局率：0.0%（0/2）",
		"每场局数：—（0 场）",
		"（2 次）",
		ITEM_USAGE_LINE,
		"护身符抵消：0 次",
		DATA_LINE,
	], "第 2 局")
	check(not d.dialog_text.contains("尚未计入已完成场次的小局：1 局"), "第 2 局弃场小局数更新为 2（非 1）")
	await close_report(d)
	check(not is_instance_valid(d), "第 2 局报告关闭后销毁")

	# —— 第 3 局：跳满自摸，400→0，本场胜利，场次完成；3 局 / 1 场，无未计入场次小局 ——
	await advance_next_round()
	check(table.duel.number == 3, "进入第 3 局")
	await play_tsumo_round(TSUMO_HANEMAN, 105)
	g = table.game
	check(g.phase == Round.Phase.END, "第 3 局结束进入结算")
	same(g.life, [2000, 0], "第 3 局后生命 [2000,0]")
	same(g.view(0).settlement.get("outcome", &""), &"win", "第 3 局后本场胜利")
	check(find_button("下一局") == null, "场次结束后不再显示“下一局”")
	check(find_button("再来一场") != null, "场次结束后显示“再来一场”")
	d = await open_report()
	check(d != null, "场次结束后可打开报告")
	if d == null:
		return
	var seed3: int = table.duel.round_seed
	check(d.dialog_text.begins_with("本次种子：%d（当前第 3 局）" % seed3), "场次结束报告首行“本次种子：%d（当前第 3 局）”" % seed3)
	expect_lines(d, [
		"样本：3 局 / 1 场（场次为已完成对局）",
		"先手（庄家）胜率：100.0%（3/3）",
		"流局率：0.0%（0/3）",
		"每场局数：平均 3.00 局/场（1 场）",
		"（3 次）",
		ITEM_USAGE_LINE,
		"护身符抵消：0 次",
		DATA_LINE,
	], "第 3 局（场次完成）")
	check(not d.dialog_text.contains("尚未计入已完成场次"), "场次完成后无“尚未计入场次”行")
	await shot("report_match")
	await close_report(d)
	check(not is_instance_valid(d), "场次结束报告关闭后销毁")

	# —— 再来一场（新场次）→ 固定种子 778（玩家庄，seed 777 为对手庄）打 1 局后弃场：4 局 / 1 场，1 局未计入场次 ——
	var again := find_button("再来一场")
	check(again != null, "“再来一场”按钮存在")
	if again != null:
		again.pressed.emit()
	await process_frame
	await process_frame
	check(table.duel.number == 1, "再来一场回到第 1 局")
	check(table.game.phase == Round.Phase.SELECT, "再来一场回到封存阶段")
	table.start(778, false)
	await process_frame
	same(table.duel.round_seed, 778, "固定新场次种子 778")
	same(table.game.wall.dealer, 0, "778 场由玩家坐庄（保证自摸夹具成立）")
	await play_tsumo_round(TSUMO_BAIMAN, 42)
	g = table.game
	check(g.phase == Round.Phase.END, "778 场第 1 局结束")
	same(g.life, [2000, 1200], "新场次第 1 局后生命 [2000,1200]")
	d = await open_report()
	check(d != null, "新场次第 1 局后可打开报告")
	if d == null:
		return
	check(d.dialog_text.begins_with("本次种子：778（当前第 1 局）"), "报告种子/局数跟随新场次“本次种子：778（当前第 1 局）”")
	expect_lines(d, [
		"样本：4 局 / 1 场（场次为已完成对局）",
		UNMATCHED_ONE,
		"先手（庄家）胜率：100.0%（4/4）",
		"流局率：0.0%（0/4）",
		"每场局数：平均 3.00 局/场（1 场）",
		"（4 次）",
		ITEM_USAGE_LINE,
		"护身符抵消：0 次",
		DATA_LINE,
	], "新场次第 1 局")
	await shot("report_round4")
	await close_report(d)
	check(not is_instance_valid(d), "新场次报告关闭后销毁")

	# —— 重新开场弃场（未结束小局不计入）：仍 4 局 / 1 场，1 局未计入场次；种子/局数更新 ——
	table.start(888, false)
	await process_frame
	check(table.game.phase == Round.Phase.SELECT, "重新开场回到封存阶段")
	same(table.duel.round_seed, 888, "弃场种子 888")
	check(seed_labels() == 0, "弃场后仍不显示“种子”标签")
	d = await open_report()
	check(d != null, "弃场后仍可打开报告")
	if d == null:
		return
	check(d.dialog_text.begins_with("本次种子：888（当前第 1 局）"), "弃场后报告“本次种子：888（当前第 1 局）”")
	expect_lines(d, [
		"样本：4 局 / 1 场（场次为已完成对局）",
		UNMATCHED_ONE,
		"先手（庄家）胜率：100.0%（4/4）",
		"流局率：0.0%（0/4）",
		"每场局数：平均 3.00 局/场（1 场）",
		"（4 次）",
		ITEM_USAGE_LINE,
		"护身符抵消：0 次",
		DATA_LINE,
	], "弃场")
	await shot("report_abandon")
	await close_report(d)
	check(not is_instance_valid(d), "弃场报告关闭后销毁")


# ——— 场景 C：playtest 停用时的报告兜底（保留种子/局数行 + 未启用提示，不崩溃） ———
func scenario_fallback() -> void:
	print("[3] 试玩记录停用（playtest=null）：兜底报告保留种子/局数行与未启用提示")
	var saved: Playtest = table.playtest
	table.playtest = null
	var d := await open_report()
	check(d != null, "playtest=null 时仍可打开报告对话框")
	if d != null:
		check(d.dialog_text.begins_with("本次种子：888（当前第 1 局）"), "兜底报告保留“本次种子：888（当前第 1 局）”")
		check(d.dialog_text.contains("试玩记录未启用（测试模式）"), "兜底文案“试玩记录未启用（测试模式）”")
		check(not d.dialog_text.contains("样本："), "兜底报告不含统计段")
		check(not d.dialog_text.contains("数据文件："), "兜底报告不含数据文件行")
		await shot("report_disabled")
		await close_report(d)
		check(not is_instance_valid(d), "兜底报告可关闭")
	table.playtest = saved
	check(table.playtest != null, "恢复内存 Playtest")
