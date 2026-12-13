shader_type spatial;
render_mode cull_disabled;

uniform vec4 pigment : source_color = vec4(1.0);
uniform sampler2D pigment_texture : source_color, hint_default_white, filter_linear_mipmap_anisotropic;
uniform vec2 uv_scale = vec2(1.0);
uniform vec2 uv_offset = vec2(0.0);
uniform bool vertex_pigment = false;
uniform float glow = 0.0;
uniform sampler2D mask_texture : filter_linear, repeat_enable, hint_default_black;
uniform sampler2D contour_texture : filter_linear, repeat_enable, hint_default_black;
uniform vec4 mayo_color : source_color = vec4(1.0, 0.94, 0.66, 1.0);
uniform float body_height = 5.75;
uniform mat4 rest_to_body;

#include "res://scripts/sauce_finish.gdshaderinc"
#include "res://scripts/sauce_toon.gdshaderinc"
#include "res://scripts/body_sauce_mask.gdshaderinc"
#include "res://scripts/ketchup_surface.gdshaderinc"

varying vec3 body_position;
varying float coating;
varying float ketchup_gloss;

uniform vec3 wet_origin = vec3(0.0);
uniform float wet_fraction = 0.0;

void vertex() {
	// Bind coordinates are a vertex attribute, independent of GPU skinning.
	body_position = (rest_to_body * vec4(CUSTOM0.xyz, 1.0)).xyz;
}

void fragment() {
	vec3 color = pigment.rgb * texture(pigment_texture, UV * uv_scale + uv_offset).rgb;
	if (vertex_pigment) {
		color *= COLOR.rgb;
	}
	float grazing = 1.0 - abs(dot(normalize(NORMAL), VIEW));
	ALBEDO = color * mix(0.77, 0.60, smoothstep(0.77, 0.97, grazing));
	EMISSION = color * (0.13 + glow);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	coating = 0.0;
	ketchup_gloss = 0.0;
	vec2 stain_uv = vec2(atan(body_position.x, body_position.z) / TAU + 0.5,
		clamp(body_position.y / body_height + 0.5, 0.0, 1.0));
	float contour = stain_contour(contour_texture, stain_uv);
	vec2 grains = sauce_grain_position(body_position);
	vec2 footprint = fwidth(grains);
	if (contour >= 0.50) {
		coating = 1.0;
		int kind = int(sauce_mask_sample(mask_texture, stain_uv, textureSize(mask_texture, 0), true));
		if (kind == 2) {
			ALBEDO = ketchup_albedo(body_position, contour, texture(mask_texture, stain_uv).r) * KETCHUP_COATING_GAIN;
			EMISSION = ALBEDO * KETCHUP_COATING_EMISSION;
			ROUGHNESS = ketchup_roughness(contour);
			SPECULAR = KETCHUP_COATING_SPECULAR;
			ketchup_gloss = contour;
		} else {
			ALBEDO = sauce_coating_detail(sauce_coating_pigment(kind, mayo_color.rgb), kind, grains, footprint);
			EMISSION = ALBEDO * 0.28;
			ROUGHNESS = sauce_coating_roughness(kind, 0.79);
		}
	}
	if (wet_fraction > 0.0) {
		float radius = 0.36 + 5.5 * wet_fraction;
		float spread = distance(body_position, wet_origin);
		float wet = 1.0 - smoothstep(radius - 0.26, radius + 0.16, spread);
		float foam = 1.0 - smoothstep(0.02, 0.15, abs(spread - radius));
		ALBEDO = mix(ALBEDO, color * vec3(0.43, 0.68, 0.84), wet);
		ROUGHNESS = mix(ROUGHNESS, 0.23, wet);
		EMISSION += vec3(0.3, 0.65, 0.75) * foam * min(1.0, wet_fraction * 9.0);
	}
}

void light() {
	if (ketchup_gloss > 0.0) {
		vec2 response = ketchup_light(NORMAL, LIGHT, VIEW, ketchup_gloss);
		DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * ATTENUATION * response.x;
		SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * response.y;
	} else if (coating > 0.0) {
		DIFFUSE_LIGHT += sauce_toon_light(NORMAL, LIGHT, ATTENUATION, LIGHT_COLOR, ALBEDO);
	} else {
		float facing = max(dot(NORMAL, LIGHT), 0.0);
		float bands = 0.18 * step(0.08, facing)
			+ 0.27 * step(0.34, facing)
			+ 0.35 * step(0.67, facing);
		DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * bands * ATTENUATION / PI;
	}
}
