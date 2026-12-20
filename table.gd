extends Control

const Round = preload("res://rules/round.gd")
const Duel = preload("res://rules/match.gd")
const Tiles = preload("res://rules/tiles.gd")
const Hands = preload("res://table_hands.gd")
const Playtest = preload("res://rules/playtest.gd")
const ItemsUI = preload("res://table_items.gd")
const Sfx = preload("res://audio/sfx.gd")
var pieces := {}
const Opponent = preload("res://rules/opponent.gd")
const GOLD = Color("ebc68a")
const TEXT = Color("e8ebdd")
const MUTED = Color("9fbeb5")
const INK = Color("112728")
const JADE = Color("204944")
const RED = Color("a83b32")
const NAMES = {&"chi": "吃", &"pon": "碰", &"kan": "明杠", &"ankan": "暗杠", &"kakan": "加杠"}


# 顶栏图标自绘：环形箭头=同局重试、方框=重新开始、齿轮=设置，只用线条，避免文字按钮挤在牌桌上。
class IconButton extends Button:
	var kind: StringName

	func _draw() -> void:
		var c := size*0.5
		var r := minf(size.x,size.y)*0.5-6.0
		var tint := Color("ebc68a")
		match kind:
			&"retry":
				var a := deg_to_rad(-50)
				var head := c + Vector2(cos(a),sin(a))*r
				var along := Vector2(-sin(a),cos(a))
				var out := Vector2(cos(a),sin(a))
				draw_arc(c, r, a, deg_to_rad(246), 32, tint, 2.0, true)
				draw_colored_polygon(PackedVector2Array([
					head-along*8.0, head+along*2.0+out*5.5, head+along*2.0-out*5.5]), tint)
			&"restart":
				var half := r*0.74
				draw_rect(Rect2(c-Vector2(half,half), Vector2(half,half)*2.0), tint, false, 2.0, true)
			&"settings":
				# 齿轮：一圈粗环加八颗短齿，避免看成星芒。
				draw_arc(c, r*0.52, 0.0, TAU, 28, tint, 4.0, true)
				for i in 8:
					var at := TAU*i/8.0
					var dir := Vector2(cos(at),sin(at))
					draw_line(c+dir*r*0.56, c+dir*r*0.94, tint, 3.5, true)
# 牌河几何（river_contract 第 2 节）：普通牌 36×56（约为手牌 60×94 的 0.64），
# 横置牌为同一张 36×56 牌绕中心旋转 90°，视觉包围盒 56×36。
const RIVER_W := 36
const RIVER_H := 56
const RIVER_SIDE_W := 56
const RIVER_STEP := 40
const RIVER_SIDE_STEP := 60
const RIVER_LINE := 460
const RIVER_TOP := 242
const RIVER_ROW := 68
const RIVER_TITLE_Y := 202
const RIVER_OWN_X := 304
const RIVER_OPP_X := 770
const RIVER_X := [RIVER_OWN_X, RIVER_OPP_X]

var game: Round
var duel: Duel
var layer: Control
const WINS = {&"tsumo": "自摸", &"ron": "荣和", &"chankan": "抢杠"}
var riichi_armed := false
## 鸣牌选择：点右下角的吃/碰/杠后进入选牌，选满所需张数即提交对应组合。
var meld_pick := {}
## 立直交互层（点棒、黄光、二维抛棒）常驻最上层，不随 refresh 重建。
var riichi_ui
# 选牌与向听提示默认不显示，需要时在设置里打开；牌桌默认保持干净。
var guide_enabled := false
var bottom_hints := false
# 不需要选择就能推进的动作自动执行：没有吃碰杠和机会时过牌、立直后摸切。
# 逐帧检查按钮的界面测试可以关掉，规则与 AI 不依赖这个开关。
const AUTO_WAIT := 0.8
var turn_timer: Timer
var auto_actions := true
# 试玩记录：界面只负责在建立对局/小局、确认封存和小局结束时上报；测试需替换为空路径实例或 null。
var playtest: Playtest
var selection_started_ms := 0
# 道具效果提示：使用道具后显示在底部情报条，超时后只保留持续情报。
const NOTICE_MS := 9000
const MENU_SCENE := "res://ui/menu.tscn"
var notice_text := ""
var notice_ms := 0
# 音效：声音开关与音量、提示开关一起持久化到 settings_path；测试用临时路径或空路径。
var sfx: Sfx
var sound_on := true
var volume := 0.8
var music_level := 1.0
var effects_level := 1.0
var reduced_effects := false
var pause_dialog: AcceptDialog
var settings_path := "user://settings.json"


func toggle_guide() -> void:
	guide_enabled = not guide_enabled
	save_settings()
	refresh()


func toggle_sound() -> void:
	sound_on = not sound_on
	if sfx != null:
		sfx.set_muted(not sound_on)
	save_settings()
	refresh()


func apply_volume() -> void:
	# Master 总线统一调节；0 用极低分贝代替负无穷。
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.0001)))
	Sfx.apply_mix(music_level,effects_level)


func set_volume(value: float) -> void:
	volume = clampf(value, 0.0, 1.0)
	apply_volume()
	save_settings()


func save_settings() -> void:
	if settings_path.is_empty():
		return
	var file := FileAccess.open(settings_path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"volume": volume, "sound_on": sound_on, "guide": guide_enabled,
			"bottom_hints": bottom_hints, "music_level": music_level, "effects_level": effects_level,
			"reduced_effects": reduced_effects}))


func load_settings() -> void:
	if settings_path.is_empty() or not FileAccess.file_exists(settings_path):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(settings_path))
	if data is Dictionary:
		volume = clampf(float(data.get("volume", volume)), 0.0, 1.0)
		sound_on = bool(data.get("sound_on", sound_on))
		guide_enabled = bool(data.get("guide", guide_enabled))
		bottom_hints = bool(data.get("bottom_hints", false))
		music_level = clampf(float(data.get("music_level",1.0)),0,1)
		effects_level = clampf(float(data.get("effects_level",1.0)),0,1)
		reduced_effects = bool(data.get("reduced_effects",false))


func volume_row(box: VBoxContainer, title: String, key: String) -> void:
	var row := HBoxContainer.new()
	var caption := Label.new()
	caption.text = title
	caption.custom_minimum_size.x = 72
	row.add_child(caption)
	var slider := HSlider.new()
	slider.name = key
	slider.add_theme_stylebox_override("grabber_area",style(GOLD,2))
	slider.add_theme_stylebox_override("grabber_area_highlight",style(GOLD.lightened(0.2),2))
	slider.min_value = 0
	slider.max_value = 100
	slider.step = 1
	slider.value = roundi(float(get(key))*100)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var percent := Label.new()
	percent.text = "%d%%" % slider.value
	percent.add_theme_color_override("font_color",GOLD)
	percent.custom_minimum_size = Vector2(48, 0)
	slider.value_changed.connect(func(value: float):
		percent.text = "%d%%" % roundi(value)
		set(key,value/100.0)
		apply_volume()
		save_settings())
	row.add_child(slider)
	row.add_child(percent)
	box.add_child(row)


class PauseDialog extends AcceptDialog:
	var sound: CheckBox

	func _input(event: InputEvent) -> void:
		if not event is InputEventKey or not event.pressed or event.echo:
			return
		if event.keycode == KEY_ESCAPE:
			set_input_as_handled()
			hide()
		elif event.keycode == KEY_M:
			set_input_as_handled()
			sound.button_pressed = not sound.button_pressed


