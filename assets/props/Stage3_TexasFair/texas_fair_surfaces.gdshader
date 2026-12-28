shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

#include "res://assets/cartoon/prop_metal.gdshaderinc"
#include "res://assets/props/Stage3_TexasFair/texas_prop_toon.gdshaderinc"

#include "res://assets/props/Stage3_TexasFair/texas_fair_bake.gdshaderinc"

uniform vec4 woodland_tint : source_color = vec4(0.40, 0.47, 0.31, 1.0);
uniform bool balloon_breeze = false;
uniform bool taper_cylinders = false;
uniform sampler2D fair_sun_depth : filter_linear, repeat_disable;
uniform sampler2D fairground_shade : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform vec4 shade_rect = vec4(0.0, 0.0, 1.0, 1.0);
uniform bool in_side_court = false;
uniform sampler2D court_edge_shade : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform vec4 court_edge_rect = vec4(0.0, 0.0, 1.0, 1.0);
uniform sampler2D fair_sun_coverage : filter_linear, repeat_disable;

const int ASPHALT = 9;
const int RED_PAVERS = 10;
const int STADIUM_TREAD = 11;
const int TIMBER = 12;
const int WALKWAY = 13;
const int SERVICE_LANE = 14;
const int PROMENADE = 15;
const int INLAY = 16;
const int SOD = 17;
const int EARTH = 18;
const int DECK = 19;
const int FIELD = 20;
const int TERRACE = 21;
const int CURB = 22;
const int PATIO = 23;
const int ROAD_TRIM = 24;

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

// Integrate the joint over a pixel. A seam thinner than the pixel fades
// to its coverage, instead of spreading into a broad grey line at grazing angles.
float joint_mask(vec2 grid, vec2 metre_size, vec2 footprint, float half_width) {
	vec2 seam = abs(fract(grid + 0.5) - 0.5) * metre_size;
	vec2 radius = max(footprint * 0.5, vec2(0.0007));
	vec2 lo = max(seam - radius, vec2(-half_width));
	vec2 hi = min(seam + radius, vec2(half_width));
	vec2 joint = max(hi - lo, vec2(0.0)) / (radius * 2.0);
	return max(joint.x, joint.y);
}

float painted_floor_shade(vec2 plan, float footprint) {
	// A single, light stone grain. Leave the larger shapes to the paving
	// courses and the cast shadows, especially at a low viewing angle.
	if (footprint >= 0.32) {
		return 1.0;
	}
	vec2 axis = mat2(vec2(0.91, 0.41), vec2(-0.41, 0.91)) * plan;
	float detail = 1.0 - smoothstep(0.045, 0.32, footprint);
	return 1.0 + (grain(axis * 1.46) - 0.5) * 0.041 * detail;
}

float packed_soil_shade(vec2 plan, float footprint) {
	if (footprint >= 0.38) {
		return 1.0;
	}
	// Small patches of earth and scattered chips. Keep an even scale in
	// both directions, so the yard reads the same from every approach.
	vec2 axis = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * plan;
	float wear = grain(axis * 1.16);
	float soft = 0.04 + footprint * 0.48;
	float patches = smoothstep(0.30 - soft, 0.30 + soft, wear)
		+ smoothstep(0.68 - soft, 0.68 + soft, wear) - 1.0;
	float shade = 1.0 + patches * 0.025 * (1.0 - smoothstep(0.08, 0.38, footprint));
	if (footprint < 0.075) {
		vec2 cell = axis * 4.3 + vec2(wear, -wear) * 1.4;
		float seed = hash(floor(cell));
		vec2 offset = (fract(vec2(11.1, 31.7) * seed) - 0.5) * 0.55;
		vec2 p = abs(fract(cell) - 0.5 - offset);
		float edge = max(p.x, p.y) + 0.46 * min(p.x, p.y);
		float aa = max(0.008, footprint * 2.4);
		float radius = 0.055 + 0.105 * fract(17.93 * seed);
		float chip = 1.0 - smoothstep(radius - aa, radius + aa, edge);
		chip *= smoothstep(0.30, 0.64, fract(seed * 5.31 + wear));
		shade += (seed - 0.5) * 0.20 * chip * (1.0 - smoothstep(0.012, 0.075, footprint));
	}
	return shade;
}

