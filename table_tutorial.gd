extends Panel

# 首局引导条：只在小局第一局出现，非模态、不拦截牌桌点击，不暂停计时。
# 文案只读取本人视图与牌桌公开状态（choosing/phase），不接触牌墙或对手手牌。
const Round = preload("res://rules/round.gd")
const GOLD := Color("ebc68a")
const TEXT := Color("e8ebdd")
const JADE := Color("204944")
const TITLE := "首局引导"
var message := ""


static func describe(v: Dictionary, armed: bool, phase: int) -> String:
	if v.can_select:
		return "点选 4 张封存：封存牌本局不回牌墙、不入牌河、不计舍牌；选满后点右下「确认封存」。"
	if armed:
		return "立直宣言：立直棒已拿起，点任意发黄光的牌立即立直舍出并抛出点棒；点其它可打牌或右键/Esc 取消，不扣生命。"
	if v.offer.has("action"):
		return "和牌机会出现：先点上方和牌按钮，和牌优先于道具；不想和牌按下方提示操作。"
	if v.can_pass:
		if phase == Round.Phase.KAN_RESPONSE:
			return "对手申请加杠：可抢杠和牌；没有和牌机会时自动过牌，过牌后对手补摸。"
		return "对手舍牌：有吃/碰/杠或和牌机会时按下方按钮；都没有时自动过牌，不用点「过」。"
	if v.can_discard:
		if v.riichi[0]:
			return "立直中：摸到什么就自动摸切；只有可暗杠或自摸、荣和时才会出现按钮。"
		if v.rinshan:
			return "杠后补摸：本次不能换牌、不能使用道具；点这张岭上牌舍出。"
		if v.drawn < 0:
			return "吃碰后直接出牌：本次不能换牌或替代牌，也不能使用道具；点一张手牌舍出。"
		if v.get("item_used", false):
			return "本次已使用道具，本巡不能再换；点一张手牌舍出；听牌时可点下方点棒立直。"
		if v.get("item_window", false):
			return "出牌前可用一件道具。老花镜看手牌、铜镜看牌墙、收音机看向听、磁铁夺道具、护身符抵2伤、绷带回1命。"
		return "轮到你了：点一张手牌舍出；绿色提示给出建议；听牌时可点下方点棒，再点发黄光的牌立直。"
	if v.actor == 1:
		return "对手行动中，请稍候；轮到你时再按提示操作。"
	return "按当前提示操作；可随时点右侧「跳过引导」。"


func setup(text: String, on_skip: Callable) -> void:
	name = "Tutorial"
	message = text
	position = Vector2(80, 580)
	size = Vector2(1150, 24)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.043,0.137,0.133,0.78)
	box.set_corner_radius_all(5)
	box.border_width_left = 1
	box.border_width_top = 1
	box.border_width_right = 1
	box.border_width_bottom = 1
	box.border_color = Color("396058")
	add_theme_stylebox_override("panel", box)
	var title := Label.new()
	title.name = "TutorialTitle"
	title.position = Vector2(8, 0)
	title.size = Vector2(62, 24)
	title.text = TITLE
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 13)
	title.add_theme_color_override("font_color", GOLD)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(title)
	var body := Label.new()
	body.name = "TutorialText"
	body.position = Vector2(74, 0)
	body.size = Vector2(950, 24)
	body.text = text
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	body.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	body.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	body.add_theme_font_size_override("font_size", 13)
	body.add_theme_color_override("font_color", TEXT)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(body)
	var skip := Button.new()
	skip.name = "TutorialSkip"
	skip.text = "跳过引导"
	skip.position = Vector2(1032, 0)
	skip.focus_mode = Control.FOCUS_NONE
	skip.tooltip_text = "关闭首局引导，不改变牌局"
	if on_skip.is_valid():
		skip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		skip.pressed.connect(on_skip)
	else:
		skip.disabled = true
	skip.add_theme_font_size_override("font_size", 12)
	for state in ["normal", "hover", "pressed", "disabled"]:
		var tint := JADE.lightened(0.14) if state == "hover" else JADE
		var button_box := StyleBoxFlat.new()
		button_box.bg_color = tint
		button_box.set_corner_radius_all(5)
		button_box.border_width_bottom = 3
		button_box.border_color = tint.darkened(0.36)
		skip.add_theme_stylebox_override(state, button_box)
		var key: String = "font_color" if state == "normal" else "font_" + state + "_color"
		skip.add_theme_color_override(key, GOLD)
	# 入树后再定尺寸：Button 在入树前设 size 会被主题最小高度（约 31）钳制，导致 24 高按钮溢出引导条。
	add_child(skip)
	skip.size = Vector2(110, 24)
