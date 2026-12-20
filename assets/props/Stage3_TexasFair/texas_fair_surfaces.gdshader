shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

#include "res://assets/props/Stage3_TexasFair/texas_fair_bake.gdshaderinc"

uniform vec4 woodland_tint : source_color = vec4(0.40, 0.47, 0.31, 1.0);
uniform bool balloon_breeze = false;
uniform bool taper_cylinders = false;
uniform sampler2D ground_colors : filter_linear, repeat_disable;
uniform sampler2D ground_weights : filter_linear, repeat_disable;
uniform sampler2D fair_sun_depth : filter_linear, repeat_disable;
uniform sampler2D fairground_shade : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform sampler2D fair_sun_coverage : filter_linear, repeat_disable;

const vec2 PAVER_SIZE_METRES = vec2(0.46, 0.24);
const float JOINT_HALF_WIDTH_METRES = 0.007;
const int ASPHALT = 9;
const int RED_PAVERS = 10;
const int STADIUM_TREAD = 11;
const int TIMBER = 12;
const int WALKWAY = 13;
const int SERVICE_LANE = 14;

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

float joint_mask(vec2 grid, vec2 metre_size, vec2 footprint, float half_width) {
	vec2 seam = min(fract(grid), 1.0 - fract(grid)) * metre_size;
	vec2 filter_width = max(footprint * 0.5, vec2(0.0006));
	vec2 width = vec2(half_width);
	vec2 joint = 1.0 - smoothstep(width - filter_width, width + filter_width, seam);
	return max(joint.x, joint.y);
}

float painted_floor_shade(vec2 plan, float footprint) {
	if (footprint >= 0.57) {
		return 1.0;
	}
	// Continuous world-space variation keeps the ground from showing a
	// second grid underneath the actual paving joints.
	float broad_detail = 1.0 - smoothstep(0.12, 0.57, footprint);
	vec2 angled = mat2(vec2(0.91, 0.41), vec2(-0.41, 0.91)) * plan;
	float wash = grain(angled * 0.62) - 0.5;
	float shade = 1.0 + wash * broad_detail * 0.075;
	float fine_detail = 1.0 - smoothstep(0.04, 0.22, footprint);
	if (fine_detail > 0.0) {
		vec2 warped = plan + vec2(wash, -wash) * 0.48;
		float mottling = grain(warped * vec2(1.87, 1.43)) - 0.5;
		shade += mottling * fine_detail * 0.044;
	}
	return shade;
}

float packed_soil_shade(vec2 plan, float footprint) {
	// Broad irregular contours read as wear in the soil. Stretch the finer
	// marks along the path so they don't compete with the larger color shapes.
	vec2 warped = plan + vec2(grain(plan * 0.39), grain(plan * 0.35 + vec2(12.8, 5.2))) * 1.4;
	float packed = grain(warped * vec2(0.37, 0.18));
	float edge = max(0.018, footprint * 0.12);
	float contour = smoothstep(0.34 - edge, 0.34 + edge, packed)
		+ smoothstep(0.61 - edge, 0.61 + edge, packed);
	float scuff_detail = 1.0 - smoothstep(0.035, 0.19, footprint);
	float shade = 1.0 + (contour - 1.0) * 0.048;
	if (scuff_detail > 0.0) {
		float scuff = grain(mix(plan, warped, 0.20) * vec2(6.8, 2.8));
		float worn = smoothstep(0.65, 0.74, scuff) - smoothstep(0.68, 0.80, 1.0 - scuff);
		shade += worn * scuff_detail * 0.034;
	}
	return shade;
}

float paver_shade(vec2 plan, vec2 footprint) {
	float detail = 1.0 - smoothstep(0.055, 0.24, max(footprint.x, footprint.y));
	if (detail <= 0.0) {
		return 1.0;
	}
	vec2 pavers = plan / PAVER_SIZE_METRES;
	pavers.x += 0.5 * mod(floor(pavers.y), 2.0);
	float mortar = joint_mask(pavers, PAVER_SIZE_METRES, footprint, JOINT_HALF_WIDTH_METRES);
	return 1.0 - 0.18 * detail * mortar;
}