func settings_dialog() -> void:
	if pause_dialog != null or get_tree().paused:
		return
	var dialog := PauseDialog.new()
	pause_dialog = dialog
	dialog.process_mode = Node.PROCESS_MODE_ALWAYS
	dialog.title = "设置"
	dialog.get_ok_button().hide()
	dialog.borderless = true
	var paper := style(Color("101e1c"),4)
	paper.set_border_width_all(2)
	paper.border_color = Color("9f7948")
	dialog.add_theme_stylebox_override("panel",paper)
	var resume := Button.new()
	resume.text = "继续对局    Esc"
	resume.pressed.connect(dialog.hide)
	resume.custom_minimum_size = Vector2(180,40)
	resume.add_theme_stylebox_override("normal",style(JADE))
	resume.add_theme_stylebox_override("hover",style(JADE.lightened(0.12)))
	resume.add_theme_color_override("font_color",GOLD)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(400, 0)
	box.add_theme_constant_override("separation", 12)
	var heading := Label.new()
	heading.text = "对 局 暂 停"
	heading.add_theme_color_override("font_color",GOLD)
	heading.add_theme_font_size_override("font_size",24)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(heading)
	volume_row(box,"总音量","volume")
	volume_row(box,"音乐","music_level")
	volume_row(box,"音效","effects_level")
	var sound := CheckBox.new()
	dialog.sound = sound
	sound.text = "声音（M 键切换）"
	sound.button_pressed = sound_on
	sound.toggled.connect(func(on: bool):
		sound_on = on
		sfx.set_muted(not on)
		save_settings())
	box.add_child(sound)
	var guide := CheckBox.new()
	guide.text = "选牌与向听提示"
	guide.button_pressed = guide_enabled
	guide.toggled.connect(func(on: bool):
		guide_enabled = on
		save_settings())
	box.add_child(guide)
	var hints := CheckBox.new()
	hints.text = "底部操作提示"
	hints.button_pressed = bottom_hints
	hints.toggled.connect(func(on: bool):
		bottom_hints = on
		save_settings())
	box.add_child(hints)
	if uses_3d():
		var reduced := CheckBox.new()
		reduced.text = "减弱镜头晃动与濒死红光"
		reduced.button_pressed = reduced_effects
		reduced.toggled.connect(func(on: bool):
			reduced_effects = on
			save_settings())
		box.add_child(reduced)
	# 役种表、试玩记录与吃碰杠语音原先占着对局顶栏，统一收进设置面板。
	var tools := HBoxContainer.new()
	tools.add_theme_constant_override("separation", 8)
	for entry in [["役种表", rules_dialog], ["试玩记录", report_dialog]]:
		var tool := Button.new()
		tool.text = entry[0]
		tool.custom_minimum_size = Vector2(0, 34)
		tool.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tool.add_theme_stylebox_override("normal", style(Color("16211e")))
		tool.add_theme_stylebox_override("hover", style(Color("2a3a35")))
		tool.add_theme_color_override("font_color", MUTED)
		tool.add_theme_color_override("font_hover_color", GOLD)
		tool.pressed.connect(entry[1])
		tools.add_child(tool)
	var voice := Button.new()
	voice.name = "VoiceButton"
	voice.text = voice_label()
	voice.custom_minimum_size = Vector2(0, 34)
	voice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	voice.disabled = sfx == null or not sfx.has_call_voice()
	voice.add_theme_stylebox_override("normal", style(Color("16211e")))
	voice.add_theme_stylebox_override("hover", style(Color("2a3a35")))
	voice.add_theme_stylebox_override("disabled", style(Color("101a18")))
	voice.add_theme_color_override("font_color", MUTED)
	voice.add_theme_color_override("font_hover_color", GOLD)
	voice.tooltip_text = "切换吃碰杠语音（对局中按 V 也可切换）"
	voice.pressed.connect(func():
		if sfx == null:
			return
		sfx.cycle_call_voice()
		voice.text = voice_label()
		notice_text = "吃碰杠语音：" + sfx.call_voice
		notice_ms = Time.get_ticks_msec())
	tools.add_child(voice)
	box.add_child(tools)
	box.add_child(resume)
	var leave := Button.new()
	leave.text = "返回开始菜单"
	leave.pressed.connect(confirm_leave_to_menu)
	leave.custom_minimum_size = Vector2(180, 34)
	leave.add_theme_stylebox_override("normal", style(Color("16211e")))
	leave.add_theme_stylebox_override("hover", style(Color("2a3a35")))
	leave.add_theme_color_override("font_color", MUTED)
	box.add_child(leave)
	var margin := MarginContainer.new()
	for edge in ["left","right","top","bottom"]:
		margin.add_theme_constant_override("margin_"+edge,16)
	margin.add_child(box)
	dialog.add_child(margin)
	add_child(dialog)
	var started := Time.get_ticks_msec()
	var prior := [guide_enabled,bottom_hints,sound_on,reduced_effects]
	get_tree().paused = true
	dialog.visibility_changed.connect(func():
		if not dialog.visible and pause_dialog == dialog:
			var duration := Time.get_ticks_msec()-started
			selection_started_ms += duration
			if notice_ms:
				notice_ms += duration
			get_tree().paused = false
			pause_dialog = null
			dialog.queue_free()
			# 起牌时重绘会销毁正在移动的实体，仪式结束会自行刷新。
			if prior != [guide_enabled,bottom_hints,sound_on,reduced_effects] and (not uses_3d() or not get("ceremony_active")):
				refresh())
	dialog.popup_centered()


func _exit_tree() -> void:
	if pause_dialog != null:
		get_tree().paused = false
	# 等待中的 submit 持有 current；销毁时唤醒它，并通过空 game 让它立即返回。
	if is_instance_valid(turn_timer):
		game = null
		turn_timer.stop()
		turn_timer.timeout.emit()


func _unhandled_input(event: InputEvent) -> void:
	# 宣言待机时，右键或 Esc 只取消立直，不出牌也不扣注。
	if riichi_armed:
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
			cancel_riichi()
			get_viewport().set_input_as_handled()
			return
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
			cancel_riichi()
			get_viewport().set_input_as_handled()
			return
	# 鸣牌选牌时同样允许右键或 Esc 退出选择，不改变牌局。
	if not meld_pick.is_empty():
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
			cancel_meld_pick()
			get_viewport().set_input_as_handled()
			return
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
			cancel_meld_pick()
			get_viewport().set_input_as_handled()
			return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			settings_dialog()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_M:
			toggle_sound()
		elif event.keycode == KEY_V:
			cycle_call_voice()


## 吃碰杠语音按配音者分组，运行中轮流切换，底部提示条显示当前人选。
func cycle_call_voice() -> void:
	if sfx == null or not sfx.has_call_voice():
		return
	var voice: String = sfx.cycle_call_voice()
	notice_text = "吃碰杠语音：" + voice
	notice_ms = Time.get_ticks_msec()
	refresh()


func voice_label() -> String:
	return "语音 " + (sfx.call_voice if sfx != null else "—")


func ui_root() -> Node:
	return self


