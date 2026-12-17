shader_type spatial;

void fragment() {
	vec2 p = UV - vec2(0.5);
	vec2 cell = floor(UV * vec2(1800.0, 880.0));
	float fiber = fract(52.982 * fract(dot(cell, vec2(0.06711, 0.00584))));
	float pool = 1.0 - smoothstep(0.08, 0.66, length(p * vec2(1.12, 0.94)));
	vec3 cloth = mix(vec3(0.038, 0.117, 0.115), vec3(0.089, 0.31, 0.255), pool);
	ALBEDO = cloth * (0.90 + fiber * 0.19);
	ROUGHNESS = 0.98;
}
