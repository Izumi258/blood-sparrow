extends SceneTree

var errors := 0


func _init() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		errors += 1
		push_error(message)


func run() -> void:
	var lab: Node3D = load("res://demo/hand_lab.tscn").instantiate()
	root.add_child(lab)
	await process_frame
	lab.playing = false
	check(lab.segments.size() == 9, "九个动作分段")
	check(absf(lab.total - 33.2) < 0.01, "总时长 33.2 秒")
	check(lab.slider.max_value == lab.total, "时间轴上限等于总时长")
	check(lab.segment_buttons.size() == 9, "九个分段按钮")
	check(lab.close_cam is Camera3D and lab.close_cam.cull_mask == 0xFFFFD, "手部特写相机排除文字层")
	check(lab.close_cam.get_parent() is SubViewport, "手部特写使用独立视口")
	# 左右手模互为镜像，绕 Z 的符号必须相反；抓握点应在腕关节的掌侧（y 为负）。
	check(lab.hands[0].model.rotation.z > 0.0, "右手掌朝下")
	check(lab.hands[1].model.rotation.z < 0.0, "左手掌朝下")
	for hand in lab.hands:
		check(hand.grip.position.y < 0.0, "抓握点在掌侧")

	# 起牌：中段抓住牌山牌，末段四张落到手牌。
	lab.apply(lab.segments[0].start + lab.segments[0].dur*0.40)
	check(_bound_count(lab) == 1, "起牌中段有一只手抓牌")
	_check_binding(lab, "起牌")
	lab.apply(lab.segments[0].start + lab.segments[0].dur*0.95)
	check(not lab.wall[0].node.visible and lab.row[9].node.visible, "起牌结束牌山收起、手牌出现")

	# 封存：左手中段抓牌，末段四张背面朝上进入封存槽。
	lab.apply(lab.segments[1].start + lab.segments[1].dur*0.45)
	check(_bound_count(lab) == 1, "封存中段有一只手抓牌")
	_check_binding(lab, "封存")
	lab.apply(lab.segments[1].start + lab.segments[1].dur*0.95)
	check(not lab.row[9].node.visible and lab.sealed[0].node.visible, "封存结束牌进槽")

	# 理牌：右手插入空位，末段补齐牌列。
	lab.apply(lab.segments[2].start + lab.segments[2].dur*0.45)
	check(_bound_count(lab) == 1, "理牌中段有一只手抓牌")
	_check_binding(lab, "理牌")
	lab.apply(lab.segments[2].start + lab.segments[2].dur*0.95)
	check(not lab.drawn.visible and lab.row[5].node.visible, "理牌结束补齐空位")

	# 加杠待抢：悬停时绑定，末段落成杠。
	lab.apply(lab.segments[3].start + lab.segments[3].dur*0.60)
	check(_bound_count(lab) == 1, "加杠悬停时仍抓着第四张")
	_check_binding(lab, "加杠")
	check(lab.labels["wait"].visible, "待抢提示可见")
	check(lab.labels["wait"].text.begins_with("待抢"), "待抢倒计时文本")
	lab.apply(lab.segments[3].start + lab.segments[3].dur*0.95)
	check(not lab.kan_tile.visible and lab.kan_still.visible, "加杠结束第四张落位")

	# 道具：中段抓住卡片，末段放回托盘。
	lab.apply(lab.segments[4].start + lab.segments[4].dur*0.60)
	check(_bound_count(lab) == 1, "道具中段抓牌")
	_check_binding(lab, "道具")
	check(lab.labels["use"].visible, "道具使用提示可见")
	lab.apply(lab.segments[4].start + lab.segments[4].dur*0.99)
	check(lab.item.global_position.distance_to(Vector3(0.30, 0.009, 0.205)) < 0.001, "道具放回托盘")

	# 鸣牌：越过牌河抓对手弃牌，横放到碰牌右端。
	lab.apply(lab.segments[5].start + lab.segments[5].dur*0.45)
	check(_bound_count(lab) == 1, "鸣牌中段抓对手牌")
	_check_binding(lab, "鸣牌")
	lab.apply(lab.segments[5].start + lab.segments[5].dur*0.99)
	var claim_at := Vector3(0.205 + 3*0.0225, 0.014, 0.06)
	check(lab.claim_tile.visible and lab.claim_tile.global_position.distance_to(claim_at) < 0.001, "鸣牌牌落到碰牌右端")
	var claim_x: Vector3 = lab.claim_tile.global_basis.x
	check(absf(claim_x.y) < 0.1 and absf(claim_x.z) > 0.9, "鸣牌牌横放")
	check(lab.meld[0].node.visible and lab.labels["claim"].visible, "鸣牌碰牌与提示可见")

	# 立直横摆：从手牌抽一张，平放横摆到牌河。
	lab.apply(lab.segments[6].start + lab.segments[6].dur*0.45)
	check(_bound_count(lab) == 1, "立直横摆中段抓牌")
	_check_binding(lab, "立直横摆")
	lab.apply(lab.segments[6].start + lab.segments[6].dur*0.99)
	check(lab.row[6].node.global_position.distance_to(Vector3(0.10, 0.00825, 0.06)) < 0.001, "立直牌横摆到牌河")
	var riichi_basis: Basis = lab.row[6].node.global_basis
	check(riichi_basis.z.y > 0.9 and absf(riichi_basis.x.y) < 0.1, "立直牌面朝上且长边横放")
	check(lab.labels["riichi"].visible, "立直提示可见")

	# 立直点棒：取千点点棒，横放到面前中线。
	lab.apply(lab.segments[7].start + lab.segments[7].dur*0.45)
	check(_bound_count(lab) == 1, "点棒中段抓棒")
	_check_binding(lab, "点棒")
	lab.apply(lab.segments[7].start + lab.segments[7].dur*0.99)
	check(lab.stick.visible and lab.stick.global_position.distance_to(Vector3(0.10, 0.004, 0.02)) < 0.001, "点棒放到面前中线")
	check(lab.labels["stick"].visible, "点棒提示可见")

	# 出牌：从手牌抽一张，平放到牌河，牌面朝上、长边朝对手。
	lab.apply(lab.segments[8].start + lab.segments[8].dur*0.45)
	check(_bound_count(lab) == 1, "出牌中段抓牌")
	_check_binding(lab, "出牌")
	lab.apply(lab.segments[8].start + lab.segments[8].dur*0.97)
	check(lab.row[7].node.global_position.distance_to(Vector3(0.0, 0.00825, 0.06)) < 0.001, "出牌落到牌河")
	var discard_basis: Basis = lab.row[7].node.global_basis
	check(discard_basis.z.y > 0.9 and absf(discard_basis.x.x) > 0.9, "出牌牌面朝上且长边朝对手")
	check(lab.labels["discard"].visible, "出牌提示可见")

	# 分段跳转和播放控制。
	lab.jump(3)
	check(lab.time == lab.segments[3].start, "跳转到加杠分段")
	lab.playing = false
	lab.toggle_play()
	check(lab.playing, "播放按钮恢复播放")
	lab.toggle_play()
	check(not lab.playing, "播放按钮暂停")
	var old_speed: float = lab.speed
	lab.cycle_speed()
	check(lab.speed != old_speed, "速度按钮切换")
	lab.toggle_loop()
	check(not lab.loop, "循环按钮切换")
	lab.seek(2.0)
	check(absf(lab.time - 2.0) < 0.001, "拖动时间轴定位")

	# 全时间轴粗扫，防止空引用和非法坐标。
	for t in range(0, int(lab.total*10) + 1):
		lab.apply(t/10.0)
		check(is_finite(lab.hands[0].grip_position().x), "抓握点坐标有限")
	lab.queue_free()
	await process_frame
	print("Hand lab failures: ", errors)
	quit(errors)


func _bound_count(lab: Node3D) -> int:
	var count := 0
	for hand in lab.hands:
		if is_instance_valid(hand.bound):
			count += 1
	return count


func _check_binding(lab: Node3D, where: String) -> void:
	for hand in lab.hands:
		if is_instance_valid(hand.bound):
			var expected: Vector3 = hand.grip_position() + hand.bound_offset
			check(hand.bound.global_position.distance_to(expected) < 0.0001, "%s 牌体跟随抓握点" % where)
