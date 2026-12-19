extends Control
## 固定机位的分层布景。局内以 640 宽设计，标题画面拉近同一间屋子。
## 对手是分部绘制的二维角色：躯干与头部独立，支持凝视、思考、立直、受创、倒毙五种表演。
## 目标状态由 demo/table.gd 每帧刷新时设置，这里只负责平滑逼近并重绘。
var title_view := false

# —— 表演状态 ——
var mood := &"idle"
var gaze := 0.0
var lean := 0.0
var tension := 0.0
var hurt := 0.0
var slump := 0.0
var wound := 0.0
var surge := 0.0
var clock := 0.0
var fan_angle := 0.42
var breath_phase := 0.0
var reduced_effects := false
var aim_gaze := 0.0
var aim_lean := 0.0
var aim_tension := 0.0
var aim_slump := 0.0
var aim_wound := 0.0
var redraw_wait := 0.0
var glance_time := 0.0
var glance_side := 0.0
var neck_angle := 0.0
var chin := 0.0
var lens_sweep := 0.0
var gesture := &""
var gesture_age := 0.0
var gesture_duration := 0.0

## 头部绕颈部枢轴转动；局内以 640 宽设计。
const HEAD_PIVOT := Vector2(0, 64)

func poly(p: Array, color: String) -> void:
	var v := PackedVector2Array()
	for i in range(0,p.size(),2):
		v.append(Vector2(p[i],p[i+1]))
	draw_colored_polygon(v,Color(color))

func bar(x,y,w,h,c):
	draw_rect(Rect2(x,y,w,h),Color(c))

func wire(p: Vector2,q: Vector2,drop: float) -> void:
	var points := PackedVector2Array()
	for j in 25:
		var t := j/24.0
		points.append(p.lerp(q,t)+Vector2.DOWN*drop*4*t*(1-t))
	draw_polyline(points,Color("070708"),2)
	draw_polyline(points,Color("61412d"),0.45)

func basement() -> void:
	bar(-300,-50,1200,420,"08090a")
	for i in 28:
		var shade := Color("311f19").lerp(Color("0b0c0c"),i/28.0)
		draw_rect(Rect2(i*5,0,640-i*10,250),shade)
	for y in range(130,250,3):
		bar(0,y,640,3,Color("090909",clampf((y-130)/70.0,0,1)))
	for side in [-1,1]:
		var x: int = 320+side*198
		bar(x-10,0,19,160,"0b0808")
		bar(x-7,0,13,160,"39201a")
		bar(x-4,0,2,159,"72422a")
		for y in [22,74,115]:
			bar(x-12,y,24,7,"160f0e")
			bar(x-12,y,23,1,"603726")
			bar(x+3,y+2,4,3,"936042")
		for j in 4:
			bar(320+side*(145+j*8),40+j*5,3,70,"100e0e")
		for j in 3:
			bar(x+33 if side==1 else x-125,12+j*24,92,1,"231813")
		wire(Vector2(x,-9),Vector2(320+side*41,-7),45)
		wire(Vector2(x,17),Vector2(320+side*92,-4),27)
		wire(Vector2(x,36),Vector2(x+side*110,-10),37)
	# 旧排风扇与防护网。
	var hub := Vector2(458,54)
	for i in 12:
		draw_circle(hub,82-i*4,Color(.19,.47,.53,.016))
	draw_circle(hub,32,Color("070707"))
	for i in 4:
		place(hub,fan_angle+i*PI/2)
		poly([-1,0,6,-22,18,-19,18,-11,3,2],"394440")
		poly([6,-22,18,-19,18,-17,7,-21],"768479")
	place(hub)
	for r in [7,16,24,28,30]:
		draw_arc(Vector2.ZERO,r,0,TAU,24,Color("815536"),.65)
	for i in 8:
		draw_line(Vector2.ZERO,Vector2.from_angle(i*PI/4)*30,Color("231817"),1)
	bar(-4,-4,8,8,"39261e")
	# 符纸、抹灰剥落、旧电箱。
	place(Vector2(175,24),-.11)
	bar(0,0,23,56,"82613c")
	bar(2,2,19,51,"a17c51")
	bar(5,6,13,2,"571c11")
	bar(7,4,2,11,"571c11")
	bar(14,4,2,11,"571c11")
	for j in 6:
		bar(7+j%3,18+j*4,8-j%3,1,"382315")
		bar(11,18+j*4,2,4,"382315")
	bar(10,44,8,7,"7a2119")
	bar(12,46,4,3,"c0915b")


