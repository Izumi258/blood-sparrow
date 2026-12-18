extends SceneTree

# 牌河 UI 测试（river_contract 第 2 节）：
#   - 普通河牌 36×56、横向步进 40、单行容量 460、换行步进 68、两行；
#   - 立直宣言牌/被鸣后下一张舍牌横置为同牌旋转 90°（视觉 56×36，垂直居中）；
#   - 橙框包住最新舍牌（含横置牌）且不压邻牌；
#   - 真实立直未鸣、真实被碰、再下一张不横置（联调 rules/round.gd 的 view.sideways）；
#   - 对 view 中缺少 sideways 字段 / 字段为空时的容错；
#   - 手牌/封存/老花镜明牌/副露尺寸不动（36×56 只用于牌河）；
#   - 两张牌河同时存在（20 张含横置排两行）不重叠、不越界。
# 全程使用内存 Playtest（Playtest.new("")），且入树前设置，不写真实 user://playtest.jsonl。
# 非 headless 时保存 user://river_*.png 并复制到 res://.work/shots/river_*.png 供回读。
#
# 运行：.tools\Godot_v4.5.1-stable_win64_console.exe --headless --path . --script tests\river_ui.gd
#       （去掉 --headless 才会保存截图；截图文件名 river_riichi.png / river_called.png / river_long.png）

const Table = preload("res://table.gd")
const Round = preload("res://rules/round.gd")
const Playtest = preload("res://rules/playtest.gd")
const Tiles = preload("res://rules/tiles.gd")

const ORANGE := Color("ef8a46")
const LOG_PATH := "user://playtest.jsonl"

# 契约第 2 节的几何常量（测试里用字面量独立断言，避免只信实现常量）。
const OWN := 304
const OPP := 770
const TOP := 242
const ROW := 68
const W := 36
const H := 56
const STEP := 40
const SIDE_STEP := 60
const SIDE_W := 56
const LINE := 460
const HAND_Y := 465

# 夹具（全部 id 全局互不重复，便于注入状态）：
# 己方：123456p 234s 789s + 东(80) + 白(96)，摸到七索(68)；打东后听白。
const RIICHI_PLAYER := [8, 12, 16, 20, 24, 28, 48, 52, 56, 72, 76, 80, 96, 68]
# 对手（未鸣夹具）：一索×2、南南、西西、北北、发发、中中中；对东无鸣/无和，摸打五索。
const RIICHI_AI := [44, 45, 84, 85, 88, 89, 92, 93, 100, 101, 104, 105, 106]
# 对手（被鸣夹具）：两张东(81,82)，可碰宣言牌东(80)。
const CALLED_AI := [81, 82, 84, 85, 88, 89, 92, 93, 100, 101, 104, 105, 106]
# 封存 4 张一万（0..3），不参与其他任何夹具。
const SEALED := [0, 1, 2, 3]
# 牌墙剩余 8 张：60=赤五索, 61..63=五索, 64..67=六索。
const LIVE := [60, 61, 62, 63, 64, 65, 66, 67]

var table: Table
var win: Window
var checks := 0
var failures := 0
var match_ids: Array = []
var log_before := ""


func _init() -> void:
	run.call_deferred()


func run() -> void:
	win = get_root()
	log_before = real_log_state()
	table = Table.new()
	table.playtest = Playtest.new("")
	# 逐帧核对按钮与可点牌：关掉自动过牌与自动摸切，由用例自己推进响应阶段。
	table.auto_actions = false
	win.add_child(table)
	await process_frame
	note_match_id()
	Engine.time_scale = 4.0

	await scenario_constants()
	await scenario_sizes()
	await scenario_plain()
	await scenario_sideways()
	await scenario_tolerance()
	await scenario_riichi()
	await scenario_called()
	await scenario_long()
	await scenario_log()

	Engine.time_scale = 1.0
	print("River UI checks: %d, failures: %d" % [checks, failures])
	quit(1 if failures > 0 else 0)


# ——— 场景 ———


func scenario_constants() -> void:
	print("[1] 牌河几何常量与比例")
	check(Table.RIVER_W == 36 and Table.RIVER_H == 56, "普通河牌常量 36×56")
	check(Table.RIVER_SIDE_W == 56 and Table.RIVER_W == 36, "横置视觉宽 = 普通河牌高 = 56")
	check(Table.RIVER_STEP == 40 and Table.RIVER_SIDE_STEP == 60, "步进常量 40 / 60")
	check(Table.RIVER_LINE == 460 and Table.RIVER_ROW == 68, "单行容量 460、换行步进 68")
	check(Table.RIVER_TOP == 242 and Table.RIVER_TITLE_Y == 202, "首行 y=242、标题 y=202")
	check(Table.RIVER_OWN_X == 304 and Table.RIVER_OPP_X == 770, "新起点 304 / 770")
	# 比例：牌河 36×56 与手牌 60×94、封存 40×62、明牌 32×62 同一量级（差异 <0.01）。
	var river_ratio := 36.0 / 56.0
	check(absf(river_ratio - 60.0 / 94.0) < 0.01, "河牌宽高比≈手牌宽高比（0.643 vs 0.638）")
	check(absf(river_ratio - 40.0 / 62.0) < 0.01, "河牌宽高比≈封存宽高比（0.643 vs 0.645）")
	check(absf(float(SIDE_W) / float(W) - 1.5556) < 0.01, "横置后宽高比 56/36≈1.556")


