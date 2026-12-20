extends SceneTree

const Table = preload("res://table.gd")
const Round = preload("res://rules/round.gd")
const Playtest = preload("res://rules/playtest.gd")
var table: Table
var failures := 0


func _init() -> void:
	run.call_deferred()


func check(ok: bool, description: String) -> void:
	if not ok:
		failures += 1
		push_error(description)


func find_button(title: String) -> Button:
	for node in table.layer.get_children():
		if node is Button and (node.text == title or (node.has_meta("hand_id") and Table.Tiles.face(node.get_meta("hand_id")) == title)):
			return node
	return null


func playable() -> Array:
	return table.layer.get_children().filter(func(node):
		if "--perspective" in OS.get_cmdline_user_args():
			return node is Button and not node.disabled and node.has_meta("hand_id")
		return node is Button and not node.disabled and node.position.y >= 440 and node.position.y < 500
	)


## 鸣牌按钮已按吃/碰/杠收拢：先点动作按钮，再点该组合要用的手牌。
func take_option(index: int) -> bool:
	var v := table.game.view(0)
	if index < 0 or index >= v.options.size():
		return false
	var option: Dictionary = v.options[index]
	var key: StringName = &"kan" if option.action in [&"kan", &"ankan", &"kakan"] else option.action
	var title: String = "杠" if key == &"kan" else Table.NAMES[key]
	var call_button := find_button(title)
	if call_button == null or call_button.disabled:
		return false
	call_button.pressed.emit()
	check(not table.meld_pick.is_empty(), "鸣牌按钮进入选牌")
	for id in option.use:
		var tile_button: Button = table.pieces.get(id)
		if tile_button == null:
			return false
		tile_button.pressed.emit()
	return true


## 点动作按钮后点满所需张数；用于断言新的两步式鸣牌交互。
func pick_meld(title: String, use: Array) -> bool:
	var call_button := find_button(title)
	if call_button == null or call_button.disabled:
		return false
	call_button.pressed.emit()
	for id in use:
		var tile_button: Button = table.pieces.get(id)
		if tile_button == null:
			return false
		tile_button.pressed.emit()
	return true


## 三维牌桌把同局重试、设置等顶栏操作换成了右上角图标（按 tooltip 找），二维仍是文字按钮。
## 顶栏操作在二维/三维都已改成按 tooltip 找的图标；文字按钮只作兜底。
func tool_button(title: String, text := "") -> Button:
	for node in table.layer.get_children():
		if node is Button and node.tooltip_text == title:
			return node
	return find_button(text if text != "" else title)


## 立直点棒是常驻控件，不随 refresh 重建。
func stick_button() -> Button:
	return table.riichi_ui.stick if table.riichi_ui != null else null


## 带黄光的候选牌（可立直舍牌）。
func candidates() -> Array:
	return table.layer.get_children().filter(func(node):
		return node is Button and node.get_meta("riichi_candidate", false) and not node.disabled
	)


func wait_until(condition: Callable, limit := 6000) -> bool:
	var deadline := Time.get_ticks_msec() + limit
	while Time.get_ticks_msec() < deadline:
		if condition.call():
			return true
		await process_frame
	return condition.call()


# 自动动作（过牌、摸切）发生在 submit 的推进循环里，界面不会有按钮；这里等牌局自己往前走。
func wait_turn(v: Dictionary) -> bool:
	var key := state_key(v)
	return await wait_until(func(): return table.game.view(0).phase == Round.Phase.END or state_key(table.game.view(0)) != key)


func state_key(v: Dictionary) -> String:
	return "%d|%d|%d|%d|%d|%d" % [v.phase, v.actor, v.remaining, v.hand.size(), v.last_discard, v.rivers[0].size()]


func select_four() -> void:
	check(find_button("确认封存").disabled and playable().size() == 17, "初始可选牌")
	for i in 4:
		playable()[i].pressed.emit()
	check(playable().size() == 4, "只允许取消选择")
	playable()[0].pressed.emit()
	check(find_button("确认封存").disabled, "不足四张禁止确认")
	playable()[0].pressed.emit()
	check(not find_button("确认封存").disabled, "允许确认")


