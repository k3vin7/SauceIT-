shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform vec4 woodland_tint : source_color = vec4(0.40, 0.47, 0.31, 1.0);
uniform bool balloon_breeze = false;

const vec2 PAVER_SIZE_METRES = vec2(0.46, 0.24);
const float JOINT_HALF_WIDTH_METRES = 0.007;

varying vec3 world_pos;
varying vec3 world_normal;
varying flat int surface_type;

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

vec3 woodland_floor(vec3 paint, vec2 plan) {
	// Keep all sizes in world meters and fade each detail layer at its own
	// pixel footprint. The ground keeps its grain from a standing viewpoint.
	vec2 angled = mat2(vec2(0.82, 0.57), vec2(-0.57, 0.82)) * plan;
	float footprint = max(length(dFdx(plan)), length(dFdy(plan)));
	float field = grain(angled * 0.10);
	float patches = grain(plan * 0.66 + vec2(0.4, 2.1));
	float bare = smoothstep(0.44, 0.74, patches * 0.70 + field * 0.30);
	vec3 moss = mix(paint, woodland_tint.rgb * 0.94, 0.76);
	vec3 soil = mix(moss, moss * vec3(1.14, 0.86, 0.82), 0.64);
	vec3 floor_color = mix(moss, soil, bare);
	float shade = 0.95 + field * 0.12;
	if (footprint < 0.42) {
		float crumbs = grain(angled * 3.7) - 0.5;
		shade += crumbs * (1.0 - smoothstep(0.14, 0.42, footprint)) * 0.20;
	}
	float fine = 1.0;
	if (footprint < 0.085) {
		float grit = grain(plan * 17.0) - 0.5;
		fine += grit * (1.0 - smoothstep(0.020, 0.085, footprint)) * 0.23;
	}
	if (footprint < 0.043) {
		float flecks = smoothstep(0.55, 0.87, grain(angled * 31.0));
		fine += (flecks - 0.15) * (1.0 - smoothstep(0.011, 0.043, footprint)) * 0.19;
	}
	floor_color *= shade * fine;
	return floor_color;
}

void vertex() {
	surface_type = int(round(COLOR.a * 255.0));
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
	vec3 swatch = COLOR.rgb;
	if (!OUTPUT_IS_SRGB) {
		swatch = mix(swatch / 12.92, pow((swatch + 0.055) / 1.055, vec3(2.4)),
			step(vec3(0.04045), swatch));
	}
	float brightness = dot(swatch, vec3(0.2126, 0.7152, 0.0722));
	vec3 paint = mix(swatch, vec3(brightness), 0.17) * 0.61 + vec3(0.021, 0.018, 0.016);

	if (surface_type == 1) {
		float field = grain(plan * 0.016) * 0.72 + grain(plan * 0.079) * 0.28;
		float detail = 1.0 - smoothstep(0.10, 0.65, length(fwidth(plan)));
		paint = mix(paint * vec3(0.64, 0.77, 0.70), paint * vec3(1.12, 1.02, 0.91), field);
		paint *= 0.93 + (detail > 0.0 ? 0.17 * grain(plan * 1.6) * detail : 0.0);
	} else if (surface_type == 8) {
		paint = woodland_floor(paint, plan);
	} else if (surface_type == 2 && abs(normal.y) > 0.62) {
		// Use world-space derivatives so a staggered row boundary doesn't
		// widen the mortar where the horizontal brick coordinate jumps.
		vec2 footprint = fwidth(plan);
		float detail = 1.0 - smoothstep(0.055, 0.15, max(footprint.x, footprint.y));
		if (detail > 0.0) {
			vec2 pavers = plan / PAVER_SIZE_METRES;
			pavers.x += 0.5 * mod(floor(pavers.y), 2.0);
			vec2 seam = min(fract(pavers), 1.0 - fract(pavers)) * PAVER_SIZE_METRES;
			vec2 filter_width = max(footprint * 0.5, vec2(0.0006));
			vec2 joint_width = vec2(JOINT_HALF_WIDTH_METRES);
			vec2 mortar = 1.0 - smoothstep(joint_width - filter_width,
				joint_width + filter_width, seam);
			paint *= 1.0 + detail * (0.11 * (hash(floor(pavers)) - 0.5) - 0.18 * max(mortar.x, mortar.y));
		}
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
		float detail = 1.0 - smoothstep(0.15, 0.95, length(fwidth(leaves)));
		if (detail > 0.0) {
			float mottling = grain(leaves) * 0.72 + grain(leaves * 3.05) * 0.28;
			paint *= mix(1.0, mix(0.80, 1.17, mottling), detail);
		}
	}
	ALBEDO = paint;
	ROUGHNESS = 1.0;
	if (surface_type == 7) {
		EMISSION = swatch * 1.27;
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
