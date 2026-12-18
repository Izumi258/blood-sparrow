extends SceneTree

# 首局引导条测试：位置/非模态/文案随状态切换/跳过/首局结束关闭/重开与重启行为。
# 全程使用内存 Playtest，不写真实 user://playtest.jsonl；截图仅非 headless 时保存。
const Table = preload("res://table.gd")
const Round = preload("res://rules/round.gd")
const Playtest = preload("res://rules/playtest.gd")
const Tutorial = preload("res://table_tutorial.gd")
const Items = preload("res://rules/items.gd")

const STD_AI := [0, 4, 8, 12, 16, 20, 24, 28, 32, 36, 40, 44, 48]
const STD_PLAYER := [56, 60, 64, 68, 72, 76, 80, 84, 88, 92, 96, 100, 104, 105]
const TSUMO_PLAYER := [8, 12, 16, 20, 24, 28, 48, 52, 56, 68, 72, 76, 96, 97]
const BAR := Rect2(80, 580, 1150, 24)

# 文案逐字对照 table_tutorial.gd，防止改文案时静默漂移。
const T_SELECT := "点选 4 张封存：封存牌本局不回牌墙、不入牌河、不计舍牌；选满后点右下「确认封存」。"
const T_CHOOSING := "立直宣言：立直棒已拿起，点任意发黄光的牌立即立直舍出并抛出点棒；点其它可打牌或右键/Esc 取消，不扣生命。"
const T_OFFER := "和牌机会出现：先点上方和牌按钮，和牌优先于道具；不想和牌按下方提示操作。"
const T_PASS := "对手舍牌：有吃/碰/杠或和牌机会时按下方按钮；都没有时自动过牌，不用点「过」。"
const T_KAN := "对手申请加杠：可抢杠和牌；没有和牌机会时自动过牌，过牌后对手补摸。"
const T_RIICHI := "立直中：摸到什么就自动摸切；只有可暗杠或自摸、荣和时才会出现按钮。"
const T_RINSHAN := "杠后补摸：本次不能换牌、不能使用道具；点这张岭上牌舍出。"
const T_AFTER_CALL := "吃碰后直接出牌：本次不能换牌或替代牌，也不能使用道具；点一张手牌舍出。"
const T_USED := "本次已使用道具，本巡不能再换；点一张手牌舍出；听牌时可点下方点棒立直。"
const T_ITEM_WINDOW := "出牌前可用一件道具。老花镜看手牌、铜镜看牌墙、收音机看向听、磁铁夺道具、护身符抵2伤、绷带回1命。"
const T_DEFAULT := "轮到你了：点一张手牌舍出；绿色提示给出建议；听牌时可点下方点棒，再点发黄光的牌立直。"
const T_OPPONENT := "对手行动中，请稍候；轮到你时再按提示操作。"
const T_FALLBACK := "按当前提示操作；可随时点右侧「跳过引导」。"

var table: Table
var checks := 0
var failures := 0


func _init() -> void:
	run.call_deferred()


func run() -> void:
	table = Table.new()
	# 必须在 add_child 之前替换：_ready() 只在 playtest == null 时新建默认真实日志记录器。
	table.playtest = Playtest.new("")
	table.settings_path = ""
	# 本用例逐帧核对引导文案：关掉自动过牌与自动摸切，否则响应阶段会自行推进。
	table.auto_actions = false
	root.add_child(table)
	await process_frame
	Engine.time_scale = 4.0
	await scenario_select_restart_end()
	await scenario_state_texts()
	await scenario_skip()
	Engine.time_scale = 1.0
	print("Tutorial checks: %d, failures: %d" % [checks, failures])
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


func fresh_table() -> void:
	if table != null:
		table.queue_free()
		await process_frame
	table = Table.new()
	table.playtest = Playtest.new("")
	table.settings_path = ""
	table.auto_actions = false
	root.add_child(table)
	await process_frame


func tut() -> Control:
	return table.layer.get_node_or_null("Tutorial") as Control


func tut_text() -> String:
	var node := tut()
	if node == null:
		return ""
	var label := node.get_node_or_null("TutorialText") as Label
	return label.text if label != null else ""


func skip_button() -> Button:
	var node := tut()
	if node == null:
		return null
	return node.get_node_or_null("TutorialSkip") as Button


func find_button(value: String) -> Button:
	for node in table.layer.get_children():
		if node is Button and (node as Button).text == value:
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


func rect_overlap(a: Rect2, b: Rect2) -> bool:
	return a.position.x < b.end.x and b.position.x < a.end.x and a.position.y < b.end.y and b.position.y < a.end.y


