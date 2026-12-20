extends SceneTree

const Playtest = preload("res://rules/playtest.gd")
const Duel = preload("res://rules/match.gd")
const Round = preload("res://rules/round.gd")
const Opponent = preload("res://rules/opponent.gd")

const TEST_PATH := "user://playtest_test.jsonl"
const MATCH_PATH := "user://playtest_match_test.jsonl"
const ABANDON_PATH := "user://playtest_abandon_test.jsonl"

var passed := 0
var failed := 0


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("FAIL ", label)


func _init() -> void:
	_test_aggregate()
	_test_report()
	_test_round_file()
	_test_real_item_event()
	_test_match_file()
	_test_abandoned_match_report()
	print("playtest checks=", passed + failed, " passed=", passed, " failed=", failed)
	quit(1 if failed > 0 else 0)


func _synthetic() -> Array:
	return [
		{"kind": "round", "human_seat": 0, "dealer": 0, "opening_tenpai": [true, false],
			"first_riichi": [1, 3], "winner": 0, "selection_ms": 1000,
			"item_events": [{"seat": 0, "item": "glasses"}], "guard_used": false},
		{"kind": "round", "human_seat": 0, "dealer": 1, "opening_tenpai": [false, true],
			"first_riichi": [-1, 2], "winner": 1, "selection_ms": 3000,
			"item_events": [{"seat": 1, "item": "bronze"}, {"seat": 0, "item": "amulet"}],
			"guard_used": true},
		{"kind": "round", "human_seat": 0, "dealer": 0, "opening_tenpai": [false, false],
			"first_riichi": [-1, -1], "winner": -1, "selection_ms": -1,
			"item_events": [], "guard_used": false},
		{"kind": "match", "rounds": 2},
		{"kind": "match", "rounds": 1},
	]


func _test_aggregate() -> void:
	var agg := Playtest.aggregate(_synthetic())
	_check(int(agg.round_count) == 3, "aggregate round_count")
	_check(int(agg.match_count) == 2, "aggregate match_count")
	_check(int(agg.selection_samples) == 2, "aggregate selection_samples")
	_check(is_equal_approx(float(agg.selection_avg_ms), 2000.0), "aggregate selection avg")
	_check(is_equal_approx(float(agg.selection_median_ms), 2000.0), "aggregate selection median")
	_check(int(agg.opening_tenpai_count) == 1 and int(agg.opening_tenpai_rounds) == 3,
		"aggregate opening tenpai")
	_check(is_equal_approx(float(agg.opening_tenpai_rate), 1.0 / 3.0), "aggregate tenpai rate")
	_check(int(agg.dealer_opening_tenpai_count) == 2 and int(agg.other_opening_tenpai_count) == 1,
		"aggregate tenpai by seat")
	_check(int(agg.first_riichi_samples) == 2, "aggregate first riichi samples")
	_check(is_equal_approx(float(agg.first_riichi_avg_turn), 1.5), "aggregate first riichi avg")
	_check(int(agg.dealer_wins) == 2 and int(agg.draws) == 1, "aggregate dealer/draw")
	_check(is_equal_approx(float(agg.rounds_per_match), 1.5), "aggregate rounds per match")
	_check(int(agg.item_uses["glasses"]) == 1 and int(agg.item_uses["bronze"]) == 1
		and int(agg.item_uses["amulet"]) == 1 and int(agg.item_uses["bandage"]) == 0,
		"aggregate item uses")
	_check(int(agg.item_uses_total) == 3, "aggregate item total")
	_check(int(agg.guard_used_count) == 1, "aggregate guard used")


func _test_report() -> void:
	# 空记录下也要有完整骨架。
	var empty = Playtest.new("")
	var skeleton: String = empty.report_text()
	_check(skeleton.contains("试玩记录"), "report empty title")
	_check(skeleton.contains("样本：0 局 / 0 场"), "report empty sample")
	_check(skeleton.contains("选牌耗时：—（0 次）"), "report empty selection")
	_check(skeleton.contains("每场局数：—（0 场）"), "report empty matches")
	_check(skeleton.contains("数据文件：未写入文件（内存记录）"), "report empty data path")

	var p = Playtest.new("")
	p.rounds = _synthetic()
	var text: String = p.report_text()
	_check(text.contains("样本：3 局 / 2 场"), "report sample counts")
	_check(text.contains("选牌耗时：平均 2000 ms，中位 2000 ms（2 次）"), "report selection line")
	_check(text.contains("起手听牌率：我方 33.3%（1/3），对手 33.3%（1/3）"), "report opening tenpai")
	_check(text.contains("首次立直巡数：平均第 1.50 巡（2 局；双立直=1）"), "report first riichi")
	_check(text.contains("先手（庄家）胜率：66.7%（2/3）"), "report dealer win rate")
	_check(text.contains("流局率：33.3%（1/3）"), "report draw rate")
	_check(text.contains("每场局数：平均 1.50 局/场（2 场）"), "report rounds per match")
	_check(text.contains("道具使用：老花镜 1，铜镜 1，收音机 0，磁铁 0，护身符 1，绷带 0（合计 3）"),
		"report item uses")
	_check(text.contains("护身符抵消：1 次"), "report guard count")


