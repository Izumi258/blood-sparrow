extends Control

# Each refresh owns its choreography. Only use public views, never the wall or AI hand.
const Tiles = preload("res://rules/tiles.gd")
const WALL := Vector2(806, 64)
const FAR := Vector2(610, 118)
var moves := []
var step := {}
var t := 0.0


static func play(layer: Control, old: Dictionary, now: Dictionary, a: Dictionary, b: Dictionary, tap := -1) -> float:
	var hands := new()
	hands.size = layer.size
	layer.add_child(hands)
	hands.plan(old, now, a, b, tap)
	if hands.moves.is_empty():
		hands.queue_free()
		return 0.0
	var tween := hands.create_tween()
	var duration := 0.0
	for m in hands.moves:
		duration += m.seconds
		tween.tween_method(hands.animate.bind(m), 0.0, 1.0, m.seconds)
	tween.tween_callback(hands.queue_free)
	return duration


func add_move(seat: int, origin: Vector2, ids: Array, nodes: Dictionary, seconds: float, flip := false) -> void:
	var targets := []
	for id in ids:
		if nodes.has(id):
			var node: Control = nodes[id]
			node.modulate.a = 0
			targets.append(node)
	if targets.is_empty():
		return
	var end: Vector2 = targets[0].get_rect().get_center()
	var move := {"seat": seat, "origin": origin, "ids": ids, "targets": targets,
		"end": end, "seconds": seconds, "flip": flip, "row": false}
	if not moves.is_empty() and moves.back().seat == seat:
		var previous: Dictionary = moves.back()
		if not previous.row and previous.ids.size() == 1 and ids.size() == 1:
			var bridge: Vector2 = previous.end.lerp(origin, 0.36) + Vector2(0, -12)
			previous.exit = bridge
			move.entry = bridge
	moves.append(move)


func source(old: Dictionary, id: int) -> Vector2:
	return old[id].get_rect().get_center() if old.has(id) else FAR


func plan(old: Dictionary, now: Dictionary, a: Dictionary, b: Dictionary, tap: int) -> void:
	if a.is_empty():
		var backs := []
		for i in b.other_count:
			backs.append("back%d" % i)
		add_move(1, WALL, backs, now, 0.43)
		for i in range(0, b.hand.size(), 4):
			add_move(0, WALL, b.hand.slice(i, i + 4), now, 0.22, true)
		return
	if tap >= 0:
		add_move(0, source(old, tap), [tap], now, 0.16)
		return
	if not b.result.is_empty():
		var r: Dictionary = b.result
		add_move(r.winner, source(old, r.tile), [r.tile], now, 0.45)
		var rest: Array = r.hand.duplicate()
		rest.erase(r.tile)
		rest.sort()
		if not rest.is_empty():
			add_move(r.winner, FAR if r.winner else Vector2(624, 510), rest, now, 0.74, true)
			var row: Dictionary = moves.back()
			row.row = true
			row.end = row.end.lerp(row.targets.back().get_rect().get_center(), 0.5)
			row.erase("entry")
			moves[0].erase("exit")
		for id in r.ura_indicators:
			add_move(r.winner, now[id].get_rect().get_center() - Vector2(0, 177), [id], now, 0.48, true)
		return
	for id in b.sealed:
		if id not in a.sealed:
			add_move(0, source(old, id), [id], now, 0.22)
	for seat in 2:
		if b.rivers[seat].size() > a.rivers[seat].size():
			var id: int = b.last_discard
			add_move(seat, source(old, id), [id], now, 0.37, seat == 1)
		if b.riichi[seat] and not a.riichi[seat]:
			add_move(seat, Vector2(895, 510 if seat == 0 else 95), ["stick%d" % seat], now, 0.42)
		for i in b.melds[seat].size():
			var group: Dictionary = b.melds[seat][i]
			var added: Array = group.tiles.duplicate()
			if i < a.melds[seat].size():
				for id in a.melds[seat][i].tiles:
					added.erase(id)
			if group.get("claimed", -1) in added:
				add_move(seat, source(old, group.claimed), [group.claimed], now, 0.53)
				added.erase(group.claimed)
			for id in added:
				add_move(seat, source(old, id), [id], now, 0.25, seat == 1)
	for id in b.indicators:
		if id not in a.indicators:
			var flipper: int = b.actor if b.rinshan else b.dealer
			add_move(flipper, now[id].get_rect().get_center(), [id], now, 0.38, true)
	var wall: Vector2 = old.get("replacement_origin",Vector2(1140,135)) if b.rinshan else old.get("draw_origin",WALL)
	if b.drawn >= 0 and b.drawn != a.drawn:
		add_move(0, wall, [b.drawn], now, 0.38, true)
	elif b.actor == 1 and b.remaining < a.remaining:
		add_move(1, wall, ["back%d" % (b.other_count - 1)], now, 0.38)


func animate(value: float, move: Dictionary) -> void:
	step = move
	t = value
	if t >= 0.81:
		for node in step.targets:
			node.modulate.a = 1
	queue_redraw()


