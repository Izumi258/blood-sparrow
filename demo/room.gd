extends Control

var life: Array
var remaining := -1
const DIGITS := [63,6,91,79,102,109,125,7,127,111]
const SEGMENTS := [Rect2(2,0,10,2), Rect2(12,2,2,8), Rect2(12,12,2,8),
	Rect2(2,20,10,2), Rect2(0,12,2,8), Rect2(0,2,2,8), Rect2(2,10,10,2)]


func display_at(pos: Vector2, number: int) -> void:
	draw_rect(Rect2(pos-Vector2(3,2), Vector2(60,36)), Color("52382a"))
	draw_rect(Rect2(pos, Vector2(54,32)), Color("100706"))
	for i in 2:
		var digit := number / 10 if i == 0 else number % 10
		for j in 7:
			var rect: Rect2 = SEGMENTS[j]
			rect.position += pos + Vector2(10+i*20,5)
			draw_rect(rect, Color("ff5944") if DIGITS[digit] & (1<<j) else Color("2d1411"))

# 构图占位，保留中间的对手剪影和吊灯，两侧留给牌局操作。
func polygon(points: Array, tint: String) -> void:
	var vertices := PackedVector2Array()
	for i in range(0,points.size(),2):
		vertices.append(Vector2(points[i],points[i+1]))
	draw_colored_polygon(vertices, Color(tint))


func _draw() -> void:
	draw_rect(Rect2(0,0,1280,134), Color("0c0908"))
	for x in [349,912]:
		draw_rect(Rect2(x,0,16,134), Color("241411"))
		draw_rect(Rect2(x+3,0,3,134), Color("43231b"))
		for y in [18,92]:
			draw_rect(Rect2(x-3,y,22,9), Color("341c15"))
	for i in range(30,0,-1):
		draw_circle(Vector2(640,13),i*8, Color("ce642408"))
	draw_rect(Rect2(0,134,1280,13), Color("41261a"))
	draw_rect(Rect2(0,135,1280,2), Color("885336"))
	draw_rect(Rect2(0,144,1280,3), Color("160e0b"))
	polygon([531,135,551,97,606,83,668,83,727,96,750,135],"170f10")
	polygon([612,85,640,99,669,85,648,135,632,135],"80533a")
	polygon([631,103,640,98,648,103,644,111,648,135,633,135,636,111],"46120d")
	for side in [-1,1]:
		draw_set_transform(Vector2(640,0),0,Vector2(side,1))
		polygon([22,82,51,96,41,103,53,108,19,135,10,135],"322021")
		polygon([72,109,92,112,122,129,114,137,76,130],"61311f")
		for i in 4:
			draw_rect(Rect2(99+i*6,125+i,5,16-i),Color("975336"))
	draw_set_transform(Vector2(640,0))
	polygon([-30,53,-22,31,14,28,30,45,24,78,11,93,-9,93,-24,79],"64341f")
	polygon([-23,54,-14,36,9,38,13,58,2,71,-19,73],"aa6842")
	polygon([-30,61,-34,44,-25,28,-6,22,19,25,33,39,28,63,19,44,6,35,-16,40,-24,57],"100c0a")
	polygon([-3,63,1,55,6,74,-4,74],"391d14")
	draw_line(Vector2(-9,81),Vector2(10,80),Color("23120d"),3)
	draw_rect(Rect2(-26,57,52,3),Color("20110b"))
	for x in [-14,14]:
		draw_circle(Vector2(x,61),12,Color("110b08"))
		draw_circle(Vector2(x,61),9,Color("271916"))
	draw_rect(Rect2(14,53,6,4),Color("ffe0a1"))
	draw_rect(Rect2(19,56,3,2),Color("fff1be"))
	draw_circle(Vector2(0,5),11,Color("ffe4ad"))
	polygon([-86,9,-62,0,62,0,86,9,60,12,20,8,-20,8,-60,12],"8d4824")
	draw_rect(Rect2(-68,6,136,2),Color("efac56"))
	draw_set_transform(Vector2.ZERO)
	for side in [-1,1]:
		for i in 4:
			var start := Vector2(640+side*(42+i*10),100+i*3)
			draw_line(start,start+Vector2(6*side,23), Color("49281f"),1)
	draw_rect(Rect2(650,54,7,2), Color("ffce88"))
	display_at(Vector2(49,357), life[0])
	display_at(Vector2(1173,244), life[1])
	if remaining >= 0:
		draw_rect(Rect2(572,270,136,59), Color("100e0d"))
		draw_rect(Rect2(575,273,130,53), Color("392a22"))
		for x in [582,684]:
			for y in [280,310]:
				draw_rect(Rect2(x,y,14,9), Color("d69b50") if (x==582)==(y==280) else Color("841e20"))
		display_at(Vector2(613,278), remaining)
