shader_type spatial;

float grain(vec2 p) {
	return fract(52.982 * fract(dot(floor(p),vec2(0.06711,0.00584))));
}

void fragment() {
	// 顺着每一根木框的长边切纹，边缘留两道嵌线。
	vec2 p = floor(UV * vec2(640.,80.)) / vec2(640.,80.);
	float v = p.y * 59. + sin(p.x*17.+p.y*3.)*.52 + sin(p.x*6.+p.y*7.)*1.4;
	float g = grain(vec2(p.x*5.,v))*.25 + grain(vec2(p.x*82.,v*1.8))*.12;
	vec3 wood = mix(vec3(.115,.063,.046),vec3(.31,.173,.085),g+.11*sin(v));
	float edge = min(UV.y,1.-UV.y);
	wood *= .64 + .36*smoothstep(.0,.17,edge);
	if (abs(edge-.10)<.009) wood = vec3(.35,.22,.113);
	if (abs(edge-.125)<.012) wood *= .36;
	ALBEDO = wood;
	ROUGHNESS = .70 + .24*g;
}
