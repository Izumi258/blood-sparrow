extends SceneTree

const Round = preload("res://rules/round.gd")
const AI = preload("res://rules/opponent.gd")
const READY := [0,8,12,16,24,28,32,44,48,52,60,64,68,88]
const FAR := [0,8,12,20,28,36,44,48,56,64,72,80,84,88]
var failures := 0


func _init() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func fixture(hand: Array, life: Array, threat: bool) -> Round:
	var g := Round.new(56)
	g.actor = 1
	g.phase = Round.Phase.DISCARD
	g.hands[1] = hand.duplicate()
	g.drawn = hand.back()
	g.hands[0] = [1,2,3,13,17,21,29,33,37,45,49,53,92]
	g.life = life.duplicate()
	g.riichi[0] = threat
	var discard := 9 if threat else 96
	g.rivers[0] = [discard]
	g.discards[0] = [discard >> 2]
	var rest := range(108).filter(func(id): return id not in g.hands[0]+hand+[discard])
	g.wall.live = rest.slice(0,34)
	g.wall.dead = rest.slice(34,48)
	return g


func decisions() -> void:
	var g := fixture(READY,[5,10],true)
	var guard := AI.decide(g.view(1))
	check(guard.id == 8 and guard.action == &"discard","领先时拆听打现物")
	check(guard.gesture == &"weigh" and guard.seconds > 1,"危险舍牌前犹豫")
	g.hands[0].reverse()
	g.wall.live.reverse()
	g.wall.dead[5] = 107
	check(AI.decide(g.view(1)) == guard,"暗牌、牌墙顺序、里指示不影响选择及表演")
	g.blocked = [2]
	check(AI.decide(g.view(1)).id != 8,"防守也遵守食替限制")
	g.blocked.clear()
	g.life = [10,5]
	var chase := AI.decide(g.view(1))
	check(chase.id == 0 and chase.action == &"riichi","落后时保留听牌追立")
	AI.play(g)
	check(g.declaring == 1 and g.last_discard == chase.id,"规则实际执行追立")
	var presses := [0,0]
	var strains := 0
	for i in 2:
		g = fixture(READY if i else FAR,[10,10],false)
		for n in 28:
			var view := g.view(1)
			var plan := AI.decide(view)
			check(AI.decide(view) == plan,"重复评估可复现")
			check((plan.action == &"riichi") == (i == 1),"听牌与非听牌夹具")
			if plan.gesture == &"press":
				presses[i] += 1
			view.life[1] = 2
			if AI.decide(view).gesture == &"strain":
				strains += 1
			g.wall.live.pop_back()
	check(presses[0] > 0 and presses[0] < presses[1] and presses[1] < 28,"施压有真假，听牌也能不动声色")
	check(strains > 0 and strains < 56,"濒死有时压住喘息")
	print("Press samples (not ready / ready): ",presses," of 28 each")


func begin_turn(table, g: Round) -> void:
	# 回退到玩家舍牌之前，经真实提交、过牌和摸牌进入对手决策。
	g.actor = 0
	g.wall.live.push_front(g.hands[1].pop_back())
	g.drawn = g.rivers[0].pop_back()
	g.hands[0].append(g.drawn)
	g.discards[0].clear()
	table.game = g
	table.refresh()


func film(table) -> void:
	# 样片字幕只出现在测试场景里。挑选符合条件的公开余牌数，不直接指定动画。
	table.guide_enabled = false
	var caption := Label.new()
	table.ui.add_child(caption)
	caption.theme = table.theme
	caption.position = Vector2(0,648)
	caption.size = Vector2(1280,52)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.add_theme_font_size_override("font_size",22)
	caption.add_theme_color_override("font_color",Color("ffe4b1"))
	caption.add_theme_color_override("font_outline_color",Color("100e0b"))
	caption.add_theme_constant_override("outline_size",6)
	var cases := [
		[READY,[5,10],true,&"weigh","01    玩家立直   ·   KURO 领先，犹豫后跟打一筒"],
		[FAR,[10,10],false,&"press","02    虚张声势   ·   抬眼施压，手牌还没听"],
		[READY,[10,10],false,&"press","03    同样的眼神   ·   这次真的听牌了"],
		[FAR,[10,2],false,&"strain","04    只剩两点生命   ·   呼吸失去节奏"]
	]
	for sample in cases:
		var g := fixture(sample[0],sample[1],sample[2])
		while g.wall.live.size() > 6 and AI.decide(g.view(1)).gesture != sample[3]:
			g.wall.live.pop_back()
		var plan := AI.decide(g.view(1))
		check(plan.gesture == sample[3],"找不到表演样本")
		caption.text = sample[4]
		begin_turn(table,g)
		await create_timer(.88).timeout
		table.submit(&"discard",g.drawn)
		await create_timer(.35+plan.seconds*.55).timeout
		check(table.room.gesture == sample[3],"实机动作应与策略一致")
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.work/kuro-%s.png" % sample[4].left(2))
		await create_timer(plan.seconds*.45+1.12).timeout
		check(g.last_discard == plan.id,"实机弃牌应与策略一致")
		print(sample[4]," ",plan)


func run() -> void:
	decisions()
	var table = load("res://demo/table.tscn").instantiate()
	table.playtest = preload("res://rules/playtest.gd").new("")
	table.settings_path = ""
	table.tutorial_on = false
	table.auto_actions = false
	root.add_child(table)
	current_scene = table
	Engine.time_scale = 5
	while table.ceremony_active:
		await process_frame
	Engine.time_scale = 1
	if "--film" in OS.get_cmdline_user_args():
		await film(table)
		if failures:
			quit(1)
		else:
			root.close_requested.emit()
		return
	var room = table.room
	var g := fixture(READY,[5,10],true)
	begin_turn(table,g)
	table.submit(&"discard",9)
	await create_timer(.80).timeout
	check(room.gesture == &"weigh" and g.actor == 1,"真人提交后触发犹豫")
	var age: float = room.gesture_age
	table.refresh()
	paused = true
	await create_timer(.35).timeout
	check(room.gesture_age == age and g.rivers[1].is_empty(),"暂停与重绘不重播、不偷走回合")
	paused = false
	await create_timer(1.12).timeout
	check(g.rivers[1] == [8] and room.gesture == &"","动作完成后只舍一次")
	room.reduced_effects = true
	room.react(&"press",.8)
	check(room.gesture == &"","减弱特效不播放额外表情")
	room.reduced_effects = false
	room.react(&"strain",.96)
	room._process(.45)
	check(room.expression(&"strain") > .9,"濒死急喘")
	room.set_pose(&"dead")
	check(room.gesture == &"","倒下时停止表演")
	print("Kuro failures: ",failures)
	if failures:
		quit(1)
	else:
		root.close_requested.emit()
