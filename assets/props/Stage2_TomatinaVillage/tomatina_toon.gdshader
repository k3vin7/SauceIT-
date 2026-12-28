shader_type spatial;
render_mode specular_disabled, diffuse_lambert;

#include "res://assets/cartoon/prop_metal.gdshaderinc"

uniform bool tomato_wall = false;
uniform bool boundary_wall = false;
uniform bool festival_before_attack = false;
uniform vec4 paint_tint : source_color = vec4(1.0);
varying flat float metal_weight;
varying vec3 wall_position;
varying vec3 wall_normal;
varying vec2 wall_origin;
varying vec2 local_plan;

#include "res://assets/props/Stage2_TomatinaVillage/tomatina_splatter.gdshaderinc"

// Legacy glTFs pack every material in a single vertex-colour batch.
// Select the original linear palette bytes before the display conversion.
float hardware_weight(int key) {
	// Village chrome, generator frame and motor, scrap steel, truck gunmetal.
	if (key == 0x788489 || key == 0x383f42 || key == 0x0e1011 ||
			key == 0x182025 || key == 0x424c4a || key == 0x13191b) {
		return 1.0;
	}
	// Enamel on the water pipe and pump housing.
	return key == 0x14546b || key == 0x8c140b ? PROP_METAL_PAINT : 0.0;
}

void vertex() {
	metal_weight = boundary_wall || tomato_wall ? 0.0 : hardware_weight(prop_swatch(COLOR.rgb));
	wall_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wall_normal = MODEL_NORMAL_MATRIX * NORMAL;
	wall_origin = MODEL_MATRIX[3].xz;
	local_plan = VERTEX.xz;
	// glTF vertex pigments are linear. The compatibility renderer shades in
	// display space. Keep the procedural plaster palette in its authored space.
	if (OUTPUT_IS_SRGB && !boundary_wall) {
		COLOR.rgb = mix(COLOR.rgb, sqrt(max(COLOR.rgb, vec3(0.0))), 0.84);
	}
}

void fragment() {
	vec3 paint = COLOR.rgb * paint_tint.rgb;
	float value = dot(paint, vec3(0.2126, 0.7152, 0.0722));
	ALBEDO = mix(paint, vec3(value), 0.14) * 0.65 + vec3(0.028, 0.024, 0.032);
	vec3 normal = normalize(wall_normal);
	float across = abs(normal.x) > abs(normal.z) ? wall_position.z : wall_position.x;
	float bounce = 0.17;
	// Keep stone courses and the festival splash line level with each bay on hills.
	float elevation = boundary_wall ? wall_position.y - MODEL_MATRIX[3].y - 0.25 : wall_position.y;
	if (boundary_wall && abs(normal.y) < 0.36) {
		float bay = tomato_hash(floor(wall_origin / 3.7));
		vec3 wash = vec3(1.19, 1.05, 0.85);
		if (bay < 0.25) {
			wash = vec3(0.82, 1.05, 1.25);
		} else if (bay < 0.48) {
			wash = vec3(0.90, 1.17, 0.94);
		} else if (bay < 0.70) {
			wash = vec3(1.24, 0.90, 0.82);
		}
		ALBEDO *= wash * mix(0.92, 1.13, bay);
		if (elevation < 1.13) {
			vec2 block = vec2(across / 0.84, elevation / 0.36);
			block.x += mod(floor(block.y), 2.0) * 0.5;
			vec2 edge = min(fract(block), 1.0 - fract(block));
			vec2 mortar = 1.0 - smoothstep(vec2(0.016), vec2(0.043) + fwidth(block), edge);
			float grain = tomato_hash(floor(block));
			ALBEDO = mix(vec3(0.28, 0.24, 0.20), vec3(0.49, 0.40, 0.32), grain);
			ALBEDO *= 1.0 - max(mortar.x, mortar.y) * 0.26;
		} else if (elevation < 1.29) {
			ALBEDO = vec3(0.43, 0.30, 0.22);
		} else if (elevation < 1.56 && bay > 0.28) {
			// Glazed diamond frieze with a painted inset.
			vec2 uv = vec2(across, elevation - 1.29) / 0.27;
			vec2 d = abs(fract(uv) - 0.5);
			float aa = clamp(fwidth(uv.x) + fwidth(uv.y), 0.018, 0.5);
			float motif = 1.0 - smoothstep(0.31 - aa, 0.31 + aa, d.x + d.y);
			vec3 glaze = bay > 0.66 ? vec3(0.52, 0.16, 0.11) : vec3(0.08, 0.33, 0.39);
			ALBEDO = mix(vec3(0.84, 0.69, 0.45), glaze, motif);
		} else if (elevation > 3.41 && elevation < 3.67) {
			ALBEDO *= smoothstep(3.41, 3.67, elevation) * 0.22 + 0.78;
		}
	}
	if (tomato_wall && !boundary_wall && wall_position.y > 6.8 && normal.y > 0.22 && normal.y < 0.995) {
		vec2 tile = vec2(local_plan.y / 0.48, abs(local_plan.x) / 0.40);
		tile.x += mod(floor(tile.y), 2.0) * 0.5;
		vec2 edge = min(fract(tile), 1.0 - fract(tile));
		vec2 aa = fwidth(tile);
		vec2 seam = 1.0 - smoothstep(vec2(0.015), vec2(0.055) + aa, edge);
		float detail = 1.0 - smoothstep(0.08, 0.48, max(aa.x, aa.y));
		float grain = tomato_hash(floor(tile));
		ALBEDO *= mix(1.0, mix(0.90, 1.10, grain) * (1.0 - max(seam.x, seam.y) * 0.20), detail);
		bounce = 0.35;
	}
	if (tomato_wall && !festival_before_attack && elevation < 4.0 && abs(normal.y) < 0.36) {
		float wall = 1.0 - smoothstep(0.10, 0.36, abs(normal.y));
		float height = 1.0 - smoothstep(1.8, 4.0, elevation);
		vec2 at = vec2(across, elevation * 0.82) + vec2(1.93, 0.49);
		float mask = tomato_wall_stain(at) * height * wall;
		ALBEDO = mix(ALBEDO, tomato_wall_stain_color(at), mask * mix(0.42, 0.83, tomato_hash(floor(wall_position.xz / 5.5))));
	}
	// Warm paper highlights, violet shadow planes and a restrained ink edge.
	float rim = 1.0 - smoothstep(0.04, 0.24, abs(dot(NORMAL, VIEW)));
	float plane = smoothstep(-0.4, 0.72, normal.y);
	ALBEDO *= mix(vec3(0.83, 0.84, 0.97), vec3(1.06, 1.01, 0.93), plane);
	ALBEDO = mix(ALBEDO, vec3(0.049, 0.033, 0.061), rim * 0.40);
	if (metal_weight > 0.0) {
		ALBEDO = mix(ALBEDO, prop_metal(ALBEDO, normal, dot(NORMAL, VIEW)), metal_weight);
	}
	ROUGHNESS = mix(1.0, PROP_METAL_ROUGHNESS, metal_weight);
	EMISSION = ALBEDO * bounce + vec3(0.047, 0.055, 0.070) * (1.0 - value);
}

void light() {
	float facing = max(dot(NORMAL, LIGHT), 0.0);
	float band = 0.17 * smoothstep(0.055, 0.095, facing)
		+ 0.23 * smoothstep(0.33, 0.37, facing)
		+ 0.29 * smoothstep(0.66, 0.70, facing);
	float lit = smoothstep(0.18, 0.72, ATTENUATION);
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * band * lit / PI;
}
