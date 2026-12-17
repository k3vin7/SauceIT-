shader_type canvas_item;
render_mode unshaded;

uniform float hit;
uniform float warning;
uniform float pulse;

void fragment() {
	// A rounded rectangle keeps the centre clear and deepens the corners.
	vec2 p = abs(UV * 2.0 - 1.0);
	vec2 p2 = p * p;
	vec2 p4 = p2 * p2;
	float edge = p4.x + p4.y;
	float rim = smoothstep(0.26, 1.18, edge);
	float glow = smoothstep(0.08, 1.14, edge);
	float red = warning * (0.48 + 0.38 * pulse) * mix(rim, glow, 0.35 + 0.55 * pulse);
	// A cubic falloff extends the brief hit flash farther inward than the warning.
	float hit_edge = dot(p2, p);
	float white = hit * (0.48 * smoothstep(0.28, 1.12, hit_edge)
		+ 0.22 * smoothstep(0.12, 1.30, hit_edge));
	float alpha = white + red * (1.0 - white);
	vec3 tint = mix(vec3(0.91, 0.018, 0.045), vec3(1.0), white / max(alpha, 0.0001));
	COLOR = vec4(tint, alpha);
}