func lamp_beam() -> void:
	# 从吊灯两侧向下散开的光，风扇侧留冷色墙面。
	var power := 1.0-slump
	for i in 12:
		var span := 78.0+i*7.0
		draw_colored_polygon(PackedVector2Array([Vector2(-42,8),Vector2(42,8),
			Vector2(span,109),Vector2(-span,109)]),Color(0.98,0.63,0.30,0.009*power))
	for i in 32:
		var t := 0.0 if reduced_effects else clock
		var y := 12.0+fmod(i*37.4+t*(1.8+i%5),92.0)
		var x := sin(i*72.3)*(32+y*.69)+sin(t*.52+i)*3.0
		bar(x,y,.75,.55,Color(1,.81,.51,.36*power*sin(PI*(y-12)/92)))

## 大衣、手臂、领口与领带；局部坐标以胸前为原点。
func torso() -> void:
	poly([-91,117,-71,74,-28,62,25,62,68,71,85,117],"100e10")
	poly([-23,62,19,61,6,103,-3,107],"604533")
	poly([-9,78,-1,73,7,77,3,84,6,110,-9,109,-4,84],"691e17")
	poly([-29,61,-12,67,-1,74,-11,85],"ac8055")
	poly([27,62,14,65,0,74,11,82],"886543")
	poly([-73,76,-28,62,-41,71,-57,73,-84,108],"382526")
	poly([-30,63,-14,67,-6,108,-37,82,-29,78,-43,73],"302124")
	poly([24,62,43,72,30,78,36,80,6,108,16,65],"241a1d")
	poly([-73,76,-29,61,-17,65,-30,64,-66,76,-82,98],"885033")
	poly([25,62,68,71,79,94,65,73,37,67],"624431")
	poly([-41,73,-29,64,-15,68,-29,67],"865135")
	poly([13,68,24,62,41,72,24,65],"674431")
	poly([-9,78,-1,73,5,77,-3,76],"b7542e")
	for j in 6:
		for side in [-1,1]:
			var x: int = side*(39+4*j)
			draw_line(Vector2(x,77),Vector2(x*1.22,106),Color("392629"),.55)

## 头部各部件统一相对颈部枢轴绘制，便于整体转向与倾斜。
func hpoly(p: Array, color: String) -> void:
	var v := PackedVector2Array()
	for i in range(0,p.size(),2):
		v.append(Vector2(p[i],p[i+1])-HEAD_PIVOT)
	draw_colored_polygon(v,Color(color))

func hbar(x,y,w,h,c) -> void:
	draw_rect(Rect2(Vector2(x,y)-HEAD_PIVOT,Vector2(w,h)),Color(c))

func headline(a: Vector2,b: Vector2,c: String,w: float) -> void:
	draw_line(a-HEAD_PIVOT,b-HEAD_PIVOT,Color(c),w)