func _draw() -> void:
	if step.is_empty():
		return
	var side := 1.0 if step.seat == 0 else -1.0
	var travel := smoothstep(0.28, 0.79, t)
	if step.row:
		travel = smoothstep(0.26, 0.67, t)
	var grip := smoothstep(0.15, 0.28, t) * (1.0 - smoothstep(0.81, 0.9, t))
	var lift := sin(PI * travel)
	var point: Vector2 = step.origin.lerp(step.end, travel)
	var twist := 0.0
	if not step.row:
		var direction := clampf((step.end.x - step.origin.x) / 300.0, -1, 1)
		point += Vector2(10 * side, -14) * lift
		twist = (0.15 * direction - 0.09 * side) * lift
	var turn := smoothstep(0.42, 0.74, t)
	if t < 0.81:
		for i in step.targets.size():
			var dest: Vector2 = step.targets[i].get_rect().get_center()
			var p := point + (dest - Vector2(step.end)) * (1.0 if step.row else 0.1 + travel * 0.9)
			var id = step.ids[i]
			var scale_xy := Vector2.ONE
			if step.row:
				scale_xy = Vector2(1.1, 0.32 + 0.95 * turn)
				p.y += side * 19 * (1 - turn)
			elif step.flip:
				scale_xy.x = maxf(0.16, absf(cos(turn * PI)))
			draw_set_transform(p, twist, scale_xy * (1 + lift * 0.06))
			if typeof(id) == TYPE_STRING and id.begins_with("stick"):
				draw_rect(Rect2(-33, -5, 66, 10), Color.IVORY)
				draw_circle(Vector2.ZERO, 4, Color.FIREBRICK)
			elif typeof(id) == TYPE_STRING or (step.flip and turn < 0.5):
				draw_rect(Rect2(-18, -24, 36, 48), Color("c78d50"))
				draw_rect(Rect2(-15, -21, 30, 42), Color("7e482c"))
			else:
				draw_rect(Rect2(-18, -21, 36, 48), Color("a0805a"))
				draw_rect(Rect2(-18, -24, 36, 48), Color.IVORY)
				var face := Tiles.face(id)
				var ink := Color.FIREBRICK if Tiles.red(id) else Color("203858")
				if face.ends_with("索") and not Tiles.red(id):
					ink = Color("116049")
				for j in face.length():
					var baseline := 5 + j * 17 - (face.length() - 1) * 8
					draw_string(get_theme_default_font(), Vector2(-18, baseline), face[j],
						HORIZONTAL_ALIGNMENT_CENTER, 36, 14, ink)
	var rest := Vector2(point.x + 84 * side, 800 if side > 0 else -80)
	var wrist: Vector2 = step.get("entry", rest).lerp(point, smoothstep(0, 0.21, t))
	wrist = wrist.lerp(step.get("exit", rest), smoothstep(0.84, 1.0, t))
	var facing := PI if side < 0 else 0.0
	if step.row:
		var spread := maxf(25, (step.ids.size() - 1) * 22 - 8)
		for mirror in [-1.0, 1.0]:
			var contact := wrist + Vector2(mirror * spread, side * (19 - 13 * turn))
			draw_set_transform(contact, facing - mirror * side * 0.13, Vector2(mirror * side, 1))
			glove(grip * 0.36, side)
	else:
		draw_set_transform(wrist, facing + twist, Vector2.ONE)
		glove(grip, side)


func glove(grip: float, side: float) -> void:
	var leather := Color("835746") if side > 0 else Color("526065")
	var edge := leather.darkened(0.58)
	draw_line(Vector2(21, 79), Vector2(170, 830), edge, 68, true)
	draw_line(Vector2(38, 85), Vector2(187, 830), leather.darkened(0.48), 7, true)
	draw_rect(Rect2(-11, 70, 70, 17), leather.darkened(0.26))
	draw_rect(Rect2(-10, 73, 68, 2), Color("be975f"))
	for i in 4:
		var base := Vector2(i * 14 - 1, 40)
		var joint := base + Vector2(-8 + i * 3, -32 + 3 * i)
		var tip := joint + Vector2(10 + 13 * grip - i * 3, -26 + grip * 12 + i * 4)
		digit(base, joint, tip, leather, edge)
	draw_circle(Vector2(19, 49), 32, edge, true, -1, true)
	draw_circle(Vector2(19, 48), 30, leather, true, -1, true)
	digit(Vector2(2, 52), Vector2(-27, 35), Vector2(-39 + 23 * grip, 4), leather, edge)
	for i in 3:
		draw_line(Vector2(i * 12 + 3, 32), Vector2(i * 9 + 10, 60), leather.darkened(0.2), 2, true)


func digit(root: Vector2, joint: Vector2, tip: Vector2, color: Color, edge: Color) -> void:
	for radius in [9, 7]:
		var ink := edge if radius == 9 else color
		draw_line(root, joint, ink, radius * 2, true)
		draw_circle(joint, radius, ink, true, -1, true)
		draw_line(joint, tip, ink, radius * 2, true)
		draw_circle(tip, radius, ink, true, -1, true)
	draw_line(joint - Vector2(4, 0), joint + Vector2(4, 1), edge, 1, true)
