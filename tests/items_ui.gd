extends SceneTree

# 道具 UI 测试：道具栏、可用性、六件道具效果/情报、提示、结算有效伤害、跨局携带、AI 使用。
# 覆盖契约 6.3 的 7 组场景 + 磁铁→磁铁（人类/AI）。全程使用内存 Playtest，不写真实 user://playtest.jsonl。
const Table = preload("res://table.gd")
const Round = preload("res://rules/round.gd")
const Playtest = preload("res://rules/playtest.gd")
const Items = preload("res://rules/items.gd")
const Guide = preload("res://rules/guide.gd")
const TableItems = preload("res://table_items.gd")

const STD_AI := [0, 4, 8, 12, 16, 20, 24, 28, 32, 36, 40, 44, 48]
const STD_PLAYER := [56, 60, 64, 68, 72, 76, 80, 84, 88, 92, 96, 100, 104, 105]
const RON_AI := [12, 16, 20, 21, 25, 28, 29, 32, 36, 48, 52, 61, 62]
const RON_PLAYER := [0, 4, 8, 40, 44, 68, 76, 80, 84, 88, 92, 96, 105, 56]
const TSUMO_PLAYER := [8, 12, 16, 20, 24, 28, 48, 52, 56, 68, 72, 76, 96, 97]

var table: Table
var checks := 0
var failures := 0


func _init() -> void:
	run.call_deferred()


func run() -> void:
	table = Table.new()
	# 必须在 add_child 之前替换：_ready() 只会在 playtest == null 时新建默认真实日志记录器。
	table.playtest = Playtest.new("")
	# 逐帧核对道具按钮与手牌可点范围：关掉自动过牌与自动摸切，由用例自己推进响应阶段。
	table.auto_actions = false
	root.add_child(table)
	await process_frame
	Engine.time_scale = 4.0
	await scenario_select()
	await scenario_bandage()
	await scenario_amulet_settlement()
	await scenario_magnet()
	await scenario_intel()
	await scenario_unavailable()
	await scenario_carry()
	await scenario_ai()
	Engine.time_scale = 1.0
	print("Items UI checks: %d, failures: %d" % [checks, failures])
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
	# 统一以 ui_ 前缀存放：仓库 .work/shots/（交付用）与 user://（本机查看）各一份，不覆盖 lead_*。
	var dir := ProjectSettings.globalize_path("res://.work/shots")
	DirAccess.make_dir_recursive_absolute(dir)
	image.save_png(dir.path_join("ui_" + name + ".png"))
	image.save_png("user://ui_" + name + ".png")


func find_button(value: String) -> Button:
	for node in table.layer.get_children():
		if node is Button and (node as Button).text == value:
			return node
	return null


func find_label(value: String) -> Label:
	for node in table.layer.get_children():
		if node is Label and (node as Label).text == value:
			return node
	return null


func find_label_prefix(prefix: String) -> Label:
	for node in table.layer.get_children():
		if node is Label and (node as Label).text.begins_with(prefix):
			return node
	return null


func item_button(key: StringName) -> Button:
	return table.layer.get_node_or_null("Item_" + str(key)) as Button


func opponent_label() -> Label:
	return table.layer.get_node_or_null("OpponentItems") as Label


func notice_label() -> Label:
	return table.layer.get_node_or_null("NoticeLabel") as Label


func intel_label() -> Label:
	return table.layer.get_node_or_null("IntelLabel") as Label


func intel_text() -> String:
	return TableItems.intel_text(table.game.view(0))


func opts(v: Dictionary) -> Array:
	var out: Array = []
	for key in v.get("item_options", []):
		out.append(key)
	return out


# 与旧 table_test 相同的可点手牌区定义：position.y ∈ [440, 500)。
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