func check_clear(rect: Rect2, who: String, blockers: Array) -> void:
	for entry in blockers:
		check(not rect_overlap(rect, entry[1]), "%s 不与 %s 重叠" % [who, entry[0]])


func wait_until(pred: Callable, timeout := 12.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(timeout * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if pred.call():
			return true
		await process_frame
	return pred.call()


func override_hands(player: Array, drawn: int, ai: Array, dead4 := 107) -> void:
	var g: Round = table.game
	g.hands[0] = player.duplicate()
	g.drawn = drawn
	g.hands[1] = ai.duplicate()
	g.wall.dead[4] = dead4
	table.refresh()
	await process_frame


# 用 seed 2（玩家庄）进入己方正常摸牌后的出牌窗口，并固定双方手牌避免随机和牌/鸣牌。
func begin_discard(with_items := true) -> Round:
	table.start(2, with_items)
	await process_frame
	for node in playable():
		(node as Button).pressed.emit()
	find_button("确认封存").pressed.emit()
	await process_frame
	await override_hands(STD_PLAYER, 105, STD_AI, 107)
	return table.game


# ——— 场景 1：首局出现、几何与非模态、重开/重试保留、首局结束自动关闭、第二局/新对局不再出现、重启再现 ———
func scenario_select_restart_end() -> void:
	print("[1] 首局出现 / 布局非模态 / 重开保留 / 首局结束关闭 / 次局与新对局不再出现 / 重启再现")
	table.start(2, true)
	await process_frame
	check(table.game.phase == Round.Phase.SELECT, "进入封存阶段")
	check(table.tutorial_on == true and table.tutorial_active == true, "首局引导默认开启且生效")
	var node := tut()
	check(node != null, "首局封存阶段出现引导条")
	check(node is Panel, "引导条是 Panel")
	if node == null:
		return
	same(node.position, BAR.position, "引导条位置 (80,580)")
	same(node.size, BAR.size, "引导条尺寸 1150×24")
	check(node.mouse_filter == Control.MOUSE_FILTER_IGNORE, "引导条不拦截点击（mouse_filter=IGNORE）")
	var title := node.get_node_or_null("TutorialTitle") as Label
	var body := node.get_node_or_null("TutorialText") as Label
	check(title != null and title.text == "首局引导", "引导条标题“首局引导”")
	check(body != null, "引导条文案节点存在")
	if body != null:
		check(body.mouse_filter == Control.MOUSE_FILTER_IGNORE, "引导文案不拦截点击")
		same(body.text, T_SELECT, "封存阶段文案")
		same(table.tutorial_text, T_SELECT, "tutorial_text 与封存文案一致")
	same(tut_text(), T_SELECT, "界面文案与预期一致")
	# 跳过按钮位于引导条右侧内部。
	var sb := skip_button()
	check(sb != null, "跳过引导按钮存在")
	if sb != null:
		same(sb.text, "跳过引导", "跳过按钮文案")
		check(sb.focus_mode == Control.FOCUS_NONE, "跳过按钮不抢焦点")
		check(sb.tooltip_text == "关闭首局引导，不改变牌局", "跳过按钮 tooltip")
		var skip_rect := Rect2(node.position + sb.position, sb.size)
		same(skip_rect, Rect2(1112, 580, 110, 24), "跳过按钮位于引导条右侧 (1112,580,110,24)")
		check(sb.position.x >= 0.0 and sb.position.x + sb.size.x <= BAR.size.x, "跳过按钮在引导条范围内")
		check(skip_rect.position.y >= BAR.position.y and skip_rect.end.y <= BAR.end.y, "跳过按钮高度在引导条内")
	# 引导条不压住任何可交互内容（手牌/候选标签/立直/确认/提示/结算/道具/情报条/footer）。
	check_clear(BAR, "引导条", [
		["手牌区", Rect2(0, 465, 1280, 94)],
		["立直候选标签区", Rect2(0, 561, 1280, 17)],
		["和牌/提示按钮", Rect2(290, 399, 240, 37)],
		["立直按钮", Rect2(1040, 626, 170, 56)],
		["确认封存/确认立直", Rect2(972, 624, 226, 56)],
		["结算标题区", Rect2(25, 619, 234, 42)],
		["我方道具栏", Rect2(80, 398, 196, 38)],
		["底部提示/情报条", Rect2(80, 690, 1150, 28)],
		["提示/指南行", Rect2(100, 631, 1080, 24)],
	])
	check(playable().size() == 17, "引导条存在时 17 张手牌仍可点（不拦截）")
	# 引导条不遮挡 layer 上任何可交互按钮或标签（背景大面板/手牌容器层不算内容）。
	var overlaps: Array = []
	for child in table.layer.get_children():
		if child == node:
			continue
		if not (child is Button or child is Label):
			continue
		var rect := Rect2((child as Control).position, (child as Control).size)
		if rect_overlap(BAR, rect):
			overlaps.append("%s:%s" % [child.get_class(), str((child as Control).get("text"))])
	check(overlaps.is_empty(), "引导条不与 layer 上按钮/标签重叠（实际重叠 %s）" % str(overlaps))
	await shot("tutorial_select")

	# 首局未结束且未跳过：同局重试与重新开场后仍出现。
	table.retry()
	await process_frame
	check(tut() != null and tut_text() == T_SELECT, "首局未结束：同局重试后引导仍出现且为封存文案")
	table.start(2, true)
	await process_frame
	check(tut() != null and tut_text() == T_SELECT, "首局未结束：重新开场后引导仍出现")
	check(table.tutorial_on == true, "重新开场不重置会话级引导开关")

	# 正常选牌确认后进入出牌窗口：文案切换为道具窗口说明。
	for pick in playable():
		(pick as Button).pressed.emit()
	find_button("确认封存").pressed.emit()
	await process_frame
	await override_hands(STD_PLAYER, 105, STD_AI, 107)
	var g: Round = table.game
	check(g.phase == Round.Phase.DISCARD and g.view(0).actor == 0, "进入己方出牌窗口")
	same(table.tutorial_text, T_ITEM_WINDOW, "出牌窗口文案（含道具说明）")
	same(tut_text(), T_ITEM_WINDOW, "出牌窗口界面文案")
	check(table.tutorial_active == true, "出牌窗口引导仍生效")
	check(playable().size() == 14, "引导条存在时 14 张手牌可出")
	await shot("tutorial_discard")

	# 和牌机会优先：文案切为“和牌机会出现”。
	await override_hands(TSUMO_PLAYER, 97, STD_AI, 21)
	check(g.view(0).offer.get("action", &"") == &"tsumo", "构造自摸和牌机会")
	same(table.tutorial_text, T_OFFER, "和牌机会文案（和牌优先于道具）")
	same(tut_text(), T_OFFER, "和牌机会界面文案")
	await shot("tutorial_offer")
	var win := find_button_prefix("自摸")
	check(win != null, "和牌按钮存在")
	if win != null:
		win.pressed.emit()
	await process_frame
	check(g.phase == Round.Phase.END, "和牌后进入结算")
	check(tut() == null, "首局结束（END）引导条自动关闭")
	check(table.tutorial_on == false, "首局结束后会话级开关关闭")
	check(table.tutorial_active == false, "首局结束后 tutorial_active 为假")
	same(table.tutorial_text, "", "首局结束后 tutorial_text 清空")
	check(playable().is_empty(), "结算阶段不可出牌")

	# 下一局（第 2 局）不再出现。
	var next := find_button("下一局")
	check(next != null, "首局结束可下一局")
	if next != null:
		next.pressed.emit()
	await process_frame
	check(table.duel.number == 2, "进入第 2 局")
	check(table.game.phase == Round.Phase.SELECT, "第 2 局回到封存阶段")
	check(tut() == null, "第 2 局不出现引导条")
	check(table.tutorial_on == false, "第 2 局引导开关保持关闭")
	check(playable().size() == 17, "第 2 局封存仍可点")
	# 同会话新对局（重新开场）也不再出现。
	table.start(2, true)
	await process_frame
	check(table.duel.number == 1 and tut() == null, "同会话内新对局不再出现引导条")

	# 重启游戏（新 table 实例）后重新出现。
	await fresh_table()
	table.start(2, true)
	await process_frame
	check(tut() != null and tut_text() == T_SELECT, "重启游戏后首局引导重新出现")
	check(table.tutorial_on == true, "重启后会话级开关恢复默认")


# ——— 场景 2：文案随牌局状态逐一切换 ———
func scenario_state_texts() -> void:
	print("[2] 文案随状态切换：出牌/和牌/立直选牌/立直中/杠补摸/鸣牌后/使用道具后/对手回合/响应/无道具默认")
	var g: Round = await begin_discard(true)
	check(tut() != null, "新对局首局引导出现")
	same(table.tutorial_text, T_ITEM_WINDOW, "基线：道具窗口文案")
	same(tut_text(), T_ITEM_WINDOW, "基线：界面文案")

	# 和牌机会（自摸）与还原。
	var hand0: Array = g.hands[0].duplicate()
	var drawn0: int = g.drawn
	var dead4: int = g.wall.dead[4]
	await override_hands(TSUMO_PLAYER, 97, STD_AI, 21)
	check(g.view(0).offer.get("action", &"") == &"tsumo", "构造和牌机会")
	same(table.tutorial_text, T_OFFER, "和牌机会文案")
	same(tut_text(), T_OFFER, "和牌机会界面文案")
	g.hands[0] = hand0
	g.drawn = drawn0
	g.wall.dead[4] = dead4
	table.refresh()
	await process_frame
	same(table.tutorial_text, T_ITEM_WINDOW, "还原后回到道具窗口文案")

	# 立直宣言待机（点棒已抛）：先摆一手可立直的手牌。
	var hold: Array = g.hands[0].duplicate()
	var hold_drawn: int = g.drawn
	g.hands[0] = [8, 12, 16, 20, 24, 28, 48, 52, 56, 72, 76, 80, 96, 68]
	g.actor = 0
	g.drawn = 68
	g.phase = Round.Phase.DISCARD
	table.refresh()
	table.arm_riichi()
	await process_frame
	check(table.riichi_armed == true, "进入立直宣言待机")
	same(table.tutorial_text, T_CHOOSING, "宣言待机文案")
	same(tut_text(), T_CHOOSING, "宣言待机界面文案")
	table.cancel_riichi()
	g.hands[0] = hold
	g.drawn = hold_drawn
	g.phase = Round.Phase.DISCARD
	table.refresh()
	await process_frame
	same(table.tutorial_text, T_ITEM_WINDOW, "取消宣言后回到道具窗口文案")

	# 立直中。
	g.riichi[0] = true
	table.refresh()
	await process_frame
	same(table.tutorial_text, T_RIICHI, "立直中文案")
	same(tut_text(), T_RIICHI, "立直中界面文案")
	g.riichi[0] = false
	table.refresh()
	await process_frame

	# 杠后补摸。
	g.rinshan = true
	table.refresh()
	await process_frame
	same(table.tutorial_text, T_RINSHAN, "杠补摸文案")
	same(tut_text(), T_RINSHAN, "杠补摸界面文案")
	g.rinshan = false
	table.refresh()
	await process_frame

	# 鸣牌后直接出牌（drawn = -1）。
	g.drawn = -1
	table.refresh()
	await process_frame
	same(table.tutorial_text, T_AFTER_CALL, "鸣牌后直接出牌文案")
	same(tut_text(), T_AFTER_CALL, "鸣牌后直接出牌界面文案")
	g.drawn = drawn0
	table.refresh()
	await process_frame
	same(table.tutorial_text, T_ITEM_WINDOW, "还原摸牌后回到道具窗口文案")

	# 使用道具后：点护身符（构造己方持有护身符、生命 9），使用后窗口关闭并切文案。
	var items0: Array = g.items[0].duplicate()
	var amulet0: Array = g.amulet.duplicate()
	var life0: Array = g.life.duplicate()
	g.items[0] = [0, 0, 0, 0, 1, 0]
	g.amulet = [false, false]
	g.life = [9, 9]
	table.refresh()
	await process_frame
	same(table.tutorial_text, T_ITEM_WINDOW, "持有护身符时仍为道具窗口文案")
	var amulet_btn := table.layer.get_node_or_null("Item_amulet") as Button
	check(amulet_btn != null and not amulet_btn.disabled, "护身符按钮可用")
	if amulet_btn != null:
		amulet_btn.pressed.emit()
	await process_frame
	check(g.view(0).item_used == true, "使用道具后 item_used=true")
	same(table.notice_text, "使用 护身符：已生效，下次受伤 -2", "护身符提示")
	same(table.tutorial_text, T_USED, "使用道具后文案（本巡不能再换）")
	same(tut_text(), T_USED, "使用道具后界面文案")
	check(playable().size() == 14, "使用道具后仍可出牌")
	g.item_used = false
	g.items[0] = items0
	g.amulet = amulet0
	g.life = life0
	table.refresh()
	await process_frame
	same(table.tutorial_text, T_ITEM_WINDOW, "还原道具状态后回到道具窗口文案")

	# 真实出牌：对手回合文案 → 对手过牌/摸牌/舍牌 → 响应阶段文案 → 过牌摸牌 → 道具窗口文案。
	table.pieces[105].pressed.emit()
	check(g.view(0).actor == 1, "己方出牌后轮到对手")
	same(table.tutorial_text, T_OPPONENT, "对手回合文案")
	same(tut_text(), T_OPPONENT, "对手回合界面文案")
	check(await wait_until(func(): return g.view(0).actor == 0 or g.phase == Round.Phase.END), "对手行动完成并回到己方响应")
	check(g.phase == Round.Phase.RESPONSE and g.view(0).can_pass, "己方处于响应阶段")
	same(table.tutorial_text, T_PASS, "对手舍牌响应文案")
	same(tut_text(), T_PASS, "对手舍牌响应界面文案")
	var pass_btn := find_button("过 · 摸牌")
	if pass_btn == null:
		pass_btn = find_button("过 · 流局")
	check(pass_btn != null, "响应阶段过牌按钮存在")
	if pass_btn != null:
		pass_btn.pressed.emit()
	await process_frame
	check(g.view(0).actor == 0 and g.phase == Round.Phase.DISCARD, "过牌后己方摸牌进入出牌窗口")
	same(table.tutorial_text, T_ITEM_WINDOW, "摸牌后回到道具窗口文案")
	same(tut_text(), T_ITEM_WINDOW, "摸牌后界面文案")
	check(playable().size() == 14, "摸牌后 14 张手牌可出")

	# 抢杠响应与兜底文案：用最小合成视图校验 describe 分支（真实抢杠状态由 rules 测试覆盖）。
	var kan_view := {"can_select": false, "offer": {}, "can_pass": true, "can_discard": false, "actor": 0}
	same(Tutorial.describe(kan_view, false, Round.Phase.KAN_RESPONSE), T_KAN, "抢杠响应文案（describe）")
	var none_view := {"can_select": false, "offer": {}, "can_pass": false, "can_discard": false, "actor": -1}
	same(Tutorial.describe(none_view, false, Round.Phase.DISCARD), T_FALLBACK, "兜底文案（describe）")

	# 无道具模式（items_enabled=false）：出牌窗口用默认文案。
	table.start(2, false)
	await process_frame
	same(table.tutorial_text, T_SELECT, "无道具模式封存文案相同")
	for node in playable():
		(node as Button).pressed.emit()
	find_button("确认封存").pressed.emit()
	await process_frame
	check(table.game.view(0).can_discard and not table.game.view(0).item_window, "无道具模式不进入道具窗口")
	same(table.tutorial_text, T_DEFAULT, "无道具模式出牌窗口默认文案")
	same(tut_text(), T_DEFAULT, "无道具模式界面文案")


# ——— 场景 3：跳过引导后本会话不再出现，且不改变牌局 ———
func scenario_skip() -> void:
	print("[3] 跳过引导：立即关闭 / 重试与重开不再出现 / 不暂停计时不改变牌局")
	await fresh_table()
	table.start(2, true)
	await process_frame
	check(tut() != null, "新对局首局引导出现")
	var started: int = table.selection_started_ms
	var sb := skip_button()
	check(sb != null, "跳过按钮存在")
	if sb == null:
		return
	sb.pressed.emit()
	await process_frame
	check(tut() == null, "点“跳过引导”后引导条立即消失")
	check(table.tutorial_on == false, "跳过引导后会话级开关关闭")
	check(table.tutorial_active == false, "跳过引导后 tutorial_active 为假")
	same(table.tutorial_text, "", "跳过引导后 tutorial_text 清空")
	same(table.selection_started_ms, started, "跳过引导不重置选牌计时")
	check(playable().size() == 17, "跳过引导后手牌仍可点")
	# 同局重试 / 重新开场 / 新对局 / 提示开关均不再出现。
	table.retry()
	await process_frame
	check(tut() == null, "跳过引导后同局重试不再出现")
	table.start(2, true)
	await process_frame
	check(tut() == null, "跳过引导后重新开场不再出现")
	check(table.tutorial_on == false, "重新开场不恢复已跳过的引导")
	table.toggle_guide()
	await process_frame
	check(tut() == null, "跳过引导后切换提示开关不再出现")
	check(table.guide_enabled == false, "提示开关切换为关闭")
	# 跳过不改变牌局：正常选牌、确认、出牌。
	check(table.game.phase == Round.Phase.SELECT, "仍在封存阶段")
	for node in playable():
		(node as Button).pressed.emit()
	var confirm := find_button("确认封存")
	check(confirm != null and not confirm.disabled, "跳过引导后仍可选满 4 张并确认")
	if confirm != null:
		confirm.pressed.emit()
	await process_frame
	var g: Round = table.game
	check(g.phase == Round.Phase.DISCARD and g.view(0).actor == 0, "跳过引导后正常进入出牌窗口")
	check(tut() == null, "出牌窗口仍无引导条")
	check(playable().size() == 14, "跳过引导后 14 张手牌可出")
