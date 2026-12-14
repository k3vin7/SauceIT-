shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
varying vec3 ray;
void vertex() {
	ray = VERTEX;
}
void fragment() {
	vec3 d = normalize(ray);
	float h = d.y;
	float az = atan(d.x, d.z);
	float r = distance(d,normalize(vec3(-0.165,0.083,1.0)));
	vec3 col = mix(vec3(1.,.48,.135),vec3(.88,.17,.21),smoothstep(.01,.28,h));
	col = mix(col,vec3(.116,.064,.24),smoothstep(.22,.62,h));
	float wisp = sin(31.*az+8.*h)+.45*sin(63.*az-41.*h)+sin(107.*h);
	col += vec3(.21,.09,.033)*smoothstep(1.25,1.4,wisp)*smoothstep(.06,.3,h);
	col += vec3(.38,.32,.07)*exp(-r*6.);
	col = mix(col,vec3(1.,.95,.52),1.-smoothstep(.069,.071,r));
	float ridge = .036+.018*sin(11.*az)+.009*sin(29.*az)+.004*cos(48.*az);
	col = mix(vec3(.42,.117,.18),col,smoothstep(ridge,ridge+.002,h));
	float hills = .003+.016*sin(9.*az+1.)+.005*cos(24.*az);
	col = mix(vec3(.17,.055,.115),col,smoothstep(hills,hills+.002,h));
	ALBEDO = col;
}