func scenario_sizes() -> void:
	print("[2] 手牌 60×94 / 封存 40×62 / 老花镜明牌 32×62 / 副露 26×29 不变")
	var g := await enter_discard(RIICHI_AI)
	# 手牌（13 张 + 摸牌 68 共 14 张，均 60×94）
	var hand_ok := 0
	for id in g.hands[0]:
		var n: Button = table.pieces.get(id)
		if n != null and n.size == Vector2(60, 94):
			hand_ok += 1
	check(hand_ok == g.hands[0].size() and g.hands[0].size() == 14, "手牌 14 张均 60×94（实际 %d）" % hand_ok)
	# 封存（4 张一万）
	var sealed_ok := 0
	for id in g.sealed[0]:
		var n: Button = table.pieces.get(id)
		if n != null and n.size == Vector2(40, 62):
			sealed_ok += 1
	check(sealed_ok == 4, "封存 4 张均 40×62（实际 %d）" % sealed_ok)
	# 老花镜明牌：注入 glimpse 后对手 13 张明牌为 32×62
	g.glimpse = {"seat": 1, "hand": g.hands[1].duplicate()}
	table.refresh()
	await process_frame
	var reveal_ok := 0
	for id in g.hands[1]:
		var n: Button = table.pieces.get(id)
		if n != null and n.size == Vector2(32, 62):
			reveal_ok += 1
	check(reveal_ok == g.hands[1].size() and g.hands[1].size() == 13, "老花镜明牌 13 张均 32×62（实际 %d）" % reveal_ok)
	# 副露（注入对手碰 4/5/6，避开手牌 id）：26×29
	g.glimpse = {}
	g.melds[1] = [{"action": &"pon", "tiles": [4, 5, 6], "claimed": 4}]
	table.refresh()
	await process_frame
	var meld_ok := 0
	for id in [4, 5, 6]:
		var n: Button = table.pieces.get(id)
		if n != null and n.size == Vector2(26, 29):
			meld_ok += 1
	check(meld_ok == 3, "副露 3 张均 26×29（实际 %d）" % meld_ok)
	# 复位注入，避免影响后续场景（下一场景会重新 start）。
	g.melds[1] = []
	table.refresh()
	await process_frame


func scenario_plain() -> void:
	print("[3] 普通牌：11 张单行、12 张换行、橙框包住最新舍牌且不压邻牌")
	# 11 张普通牌：一行，x=304+i*40，y=242。
	var cards11: Array = [8, 12, 16, 20, 24, 28, 48, 52, 56, 68, 72]
	await render(OWN, "我的牌河", cards11, 72, [])
	var exp := verify_layout(cards11, OWN, [], "11 张普通")
	verify_frames(exp, 72, "11 张普通 橙框")
	check(exp.size() == 11 and exp[0].rect == Rect2(304, 242, 36, 56) and exp[10].rect == Rect2(704, 242, 36, 56),
		"11 张普通单行：首张 (304,242)、末张 (704,242)")
	check(exp[0].row == 0 and exp[10].row == 0, "11 张全部在第 1 行")
	check(find_label_prefix("我的牌河").position == Vector2(304, 202) and find_label_prefix("我的牌河").text == "我的牌河   /   11",
		"牌河标题 y=202、x=304、计数 11")
	check(table.pieces[8].size == Vector2(36, 56) and is_zero_approx(table.pieces[8].rotation_degrees),
		"普通河牌节点 36×56、不旋转")
	check(table.pieces[8].position == Vector2(304, 242) and table.pieces[72].position == Vector2(704, 242),
		"普通牌节点位置 = 视觉位置（(304,242) 起，步进 40）")

	# 12 张普通牌：第 12 张（76）换行到 (304, 310)。
	var cards12: Array = [8, 12, 16, 20, 24, 28, 48, 52, 56, 68, 72, 76]
	await render(OWN, "我的牌河", cards12, 76, [])
	exp = verify_layout(cards12, OWN, [], "12 张普通")
	verify_frames(exp, 76, "12 张普通 橙框")
	check(exp.size() == 12 and exp[10].rect == Rect2(704, 242, 36, 56) and exp[11].rect == Rect2(304, 310, 36, 56),
		"12 张换行：第 12 张 (304,310)")
	check(exp[11].row == 1 and exp[10].row == 0, "第 12 张在第 2 行")
	check(table.pieces[76].position == Vector2(304, 310), "第 12 张节点位置 (304,310)")
	check(find_label_prefix("我的牌河").text == "我的牌河   /   12", "牌河标题计数 12")