func finish_round(seed_value: int) -> void:
	table.start(seed_value, false)
	select_four()
	find_button("确认封存").pressed.emit()
	for step in 64:
		var deadline := Time.get_ticks_msec() + 3000
		while table.game.view(0).actor == 1:
			if Time.get_ticks_msec() > deadline:
				check(false, "AI 超时")
				return
			await process_frame
		var v := table.game.view(0)
		if v.phase == Round.Phase.END:
			check((v.remaining == 0 or not v.result.is_empty()) and playable().is_empty(), "终局禁出")
			var restart := find_button("下一局")
			check(restart != null, "小局结束可继续")
			if restart:
				restart.pressed.emit()
				check(playable().size() == 17 and table.game.view(0).remaining == 36, "重新发牌")
				check(table.game.life == v.life and table.game.pool == v.pool and table.duel.number == 2, "界面跨局继承")
				tool_button("同局重试").pressed.emit()
				check(table.game.life == v.life and table.game.wall.dealer == v.settlement.next_dealer, "重试保留继承状态")
			return
		if v.offer.has("action"):
			find_button(Table.WINS[v.offer.action] + "  ·  %d 番" % v.offer.han).pressed.emit()
		elif not v.options.is_empty():
			check(find_button("吃") != null or find_button("碰") != null or find_button("杠") != null, "合法鸣牌按钮")
			if v.can_pass and DisplayServer.get_name() != "headless":
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("user://calls.png")
			if not take_option(0):
				check(false, "鸣牌操作失败")
				return
		elif v.can_pass:
			# 没有吃碰杠和机会：界面自动过牌，不再显示「过」按钮，也不用玩家点击。
			check(playable().is_empty() and find_button("过 · 流局") == null and find_button("过 · 摸牌") == null,
				"无机会时不显示过牌按钮")
			if v.remaining == 0 and DisplayServer.get_name() != "headless":
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("user://last_discard.png")
			check(await wait_turn(v), "自动过牌推进牌局")
		elif v.can_discard and playable().is_empty():
			# 立直中：摸到什么就自动摸切，手牌不可点，也没有多余按钮。
			check(v.riichi[0], "手牌不可点只可能是立直自动摸切")
			check(await wait_turn(v), "自动摸切推进牌局")
		elif v.can_discard and not playable().is_empty():
			check(playable().size() == v.hand.filter(func(id): return (id >> 2) not in v.blocked).size(), "禁打牌")
			playable().front().pressed.emit()
		else:
			check(false, "无可用操作")
			return
	check(false, "超过操作上限")


func check_choices() -> void:
	table.start(2, false)
	var game := table.game
	game.phase = Round.Phase.RESPONSE
	game.actor = 0
	game.last_discard = 20
	game.rivers[1] = [20]
	game.hands[0] = [8, 12, 16, 21, 22, 23, 24, 25, 28, 32, 40, 84, 88]
	table.refresh()
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://choices.png")
	check(game.view(0).options.size() == 7, "吃碰杠并列及赤五")
	# 旧布局为每个组合一个按钮；现在只保留吃、碰、杠三个入口。
	check(find_button("吃") != null and find_button("碰") != null and find_button("杠") != null, "鸣牌收拢为吃碰杠三个按钮")
	check(find_button("明杠  四筒 四筒 四筒") == null, "不再列出每个组合")
	find_button("吃").pressed.emit()
	check(table.meld_pick.get("need") == 2, "吃需要点两张手牌")
	find_button("吃  0/2").pressed.emit()
	check(table.meld_pick.is_empty(), "再点同一按钮取消选择")
	var gong := find_button("杠")
	gong.pressed.emit()
	check(table.meld_pick.get("need") == 3, "杠需要点三张手牌")
	var kan_index: int = table.meld_pick.group[0]
	for id in game.view(0).options[kan_index].use:
		(table.pieces[id] as Button).pressed.emit()
	check(game.rinshan and playable().size() == 11 and game.wall.kans == 1, "点满三张后明杠并打岭上牌")

	# 暗杠：同一个“杠”入口也要按实际选项提交 ankan，不能误提交成明杠。
	table.start(2, false)
	game = table.game
	game.phase = Round.Phase.DISCARD
	game.actor = 0
	game.hands[0] = [0, 1, 2, 3, 8, 12, 16, 20, 24, 28, 48, 52, 56, 60]
	game.drawn = 60
	table.refresh()
	var ankan := -1
	for i in game.view(0).options.size():
		if game.view(0).options[i].action == &"ankan":
			ankan = i
			break
	check(ankan >= 0, "四张同牌可暗杠")
	if ankan >= 0:
		var use: Array = game.view(0).options[ankan].use
		find_button("杠").pressed.emit()
		check(table.meld_pick.get("need") == 4, "暗杠需要点四张手牌")
		for id in use:
			(table.pieces[id] as Button).pressed.emit()
		check(game.rinshan and game.wall.kans == 1, "点满四张后完成暗杠并补摸")
		check(game.melds[0].size() == 1 and game.melds[0][0].action == &"ankan", "副露记录为暗杠")

	# 吃：点两张手牌即完成，不必先选具体顺子。
	table.start(2, false)
	game = table.game
	game.phase = Round.Phase.RESPONSE
	game.actor = 0
	game.last_discard = 20
	game.rivers[1] = [20]
	game.hands[0] = [8, 12, 16, 21, 22, 24, 25, 28, 32, 40, 84, 88, 44]
	table.refresh()
	var chi := -1
	for i in game.view(0).options.size():
		if game.view(0).options[i].action == &"chi":
			chi = i
			break
	check(chi >= 0, "手牌可吃")
	if chi >= 0:
		var before: int = game.view(0).melds[0].size()
		var use: Array = game.view(0).options[chi].use
		check(pick_meld("吃", use), "点吃并选两张手牌")
		check(game.view(0).melds[0].size() == before + 1, "两张手牌完成吃")
		check(game.view(0).melds[0][before].action == &"chi", "副露为吃")

	# 碰：同样点两张同牌。
	table.start(2, false)
	game = table.game
	game.phase = Round.Phase.RESPONSE
	game.actor = 0
	game.last_discard = 20
	game.rivers[1] = [20]
	game.hands[0] = [8, 12, 16, 21, 22, 24, 25, 28, 32, 40, 84, 88, 44]
	table.refresh()
	var pon := -1
	for i in game.view(0).options.size():
		if game.view(0).options[i].action == &"pon":
			pon = i
			break
	check(pon >= 0, "手牌可碰")
	if pon >= 0:
		var before: int = game.view(0).melds[0].size()
		var use: Array = game.view(0).options[pon].use
		check(pick_meld("碰", use), "点碰并选两张手牌")
		check(game.view(0).melds[0].size() == before + 1, "两张手牌完成碰")
		check(game.view(0).melds[0][before].action == &"pon", "副露为碰")