## 帽檐、头发、五官与眼镜。glint 随注视方向在镜片上滑动。
func head(dx: float, glint: float) -> void:
	hpoly([-18,37,-22,36,-20,49,-15,51,16,51,22,39,16,38],"5b3222")
	hpoly([-18,31,-12,20,13,22,18,34,14,54,5,67,-5,66,-15,52],"603626")
	hpoly([-17,34,-10,26,9,26,15,36,-6,42,-13,48],"976040")
	hpoly([-13,47,-6,46,-9,51,-4,62,-10,56],"bc7950")
	hpoly([14,44,8,50,12,55,4,65,14,56],"2f1b19")
	hpoly([-19,42,-22,28,-14,19,-3,16,13,19,21,29,16,43,12,30,4,26,-12,29],"0a090b")
	for i in 7:
		headline(Vector2(-12+i*4,25),Vector2(-6+i*3,19),"42291e",.8)
	hpoly([-10,23,-4,26,-8,39,-8,30,-17,40],"170f10")
	hpoly([-16,36,-10,34,-1,39,0,43,-11,45,-16,41],"35201b")
	hpoly([1,39,13,34,17,39,12,49,6,47],"211310")
	hpoly([-14,48,-9,49,-5,47,-10,54],"4b2b20")
	hpoly([7,48,15,45,9,55,5,51],"3b221c")
	for i in 3:
		headline(Vector2(-6,30+i*2),Vector2(7,29+i*2),"563122",.45)
	hbar(-18,41,36,1,"2b1710")
	for x in [-8,8]:
		draw_circle(Vector2(x,43)-HEAD_PIVOT,6.4,Color("855734"))
		draw_circle(Vector2(x,43)-HEAD_PIVOT,5.7,Color("0c090a"))
		draw_arc(Vector2(x,43)-HEAD_PIVOT,6.1,3.55,5.25,8,Color("dfab65"),.73)
		if lens_sweep > 0.0 and not reduced_effects:
			var offset: float = (0.5-lens_sweep)*15.0-x*.18
			if absf(offset) < 4.8:
				var r := sqrt(25.0-offset*offset)
				var mid := Vector2(x,43)-HEAD_PIVOT+Vector2(offset,0).rotated(.36)
				var ray := Vector2(0,r).rotated(.36)
				draw_line(mid-ray,mid+ray,Color("ffe0a88c"),1.6)
		headline(Vector2(x-4,44),Vector2(x,47),"301e18",1)
	var reflection := clampf(glint+dx,-2.5,2.5)
	for x in [-8,8]:
		var shine := (0.44 if x < 0 else 0.89)*(1.0-slump)
		hbar(x-1+reflection,39,3,1,Color("ffe3a1",shine))
		hbar(x-1+reflection,40,1,1,Color("ffca73",shine))
	hpoly([0,39,-4,51,1,53,4,51],"381f17")
	hpoly([0,40,1,50,-3,50],"b67345")
	var smirk := 3.0*expression(&"press")
	hpoly([-8,56,2,54,8,55-smirk,-3,57],"201112")
	if expression(&"strain") > .2:
		var stress := expression(&"strain")
		draw_circle(Vector2(0,56)-HEAD_PIVOT,2.3*stress,Color("210e0c"))
		hbar(14,47+gesture_age*5,1,2.5,Color("f8ce8e",stress*.78))
	hpoly([-9,58,-5,62,6,62,10,56,5,67,-4,67],"40241c")
	# 凝视与立直时镜片后浮出一点目光；倒下后熄灭。
	var focus := maxf(maxf(tension, lean),expression(&"press")) * (1.0 - slump)
	if focus > 0.25:
		for x in [-8,8]:
			draw_circle(Vector2(x+dx*0.7,43)-HEAD_PIVOT,1.15,
				Color(1.0,0.86,0.62,0.72*(focus-0.25)/0.75))
	if slump > 0.45:
		# 镜片裂纹与微张的嘴：死亡瞬间的定格。
		var ink := Color("20161a",clampf((slump-0.45)/0.55,0,1)*0.85)
		draw_line(Vector2(10,39)-HEAD_PIVOT,Vector2(6,47)-HEAD_PIVOT,ink,0.7)
		draw_line(Vector2(11,43)-HEAD_PIVOT,Vector2(15,46)-HEAD_PIVOT,ink,0.6)
		draw_circle(Vector2(-2,58)-HEAD_PIVOT,2.1,Color(0.06,0.03,0.03,0.7*(slump-0.45)/0.55))
	else:
		# 失血留下痕迹：伤势越重，嘴角的血痕越长。
		if wound > 0.35:
			var a := clampf((wound-0.35)/0.65,0.0,1.0)*0.78
			draw_line(Vector2(-9,55)-HEAD_PIVOT,Vector2(-11,60+wound*3)-HEAD_PIVOT,
				Color(0.44,0.06,0.05,a),1.1)

func _draw() -> void:
	# 每个变换显式合入画面缩放，保证两种构图共用几何。
	var scale_factor := 5.4 if title_view else 2.0
	var origin := Vector2(887,80) if title_view else Vector2(640,0)
	var base := origin-Vector2(320*scale_factor,0)
	bar(0,0,1280,720,"090908")
	origin_offset = base
	factor = scale_factor
	place(Vector2.ZERO)
	basement()
	place(Vector2(320,0))
	lamp_beam()
	character()
	place(Vector2(320,0))
	poly([-54,6,-41,-4,39,-4,54,6,40,10,-40,10],"42251a")
	poly([-51,6,-38,3,38,3,51,6,34,10,-34,10],"ce7733")
	bar(-36,5,72,2,"f3b85b")
	draw_circle(Vector2(0,7),6,Color("ffedb2"))
	bar(-320,106,640,8,"261713")
	bar(-320,106,640,1,"775136")
	if title_view:
		for i in 13:
			var x := (i-6)*11
			bar(x-5,91,10.7,15,"301912")
			bar(x-5,91,10,14,"85502b")
			bar(x-5,91,10,1.5,"eac88d")
			bar(x-4,93,1,11,"9c6232")
			bar(x+3,93,1,11,"714022")
	var rng := RandomNumberGenerator.new()
	rng.seed = 178
	for i in 430:
		var x := rng.randf_range(-226,226)
		var y := rng.randf_range(0,104)
		bar(x,y,rng.randf_range(.25,1.4),.5,"ffc88026")
	# 先还原画布坐标，让熄灯覆盖整个背景，避免只暗下右半边。
	draw_set_transform(Vector2.ZERO)
	if slump > 0.002:
		draw_rect(Rect2(0,0,1280,720),Color(0.02,0.012,0.01,0.6*slump))