func scenario_sideways() -> void:
	print("[4] 横置牌：旋转 90°、视觉 56×36、垂直居中、步进 60、不压前后牌、橙框")
	# A. 10 普通 + 1 横置（48 在第 7 位）：单行可容（10*40+60=460）。
	var cards_a: Array = [8, 12, 16, 20, 24, 28, 48, 52, 56, 68, 72]
	await render(OWN, "我的牌河", cards_a, 72, [48])
	var exp := verify_layout(cards_a, OWN, [48], "中段横置")
	verify_frames(exp, 72, "中段横置 橙框")
	check(exp.size() == 11 and exp[6].rotated and exp[6].rect == Rect2(544, 252, 56, 36),
		"第 7 张横置视觉包围盒 (544,252,56,36)")
	check(exp[7].rect == Rect2(604, 242, 36, 56) and exp[10].rect == Rect2(724, 242, 36, 56),
		"横置后下一张从 604 起（步进 60），末张 (724,242) 不越界")
	var n: Button = table.pieces[48]
	check(is_equal_approx(n.rotation_degrees, 90.0), "横置节点 rotation_degrees=90")
	check(n.size == Vector2(36, 56), "横置节点尺寸仍 36×56（旋转的是同一张牌）")
	check(n.pivot_offset == Vector2(18, 28), "横置绕中心旋转（pivot_offset=(18,28)）")
	check(n.position == Vector2(554, 242), "横置节点位置 (554,242)=cx+10,ty")
	check(visual_rect(n) == exp[6].rect, "横置视觉包围盒与期望一致")
	check(is_equal_approx(visual_rect(n).get_center().y, 270.0) and is_equal_approx(exp[0].rect.get_center().y, 270.0),
		"横置与普通牌垂直居中（中心 y 均为 270）")
	check(not overlap(Rect2(n.position, n.size), table.pieces[52].get_rect()) and not overlap(Rect2(n.position, n.size), table.pieces[28].get_rect()),
		"横置节点未旋转 rect 也不压前后普通牌")
	check(not overlap(visual_rect(n), visual_rect(table.pieces[52])), "横置视觉包围盒不压下一张（间隔 4）")
	check(not overlap(visual_rect(n), visual_rect(table.pieces[28])), "横置视觉包围盒不压上一张（间隔 4）")

	# B. 横置在首位：视觉从 (304, 252) 起，下一张普通从 364 起。
	var cards_b: Array = [48, 8, 12, 16, 20, 24, 28, 52, 56, 68, 72]
	await render(OWN, "我的牌河", cards_b, -1, [48])
	exp = verify_layout(cards_b, OWN, [48], "首张横置")
	verify_frames(exp, -1, "首张横置 无橙框")
	check(exp.size() == 11 and exp[0].rect == Rect2(304, 252, 56, 36) and exp[1].rect == Rect2(364, 242, 36, 56),
		"首张横置 (304,252,56,36)、下一张普通 (364,242)")
	check(exp[10].rect == Rect2(724, 242, 36, 56), "首张横置时 11 张仍单行（末张 724..760）")

	# C. 11 普通 + 第 12 张横置：横置换行到第 2 行 (304, 320, 56, 36)。
	var cards_c: Array = [8, 12, 16, 20, 24, 28, 48, 52, 56, 68, 72, 76]
	await render(OWN, "我的牌河", cards_c, -1, [76])
	exp = verify_layout(cards_c, OWN, [76], "末张横置换行")
	verify_frames(exp, -1, "末张横置换行 无橙框")
	check(exp.size() == 12 and exp[11].rotated and exp[11].rect == Rect2(304, 320, 56, 36),
		"第 12 张横置换行到 (304,320,56,36)")
	check(exp[11].row == 1 and exp[10].rect == Rect2(704, 242, 36, 56), "前 11 张在第 1 行、横置在第 2 行")
	check(is_equal_approx(visual_rect(table.pieces[76]).get_center().y, 338.0), "第 2 行横置垂直居中（中心 y=338）")

	# D. 最新舍牌是横置牌：橙框 (cx-2, ty+7, 60, 42) 包住横置牌且不压邻牌。
	# 5 张普通到 464，48 在 cx=504 横置，52 作为“下一张”保留不压邻牌断言。
	var cards_d: Array = [8, 12, 16, 20, 24, 48, 52]
	await render(OWN, "我的牌河", cards_d, 48, [48])
	exp = verify_layout(cards_d, OWN, [48], "横置为最新舍牌")
	verify_frames(exp, 48, "横置为最新舍牌 橙框")
	check(exp.size() == 7 and exp[5].rotated and exp[5].rect == Rect2(504, 252, 56, 36), "末位横置视觉 (504,252,56,36)")
	check(exp[6].rect == Rect2(564, 242, 36, 56) and not exp[6].rotated, "横置之后的下一张普通牌在 (564,242)")
	var got := frames()
	check(got.size() == 1 and got[0] == Rect2(502, 249, 60, 42), "横置橙框 = (502,249,60,42)（实际 %s）" % str(got))
	if got.size() == 1:
		check(encloses(got[0], Rect2(504, 252, 56, 36)), "横置橙框包住横置牌视觉包围盒")
		check(is_equal_approx(got[0].position.x, 502.0) and is_equal_approx(got[0].end.y, 291.0), "横置橙框上/左外扩 2/3px、底到 ty+46+3")
		check(not overlap(got[0], Rect2(464, 242, 36, 56)), "横置橙框不压上一张普通牌 24（间隔 2）")
		check(not overlap(got[0], Rect2(564, 242, 36, 56)), "横置橙框不压下一张普通牌 52（间隔 4）")


func scenario_tolerance() -> void:
	print("[5] view.sideways 容错 + 注入状态刷新（缺省/空/无横置 → 全部普通）")
	check(table.river_sideways({}, 0) == [] and table.river_sideways({}, 1) == [], "无 sideways 字段 → []")
	check(table.river_sideways({"sideways": []}, 0) == [] and table.river_sideways({"sideways": []}, 1) == [], "sideways 为空数组 → []")
	check(table.river_sideways({"sideways": "x"}, 0) == [], "sideways 非数组类型 → []")
	check(table.river_sideways({"sideways": [[]]}, 1) == [], "sideways 少一个座位 → []")
	check(table.river_sideways({"sideways": [[7], [8]]}, 0) == [7] and table.river_sideways({"sideways": [[7], [8]]}, 1) == [8],
		"sideways 按座位取")
	check(table.river_sideways({"sideways": [[7], [8]]}, 2) == [], "座位越界 → []")

	var g := await enter_discard(RIICHI_AI)
	check(g.view(0).has("sideways") and g.view(0).sideways == [[], []], "view 带 sideways 且开局为空")
	# 无横置字段内容：rivers=[4,5]、sideways=[] → 全部普通。
	g.rivers[0] = [4, 5]
	g.sideways = [[], []]
	table.refresh()
	await process_frame
	var exp := verify_layout([4, 5], OWN, [], "无横置刷新")
	verify_frames(exp, -1, "无横置刷新 橙框")
	check(exp.size() == 2 and exp[0].rect == Rect2(304, 242, 36, 56) and exp[1].rect == Rect2(344, 242, 36, 56), "无横置：[4,5] 普通落位 (304,242)/(344,242)")
	check(is_zero_approx(table.pieces[4].rotation_degrees) and is_zero_approx(table.pieces[5].rotation_degrees), "无横置：节点不旋转")

	# 同一牌河把 5 标为横置 → 刷新后 4 普通 (304,242)、5 横置 (344,252,56,36)。
	g.sideways = [[5], []]
	table.refresh()
	await process_frame
	exp = verify_layout([4, 5], OWN, [5], "注入横置刷新")
	verify_frames(exp, -1, "注入横置刷新 橙框")
	check(exp.size() == 2 and exp[0].rect == Rect2(304, 242, 36, 56) and exp[1].rotated and exp[1].rect == Rect2(344, 252, 56, 36),
		"注入横置：5 视觉 (344,252,56,36)，4 仍普通 (304,242)")
	check(is_equal_approx(table.pieces[5].rotation_degrees, 90.0) and is_zero_approx(table.pieces[4].rotation_degrees),
		"注入横置：5 旋转 90°、4 不旋转")
	check(g.view(0).sideways == [[5], []] and g.view(1).sideways == [[5], []], "注入横置后 view 两座位一致")
	check(table.pieces[5].position == Vector2(354, 242), "注入横置：节点位置 (354,242)")