func check_immediate_riichi() -> void:
	table.start(2, false)
	var game := table.game
	# 摸七索补齐七八九索，打东后单骑白，摸牌前尚未听牌。
	game.hands[0] = [8, 12, 16, 20, 24, 28, 48, 52, 56, 72, 76, 80, 96, 68]
	game.actor = 0
	game.drawn = 68
	game.phase = Round.Phase.DISCARD
	table.refresh()
	check(stick_button() != null and stick_button().visible, "听牌后出现点棒")
	check(candidates().size() > 0, "候选舍牌带黄光")
	check(find_button("立直") == null and find_button("确认立直") == null
		and find_button("取消") == null and find_button("直接打出") == null, "不再出现立直文字按钮")
	check(find_button("可立直") == null and find_button("选中") == null, "不再出现可立直标签")
	# 未点棒：点黄光牌只是默听，不自动立直。
	check(find_button("东").get_meta("riichi_candidate", false), "东是黄光候选")
	find_button("东").pressed.emit()
	check(game.declaring == -1 and game.rivers[0] == [80], "未点棒点黄光牌为默听")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://riichi_wait.png")
	# 重新摆同手牌：点棒后黄光仍在，点黄光牌立即立直。
	table.start(2, false)
	game = table.game
	game.hands[0] = [8, 12, 16, 20, 24, 28, 48, 52, 56, 72, 76, 80, 96, 68]
	game.actor = 0
	game.drawn = 68
	game.phase = Round.Phase.DISCARD
	table.refresh()
	stick_button().pressed.emit()
	check(table.riichi_armed, "点棒进入宣言待机")
	check(table.riichi_ui.phase == "armed", "点棒只蓄势，状态为 armed")
	check(table.riichi_ui.fly_t < 0.0, "点棒时没有抛出")
	check(game.hands[0].size() == 14 and game.rivers[0].is_empty(), "点棒本身不出牌")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://riichi_armed.png")
	find_button("东").pressed.emit()
	check(game.declaring == 0 and game.rivers[0] == [80], "点黄光牌立即立直舍出")
	check(table.riichi_ui.phase in ["flying", "landed"], "点黄光牌同一拍开始抛棒")
	check(table.riichi_ui.get_meta("riichi_offer_phase") == table.riichi_ui.phase, "阶段通过 meta 暴露")


