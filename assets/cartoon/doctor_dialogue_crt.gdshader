shader_type canvas_item;
render_mode unshaded;

varying float panel_y;

void vertex() {
	panel_y = VERTEX.y;
}

void fragment() {
	float burst = step(0.91, fract(TIME / 2.7));
	float jump = sin(floor(TIME * 25.0) * 3.7) * burst;
	float scan = 0.5 + 0.5 * cos((panel_y + jump) * TAU / 5.0 - TIME * 6.0);
	float scan_gain = 1.0 - 0.15 * scan * scan;

	float sweep_y = mod(TIME * 47.0, 160.0) - 20.0;
	float sweep = 1.0 - smoothstep(0.0, 15.0, abs(panel_y - sweep_y));
	float tear = (1.0 - smoothstep(1.0, 4.0, abs(panel_y - (34.0 + jump * 15.0)))) * burst;
	vec3 surface = COLOR.rgb * scan_gain;
	COLOR.rgb = mix(surface, vec3(0.77, 1.0, 1.0), sweep * 0.24 + tear * 0.28);
}