func scenario_riichi() -> void:
	print("[6] 真实立直未鸣：宣言牌东横置，下一张五索普通，橙框不压横置牌")
	var g := await enter_discard(RIICHI_AI)
	var dong := find_button("东")
	check(dong != null and not dong.disabled, "立直候选“东”可点")
	if dong == null:
		return
	table.riichi_ui.stick.pressed.emit()
	check(table.riichi_armed, "点棒进入宣言待机")
	# 点棒会重建手牌按钮，重新取一次“东”再点。
	dong = find_button("东")
	check(dong != null, "点棒后仍可点东")
	if dong == null:
		return
	dong.pressed.emit()
	# 真实流程：立直舍东 → AI 过 → AI 摸打五索 → 己方响应（可过）。
	var ok := await wait_until(func(): return g.riichi[0] and g.actor == 0 and g.phase == Round.Phase.RESPONSE and g.rivers[0] == [80])
	check(ok, "立直宣言后进入己方响应（AI 过、摸打五索）")
	check(g.riichi[0] and g.double_riichi[0] and g.life[0] == 11 and g.pool == 1 and g.declaring == -1,
		"立直成立：首舍双立直、扣注 1（life 11、pool 1）")
	check(g.rivers[0] == [80] and g.sideways[0] == [80] and g.sideways[1] == [], "未鸣：宣言牌东在 rivers 与 sideways")
	check(g.drawn == -1 and g.view(0).can_pass and not g.view(0).can_discard, "响应阶段：不可舍牌、可过")
	check(g.view(0).sideways == [[80], []] and g.view(1).sideways == [[80], []], "view.sideways 两座位一致 [[80],[]]")
	check(not g.view(0).has("riichi_called") and not g.view(0).has("riichi_tile"), "view 不含内部 riichi_called/riichi_tile")
	check(find_label_prefix("我的牌河").text == "我的牌河   /   1" and find_label_prefix("我的牌河").position == Vector2(304, 202),
		"我的牌河标题 (304,202)、计数 1")
	check(find_label_prefix("对手牌河").position == Vector2(770, 202), "对手牌河标题随新起点 (770,202)")
	verify_rivers(g, "立直宣言后")
	var n80: Button = table.pieces.get(80)
	check(n80 != null and is_equal_approx(n80.rotation_degrees, 90.0) and n80.size == Vector2(36, 56), "宣言牌东：36×56 节点旋转 90°")
	if n80 != null:
		check(n80.pivot_offset == Vector2(18, 28) and n80.position == Vector2(314, 242), "宣言牌东：pivot (18,28)、节点位置 (314,242)")
		check(visual_rect(n80) == Rect2(304, 252, 56, 36), "宣言牌东视觉包围盒 (304,252,56,36)")
	check(playable().is_empty(), "响应阶段手牌不可点")
	check(g.rivers[1].size() == 1 and g.last_discard == g.rivers[1][0] and g.sideways[1] == [], "AI 摸打五索（正常舍牌，不横置）")

	# 己方过 → 摸牌 61（五索，非赤）→ 只能摸切 → 下一张普通落位 (364,242)。
	var pass_btn := find_button("过 · 摸牌")
	check(pass_btn != null, "响应阶段“过 · 摸牌”存在")
	if pass_btn == null:
		return
	pass_btn.pressed.emit()
	ok = await wait_until(func(): return g.actor == 0 and g.phase == Round.Phase.DISCARD and g.drawn == 61)
	check(ok, "己方过牌后摸到 61（五索），进入出牌窗口")
	check(g.sideways[0] == [80] and g.rivers[0] == [80], "摸牌后牌河仍只有宣言牌东（横置）")
	check(playable().size() == 1 and playable()[0] == table.pieces.get(61), "立直后只能摸切：可点牌仅摸牌 61")
	check(table.pieces[61].position.y == HAND_Y and table.pieces[61].size == Vector2(60, 94), "摸牌仍在手牌区 y=465、60×94")
	var d: int = g.drawn
	await create_timer(0.7).timeout
	table.pieces[d].pressed.emit()
	ok = await wait_until(func(): return g.rivers[0] == [80, 61] and g.actor == 0 and g.phase == Round.Phase.RESPONSE and g.rivers[1].size() == 2)
	check(ok, "摸切 61 后进入响应（AI 过、摸打，AI 牌河 2 张）")
	check(g.rivers[0] == [80, 61] and g.sideways[0] == [80] and g.sideways[1] == [], "下一张舍牌普通：rivers=[东,五索]，sideways 仍只有东")
	check(g.riichi_called[0] == false and g.riichi_tile[0] == 80, "未被鸣不触发横置标记（riichi_called=false）")
	check(g.view(0).sideways == [[80], []] and g.view(1).sideways == [[80], []], "view.sideways 仍 [[80],[]]")
	check(find_label_prefix("我的牌河").text == "我的牌河   /   2", "我的牌河标题计数 2")
	check(playable().is_empty(), "己方第二张舍牌后处于响应阶段，手牌不可点")
	verify_rivers(g, "立直下一张普通")
	# 节点复查（refresh 后需重新取节点）。
	var n80b: Button = table.pieces.get(80)
	var n61: Button = table.pieces.get(61)
	check(n80b != null and is_equal_approx(n80b.rotation_degrees, 90.0) and visual_rect(n80b) == Rect2(304, 252, 56, 36),
		"宣言牌东仍横置：视觉 (304,252,56,36)")
	check(n61 != null and is_zero_approx(n61.rotation_degrees) and n61.size == Vector2(36, 56), "下一张 61：36×56、不旋转")
	if n61 != null:
		check(n61.position == Vector2(364, 242) and visual_rect(n61) == Rect2(364, 242, 36, 56), "下一张 61 视觉包围盒 (364,242,36,56)")
	if n80b != null and n61 != null:
		check(not overlap(visual_rect(n80b), visual_rect(n61)), "横置东与下一张 61 不重叠（间隔 4）")
		check(not overlap(Rect2(n80b.position, n80b.size), n61.get_rect()), "横置节点未旋转 rect 也不压下一张 61")
	# 橙框落在 AI 最新舍牌上（不在己方 80/61 上），且不压己方牌。
	var got := frames()
	check(got.size() == 1 and g.rivers[1].has(g.last_discard), "最新舍牌橙框 1 个，位于 AI 牌河")
	if got.size() == 1 and n80b != null and n61 != null:
		check(not overlap(got[0], visual_rect(n80b)) and not overlap(got[0], visual_rect(n61)), "橙框不压己方横置东与 61")
	# 等动画结束，摸切牌面可见后截图（立直未鸣 + 下一张普通）。
	await create_timer(1.2).timeout
	check(table.pieces.has(61) and table.pieces[61].modulate.a == 1.0 and table.pieces[80].modulate.a == 1.0,
		"舍牌动画结束后 80/61 牌面可见（modulate.a=1）")
	await shot("riichi")