## 点棒后的取消与边界：非黄光牌、右键/Esc、未听牌、双立直、同局重试与道具锁定。
func check_riichi_interaction() -> void:
	table.start(2, true)
	var game := table.game
	game.hands[0] = [8, 12, 16, 20, 24, 28, 48, 52, 56, 72, 76, 80, 96, 68]
	game.actor = 0
	game.drawn = 68
	game.phase = Round.Phase.DISCARD
	table.refresh()
	# 道具在点棒后禁用，取消后恢复。
	game.items[0] = [1, 1, 1, 1, 1, 1]
	table.refresh()
	var item_button: Button = null
	for node in table.layer.get_children():
		if node is Button and node.has_meta("item_key") and not node.disabled:
			item_button = node
			break
	check(item_button != null, "点棒前有可用道具")
	stick_button().pressed.emit()
	# 点棒会重建界面，旧按钮已移除，重新按 meta 取当前道具按钮。
	var after_arm: Button = null
	for node in table.layer.get_children():
		if node is Button and node.has_meta("item_key"):
			after_arm = node
			break
	check(after_arm != null and after_arm.disabled, "点棒后禁用道具")
	table.cancel_riichi()
	check(not table.riichi_armed and game.hands[0].size() == 14 and game.pool == 0, "取消不出牌不扣注")
	var after_cancel: Button = null
	for node in table.layer.get_children():
		if node is Button and node.has_meta("item_key") and node.get_meta("item_key") == after_arm.get_meta("item_key"):
			after_cancel = node
			break
	check(after_cancel != null and not after_cancel.disabled, "取消后恢复道具")
	# 点棒后点非黄光牌：取消立直并普通舍出。
	stick_button().pressed.emit()
	check(table.riichi_armed, "再次点棒可重新宣言")
	var plain: Button = null
	for node in playable():
		if not node.get_meta("riichi_candidate", false):
			plain = node
			break
	check(plain != null, "存在非黄光可打牌")
	plain.pressed.emit()
	check(not table.riichi_armed and game.declaring == -1 and game.pool == 0, "非黄光牌取消宣言")
	check(not game.rivers[0].is_empty(), "非黄光牌按普通舍牌打出")
	check(table.riichi_ui.phase in ["off", "retracting"], "非黄光取消时棒缩回屏幕下方")
	# 右键与 Esc 只取消，不出牌。
	for kind in ["right", "escape"]:
		table.start(2, false)
		game = table.game
		game.hands[0] = [8, 12, 16, 20, 24, 28, 48, 52, 56, 72, 76, 80, 96, 68]
		game.actor = 0
		game.drawn = 68
		game.phase = Round.Phase.DISCARD
		table.refresh()
		stick_button().pressed.emit()
		if kind == "right":
			var mouse := InputEventMouseButton.new()
			mouse.button_index = MOUSE_BUTTON_RIGHT
			mouse.pressed = true
			table._unhandled_input(mouse)
		else:
			var key := InputEventKey.new()
			key.keycode = KEY_ESCAPE
			key.pressed = true
			table._unhandled_input(key)
		check(not table.riichi_armed and game.hands[0].size() == 14 and game.rivers[0].is_empty()
			and game.pool == 0, "%s 只取消不出牌" % kind)
		check(table.riichi_ui.phase == "offer" and stick_button().visible, "%s 后棒落回悬停可再点" % kind)
	# 不可立直（生命不足）时没有点棒与黄光。
	table.start(2, false)
	game = table.game
	game.hands[0] = [8, 12, 16, 20, 24, 28, 48, 52, 56, 72, 76, 80, 96, 68]
	game.life[0] = 1
	game.actor = 0
	game.drawn = 68
	game.phase = Round.Phase.DISCARD
	table.refresh()
	check(not game.view(0).may_declare, "生命不足时规则不允许立直")
	check(not stick_button().visible and candidates().is_empty(), "不可立直不出现点棒与黄光")
	# 双立直：首次舍牌立直仍是 2 番。
	table.start(2, false)
	game = table.game
	game.hands[0] = [8, 12, 16, 20, 24, 28, 48, 52, 56, 72, 76, 80, 96, 68]
	game.actor = 0
	game.drawn = 68
	game.phase = Round.Phase.DISCARD
	table.refresh()
	stick_button().pressed.emit()
	find_button("东").pressed.emit()
	check(game.declaring == 0 and game.view(0).double_riichi, "首次舍牌立直为双立直")
	# 同局重试清理宣言状态与点棒。
	table.start(2, false)
	game = table.game
	game.hands[0] = [8, 12, 16, 20, 24, 28, 48, 52, 56, 72, 76, 80, 96, 68]
	game.actor = 0
	game.drawn = 68
	game.phase = Round.Phase.DISCARD
	table.refresh()
	stick_button().pressed.emit()
	table.retry()
	check(not table.riichi_armed, "同局重试清除宣言状态")
	check(table.riichi_ui.phase == "off", "重试清理立直棒状态")
	check(stick_button() != null and not stick_button().visible, "重试后点棒按新局资格收起")


