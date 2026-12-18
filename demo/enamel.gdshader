shader_type spatial;

varying vec3 pos;
void vertex() { pos = VERTEX; }

// 格子内共用同一随机值，磨损不再是平滑噪点。
float grit(vec3 p) {
	return fract(sin(dot(floor(p),vec3(23.3,59.1,31.7)))*14785.13);
}

void fragment() {
	// 面板是缩放后的单位方块：用 UV 拉出 80×36 的像素格，格内颜色一致。
	vec2 px = floor(UV*vec2(80.0,36.0));
	vec3 p = vec3(px,floor(pos.z*16.0));
	float wear = grit(p*3.0)*0.43+grit(p)*0.34+grit(p/3.0)*0.23;
	float rim = smoothstep(0.46,0.5,max(abs(pos.x),abs(pos.y)));
	// 底色只在少量绿色里跳动；掉漆用硬边色块，避免大面积花斑。
	vec3 paint = vec3(0.30,0.335,0.28)*(0.78+wear*0.34);
	vec3 col = mix(paint,vec3(0.40,0.20,0.09),step(0.78,wear+rim*0.12));
	// 压到 12 级色阶，去掉平滑渐变。
	ALBEDO = floor(col*12.0+0.5)/12.0;
	ROUGHNESS = 0.93;
}
