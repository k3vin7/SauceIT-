shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;

uniform float age = 0.0;

// Three rolling scalloped fronts of plaster dust. The low layer trails the
// heavier fragments, the high layer rises into the opening above the cab.
float bank(vec2 p, float seed, float t) {
	float x = p.x + 0.18 * sin(t * 1.8 + seed);
	float cell = floor(x);
	float distance_to_bank = 2.0;
	for (int i = -1; i <= 1; i++) {
		float id = cell + float(i);
		float lift = 0.24 * sin(id * 7.31 + seed + t);
		float dx = x - id - 0.5;
		float radius = 0.08 * sin(id * 2.7 + seed);
		float d = length(vec2(dx, max(0.0, p.y - lift))) - radius;
		distance_to_bank = min(distance_to_bank, d);
	}
	return distance_to_bank + 0.04 * sin(x * 12.0 + t);
}

void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y);
	float t = min(age, 3.0);
	float spread = mix(0.16, 0.97, smoothstep(0.0, 1.12, t));
	float rise = mix(0.24, 0.61, smoothstep(0.0, 0.62, t));
	float falloff = pow(abs(p.x), 3.0) * 0.33;
	float high = bank(vec2(p.x * 3.7, (p.y - rise + falloff) * 4.0), 4.2, t);
	float mid = bank(vec2(p.x * 5.8, (p.y - rise * 0.78 + falloff) * 5.3), 2.4, t);
	float low = bank(vec2(p.x * 7.3, (p.y - rise * 0.45 + falloff) * 7.1), 0.5, t);
	vec3 color = mix(vec3(0.74,0.62,0.48), vec3(0.88,0.78,0.62), smoothstep(0.48,0.63,high));
	color = mix(color, vec3(0.65,0.51,0.41), 1.0 - smoothstep(0.59,0.64,mid));
	color = mix(color, vec3(0.52,0.40,0.34), 1.0 - smoothstep(0.59,0.65,low));
	float sun = smoothstep(0.05, 0.76, p.y);
	ALBEDO = color * mix(vec3(0.80, 0.76, 0.74), vec3(1.04, 1.02, 1.0), sun);
	ALPHA = (1.0 - smoothstep(0.60,0.77,high)) * (1.0 - smoothstep(spread * 0.82, spread, abs(p.x)))
		* smoothstep(0.0, 0.14, t);
}
