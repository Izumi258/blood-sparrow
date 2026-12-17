extends RefCounted

# 本地试玩记录：小局/整场事实写 JSONL，并汇总成可读报告。
# 只记录公开事实与界面计时，不参与规则判定，也不影响任何对局状态。

const Round = preload("res://rules/round.gd")
const DEFAULT_PATH := "user://playtest.jsonl"
const ITEM_ORDER := ["glasses", "bronze", "radio", "magnet", "amulet", "bandage"]
const ITEM_NAMES := {
	"glasses": "老花镜",
	"bronze": "铜镜",
	"radio": "收音机",
	"magnet": "磁铁",
	"amulet": "护身符",
	"bandage": "绷带",
}

var log_path := DEFAULT_PATH
var rounds: Array = []
var matches: Array = []

var _match_id := ""
var _match_active := false
var _match_recorded := false
var _human_seat := 0
var _with_items := false
var _match_seed := 0
var _match_started_ms := -1
var _round_started_ms := 0
var _selection_ms := -1
var _recorded := false
var _serial := 0


func _init(path := DEFAULT_PATH) -> void:
	log_path = path


# 界面在“开始/再来一局/重新开场”真正建立对局时调用；不清空历史。
func begin_match(duel, human_seat: int = 0) -> void:
	_serial += 1
	_match_id = "%d-%d" % [int(Time.get_unix_time_from_system() * 1000.0), _serial]
	_human_seat = human_seat
	_with_items = false
	_match_seed = 0
	if duel != null:
		_with_items = _as_bool(duel.get("items_enabled"))
		_match_seed = int(duel.get("round_seed"))
	_match_active = true
	_match_recorded = false
	_match_started_ms = -1
	_round_started_ms = 0
	_selection_ms = -1
	_recorded = false


# 进入选牌阶段时调用；同一场内的重试也走这里。
func begin_round(duel, now_ms: int) -> void:
	if not _match_active or _match_id == "":
		begin_match(duel, _human_seat)
		_match_started_ms = now_ms
	# 进入第一小局选牌即视为本场开始计时；重试/换局不重置，保留整场耗时。
	if _match_started_ms < 0:
		_match_started_ms = now_ms
	_round_started_ms = now_ms
	_selection_ms = -1
	_recorded = false


func note_selection(ms: int) -> void:
	_selection_ms = maxi(0, ms)


# 小局结束（END）时调用。返回写入的小局记录；重复调用返回 {}。
func note_round_end(duel, now_ms: int) -> Dictionary:
	if _recorded or duel == null or duel.current == null:
		return {}
	var round = duel.current
	if round.phase != Round.Phase.END:
		return {}
	if not _match_active or _match_id == "":
		begin_match(duel, _human_seat)
		_match_started_ms = now_ms
		_round_started_ms = now_ms
	_recorded = true
	var record := _make_round_record(duel, round, now_ms)
	rounds.append(record)
	_append_file(record)
	if String(round.settlement.get("outcome", "")) != "continue":
		_finalize_match(now_ms)
	return record


# 读取记录文件；文件为空或无法读取时退回本实例的内存记录。
func records() -> Array:
	if log_path != "" and FileAccess.file_exists(log_path):
		var f := FileAccess.open(log_path, FileAccess.READ)
		if f != null:
			var loaded: Array = []
			while not f.eof_reached():
				var line := f.get_line().strip_edges()
				if line == "":
					continue
				var parsed = JSON.parse_string(line)
				if parsed is Dictionary:
					loaded.append(parsed)
			f.close()
			if not loaded.is_empty():
				return loaded
	var merged: Array = []
	merged.append_array(rounds)
	merged.append_array(matches)
	return merged