func wait_until(pred: Callable, timeout := 8.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(timeout * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if pred.call():
			return true
		await process_frame
	return pred.call()


func history_has(action: StringName, seat: int, key: StringName = &"") -> bool:
	for entry in table.game.history:
		if not (entry is Array) or entry.size() < 2:
			continue
		if entry[0] != action or int(entry[1]) != seat:
			continue
		if key == &"" or (entry.size() > 2 and entry[2] == key):
			return true
	return false


func _inventory(counts: Dictionary) -> Array:
	var out: Array = [0, 0, 0, 0, 0, 0]
	for k in Items.KEYS.size():
		out[k] = int(counts.get(Items.KEYS[k], 0))
	return out


func _sum(counts: Array) -> int:
	var total := 0
	for n in counts:
		total += int(n)
	return total


# 用 seed 2（玩家庄）进入己方正常摸牌后的出牌窗口，再覆写双方道具/生命/立直注，得到可控测试态。
func begin_discard(items0: Dictionary, items1: Dictionary, life := [12, 12], amulet := [false, false], pool := 0):
	table.start(2, true)
	await process_frame
	for i in 4:
		var tiles := playable()
		if i >= tiles.size():
			check(false, "封存阶段手牌不足 4 张")
			return table.game
		tiles[i].pressed.emit()
	var confirm := find_button("确认封存")
	if confirm == null or confirm.disabled:
		check(false, "确认封存按钮不可用")
		return table.game
	confirm.pressed.emit()
	var g: Round = table.game
	check(g.view(0).phase == Round.Phase.DISCARD and g.view(0).actor == 0, "进入己方出牌窗口（seed 2 玩家庄）")
	g.items = [_inventory(items0), _inventory(items1)]
	g.amulet = amulet.duplicate()
	g.life = life.duplicate()
	g.pool = pool
	table.notice_text = ""
	table.notice_ms = 0
	table.refresh()
	return g


func override_hands(player: Array, drawn: int, ai: Array, dead4 := 21) -> void:
	var g: Round = table.game
	g.hands[0] = player.duplicate()
	g.hands[1] = ai.duplicate()
	g.drawn = drawn
	g.wall.dead[4] = dead4
	table.refresh()


# ——— 场景 1：封存阶段道具栏布局、只读、引导条、顶栏、无道具模式 ———
func scenario_select() -> void:
	print("[1] 封存阶段：布局 / 只读 / 引导条 / 顶栏 / 无道具模式")
	table.start(2, true)
	await process_frame
	var g: Round = table.game
	var v := g.view(0)
	check(v.phase == Round.Phase.SELECT, "道具局进入封存阶段")
	check(g.items_enabled, "道具局启用道具")
	same(_sum(g.items[0]), 2, "我方开局 2 件")
	same(_sum(g.items[1]), 2, "对手开局 2 件")
	check(playable().size() == 17, "封存阶段 17 张手牌可点（引导条不拦截）")

	# 顶栏：原种子位置改为“试玩记录”，其余按钮位置不变。
	for item in [
		["试玩记录", Vector2(822, 16), Vector2(156, 46)],
		["设置", Vector2(723, 16), Vector2(94, 46)],
		["同局重试", Vector2(983, 16), Vector2(116, 46)],
		["重新开场", Vector2(1112, 16), Vector2(130, 46)],
		["役种表", Vector2(336, 16), Vector2(106, 46)],
	]:
		var b := find_button(String(item[0]))
		check(b != null, "顶栏按钮“%s”存在" % String(item[0]))
		if b != null:
			check(b.position == item[1] and b.size == item[2], "顶栏按钮“%s”位于 %s" % [String(item[0]), str(item[1])])
	check(find_label_prefix("种子") == null, "顶栏不再常显种子标签")

	# 对手道具栏：只读、公开库存、tooltip、位置。
	var opp := opponent_label()
	check(opp != null, "对手道具栏存在")
	if opp != null:
		var rect := Rect2(opp.position, opp.size)
		same(opp.text, TableItems.opponent_text(table, v), "对手道具栏文本")
		check(opp.text.begins_with("对手 "), "对手道具栏含“对手 ”前缀")
		check(opp.mouse_filter != Control.MOUSE_FILTER_STOP, "对手道具栏不拦截点击")
		check(opp.tooltip_text.begins_with("对手持有："), "对手道具栏 tooltip 为持有明细")
		for k in Items.KEYS.size():
			var count: int = int(v.other_items[k])
			if count > 0:
				var short: String = Items.short_name(Items.KEYS[k])
				check(opp.text.contains(short + ("×%d" % count if count > 1 else "")), "对手道具栏显示 " + short)
				check(opp.tooltip_text.contains(Items.display(Items.KEYS[k])), "对手 tooltip 含 " + Items.display(Items.KEYS[k]))
		check(rect.position == Vector2(80, 162), "对手道具栏位置 (80,162)")
		check(rect.end.y <= 186.0, "对手道具栏底边 ≤186")
		check_clear(rect, "对手道具栏", [
			["引导条", Rect2(80, 580, 1150, 24)],
			["情报条", Rect2(80, 690, 1150, 28)],
			["对手已封存文字", Rect2(64, 142, 174, 18)],
			["对手血条", Rect2(70, 136, 164, 6)],
			["对手暗牌区", Rect2(320, 96, 480, 45)],
			["对手副露最左组", Rect2(302, 148, 149, 34)],
		])

	# 己方 6 格道具栏：位置、尺寸、文本、tooltip、全部置灰（封存阶段不可用）。
	check(item_button(Items.GLASSES) != null, "己方道具按钮已绘制（6 格）")
	var own_rects: Array = []
	for k in Items.KEYS.size():
		var key: StringName = Items.KEYS[k]
		var b := item_button(key)
		check(b != null, "道具按钮 %s 存在" % str(key))
		if b == null:
			continue
		var rect := Rect2(b.position, b.size)
		own_rects.append([str(key), rect])
		var count: int = int(v.items[k])
		check(b.disabled, "封存阶段 %s 不可用" % str(key))
		check(b.position.x == float([80, 146, 212][k % 3]) and b.position.y == float([398, 417][k / 3]), "%s 位于 3×2 网格" % str(key))
		check(b.size.x == 64.0 and b.size.y <= 20.0, "%s 紧凑尺寸（64×≤20）" % str(key))
		check(rect.end.y <= 437.0, "%s 底边 ≤437（不进 playable 区）" % str(key))
		check(b.clip_text, "%s 文本裁剪不溢出" % str(key))
		same(b.get_meta("item_key", &""), key, "%s 携带道具标识" % str(key))
		same(b.text, ("—" if count == 0 else "%s×%d" % [Items.short_name(key), count]), "%s 文本" % str(key))
		check(b.tooltip_text.contains(Items.display(key)) and b.tooltip_text.contains(Items.hint(key)), "%s tooltip 含名称与说明" % str(key))
		if count > 0:
			check(b.tooltip_text.contains("持有 %d 件" % count), "%s tooltip 含持有数" % str(key))
		else:
			check(b.tooltip_text.contains("未持有"), "%s tooltip 标注未持有" % str(key))
	for i in own_rects.size():
		for j in range(i + 1, own_rects.size()):
			check(not rect_overlap(own_rects[i][1], own_rects[j][1]), "道具格 %s 与 %s 不重叠" % [own_rects[i][0], own_rects[j][0]])
	var blockers := [
		["offer 按钮区", Rect2(290, 399, 240, 37)],
		["引导条", Rect2(80, 580, 1150, 24)],
		["情报条", Rect2(80, 690, 1150, 28)],
		["手牌区", Rect2(60, 449, 1160, 110)],
		["立直候选标签区", Rect2(100, 560, 1080, 18)],
		["立直按钮", Rect2(1040, 626, 170, 56)],
		["确认封存按钮", Rect2(972, 624, 226, 56)],
		["我的副露", Rect2(1076, 401, 149, 34)],
		["对手副露最左组", Rect2(302, 148, 149, 34)],
		["我的已封存文字", Rect2(80, 226, 196, 17)],
	]
	for entry in own_rects:
		check_clear(entry[1], "己方道具格 " + entry[0], blockers)

	# 首局引导条：非模态、不拦截、位置与跳过按钮。
	var tut := table.layer.get_node_or_null("Tutorial") as Control
	check(tut != null, "首局引导条存在")
	if tut != null:
		check(tut.position == Vector2(80, 580) and tut.size == Vector2(1150, 24), "引导条位于 (80,580,1150,24)")
		check(tut.mouse_filter == Control.MOUSE_FILTER_IGNORE, "引导条不拦截点击")
		var ttext := tut.get_node_or_null("TutorialText") as Label
		check(ttext != null and ttext.text != "", "引导文案非空")
		if ttext != null:
			check(ttext.mouse_filter == Control.MOUSE_FILTER_IGNORE, "引导文案不拦截点击")
			check(ttext.text.contains("封存"), "封存阶段引导文案")
			check(not rect_overlap(Rect2(tut.position + ttext.position, ttext.size), Rect2(100, 560, 1080, 18)), "引导文案不压候选标签")
		var tskip := tut.get_node_or_null("TutorialSkip") as Button
		check(tskip != null, "跳过引导按钮存在")
		if tskip != null:
			var sr := Rect2(tut.position + tskip.position, tskip.size)
			check(tskip.position.x >= 1030.0 and tskip.position.x + tskip.size.x <= 1150.0, "跳过按钮位于引导条右侧")
			check(not rect_overlap(sr, Rect2(100, 560, 1080, 18)), "跳过按钮不压候选标签")
			check(not rect_overlap(sr, Rect2(60, 449, 1160, 110)), "跳过按钮不压手牌")
	await shot("items_select")

	# 无道具模式：完全不画道具栏与道具按钮，旧布局与 playable 断言不受影响。
	table.start(2, false)
	await process_frame
	check(table.game.items_enabled == false, "无道具局关闭道具")
	check(opponent_label() == null, "无道具局不画对手道具栏")
	var any_item := false
	for key in Items.KEYS:
		if item_button(key) != null:
			any_item = true
	check(not any_item, "无道具局不画己方道具按钮")
	var stray := false
	for node in table.layer.get_children():
		if node is Button:
			var by: float = (node as Button).position.y
			if by >= 394.0 and by < 440.0:
				stray = true
	check(not stray, "无道具局 y394..440 无按钮")
	check(table.layer.get_node_or_null("Tutorial") != null, "无道具局仍有首局引导")
	check(playable().size() == 17, "无道具局封存阶段 17 张可选")
	check(find_button("确认封存") != null, "无道具局可确认封存")
	check(find_button("试玩记录") != null, "无道具局仍有试玩记录按钮")


# ——— 场景 2：绷带（可用性、使用后窗口关闭、仍可出牌、提示条）———
func scenario_bandage() -> void:
	print("[2] 绷带：可用性 / 使用后窗口关闭 / 提示条")
	var g: Round = await begin_discard({Items.BANDAGE: 1}, {Items.BRONZE: 1}, [11, 9])
	var v := g.view(0)
	check(v.item_window, "出牌窗口开启")
	same(opts(v), [Items.BANDAGE], "仅绷带可用")
	check(not item_button(Items.BANDAGE).disabled, "绷带按钮可点")
	for key in Items.KEYS:
		if key != Items.BANDAGE:
			check(item_button(key).disabled, "绷带窗口其他按钮置灰：" + str(key))
	check(opponent_label().text == "对手 铜镜", "对手道具栏显示 铜镜")
	var tut_text := ""
	var tut := table.layer.get_node_or_null("Tutorial")
	if tut != null:
		tut_text = (tut.get_node("TutorialText") as Label).text
	check(tut_text.contains("出牌前可用一件道具"), "出牌窗口引导提示一件道具")
	check(playable().size() == 14, "使用道具前 14 张手牌可出")
	await shot("items_play")

	item_button(Items.BANDAGE).pressed.emit()
	v = g.view(0)
	same(g.life, [12, 9], "绷带回复 1 点生命（不超过 12）")
	same(g.items[0][5], 0, "绷带消耗 1 件")
	check(v.item_used, "使用后本窗口关闭（item_used）")
	check(v.item_options.is_empty(), "使用后 item_options 为空")
	same(item_button(Items.BANDAGE).text, "—", "绷带用尽后显示 —")
	for key in Items.KEYS:
		check(item_button(key).disabled, "使用后按钮置灰：" + str(key))
	same(table.notice_text, "使用 绷带：生命 11 → 12", "绷带效果提示")
	same(notice_label().text, "使用 绷带：生命 11 → 12", "提示显示在底部条")
	check(intel_label() == null, "无情报时只显示提示")
	check(notice_label().position.y >= 682.0 and notice_label().position.y + notice_label().size.y <= 718.0, "提示条位于 y682..718")
	check(playable().size() == 14, "使用道具后仍可出牌（14 张）")
	# 使用道具会整层重建，需重新取引导节点。
	tut = table.layer.get_node_or_null("Tutorial")
	if tut != null:
		tut_text = (tut.get_node("TutorialText") as Label).text
	check(tut_text.begins_with("本次已使用道具"), "使用后引导切换为“本次已使用道具”")
	check(history_has(&"item", 0, Items.BANDAGE), "history 记录 [item, 0, bandage]")
	await shot("items_notice")

	# 满血时绷带不可用。
	await begin_discard({Items.BANDAGE: 1}, {}, [12, 12])
	var v2 := table.game.view(0)
	check(not v2.item_options.has(Items.BANDAGE), "满血时绷带不在可用列表")
	check(item_button(Items.BANDAGE).disabled, "满血时绷带置灰")


# ——— 场景 3：护身符生效标记、和牌优先、结算有效伤害与抵消文案 ———
func scenario_amulet_settlement() -> void:
	print("[3] 护身符：生效标记 / 和牌优先 / 结算有效伤害（抵消 2，原 3）")
	var g: Round = await begin_discard({Items.AMULET: 2, Items.BANDAGE: 1}, {Items.BRONZE: 1}, [9, 9])
	check(not item_button(Items.AMULET).disabled, "护身符可点")
	item_button(Items.AMULET).pressed.emit()
	same(g.amulet, [true, false], "护身符生效")
	same(g.items[0][4], 1, "护身符消耗 1 件")
	same(item_button(Items.AMULET).text, "护符生效中", "护身符按钮显示生效标记")
	check(item_button(Items.AMULET).disabled, "生效护身符按钮置灰")
	same(table.notice_text, "使用 护身符：已生效，下次受伤 -2", "护身符效果提示")
	check(g.view(0).item_used, "护身符使用后窗口关闭")

	# 切到对手庄：玩家打出 56（6p），对手平和+断幺九荣和（原始 3 点），护身符抵消 2 → 有效 1。
	g.wall.dealer = 1
	override_hands(RON_PLAYER, 56, RON_AI, 100)
	check(g.view(0).last_discard == -1, "覆写后尚无舍牌")
	var tile56 := table.pieces.get(56) as Button
	check(tile56 != null and not tile56.disabled, "drawn=56 可点舍出")
	if tile56 != null:
		tile56.pressed.emit()
	check(await wait_until(func(): return table.game.phase == Round.Phase.END), "对手荣和结束本局")
	var v := g.view(0)
	var s: Dictionary = v.settlement
	var r: Dictionary = v.result
	check(not r.is_empty() and r.winner == 1 and r.action == &"ron", "对手荣和")
	same(r.damage, 3, "result.damage 为原始伤害 3")
	same(r.han, 2, "荣和 2 番（平和 + 断幺九）")
	same(s.raw_damage, 3, "settlement.raw_damage=3")
	same(s.damage, 1, "settlement.damage=1（有效伤害）")
	same(s.guard, 2, "settlement.guard=2")
	check(s.guard_used == true, "settlement.guard_used=true")
	same(s.after, [8, 9], "结算后生命 [8,9]")
	same(g.life, [8, 9], "game.life 只扣有效伤害 1")
	same(g.amulet, [false, false], "护身符抵消后消失")
	check(find_label("对手和牌") != null, "结算标题“对手和牌”")
	check(find_label("对手连庄") != null, "结算连庄提示（对手庄荣和）")
	check(find_label("我方   9 → 8") != null, "我方生命变化 9 → 8")
	check(find_label("对手   9 → 9") != null, "对手生命变化 9 → 9")
	check(find_label("受到 1 点伤害（护身符抵消 2，原 3）") != null, "结算注明护身符抵消 2、原 3")
	check(find_label("回收立直注 0") != null, "和牌者回收立直注 0")
	check(find_label("已清空") != null, "和牌后立直注显示已清空")
	check(find_button("下一局") != null, "尚有下一局按钮")
	same(item_button(Items.AMULET).text, "护符×1", "护身符计数恢复为 ×1（不再生效）")
	check(item_button(Items.AMULET).disabled, "结算时道具按钮不可用")
	same(opponent_label().text, "对手 铜镜", "结算时对手道具栏保留")
	check(notice_label() == null and intel_label() == null, "结算不显示旧提示/情报")
	check(playable().is_empty(), "结算时无可点手牌")
	await shot("items_settlement")

	# 3c 生效护身符在库存为 0 时仍要显示（己方按钮“护符生效中”、对手道具栏“护符生效中”）。
	g = await begin_discard({Items.AMULET: 1}, {}, [9, 9])
	item_button(Items.AMULET).pressed.emit()
	same(g.items[0][4], 0, "己方护身符库存归零")
	check(g.amulet == [true, false], "己方护身符已生效（库存 0）")
	same(item_button(Items.AMULET).text, "护符生效中", "己方护身符库存 0 时按钮仍显示生效中")
	check(item_button(Items.AMULET).disabled, "己方生效护身符按钮置灰")

	# 对手主动使用护身符：AI 有可用道具（护身符）会在摸牌后使用，用后库存归零但标记保留。
	g = await begin_discard({}, {Items.AMULET: 1}, [9, 9])
	override_hands(STD_PLAYER, 105, STD_AI, 21)
	check(table.pieces.get(105) != null, "手牌 105 已绘制")
	(table.pieces[105] as Button).pressed.emit()
	check(await wait_until(func(): return g.view(0).actor == 0 or g.phase == Round.Phase.END), "AI 使用护身符后回到己方响应")
	check(g.amulet == [false, true], "对手护身符已生效")
	same(g.items[1][4], 0, "对手护身符库存归零")
	same(table.notice_text, "对手使用 护身符：已生效，下次受伤 -2", "AI 护身符提示")
	same(opponent_label().text, "对手 护符生效中", "对手护身符库存 0 时道具栏仍显示生效中")
	check(not opponent_label().text.contains("无道具"), "生效护身符存在时不显示无道具")
	check(opponent_label().tooltip_text.contains("护身符") and opponent_label().tooltip_text.contains("生效中"), "对手道具栏 tooltip 标注护身符生效中")


# ——— 场景 4：磁铁（随机夺取、人类/AI 磁铁→磁铁、不可用条件）———
func scenario_magnet() -> void:
	print("[4] 磁铁：夺取 / 磁铁→磁铁（人类+AI）/ 不可用")
	# 4a 普通夺取：从对手（铜镜×2、收音机×1）中随机得 1 件。
	var g: Round = await begin_discard({Items.MAGNET: 1, Items.BANDAGE: 1}, {Items.BRONZE: 2, Items.RADIO: 1}, [9, 9])
	var before := g.view(0)
	same(opts(before), [Items.MAGNET, Items.BANDAGE], "磁铁与绷带可用")
	check(not item_button(Items.MAGNET).disabled, "磁铁按钮可点")
	item_button(Items.MAGNET).pressed.emit()
	var after := g.view(0)
	var stolen := -1
	for k in Items.KEYS.size():
		if int(after.items[k]) == int(before.items[k]) + 1 and int(after.other_items[k]) == int(before.other_items[k]) - 1:
			stolen = k
	check(stolen >= 0, "磁铁恰好从对手夺得 1 件（己方 +1、对手 -1）")
	check(int(before.other_items[stolen]) > 0, "被夺道具来自对手库存")
	# 用掉 1 件磁铁、夺回 1 件，己方总数不变（仍 2 件）。
	same(_sum(after.items), 2, "磁铁后己方仍 2 件（用 1 夺 1）")
	same(_sum(after.other_items), 2, "磁铁后对手共 2 件")
	same(table.notice_text, "使用 磁铁：从对手处获得 " + Items.display(Items.KEYS[stolen]), "磁铁效果提示")
	check(history_has(&"item", 0, Items.MAGNET), "history 记录磁铁")
	same(opponent_label().text, TableItems.opponent_text(table, after), "对手道具栏同步更新")
	check(after.item_used and after.item_options.is_empty(), "磁铁使用后窗口关闭")
	check(playable().size() == 14, "磁铁后仍可出牌")

	# 4b 人类磁铁→磁铁：己方该种库存净变化为 0，靠对手库存 -1 推断。
	g = await begin_discard({Items.MAGNET: 1, Items.BANDAGE: 1}, {Items.MAGNET: 1}, [9, 9])
	before = g.view(0)
	same(opponent_label().text, "对手 磁铁", "夺前对手持有 磁铁")
	item_button(Items.MAGNET).pressed.emit()
	after = g.view(0)
	same(after.items, before.items, "磁铁→磁铁：己方库存净变化为 0（磁铁仍 1 件）")
	same(after.other_items, [0, 0, 0, 0, 0, 0], "磁铁→磁铁：对手磁铁被夺走")
	same(opponent_label().text, "对手 无道具", "对手道具栏变为无道具")
	same(table.notice_text, "使用 磁铁：从对手处获得 磁铁", "磁铁→磁铁提示（人类）")
	same(item_button(Items.MAGNET).text, "磁铁×1", "磁铁数量仍为 ×1")
	check(item_button(Items.MAGNET).disabled, "磁铁使用后置灰")
	check(history_has(&"item", 0, Items.MAGNET), "history 记录人类磁铁")
	await shot("items_magnet")

	# 4c 磁铁不可用：对手无道具 / 己方已满 6 件 / 对手仅剩己方已满 2 件的种类。
	await begin_discard({Items.MAGNET: 1}, {}, [9, 9])
	check(table.game.view(0).item_options.is_empty(), "对手无道具时磁铁不可用")
	check(item_button(Items.MAGNET).disabled, "对手无道具时磁铁置灰")
	await begin_discard({Items.MAGNET: 1, Items.BANDAGE: 2, Items.BRONZE: 2, Items.GLASSES: 1}, {Items.RADIO: 1}, [9, 9])
	same(opts(table.game.view(0)), [Items.GLASSES, Items.BRONZE, Items.BANDAGE], "己方满 6 件时磁铁不可用")
	check(item_button(Items.MAGNET).disabled, "己方满 6 件时磁铁置灰")
	await begin_discard({Items.MAGNET: 1, Items.BRONZE: 2}, {Items.BRONZE: 1}, [9, 9])
	same(opts(table.game.view(0)), [Items.BRONZE], "对手仅剩己方已满 2 件的道具时磁铁不可用")
	check(item_button(Items.MAGNET).disabled, "无合法夺取目标时磁铁置灰")
	check(not item_button(Items.BRONZE).disabled, "可正常使用的铜镜仍可点")


# ——— 场景 5：老花镜 / 铜镜 / 收音机与底部情报条 ———
func scenario_intel() -> void:
	print("[5] 情报：老花镜明牌、铜镜牌墙顶（随摸牌更新）、收音机向听")
	# 5a 老花镜：对手 13 张暗牌改明牌，出牌后恢复。
	var g: Round = await begin_discard({Items.GLASSES: 1, Items.BRONZE: 1, Items.RADIO: 1}, {Items.BRONZE: 1}, [9, 9])
	override_hands(STD_PLAYER, 105, STD_AI, 21)
	var v := g.view(0)
	same(opts(v), [Items.GLASSES, Items.BRONZE, Items.RADIO], "三件情报道具均可用")
	for key in [Items.GLASSES, Items.BRONZE, Items.RADIO]:
		check(not item_button(key).disabled, "情报道具可点：" + str(key))
	for key in [Items.MAGNET, Items.AMULET, Items.BANDAGE]:
		check(item_button(key).disabled, "未持有/不可用道具置灰：" + str(key))
	item_button(Items.GLASSES).pressed.emit()
	v = g.view(0)
	check(v.glimpse.get("hand", []) == STD_AI, "老花镜揭示对手 13 张手牌")
	check(int(v.glimpse.get("seat", -1)) == 1, "glimpse 指向对手座位")
	check(v.item_used and v.item_options.is_empty(), "老花镜使用后窗口关闭")
	check(find_label("老花镜") != null, "显示“老花镜”标注")
	for i in STD_AI.size():
		var id: int = STD_AI[i]
		var node := table.pieces.get(id) as Button
		check(node != null, "明牌 %d 已绘制" % id)
		if node != null:
			check(node.disabled, "明牌 %d 不可点击" % id)
			check(is_equal_approx(node.position.y, 86.0), "明牌 %d 位于 y=86" % id)
			check(is_equal_approx(node.position.x, 342.0 + 36.0 * i), "明牌 %d 横向排布" % id)
	same(table.notice_text, "使用 老花镜：查看对手手牌（持续到本次出牌）", "老花镜效果提示")
	same(intel_text(), "老花镜：对手手牌已明牌（持续到本次出牌）", "老花镜情报条文案")
	check(notice_label() != null and intel_label() != null, "提示与情报同条显示")
	if notice_label() != null and intel_label() != null:
		check(notice_label().position.x < intel_label().position.x, "提示在左、情报在右")
		check(intel_label().position.x + intel_label().size.x <= 80.0 + 1150.0, "情报条不溢出右缘")
		check(notice_label().position.y >= 682.0 and intel_label().position.y >= 682.0, "情报条位于 y682 以下")
		check(notice_label().position.y + notice_label().size.y <= 718.0 and intel_label().position.y + intel_label().size.y <= 718.0, "情报条不越过 y718")
	check(playable().size() == 14, "老花镜后仍可出牌")
	await shot("items_glimpse")
	# 出牌后明牌立即清除，恢复暗牌。
	table.pieces[105].pressed.emit()
	check(g.view(0).glimpse.is_empty(), "出牌后 glimpse 清除")
	check(not table.pieces.has(STD_AI[0]), "出牌后对手手牌恢复暗牌（不再绘制明牌）")

	# 5b 铜镜：显示牌墙顶 2 张，随后对手摸走顶牌时更新为剩余 1 张。
	g = await begin_discard({Items.BRONZE: 1}, {}, [9, 9])
	override_hands(STD_PLAYER, 105, STD_AI, 21)
	var top := [g.wall.live[0], g.wall.live[1]]
	item_button(Items.BRONZE).pressed.emit()
	v = g.view(0)
	check(v.peek == top, "铜镜显示牌墙顶 2 张")
	check(g.view(1).peek.is_empty(), "铜镜情报仅己方可见（对手视图 peek 为空）")
	same(table.notice_text, "使用 铜镜：牌墙顶 → " + TableItems._face_list(top), "铜镜效果提示")
	same(intel_text(), "铜镜：牌墙顶 → " + TableItems._face_list(top), "铜镜情报条文案")
	check(notice_label() != null and intel_label() != null, "铜镜提示与情报同时显示")
	same(item_button(Items.BRONZE).text, "—", "铜镜用尽后显示 —")
	check(item_button(Items.BRONZE).disabled, "铜镜使用后置灰")
	check(playable().size() == 14, "铜镜后仍可出牌")
	# 打出 56（手牌第一张），对手过牌摸走牌墙顶，铜镜随之更新为剩余顶牌。
	var first_tile := playable()[0] as Button
	check(first_tile != null, "铜镜后可点手牌")
	if first_tile != null:
		first_tile.pressed.emit()
	check(await wait_until(func(): return g.view(0).actor == 0 or g.phase == Round.Phase.END), "对手过牌摸牌并舍牌")
	same(g.view(0).peek, [top[1]], "对手摸走牌墙顶后铜镜更新为剩余 1 张")
	same(intel_text(), "铜镜：牌墙顶 → " + TableItems._face_list([top[1]]), "铜镜情报随摸牌更新")
	same(table.notice_text, "使用 铜镜：牌墙顶 → " + TableItems._face_list(top), "铜镜提示保留原始查看结果")

	# 5c 收音机：双方各自保留情报——人类先用，AI 过牌摸牌后用自己的收音机，不覆盖人类情报、不泄漏 AI 数值。
	g = await begin_discard({Items.RADIO: 1}, {Items.RADIO: 1}, [9, 9])
	override_hands(STD_PLAYER, 105, STD_AI, 21)
	var shanten := int(Guide.shape(g.hands[1], g.melds[1]).x)
	item_button(Items.RADIO).pressed.emit()
	v = g.view(0)
	same(v.radio, {"shanten": shanten}, "收音机显示对手向听数")
	check(g.view(1).radio.is_empty(), "AI 尚未用收音机时对手视图 radio 为空")
	same(table.notice_text, "使用 收音机：对手当时 %d 向听" % shanten, "收音机效果提示")
	same(intel_text(), "收音机：对手当时 %d 向听" % shanten, "收音机情报条文案")
	check(playable().size() == 14, "收音机后仍可出牌")
	await shot("items_intel")
	table.pieces[105].pressed.emit()
	check(await wait_until(func(): return g.view(0).actor == 0 or g.phase == Round.Phase.END), "收音机后出牌，AI 过牌摸牌并用收音机后舍牌")
	# AI 用自己的收音机：人类 view(0).radio 仍为原值（AI 的向听），AI 的 view(1).radio 存它对人类的观测，互不覆盖。
	same(g.view(0).radio, {"shanten": shanten}, "AI 用收音机后人类收音机情报保留原值")
	var ai_shanten := int(Guide.shape(g.hands[0], g.melds[0]).x)
	same(g.view(1).radio, {"shanten": ai_shanten}, "AI 拥有自己的收音机情报（不覆盖人类）")
	same(table.notice_text, "对手使用 收音机：得知了你的向听数", "AI 收音机提示可读且不泄漏具体向听数")
	same(intel_text(), "收音机：对手当时 %d 向听" % shanten, "AI 用收音机后情报条仍显示人类向听")

	# 5d 双方都用铜镜：AI 后用不覆盖人类 peek；人类后用不覆盖 AI peek。
	g = await begin_discard({Items.BRONZE: 2}, {Items.BRONZE: 1}, [9, 9])
	override_hands(STD_PLAYER, 105, STD_AI, 21)
	var live0: Array = g.wall.live.duplicate()
	top = [live0[0], live0[1]]
	item_button(Items.BRONZE).pressed.emit()
	same(g.view(0).peek, top, "人类铜镜看到牌墙顶 2 张")
	check(g.view(1).peek.is_empty(), "AI 尚未用铜镜时对手视图 peek 为空")
	table.pieces[105].pressed.emit()
	check(await wait_until(func(): return g.view(0).actor == 0 or g.phase == Round.Phase.END), "AI 过牌摸牌并用铜镜后舍牌，回到己方")
	# AI 摸走 top[0]：人类 peek 更新为 [top[1]]；AI 用自己的铜镜看到 [top[1], live0[2]]，不覆盖人类。
	same(g.view(0).peek, [top[1]], "AI 用铜镜后人类 peek 仍保留（并随 AI 摸牌更新为剩余顶牌）")
	same(g.view(1).peek, [live0[1], live0[2]], "AI 拥有自己的铜镜情报（不覆盖人类）")
	same(table.notice_text, "对手使用 铜镜：查看了牌墙顶 2 张", "AI 铜镜提示可读且不泄漏牌值")
	same(intel_text(), "铜镜：牌墙顶 → " + TableItems._face_list([top[1]]), "AI 用铜镜后情报条仍显示人类铜镜结果")
	# 己方过牌摸牌（摸走 live0[1]），再在出牌窗口用第二面铜镜：看到新的牌墙顶，AI 的 peek 不被覆盖。
	check(g.view(0).can_pass, "AI 舍牌后己方处于响应阶段")
	var pass_btn := find_button("过 · 摸牌")
	if pass_btn == null:
		pass_btn = find_button("过 · 流局")
	check(pass_btn != null, "响应阶段“过 · 摸牌”按钮存在")
	if pass_btn != null:
		pass_btn.pressed.emit()
	check(await wait_until(func(): return g.view(0).actor == 0 and g.phase == Round.Phase.DISCARD), "己方过牌摸牌进入出牌窗口")
	check(not item_button(Items.BRONZE).disabled, "第二次铜镜可点")
	item_button(Items.BRONZE).pressed.emit()
	same(g.view(0).peek, [live0[2], live0[3]], "人类后用铜镜看到新的牌墙顶 2 张")
	same(g.view(1).peek, [live0[2]], "人类用铜镜不覆盖 AI 的 peek（AI 跟随摸牌更新为剩余顶牌）")
	same(table.notice_text, "使用 铜镜：牌墙顶 → " + TableItems._face_list([live0[2], live0[3]]), "人类第二次铜镜提示")
	same(intel_text(), "铜镜：牌墙顶 → " + TableItems._face_list([live0[2], live0[3]]), "人类第二次铜镜情报条")


# ——— 场景 6：不可用条件（立直后 / 杠补摸 / 鸣牌后 / 有和牌机会 / 对手回合 / 立直选牌）———
func scenario_unavailable() -> void:
	print("[6] 不可用：立直后 / 杠补摸 / 鸣牌后 / 有和牌机会 / 对手回合 / 立直选牌")
	var g: Round = await begin_discard(
		{Items.GLASSES: 1, Items.BRONZE: 1, Items.RADIO: 1, Items.MAGNET: 1, Items.AMULET: 1, Items.BANDAGE: 1},
		{Items.BRONZE: 1}, [9, 9])
	var v := g.view(0)
	same(opts(v), [Items.GLASSES, Items.BRONZE, Items.RADIO, Items.AMULET, Items.BANDAGE], "正常摸牌后出牌前 5 件可用（磁铁无目标）")
	check(item_button(Items.MAGNET).disabled, "无目标的磁铁置灰")
	for key in [Items.GLASSES, Items.BRONZE, Items.RADIO, Items.AMULET, Items.BANDAGE]:
		check(not item_button(key).disabled, "可用道具可点：" + str(key))
	var hand0: Array = g.hands[0].duplicate()
	var drawn0: int = g.drawn
	var dead4: int = g.wall.dead[4]
	var ai0: Array = g.hands[1].duplicate()

	# ① 立直后：只能摸切/和牌，不可主动用道具。
	g.riichi[0] = true
	table.refresh()
	check(g.view(0).item_options.is_empty(), "立直后 item_options 为空")
	for key in Items.KEYS:
		check(item_button(key).disabled, "立直后按钮置灰：" + str(key))
	check(g.view(0).item_window == false, "立直后 item_window=false")
	check(playable().size() == 1, "立直后只能摸切新摸的牌")
	g.riichi[0] = false
	table.refresh()
	check(not g.view(0).item_options.is_empty(), "取消立直后道具窗口恢复")

	# ② 杠后补摸（rinshan）：本次不能换牌、不能用道具。
	g.rinshan = true
	table.refresh()
	check(g.view(0).item_options.is_empty(), "杠补摸 item_options 为空")
	for key in Items.KEYS:
		check(item_button(key).disabled, "杠补摸按钮置灰：" + str(key))
	g.rinshan = false

	# ③ 吃碰后直接出牌（drawn < 0）：不能用道具。
	g.drawn = -1
	table.refresh()
	check(g.view(0).item_options.is_empty(), "鸣牌后（drawn=-1）item_options 为空")
	for key in Items.KEYS:
		check(item_button(key).disabled, "鸣牌后按钮置灰：" + str(key))
	check(playable().size() == 14, "鸣牌后 14 张手牌可出")
	g.drawn = drawn0
	table.refresh()
	check(not g.view(0).item_options.is_empty(), "还原 drawn 后道具窗口恢复")

	# ④ 有和牌机会：和牌优先于道具，全部置灰。
	override_hands(TSUMO_PLAYER, 97, STD_AI, 21)
	v = g.view(0)
	check(v.offer.has("action"), "自摸和牌机会出现")
	check(opts(v).is_empty(), "有和牌机会时 item_options 为空")
	for key in Items.KEYS:
		check(item_button(key).disabled, "和牌机会时按钮置灰：" + str(key))
	check(find_button("自摸  ·  3 番") != null, "显示自摸按钮“自摸  ·  3 番”")
	check(playable().size() == 14, "有和牌机会时仍可改打手牌（14 张可点）")
	# 还原手牌/宝牌指示。
	g.hands[0] = hand0.duplicate()
	g.drawn = drawn0
	g.wall.dead[4] = dead4
	table.refresh()
	check(not g.view(0).item_options.is_empty(), "还原后道具窗口恢复")

	# ⑤ 对手回合：不可用、无可点手牌。
	g.actor = 1
	g.phase = Round.Phase.RESPONSE
	g.last_discard = 0
	table.refresh()
	check(g.view(0).item_options.is_empty(), "对手回合 item_options 为空")
	for key in Items.KEYS:
		check(item_button(key).disabled, "对手回合按钮置灰：" + str(key))
	check(playable().is_empty(), "对手回合无手牌可点")
	g.actor = 0
	g.phase = Round.Phase.DISCARD
	g.last_discard = -1
	table.refresh()

	# ⑥ 立直宣言待机期间：规则上仍可和牌/解禁，但 table 侧按钮统一置灰，避免选中牌与道具冲突。
	var hold: Array = g.hands[0].duplicate()
	var hold_drawn: int = g.drawn
	g.hands[0] = [8, 12, 16, 20, 24, 28, 48, 52, 56, 72, 76, 80, 96, 68]
	g.drawn = 68
	g.actor = 0
	g.phase = Round.Phase.DISCARD
	table.refresh()
	table.arm_riichi()
	check(table.riichi_armed, "进入立直宣言待机")
	check(g.view(0).item_options.size() == 5, "宣言待机期间规则 options 仍保留 5 件")
	for key in Items.KEYS:
		check(item_button(key).disabled, "宣言待机期间按钮置灰：" + str(key))
	table.cancel_riichi()
	check(not table.riichi_armed, "取消宣言")
	same(opts(g.view(0)), [Items.GLASSES, Items.BRONZE, Items.RADIO, Items.AMULET, Items.BANDAGE], "取消宣言后恢复可用")
	for key in [Items.GLASSES, Items.BRONZE, Items.RADIO, Items.AMULET, Items.BANDAGE]:
		check(not item_button(key).disabled, "取消宣言后可点：" + str(key))
	g.hands[0] = hold
	g.drawn = hold_drawn
	table.refresh()
	check(item_button(Items.MAGNET).disabled, "磁铁仍无目标")
	# 还原并把对手手牌还原，避免影响后续场景（后续场景会重新 start）。
	g.hands[1] = ai0.duplicate()
	table.refresh()


# ——— 场景 7：跨局携带、护身符生效标记、结算“受到 4 点伤害”、下一局 ———
func scenario_carry() -> void:
	print("[7] 跨局：道具/生效护身符携带、和牌结算、下一局")
	var g: Round = await begin_discard({Items.AMULET: 1, Items.BANDAGE: 1}, {Items.BRONZE: 1, Items.RADIO: 1}, [8, 10], [true, false], 2)
	override_hands(TSUMO_PLAYER, 97, STD_AI, 21)
	var v := g.view(0)
	check(v.offer.has("action"), "自摸和牌机会出现")
	check(opts(v).is_empty(), "和牌机会优先于道具")
	check(item_button(Items.AMULET).disabled, "生效护身符在结算前也置灰")
	same(item_button(Items.AMULET).text, "护符生效中", "生效护身符按钮文案")
	check(find_button("自摸  ·  3 番") != null, "自摸按钮存在")
	find_button("自摸  ·  3 番").pressed.emit()
	check(await wait_until(func(): return g.phase == Round.Phase.END), "自摸结束本局")
	v = g.view(0)
	var s: Dictionary = v.settlement
	var r: Dictionary = v.result
	check(not r.is_empty() and r.winner == 0 and r.action == &"tsumo", "我方自摸")
	same(r.damage, 4, "result.damage=4（原始伤害）")
	same(s.raw_damage, 4, "settlement.raw_damage=4")
	same(s.damage, 4, "settlement.damage=4（无护身符抵消）")
	check(s.guard_used == false, "guard_used=false")
	same(s.after, [10, 6], "结算后生命 [10,6]")
	same(s.paid, 2, "回收立直注 2")
	same(s.recovered, 2, "实收 2")
	same(s.pool, 0, "立直注池清零")
	same(s.next_dealer, 0, "庄家连庄")
	same(s.outcome, &"continue", "对局继续")
	same(g.life, [10, 6], "game.life=[10,6]")
	same(g.pool, 0, "game.pool=0")
	check(g.amulet == [true, false], "未受伤时生效护身符保留")
	check(find_label("我方和牌") != null, "结算标题“我方和牌”")
	check(find_label("我方连庄") != null, "结算庄家提示“我方连庄”")
	check(find_label("我方   8 → 10") != null, "我方 8 → 10")
	check(find_label("对手   10 → 6") != null, "对手 10 → 6")
	check(find_label("受到 4 点伤害") != null, "对手受到 4 点伤害（仅原始伤害，不重复扣）")
	check(find_label("回收立直注 2") != null, "和牌者回收立直注 2")
	check(find_label("已清空") != null, "立直注已清空")
	same(item_button(Items.AMULET).text, "护符生效中", "跨局前护身符仍显示生效中")
	same(opponent_label().text, "对手 铜镜 收音", "对手道具栏显示 铜镜 收音")
	check(find_button("下一局") != null, "出现下一局按钮")
	check(playable().is_empty(), "结算时无可点手牌")
	await shot("win")

	# 下一局：双方各 +2 件（上限规则内），已有道具/生效护身符带入；首局结束引导关闭。
	find_button("下一局").pressed.emit()
	await process_frame
	var g2: Round = table.game
	check(table.duel.number == 2, "进入第 2 局")
	check(g2.view(0).phase == Round.Phase.SELECT, "第 2 局回到封存阶段")
	same(_sum(g2.items[0]), 4, "第 2 局我方 2+2=4 件")
	same(_sum(g2.items[1]), 4, "第 2 局对手 2+2=4 件")
	check(int(g2.items[0][4]) >= 1, "生效护身符带入第 2 局")
	check(int(g2.items[0][5]) >= 1, "剩余绷带带入第 2 局")
	check(int(g2.items[1][1]) >= 1, "对手铜镜带入第 2 局")
	check(int(g2.items[1][2]) >= 1, "对手收音机带入第 2 局")
	same(g2.amulet, [true, false], "第 2 局护身符仍生效")
	check(g2.items_enabled, "第 2 局仍为道具局")
	same(item_button(Items.AMULET).text, "护符生效中", "第 2 局护身符按钮显示生效中")
	check(item_button(Items.AMULET).disabled, "第 2 局封存阶段道具置灰")
	check(item_button(Items.BANDAGE).text.begins_with("绷带×"), "第 2 局绷带显示持有数")
	check(opponent_label().text.contains("铜镜") and opponent_label().text.contains("收音"), "第 2 局对手道具栏含 铜镜、收音")
	check(table.layer.get_node_or_null("Tutorial") == null, "首局结束后引导条不再出现")
	check(playable().size() == 17, "第 2 局封存阶段 17 张可点")
	await shot("items_round2")


# ——— 场景 8：AI 连续道具动作（绷带、磁铁→磁铁）与提示 ———
func scenario_ai() -> void:
	print("[8] AI 道具：绷带 / 磁铁→磁铁 与可读提示")
	# 8a AI 绷带：对手 5 血、持绷带+已生效护身符；我方打出一张后 AI 过牌摸牌→绷带→舍牌。
	var g: Round = await begin_discard({}, {Items.BANDAGE: 1, Items.AMULET: 1}, [9, 5], [false, true])
	override_hands(STD_PLAYER, 105, STD_AI, 21)
	check(table.pieces.get(105) != null, "手牌 105 已绘制")
	(table.pieces[105] as Button).pressed.emit()
	check(await wait_until(func(): return g.view(0).actor == 0 or g.phase == Round.Phase.END), "AI 连续动作后回到己方响应")
	same(g.life, [9, 6], "AI 绷带：对手生命 5 → 6")
	same(g.items[1][5], 0, "AI 绷带消耗")
	same(g.items[1][4], 1, "AI 绷带后护身符保留")
	check(g.amulet == [false, true], "AI 生效护身符保留")
	check(g.view(0).actor == 0 and g.view(0).phase == Round.Phase.RESPONSE, "AI 舍牌后轮到己方响应")
	check(history_has(&"item", 1, Items.BANDAGE), "history 记录 AI 绷带")
	same(table.notice_text, "对手使用 绷带：生命 5 → 6", "AI 绷带提示")
	check(notice_label() != null and notice_label().text == "对手使用 绷带：生命 5 → 6", "AI 绷带提示显示在底部条")
	check(intel_label() == null, "AI 绷带无情报泄漏")
	same(opponent_label().text, "对手 护符生效中", "AI 道具栏更新为 生效中护符")
	check(opponent_label().tooltip_text.contains("护身符") and opponent_label().tooltip_text.contains("生效中"), "AI 道具栏 tooltip 标注护身符生效中")
	for key in Items.KEYS:
		check(item_button(key).disabled, "AI 行动后己方道具置灰：" + str(key))
	check(playable().is_empty(), "对手行动后己方无手牌可点")
	await shot("items_ai_notice")

	# 8b AI 磁铁→磁铁：AI 持磁铁+绷带（满血不能绷带），夺走我方磁铁。
	g = await begin_discard({Items.MAGNET: 1}, {Items.MAGNET: 1, Items.BANDAGE: 1}, [12, 12])
	override_hands(STD_PLAYER, 105, STD_AI, 21)
	same(opponent_label().text, "对手 磁铁 绷带", "AI 使用前持有 磁铁 绷带")
	check(not item_button(Items.MAGNET).disabled, "AI 使用前我方磁铁可点")
	(table.pieces[105] as Button).pressed.emit()
	check(await wait_until(func(): return g.view(0).actor == 0 or g.phase == Round.Phase.END), "AI 磁铁动作后回到己方响应")
	check(g.view(0).actor == 0 and g.view(0).phase == Round.Phase.RESPONSE, "AI 舍牌后轮到己方响应")
	same(table.notice_text, "对手使用 磁铁：夺走了 磁铁", "AI 磁铁→磁铁提示")
	check(find_label("对手使用 磁铁：夺走了 磁铁") != null, "AI 磁铁提示显示在底部条")
	check(intel_label() == null, "AI 磁铁不显示私有情报")
	same(g.items[1][3], 1, "AI 磁铁数量净变化为 1（用 1 夺 1）")
	same(g.items[1][5], 1, "AI 满血未用绷带")
	same(g.items[0][3], 0, "我方磁铁被夺走")
	same(item_button(Items.MAGNET).text, "—", "我方磁铁格变为 —")
	same(opponent_label().text, "对手 磁铁 绷带", "AI 道具栏保持 磁铁 绷带")
	check(history_has(&"item", 1, Items.MAGNET), "history 记录 AI 磁铁")
	same(g.life, [12, 12], "AI 磁铁未改变生命")
	check(playable().is_empty(), "AI 舍牌后己方无手牌可点（响应阶段）")