func check_win() -> void:
	table.start(2, false)
	var game := table.game
	game.hands[0] = [8, 12, 16, 20, 24, 28, 48, 52, 56, 68, 72, 76, 96, 97]
	game.actor = 0
	game.drawn = 97
	game.phase = Round.Phase.DISCARD
	game.wall.dead[4] = 21
	game.life = [900, 400]
	game.pool = 2
	table.refresh()
	check(stick_button().visible and candidates().size() > 0, "和牌机会前仍可点棒")
	stick_button().pressed.emit()
	check(table.riichi_armed, "点棒进入待机")
	table.cancel_riichi()
	check(not table.riichi_armed and game.hands[0].size() == 14 and game.pool == 2, "取消立直不扣注")
	var tsumo := find_button("自摸  ·  3 番")
	check(tsumo != null and tsumo.position.y == 588 and tsumo.get_rect().end.x == 1238,
		"自摸与鸣牌共用右下操作区")
	tsumo.pressed.emit()
	check(game.result.action == &"tsumo" and playable().is_empty(), "自摸终局")
	check(game.life == [1100, 200] and game.pool == 0 and game.settlement.outcome == &"continue", "胜利与取注")
	check(find_button("返回开始菜单") != null, "终局可返回开始菜单")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://win.png")
	find_button("再来一场").pressed.emit()
	check(table.game.life == [2000, 2000] and table.game.pool == 0 and table.duel.number == 1, "胜利后重开")
	for rob in [false, true]:
		table.start(2, false)
		game = table.game
		game.hands[0] = [12, 16, 44, 48, 52, 56, 60, 64, 68, 72, 76, 88, 89]
		game.actor = 0
		game.phase = Round.Phase.KAN_RESPONSE if rob else Round.Phase.RESPONSE
		if rob:
			game.pending = {"use": [8], "index": 0}
			game.melds[1] = [{"action": &"pon", "tiles": [9, 10, 11]}]
		else:
			game.last_discard = 8
			game.rivers[1] = [8]
		table.refresh()
		var offer := game.view(0).offer as Dictionary
		var title: String = ("抢杠" if rob else "荣和") + "  ·  %d 番" % offer.han
		find_button(title).pressed.emit()
		check(game.result.winner == 0 and game.phase == Round.Phase.END, "响应和牌终局")


## 立直后自动摸切：宣告、对手响应、摸牌，全程不点牌，摸到的那张由界面自动舍出。
func check_auto_mochikiri() -> void:
	table.start(2, false)
	var game := table.game
	# 摸七索补齐七八九索，打东后单骑白：与当巡立直用例同一手牌。
	game.hands[0] = [8, 12, 16, 20, 24, 28, 48, 52, 56, 72, 76, 80, 96, 68]
	game.actor = 0
	game.drawn = 68
	game.phase = Round.Phase.DISCARD
	table.refresh()
	stick_button().pressed.emit()
	find_button("东").pressed.emit()
	check(game.declaring == 0 and game.rivers[0] == [80], "点棒后点黄光牌宣告立直并舍出东")
	check(await wait_until(func(): return game.view(0).riichi[0] and game.view(0).can_discard),
		"对手响应后己方摸牌")
	var v := game.view(0)
	var drawn: int = v.drawn
	check(drawn >= 0 and playable().is_empty(), "立直摸切：手牌不可点")
	check(find_button("过 · 摸牌") == null and find_button("过 · 流局") == null, "立直摸切：不显示按钮")
	check(await wait_until(func(): return game.discards[0].size() >= 2), "摸到的牌被自动舍出")
	check(game.discards[0].size() >= 2 and game.discards[0][1] == drawn >> 2, "自动舍出的正是摸到的那张")


func check_match_end() -> void:
	for life in [[100, 100], [100, 300], [600, 400]]:
		table.start(2, false)
		var g := table.game
		g.life = life.duplicate()
		g.pool = 2
		g.phase = Round.Phase.RESPONSE
		g.actor = 0
		g.last_discard = 10
		g.wall.live.clear()
		g.hands = [[0, 4, 8, 12, 16, 20, 24, 28, 32, 36, 40, 44, 48],
			[1, 5, 9, 13, 17, 21, 25, 29, 33, 37, 41, 45, 49]]
		table.refresh()
		# 末巡且没有吃碰杠和机会：过牌由界面自动完成，不再有「过」按钮；这里触发同一次动作。
		check(find_button("过 · 流局") == null, "末巡无机会不显示过牌按钮")
		table.submit(&"pass", -1)
		if life[0] == 100:
			var tie: bool = life[1] == 100
			check(g.settlement.outcome == (&"tie" if tie else &"loss"), "平局与落败")
			find_button("平局重赛" if tie else "再来一场").pressed.emit()
			check(table.game.life == [2000, 2000] and table.game.pool == 0, "重赛重置")
		else:
			find_button("下一局").pressed.emit()
			check(table.game.life == [500, 300] and table.game.pool == 2, "流局留注")
			check(table.game.wall.dealer == 1 - g.wall.dealer, "未听换庄")