func scenario_called() -> void:
	print("[7] 真实被鸣：宣言牌东被碰移除，下一张五索横置，再下一张普通")
	var g := await enter_discard(CALLED_AI)
	var dong := find_button("东")
	check(dong != null and not dong.disabled, "立直候选“东”可点")
	if dong == null:
		return
	table.riichi_ui.stick.pressed.emit()
	check(table.riichi_armed, "点棒进入宣言待机")
	# 点棒会重建手牌按钮，重新取一次“东”再点。
	dong = find_button("东")
	check(dong != null, "点棒后仍可点东")
	if dong == null:
		return
	dong.pressed.emit()
	# 真实流程：立直舍东 → AI 碰东（宣言牌被鸣）→ AI 摸打南 → 己方响应。
	var ok := await wait_until(func(): return g.riichi[0] and g.melds[1].size() == 1 and g.actor == 0 and g.phase == Round.Phase.RESPONSE)
	check(ok, "AI 碰宣言牌东后进入己方响应")
	check(g.melds[1][0].get("action", &"") == &"pon" and g.melds[1][0].get("tiles", []) == [80, 81, 82] and g.melds[1][0].get("claimed", -1) == 80,
		"对手副露：碰 [80,81,82]，claimed=80（实际 %s）" % str(g.melds[1]))
	check(g.riichi[0] and g.double_riichi[0] and g.life[0] == 11 and g.pool == 1 and g.declaring == -1, "被鸣后立直仍成立（双立直、扣注 1）")
	check(g.rivers[0] == [] and g.sideways[0] == [] and g.sideways[1] == [], "被鸣：宣言牌东已从 rivers 与 sideways 移除")
	check(g.riichi_tile[0] == 80 and g.riichi_called[0] == true, "被鸣：riichi_tile=80、riichi_called=true（内部）")
	check(g.view(0).sideways == [[], []] and g.view(1).sideways == [[], []], "view.sideways 两座位均为 [[],[]]")
	check(not g.view(0).has("riichi_called") and not g.view(0).has("riichi_tile"), "view 不含内部标记字段")
	check(find_label_prefix("我的牌河").text == "我的牌河   /   0", "我的牌河计数 0")
	check(find_label_prefix("对手牌河").text == "对手牌河   /   1", "对手牌河计数 1")
	var meld80: Button = table.pieces.get(80)
	check(meld80 != null and meld80.size == Vector2(26, 29) and meld80.position.y < 200.0, "东已移入对手副露区：26×29、y<200")
	check(g.rivers[1].size() == 1 and g.last_discard == g.rivers[1][0] and not g.rivers[0].has(80), "AI 摸打南；东不在己方牌河")
	check(playable().is_empty() and g.view(0).can_pass, "响应阶段手牌不可点、可过")
	var pass_btn := find_button("过 · 摸牌")
	check(pass_btn != null, "响应阶段“过 · 摸牌”存在")
	verify_rivers(g, "宣言牌被碰后")

	# 己方过 → 摸牌 60（赤五索）→ 只能摸切 → 因被鸣，这张舍牌横置。
	if pass_btn == null:
		return
	pass_btn.pressed.emit()
	ok = await wait_until(func(): return g.actor == 0 and g.phase == Round.Phase.DISCARD and g.drawn == 60)
	check(ok, "被鸣后己方过牌、摸到 60（赤五索），进入出牌窗口")
	check(g.rivers[0] == [] and g.sideways[0] == [] and g.riichi_called[0] == true, "摸牌时牌河仍空、riichi_called 仍 true")
	check(playable().size() == 1 and playable()[0] == table.pieces.get(60), "立直后只能摸切：可点牌仅摸牌 60")
	check(table.pieces[60].position.y == HAND_Y and table.pieces[60].size == Vector2(60, 94), "摸牌 60 仍在手牌区 y=465、60×94")
	await create_timer(0.7).timeout
	table.pieces[60].pressed.emit()
	ok = await wait_until(func(): return g.rivers[0] == [60] and g.actor == 0 and g.phase == Round.Phase.RESPONSE and g.rivers[1].size() == 2)
	check(ok, "被鸣后下一张舍牌 60 入河并进入响应（AI 摸打，AI 牌河 2 张）")
	check(g.rivers[0] == [60] and g.sideways[0] == [60] and g.sideways[1] == [], "被鸣后下一张 60 横置：sideways=[60]")
	check(g.riichi_called[0] == false and g.riichi_tile[0] == 80, "横置后 riichi_called 复位 false")
	check(g.view(0).sideways == [[60], []] and g.view(1).sideways == [[60], []], "view.sideways == [[60],[]]")
	check(find_label_prefix("我的牌河").text == "我的牌河   /   1", "我的牌河计数 1")
	check(g.view(0).can_pass and not g.view(0).can_discard and playable().is_empty(), "响应阶段手牌不可点")
	verify_rivers(g, "被鸣后下一张横置")
	var n60: Button = table.pieces.get(60)
	check(n60 != null and is_equal_approx(n60.rotation_degrees, 90.0) and n60.size == Vector2(36, 56), "被鸣后下一张 60：36×56 节点旋转 90°")
	if n60 != null:
		check(n60.pivot_offset == Vector2(18, 28) and n60.position == Vector2(314, 242), "横置 60：pivot (18,28)、节点位置 (314,242)")
		check(visual_rect(n60) == Rect2(304, 252, 56, 36), "横置 60 视觉包围盒 (304,252,56,36)")
	var meld80b: Button = table.pieces.get(80)
	check(meld80b != null and meld80b.size == Vector2(26, 29) and meld80b.position.y < 200.0, "东仍在对手副露区（未被牌河覆盖）")
	# 等动画结束截图（宣言被鸣 + 下一张横置）。
	await create_timer(1.2).timeout
	check(table.pieces.has(60) and table.pieces[60].modulate.a == 1.0, "舍牌动画结束后横置 60 牌面可见（modulate.a=1）")
	await shot("called")

	# 再下一张（62=五索）：恢复普通，不横置，落位 (364,242)。
	pass_btn = find_button("过 · 摸牌")
	check(pass_btn != null, "第二次响应“过 · 摸牌”存在")
	if pass_btn == null:
		return
	pass_btn.pressed.emit()
	ok = await wait_until(func(): return g.actor == 0 and g.phase == Round.Phase.DISCARD and g.drawn == 62)
	check(ok, "再次过牌后摸到 62（五索），进入出牌窗口")
	check(g.sideways[0] == [60] and g.riichi_called[0] == false, "再下一张摸牌前 sideways 仍 [60]、riichi_called=false")
	check(playable().size() == 1 and playable()[0] == table.pieces.get(62), "立直后仍只能摸切（可点牌仅 62）")
	await create_timer(0.7).timeout
	table.pieces[62].pressed.emit()
	ok = await wait_until(func(): return g.rivers[0] == [60, 62] and g.actor == 0 and g.phase == Round.Phase.RESPONSE and g.rivers[1].size() == 3)
	check(ok, "再下一张 62 入河并进入响应（AI 摸打，AI 牌河 3 张）")
	check(g.rivers[0] == [60, 62] and g.sideways[0] == [60] and g.sideways[1] == [], "再下一张不横置：rivers=[60,62]，sideways 仍只有 [60]")
	check(g.view(0).sideways == [[60], []] and g.view(1).sideways == [[60], []], "view.sideways 仍 [[60],[]]")
	check(find_label_prefix("我的牌河").text == "我的牌河   /   2", "我的牌河计数 2")
	verify_rivers(g, "被鸣后再下一张普通")
	var n60b: Button = table.pieces.get(60)
	var n62: Button = table.pieces.get(62)
	check(n60b != null and is_equal_approx(n60b.rotation_degrees, 90.0) and visual_rect(n60b) == Rect2(304, 252, 56, 36),
		"再下一张后：60 仍横置 (304,252,56,36)")
	check(n62 != null and is_zero_approx(n62.rotation_degrees) and n62.size == Vector2(36, 56), "62：36×56、不旋转")
	if n62 != null:
		check(n62.position == Vector2(364, 242) and visual_rect(n62) == Rect2(364, 242, 36, 56), "62 视觉包围盒 (364,242,36,56)")
	if n60b != null and n62 != null:
		check(not overlap(visual_rect(n60b), visual_rect(n62)), "横置 60 与再下一张 62 不重叠（间隔 4）")
		check(not overlap(Rect2(n60b.position, n60b.size), n62.get_rect()), "横置 60 未旋转 rect 也不压 62")
	await create_timer(1.0).timeout
	check(table.pieces.has(62) and table.pieces[62].modulate.a == 1.0, "舍牌动画结束后 62 牌面可见（modulate.a=1）")


