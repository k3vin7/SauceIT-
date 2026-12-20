shader_type spatial;
render_mode unshaded;

// The office supplies its own chart with the same pins as the briefing panel.
uniform sampler2D chart : source_color, filter_linear, repeat_disable;
uniform vec2 screen_size = vec2(9.6, 4.0);
varying vec2 map_uv;

void vertex() {
	map_uv = VERTEX.xy / screen_size * vec2(1.0, -1.0) + 0.5;
}

void fragment() {
	ALBEDO = texture(chart, map_uv).rgb;
}
