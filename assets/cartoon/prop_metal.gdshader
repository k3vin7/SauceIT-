shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

#include "res://assets/cartoon/prop_metal.gdshaderinc"

// Opaque hardware with a separate material slot. Multi-colour props opt in
// per face in the shader that owns their palette.
uniform vec4 base_color : source_color = vec4(1.0);
uniform sampler2D base_texture : source_color, hint_default_white;
uniform bool vertex_tint = false;
// Only dropped collectible instances request the gameplay highlight.
uniform bool pickup = false;
uniform float strength : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec3 base = base_color.rgb * texture(base_texture, UV).rgb;
	if (vertex_tint) {
		base *= COLOR.rgb;
	}
	vec3 normal = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
	vec3 paint = base * 0.81 + vec3(0.017, 0.016, 0.017);
	ALBEDO = mix(paint, prop_metal(paint, normal, dot(NORMAL, VIEW)), strength);
	ROUGHNESS = PROP_METAL_ROUGHNESS;
	EMISSION = ALBEDO * 0.13;
	if (pickup) {
		EMISSION += mix(base, vec3(1.0), 0.12) * 0.28;
	}
}

void light() {
	float facing = max(dot(NORMAL, LIGHT), 0.0);
	float band = 0.18 * step(0.04, facing) + 0.25 * step(0.33, facing) + 0.32 * step(0.66, facing);
	vec3 light_add = ALBEDO * LIGHT_COLOR * band * smoothstep(0.14, 0.82, ATTENUATION) / PI;
	// Multiple warm lamps in the office may cover the same small prop.
	DIFFUSE_LIGHT = min(DIFFUSE_LIGHT + light_add, ALBEDO * 0.79);
}