## 把躯干与头部按当前表演姿态合成为一帧。
func character() -> void:
	var press := expression(&"press")
	var strain := expression(&"strain")
	var weigh := expression(&"weigh")
	var breath := sin(breath_phase)*(1.0-slump)*(1.0-press)
	var bob := breath*(1.2-0.5*tension)*(1.0-slump)
	# 受创是短促后仰，倒毙带一次逐渐消失的抽搐。
	var recoil := hurt*hurt*(2.6-1.1*hurt)
	var tremor := sin(clock*26.0)*hurt*1.2 + sin(clock*21.0)*slump*(1.0-slump)*2.0
	if reduced_effects:
		tremor = 0
	var sway := sin(clock*0.45)*(0.55+lean*0.9)*(1.0-slump)
	var sink := slump*26.0
	# 前压要能一眼看出：只露出上半身，纵向位移与轻微放大都放大到可见量级。
	var body := Vector2(sway+tremor+recoil*1.8, bob+sink-lean*4.2-recoil*1.2-surge*2.4)
	body += Vector2(-2.0*weigh,3.8*strain-3.5*press)
	var grow := 1.0+0.05*lean+0.035*surge+.042*press
	var squash := (1.0+0.014*breath*(1.0+tension)-0.12*slump)*grow
	var angle := slump*0.09
	var body_origin := origin_offset+(Vector2(320,0)+body)*factor
	var body_scale := Vector2((1.0-0.05*slump)*grow, squash)*factor
	draw_set_transform(body_origin, angle, body_scale)
	backlight(breath)
	torso()
	if wound > 0.2:
		# 领口的血迹，让“受过伤”在结算后仍然看得见。
		var stain := clampf((wound-0.2)/0.8,0.0,1.0)*0.5
		draw_circle(Vector2(-16,88),2.2+wound*2.2,Color(0.34,0.05,0.05,stain))
	# 头部绕颈部枢轴独立运动：思考歪头、凝视锁定、受创急甩、倒毙垂落。
	var glance := smoothstep(0.0,.34,glance_time)*smoothstep(0.0,.23,.84-glance_time)
	var turn := lerpf(gaze*2.8,glance_side*5.0,glance)-hurt*3.6
	var drop := chin+glance*4.5
	var tilt := neck_angle+glance*glance_side*.105
	# 先扫自己的牌，再往玩家的牌河看。施压则抬眼、收下巴、停住呼吸。
	var scan := sin(gesture_age*TAU)*weigh
	turn = lerpf(turn,0.0,press)+scan*5.6+strain*3.4
	tilt = lerpf(tilt,-.045,press)+scan*.10+strain*.14
	drop += 3.5*weigh-4.4*press+4.0*strain
	if mood == &"dead":
		turn = lerpf(turn,-2.4,slump)
	tilt += hurt*0.10+wound*0.02
	drop -= hurt*2.4
	drop += wound*2.6
	var head_origin := body_origin+(((HEAD_PIVOT+Vector2(turn,drop))*body_scale).rotated(angle))
	draw_set_transform(head_origin, angle+tilt, body_scale)
	head(turn*0.35, turn*.8+tension*0.8)
	draw_set_transform(Vector2.ZERO)


func react(cue: StringName, seconds: float) -> void:
	gesture = &"" if reduced_effects or mood == &"dead" else cue
	gesture_age = 0.0
	gesture_duration = seconds


func expression(cue: StringName) -> float:
	if gesture != cue or reduced_effects:
		return 0.0
	return smoothstep(0.0,.28,gesture_age)*(1.0-smoothstep(.70,1.0,gesture_age))


func watch_discard(column: int) -> void:
	if mood == &"dead" or reduced_effects:
		return
	glance_time = .84
	glance_side = clampf((column-2.5)/2.5,-1.0,1.0)


func move_neck(delta: float) -> void:
	var drop := 0.0
	var tilt := 0.008*sin(clock*0.6)
	match mood:
		&"stare":
			tilt = 0.018*sin(clock*0.85)
			drop = 1.6
		&"think":
			# 歪头明显一些，才读得出“在盘算”。
			tilt = 0.115+0.035*sin(clock*0.75)
			drop = 2.4
		&"riichi":
			tilt = -0.055
			drop = -3.2
		&"dead":
			tilt = 0.52
			drop = 9.5
	var weight := 1.0-exp(-delta*7.5)
	neck_angle = lerpf(neck_angle,tilt,weight)
	chin = lerpf(chin,drop,weight)

