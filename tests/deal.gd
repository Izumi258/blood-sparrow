extends SceneTree

# 起牌动画契约：每批四张并排垂直落位 → 整排往近端桌框一靠 → 扶起理牌到封牌姿态。
const Playtest = preload("res://rules/playtest.gd")
const PITCH := 0.0215
var failures := 0
var checks := 0


func check(ok: bool, title: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(title)


func _init() -> void:
	run.call_deferred()


# 按规则手牌顺序取实体牌；还没绑定的（藏在牌墩里）跳过。
func bodies(table) -> Array:
	var out := []
	var v: Dictionary = table.game.view(0)
	for id in v.hand:
		if table.pieces.has(id) and table.desk.bindings.has(table.pieces[id]):
			out.append(table.desk.bindings[table.pieces[id]])
	return out


func run() -> void:
	var table = load("res://demo/table.tscn").instantiate()
	table.playtest = Playtest.new("")
	table.settings_path = ""
	root.add_child(table)
	await process_frame
	table.start(2)
	var vertical_seen := false
	var vertical_ok := true
	var lean_seen := false
	var deadline := Time.get_ticks_msec() + 25000
	while table.ceremony_active and Time.get_ticks_msec() < deadline:
		await process_frame
		var all := bodies(table)
		if all.size() != 17:
			continue
		# 完全落位的牌：垂直、在近端槽位上。
		var standing := all.filter(func(b): return absf(b.rotation.x) < 0.001 and absf(b.position.z-0.240) < 0.0005)
		if standing.size() >= 4:
			vertical_seen = true
			var xs := standing.map(func(b): return b.position.x)
			xs.sort()
			for i in range(1, xs.size()):
				# 落位槽位连续等距，没有随机错位。
				if absf((xs[i]-xs[i-1]) - PITCH) > 0.0005:
					vertical_ok = false
		if all.all(func(b): return b.rotation.x < -0.50 and b.position.z > 0.245):
			lean_seen = true
	check(vertical_seen and vertical_ok, "每批四张并排、垂直落位")
	check(lean_seen, "整排往桌框一靠")
	while table.ceremony_active and Time.get_ticks_msec() < deadline:
		await process_frame
	check(not table.ceremony_active, "起牌仪式正常结束")
	# 回位：规则槽位 + 封牌后仰角，之后刷新不再跳位。
	var all := bodies(table)
	check(all.size() == 17, "回位后手牌齐全")
	var tidy := all.size() == 17
	for i in all.size():
		var b: Node3D = all[i]
		var want_x := (i-8)*PITCH
		if absf(b.position.x-want_x) > 0.0005 or absf(b.rotation.x+0.28) > 0.005 or absf(b.position.z-0.240) > 0.0005:
			tidy = false
	check(tidy, "回位到规则槽位与封牌后仰角")
	table.queue_free()
	await process_frame
	print("Deal checks: %d, failures: %d" % [checks, failures])
	quit(1 if failures else 0)
