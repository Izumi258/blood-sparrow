extends RefCounted

# Every redraw owns its tweens. Never keep the old layer or read an opponent's hand.
var duration := 0.0
var desk
var pieces: Dictionary
var previous: Dictionary
const DISCARD := 0.32


func play(board, layer: Control, old: Dictionary, now: Dictionary, a: Dictionary, b: Dictionary, sound) -> float:
	desk = board
	pieces = now
	previous = old
	for seat in 2:
		if b.rivers[seat].size() > a.rivers[seat].size():
			var id: int = b.last_discard
			move_from(id, id if previous.has(id) else "back%d" % (a.other_count-1), 0, DISCARD, 0.051)
		for i in b.melds[seat].size():
			var group: Dictionary = b.melds[seat][i]
			var added: Array = group.tiles.duplicate()
			if i < a.melds[seat].size():
				for id in a.melds[seat][i].tiles:
					added.erase(id)
			if added.is_empty():
				continue
			var claimed: int = group.get("claimed", -1)
			var delay := 0.0
			if claimed in added:
				move_from(claimed, claimed, 0, 0.31, 0.044)
				added.erase(claimed)
				delay = 0.18
			for j in added.size():
				var id: int = added[j]
				move_from(id, id if previous.has(id) else "back%d" % (a.other_count-1-j),
					delay+j*0.067, 0.26, 0.036)
			if sound:
				layer.create_tween().tween_callback(sound.play.bind("tile_discard", -5.0)).set_delay(duration)
	var close_gap := duration
	# 封牌后首次亮牌和杠后追加指示牌，都只弹翻新出现的一张。
	if b.indicators.size() > a.indicators.size():
		var top := body(b.indicators.back())
		if top:
			flick_indicator(top, sound)
	if b.remaining < a.remaining and b.actor >= 0:
		var key = b.drawn if b.actor == 0 else "back%d" % (b.other_count-1)
		var origin := "dead_pose" if b.rinshan else "live_pose"
		var start := duration
		if previous.has(origin) and body(key):
			fly(body(key), previous[origin], start, 0.36, 0.063)
			if sound and b.rinshan:
				layer.create_tween().tween_callback(sound.play.bind("tile_draw")).set_delay(start)
		if b.rinshan and previous.has("tail_pose") and now.has("refill"):
			# 岭上牌摸出后，再把牌尾最后一张补进刚才摸空的那一墩。
			fly(now.refill, previous.tail_pose, start+0.30, 0.24, 0.030)
	if duration <= 0:
		return 0.0
	# Close the vacated hand slots only once the departing tiles clear their neighbours.
	if not a.can_select:
		for id in b.hand:
			if id in a.hand and previous.has(id) and body(id):
				var rest: Transform3D = previous[id].get_meta("rest_pose")
				var distance := rest.origin.distance_to(body(id).position)
				if distance > 0.0001:
					move_from(id, id, maxf(0, close_gap-0.18), 0.18, 0.035 if distance > 0.05 else 0.0)
	# Keep the hit areas at their final positions and intercept clicks until landing.
	var guard := Control.new()
	guard.name = "TileMotion"
	layer.add_child(guard)
	guard.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	guard.create_tween().tween_callback(guard.queue_free).set_delay(duration)
	return duration


func flick_indicator(tile: Node3D, sound) -> void:
	const AIR := 0.275
	const REBOUND := 0.095
	var rest := tile.transform
	tile.basis = rest.basis * Basis(Vector3.RIGHT, PI)
	var path := tile.create_tween()
	path.tween_method(func(t: float):
		var arc := 4*t*(1-t)
		tile.basis = rest.basis * Basis(Vector3.RIGHT, PI*(1-t)-0.12*arc)
		tile.position = rest.origin + Vector3(0,0.034,-0.003)*arc
	, 0.0, 1.0, AIR).set_delay(duration)
	if sound:
		path.tween_callback(sound.play.bind("tile_discard", -3.0, 1.08))
	path.tween_method(func(t: float):
		var kick := 4*t*(1-t)
		tile.basis = rest.basis * Basis(Vector3.RIGHT, 0.115*kick)
		tile.position = rest.origin + Vector3.UP*0.0026*kick
	, 0.0, 1.0, REBOUND)
	duration += AIR + REBOUND


func body(key) -> Node3D:
	return desk.bindings.get(pieces.get(key))


func move_from(key, source, delay: float, seconds: float, height: float) -> void:
	var old: Control = previous.get(source)
	var target := body(key)
	if old and target and old.has_meta("rest_pose"):
		fly(target, old.get_meta("rest_pose"), delay, seconds, height)


func fly(tile: Node3D, origin: Transform3D, delay: float, seconds: float, height: float) -> void:
	var end := tile.transform
	duration = maxf(duration, delay+seconds)
	tile.transform = origin
	var path := tile.create_tween()
	path.tween_method(func(t: float):
		var u := smoothstep(0.05, 0.96, t)
		var pose := origin.interpolate_with(end, u)
		pose.origin.y += height * sin(PI*t)
		tile.transform = end if t >= 1.0 else pose
	, 0.0, 1.0, seconds).set_delay(delay)