func scenario_long() -> void:
	print("[8] 长牌河：双方各 20 张含横置排两行（11+9），不重叠不越界，橙框落在横置末张")
	var g := await enter_discard(RIICHI_AI)
	# 己方 20 张：第 1 行 11 张普通（4..38），第 2 行 8 张普通 + 末张 50 横置。
	var own: Array = [4, 5, 6, 7, 32, 33, 34, 35, 36, 37, 38, 39, 40, 41, 42, 43, 46, 47, 49, 50]
	# 对手 20 张：第 1 行 4 普通 + 57 横置 + 6 普通，第 2 行 9 普通。
	var opp: Array = [51, 53, 54, 55, 57, 58, 59, 69, 70, 71, 73, 74, 75, 77, 78, 79, 81, 82, 83, 86]
	g.rivers[0] = own.duplicate()
	g.rivers[1] = opp.duplicate()
	g.sideways = [[50], [57]]
	g.last_discard = 50
	table.refresh()
	await process_frame
	check(g.view(0).sideways == [[50], [57]] and g.view(1).sideways == [[50], [57]], "view.sideways == [[50],[57]]")
	verify_rivers(g, "长牌河")
	var own_exp := layout(own, OWN, [50])
	var opp_exp := layout(opp, OPP, [57])
	check(own_exp.size() == 20 and opp_exp.size() == 20, "两河各 20 张")
	var own_rows := row_counts(own_exp)
	var opp_rows := row_counts(opp_exp)
	check(own_rows == [11, 9], "己方 20 张排 11+9（实际 %s）" % str(own_rows))
	check(opp_rows == [11, 9], "对手 20 张排 11+9（实际 %s）" % str(opp_rows))
	check(own_exp[10].rect == Rect2(704, 242, 36, 56) and own_exp[11].rect == Rect2(304, 310, 36, 56),
		"己方第 11 张 (704,242)、第 12 张换行 (304,310)")
	check(own_exp[19].rotated and own_exp[19].rect == Rect2(624, 320, 56, 36), "己方末张 50 横置在第 2 行 (624,320,56,36)")
	check(own_exp[18].rect == Rect2(584, 310, 36, 56), "己方倒数第二张 49 在 (584,310)")
	check(opp_exp[4].rotated and opp_exp[4].rect == Rect2(930, 252, 56, 36), "对手第 5 张 57 横置 (930,252,56,36)")
	check(opp_exp[10].rect == Rect2(1190, 242, 36, 56) and opp_exp[11].rect == Rect2(770, 310, 36, 56),
		"对手第 11 张 (1190,242)、第 12 张换行 (770,310)")
	check(opp_exp[19].rect == Rect2(1090, 310, 36, 56), "对手末张 86 (1090,310)")
	# 己方最右 740、对手最左 770：两河横向留 30 间隔。
	var own_right := 0.0
	for item in own_exp:
		own_right = maxf(own_right, item.rect.end.x)
	check(is_equal_approx(own_right, 740.0), "己方牌河最右 740（≤764）")
	check(opp_exp[0].rect.position.x == 770.0 and opp_exp[10].rect.end.x == 1226.0, "对手牌河 770..1226（≤1230）")
	# 橙框 = 己方末张横置 50 的 (622,317,60,42)，包住横置牌且不压上下/左侧邻牌。
	var got := frames()
	check(got.size() == 1 and got[0] == Rect2(622, 317, 60, 42), "长牌河唯一橙框在横置末张 50：(622,317,60,42)（实际 %s）" % str(got))
	if got.size() == 1:
		check(encloses(got[0], Rect2(624, 320, 56, 36)), "橙框包住横置 50")
		check(not overlap(got[0], Rect2(584, 310, 36, 56)), "橙框不压左侧 49（间隔 2）")
		check(not overlap(got[0], Rect2(704, 242, 36, 56)), "橙框不压上一行 38")
		check(not overlap(got[0], Rect2(770, 310, 36, 56)), "橙框不压对手行首 74")
	check(find_label_prefix("我的牌河").text == "我的牌河   /   20" and find_label_prefix("对手牌河").text == "对手牌河   /   20",
		"两河标题计数均为 20")
	# 动画（本场景为注入，无新 tween）；等一帧后截图。
	await create_timer(0.8).timeout
	await shot("long")


