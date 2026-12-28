shader_type spatial;
render_mode cull_disabled;

uniform sampler2D mask_texture : filter_linear, repeat_disable, hint_default_black;
uniform vec2 mask_uv_offset = vec2(0.0);
uniform vec2 mask_uv_scale = vec2(1.0);
uniform vec4 clean_color : source_color;
uniform float slippery_depth = 256.0;
uniform vec4 mayo_second_coat : source_color = vec4(0.895, 0.795, 0.605, 1.0);
uniform vec4 mayo_slick_pool : source_color = vec4(0.78, 0.585, 0.375, 1.0);
uniform float clean_roughness = 0.92;
uniform bool paint_only = false;
uniform sampler2D contour_texture : filter_linear, repeat_disable, hint_default_black;
uniform bool paved = false;
#include "res://assets/cartoon/prop_metal.gdshaderinc"
uniform bool wall_face = false;
uniform bool metal_finish = false;
uniform bool festival_before_attack = false;
uniform sampler2D pavement_mask : filter_nearest, repeat_disable, hint_default_black;
uniform vec2 pavement_origin;
uniform vec2 pavement_size = vec2(1.0);
uniform int painted_floor_tiles = 0;
uniform bool clean_floor_batch = false;
varying vec3 surface_position;

#include "res://assets/props/Stage2_TomatinaVillage/tomatina_splatter.gdshaderinc"

#include "res://scripts/sauce_finish.gdshaderinc"
#include "res://scripts/sauce_toon.gdshaderinc"
#include "res://scripts/body_sauce_mask.gdshaderinc"
#include "res://scripts/ketchup_surface.gdshaderinc"

// Decode before filtering. A heavy splash in a neighbouring cell must not
// turn a single coat into a hazard, even at a mixed-sauce edge.
vec3 floor_mayo(vec2 plan, vec2 at, vec4 samples, vec4 weight, out float slick) {
	vec4 mayo = 1.0 - step(vec4(0.5), mod(samples, 4.0));
	vec4 depth = floor(samples * 0.25) * mayo;
	vec4 wet = step(vec4(slippery_depth), depth);
	vec4 buildup = clamp((depth - 1.0) / max(slippery_depth - 2.0, 1.0), 0.0, 1.0);
	float coat = dot(weight, buildup);
	float pool = dot(weight, wet);
	// Use the nearest of the same four samples for the actual slip cue.
	ivec2 side = ivec2(step(vec2(0.5), fract(at - 0.5)));
	slick = wet[side.x + 2 * side.y];
	vec3 cream = mix(mayo_splat_color.rgb, mayo_second_coat.rgb, coat);
	cream = mix(cream, mayo_slick_pool.rgb, smoothstep(0.18, 0.82, pool));
	if (slick > 0.0) {
		// Broad broken reflections stay on the ground as the camera moves.
		vec2 streak = vec2(plan.x + plan.y * 0.46, plan.y - plan.x * 0.28);
		float shine = ketchup_noise(streak * vec2(3.2, 10.0));
		float glint = smoothstep(0.75, 0.84, shine) * smoothstep(0.48, 0.92, pool);
		cream = mix(cream, mayo_splat_color.rgb, glint * 0.92);
	}
	return cream;
}

