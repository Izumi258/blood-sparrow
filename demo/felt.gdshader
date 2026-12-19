shader_type spatial;

void fragment() {
	vec2 p = UV - vec2(0.5);
	// 经纬等距的正交织纹：经线、纬线各自交替，不再用 x+y 的对角明暗（视觉上像斜纹）。
	vec2 cell = floor(UV * vec2(512.0));
	float fiber = fract(52.982 * fract(dot(cell, vec2(0.06711, 0.00584))));
	float pool = 1.0 - smoothstep(0.08, 0.59, length(p * vec2(1.12, 0.94)));
	vec3 cloth = mix(vec3(.027,.060,.057),vec3(.112,.210,.176),pool);
	float rim = .5-max(abs(p.x),abs(p.y));
	cloth *= .58 + .42*smoothstep(.0,.037,rim);
	float warp = mod(cell.x, 2.0);
	float weft = mod(cell.y, 2.0);
	ALBEDO = cloth * (.88 + fiber * .14 + warp * .045 + weft * .045);
	ROUGHNESS = 0.98;
}
