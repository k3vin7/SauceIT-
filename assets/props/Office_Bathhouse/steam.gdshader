shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

// Staggered wisps along the hot pool.
varying float phase;
void vertex() {
	phase = MODEL_MATRIX[3].x * 7.;
}
void fragment() {
	float t = TIME * .57 + phase;
	float y = 1. - UV.y;
	float wisp = UV.x*3.45 + .108*sin(y*8.-t*2.1)+.096*sin(y*10.+t);
	float plume = smoothstep(.34,.99,cos(wisp*6.2832));
	float billow = .74+.26*sin(y*7.5-t*3.0+cos(wisp*2.));
	float fade = smoothstep(.0,.16,y)*(1.-smoothstep(.35,.97,y));
	fade *= smoothstep(.0,.116,min(UV.x,1.-UV.x));
	ALBEDO = vec3(1.,.983,.908);
	ALPHA = fade*billow*(.145+.458*plume);
}