func _ready() -> void:
	# 等待属于这张牌桌。离开菜单或销毁牌桌时不留下持有本局引用的全局计时器。
	turn_timer = Timer.new()
	turn_timer.one_shot = true
	add_child(turn_timer)
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "SimHei"])
	theme = Theme.new()
	theme.default_font = font
	if sfx == null:
		sfx = Sfx.new()
		add_child(sfx)
		sfx.ambient_on()
		sfx.music_on()
		var spatial := spatial_audio()
		if spatial != null:
			sfx.spatial = spatial
	load_settings()
	apply_volume()
	sfx.set_muted(not sound_on)
	riichi_ui = preload("res://riichi_ui.gd").new()
	riichi_ui.bind(self)
	riichi_ui.use_3d = uses_3d()
	ui_root().add_child(riichi_ui)
	if playtest == null:
		playtest = Playtest.new()
	start(randi())


func start(value: int, with_items := true) -> void:
	duel = Duel.new(value, with_items)
	if playtest != null:
		playtest.begin_match(duel)
	open_round()


func retry() -> void:
	duel.retry()
	open_round()


func advance() -> void:
	if duel.advance():
		open_round()


func confirm_restart() -> void:
	var dialog := ConfirmationDialog.new()
	dialog.title = "重新开场"
	dialog.dialog_text = "结束当前对战？生命恢复 2000cc，立直注清零，道具重置并重新定庄。"
	dialog.ok_button_text = "重新开场"
	dialog.cancel_button_text = "继续对战"
	dialog.confirmed.connect(func(): start(randi()))
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered()


## 放弃当前整场对局，回到开始菜单。与“重新开场”不同，不回牌桌。
func leave_to_menu() -> void:
	get_tree().paused = false
	pause_dialog = null
	get_tree().change_scene_to_file(MENU_SCENE)


## 暂停面板里的返回入口再确认一次，避免误触丢掉整场进度。
func confirm_leave_to_menu() -> void:
	var dialog := ConfirmationDialog.new()
	dialog.process_mode = Node.PROCESS_MODE_ALWAYS
	dialog.title = "返回开始菜单"
	dialog.dialog_text = "当前整场对局不会保存，确定离开？"
	dialog.ok_button_text = "离开"
	dialog.cancel_button_text = "留下"
	dialog.confirmed.connect(leave_to_menu)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	# 暂停窗已经独占主窗口，确认框只能独占暂停窗。
	pause_dialog.add_child(dialog)
	dialog.popup_centered()


# 二维手部动画只属于二维牌桌；三维版覆盖为直接到位，由三维实体与正式手模承担表现。
func play_hands(old: Dictionary, now: Dictionary, a: Dictionary, b: Dictionary, tap := -1) -> float:
	return Hands.play(layer, old, now, a, b, tap)


# 三维版返回定位音池；二维版没有三维座位，保持空值。
func spatial_audio() -> Node:
	return null


# 三维版用真实点棒抛向场风盘；二维版由 riichi_ui 画飞行中的点棒。
func uses_3d() -> bool:
	return false


# 对手道具在左上角的文字条：三维版把双方道具都摆到桌上，不再画这条文字。
func shows_opponent_items() -> bool:
	return true


# 三维版把道具摆到桌面槽位，按钮按槽位创建；二维版仍用左侧按钮栏。
func item_slots_on_table() -> bool:
	return false


# 点击立直棒不再抛棒；该钩子保留为空，供旧调用点兼容。
func riichi_aimed() -> void:
	pass


# 立直提交那一拍的表现钩子：三维版从底部悬停位置抛出真实点棒。
func riichi_thrown() -> void:
	pass


# 取消宣言时的表现钩子：三维版把还没提交的点棒收回。
func riichi_aborted() -> void:
	pass


func open_round() -> void:
	riichi_armed = false
	meld_pick = {}
	# 重试、下一局或重新开场时收回还没提交的点棒，避免跨局残留。
	riichi_aborted()
	if riichi_ui != null:
		riichi_ui.reset_all()
	notice_text = ""
	notice_ms = 0
	game = duel.current
	if not turn_timer.is_stopped():
		turn_timer.stop()
		# 唤醒旧局，让下方 current != game 检查立即结束旧回合。
		turn_timer.timeout.emit()
	selection_started_ms = Time.get_ticks_msec()
	if playtest != null:
		playtest.begin_round(duel, selection_started_ms)
	# 封存阶段先让对手完成封存（actor 此时为 -1），之后才轮到庄家摸牌。
	var guard := 0
	while guard < 12 and game.phase != Round.Phase.END:
		var need_ai: bool = game.actor == 1 or (game.phase == Round.Phase.SELECT and game.view(1).can_select)
		if not need_ai:
			break
		Opponent.play(game)
		guard += 1
	game.act(0, &"sort")
	refresh()
	play_hands({}, pieces, {}, game.view(0))
	opening_audio()
	if sfx != null:
		sfx.restore_music()


## 开局音效：二维版立即打牌墙声；三维版由起牌批次在动作时刻播放。
func opening_audio() -> void:
	if sfx != null:
		sfx.play("wall")


# 只传表演提示，不把对手的牌或听牌结果交给画面。
func opponent_thinks(_gesture: StringName, _seconds: float) -> void:
	pass


# id 可能是牌编号（int）或道具键（StringName），不要写成 `id := -1`（会被推断成 int，道具点击会失败）。
func submit(action: StringName, id = -1) -> void:
	var before := game.view(0)
	var old := pieces
	if not game.act(0, action, id):
		return
	riichi_armed = false
	meld_pick = {}
	if action == &"riichi":
		# 立直成立的同一拍开始抛棒：二维由常驻层飞出，三维交接给真实点棒。
		if riichi_ui != null:
			riichi_ui.begin_throw()
		riichi_thrown()
	if action == &"confirm" and playtest != null:
		playtest.note_selection(Time.get_ticks_msec() - selection_started_ms)
	refresh()
	var current := game
	var own := current.view(0)
	play_cues(before, own)
	if sfx != null:
		if action == &"toggle":
			sfx.play("tile_select")
		elif action == &"item":
			sfx.play("item")
	var delay := play_hands(old, pieces, before, own, id if action == &"toggle" else -1)
	# 对手行动与自动动作交替推进，直到重新轮到玩家或小局结束。
	var steps := 0
	while steps < 128:
		steps += 1
		var forced := _forced_action(own) if auto_actions else &""
		if forced != &"":
			# 先让牌桌动画走完，玩家才看得见对手打了什么、自己摸了什么。
			turn_timer.start(AUTO_WAIT)
			await turn_timer.timeout
			if current != game or current.phase == Round.Phase.END:
				return
			own = current.view(0)
			if _forced_action(own) != forced:
				continue
			old = pieces
			before = own
			if not current.act(0, forced, own.drawn if forced == &"discard" else -1):
				return
			refresh()
			own = current.view(0)
			play_cues(before, own)
			delay = play_hands(old, pieces, before, own)
		elif own.actor == 1 and own.phase != Round.Phase.END:
			var plan := Opponent.decide(current.view(1))
			var wait := maxf(delay,plan.seconds)
			opponent_thinks(plan.gesture,wait)
			turn_timer.start(wait)
			await turn_timer.timeout
			if current != game or current.actor != 1 or current.phase != own.phase:
				return
			old = pieces
			before = own
			if not current.act(1,plan.action,plan.id):
				push_error("对手动作未通过规则检查")
				return
			var after_ai := current.view(0)
			refresh()
			own = after_ai
			play_cues(before, own)
			delay = play_hands(old, pieces, before, own)
		else:
			return