func run() -> void:
	var scene := "res://demo/table.tscn" if "--perspective" in OS.get_cmdline_user_args() else "res://table.tscn"
	table = load(scene).instantiate()
	# 必须在入树前替换：否则 _ready 会先创建默认 Playtest 并开始写真实 user://playtest.jsonl。
	table.playtest = Playtest.new("")
	# 同样在入树前清空设置路径，避免读到本机 settings.json 里关掉的提示开关导致界面断言失败。
	table.settings_path = ""
	root.add_child(table)
	await check_choices()
	await check_immediate_riichi()
	await check_riichi_interaction()
	await check_win()
	await check_auto_mochikiri()
	check_match_end()
	var seeds := {}
	for i in 128:
		seeds[Round.new(i).view(0).dealer] = i
		if seeds.size() == 2:
			break
	table.start(seeds[0], false)
	var initial := table.game.view(0)
	if "--perspective" in OS.get_cmdline_user_args():
		await create_timer(5.4).timeout
		var target: int = initial.hand[8]
		var at: Vector2 = table.pieces[target].get_rect().get_center()
		for pressed in [true,false]:
			var mouse := InputEventMouseButton.new()
			mouse.position = at
			mouse.button_index = MOUSE_BUTTON_LEFT
			mouse.pressed = pressed
			root.push_input(mouse,true)
		check(table.game.view(0).marked == [target], "窗口鼠标事件选中预期实体")
		table.retry()
	select_four()
	# 向听提示默认关闭，这里显式打开以验证文案与悬停比较。
	table.guide_enabled = true
	table.refresh()
	check(table.layer.get_node("Guide").text.contains("保留后"), "封存预览")
	var selected := table.game.view(0)
	check(tool_button("设置（Esc）") != null, "顶栏有设置入口")
	table.toggle_guide()
	check(not table.layer.has_node("Guide"), "关闭提示")
	table.toggle_guide()
	check(table.game.view(0) == selected, "切换提示不改牌局")
	if "--perspective" in OS.get_cmdline_user_args():
		var desk = table.get_node("Desk")
		check(desk.compass.plate.get_aabb().size.is_equal_approx(Vector3(0.14,0.00825,0.14)), "场风盘 140 毫米见方、厚 8.25 毫米")
		check(desk.compass.face.position.y > 0.00825 and desk.compass.winds[0].position.y > 0.00825, "图案与风位坐在盘面上")
		# 从两位数变到个位数只熄灭十位，个位固定在右侧槽位，不向圆窗中央跳。
		desk.compass.show_remaining(36)
		var tens_x: float = desk.compass.digit_nodes[0].position.x
		var ones_x: float = desk.compass.digit_nodes[1].position.x
		for remaining in [10,9,1,0,36]:
			desk.compass.show_remaining(remaining)
			check(is_equal_approx(desk.compass.digit_nodes[0].position.x,tens_x), "余牌 %d 十位槽位固定" % remaining)
			check(is_equal_approx(desk.compass.digit_nodes[1].position.x,ones_x) and ones_x > 0.0,
				"余牌 %d 个位保持右侧槽位" % remaining)
		desk.compass.show_remaining(selected.remaining)
		check(desk.TABLE == 0.830 and desk.MAT == 0.650, "桌体与帆布")
		check(desk.camera.current and desk.bindings.size() == 17 + selected.other_count, "三维手牌与对手牌背，不再摆保留预览")
		for id in selected.hand:
			var node = table.pieces[id]
			var projected: Vector2 = desk.camera.unproject_position(desk.bindings[node].global_position)
			check(projected.distance_to(node.get_rect().get_center()) < 1, "手牌与点击位置一致")
			check(desk.pick(projected) == node, "射线命中唯一实体")
			if not node.disabled:
				check(node._has_point(projected-node.position), "实体中心可点击")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://selection.png")
	find_button("确认封存").pressed.emit()
	check(playable().size() == 14, "玩家庄家可舍牌")
	var guide := table.layer.get_node("Guide") as Label
	var suggestion := guide.text
	playable()[0].mouse_entered.emit()
	check(guide.text.begins_with("打") and guide.text.contains("未见"), "悬停比较")
	playable()[0].mouse_exited.emit()
	check(guide.text == suggestion and suggestion.contains("建议打"), "恢复建议")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://guide.png")
	playable().back().pressed.emit()
	check(table.game.phase == Round.Phase.RESPONSE and playable().is_empty(), "玩家首次舍牌")
	tool_button("同局重试").pressed.emit()
	check(table.game.view(0) == initial, "复现开局")
	table.start(seeds[1], false)
	select_four()
	find_button("确认封存").pressed.emit()
	check(playable().is_empty(), "等待对手时禁止点击手牌")
	table.start(seeds[0], false)
	await create_timer(1.1).timeout
	check(table.game.view(0) == initial, "旧局定时器隔离")
	Engine.time_scale = 12.0
	await finish_round(seeds[0])
	await finish_round(seeds[1])
	Engine.time_scale = 1.0
	if "--perspective" in OS.get_cmdline_user_args():
		await check_projection(seeds[0])
	print("Table test failures: ", failures)
	if failures:
		quit(1)
	else:
		current_scene = table
		root.close_requested.emit()


