shader_type spatial;
render_mode unshaded, specular_disabled;

#include "res://assets/props/Stage3_TexasFair/texas_fair_bake.gdshaderinc"

uniform sampler2D fair_sun_depth : filter_linear, repeat_disable;
varying float tone;

void vertex() {
	// This lighting is fixed with the fair's baked sun. Interpolate the
	// tint instead of evaluating the general ground shader across the canopy.
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	float facing = max(dot(normal, vec3(-0.288, 0.787, 0.543)), 0.0);
	vec2 uv = fair_baked_uv(world.xz) + world.y * FAIR_SUN_UV;
	float height = textureLod(fair_sun_depth, uv, 0.0).r * 102.0;
	float shadow = 1.0 - 0.23 * smoothstep(1.05, 2.40, height - world.y);
	tone = (0.84 + .19 * step(.12, facing) + .16 * step(.60, facing)) * shadow;
}

void fragment() {
	vec3 swatch = COLOR.rgb;
	if (!OUTPUT_IS_SRGB) {
		swatch = mix(swatch / 12.92, pow((swatch + 0.055) / 1.055, vec3(2.4)),
			step(vec3(0.04045), swatch));
	}
	float lightness = dot(swatch, vec3(0.2126, 0.7152, 0.0722));
	ALBEDO = (mix(swatch, vec3(lightness), 0.17) * 0.61 + vec3(0.021, 0.018, 0.016)) * tone;
}
