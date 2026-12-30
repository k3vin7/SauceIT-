shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back;

// A single batch of soft footprints per district. Retain a ring's hole.
varying flat vec2 contact;

void vertex() {
	contact = INSTANCE_CUSTOM.xy;
}

void fragment() {
	vec2 d = UV * 2.0 - 1.0;
	float r2 = dot(d, d);
	float mask = 1.0 - smoothstep(0.12, 1.0, r2);
	if (contact.y > 0.5) {
		mask *= smoothstep(0.035, 0.25, r2);
	}
	ALBEDO = vec3(0.055, 0.095, 0.13);
	ALPHA = contact.x * mask;
}
