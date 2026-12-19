shader_type spatial;
render_mode unshaded;

uniform sampler2D chart : source_color, filter_linear_mipmap, repeat_disable;
uniform vec2 screen_size = vec2(9.6, 4.0);
uniform vec2 office = vec2(0.12, 0.20);
uniform vec2 destination = vec2(0.27, 0.40);
varying vec2 map_uv;

void vertex() {
	map_uv = VERTEX.xy / screen_size * vec2(1.0, -1.0) + 0.5;
}

float edge(float d, float r) {
	float aa = max(fwidth(d) * 0.55, 0.0005);
	return 1.0 - smoothstep(r - aa, r + aa, d);
}

void fragment() {
	vec3 color = texture(chart, map_uv).rgb;
	vec3 ink = vec3(0.008, 0.05, 0.076);
	vec3 cream = vec3(1.0, 0.90, 0.65);
	vec3 gold = vec3(1.0, 0.62, 0.055);
	// Work in units of screen height so pins remain round on a wide display.
	vec2 aspect = vec2(screen_size.x / screen_size.y, 1.0);
	vec2 p = (map_uv - office) * aspect;
	vec2 end = (destination - office) * aspect;
	float span = max(length(end), 0.001);
	vec2 axis = end / span;
	float t = clamp(dot(p, axis) / span, 0.0, 1.0);
	float steps = max(round(span * 19.0), 1.0);
	float tick = round(t * steps) / steps;
	vec2 arc = end * tick + vec2(axis.y, -axis.x) * (min(span, 0.8) * tick * (1.0 - tick) * 0.65);
	vec2 pin_center = end - vec2(0.0, 0.090);
	float dot_dist = length(p - arc);
	float aa = max(fwidth(p.y) * 0.65, 0.0005);
	// Leave a little space around both markers, even on the short Texas route.
	if (length(arc) < 0.075 || length(arc - pin_center) < 0.088 || length(arc - end) < 0.060) {
		dot_dist = 1.0;
	}
	color = mix(color, ink, 1.0 - smoothstep(0.015 - aa, 0.015 + aa, dot_dist));
	color = mix(color, cream, 1.0 - smoothstep(0.010 - aa, 0.010 + aa, dot_dist));
	float base = abs(p.x) + abs(p.y);
	color = mix(color, ink, edge(base, 0.066));
	color = mix(color, gold, edge(base, 0.054));
	color = mix(color, ink, edge(base, 0.024));
	// A single red pin shows the host's choice. Names stay in the briefing.
	vec2 pin = p - pin_center;
	float head = length(pin);
	// The two sides meet the circle tangentially (radius / height = 0.053 / 0.090).
	float shape = (pin.y < head * 0.589 ? head : abs(pin.x) * 0.808 + pin.y * 0.589) - 0.053;
	color = mix(color, ink, edge(shape, 0.012));
	color = mix(color, cream, edge(shape, 0.006));
	color = mix(color, vec3(0.96, 0.085, 0.048), edge(shape, 0.0));
	color = mix(color, cream, edge(head, 0.021));
	ALBEDO = color;
}