func check_projection(seed_value: int) -> void:
	table.start(seed_value)
	select_four()
	find_button("确认封存").pressed.emit()
	var g := table.game
	var view := g.view(0)
	var available := range(108).filter(func(id): return id not in view.hand + view.sealed + view.indicators)
	g.rivers = [available.slice(0,20), available.slice(20,40)]
	g.sideways = [[available[19]], [available[24]]]
	g.last_discard = available[19]
	table.refresh()
	var desk = table.get_node("Desk")
	# 四张封存牌在左下桌角横向排列，不再沿左侧边带纵放。
	var sealed_positions := []
	for id in view.sealed:
		sealed_positions.append(desk.bindings[table.pieces[id]].position)
	check(sealed_positions.size() == 4, "封存四张都摆上桌")
	if sealed_positions.size() == 4:
		check(sealed_positions[0].x < -0.27 and sealed_positions[0].z > 0.23, "封存牌位于左下桌角")
		var horizontal := true
		var on_screen := true
		for i in range(1,sealed_positions.size()):
			horizontal = horizontal and sealed_positions[i].x > sealed_positions[i-1].x
			horizontal = horizontal and is_equal_approx(sealed_positions[i].z,sealed_positions[0].z)
		for id in view.sealed:
			var rect: Rect2 = table.pieces[id].get_rect()
			on_screen = on_screen and rect.position.x >= 0.0 and rect.position.y >= 0.0
			on_screen = on_screen and rect.end.x <= table.layer.size.x and rect.end.y <= table.layer.size.y
		check(horizontal, "封存牌从左到右横排且同一纵坐标")
		check(on_screen, "四张封存牌都完整落在屏幕内")
	var meter = desk.meter
	var near = meter.displays[0]
	var far = meter.displays[1]
	check(meter.position.x > 0.25 and meter.face.global_basis.z.normalized().x < -0.8, "计数器在右侧，屏幕朝左")
	check(near.global_position.z > far.global_position.z and near.name == "REI" and far.name == "KURO", "表盘左敌右我")
	for channel in meter.displays:
		check(channel.hoses.size() == 2 and channel.compressor.global_position.x > channel.global_position.x, "双管与后置泵")
	for life in [2000,600,100,0]:
		near.sync(life,true)
		var drawn: int = 2000 - life
		check(near.amount == drawn, "血量按 cc 显示")
	near.sync(view.life[0],true)
	var slots := 0
	var previous := Rect2()
	for child in table.layer.get_children():
		if child.has_meta("item_key"):
			slots += 1
			var rect: Rect2 = child.get_rect()
			# 道具在牌山与桌框之间的侧带：按钮不压近端手牌（y≥567）与右下角操作按钮（y≥588）。
			check(rect.position.y > 400 and rect.end.y < 560, "道具在手牌与操作按钮上方")
			check(not rect.intersects(Rect2(0,660,380,40)), "道具不压左下对局信息")
			check(rect.end.x < 440 if slots <= 3 else rect.position.x > 840, "左右道具避开近侧牌山")
			check(not previous.intersects(child.get_rect()), "相邻道具点击范围不交叠")
			previous = child.get_rect()
	# 一格一件：只有摆着道具的槽位才有按钮，按钮数跟着占用槽位走。
	var filled := 0
	for i in table.tray.models.size():
		if table.tray.key_at(i) != &"":
			filled += 1
	check(slots == filled, "道具按钮与占用槽位一一对应")
	# 对手和牌时展示列必须在远端，近端仍是我方摊开的手牌，两列不得重叠。
	var win_ids := available.slice(40,54)
	table.show_win({"winner":1,"hand":win_ids,"tile":win_ids[13],"yaku":{"断幺九":1},
		"yakuman":false,"action":&"ron","han":2,"dora":0,"red":0,"ura":0,"ura_indicators":[]})
	for id in win_ids:
		check(table.pieces[id].position.y < 350, "对手和牌牌列在远端")
	for id in g.view(0).hand:
		check(table.pieces[id].position.y > 400, "我方摊牌仍在近端")
	var children_before := table.layer.get_child_count()
	check(table.play_hands({}, {}, {"turn": 1}, g.view(0)) == 0.0 and table.layer.get_child_count() == children_before, "三维版不再生成二维手部动画")
	check(table.play_hands({}, table.pieces, {}, g.view(0)) > 0.0, "开局有三维起牌动画")
	for seat in 2:
		for id in g.rivers[seat]:
			var node: Button = table.pieces[id]
			check(node.position.y > 400 if seat == 0 else node.position.y < 350, "牌河分列机芯前后")
			var bounds := node.get_global_transform() * Rect2(Vector2.ZERO, node.size)
			check(bounds.position.x > 225 and bounds.end.x < 1050, "长河不占封存与道具区域")
			var body: Node3D = desk.bindings[node]
			var mesh: MeshInstance3D = body.get_child(0)
			check(mesh.mesh.get_aabb().size.is_equal_approx(Vector3(.021,.028,.0165)), "实体牌尺寸")
			check(body.scale.is_equal_approx(Vector3.ONE), "牌河不缩放")
			check(absf(body.position.z) < 0.20, "四排舍牌不越过手牌线")
			var center := node.get_global_transform() * (node.size * 0.5)
			check(desk.camera.unproject_position(body.global_position).distance_to(center) < 1, "牌河字面与牌体对齐")
			check(body.global_position.y > 0 and body.visible, "长牌河牌体在桌面上")
			check((absf(body.basis.x.z) > 0.99) == (id in g.sideways[seat]), "立直牌体横置")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://perspective.png")
	check_walls(desk)