func scenario_log() -> void:
	print("[9] 不污染真实试玩记录")
	check(table.playtest != null and table.playtest.log_path == "", "测试全程使用内存 Playtest（log_path 为空）")
	check(table.playtest.rounds.is_empty() and table.playtest.matches.is_empty(), "未产生任何试玩记录（无 END）")
	check(not match_ids.is_empty(), "本测试确实开始过对局（记录到 match_id）")
	check(not real_log_has(match_ids), "真实 user://playtest.jsonl 未写入本测试对局（match_id 未出现）")
	var after := real_log_state()
	if after == log_before:
		check(true, "真实 user://playtest.jsonl 测试前后指纹未变（%s）" % after)
	else:
		print("  note: 真实 user://playtest.jsonl 期间被其他进程改写（before=%s after=%s），但本测试 match_id 未出现" % [log_before, after])


# ——— 场景辅助 ———


func enter_discard(ai_hand: Array) -> Round:
	table.tutorial_on = false
	table.start(2, false)
	note_match_id()
	await process_frame
	for i in 4:
		var tiles := playable()
		check(i < tiles.size(), "封存阶段可点手牌 ≥ 4（i=%d）" % i)
		if i >= tiles.size():
			break
		tiles[i].pressed.emit()
		await process_frame
	var confirm := find_button("确认封存")
	check(confirm != null and not confirm.disabled, "选 4 张后“确认封存”可用")
	if confirm != null:
		confirm.pressed.emit()
	await process_frame
	var g: Round = table.game
	check(g.phase == Round.Phase.DISCARD and g.actor == 0 and g.drawn >= 0, "seed 2 玩家庄：进入己方出牌窗口")
	g.hands[0] = RIICHI_PLAYER.duplicate()
	g.hands[1] = ai_hand.duplicate()
	g.drawn = 68
	g.sealed[0] = SEALED.duplicate()
	g.wall.dead[4] = 107
	g.wall.live = LIVE.duplicate()
	table.tutorial_on = false
	table.refresh()
	await process_frame
	return g


func note_match_id() -> void:
	if table.playtest == null:
		return
	var mid := String(table.playtest._match_id)
	if mid != "" and not match_ids.has(mid):
		match_ids.append(mid)


func render(start: int, title: String, cards: Array, latest := -1, sideways := []) -> void:
	for child in table.layer.get_children():
		table.layer.remove_child(child)
		child.queue_free()
	table.pieces.clear()
	table.river(cards, start, title, latest, sideways)
	await process_frame


# ——— 几何校验 ———


# 独立重算牌河排布（不读取 table.gd 的 river 实现）。
func layout(cards: Array, start: int, sideways: Array) -> Array:
	var out: Array = []
	var cx: int = start
	var cy: int = TOP
	var row: int = 0
	for id in cards:
		var rotated: bool = sideways.has(id)
		var step: int = SIDE_STEP if rotated else STEP
		if cx > start and cx + step > start + LINE:
			cx = start
			cy += ROW
			row += 1
		if rotated:
			out.append({
				"id": id, "rotated": true, "row": row, "cx": cx, "cy": cy,
				"rect": Rect2(cx, cy + 10, SIDE_W, W),
				"frame": Rect2(cx - 2, cy + 7, SIDE_W + 4, W + 6),
			})
		else:
			out.append({
				"id": id, "rotated": false, "row": row, "cx": cx, "cy": cy,
				"rect": Rect2(cx, cy, W, H),
				"frame": Rect2(cx - 2, cy - 3, W + 4, H + 6),
			})
		cx += step
	return out


func verify_layout(cards: Array, start: int, sideways: Array, tag: String) -> Array:
	var exp := layout(cards, start, sideways)
	var rects: Array = []
	for item in exp:
		var id: int = item.id
		var node: Button = table.pieces.get(id)
		check(node != null, "%s：牌河牌 %s 有节点" % [tag, Tiles.face(id)])
		if node == null:
			continue
		check(node.size == Vector2(W, H), "%s：%s 节点尺寸仍 36×56（实际 %s）" % [tag, Tiles.face(id), str(node.size)])
		var real := visual_rect(node)
		check(real == item.rect, "%s：%s 视觉包围盒 %s（期望 %s）" % [tag, Tiles.face(id), str(real), str(item.rect)])
		var want_rot := 90.0 if item.rotated else 0.0
		check(is_equal_approx(node.rotation_degrees, want_rot), "%s：%s 旋转 %.0f°（期望 %.0f°）" % [tag, Tiles.face(id), node.rotation_degrees, want_rot])
		if item.rotated:
			check(node.pivot_offset == Vector2(W, H) / 2.0, "%s：横置 %s 绕中心旋转（pivot=%s）" % [tag, Tiles.face(id), str(node.pivot_offset)])
			check(node.position == Vector2(item.cx + 10, item.cy), "%s：横置 %s 节点位置 %s（期望 (%d,%d)）" % [tag, Tiles.face(id), str(node.position), item.cx + 10, item.cy])
			check(is_equal_approx(real.get_center().y, item.cy + 28.0), "%s：横置 %s 垂直居中（中心 y=%.0f）" % [tag, Tiles.face(id), real.get_center().y])
		else:
			check(node.position == item.rect.position, "%s：%s 节点位置 %s（期望 %s）" % [tag, Tiles.face(id), str(node.position), str(item.rect.position)])
		check(item.rect.position.x >= float(start) - 0.01 and item.rect.end.x <= float(start + LINE) + 0.01,
			"%s：%s 横向在 [%d,%d] 内" % [tag, Tiles.face(id), start, start + LINE])
		check(item.rect.position.y >= float(TOP) - 0.01 and item.rect.end.y <= float(TOP + ROW + H) + 0.01,
			"%s：%s 纵向在 [%d,%d] 内" % [tag, Tiles.face(id), TOP, TOP + ROW + H])
		rects.append(item.rect)
	for i in rects.size():
		for j in range(i + 1, rects.size()):
			check(not overlap(rects[i], rects[j]), "%s：牌河牌 #%d 与 #%d 不重叠" % [tag, i, j])
	return exp