// Running courses only on footpaths. The broad plazas use honed stone
// with sparse, low contrast expansion joints. Both use world metres.
float paving_finish(vec2 plan, vec2 footprint, bool path) {
	float pixel = max(footprint.x, footprint.y);
	float shade = painted_floor_shade(plan, pixel);
	float detail = 1.0 - smoothstep(0.045, path ? 0.22 : 0.32, pixel);
	if (detail > 0.0) {
		vec2 unit = path ? vec2(1.12, 0.56) : vec2(2.8, 1.4);
		vec2 pos = plan / unit;
		pos.x += 0.5 * mod(floor(pos.y), 2.0);
		float seam = joint_mask(pos, unit, footprint, path ? 0.006 : 0.008);
		float tone = (hash(floor(pos)) - 0.5) * (path ? 0.024 : 0.017);
		shade *= 1.0 + detail * (tone - seam * (path ? 0.135 : 0.105));
	}
	return shade;
}

int legacy_surface(vec3 swatch) {
	// Scene bundles built before the floor material flags carry the
	// original 8-bit swatches in COLOR.rgb and an unset flag.
	int key = prop_swatch(swatch);
	// FairTint iron, steel and the canteen stainless palette in existing bundles.
	if (key == 0x3f4c53 || key == 0x607079 || key == 0xb6bcb9 || key == 0xe2e3d9 || key == 0x929b99) {
		return PROP_METAL;
	}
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

vec3 woodland_floor(vec3 paint, vec2 plan, float pixel) {
	vec3 lawn = mix(paint, woodland_tint.rgb * 0.97, 0.74);
	if (pixel >= 0.42) {
		return lawn;
	}
	vec2 axis = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * plan;
	float leaf = grain(axis * 1.23);
	float light = smoothstep(0.24, 0.39, leaf) + smoothstep(0.61, 0.76, leaf) - 1.0;
	return lawn * (1.0 + light * 0.027 * (1.0 - smoothstep(0.08, 0.42, pixel)));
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
	} else if (surface_type == 255 && !balloon_breeze) {
		// Older packed FairGear meshes have no type byte (iron, steel, silver).
		int key = prop_swatch(COLOR.rgb);
		if (key == 0x354346 || key == 0xaabcbc || key == 0xd2dacf) {
			surface_type = PROP_METAL;
		}
	}
	if (balloon_breeze) {
		float reach = smoothstep(0.7, 18.0, VERTEX.y);
		VERTEX.x += reach * sin(TIME * 0.92 + VERTEX.z * 0.08) * 0.82;
		VERTEX.z += reach * cos(TIME * 0.73 + VERTEX.x * 0.08) * 0.48;
	}
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

vec3 dusty_paint(vec3 paint) {
	vec3 dusty = vec3(dot(paint, vec3(0.2126, 0.7152, 0.0722))) * vec3(1.08, 1.01, 0.89);
	return mix(paint, dusty, 0.32);
}

#include "res://assets/props/Stage3_TexasFair/texas_fair_plaza.gdshaderinc"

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

	if (surface_type == PROMENADE) {
		paint = promenade_floor(plan, footprint, pixel_width);
	} else if (surface_type == PATIO) {
		// The trim follows each rotated terrace. Lay full slabs between
		// the borders so no diagonal cut splits a row of paving stones.
		vec2 local = COLOR.rg * vec2(10.0, 16.0);
		vec2 edge = min(local, vec2(10.0, 16.0) - local);
		vec2 pixel = fwidth(local);
		float gap = min(edge.x, edge.y);
		float aa = clamp(0.5 * (edge.x < edge.y ? pixel.x : pixel.y), 0.001, 0.16);
		vec3 stone = vec3(214.0, 179.0, 147.0);
		vec3 border = mix(vec3(163.0, 116.0, 83.0), vec3(241.0, 210.0, 156.0),
				stone_edge(abs(gap - 0.155) - 0.048, aa));
		vec2 unit = vec2(2.35, 1.10);
		float joints = joint_mask((local - 0.30) / unit, unit, pixel, 0.008);
		float inset = 1.0 - stone_edge(gap - 0.30, aa);
		vec3 deck = mix(border, stone, inset);
		paint = base_paint(display_palette(deck / 255.0)) * painted_floor_shade(plan, pixel_width);
		paint *= 1.0 - 0.13 * joints * inset * (1.0 - smoothstep(0.04, 0.30, pixel_width));
	} else if (surface_type == ROAD_TRIM) {
		// At a grazing angle a single pixel can span both courses.
		// Converge to warm stone as the 12 cm stripe disappears.
		float distant = smoothstep(0.13, 1.10, pixel_width);
		paint = mix(paint, base_paint(display_palette(vec3(171.0, 143.0, 112.0) / 255.0)), distant * 0.90);
	} else if (surface_type == CURB) {
		// Both ends contribute half a joint. Integrate its sub-pixel width
		// without making the edge grow darker as the path recedes.
		float span = max(fwidth(UV.x), 0.001);
		float gap = min(UV.x, UV.y);
		float coverage = clamp((0.008 - gap) / span + 0.5, 0.0, min(1.0, 0.016 / span));
		paint *= 1.0 - coverage * 0.24;
	} else if (surface_type == FIELD) {
		// The mowing strips, touchlines and midfield emblem are separate meshes.
		paint *= painted_floor_shade(plan, pixel_width);
	} else if (surface_type == SOD || surface_type == 8) {
		paint = woodland_floor(paint, plan, pixel_width);
	} else if (surface_type == EARTH || (surface_type == 1 && ground_facing)) {
		paint = dusty_paint(paint) * packed_soil_shade(plan, pixel_width);
	} else if (surface_type == DECK) {
		paint *= 1.0 + (grain(plan * vec2(2.3, 0.18)) - 0.5) * 0.055;
	} else if (surface_type == WALKWAY || surface_type == SERVICE_LANE) {
		paint *= paving_finish(plan, footprint, true);
	} else if (surface_type == TERRACE || (ground_facing && paving)) {
		paint *= paving_finish(plan, footprint, false);
	} else if (ground_facing && hard_ground) {
		paint *= painted_floor_shade(plan, pixel_width);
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
		// Only the entrance and outer park still match the original sun atlas.
		bool rebuilt = abs(plan.x) < 168.0 && plan.y > -66.0 && plan.y < 178.0;
		float coverage = 0.0;
		if (world_pos.y < 0.60) {
			// One coverage sample on the playable ground. The outer park
			// keeps the original atlas beyond the current crop.
			vec2 uv = (plan - shade_rect.xy) / shade_rect.zw;
			if (ground_facing && at_ground && all(greaterThan(uv, vec2(0.0)))
					&& all(lessThan(uv, vec2(1.0)))) {
				vec2 edge = plan - court_edge_rect.xy;
				float shade;
				if (in_side_court && all(greaterThanEqual(edge, vec2(0.0)))
						&& all(lessThan(edge, court_edge_rect.zw))) {
					shade = texture(court_edge_shade, edge / court_edge_rect.zw).r;
				} else {
					shade = texture(fairground_shade, uv).r;
				}
				coverage = smoothstep(0.08, 0.92, shade);
			} else if (!rebuilt) {
				coverage = texture(fair_sun_coverage, shadow_uv).r;
			}
		}
		if (!rebuilt && world_pos.y > 0.22) {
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
	if (surface_type == PROP_METAL) {
		paint = prop_metal(paint, normal, dot(NORMAL, VIEW));
	}
	ALBEDO = paint;
	ROUGHNESS = surface_type == PROP_METAL ? PROP_METAL_ROUGHNESS : 1.0;
	if (surface_type == 7) {
		EMISSION = swatch * 1.27;
	} else {
		EMISSION = paint * 0.27;
	}
}

void light() {
	float facing = max(dot(NORMAL, LIGHT), 0.0);
	float band = fair_sun_band(facing);
	float lit = smoothstep(0.14, 0.82, ATTENUATION);
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * band * lit / PI;
	if (surface_type == 5) {
		vec3 half_vector = normalize(LIGHT + VIEW);
		float enamel = smoothstep(0.96, 0.995, max(dot(NORMAL, half_vector), 0.0));
		DIFFUSE_LIGHT += LIGHT_COLOR * enamel * lit * 0.055;
	}
}