func check_walls(desk) -> void:
	for kans in 5:
		for count in [36-kans,19,18,17,1,0]:
			desk.clear_tiles()
			var indicators := [0,1,2,3,4].slice(0,kans+1)
			table.call("draw_walls", {"remaining":count, "indicators":indicators, "result":{}})
			var live := 0
			var dead := 0
			var exposed := 0
			for body in desk.tiles.get_children():
				if body.get_meta("pile")=="live":
					live += 1
					check(body.basis.z.y < -0.99, "常规墙始终背面朝上")
				else:
					dead += 1
					if body.basis.z.y > 0:
						exposed += 1
			check(live==count and dead==14 and exposed==kans+1, "牌山余量与杠指示数量")
			for i in indicators.size():
				var tile: Node3D = desk.bindings[table.pieces[indicators[i]]]
				check(is_equal_approx(tile.position.x,desk.ring_stack(39-i).pos.x) and tile.position.y>0.0165, "表指示从牌尾第三墩上层向左翻")
			if kans < 4:
				var pos: Vector3 = desk.ring_stack(41-kans/2).pos
				check(table.pieces.replacement_origin.is_equal_approx(desk.camera.unproject_position(pos+Vector3.UP*0.02)), "岭上从牌尾两墩补摸")
			if kans > 0:
				var fill: Node3D = table.pieces.refill
				check(fill.position.is_equal_approx(table.pieces.dead_pose.origin), "补牌补回摸空的那一墩")
				check(is_equal_approx(fill.position.x, desk.ring_stack(41-(kans-1)/2).pos.x), "补牌落在 41、40 号墩")
				check(fill.get_meta("pile") == "dead", "补牌进王山")
	desk.clear_tiles()
	table.call("draw_walls", {"remaining":0, "indicators":[0,1,2,3,4], "result":{"ura_indicators":[5,6,7,8,9]}})
	for i in 5:
		var front: Node3D = desk.bindings[table.pieces[i]]
		var back: Node3D = desk.bindings[table.pieces[i+5]]
		check(absf(back.position.x-front.position.x)<=0.0011 and back.position.z-front.position.z>0.028
			and back.position.z+0.015<desk.MAT/2, "表牌靠手牌，里牌靠下框且不压框")
