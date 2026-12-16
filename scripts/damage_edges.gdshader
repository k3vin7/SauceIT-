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
	float edge = dot(p4, p);
	float rim = smoothstep(0.32, 1.30, edge);
	float glow = smoothstep(0.12, 1.45, edge);
	float red = warning * (0.36 + 0.24 * pulse) * mix(rim, glow, 0.35 + 0.55 * pulse);
	float white = hit * (0.32 * rim + 0.20 * glow);
	float alpha = white + red * (1.0 - white);
	vec3 tint = mix(vec3(0.91, 0.018, 0.045), vec3(1.0), white / max(alpha, 0.0001));
	COLOR = vec4(tint, alpha);
}
