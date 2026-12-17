shader_type spatial;
// PS1 桌布：96 格像素的粗织纹，颜色压到 10 级，去掉原来的柔和光晕。
void fragment() {
	vec2 cell = floor(UV * vec2(96.0));
	float fiber = fract(52.982 * fract(dot(cell, vec2(0.06711, 0.00584))));
	float warp = mod(cell.x, 2.0) * 0.5;
	float weft = mod(cell.y, 2.0) * 0.5;
	vec3 cloth = mix(vec3(0.045, 0.075, 0.058), vec3(0.13, 0.22, 0.16),
		fiber * 0.7 + warp * 0.15 + weft * 0.15);
	ALBEDO = floor(cloth * 10.0) / 10.0;
	ROUGHNESS = 1.0;
}