## 不需要选择、但回合必须推进的动作：无吃碰杠和机会时过牌，立直后摸切。
## 只读取本人视图；有空动作时返回空串，界面照常显示按钮。
func _forced_action(v: Dictionary) -> StringName:
	if not v.offer.has("action") and v.options.is_empty():
		if v.can_pass:
			return &"pass"
		if v.can_discard and v.riichi[0] and v.drawn >= 0:
			return &"discard"
	return &""


## 按前后视图差异播放事件音；最后四张的摸牌声略抬高，呼应规划中的紧张感要求。
## 座位音只作为定位提示，二维牌桌没有定位池时自动回落到普通播放池。
func play_cues(before: Dictionary, after: Dictionary) -> void:
	if sfx == null:
		return
	for cue in Sfx.cues(before, after):
		var key: String = cue.key
		var seat: int = int(cue.get("seat", -1))
		if key == "life_down":
			play_life_down(seat)
			continue
		if key == "meld" or key == "kan":
			sfx.play_call(String(cue.get("call", "kan" if key == "kan" else "pon")), 0.0, seat)
			continue
		if key == "riichi":
			# 点棒落桌照常发声，再叠一句立直宣言；立直后背景音乐切换为指定曲目。
			sfx.play("riichi", 0.0, 1.0, seat)
			sfx.play_call("rich", 0.0, seat)
			sfx.riichi_music()
			continue
		if key == "win":
			sfx.play_call(String(cue.get("call", "ron")), 0.0, seat)
			continue
		var offset := 0.0
		var pitch := 1.0
		if key == "tile_draw" and int(after.get("remaining", 36)) <= 4:
			offset = 4.0
			pitch = 1.06
		play_tile_sound(key, offset, pitch, seat)


func play_tile_sound(key: String, offset: float, pitch: float, seat := -1) -> void:
	sfx.play(key, offset, pitch, seat)


func play_life_down(seat := -1) -> void:
	sfx.play("life_down", 0.0, 1.0, seat)


