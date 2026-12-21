shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

// One sample per vertex from this bath's local shallow-water simulation.
uniform bool cold = false;
uniform bool waterfall = false;
uniform sampler2D heights : hint_default_black, filter_nearest, repeat_disable;
uniform vec2 inlet = vec2(-.05, -2.799);
varying vec2 pool;
varying float lift;
void vertex() {
	pool = VERTEX.xz;
	lift = 0.;
	if (!waterfall) {
		ivec2 grid = textureSize(heights, 0) - ivec2(1);
		lift = texelFetch(heights, ivec2(round(UV * vec2(grid))), 0).r;
		// Leave a centimetre of coping above even the tallest reflected crest.
		VERTEX.y += clamp(lift, -.12, .09) + .004 * sin(pool.y*4. + pool.x*3. + TIME*1.7);
	}
}
void fragment() {
	float t = TIME + (cold ? 1.92 : 0.);
	vec3 light = vec3(.895,1.,.961);
	vec3 deep = cold ? vec3(.065,.442,.704) : vec3(.045,.573,.549);
	vec3 shallow = cold ? vec3(.302,.813,.938) : vec3(.455,.883,.749);
	vec3 color;
	float opacity;
	if (waterfall) {
		vec2 p = UV;
		float streak = sin(p.x*21.+.78*sin(t*3.5+p.y)) + .54*cos(66.*p.x-t*1.3);
		float beads = sin(p.y*31.-t*13.+streak+p.x*16.);
		color = mix(shallow,light,.39+.18*streak+.075*beads);
		if (abs(p.x-.5)>.455 || p.y<.056) color = light;
		opacity = .84+.066*streak;
	} else {
		vec2 p = pool - inlet;
		float wave = .036*sin(6.*p.y+2.3*p.x+t*1.5)+.034*sin(4.8*p.x-t*1.7);
		float ring = length(vec2(p.x*.82,p.y)) + wave*.31;
		vec2 edge = min(UV,1.-UV) * vec2(1., cold ? 2.645 : 2.01);
		float near_wall = min(edge.x,edge.y);
		vec2 ripple = p+.089*vec2(sin(p.y*9.1+t),cos(p.x*5.2-t*1.21));
		float light_band = sin(8.*ripple.y+sin(3.*ripple.x+t)+t*.96)*.08;
		color = mix(deep,shallow,.16+.54*smoothstep(.0,.27,near_wall)+light_band+wave);
		float arc = fract(ring*3.09-t*1.03);
		color += (1.-smoothstep(.0,.10,arc)) * (1.-smoothstep(.28,1.38,ring))*.298;
		float splash = length(vec2(max(0.,abs(p.x)-.256),p.y));
		float foam = 1.-smoothstep(.046,.136,splash+wave*.67);
		foam += step(.88,sin(splash*54.-t*5.+wave*24.))*(1.-smoothstep(.1,.34,splash));
		float fine = sin(8.3*p.x+3.7*p.y-t*1.32) + .45*cos(p.y*11.+4.12*p.x+t);
		float glint = sin(p.y*26.+p.x*2.+fine+1.5*t)*.46+sin(5.9*ripple.x+p.y-1.2*t)*.23;
		glint += .26*cos(8.7*ripple.y-2.12*p.x+t*.9) + .14*sin(p.x*14.5-p.y*19.3+t*1.8);
		float edge_glint = 1.-smoothstep(.006,.013,abs(near_wall-.022+wave*.087));
		color = mix(color,light,clamp(foam+smoothstep(.697,.801,glint)*.87+edge_glint*.66,.0,1.));
		float crest = smoothstep(.004, .045, lift);
		float crest_tip = 1.-smoothstep(.001,.006,abs(lift-.024));
		color = mix(color, deep*.73, smoothstep(.0,.044,-lift)*.61);
		color = mix(color, light, min(.96,crest*.69+crest_tip*.59));
		opacity = min(.99, .785 + .206*foam + .07*(1.-near_wall) + .15*crest);
	}
	ALBEDO = OUTPUT_IS_SRGB ? color : pow(color,vec3(2.2));
	ALPHA = opacity;
}