# 纯函数：把 round/match 记录汇总成指标，供报告与测试共用。
static func aggregate(records: Array) -> Dictionary:
	var round_records: Array = []
	var match_records: Array = []
	for rec in records:
		if not (rec is Dictionary):
			continue
		var kind := String(rec.get("kind", ""))
		if kind == "round":
			round_records.append(rec)
		elif kind == "match":
			match_records.append(rec)

	var round_count := round_records.size()
	var match_count := match_records.size()
	var selection_values: Array = []
	var first_riichi_values: Array = []
	var tenpai_count := 0
	var dealer_tenpai_count := 0
	var other_tenpai_count := 0
	var dealer_wins := 0
	var draws := 0
	var guard_used_count := 0
	var item_uses := {}
	for key in ITEM_ORDER:
		item_uses[key] = 0
	var item_uses_total := 0

	for r in round_records:
		var human := int(r.get("human_seat", 0))
		if human != 0 and human != 1:
			human = 0
		var dealer := int(r.get("dealer", 0))
		if dealer != 0 and dealer != 1:
			dealer = 0
		var opening := _to_bool_pair(r.get("opening_tenpai", []))
		if opening[human]:
			tenpai_count += 1
		if opening[dealer]:
			dealer_tenpai_count += 1
		if opening[1 - human]:
			other_tenpai_count += 1

		var selection := float(r.get("selection_ms", -1))
		if selection >= 0.0:
			selection_values.append(selection)

		var first := _to_int_pair(r.get("first_riichi", []))
		var best := -1
		for value in first:
			if value > 0 and (best < 0 or value < best):
				best = value
		if best > 0:
			first_riichi_values.append(best)

		var winner := int(r.get("winner", -1))
		if winner == -1:
			draws += 1
		elif winner == dealer:
			dealer_wins += 1

		if _as_bool(r.get("guard_used", false)):
			guard_used_count += 1

		var events = r.get("item_events", [])
		if events is Array:
			for ev in events:
				if not (ev is Dictionary):
					continue
				var item_id := String(ev.get("item", ""))
				if item_id == "":
					continue
				item_uses[item_id] = int(item_uses.get(item_id, 0)) + 1
				item_uses_total += 1

	var selection_avg := 0.0
	var selection_median := 0.0
	if not selection_values.is_empty():
		selection_values.sort()
		var total := 0.0
		for value in selection_values:
			total += float(value)
		selection_avg = total / float(selection_values.size())
		var n := selection_values.size()
		var mid := int(floor(float(n) / 2.0))
		if n % 2 == 0:
			selection_median = (float(selection_values[mid - 1]) + float(selection_values[mid])) / 2.0
		else:
			selection_median = float(selection_values[mid])

	var first_avg := 0.0
	if not first_riichi_values.is_empty():
		var total_first := 0.0
		for value in first_riichi_values:
			total_first += float(value)
		first_avg = total_first / float(first_riichi_values.size())

	var match_rounds := 0
	for m in match_records:
		match_rounds += int(m.get("rounds", 0))
	# 重新开场弃场时，已结束的小局仍留在 round 记录里，但不属于任何已完成场次。
	var unmatched_rounds := maxi(0, round_count - match_rounds)
	var rounds_per_match := 0.0
	if match_count > 0:
		rounds_per_match = float(match_rounds) / float(match_count)

	return {
		"round_count": round_count,
		"match_count": match_count,
		"selection_samples": selection_values.size(),
		"selection_avg_ms": selection_avg,
		"selection_median_ms": selection_median,
		"opening_tenpai_count": tenpai_count,
		"opening_tenpai_rounds": round_count,
		"opening_tenpai_rate": _rate(tenpai_count, round_count),
		"dealer_opening_tenpai_count": dealer_tenpai_count,
		"dealer_opening_tenpai_rounds": round_count,
		"dealer_opening_tenpai_rate": _rate(dealer_tenpai_count, round_count),
		"other_opening_tenpai_count": other_tenpai_count,
		"other_opening_tenpai_rounds": round_count,
		"other_opening_tenpai_rate": _rate(other_tenpai_count, round_count),
		"first_riichi_samples": first_riichi_values.size(),
		"first_riichi_avg_turn": first_avg,
		"dealer_wins": dealer_wins,
		"dealer_win_rate": _rate(dealer_wins, round_count),
		"draws": draws,
		"draw_rate": _rate(draws, round_count),
		"unmatched_rounds": unmatched_rounds,
		"rounds_per_match": rounds_per_match,
		"item_uses": item_uses,
		"item_uses_total": item_uses_total,
		"guard_used_count": guard_used_count,
	}