func style(color: Color, radius := 6, depth := 0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(radius)
	box.border_width_bottom = depth
	box.border_color = color.darkened(0.36)
	return box


func panel(rect: Rect2, color: Color, radius := 6) -> void:
	var node := Panel.new()
	node.position = rect.position
	node.size = rect.size
	node.add_theme_stylebox_override("panel", style(color, radius))
	layer.add_child(node)


func label(value: String, x: int, y: int, w: int, px := 18, color := TEXT, h := -1) -> Label:
	var node := Label.new()
	node.position = Vector2(x, y)
	node.size = Vector2(w, h if h > 0 else px + 12)
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	node.text = value
	node.add_theme_font_size_override("font_size", px)
	node.add_theme_color_override("font_color", color)
	layer.add_child(node)
	return node


func button(value: String, rect: Rect2, callback: Callable, bg: Color, fg: Color, px := 18, depth := 4) -> Button:
	var node := Button.new()
	node.position = rect.position
	node.size = rect.size
	node.text = value
	node.focus_mode = Control.FOCUS_NONE
	node.add_theme_font_size_override("font_size", px)
	node.add_theme_constant_override("line_spacing", 0)
	for state in ["normal", "hover", "pressed", "disabled"]:
		var tint := bg.lightened(0.14) if state == "hover" else bg
		node.add_theme_stylebox_override(state, style(tint, 5, depth))
		var key: String = "font_color" if state == "normal" else "font_" + state + "_color"
		node.add_theme_color_override(key, fg)
	node.disabled = not callback.is_valid()
	if not node.disabled:
		node.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		# 界面点击先出声，再执行回调；静音时 play() 会直接返回。
		node.pressed.connect(func():
			if sfx != null:
				sfx.play("ui_click"))
		node.pressed.connect(callback)
	layer.add_child(node)
	# 入树后再定尺寸：否则尺寸会被默认主题的最小高度（约 31）钳制，紧凑按钮会变高。
	node.size = rect.size
	return node


# 顶栏图标：半透明圆角底 + 自绘线条，悬停变亮，点击与文字按钮同样出声。
func icon(kind: StringName, at: Vector2, tip: String, callback: Callable) -> void:
	var node := IconButton.new()
	node.kind = kind
	node.position = at
	node.size = Vector2(34,34)
	node.focus_mode = Control.FOCUS_NONE
	node.tooltip_text = tip
	node.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	node.add_theme_stylebox_override("normal", style(Color(0.04,0.05,0.04,0.55), 8))
	node.add_theme_stylebox_override("hover", style(Color(0.10,0.12,0.10,0.74), 8))
	node.add_theme_stylebox_override("pressed", style(Color(0.16,0.18,0.14,0.82), 8))
	node.add_theme_stylebox_override("disabled", style(Color(0.04,0.05,0.04,0.30), 8))
	node.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	node.pressed.connect(func():
		if sfx != null:
			sfx.play("ui_click"))
	node.pressed.connect(callback)
	layer.add_child(node)
	node.size = Vector2(34,34)


# size_override / rotation 只给牌河使用（普通牌 36×56；横置牌传入 size 36×56 与 rotation 90，
# 节点绕中心旋转，调用方用 x、y 描述旋转后的视觉包围盒）。
func tile(id: int, x: int, y: int, small := true, callback := Callable(), marked := false, narrow := false, size_override := Vector2.ZERO, rotation := 0.0) -> void:
	var face := Tiles.face(id)
	var fg := Color("203858")
	if face.ends_with("索") or face == "发":
		fg = Color("116049")
	if Tiles.red(id) or face.ends_with("万") or face == "中":
		fg = RED
	var value := face if face.length() == 1 else face[0] + "\n" + face[1]
	var size_px := Vector2(40, 62) if small else Vector2(60, 94)
	if narrow:
		size_px.x = 32
	if size_override != Vector2.ZERO:
		size_px = size_override
	var bg := Color("f5edda")
	if marked:
		y -= 16
		bg = Color("efac83")
		label("封", x, y - 33, 60, 16, GOLD)
	var node := button(value, Rect2(Vector2(x, y), size_px), callback, bg, fg, 16 if small else 26)
	node.tooltip_text = ("赤" if Tiles.red(id) else "") + face
	if rotation != 0.0:
		node.pivot_offset = size_px * 0.5
		node.rotation_degrees = rotation
	pieces[id] = node


# view 里的横置表：缺字段/空数组时容错为空（旧规则或测试构造的 view 仍可绘制）。
func river_sideways(v: Dictionary, seat: int) -> Array:
	var all = v.get("sideways", [])
	if typeof(all) == TYPE_ARRAY and all.size() > seat and typeof(all[seat]) == TYPE_ARRAY:
		return all[seat]
	return []


# 牌河：普通牌 36×56；横置牌视觉 56×36。普通步进 40、横置步进 60；单行宽 460，
# 当前行已有牌且放不下（cx + 步进 > 起点 + 460）时换行（行距 68，两行 y=242..298、310..366）。
# 最新舍牌橙框：普通 (tx-2, ty-3, 40, 62)，横置 (cx-2, ty+7, 60, 42)，均留 2~3px 且不压邻牌。
# 横置牌节点放在 (cx+10, ty)，36×56 绕中心旋转 90° → 视觉包围盒 (cx, ty+10, 56, 36)，与普通牌垂直居中。
func river(cards: Array, x: int, title: String, latest: int, sideways := []) -> void:
	label("%s   /   %d" % [title, cards.size()], x, RIVER_TITLE_Y, 392, 17, MUTED)
	var cx: int = x
	var cy: int = RIVER_TOP
	for i in cards.size():
		var id: int = cards[i]
		var rotated: bool = id in sideways
		var step: int = RIVER_SIDE_STEP if rotated else RIVER_STEP
		if cx > x and cx + step > x + RIVER_LINE:
			cx = x
			cy += RIVER_ROW
		if id == latest and use_river_frame():
			if rotated:
				panel(Rect2(cx - 2, cy + 7, RIVER_SIDE_W + 4, RIVER_W + 6), Color("ef8a46"))
			else:
				panel(Rect2(cx - 2, cy - 3, RIVER_W + 4, RIVER_H + 6), Color("ef8a46"))
		if rotated:
			tile(id, cx + (RIVER_SIDE_W - RIVER_W) / 2, cy, true, Callable(), false, false, Vector2(RIVER_W, RIVER_H), 90.0)
		else:
			tile(id, cx, cy, true, Callable(), false, false, Vector2(RIVER_W, RIVER_H))
		cx += step


func use_river_frame() -> bool:
	return true


func faces(ids: Array) -> String:
	var names := PackedStringArray()
	for id in ids:
		names.append(("赤" if Tiles.red(id) else "") + Tiles.face(id))
	return " ".join(names)


func show_melds(groups: Array, x: int, y: int) -> void:
	for i in groups.size():
		var meld: Dictionary = groups[i]
		var pos: int = x - i * 152
		panel(Rect2(pos, y, 149, 34), INK)
		label(NAMES[meld.action], pos, y + 3, 34, 13, GOLD)
		for j in meld.tiles.size():
			var id: int = meld.tiles[j]
			var bg := GOLD if id == meld.get("claimed", -1) else Color("f5edda")
			pieces[id] = button(Tiles.face(id), Rect2(pos + 35 + j * 28, y + 2, 26, 29),
				Callable(), bg, RED if Tiles.red(id) else INK, 12)


func show_options(options: Array, offer: Dictionary = {}) -> void:
	# 和牌与吃、碰、杠收进同一排，固定按和牌→吃→碰→杠排列，统一贴在右下角。
	var keys := []
	for key in [&"chi", &"pon", &"kan"]:
		for choice in options:
			var mapped: StringName = &"kan" if choice.action in [&"kan", &"ankan", &"kakan"] else choice.action
			if mapped == key:
				keys.append(key)
				break
	var gap := 6
	var width := 96 if keys.size() <= 2 else 72
	var win_width := 152
	var total := keys.size() * width + maxi(0, keys.size() - 1) * gap
	if offer.has("action"):
		total += win_width + (gap if total > 0 else 0)
	var x := 1238 - total
	if offer.has("action"):
		button(WINS[offer.action] + "  ·  %d 番" % offer.han, Rect2(x, 588, win_width, 38),
			submit.bind(offer.action, -1), RED, TEXT, 18)
		x += win_width + gap
	for key in keys:
		var armed: bool = meld_pick.get("action", &"") == key
		var title: String = "杠" if key == &"kan" else NAMES[key]
		if armed:
			title += "  %d/%d" % [meld_pick.ids.size(), meld_pick.need]
		button(title, Rect2(x, 588, width, 38), arm_meld.bind(key),
			GOLD if armed else JADE, INK if armed else GOLD, 16)
		x += width + gap
	if not meld_pick.is_empty():
		label("点击 %d 张手牌完成%s" % [meld_pick.need, "杠" if meld_pick.action == &"kan" else NAMES[meld_pick.action]], 700, 598, 300, 16, GOLD)


## 点鸣牌按钮：同一按钮再点一次取消，避免误入选择状态后无法退出。
func arm_meld(key: StringName) -> void:
	var group := _meld_group(key)
	if group.is_empty():
		meld_pick = {}
		refresh()
		return
	if meld_pick.get("action", &"") == key:
		meld_pick = {}
		refresh()
		return
	meld_pick = {"action": key, "need": game.view(0).options[group[0]].use.size(), "ids": [], "group": group}
	if sfx != null:
		sfx.play("tile_select", -2.0)
	refresh()


## 每次刷新按当前选项重算，牌局推进后旧索引不会残留。
func _meld_group(key: StringName) -> Array:
	var group := []
	if game == null:
		return group
	var options: Array = game.view(0).options
	for i in options.size():
		var action: StringName = options[i].action
		if key == &"kan":
			if action in [&"kan", &"ankan", &"kakan"]:
				group.append(i)
		elif action == key:
			group.append(i)
	return group


func _meld_accepts(id: int, group: Array) -> bool:
	var options: Array = game.view(0).options
	for index in group:
		if index < options.size() and id in options[index].use:
			return true
	return false


## 点手牌：选中或取消，选满后按组合匹配选项并提交；不匹配就清空重选。
func pick_meld_tile(id: int) -> void:
	if meld_pick.is_empty():
		return
	var ids: Array = meld_pick.ids
	if id in ids:
		ids.erase(id)
		refresh()
		return
	var group := _meld_group(meld_pick.action)
	if group.is_empty():
		meld_pick = {}
		refresh()
		return
	meld_pick.group = group
	if not _meld_accepts(id, group):
		return
	ids.append(id)
	if sfx != null:
		sfx.play("tile_select", -2.0)
	if ids.size() < meld_pick.need:
		refresh()
		return
	var want := ids.duplicate()
	want.sort()
	var action: StringName = meld_pick.action
	for index in group:
		var use: Array = game.view(0).options[index].use.duplicate()
		use.sort()
		if use == want:
			meld_pick = {}
			# “杠”按钮只是统一入口，必须提交匹配选项的真实动作（明杠/暗杠/加杠）。
			submit(game.view(0).options[index].action, index)
			return
	meld_pick.ids = []
	notice_text = "这几张牌不能组成" + ("杠" if action == &"kan" else NAMES[action])
	notice_ms = Time.get_ticks_msec()
	refresh()


func cancel_meld_pick() -> void:
	if meld_pick.is_empty():
		return
	meld_pick = {}
	refresh()


## 点击立直棒：只进入待宣言，棒留在底部蓄势，不抛出、不改规则。
## 未点棒时点候选牌只是默听（普通舍牌），不会自动立直。
func arm_riichi() -> void:
	if riichi_armed:
		return
	var v := game.view(0)
	if not v.may_declare or not v.can_discard:
		return
	if not v.hand.any(func(id): return game.can_declare(0, id)):
		return
	riichi_armed = true
	if sfx != null:
		sfx.play("tile_select", -2.0)
	if riichi_ui != null:
		riichi_ui.set_armed(true)
	refresh()


## 右键/Esc：只取消待宣言，棒从蓄势落回悬停位置，仍可再次点击。
func cancel_riichi(quiet := false) -> void:
	if not riichi_armed:
		return
	riichi_armed = false
	if riichi_ui != null:
		riichi_ui.set_armed(false)
	if not quiet:
		refresh()


## 点棒后点非黄光牌：撤掉宣言、棒缩回屏幕下方，再按普通舍牌打出。
func discard_canceling(id: int) -> void:
	riichi_armed = false
	if riichi_ui != null:
		riichi_ui.retract_down()
	riichi_aborted()
	submit(&"discard", id)


func rules_dialog() -> void:
	var dialog := AcceptDialog.new()
	dialog.title = "规则与役种"
	dialog.dialog_text = "1 番　立直、一发、门前清自摸和、断幺九、役牌、平和、一杯口\n　　　海底摸月、河底捞鱼、岭上开花、抢杠\n2 番　七对子、对对和、三暗刻、三色同顺、一气通贯、三色同刻、三杠子\n　　　小三元、混老头、混全带幺九（副露 1 番）\n3 番　二杯口、纯全带幺九（副露 2 番）\n混一色 3 番、清一色 6 番，副露各减 1 番。\n役满　国士无双、四暗刻、大三元、小四喜、大四喜\n　　　字一色、清老头、绿一色、九莲宝灯、四杠子\n\n符数：底符 20，门清荣和 +10、自摸 +2，役牌雀头、嵌张、边张、单骑各 +2，\n刻子按明暗与幺九累加，平和自摸 20 符、平和荣和 30 符。\n点数：基本点 = 符 × 2^(2+番)，满贯 2000、跳满 3000、倍满 4000、\n三倍满 6000、役满 8000。庄家荣和 ×6、闲家荣和 ×4，自摸由对手付 ×2。\n宝牌、赤五和里宝牌不能单独成役。振听时仍可自摸。\n立直押 100cc，立直后只能摸切、和牌或进行符合限制的暗杠。"
	dialog.dialog_text += "\n双立直 2 番：本人首次舍牌宣告，之前双方均未吃、碰、杠。\n不叠加普通立直，同样押 100cc。"
	dialog.dialog_text += "\n立直宣言牌横放在牌河；若宣言牌被吃、碰、明杠，本人下一张舍牌也横放。"
	dialog.dialog_text += "\n\n满血 2000cc，每 1000 点伤害抽 100cc；倍满以上最多抽到剩 100cc。\n和牌者收回全部立直注，生命最多回到 2000cc。\n流局时独自未听扣 200cc，双方未听各扣 100cc，立直注留到下一局。\n生命归零即出局，双方同时归零则重赛。"
	dialog.dialog_text += "\n\n道具规则\n开局双方各补 2 件；每种最多 2 件、每方最多 6 件；已有道具与生效护身符带入下一局。道具公开，查看结果仅使用者可见。\n正常摸牌后、出牌前可用 1 件；立直后不可主动使用；和牌优先于道具；杠后补摸、吃碰杠后本次出牌不能用。\n老花镜：查看对手手牌，持续到本次出牌结束。\n铜镜：查看常规牌墙顶 2 张。\n收音机：得知对手当前向听数。\n磁铁：从对手随机夺取 1 件（受双方上限限制）；护身符：抵消本局下一次和牌伤害 300cc 后消失，不叠加；绷带：恢复 200cc 生命，不超过 2000cc。"
	dialog.dialog_text += "\n\n当前种子：%d（第 %d 局）" % [duel.round_seed, duel.number]
	dialog.ok_button_text = "知道了"
	dialog.process_mode = Node.PROCESS_MODE_ALWAYS
	# 从设置里打开时弹窗挂在暂停窗之下：暂停中也能读、也能关。
	(pause_dialog if pause_dialog != null else self).add_child(dialog)
	dialog.visibility_changed.connect(func():
		if not dialog.visible:
			dialog.queue_free())
	dialog.popup_centered()


func report_dialog() -> void:
	var body := "本次种子：%d（当前第 %d 局）" % [duel.round_seed, duel.number]
	if playtest != null:
		# report_text() 自带标题行“试玩记录”，这里去掉以免与对话框标题重复（report_text 本身保持不变）。
		var report_lines := playtest.report_text().split("\n")
		if not report_lines.is_empty() and report_lines[0].strip_edges() == "试玩记录":
			report_lines.remove_at(0)
		body += "\n\n" + "\n".join(report_lines).strip_edges()
	else:
		body += "\n\n试玩记录未启用（测试模式）"
	var dialog := AcceptDialog.new()
	dialog.title = "试玩记录"
	dialog.dialog_text = body
	dialog.ok_button_text = "关闭"
	dialog.dialog_autowrap = true
	dialog.min_size = Vector2i(660, 0)
	dialog.process_mode = Node.PROCESS_MODE_ALWAYS
	(pause_dialog if pause_dialog != null else self).add_child(dialog)
	dialog.visibility_changed.connect(func():
		if not dialog.visible:
			dialog.queue_free())
	dialog.popup_centered()


func show_win(r: Dictionary) -> void:
	var winner := "我方" if r.winner == 0 else "对手"
	var total := "役满" if r.yakuman else "%d 番 %d 符" % [r.han, int(r.get("fu", 0))]
	if r.has("points"):
		total += " %d 点" % r.points
	var names := PackedStringArray()
	for name in r.yaku:
		names.append(name if r.yakuman else "%s %d" % [name, r.yaku[name]])
	label("%s  ·  %s    %s     /     %s" % [winner, WINS[r.action], faces([r.tile]), total],
		286, 197, 900, 25, GOLD)
	label("    ".join(names), 286, 240, 900, 18)
	var ids: Array = r.hand.duplicate()
	ids.erase(r.tile)
	ids.sort()
	var left: int = 625 - 22 * (ids.size() + 1)
	for i in ids.size():
		tile(ids[i], left + i * 44, 282)
	tile(r.tile, left + ids.size() * 44 + 12, 282)
	var bonus := "宝牌 %d    赤五 %d    里宝牌 %d" % [r.dora, r.red, r.ura]
	if not r.ura_indicators.is_empty():
		for i in r.ura_indicators.size():
			tile(r.ura_indicators[i], 983 + 44 * i, 282)
		label("里指示", 983, 354, 200, 15, GOLD)
	label(bonus, 286, 354, 670, 16, MUTED)


func life_bar(value: int, x: int, y: int) -> void:
	var color := Color("ee8267") if value <= 300 else GOLD
	var filled := ceili(clampf(value,0,2000) / 100.0)
	for i in 20:
		panel(Rect2(x + 10 * i, y, 8, 6), color if i < filled else INK, 2)


func show_settlement(v: Dictionary) -> void:
	var s: Dictionary = v.settlement
	var more: bool = s.outcome == &"continue"
	var title := "荒牌流局" if v.result.is_empty() else ("我方和牌" if v.result.winner == 0 else "对手和牌")
	var note := "连庄" if s.next_dealer == v.dealer else "接庄"
	note = ("我方" if s.next_dealer == 0 else "对手") + note
	if not more:
		title = {&"win": "本场胜利", &"loss": "本场落败", &"tie": "双方平局"}[s.outcome]
		note = "双方生命归零" if s.outcome == &"tie" else "共 %d 局" % duel.number
	label(title, 25, 619, 234, 26, Color("ff9976") if s.outcome == &"loss" else GOLD)
	label(note, 25, 661, 234, 16, MUTED)
	for seat in 2:
		var name_text := "我方" if seat == 0 else "对手"
		var delta := "%d → %d" % [s.before[seat], s.after[seat]]
		var detail := ""
		var detail_px := 16
		if v.result.is_empty():
			detail = "听牌" if v.tenpai[seat] else "未听"
		elif seat == v.result.winner:
			detail = "回收立直注 %dcc" % s.paid
			if s.paid > s.recovered:
				detail += "（溢出 %d）" % (s.paid - s.recovered)
		else:
			# 有效伤害取 settlement.damage（已扣除护身符）；result.damage 是原始伤害，不再重复扣减。
			var raw: int = int(s.get("raw_damage", v.result.damage))
			var effective: int = int(s.get("damage", v.result.damage))
			detail = "受到 %d cc 伤害" % effective
			if s.get("guard_used", false) == true:
				# 抵消数按实际生效值写，最多 300cc。
				var offset: int = mini(300, raw - effective)
				detail = "受到 %d cc（护身符抵消 %d，原 %d）" % [effective, offset, raw]
				detail_px = 14
		var x: int = 253 + seat * 270
		label(name_text + "   " + delta, x, 620, 270, 22, TEXT)
		label(detail, x, 661, 270, detail_px, MUTED)
	label("立直注", 792, 620, 160, 17, MUTED)
	var pot := "留存 %dcc" % (v.pool * 100) if more else "重开清零"
	label(pot if v.result.is_empty() else "已清空", 792, 657, 160, 17, GOLD)
	if more:
		button("下一局", Rect2(972, 624, 226, 60), advance, GOLD, INK, 20)
	else:
		button("平局重赛" if s.outcome == &"tie" else "再来一场",
			Rect2(972, 624, 226, 60), func(): start(randi()), GOLD, INK, 20)
	# 整场结束或中途想放弃时都能回到开始菜单；本场进度不保存。
	button("返回开始菜单", Rect2(972, 688, 226, 28), leave_to_menu, JADE, TEXT, 13)


func draw_surface() -> void:
	panel(Rect2(24, 78, 1232, 528), Color("102f2e"), 20)
	panel(Rect2(32, 86, 1216, 512), Color("163c38"), 16)


func draw_board(v: Dictionary) -> void:
	draw_surface()
	# 顶栏只留右上角三个图标；场次、立直注、牌墙集中到左下角，牌桌上不再压字。
	if v.phase != Round.Phase.END:
		icon(&"retry", Vector2(1146,10), "同局重试", retry)
		icon(&"restart", Vector2(1188,10), "重新开始整场", confirm_restart)
	icon(&"settings", Vector2(1230,10), "设置（Esc）", settings_dialog)
	if v.phase != Round.Phase.END:
		var info := label("东场  第 %d 局   ·   立直注 %dcc   ·   牌墙 %d" % [duel.number, v.pool * 100, v.remaining],
			18, 664, 360, 13, Color("ff9976") if v.remaining <= 4 else MUTED)
		info.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT

	var status := []
	for seat in 2:
		var state := "宣告中" if v.declaring == seat else ("立直" if v.riichi[seat] else "")
		if v.double_riichi[seat]:
			state = "双立直"
		status.append("%s  %dcc  %s" % ["东" if v.dealer == seat else "南", v.life[seat], state])
	# 左上空区自上而下：对手状态(102..131) → 血条(136..142) → 已封存(142..160) → 对手道具栏(164..188) → 分隔线(188)。
	label(status[1], 48, 102, 212, 17, GOLD)
	preload("res://blood_jar.gd").mount(layer, 1, v.life[1])
	life_bar(v.life[1], 70, 136)
	label("已封存  %d 张" % v.other_sealed, 64, 142, 174, 13, MUTED, 18)
	var glimpse: Dictionary = v.get("glimpse", {})
	if not glimpse.is_empty() and int(glimpse.get("seat", -1)) == 1:
		# 老花镜：对手暗牌改为明牌（沿用对手手牌区，窄牌面，持续到本次出牌结束）。
		var known: Array = glimpse.get("hand", [])
		for i in known.size():
			tile(known[i], 576 - known.size() * 18 + i * 36, 86, true, Callable(), false, true)
		label("老花镜", 310, 148, 100, 14, GOLD)
	else:
		var hidden_count: int = 0 if not v.result.is_empty() and v.result.winner == 1 else v.other_count
		for i in hidden_count:
			var x: int = 576 - v.other_count * 19 + i * 38
			panel(Rect2(x, 96, 35, 45), Color("ac7448"), 4)
			pieces["back%d" % i] = layer.get_child(-1)
			panel(Rect2(x + 3, 99, 29, 37), Color("794532"), 3)
			layer.get_child(-1).reparent(pieces["back%d" % i])
	# 副露锚点右移到 758：对手 4 组副露时最左一组落在 x302..451，不压左侧道具栏（x80..300）。
	show_melds(v.melds[1], 758, 148)
	for seat in 2:
		if v.riichi[seat] and v.result.is_empty():
			var y := 414 if seat == 0 else 161
			var sx := 548 if seat == 0 else 911
			panel(Rect2(sx, y, 66, 9), TEXT)
			pieces["stick%d" % seat] = layer.get_child(-1)
			panel(Rect2(sx + 30, y + 1, 7, 7), RED)
			layer.get_child(-1).reparent(pieces["stick%d" % seat])
	label("宝牌指示", 873, 104, 96, 16, GOLD)
	if v.indicator < 0:
		panel(Rect2(1134, 105, 40, 62), INK)
		label("？", 1134, 119, 40, 18, MUTED)
	else:
		for i in v.indicators.size():
			tile(v.indicators[i], 983 + 44 * i, 105)
	panel(Rect2(72, 188, 1136, 1), Color("396058"))
	panel(Rect2(72, 397, 1136, 1), Color("396058"))
	if not v.result.is_empty():
		show_melds(v.melds[0], 1076, 401)
	label("我的封存", 80, 226, 196, 17, GOLD)
	for i in 4:
		var x := 88 + 46 * i
		if i < v.sealed.size():
			tile(v.sealed[i], x, 268)
		else:
			panel(Rect2(x, 268, 40, 62), INK)
	if v.can_select:
		# 不再单独摆保留预览牌排，只保留已选计数。
		label("已选", 1050, 235, 130, 17, MUTED)
		label("%d / 4" % v.marked.size(), 1050, 270, 130, 31, GOLD)
	else:
		if v.result.is_empty():
			river(v.rivers[0], RIVER_OWN_X, "我的牌河", v.last_discard, river_sideways(v, 0))
			river(v.rivers[1], RIVER_OPP_X, "对手牌河", v.last_discard, river_sideways(v, 1))
		show_melds(v.melds[0], 1076, 401)
	label(status[0], 64, 348, 220, 17, GOLD)
	preload("res://blood_jar.gd").mount(layer, 0, v.life[0])
	life_bar(v.life[0], 91, 381)


func draw_hand_tile(v: Dictionary, id: int, x: int, callback: Callable, candidate: bool, picked := false, lift := 0.0) -> void:
	if id == v.drawn:
		label("岭上" if v.rinshan else "摸", x, 436, 60, 16, GOLD)
	# 鸣牌候选牌先轻抬一档，已选中的再抬高一些，与封存选牌区分且不加「封」字。
	tile(id, x, 465 - (16 if picked else int(lift)), false, callback, id in v.marked)
	# 黄光由常驻的 riichi_ui 按 meta 绘制，layer 重建后自然跟随。
	if pieces.has(id):
		pieces[id].set_meta("riichi_candidate", candidate)
	if (id >> 2) in v.blocked:
		label("禁打", x, 560, 60, 12, GOLD, 17)


func bottom_hint(value: String, x: int, y: int, w: int, px: int, color: Color) -> void:
	# 立直棒悬停或蓄势时让出底部居中区域，不压棒也不重复引导。
	if bottom_hints and not (riichi_ui != null and riichi_ui.phase in ["offer", "armed"]):
		label(value, x, y, w, px, color)


func refresh() -> void:
	pieces = {}
	if layer:
		layer.get_parent().remove_child(layer)
		layer.queue_free()
	layer = Control.new()
	layer.size = Vector2(1280, 720)
	ui_root().add_child(layer)
	var v := game.view(0)
	# 每次刷新按当前选项重算鸣牌分组；牌局推进导致选项消失时自动退出选择状态。
	if not meld_pick.is_empty():
		var group := _meld_group(meld_pick.action)
		if group.is_empty():
			meld_pick = {}
		else:
			meld_pick.group = group
	# 自动动作由 submit 的循环执行，这里同步收起多余的按钮与可点牌，避免玩家重复确认。
	var forced := _forced_action(v) if auto_actions else &""
	if sfx != null:
		sfx.ambient_on()
		# 任一方立直时压低环境声，让牌声与点棒更突出。
		sfx.set_ducked(bool(v.riichi[0]) or bool(v.riichi[1]))
		# 和牌结算：背景音乐从这一拍开始渐渐消失，下一局开局再接着播。
		if not v.settlement.is_empty():
			sfx.settle_music()
	draw_board(v)
	var candidates := []
	var can_arm: bool = v.may_declare and v.can_discard and forced == &""
	if can_arm:
		candidates = v.hand.filter(func(id): return game.can_declare(0, id))
		can_arm = not candidates.is_empty()
	# 资格消失（提交、换巡、流局、重开）时收起宣言状态，避免残留黄光或点棒。
	if not can_arm and riichi_armed:
		cancel_riichi(true)
	var gap := 24 if v.drawn >= 0 else 0
	var discards := {}
	var left: int = 640 - v.hand.size() * 34 - gap / 2
	for i in v.hand.size():
		var id: int = v.hand[i]
		var callback := Callable()
		if not meld_pick.is_empty():
			# 鸣牌选择期间，候选牌只用于凑组合，不再触发舍牌。
			if id in meld_pick.get("ids", []) or _meld_accepts(id, meld_pick.group):
				callback = pick_meld_tile.bind(id)
		elif v.can_select and (not v.can_confirm or id in v.marked):
			callback = submit.bind(&"toggle", id)
		elif id in candidates:
			# 已点棒：点黄光牌立即立直舍出；未点棒：默认听，按普通舍牌处理。
			callback = submit.bind(&"riichi", id) if riichi_armed else submit.bind(&"discard", id)
		elif v.can_discard and forced == &"" and (id >> 2) not in v.blocked and (not v.riichi[0] or id == v.drawn):
			callback = discard_canceling.bind(id) if riichi_armed else submit.bind(&"discard", id)
		var x: int = left + i * 68 + 4 + (gap if id == v.drawn else 0)
		if v.result.is_empty() or v.result.winner != 0:
			var picking: bool = not meld_pick.is_empty()
			var reachable: bool = picking and _meld_accepts(id, meld_pick.get("group", []))
			draw_hand_tile(v, id, x, callback, id in candidates, id in meld_pick.get("ids", []), 6.0 if reachable else 0.0)
		if v.can_discard and callback.is_valid():
			discards[id] = pieces[id]
	if v.phase == Round.Phase.END:
		if playtest != null:
			playtest.note_round_end(duel, Time.get_ticks_msec())
		notice_text = ""
		notice_ms = 0
		if not v.result.is_empty():
			show_win(v.result)
		show_settlement(v)
		ItemsUI.bars(self, v)
		if riichi_ui != null:
			riichi_ui.sync(false, false)
			riichi_ui.move_to_front()
		return
	# 开局教学改由独立教学关承担，对局内不再弹出首局引导条。
	if guide_enabled and (v.can_select or v.can_discard or v.can_pass):
		var guide := preload("res://table_guide.gd").new()
		layer.add_child(guide)
		guide.setup(v, discards, -1)
	# 道具栏与情报条：旧无道具模式（items_enabled=false）不显示，布局与旧测试保持不变。
	ItemsUI.bars(self, v)
	var fresh_notice := ""
	if notice_text != "" and Time.get_ticks_msec() - notice_ms < NOTICE_MS:
		fresh_notice = notice_text
	ItemsUI.intel(self, v, fresh_notice)
	# 宣言待机时锁住道具：避免使用道具改变手牌或候选，取消后自动恢复。
	if riichi_armed:
		for node in layer.get_children():
			if node is Button and node.has_meta("item_key"):
				node.disabled = true
	if v.offer.has("reason"):
		label(v.offer.reason + "，不能和牌", 180, 405, 370, 17, GOLD)
	elif not v.offer.has("action"):
		var reasons := game.furiten(0)
		if not reasons.is_empty():
			label("、".join(reasons) + " · 仅可自摸", 180, 405, 370, 16, GOLD)
	if riichi_ui != null:
		riichi_ui.sync(can_arm, riichi_armed)
		riichi_ui.move_to_front()
	# 自摸、荣和与吃碰杠共用右下操作区；没有鸣牌选项时也要画和牌按钮。
	if v.offer.has("action") or not v.options.is_empty():
		show_options(v.options, v.offer)
	if v.can_select:
		bottom_hint("从 17 张中封存 4 张", 50, 626, 316, 24, GOLD)
		bottom_hint("点击标记，再点取消。确认后本局无法取回。", 354, 631, 500, 17, MUTED)
		var confirm := submit.bind(&"confirm", -1) if v.can_confirm else Callable()
		button("确认封存", Rect2(972, 624, 226, 56), confirm,
			GOLD if v.can_confirm else JADE, INK if v.can_confirm else MUTED, 20)
	elif v.can_pass:
		if v.phase == Round.Phase.KAN_RESPONSE:
			bottom_hint("对手准备加杠  ·  " + faces([v.pending_tile]), 48, 633, 406, 21, GOLD)
			if forced == &"pass":
				bottom_hint("无抢杠机会，自动过牌", 440, 636, 540, 17, MUTED)
			else:
				bottom_hint("过牌后对手完成加杠并补摸", 440, 636, 540, 17, MUTED)
				button("过 · 允许加杠", Rect2(1030, 630, 208, 56), submit.bind(&"pass", -1), GOLD, INK)
		else:
			bottom_hint("对手打出  ·  " + faces([v.last_discard]), 24, 636, 260, 20, GOLD)
			if v.options.is_empty():
				if forced == &"pass":
					bottom_hint("末巡，自动过牌后流局" if v.remaining == 0 else "无吃碰杠和机会，自动过牌",
						370, 638, 540, 17, MUTED)
				else:
					bottom_hint("末巡，过牌后流局" if v.remaining == 0 else "过牌后自动摸牌",
						370, 638, 540, 17, MUTED)
			if forced == &"":
				button("过 · 流局" if v.remaining == 0 else "过 · 摸牌",
					Rect2(1030, 630, 208, 56), submit.bind(&"pass", -1), GOLD, INK, 20)
	elif v.can_discard:
		if not v.options.is_empty():
			bottom_hint("可暗杠，或点击新摸的牌摸切" if v.riichi[0] else "可开杠，或点击手牌舍出", 24, 640, 300, 18, GOLD)
		elif v.drawn < 0:
			bottom_hint("吃碰后直接出牌，本巡不能换打同牌或替代牌", 100, 631, 1080, 21, GOLD)
		else:
			bottom_hint("立直中，自动摸切" if forced == &"discard" else ("立直中，点击新摸的牌摸切" if v.riichi[0] else ("最后一摸，点击手牌舍出" if v.remaining == 0 else "轮到你了，点击一张手牌舍出")),
				100, 631, 1080, 22, GOLD)
	else:
		bottom_hint("等待对手响应…" if v.phase != Round.Phase.DISCARD else "对手正在选择舍牌…",
			100, 631, 1080, 22, GOLD)