int legacy_surface(vec3 swatch) {
	// Scene bundles built before the floor material flags carry the
	// original 8-bit swatches in COLOR.rgb and an unset flag.
	ivec3 rgb = ivec3(round(swatch * 255.0));
	if (all(equal(rgb, ivec3(145, 135, 125)))) {
		return ASPHALT;
	}
	if (all(equal(rgb, ivec3(173, 125, 88)))) {
		return 1;
	}
	if (all(equal(rgb, ivec3(149, 77, 71)))) {
		return RED_PAVERS;
	}
	if (all(equal(rgb, ivec3(169, 92, 80))) || all(equal(rgb, ivec3(185, 107, 89)))) {
		return STADIUM_TREAD;
	}
	if (all(equal(rgb, ivec3(149, 105, 71))) || all(equal(rgb, ivec3(99, 74, 60)))) {
		return TIMBER;
	}
	return 0;
}

vec3 woodland_floor(vec3 paint, vec2 plan) {
	float bare = smoothstep(0.49, 0.76, grain(plan * 0.31));
	vec3 moss = mix(paint, woodland_tint.rgb * 0.94, 0.76);
	vec3 soil = mix(moss, moss * vec3(1.14, 0.86, 0.82), 0.53);
	return mix(moss, soil, bare);
}

