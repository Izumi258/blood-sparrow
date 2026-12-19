extends RefCounted

# 道具栏、情报条与效果提示：只读 view，不修改对局状态。
# 所有显示内容都来自己方视图（view(0)），对手的私有情报不会出现在牌桌上。
const Items = preload("res://rules/items.gd")
const Tiles = preload("res://rules/tiles.gd")

const GOLD := Color("ebc68a")
const MUTED := Color("9fbeb5")

# 己方道具栏：3×2 紧凑布局，x=80..276，y=398..436（按钮 position.y 均 < 440，不进 playable 区；
# 底边 436 恰好贴在提示行 y=436 上方，分隔线在 y=397）。
const OWN_X := [80, 146, 212]
const OWN_Y := [398, 417]
const OWN_W := 64
const OWN_H := 18
const OWN_PX := 12
const OWN_DEPTH := 1
const OWN_BG := Color("2f6f63")
const OWN_FG := Color("f6e2b3")
const IDLE_BG := Color("173a36")
const IDLE_FG := Color("789a92")

# 对手道具栏：左上空区，只读单行；位于对手暗牌（y96..148）、“已封存”文字（y142..159）与分隔线（y188）之间。
# 实测 Label 入树后高 23px，故 y=162 时占 162..185，底边 ≤186；与下方分隔线（188）不贴。
# 对手 4 组副露时最左一组从 x=302 起（见 table.gd show_melds 锚点 758），不会压到本栏（x80..300）。
const OPP_X := 80
const OPP_Y := 162
const OPP_W := 220
const OPP_PX := 12

# 底部情报条：footer 按钮最高到 y686、多选项按钮最高到 y688/684，故取 y690..718，不与其重叠；
# 同时显示效果提示与已获得情报。
const BAR_X := 80
const BAR_Y := 690
const BAR_W := 1150
const BAR_H := 28
const BAR_PX := 13
const SEP := "　　"


static func _face(id: int) -> String:
	return ("赤" if Tiles.red(id) else "") + Tiles.face(id)


static func _face_list(ids: Array) -> String:
	var names := PackedStringArray()
	for id in ids:
		names.append(_face(int(id)))
	return "、".join(names)


static func _width(table, text: String, px: int) -> float:
	var font: Font = table.get_theme_default_font()
	if font == null:
		return float(text.length() * px)
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x


static func _counts(view: Dictionary, actor: int) -> Array:
	return view.get("items", []) if actor == 0 else view.get("other_items", [])


# 对手道具栏文本：公开库存（种类+数量）与已激活护身符标记；放得下时加“对手 ”前缀。
static func opponent_text(table, v: Dictionary) -> String:
	var counts: Array = v.get("other_items", [])
	var amulets: Array = v.get("amulet", [false, false])
	var parts := PackedStringArray()
	for k in Items.KEYS.size():
		var n: int = int(counts[k]) if k < counts.size() else 0
		var active: bool = Items.KEYS[k] == Items.AMULET and amulets[1] == true
		# 生效护身符在库存用尽（n == 0）后仍要显示；先判生效，再决定是否跳过。
		if n <= 0 and not active:
			continue
		var name: String = Items.short_name(Items.KEYS[k])
		if active:
			name += "生效中"
		if n > 1:
			name += "×%d" % n
		parts.append(name)
	var body := " ".join(parts)
	if body == "":
		body = "无道具"
	var full := "对手 " + body
	if _width(table, full, OPP_PX) <= float(OPP_W - 4):
		return full
	return body