func verify_frames(all_exp: Array, latest: int, tag: String) -> void:
	var got := frames()
	if latest < 0:
		check(got.is_empty(), "%s：无最新舍牌时橙框数 0（实际 %d）" % [tag, got.size()])
		return
	var target: Dictionary = {}
	for item in all_exp:
		if item.id == latest:
			target = item
	if target.is_empty():
		check(got.is_empty(), "%s：最新舍牌不在牌河时橙框数 0（实际 %d）" % [tag, got.size()])
		return
	check(got.size() == 1, "%s：最新舍牌恰 1 个橙框（实际 %d）" % [tag, got.size()])
	if got.size() != 1:
		return
	var frame: Rect2 = got[0]
	check(frame == target.frame, "%s：橙框 %s（期望 %s）" % [tag, str(frame), str(target.frame)])
	check(encloses(frame, target.rect), "%s：橙框包住最新舍牌 %s" % [tag, Tiles.face(latest)])
	check(frame.position.x >= 80.0 and frame.end.x <= 1247.0 and frame.position.y >= 200.0 and frame.end.y <= 395.0,
		"%s：橙框在牌桌内 %s" % [tag, str(frame)])
	var bad := 0
	for item in all_exp:
		if item.id != latest and overlap(frame, item.rect):
			bad += 1
	check(bad == 0, "%s：橙框不压其他牌河牌（重叠 %d）" % [tag, bad])


func verify_rivers(g: Round, tag: String) -> void:
	check(g.view(0).sideways == g.sideways and g.view(1).sideways == g.sideways, "%s：view.sideways 两座位与规则一致" % tag)
	var own_exp := verify_layout(g.rivers[0], OWN, g.sideways[0], tag + " 己方")
	var opp_exp := verify_layout(g.rivers[1], OPP, g.sideways[1], tag + " 对手")
	var cross := 0
	for a in own_exp:
		for b in opp_exp:
			if overlap(a.rect, b.rect):
				cross += 1
	check(cross == 0, "%s：两河互不重叠（重叠 %d）" % [tag, cross])
	var own_right := 0.0
	for a in own_exp:
		own_right = maxf(own_right, a.rect.end.x)
	var opp_left := 9999.0
	for b in opp_exp:
		opp_left = minf(opp_left, b.rect.position.x)
	check(own_right < opp_left, "%s：己方牌河在左、对手在右（%s < %s）" % [tag, str(own_right), str(opp_left)])
	verify_frames(own_exp + opp_exp, g.last_discard, tag + " 橙框")


func row_counts(exp: Array) -> Array:
	var counts: Array = []
	for item in exp:
		while counts.size() <= int(item.row):
			counts.append(0)
		counts[int(item.row)] = int(counts[int(item.row)]) + 1
	return counts


# ——— 节点/矩形辅助 ———


# 旋转后的视觉包围盒（绕 pivot_offset 旋转）。
func visual_rect(node: Button) -> Rect2:
	var rot := absf(node.rotation_degrees)
	if rot < 0.01:
		return Rect2(node.position, node.size)
	if absf(rot - 90.0) < 0.01:
		var center: Vector2 = node.position + node.pivot_offset
		var visual_size := Vector2(node.size.y, node.size.x)
		return Rect2(center - visual_size * 0.5, visual_size)
	return Rect2(node.position, node.size)


# 牌河最新舍牌的橙框（table.panel 的 ORANGE 面板）。
func frames() -> Array:
	var out: Array = []
	for node in table.layer.get_children():
		if node is Panel and not (node is Button):
			var sb := (node as Panel).get_theme_stylebox("panel")
			if sb is StyleBoxFlat and (sb as StyleBoxFlat).bg_color == ORANGE:
				out.append(Rect2(node.position, node.size))
	return out


func overlap(a: Rect2, b: Rect2) -> bool:
	return a.intersects(b)


func encloses(outer: Rect2, inner: Rect2) -> bool:
	return outer.position.x <= inner.position.x + 0.01 and outer.position.y <= inner.position.y + 0.01 and outer.end.x >= inner.end.x - 0.01 and outer.end.y >= inner.end.y - 0.01


# ——— 界面/日志辅助 ———


func find_button(value: String) -> Button:
	for node in table.layer.get_children():
		if node is Button and (node as Button).text == value:
			return node
	return null


func find_label_prefix(prefix: String) -> Label:
	for node in table.layer.get_children():
		if node is Label and (node as Label).text.begins_with(prefix):
			return node
	return null


# 可点的手牌（沿用旧测试：未禁用且位于手牌带 y∈[440,500)）。
func playable() -> Array:
	var out: Array = []
	for node in table.layer.get_children():
		if node is Button and not (node as Button).disabled:
			var b := node as Button
			if b.position.y >= 440.0 and b.position.y < 500.0:
				out.append(b)
	out.sort_custom(func(a, b): return a.position.x < b.position.x)
	return out


func wait_until(pred: Callable, timeout := 10.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(timeout * 1000.0)
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if pred.call():
			return true
	return false


func shot(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var img := win.get_texture().get_image()
	if img == null:
		check(false, "截图失败（无帧缓冲）：river_%s.png" % name)
		return
	var dir := ProjectSettings.globalize_path("res://.work/shots")
	DirAccess.make_dir_recursive_absolute(dir)
	var e1 := img.save_png(dir.path_join("river_%s.png" % name))
	var e2 := img.save_png("user://river_%s.png" % name)
	if e1 != OK or e2 != OK:
		check(false, "截图保存失败：river_%s.png（res=%d user=%d）" % [name, e1, e2])
	else:
		print("  shot: river_%s.png → .work/shots/ 与 user://" % name)


func real_log_state() -> String:
	if not FileAccess.file_exists(LOG_PATH):
		return "missing"
	var f := FileAccess.open(LOG_PATH, FileAccess.READ)
	if f == null:
		return "unreadable"
	var size := f.get_length()
	f.close()
	return "exists:%d:%d" % [size, FileAccess.get_modified_time(LOG_PATH)]


func real_log_has(ids: Array) -> bool:
	if not FileAccess.file_exists(LOG_PATH):
		return false
	var text := FileAccess.get_file_as_string(LOG_PATH)
	for id in ids:
		if text.contains(String(id)):
			return true
	return false


# ——— 断言 ———


func check(ok: bool, text: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("  FAIL %s" % text)