# 可直接放进界面对话框的纯文本报告；当前局/本次种子由调用方另加标题行。
func report_text() -> String:
	var data := aggregate(records())
	var lines: Array = []
	lines.append("试玩记录")
	lines.append("样本：%d 局 / %d 场（场次为已完成对局）" % [
		int(data["round_count"]), int(data["match_count"])])
	if int(data["unmatched_rounds"]) > 0:
		lines.append("尚未计入已完成场次的小局：%d 局（进行中场次或重新开场弃场；仍计入局数指标）" % int(data["unmatched_rounds"]))
	if int(data["selection_samples"]) > 0:
		lines.append("选牌耗时：平均 %.0f ms，中位 %.0f ms（%d 次）" % [
			float(data["selection_avg_ms"]), float(data["selection_median_ms"]),
			int(data["selection_samples"])])
	else:
		lines.append("选牌耗时：—（0 次）")
	var rounds := int(data["round_count"])
	lines.append("起手听牌率：我方 %s（%d/%d），对手 %s（%d/%d）" % [
		_pct(int(data["opening_tenpai_count"]), rounds),
		int(data["opening_tenpai_count"]), rounds,
		_pct(int(data["other_opening_tenpai_count"]), int(data["other_opening_tenpai_rounds"])),
		int(data["other_opening_tenpai_count"]), int(data["other_opening_tenpai_rounds"]),
	])
	if int(data["first_riichi_samples"]) > 0:
		lines.append("首次立直巡数：平均第 %.2f 巡（%d 局；双立直=1）" % [
			float(data["first_riichi_avg_turn"]), int(data["first_riichi_samples"])])
	else:
		lines.append("首次立直巡数：—（0 局；双立直=1）")
	lines.append("先手（庄家）胜率：%s（%d/%d）" % [
		_pct(int(data["dealer_wins"]), rounds), int(data["dealer_wins"]), rounds])
	lines.append("流局率：%s（%d/%d）" % [
		_pct(int(data["draws"]), rounds), int(data["draws"]), rounds])
	if int(data["match_count"]) > 0:
		lines.append("每场局数：平均 %.2f 局/场（%d 场）" % [
			float(data["rounds_per_match"]), int(data["match_count"])])
	else:
		lines.append("每场局数：—（0 场）")
	var uses: Dictionary = data["item_uses"]
	var parts: Array = []
	for key in ITEM_ORDER:
		parts.append("%s %d" % [ITEM_NAMES[key], int(uses.get(key, 0))])
	lines.append("道具使用：%s（合计 %d）" % [_join_parts(parts), int(data["item_uses_total"])])
	lines.append("护身符抵消：%d 次" % int(data["guard_used_count"]))
	if log_path != "":
		lines.append("数据文件：%s" % ProjectSettings.globalize_path(log_path))
	else:
		lines.append("数据文件：未写入文件（内存记录）")
	return "\n".join(lines)


func _make_round_record(duel, round, now_ms: int) -> Dictionary:
	var settlement: Dictionary = round.settlement
	var result: Dictionary = round.result
	var winner := -1
	if not result.is_empty():
		winner = int(result.get("winner", -1))
	var action := String(result.get("action", ""))
	var opening := _to_bool_pair(round.get("opening_tenpai"))
	var first := _to_int_pair(round.get("first_riichi"))
	var raw_items = round.get("items")
	var end_items: Array = [[], []]
	if raw_items is Array and raw_items.size() >= 2:
		end_items = [_copy_slot(raw_items[0]), _copy_slot(raw_items[1])]
	var end_amulet := _to_bool_pair(round.get("amulet"))

	var item_events: Array = []
	var log = round.get("history")
	if log is Array:
		for entry in log:
			if not (entry is Array) or entry.size() < 3:
				continue
			if String(entry[0]) != "item":
				continue
			var item_id := String(entry[2])
			if item_id == "":
				continue
			item_events.append({"seat": int(entry[1]), "item": item_id})

	var life_before := _to_int_pair(settlement.get("before", round.life))
	var life_after := _to_int_pair(settlement.get("after", round.life))
	var pool_after := int(settlement.get("pool", round.pool))
	var pool_paid := int(settlement.get("paid", 0))
	var raw_damage := int(settlement.get("raw_damage", result.get("damage", 0)))
	var damage := int(settlement.get("damage", raw_damage))

	return {
		"kind": "round",
		"match_id": _match_id,
		"round_number": int(duel.number),
		"seed": int(duel.round_seed),
		"dealer": int(round.wall.dealer),
		"human_seat": _human_seat,
		"with_items": _with_items,
		"selection_ms": _selection_ms,
		"elapsed_ms": maxi(0, now_ms - _round_started_ms),
		"opening_tenpai": opening,
		"first_riichi": first,
		"winner": winner,
		"action": action,
		"outcome": String(settlement.get("outcome", "")),
		"raw_damage": raw_damage,
		"damage": damage,
		"guard": int(settlement.get("guard", 0)),
		"guard_used": _as_bool(settlement.get("guard_used", false)),
		"life_before": life_before,
		"life_after": life_after,
		"pool_before": pool_after + pool_paid,
		"pool_after": pool_after,
		"item_events": item_events,
		"end_items": end_items,
		"end_amulet": end_amulet,
		"ts": int(Time.get_unix_time_from_system()),
	}