static func _opponent_tip(v: Dictionary) -> String:
	var counts: Array = v.get("other_items", [])
	var amulets: Array = v.get("amulet", [false, false])
	var parts := PackedStringArray()
	for k in Items.KEYS.size():
		var n: int = int(counts[k]) if k < counts.size() else 0
		var active: bool = Items.KEYS[k] == Items.AMULET and amulets[1] == true
		if n <= 0 and not active:
			continue
		var name: String = Items.display(Items.KEYS[k])
		if active:
			name += "（生效中，下次受伤抵消 2 点）"
		if n <= 0:
			parts.append(name)
		else:
			parts.append(name if n == 1 else "%s ×%d" % [name, n])
	if parts.is_empty():
		return "对手暂无道具"
	return "对手持有：" + "、".join(parts)


static func _own_tip(key: StringName, count: int, active: bool, usable: bool) -> String:
	var tip := "%s：%s" % [Items.display(key), Items.hint(key)]
	if count > 0:
		tip += "  持有 %d 件" % count
	if active:
		tip += "  已生效"
	elif count == 0:
		tip += "  未持有"
	elif usable:
		tip += "  点击使用"
	else:
		tip += "  本次不可用"
	return tip


static func _used_key(before: Dictionary, after: Dictionary, actor: int) -> StringName:
	var b: Array = _counts(before, actor)
	var a: Array = _counts(after, actor)
	for k in Items.KEYS.size():
		if k < b.size() and k < a.size() and int(a[k]) < int(b[k]):
			return Items.KEYS[k]
	# 磁铁偷同种道具（磁铁→磁铁）时己方该种库存净变化为 0；改看对手库存是否恰好少 1 件。
	var ob: Array = _counts(before, 1 - actor)
	var oa: Array = _counts(after, 1 - actor)
	for k in Items.KEYS.size():
		if k < ob.size() and k < oa.size() and int(oa[k]) == int(ob[k]) - 1:
			return Items.MAGNET
	return &""


static func _stolen_key(before: Dictionary, after: Dictionary, actor: int) -> StringName:
	var b: Array = _counts(before, actor)
	var a: Array = _counts(after, actor)
	for k in Items.KEYS.size():
		if k < b.size() and k < a.size() and int(a[k]) > int(b[k]):
			return Items.KEYS[k]
	# 磁铁→磁铁：己方净变化为 0，从对手库存减少推断被夺走的种类。
	var ob: Array = _counts(before, 1 - actor)
	var oa: Array = _counts(after, 1 - actor)
	for k in Items.KEYS.size():
		if k < ob.size() and k < oa.size() and int(oa[k]) == int(ob[k]) - 1:
			return Items.KEYS[k]
	return &""


# 根据使用道具前后的视图差生成效果提示；AI 使用情报类道具时不泄漏具体牌值/向听数。
static func notice(before: Dictionary, after: Dictionary, actor: int) -> String:
	var key := _used_key(before, after, actor)
	if key == &"":
		return ""
	var text := ("使用 " if actor == 0 else "对手使用 ") + Items.display(key) + "："
	match key:
		&"bandage":
			text += "生命 %d → %d" % [int(before.life[actor]), int(after.life[actor])]
		&"amulet":
			text += "已生效，下次受伤 -2"
		&"glasses":
			if actor == 0:
				text += "查看对手手牌（持续到本次出牌）"
			else:
				text += "查看你的手牌（持续到本次出牌）"
		&"bronze":
			if actor == 0:
				text += "牌墙顶 → " + _face_list(after.get("peek", []))
			else:
				text += "查看了牌墙顶 2 张"
		&"radio":
			if actor == 0:
				text += "对手当时 %d 向听" % int(after.get("radio", {}).get("shanten", 0))
			else:
				text += "得知了你的向听数"
		&"magnet":
			var stolen := _stolen_key(before, after, actor)
			if stolen != &"":
				text += ("从对手处获得 " if actor == 0 else "夺走了 ") + Items.display(stolen)
			else:
				text += "从对手处夺取了 1 件道具"
		_:
			return ""
	return text