## 立直与受创时身后透出的压迫光：凝视偏冷，立直转暖，受创转血红。
func backlight(breath: float) -> void:
	var heat := clampf(tension*(0.55 if mood == &"stare" else 0.95)+hurt*0.9,0.0,1.0)
	if heat < 0.02:
		return
	var pulse := 0.78 if reduced_effects else 0.78+0.22*sin(clock*2.1)
	var tint := Color(0.58,0.76,0.92,0.040*heat*pulse) if mood == &"stare" else Color(1.0,0.66,0.3,0.052*heat*pulse)
	tint = tint.lerp(Color(1.0,0.22,0.14,0.16*hurt),clampf(hurt,0.0,1.0))
	for j in range(20,0,-1):
		var t := j/20.0
		draw_circle(Vector2(0,10),j*4.6*(1.0+0.05*breath),
			Color(tint.r,tint.g,tint.b,tint.a*(0.35+0.65*t)))

## 切换表演姿态。目标值由 _process 平滑逼近，避免姿态跳变。
func set_pose(name: StringName) -> void:
	if name == mood:
		return
	mood = name
	aim_gaze = 0.0
	match name:
		&"stare":
			aim_gaze = 0.18
			aim_lean = 0.42
			aim_tension = 0.72
			aim_slump = 0.0
		&"think":
			aim_gaze = -0.86
			aim_lean = 0.16
			aim_tension = 0.34
			aim_slump = 0.0
		&"riichi":
			lens_sweep = 0.0 if reduced_effects else 1.0
			aim_gaze = 0.48
			aim_lean = 0.86
			aim_tension = 1.0
			aim_slump = 0.0
			# 宣言瞬间向前一顿，比缓慢前压更有压迫感。
			surge = 1.0
		&"dead":
			gesture = &""
			glance_time = 0.0
			lens_sweep = 0.0
			aim_lean = 0.0
			aim_tension = 0.0
			aim_slump = 1.0
		_:
			aim_lean = 0.0
			aim_tension = 0.12
			aim_slump = 0.0
	queue_redraw()

## 失血受创：冲击强度 0..1，随后自行衰减。
func hit(strength := 0.7) -> void:
	gesture = &""
	hurt = clampf(hurt+strength,0.0,1.0)
	queue_redraw()


## 伤势 0..1：生命越少，姿态越沉、呼吸越重，并留下血迹。
func set_wound(value: float) -> void:
	aim_wound = clampf(value,0.0,1.0)

func reset() -> void:
	gesture = &""
	glance_time = 0.0
	lens_sweep = 0.0
	neck_angle = 0.0
	chin = 0.0
	mood = &"idle"
	gaze = 0.0
	lean = 0.0
	tension = 0.0
	hurt = 0.0
	slump = 0.0
	wound = 0.0
	surge = 0.0
	aim_gaze = 0.0
	aim_lean = 0.0
	aim_tension = 0.12
	aim_slump = 0.0
	aim_wound = 0.0
	queue_redraw()

func _process(delta: float) -> void:
	if gesture != &"":
		gesture_age += delta/maxf(gesture_duration,.01)
		if gesture_age >= 1.0 or reduced_effects:
			gesture = &""
	move_neck(delta)
	glance_time = 0.0 if reduced_effects else maxf(0.0,glance_time-delta)
	lens_sweep = maxf(0.0,lens_sweep-delta*1.65)
	clock += delta
	breath_phase = fmod(breath_phase + delta*(1.12+0.62*tension+0.55*wound),TAU)
	fan_angle = fmod(fan_angle + delta*(1.42+0.08*sin(clock*1.6))*(1.0-slump),TAU)
	hurt = maxf(0.0, hurt-delta*1.9)
	surge = maxf(0.0, surge-delta*2.4)
	var k := minf(1.0, delta*2.6)
	gaze = lerpf(gaze, aim_gaze, k)
	lean = lerpf(lean, aim_lean, k*0.8)
	tension = lerpf(tension, aim_tension, k*0.7)
	wound = lerpf(wound, aim_wound, k*0.4)
	# 倒毙是重力：先慢后快，不参与反向缓动。
	slump = move_toward(slump, aim_slump, delta*(0.30+0.9*slump))
	# 30 帧重绘足够顺滑，也避免整间布景每帧重画的浪费。
	redraw_wait += delta
	if redraw_wait >= 1.0/30.0:
		redraw_wait = 0.0
		queue_redraw()

var origin_offset: Vector2
var factor: float

func place(p: Vector2, angle := 0.0) -> void:
	draw_set_transform(origin_offset+p*factor,angle,Vector2.ONE*factor)