void vertex() {
	// Clean floor batches tag each tile in UV2. Collapse the covered triangles
	// when the independently textured tile takes over the same surface.
	if (painted_floor_tiles != 0 && (painted_floor_tiles & (1 << int(UV2.x))) != 0) {
		VERTEX = vec3(0.0);
	}
	surface_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 pavement_position = surface_position.xz;
	vec2 brick_size = vec2(1.22, 0.81);
	vec2 aa = fwidth(pavement_position / brick_size);
	vec2 grains = sauce_grain_position(surface_position);
	vec2 grain_footprint = fwidth(grains);
	vec2 mask_uv = UV * mask_uv_scale + mask_uv_offset;
	bool skip_mask = clean_floor_batch || festival_before_attack;
	float coverage = skip_mask ? 0.0 : texture(mask_texture, mask_uv).r;
	float fill = skip_mask ? 0.0 : stain_contour(contour_texture, mask_uv);
	vec3 stain_position = paved ? vec3(pavement_position.x, 0.0, pavement_position.y) : surface_position;
	bool painted = fill > 0.0;
	if (paint_only && fill < 0.50) {
		discard;
	}

	vec3 clean = clean_color.rgb;
	if (paved && (fill < 1.0 || !paint_only)) {
		vec2 brick = pavement_position / brick_size;
		float stagger = mod(floor(brick.y), 2.0) * 0.5;
		brick.x += stagger;
		vec2 cell = floor(brick);
		vec2 edge = min(fract(brick), 1.0 - fract(brick));
		vec2 seam = 1.0 - smoothstep(vec2(0.012), vec2(0.032) + aa, edge);
		float detail = 1.0 - smoothstep(0.08, 0.42, max(aa.x, aa.y));
		float grain = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
		vec2 mask_uv = (pavement_position - pavement_origin) / pavement_size;
		float on_street = texture(pavement_mask, mask_uv).r;
		if (any(lessThan(mask_uv, vec2(0.0))) || any(greaterThanEqual(mask_uv, vec2(1.0)))) {
			on_street = 0.0;
		}
		vec2 brick_center = (cell + vec2(0.5) - vec2(stagger, 0.0)) * brick_size;
		float patch = tomato_hash(floor(brick_center / vec2(5.5, 4.4)));
		vec3 grey = clean * mix(0.79, 1.15, grain);
		grey *= mix(vec3(0.91, 0.97, 1.04), vec3(1.08, 1.01, 0.92), patch);
		vec3 clay = clean * vec3(1.02, 0.66, 0.49) * mix(0.87, 1.12, grain);
		float brick_cutoff = mix(0.96, 0.68, smoothstep(0.60, 0.93, patch));
		vec3 paving = mix(grey, clay, step(brick_cutoff, grain));
		vec3 stone = mix(clean, paving * (1.0 - 0.23 * max(seam.x, seam.y)), detail);
		if (festival_before_attack && on_street > 0.0) {
			float large = tomato_splat(pavement_position, 2.36, 0.93);
			float medium = tomato_splat(pavement_position + vec2(-1.6, 2.8), 1.34, 0.74);
			float small = tomato_splat(pavement_position + vec2(3.7, 1.1), 0.80, 0.76);
			float tomato_marks = max(large, max(medium * 0.90, small * 0.81));
			tomato_marks *= on_street * 0.35;
			vec3 dried_tomato = mix(vec3(0.24, 0.072, 0.049), vec3(0.37, 0.126, 0.080), grain);
			stone = mix(stone, dried_tomato, tomato_marks * 0.73);
		}
		clean = mix(vec3(0.18, 0.135, 0.102), stone, on_street);
	}
	// Only the underlying vehicle body is metal. Sauce keeps its own finish.
	if (metal_finish) {
		clean = prop_metal(clean, normalize(mat3(INV_VIEW_MATRIX) * NORMAL), dot(NORMAL, VIEW));
	}
	float base_roughness = metal_finish ? PROP_METAL_ROUGHNESS : clean_roughness;
	ALBEDO = clean;
	ROUGHNESS = base_roughness;
	SPECULAR = metal_finish ? 0.0 : 0.5;
	if (painted) {
		ivec2 size = textureSize(mask_texture, 0);
		vec2 at = mask_uv * vec2(size);
		vec4 samples, weight;
		vec3 drink;
		vec3 sauces = sauce_mask_blend(mask_texture, at, size, samples, weight, drink);
		float slick = 0.0;
		vec3 cream = vec3(0.0);
		if (sauces.x > 0.0 && slippery_depth < 64.0) {
			cream = sauces.x * floor_mayo(pavement_position, at, samples, weight, slick);
			sauces.x = 0.0;
		}
		vec3 paste = sauce_splat_albedo(stain_position, fill, coverage, sauces,
			paved ? 0.57 : KETCHUP_COATING_GAIN, paved ? 0.76 : 1.0);
		paste += cream * (paved ? 0.76 : 1.0) + drink * mix(1.04, 0.96, fill);
		if (sauces.y > 0.0 && dot(VERTEX, VERTEX) < 2304.0) {
			float grain = sauce_mustard_grain(grains * 0.52, grain_footprint * 0.52);
			float seeds = smoothstep(0.52, 0.89, grain);
			paste *= 1.0 - 0.26 * seeds * sauces.y;
		}
		ALBEDO = paint_only ? paste : mix(clean, paste, fill * 0.96);
		if (wall_face) {
			EMISSION = paste * (fill * mix(0.045, KETCHUP_COATING_EMISSION, sauces.z));
		}
		ROUGHNESS = mix(base_roughness, ketchup_roughness(fill), fill);
		SPECULAR = mix(SPECULAR, paved ? 0.29 : KETCHUP_COATING_SPECULAR, fill);
		ROUGHNESS = mix(ROUGHNESS, 0.13, fill * slick);
		SPECULAR = mix(SPECULAR, 0.86, fill * slick);
	}
	METALLIC = 0.0;
}
