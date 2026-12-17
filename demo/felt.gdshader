shader_type spatial;

void fragment() {
	vec2 p = UV - vec2(0.5);
	vec2 cell = floor(UV * vec2(692.0, 336.0));
	float fiber = fract(52.982 * fract(dot(cell, vec2(0.06711, 0.00584))));
	float pool = 1.0 - smoothstep(0.08, 0.66, length(p * vec2(1.12, 0.94)));
	vec3 cloth = mix(vec3(0.041, 0.055, 0.038), vec3(0.18, 0.228, 0.146), pool);
	float warp = mod(cell.x + cell.y, 2.0);
	ALBEDO = cloth * (0.81 + fiber * 0.2 + warp * 0.15);
	ROUGHNESS = 0.98;
}