func _finalize_match(now_ms: int) -> void:
	if _match_recorded:
		return
	_match_recorded = true
	_match_active = false
	var relation: Array = []
	var dealer_wins := 0
	var draws := 0
	for r in rounds:
		if String(r.get("match_id", "")) != _match_id:
			continue
		relation.append(r)
		var winner := int(r.get("winner", -1))
		if winner == -1:
			draws += 1
		elif winner == int(r.get("dealer", -1)):
			dealer_wins += 1
	var winner := -1
	var outcome := "tie"
	if not relation.is_empty():
		var last: Dictionary = relation.back()
		if String(last.get("outcome", "")) == "tie":
			winner = -1
			outcome = "tie"
		else:
			winner = int(last.get("winner", -1))
			if winner == _human_seat:
				outcome = "win"
			elif winner >= 0:
				outcome = "loss"
	var elapsed := 0
	if _match_started_ms >= 0:
		elapsed = maxi(0, now_ms - _match_started_ms)
	var record := {
		"kind": "match",
		"match_id": _match_id,
		"seed": _match_seed,
		"with_items": _with_items,
		"human_seat": _human_seat,
		"rounds": relation.size(),
		"dealer_wins": dealer_wins,
		"draws": draws,
		"winner": winner,
		"outcome": outcome,
		"elapsed_ms": elapsed,
		"ts": int(Time.get_unix_time_from_system()),
	}
	matches.append(record)
	_append_file(record)


func _append_file(record: Dictionary) -> void:
	if log_path == "":
		return
	var f: FileAccess = null
	if FileAccess.file_exists(log_path):
		f = FileAccess.open(log_path, FileAccess.READ_WRITE)
		if f != null:
			f.seek_end()
	else:
		f = FileAccess.open(log_path, FileAccess.WRITE)
	if f == null:
		push_warning("试玩记录写入失败：%s" % log_path)
		return
	f.store_line(JSON.stringify(record))
	f.close()


static func _to_bool_pair(value) -> Array:
	if value is Array and value.size() >= 2:
		return [_as_bool(value[0]), _as_bool(value[1])]
	return [false, false]


static func _as_bool(value) -> bool:
	if value is bool:
		return value
	if value is int or value is float:
		return value != 0
	return false


static func _to_int_pair(value) -> Array:
	if value is Array and value.size() >= 2:
		return [int(value[0]), int(value[1])]
	return [-1, -1]


static func _copy_slot(value):
	if value is Array or value is Dictionary:
		return value.duplicate(true)
	return value


static func _rate(count: int, total: int) -> float:
	if total <= 0:
		return 0.0
	return float(count) / float(total)


static func _pct(count: int, total: int) -> String:
	if total <= 0:
		return "—"
	return "%.1f%%" % (float(count) / float(total) * 100.0)


static func _join_parts(parts: Array) -> String:
	var text := ""
	for i in parts.size():
		if i > 0:
			text += "，"
		text += String(parts[i])
	return text
