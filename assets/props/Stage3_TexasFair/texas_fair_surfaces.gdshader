shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform vec4 tint : source_color = vec4(1.0);
uniform int surface_type = 0;
uniform bool balloon_breeze = false;

varying vec3 world_pos;
varying vec3 world_normal;

float hash(vec2 cell) {
	vec3 p = fract(vec3(cell.xyx) * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float grain(vec2 coordinate) {
	vec2 cell = floor(coordinate);
	vec2 blend = fract(coordinate);
	blend = blend * blend * (3.0 - 2.0 * blend);
	return mix(mix(hash(cell), hash(cell + vec2(1.0, 0.0)), blend.x),
		mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0, 1.0)), blend.x), blend.y);
}

void vertex() {
	if (balloon_breeze) {
		float reach = smoothstep(0.7, 18.0, VERTEX.y);
		VERTEX.x += reach * sin(TIME * 0.92 + VERTEX.z * 0.08) * 0.82;
		VERTEX.z += reach * cos(TIME * 0.73 + VERTEX.x * 0.08) * 0.48;
	}
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 normal = normalize(world_normal);
	vec2 plan = world_pos.xz;
	float brightness = dot(tint.rgb, vec3(0.2126, 0.7152, 0.0722));
	vec3 paint = mix(tint.rgb, vec3(brightness), 0.17) * 0.61 + vec3(0.021, 0.018, 0.016);

	if (surface_type == 1) {
		float field = grain(plan * 0.016) * 0.72 + grain(plan * 0.079) * 0.28;
		float detail = 1.0 - smoothstep(0.10, 0.65, length(fwidth(plan)));
		paint = mix(paint * vec3(0.64, 0.77, 0.70), paint * vec3(1.12, 1.02, 0.91), field);
		paint *= 0.93 + 0.17 * grain(plan * 1.6) * detail;
	} else if (surface_type == 2 && abs(normal.y) > 0.62) {
		vec2 pavers = plan / vec2(2.8, 2.5);
		pavers.x += 0.5 * mod(floor(pavers.y), 2.0);
		vec2 seam = min(fract(pavers), 1.0 - fract(pavers));
		vec2 mortar = 1.0 - smoothstep(vec2(0.016), vec2(0.042) + fwidth(pavers), seam);
		float detail = 1.0 - smoothstep(0.10, 0.42, length(fwidth(pavers)));
		paint *= 1.0 + detail * (0.13 * (hash(floor(pavers)) - 0.5) - 0.20 * max(mortar.x, mortar.y));
	} else if (surface_type == 3) {
		float ripples = grain(plan * vec2(0.42, 0.16)) * 0.73
			+ 0.27 * sin(plan.x * 1.38 + plan.y * 0.57 + TIME * 1.4);
		paint = mix(paint * 0.74, paint * 1.26 + vec3(0.02, 0.08, 0.10), clamp(ripples, 0.0, 1.0));
	} else if (surface_type == 4 && abs(normal.y) < 0.40) {
		vec2 wall = vec2(abs(normal.x) > abs(normal.z) ? world_pos.z : world_pos.x, world_pos.y);
		paint *= mix(0.87, 1.06, grain(wall * vec2(0.21, 0.23)));
		paint *= mix(0.76, 1.0, smoothstep(-0.25, 2.2, world_pos.y));
	} else if (surface_type == 5) {
		float patina = grain(plan * 0.64 + world_pos.y * vec2(0.19, 0.42));
		paint *= mix(0.86, 1.07, patina);
	} else if (surface_type == 6) {
		vec2 leaves = plan * 0.76 + world_pos.y * vec2(0.36, 0.62);
		float mottling = grain(leaves) * 0.72 + grain(leaves * 3.05) * 0.28;
		float detail = 1.0 - smoothstep(0.15, 0.95, length(fwidth(leaves)));
		paint *= mix(1.0, mix(0.80, 1.17, mottling), detail);
	}
	ALBEDO = paint;
	ROUGHNESS = 1.0;
	if (surface_type == 7) {
		EMISSION = tint.rgb * 1.27;
	} else {
		EMISSION = paint * (surface_type == 3 ? 0.39 : 0.27);
	}
}

void light() {
	float facing = max(dot(NORMAL, LIGHT), 0.0);
	float band = 0.17 * step(0.04, facing) + 0.30 * step(0.32, facing)
		+ 0.44 * step(0.63, facing);
	float lit = smoothstep(0.14, 0.82, ATTENUATION);
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * band * lit / PI;
	if (surface_type == 5) {
		vec3 half_vector = normalize(LIGHT + VIEW);
		float enamel = smoothstep(0.96, 0.995, max(dot(NORMAL, half_vector), 0.0));
		DIFFUSE_LIGHT += LIGHT_COLOR * enamel * lit * 0.055;
	}
}