# 情报条文本：仅使用己方视图中的 glimpse/peek/radio；三件道具可能同时在场。
static func intel_text(v: Dictionary) -> String:
	var parts := PackedStringArray()
	var glimpse: Dictionary = v.get("glimpse", {})
	if not glimpse.is_empty() and int(glimpse.get("seat", -1)) == 1:
		parts.append("老花镜：对手手牌已明牌（持续到本次出牌）")
	var peek: Array = v.get("peek", [])
	if not peek.is_empty():
		parts.append("铜镜：牌墙顶 → " + _face_list(peek))
	var radio: Dictionary = v.get("radio", {})
	if not radio.is_empty():
		parts.append("收音机：对手当时 %d 向听" % int(radio.get("shanten", 0)))
	return SEP.join(parts)


static func intel(table, v: Dictionary, notice_text: String) -> void:
	var info := intel_text(v)
	if notice_text == "" and info == "":
		return
	table.panel(Rect2(BAR_X, BAR_Y, BAR_W, BAR_H), Color("0b2322"), 6)
	var y := BAR_Y + 2
	if notice_text == "":
		var only: Label = table.label(info, BAR_X + 8, y, BAR_W - 16, BAR_PX, MUTED)
		only.name = "IntelLabel"
		return
	if info == "":
		var only_notice: Label = table.label(notice_text, BAR_X + 8, y, BAR_W - 16, BAR_PX, GOLD)
		only_notice.name = "NoticeLabel"
		return
	var nw := _width(table, notice_text, BAR_PX)
	var iw := _width(table, info, BAR_PX)
	var gap := 26.0
	var start: float = BAR_X + maxf(8.0, (float(BAR_W) - (nw + gap + iw)) * 0.5 - 3.0)
	var notice_label: Label = table.label(notice_text, int(round(start)), y, int(ceil(nw)) + 6, BAR_PX, GOLD)
	notice_label.name = "NoticeLabel"
	var intel_label: Label = table.label(info, int(round(start + nw + gap)), y, int(ceil(iw)) + 6, BAR_PX, MUTED)
	intel_label.name = "IntelLabel"


# 双方道具栏。旧无道具模式（items_enabled=false）完全不画，保证旧布局与 playable() 断言不变。
static func bars(table, v: Dictionary) -> void:
	if table.game == null or not table.game.items_enabled:
		return
	var amulets: Array = v.get("amulet", [false, false])
	# 三维牌桌把对手道具也摆到桌上，左上角不再重复一条文字库存。
	if table.shows_opponent_items():
		var opp := opponent_text(table, v)
		var olabel: Label = table.label(opp, OPP_X, OPP_Y, OPP_W, OPP_PX, GOLD if amulets[1] == true else MUTED, 20)
		if olabel != null:
			olabel.name = "OpponentItems"
			olabel.mouse_filter = Control.MOUSE_FILTER_PASS
			olabel.tooltip_text = _opponent_tip(v)
	for k in Items.KEYS.size():
		var key: StringName = Items.KEYS[k]
		var count: int = int(v.items[k]) if k < v.items.size() else 0
		var active: bool = key == Items.AMULET and amulets[0] == true
		# 立直宣言待机期间也置灰，避免改变手牌或候选。
		var usable: bool = key in v.get("item_options", []) and not table.riichi_armed
		# 未持有的格位显示“—”，避免开局满屏 ×0；道具名与持有数在 tooltip 中说明。
		var text := "护符生效中" if active else ("%s×%d" % [Items.short_name(key), count] if count > 0 else "—")
		var callback: Callable = table.submit.bind(&"item", key) if usable else Callable()
		var fg := OWN_FG if usable else (GOLD if active else IDLE_FG)
		var node: Button = table.button(text, Rect2(OWN_X[k % 3], OWN_Y[k / 3], OWN_W, OWN_H),
			callback, OWN_BG if usable else IDLE_BG, fg, OWN_PX, OWN_DEPTH)
		node.name = "Item_" + str(key)
		node.clip_text = true
		node.set_meta("item_key", key)
		node.tooltip_text = _own_tip(key, count, active, usable)
