shader_type spatial;
varying vec3 pos;
void vertex() { pos = VERTEX; }
float grit(vec3 p) {
	return fract(sin(dot(floor(p),vec3(23.3,59.1,31.7)))*14785.13);
}
void fragment() {
	vec3 p = pos*vec3(290.,130.,32.);
	float wear = grit(p)*0.43+grit(p/5.)*0.34+grit(p/12.)*0.23;
	float rim = smoothstep(0.46,0.5,max(abs(pos.x),abs(pos.y)));
	vec3 paint = vec3(0.29,0.325,0.27)*(0.65+wear*0.55);
	ALBEDO = mix(paint,vec3(0.39,0.19,0.085),smoothstep(0.69,0.78,wear+rim*0.21));
	ROUGHNESS = 0.87;
}
