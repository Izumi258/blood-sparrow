extends Node3D

# y=0 为木框顶面。84 毫米液柱分成十二格，每格 7 毫米。
const STEP := 0.007
const BOTTOM := 0.032
var liquid: MeshInstance3D
var level := -1.0
var target := -1
var animation: Tween
var led := Label3D.new()


func cylinder(radius: float, height: float, y: float, tint: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	# PS1 低多边形：六棱柱当玻璃罐与液体，侧面是硬折面。
	mesh.radial_segments = 6
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	node.mesh = mesh
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = tint
	if tint.a < 1.0:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.render_priority = 1
	node.material_override = material
	node.position.y = y
	add_child(node)
	return node


func mount(desk, seat: int) -> void:
	name = "BloodJar%d" % seat
	desk.add_child(self)
	# 远端底座旋转后向近侧延伸约 33 mm，避开首格托盘远边 z=-54 mm。
	position = Vector3(-0.366,0.012,0.066) if seat==0 else Vector3(0.366,0.012,-0.091)
	rotation.y = atan2(-position.x,desk.camera.position.z-position.z)
	var metal := Color("815434")
	desk.box(self,Vector3(0,0.014,0),Vector3(0.060,0.028,0.043),metal)
	desk.box(self,Vector3(0,0.014,0.022),Vector3(0.048,0.024,0.002),Color("120906"))
	led.position = Vector3(0,0.014,0.024)
	led.font_size = 32
	led.pixel_size = 0.00064
	led.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	led.outline_size = 0
	led.modulate = Color("ff5136")
	add_child(led)
	cylinder(0.019,STEP*12,BOTTOM+STEP*6,Color("dff1f018"))
	liquid = cylinder(0.017,STEP*12,BOTTOM+STEP*6,Color("a80d20"))
	for y in [0.030,0.118]:
		cylinder(0.022,0.006,y,metal)
		cylinder(0.0224,0.001,y+0.002,Color("dea875"))
	cylinder(0.008,0.006,0.124,metal)
	for i in range(1,12):
		var length := 0.012 if i%3==0 else 0.006
		desk.box(self,Vector3(0.012-length/2,BOTTOM+i*STEP,0.019),
			Vector3(length,0.0009,0.0006),Color("ffe5a7"))


# 罐里装的是已经被抽走的血：满血 12 时空罐，生命越低液面越高，满罐即死。
# 数值仍旧是 life，这里只是把「剩下多少」换成「被抽走多少」。
func sync(life: int, snap := false) -> void:
	var drawn := clampi(12 - life, 0, 12)
	if target == drawn and not snap:
		return
	target = drawn
	led.text = "%02d" % drawn
	if animation:
		animation.kill()
	if snap or level < 0:
		fill(drawn)
	else:
		animation = create_tween()
		animation.tween_method(fill, level, float(drawn), 0.45)


func fill(value: float) -> void:
	level = value
	liquid.visible = value>0
	liquid.scale.y = maxf(value/12.0,0.0001)
	liquid.position.y = BOTTOM+value*STEP*0.5
