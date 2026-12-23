shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

#include "res://assets/props/Stage3_TexasFair/texas_fair_bake.gdshaderinc"

uniform vec4 woodland_tint : source_color = vec4(0.40, 0.47, 0.31, 1.0);
uniform float woodland_blend = 0.0;
uniform float wind_strength = 1.0;
uniform float coverage_distance = 0.0;
uniform sampler2D ground_weights : filter_linear, repeat_disable;
uniform sampler2D promenade_mask : hint_default_black, filter_linear, repeat_disable;
uniform vec4 promenade_rect = vec4(0.0, 0.0, 1.0, 1.0);
varying vec3 bent_world_position;
varying float blade_height;
varying float blade_gust;

void vertex() {
	vec3 rest = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	blade_height = UV.x;
	float wave = sin(dot(rest.xz, vec2(0.061, 0.039)) - TIME * 1.88);
	float flutter = sin(dot(rest.xz, vec2(0.38, -0.24)) + TIME * 2.91);
	float bend = blade_height * blade_height * wind_strength;
	blade_gust = 0.17 + wave * 0.20 + flutter * 0.071;
	vec2 wind = vec2(blade_gust, blade_gust * 0.48 + flutter * 0.047);
	if (coverage_distance > 0.0) {
		float fade = 1.0 - smoothstep(coverage_distance - 14.0, coverage_distance,
			distance(rest.xz, CAMERA_POSITION_WORLD.xz));
		// Meadow vertices are local to the tuft. Short shoots and mown
		// turf move less than full-height leaves. Keep planted roots still.
		bend *= fade * min(1.0, max(VERTEX.y, 0.0) * length(MODEL_MATRIX[1].xyz) * 1.6);
		// The tufts have different headings but share one wind direction.
		mat2 axes = mat2(MODEL_MATRIX[0].xz, MODEL_MATRIX[2].xz);
		wind = (wind * axes) / max(dot(axes[0], axes[0]), 0.001);
		VERTEX *= fade;
	}
	VERTEX.xz += bend * wind;
	VERTEX.y -= bend * abs(blade_gust) * 0.19;
	bent_world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (bent_world_position.y < 1.4) {
		vec2 local_uv = (bent_world_position.xz - promenade_rect.xy) / promenade_rect.zw;
		if (all(greaterThanEqual(local_uv, vec2(0.0))) && all(lessThan(local_uv, vec2(1.0)))) {
			if (texture(promenade_mask, local_uv).r > 0.5) {
				discard;
			}
		} else if (texture(ground_weights, fair_baked_uv(bent_world_position.xz)).a < 109.0 / 255.0) {
			discard;
		}
	}
	float tip = smoothstep(0.0, 1.0, blade_height);
	vec3 tint = COLOR.rgb;
	if (!OUTPUT_IS_SRGB) {
		tint = mix(tint / 12.92, pow((tint + 0.055) / 1.055, vec3(2.4)),
			step(vec3(0.04045), tint));
	}
	vec3 color = mix(tint, woodland_tint.rgb, woodland_blend * step(0.002, COLOR.a));
	if (coverage_distance > 0.0) {
		float fold = 1.0 - smoothstep(0.0, 0.30, abs(UV.y - 0.5));
		color *= mix(vec3(0.49, 0.54, 0.39), vec3(1.06, 1.03, 0.97), tip);
		color *= 0.92 + UV.y * 0.12 + fold * 0.075;
	} else {
		color *= mix(0.75, 1.11, tip);
	}
	color *= 1.0 + 0.07 * blade_gust * blade_height;
	ALBEDO = color;
	ROUGHNESS = 1.0;
	EMISSION = color * 0.25;
}

void light() {
	float facing = abs(dot(NORMAL, LIGHT));
	float light_band = 0.25 + 0.56 * smoothstep(0.08, 0.48, facing);
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * light_band * smoothstep(0.14, 0.82, ATTENUATION) / PI;
}