void vertex() {
	if (taper_cylinders) {
		vec2 rims = INSTANCE_CUSTOM.rg;
		VERTEX.xz *= mix(rims.x, rims.y, VERTEX.y + 0.5);
		if (abs(NORMAL.y) < 0.5) {
			NORMAL = normalize(vec3(NORMAL.x, rims.x - rims.y, NORMAL.z));
		}
	}
	surface_type = int(round(COLOR.a * 255.0));
	if (surface_type == 0 && !balloon_breeze) {
		surface_type = legacy_surface(COLOR.rgb);
	}
	if (balloon_breeze) {
		float reach = smoothstep(0.7, 18.0, VERTEX.y);
		VERTEX.x += reach * sin(TIME * 0.92 + VERTEX.z * 0.08) * 0.82;
		VERTEX.z += reach * cos(TIME * 0.73 + VERTEX.x * 0.08) * 0.48;
	}
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

vec3 display_palette(vec3 swatch) {
	if (!OUTPUT_IS_SRGB) {
		return mix(swatch / 12.92, pow((swatch + 0.055) / 1.055, vec3(2.4)),
			step(vec3(0.04045), swatch));
	}
	return swatch;
}

vec3 base_paint(vec3 swatch) {
	float brightness = dot(swatch, vec3(0.2126, 0.7152, 0.0722));
	return mix(swatch, vec3(brightness), 0.17) * 0.61 + vec3(0.021, 0.018, 0.016);
}

vec3 dusty_paint(vec3 paint) {
	vec3 dusty = vec3(dot(paint, vec3(0.2126, 0.7152, 0.0722))) * vec3(1.08, 1.01, 0.89);
	return mix(paint, dusty, 0.32);
}

#include "res://assets/props/Stage3_TexasFair/texas_fair_plaza.gdshaderinc"

vec3 blended_floor(vec2 plan, vec2 ground_uv, vec2 footprint, float pixel_width, vec3 local_paint) {
	vec2 court = plan - vec2(0.0, 200.0);
	if (dot(court, court) < 32.0 * 32.0) {
		return plaza_floor(plan, court, footprint, pixel_width);
	}
	// Soften grid steps only beside the curbs. Keep a crisp cut between
	// turf and brick under the beveled edge of the smoothed blocks.
	vec4 mask = texture(ground_weights, ground_uv);
	float grass = mask.b;
	if (mask.a < 0.72) {
		vec2 tap = vec2(0.8) / GROUND_SIZE;
		vec2 across = vec2(tap.x, -tap.y);
		grass = (grass + texture(ground_weights, ground_uv + tap).b
			+ texture(ground_weights, ground_uv - tap).b
			+ texture(ground_weights, ground_uv + across).b
			+ texture(ground_weights, ground_uv - across).b) * 0.2;
	}
	if (grass >= 0.5) {
		vec3 turf = surface_type == 8 ? local_paint : base_paint(display_palette(vec3(159, 157, 93) / 255.0));
		return woodland_floor(turf, plan) * painted_floor_shade(plan, pixel_width);
	}
	vec2 irregularity = vec2(grain(plan * 0.57), grain(plan * 0.52 + vec2(13.1, 31.7))) - 0.5;
	vec2 uv = ground_uv + irregularity * 1.35 / GROUND_SIZE;
	vec3 paint = base_paint(display_palette(texture(ground_colors, uv).rgb));
	vec2 weights = texture(ground_weights, uv).rg;
	float shade = painted_floor_shade(plan, pixel_width);
	if (weights.g > 0.0) {
		paint = mix(paint, dusty_paint(paint), weights.g);
		shade = mix(shade, packed_soil_shade(plan, pixel_width), weights.g);
	}
	if (weights.r > 0.0) {
		shade *= mix(1.0, paver_shade(plan, footprint), weights.r);
	}
	return paint * shade;
}

void fragment() {
	vec3 normal = normalize(world_normal);
	vec2 plan = world_pos.xz;
	vec3 swatch = display_palette(COLOR.rgb);
	vec3 paint = base_paint(swatch);

	vec2 footprint = fwidth(plan);
	vec2 ground_uv = fair_baked_uv(plan);
	float pixel_width = max(footprint.x, footprint.y);
	bool ground_facing = normal.y > 0.54;
	bool at_ground = world_pos.y < 0.45;

	bool paving = surface_type == 2 || (surface_type == RED_PAVERS && at_ground);
	bool hard_ground = surface_type == ASPHALT || surface_type == STADIUM_TREAD
		|| ((surface_type == 4 || surface_type == TIMBER) && at_ground);

	bool mapped_surface = paving || surface_type == ASPHALT || surface_type == 1 || surface_type == 8;
	bool within_bake = all(greaterThanEqual(ground_uv, vec2(0.0)))
		&& all(lessThan(ground_uv, vec2(1.0)))
		&& world_pos.y >= -0.04 && world_pos.y <= 0.22;
	if (surface_type == WALKWAY || surface_type == SERVICE_LANE) {
		// New streets cross the original atlas. Keep its light and shade,
		// but lay the paving continuously over grass and older paving alike.
		paint *= painted_floor_shade(plan, pixel_width);
		paint *= (surface_type == WALKWAY ? paver_shade(plan, footprint) : packed_soil_shade(plan, pixel_width));
	} else if (ground_facing && mapped_surface && within_bake && !balloon_breeze) {
		paint = blended_floor(plan, ground_uv, footprint, pixel_width, paint);
	} else if (surface_type == 8) {
		paint = woodland_floor(paint, plan) * painted_floor_shade(plan, pixel_width);
	} else if (surface_type == 1 && ground_facing) {
		paint = dusty_paint(paint) * packed_soil_shade(plan, pixel_width);
	} else if (ground_facing && (paving || hard_ground)) {
		paint *= painted_floor_shade(plan, pixel_width);
		if (paving) {
			paint *= paver_shade(plan, footprint);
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
	// Precomputed from the complete fair, so shading remains consistent when
	// a district is displayed only through its simplified scenery.
	vec2 shadow_uv = ground_uv + world_pos.y * FAIR_SUN_UV;
	if (all(greaterThanEqual(shadow_uv, vec2(0.0))) && all(lessThan(shadow_uv, vec2(1.0)))) {
		float coverage = 0.0;
		if (world_pos.y < 0.60) {
			coverage = texture(fair_sun_coverage, shadow_uv).r;
			// New props use current world coordinates (tools/bake_texas_fair_details.gd).
			if (ground_facing && at_ground) {
				vec2 uv = (plan + vec2(416.0, 464.0)) / vec2(1088.0, 800.0);
				float nearby = 1.0 - smoothstep(155.0, 195.0, length(VERTEX));
				coverage = max(coverage, texture(fairground_shade, uv).r * nearby);
			}
		}
		if (world_pos.y > 0.22) {
			// Compare the elevated receiver per sample before blending the shadow.
			// Rotate the offsets so the fade does not follow the depth map's grid.
			vec2 across = vec2(0.33, 0.14) / GROUND_SIZE;
			vec2 along = vec2(-0.14, 0.33) / GROUND_SIZE;
			vec4 height = vec4(texture(fair_sun_depth, shadow_uv + across).r,
				texture(fair_sun_depth, shadow_uv - across).r,
				texture(fair_sun_depth, shadow_uv + along).r,
				texture(fair_sun_depth, shadow_uv - along).r) * 102.0;
			float elevated = dot(smoothstep(vec4(0.65), vec4(1.35), height - world_pos.y), vec4(0.25));
			coverage = mix(coverage, elevated, smoothstep(0.22, 0.60, world_pos.y));
		}
		paint *= 1.0 - 0.31 * coverage;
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