# 用 AI 把当前小局推进到 END；不依赖界面。
func _play_round(g: Round) -> bool:
	for seat in 2:
		Opponent.play(g, seat)
	for step in 300:
		if g.phase == Round.Phase.END:
			return true
		var seat: int = g.actor
		if seat < 0 or seat > 1:
			return false
		var before: int = g.history.size()
		Opponent.play(g, seat)
		if g.phase != Round.Phase.END and g.history.size() == before:
			return false
	return g.phase == Round.Phase.END


# 旧版 Duel 只有单参构造；A 落地两参后走带道具路径。
func _new_duel(value: int, with_items: bool):
	var probe = Duel.new(value)
	if probe.get("items_enabled") != null:
		# 用动态调用，便于在 Duel 两参构造落地前先跑本脚本的其余检查。
		var script = load("res://rules/match.gd")
		return script.new(value, with_items)
	return probe


func _clear(path: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.close()


func _lines(path: String) -> Array:
	var out: Array = []
	if not FileAccess.file_exists(path):
		return out
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return out
	while not f.eof_reached():
		var line := f.get_line().strip_edges()
		if line != "":
			out.append(line)
	f.close()
	return out


func _test_round_file() -> void:
	_clear(TEST_PATH)
	var p = Playtest.new(TEST_PATH)
	var duel = _new_duel(11, false)
	p.begin_match(duel)
	p.begin_round(duel, 1000)
	p.note_selection(420)
	var early = p.note_round_end(duel, 1500)
	_check(early.is_empty() and p.rounds.is_empty(), "note_round_end ignores non-END")

	var ok := _play_round(duel.current)
	_check(ok, "seed 11 round reaches END")
	var rec: Dictionary = p.note_round_end(duel, 9000)
	_check(not rec.is_empty(), "note_round_end records END")
	_check(rec.get("kind", "") == "round", "round record kind")
	_check(int(rec.get("round_number", 0)) == 1, "round record number")
	_check(int(rec.get("seed", 0)) == 11, "round record seed")
	_check(int(rec.get("selection_ms", -1)) == 420, "round record selection_ms")
	_check(int(rec.get("elapsed_ms", -1)) == 8000, "round record elapsed_ms")
	_check(rec.get("opening_tenpai", []).size() == 2, "round record opening_tenpai")
	_check(rec.get("first_riichi", []).size() == 2, "round record first_riichi")
	_check(rec.get("life_before", []).size() == 2 and rec.get("life_after", []).size() == 2,
		"round record life arrays")
	_check(rec.get("item_events", []) is Array, "round record item_events")
	_check(rec.get("end_items", []).size() == 2, "round record end_items")
	_check(rec.get("end_amulet", []).size() == 2, "round record end_amulet")
	_check(int(rec.get("pool_before", -1)) >= int(rec.get("pool_after", -1)) and int(rec.get("pool_after", -1)) >= 0,
		"round record pool before/after consistent")

	# 同一个小局只记一次。
	var dup = p.note_round_end(duel, 9500)
	_check(dup.is_empty() and p.rounds.size() == 1, "note_round_end idempotent")

	var lines := _lines(TEST_PATH)
	_check(lines.size() >= 1, "round record written to file")
	var first = JSON.parse_string(lines[0])
	_check(first is Dictionary and first.get("kind", "") == "round", "file first line is round")
	_check(first is Dictionary and int(first.get("seed", 0)) == 11, "file round seed")
	# 没开道具时不得出现道具事件。
	var events_count := _count_item_events(p.rounds)
	_check(events_count == 0, "no-item round has no item events")

	# 新实例从文件读回，不依赖内存。
	var p2 = Playtest.new(TEST_PATH)
	var loaded: Array = p2.records()
	_check(loaded.size() == lines.size(), "new instance loads file records")
	var agg := Playtest.aggregate(p2.records())
	_check(int(agg.round_count) == 1, "file aggregate round_count")
	_check(int(agg.selection_samples) == 1 and is_equal_approx(float(agg.selection_avg_ms), 420.0),
		"file aggregate selection")
	var text: String = p2.report_text()
	_check(text.contains("数据文件：") and text.contains("playtest_test.jsonl"), "report data file path")


func _count_item_events(records: Array) -> int:
	var total := 0
	for r in records:
		if not (r is Dictionary):
			continue
		if String(r.get("kind", "")) != "round":
			continue
		var ev = r.get("item_events", [])
		if ev is Array:
			total += ev.size()
	return total


func _play_match(p, value: int, with_items: bool) -> int:
	var duel = _new_duel(value, with_items)
	duel.current.life = [1, 1]
	p.begin_match(duel)
	var played := 0
	var now := 10000
	for guard in 30:
		p.begin_round(duel, now)
		p.note_selection(500 + played * 100)
		var ok := _play_round(duel.current)
		_check(ok, "match seed %d round %d reaches END" % [value, played + 1])
		if not ok:
			break
		now += 4000
		var rec: Dictionary = p.note_round_end(duel, now)
		_check(not rec.is_empty() and rec.get("kind", "") == "round", "match round recorded")
		played += 1
		if String(duel.current.settlement.get("outcome", "")) != "continue":
			break
		_check(duel.advance(), "match advance after continue")
		now += 10
	return played


func _test_match_file() -> void:
	_clear(MATCH_PATH)
	var p = Playtest.new(MATCH_PATH)
	var played := _play_match(p, 2024, true)
	_check(played >= 1 and p.matches.size() == 1, "match finalized after decisive round")
	_check(p.rounds.size() == played, "rounds stored per match")
	if p.matches.size() == 1:
		var m: Dictionary = p.matches[0]
		_check(m.get("kind", "") == "match", "match record kind")
		_check(int(m.get("rounds", 0)) == played, "match record rounds")
		_check(String(m.get("match_id", "")) == String(p.rounds[0].get("match_id", "")),
			"match id shared with rounds")
		_check(String(m.get("outcome", "")) in ["win", "loss", "tie"], "match record outcome")
		_check(int(m.get("dealer_wins", -1)) + int(m.get("draws", -1)) <= played,
			"match record counts")
		_check(int(m.get("elapsed_ms", -1)) >= 0, "match record elapsed")
		_check(int(m.get("elapsed_ms", 0)) > 0, "match record elapsed counts from first round")
	_check(int(p.rounds[0].get("with_items", -1)) == 1, "round records with_items flag")

	var recs: Array = p.records()
	var lines := _lines(MATCH_PATH)
	_check(recs.size() == lines.size(), "match file loads all records")
	_check(recs.size() == played + 1, "match file has rounds + match record")
	var agg := Playtest.aggregate(recs)
	_check(int(agg.round_count) == played and int(agg.match_count) == 1, "match aggregate counts")
	_check(is_equal_approx(float(agg.rounds_per_match), float(played)), "match rounds per match")
	_check(int(agg.item_uses_total) == _count_item_events(p.rounds), "match item total matches events")
	_check(int(agg.guard_used_count) <= played, "match guard count bounded")
	var text: String = p.report_text()
	_check(text.contains("样本：%d 局 / 1 场" % played), "match report sample")
	_check(text.contains("道具使用：老花镜"), "match report item line")
	_check(text.contains("数据文件：") and text.contains("playtest_match_test.jsonl"),
		"match report data path")
	# 重开应用/新实例只读文件时，报告仍能给出场数与每场局数。
	var fresh = Playtest.new(MATCH_PATH)
	var fresh_text: String = fresh.report_text()
	_check(fresh_text.contains("样本：%d 局 / 1 场" % played), "reloaded report sample")
	_check(fresh_text.contains("每场局数：平均 %.2f 局/场（1 场）" % float(played)),
		"reloaded report rounds per match")

	# 第二场：历史保留，match_id 不同，场数累计。
	var p2_played := _play_match(p, 77, true)
	_check(p2_played >= 1 and p.matches.size() == 2, "second match finalized")
	_check(p.rounds.size() == played + p2_played, "second match appends rounds")
	if p.matches.size() == 2:
		_check(String(p.matches[0].get("match_id", "")) != String(p.matches[1].get("match_id", "")),
			"new match has new match id")
		var agg2 := Playtest.aggregate(p.records())
		_check(int(agg2.round_count) == played + p2_played and int(agg2.match_count) == 2,
			"second match aggregate counts")
		_check(absf(float(agg2.rounds_per_match) - float(played + p2_played) / 2.0) < 0.0001,
			"second match rounds per match")
		var text2: String = p.report_text()
		_check(text2.contains("样本：%d 局 / 2 场" % (played + p2_played)), "second match report sample")


# 重新开场弃场：旧场已结束的小局留在样本里，但不属于任何已完成场次。
# 报告须单列“未计入场次的小局”，并把每场局数限定在已完成场次；新实例读回结果一致。
func _test_abandoned_match_report() -> void:
	_clear(ABANDON_PATH)
	var p = Playtest.new(ABANDON_PATH)
	var first = _new_duel(7, true)
	first.current.life = [2000, 2000]
	p.begin_match(first)
	p.begin_round(first, 1000)
	var first_ok := _play_round(first.current)
	_check(first_ok, "abandon first round reaches END")
	var first_rec = p.note_round_end(first, 9000)
	_check(not first_rec.is_empty(), "abandon first round recorded")
	_check(String(first.current.settlement.get("outcome", "")) == "continue",
		"abandon first round is not match-ending")
	_check(p.matches.is_empty(), "abandon first match not finalized")

	# 模拟界面“重新开场”：新建 Duel + begin_match，旧场不再 finalize。
	var second = _new_duel(97, true)
	second.current.life = [1, 1]
	p.begin_match(second)
	var played := 0
	var now := 20000
	for guard in 30:
		p.begin_round(second, now)
		p.note_selection(700)
		var ok := _play_round(second.current)
		_check(ok, "abandon second match round reaches END")
		if not ok:
			break
		var rec = p.note_round_end(second, now)
		_check(not rec.is_empty(), "abandon second match round recorded")
		played += 1
		if String(second.current.settlement.get("outcome", "")) != "continue":
			break
		_check(second.advance(), "abandon second match advance")
		now += 10
	_check(played >= 1 and p.matches.size() == 1, "abandon new match finalized")

	var agg := Playtest.aggregate(p.records())
	_check(int(agg.round_count) == played + 1 and int(agg.match_count) == 1,
		"abandon aggregate keeps ended rounds and completed matches")
	_check(int(agg.unmatched_rounds) == 1, "abandon aggregate unmatched rounds")
	_check(is_equal_approx(float(agg.rounds_per_match), float(played)),
		"abandon rounds per match only counts completed match")
	if p.matches.size() == 1:
		_check(int(p.matches[0].get("rounds", 0)) == played,
			"abandon match record excludes discarded round")

	var text: String = p.report_text()
	_check(text.contains("样本：%d 局 / 1 场" % (played + 1)), "abandon report sample")
	_check(text.contains("尚未计入已完成场次的小局：1 局"), "abandon report unmatched line")
	_check(text.contains("每场局数：平均 %.2f 局/场（1 场）" % float(played)),
		"abandon report rounds per match")
	var fresh = Playtest.new(ABANDON_PATH)
	_check(fresh.report_text() == text, "abandon report reloads identically")


# 真实 Round 走一遍道具动作，确认 item_events/end_items 不是只靠合成数据。
func _test_real_item_event() -> void:
	var found := false
	for seed in range(1, 13):
		var p = Playtest.new("")
		var duel = _new_duel(seed, true)
		duel.current.wall.dealer = 0
		# 只给先手发老花镜，保证首个道具动作就是它。
		duel.current.items = [[1, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0]]
		duel.current.amulet = [false, false]
		p.begin_match(duel)
		p.begin_round(duel, 1000)
		p.note_selection(100)
		if not _play_round(duel.current):
			continue
		var rec: Dictionary = p.note_round_end(duel, 5000)
		var ev = rec.get("item_events", [])
		if ev is Array and ev.size() == 1 and String(ev[0].get("item", "")) == "glasses":
			found = true
			_check(int(ev[0].get("seat", -1)) == 0, "real item event seat")
			var end_items = rec.get("end_items", [])
			_check(end_items is Array and end_items.size() == 2 and int(end_items[0][0]) == 0,
				"real glasses consumed in end_items")
			_check(int(rec.get("guard_used", 0)) == 0, "real no-item guard stays false")
			break
	_check(found, "real round records glasses item event")
